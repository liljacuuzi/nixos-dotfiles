#!/usr/bin/env bash
set -euo pipefail

umask 077

MODE="interactive"
INPUT_FILE=""
BW_ITEM="nixos-sops-age-key"
FORCE=0
FIX_GIT_REMOTE=0
DOTFILES="${HOME}/nixos-dotfiles"
SYSTEM_KEY="/var/lib/sops-nix/key.txt"
USER_KEY="${HOME}/.config/sops/age/keys.txt"
NO_SUDO=0
SKIP_VERIFY=0

BW_ACTIVE=0
BW_CMD=()
SOPS_CMD=()
JQ_CMD=()
TMP_KEY_FILE=""
SYS_NEWLY_INSTALLED=0
COMMITTED=0

usage() {
  cat <<'EOF'
Usage: secrets-init [options]

Bootstrap the personal age master key for sops-nix on this machine.

Options:
  --file <path>        Read age key from file instead of stdin/prompt
  --bw                 Fetch age key from Bitwarden Secure Note via bw CLI
  --item <name>        Bitwarden Secure Note name (default: nixos-sops-age-key)
  --force              Overwrite existing key files
  --fix-git-remote     Convert HTTPS GitHub origin remote to SSH
  --dotfiles <dir>     Dotfiles repository path (default: ~/nixos-dotfiles)
  --system-key <path>  System key path (default: /var/lib/sops-nix/key.txt)
  --user-key <path>    User key path (default: ~/.config/sops/age/keys.txt)
  --no-sudo            Write system key without sudo (for rootless testing)
  --skip-verify        Skip sops -d verification (used during initial setup)
  -h, --help           Show this help message
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --file)
      MODE="file"
      INPUT_FILE="${2:-}"
      [ -n "$INPUT_FILE" ] || { echo "secrets-init: --file requires a path" >&2; exit 2; }
      shift 2
      ;;
    --bw)
      MODE="bw"
      shift
      ;;
    --item)
      BW_ITEM="${2:-}"
      [ -n "$BW_ITEM" ] || { echo "secrets-init: --item requires a name" >&2; exit 2; }
      shift 2
      ;;
    --force)
      FORCE=1
      shift
      ;;
    --fix-git-remote)
      FIX_GIT_REMOTE=1
      shift
      ;;
    --dotfiles)
      DOTFILES="${2:-}"
      [ -n "$DOTFILES" ] || { echo "secrets-init: --dotfiles requires a directory" >&2; exit 2; }
      shift 2
      ;;
    --system-key)
      SYSTEM_KEY="${2:-}"
      [ -n "$SYSTEM_KEY" ] || { echo "secrets-init: --system-key requires a path" >&2; exit 2; }
      shift 2
      ;;
    --user-key)
      USER_KEY="${2:-}"
      [ -n "$USER_KEY" ] || { echo "secrets-init: --user-key requires a path" >&2; exit 2; }
      shift 2
      ;;
    --no-sudo)
      NO_SUDO=1
      shift
      ;;
    --skip-verify)
      SKIP_VERIFY=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "secrets-init: unknown option: $1" >&2
      exit 2
      ;;
  esac
done

cleanup() {
  if [ -n "$TMP_KEY_FILE" ] && [ -e "$TMP_KEY_FILE" ]; then
    rm -f "$TMP_KEY_FILE"
  fi
  if [ "$COMMITTED" -ne 1 ] && [ "$SYS_NEWLY_INSTALLED" -eq 1 ]; then
    run_sys rm -f "$SYSTEM_KEY" >/dev/null 2>&1 || true
  fi
  if [ "$BW_ACTIVE" -eq 1 ] && [ "${#BW_CMD[@]}" -gt 0 ]; then
    "${BW_CMD[@]}" lock >/dev/null 2>&1 || true
    "${BW_CMD[@]}" logout >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT

run_sys() {
  if [ "$NO_SUDO" -eq 1 ] || [ "$(id -u)" -eq 0 ]; then
    "$@"
  else
    sudo "$@"
  fi
}

extract_age_key() {
  local raw="$1"
  local line trimmed match="" count=0
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    trimmed="$(printf '%s' "$line" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    if [ -z "$trimmed" ] || [[ "$trimmed" == \#* ]]; then
      continue
    fi
    if [[ "$trimmed" =~ ^AGE-SECRET-KEY-1[0-9A-Z]{58}$ ]]; then
      match="$trimmed"
      count=$((count + 1))
    else
      echo "secrets-init: invalid non-comment line in key input" >&2
      return 1
    fi
  done <<< "$raw"

  if [ "$count" -ne 1 ]; then
    echo "secrets-init: expected exactly 1 valid AGE-SECRET-KEY-1 line, found $count" >&2
    return 1
  fi
  printf '%s' "$match"
}

resolve_bw_cmd() {
  if command -v bw >/dev/null 2>&1; then
    BW_CMD=(bw)
  else
    BW_CMD=(nix --extra-experimental-features "nix-command flakes" run nixpkgs#bitwarden-cli --)
  fi
}

resolve_sops_cmd() {
  if command -v sops >/dev/null 2>&1; then
    SOPS_CMD=(sops)
  else
    SOPS_CMD=(nix --extra-experimental-features "nix-command flakes" run nixpkgs#sops --)
  fi
}

resolve_jq_cmd() {
  if command -v jq >/dev/null 2>&1; then
    JQ_CMD=(jq)
  else
    JQ_CMD=(nix --extra-experimental-features "nix-command flakes" run nixpkgs#jq --)
  fi
}

fetch_from_bw() {
  resolve_jq_cmd
  local status_json status session item_json notes
  status_json="$("${BW_CMD[@]}" status 2>/dev/null || true)"
  status="$(printf '%s' "$status_json" | "${JQ_CMD[@]}" -r '.status // "unauthenticated"' 2>/dev/null || echo "unauthenticated")"

  if [ "$status" = "unauthenticated" ]; then
    session="$("${BW_CMD[@]}" login --raw)"
  elif [ "$status" = "locked" ]; then
    session="$("${BW_CMD[@]}" unlock --raw)"
  else
    session="${BW_SESSION:-}"
  fi

  if [ -n "$session" ]; then
    export BW_SESSION="$session"
  fi

  "${BW_CMD[@]}" sync >/dev/null
  item_json="$("${BW_CMD[@]}" get item "$BW_ITEM")"
  notes="$(printf '%s' "$item_json" | "${JQ_CMD[@]}" -r '.notes // empty')"
  if [ -z "$notes" ]; then
    echo "secrets-init: Bitwarden item '$BW_ITEM' has no notes" >&2
    return 1
  fi
  RAW_INPUT="$notes"
}

# Check no-clobber before doing any work or prompting Bitwarden
if [ "$FORCE" -ne 1 ]; then
  if [ -e "$SYSTEM_KEY" ] || [ -e "$USER_KEY" ]; then
    echo "secrets-init: key file already exists (pass --force to overwrite)" >&2
    exit 1
  fi
fi

RAW_INPUT=""
case "$MODE" in
  file)
    if [ ! -r "$INPUT_FILE" ]; then
      echo "secrets-init: cannot read file: $INPUT_FILE" >&2
      exit 1
    fi
    RAW_INPUT="$(cat "$INPUT_FILE")"
    ;;
  bw)
    resolve_bw_cmd
    BW_ACTIVE=1
    fetch_from_bw
    ;;
  interactive)
    if [ -t 0 ]; then
      printf 'Paste AGE-SECRET-KEY-1... (input hidden): ' >&2
      IFS= read -r -s RAW_INPUT
      printf '\n' >&2
    else
      RAW_INPUT="$(cat)"
    fi
    ;;
esac

AGE_KEY="$(extract_age_key "$RAW_INPUT")"

TMP_KEY_FILE="$(mktemp)"
printf '%s\n' "$AGE_KEY" > "$TMP_KEY_FILE"
chmod 0600 "$TMP_KEY_FILE"

# Verify candidate key against secrets/common.yaml BEFORE touching target files
if [ "$SKIP_VERIFY" -ne 1 ]; then
  COMMON_SOPS="$DOTFILES/secrets/common.yaml"
  if [ ! -f "$COMMON_SOPS" ]; then
    echo "secrets-init: missing $COMMON_SOPS for verification" >&2
    exit 1
  fi
  resolve_sops_cmd
  sops_err=""
  if ! sops_err="$(SOPS_AGE_KEY_FILE="$TMP_KEY_FILE" "${SOPS_CMD[@]}" -d "$COMMON_SOPS" 2>&1 >/dev/null)"; then
    echo "secrets-init: key failed to decrypt $COMMON_SOPS" >&2
    if [ -n "$sops_err" ]; then
      printf '%s\n' "$sops_err" >&2
    fi
    exit 1
  fi
fi

SYS_EXISTED=0
[ -e "$SYSTEM_KEY" ] && SYS_EXISTED=1

SYS_DIR="$(dirname "$SYSTEM_KEY")"
USR_DIR="$(dirname "$USER_KEY")"

if [ "$NO_SUDO" -eq 1 ]; then
  install -d -m 0700 "$SYS_DIR"
  install -m 0600 "$TMP_KEY_FILE" "$SYSTEM_KEY"
else
  run_sys install -d -m 0700 -o root -g root "$SYS_DIR"
  run_sys install -m 0600 -o root -g root "$TMP_KEY_FILE" "$SYSTEM_KEY"
fi
[ "$SYS_EXISTED" -eq 0 ] && SYS_NEWLY_INSTALLED=1

install -d -m 0700 "$USR_DIR"
install -m 0600 "$TMP_KEY_FILE" "$USER_KEY"
COMMITTED=1

if [ "$FIX_GIT_REMOTE" -eq 1 ] && [ -d "$DOTFILES/.git" ]; then
  if origin_url="$(git -C "$DOTFILES" remote get-url origin 2>/dev/null)"; then
    if [[ "$origin_url" =~ ^https://github\.com/([^/]+/[^/]+)$ ]]; then
      repo_slug="${BASH_REMATCH[1]%.git}"
      git -C "$DOTFILES" remote set-url origin "git@github.com:${repo_slug}.git"
    fi
  fi
fi

echo "secrets-init: installed age key and verified sops decryption."
