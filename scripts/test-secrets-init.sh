#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="${SCRIPT_DIR}/secrets-init.sh"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

PASS=0
FAIL=0

SAMPLE_KEY="AGE-SECRET-KEY-1QQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQ"
ALT_KEY="AGE-SECRET-KEY-1ZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZZ"
REAL_JQ="$(command -v jq)"

assert_eq() {
  local expected="$1" actual="$2" label="$3"
  if [ "$expected" = "$actual" ]; then
    PASS=$((PASS + 1))
  else
    echo "FAIL [$label]: expected '$expected', got '$actual'" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_file_exists() {
  local path="$1" label="$2"
  if [ -f "$path" ]; then
    PASS=$((PASS + 1))
  else
    echo "FAIL [$label]: expected file to exist: $path" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_file_absent() {
  local path="$1" label="$2"
  if [ ! -e "$path" ]; then
    PASS=$((PASS + 1))
  else
    echo "FAIL [$label]: expected file NOT to exist: $path" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_contains() {
  local needle="$1" haystack="$2" label="$3"
  if [[ "$haystack" == *"$needle"* ]]; then
    PASS=$((PASS + 1))
  else
    echo "FAIL [$label]: expected '$needle' in: $haystack" >&2
    FAIL=$((FAIL + 1))
  fi
}

setup_env() {
  rm -rf "${TMP_DIR:?}/bin" "${TMP_DIR:?}/sys" "${TMP_DIR:?}/usr" "${TMP_DIR:?}/repo" "${TMP_DIR:?}/logs" "${TMP_DIR:?}/in"
  mkdir -p "$TMP_DIR/bin" "$TMP_DIR/sys" "$TMP_DIR/usr" "$TMP_DIR/repo/secrets" "$TMP_DIR/logs" "$TMP_DIR/in"
  printf 'sops:\n  age: []\n' > "$TMP_DIR/repo/secrets/common.yaml"

  cat > "$TMP_DIR/bin/sops" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$TMP_DIR/logs/sops.log"
if [ "\${SOPS_STUB_FAIL:-0}" = "1" ]; then
  echo "sops: failed to get the data key" >&2
  exit 1
fi
printf 'decrypted: ok\n'
EOF

  cat > "$TMP_DIR/bin/bw" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$TMP_DIR/logs/bw.log"
case "\${1:-}" in
  status)
    printf '{"status":"%s"}\n' "\${BW_STUB_STATUS:-unauthenticated}"
    ;;
  login)
    if [ "\${BW_STUB_LOGIN_FAIL:-0}" = "1" ]; then
      echo "Invalid master password." >&2
      exit 1
    fi
    printf 'stub-session-token\n'
    ;;
  unlock)
    if [ "\${BW_STUB_LOGIN_FAIL:-0}" = "1" ]; then
      echo "Invalid master password." >&2
      exit 1
    fi
    printf 'stub-session-token\n'
    ;;
  sync)
    exit 0
    ;;
  get)
    if [ "\${BW_STUB_GET_FAIL:-0}" = "1" ]; then
      echo "Not found." >&2
      exit 1
    fi
    if [ "\${BW_STUB_EMPTY_NOTES:-0}" = "1" ]; then
      printf '{"name":"nixos-sops-age-key","notes":null}\n'
      exit 0
    fi
    "$REAL_JQ" -n --arg key "$SAMPLE_KEY" '{name: "nixos-sops-age-key", notes: ("# public key: age1example\n" + \$key + "\n")}'
    ;;
  lock|logout)
    exit 0
    ;;
  *)
    exit 0
    ;;
esac
EOF

  cat > "$TMP_DIR/bin/nix" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >> "$TMP_DIR/logs/nix.log"
pkg=""
while [ "\$#" -gt 0 ]; do
  case "\$1" in
    nixpkgs#*) pkg="\$1"; shift ;;
    --) shift; break ;;
    *) shift ;;
  esac
done
case "\$pkg" in
  nixpkgs#sops) exec "$TMP_DIR/bin/sops" "\$@" ;;
  nixpkgs#jq) exec "$REAL_JQ" "\$@" ;;
  nixpkgs#bitwarden-cli) exec "$TMP_DIR/bin/bw" "\$@" ;;
  *) echo "unexpected nix pkg: \$pkg" >&2; exit 1 ;;
esac
EOF

  chmod +x "$TMP_DIR/bin/sops" "$TMP_DIR/bin/bw" "$TMP_DIR/bin/nix"
}

# 1. test_rejects_invalid_key
setup_env
rc=0
printf 'not-a-valid-key\n' | PATH="$TMP_DIR/bin:$PATH" bash "$TARGET" \
  --no-sudo \
  --dotfiles "$TMP_DIR/repo" \
  --system-key "$TMP_DIR/sys/key.txt" \
  --user-key "$TMP_DIR/usr/keys.txt" >/dev/null 2>&1 || rc=$?
assert_eq "1" "$([ "$rc" -ne 0 ] && echo 1 || echo 0)" "invalid key exits non-zero"
assert_file_absent "$TMP_DIR/sys/key.txt" "invalid key does not create system key"
assert_file_absent "$TMP_DIR/usr/keys.txt" "invalid key does not create user key"

# 2. test_extracts_key_from_age_keygen_comments
setup_env
cat > "$TMP_DIR/in/keygen.txt" <<EOF
# created: 2026-12-24T17:00:00Z
# public key: age1qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq5z0q0q

  $SAMPLE_KEY  
EOF
rc=0
PATH="$TMP_DIR/bin:$PATH" bash "$TARGET" \
  --no-sudo \
  --file "$TMP_DIR/in/keygen.txt" \
  --dotfiles "$TMP_DIR/repo" \
  --system-key "$TMP_DIR/sys/key.txt" \
  --user-key "$TMP_DIR/usr/keys.txt" >/dev/null 2>&1 || rc=$?
assert_eq "0" "$rc" "extracts key from age-keygen comments"
assert_file_exists "$TMP_DIR/sys/key.txt" "system key created"
assert_file_exists "$TMP_DIR/usr/keys.txt" "user key created"
assert_eq "$SAMPLE_KEY" "$(cat "$TMP_DIR/sys/key.txt" 2>/dev/null || true)" "system key content exact"
assert_eq "$SAMPLE_KEY" "$(cat "$TMP_DIR/usr/keys.txt" 2>/dev/null || true)" "user key content exact"
assert_eq "600" "$(stat -c '%a' "$TMP_DIR/sys/key.txt" 2>/dev/null || true)" "system key mode 600"
assert_eq "600" "$(stat -c '%a' "$TMP_DIR/usr/keys.txt" 2>/dev/null || true)" "user key mode 600"
assert_contains "-d $TMP_DIR/repo/secrets/common.yaml" "$(cat "$TMP_DIR/logs/sops.log" 2>/dev/null || true)" "sops verification ran"

# 3. test_no_clobber_without_force_and_overwrite_with_force
setup_env
printf '%s\n' "$ALT_KEY" > "$TMP_DIR/sys/key.txt"
printf '%s\n' "$ALT_KEY" > "$TMP_DIR/usr/keys.txt"
rc=0
printf '%s\n' "$SAMPLE_KEY" | PATH="$TMP_DIR/bin:$PATH" bash "$TARGET" \
  --no-sudo \
  --dotfiles "$TMP_DIR/repo" \
  --system-key "$TMP_DIR/sys/key.txt" \
  --user-key "$TMP_DIR/usr/keys.txt" >/dev/null 2>&1 || rc=$?
assert_eq "1" "$([ "$rc" -ne 0 ] && echo 1 || echo 0)" "no-clobber rejects without --force"
assert_eq "$ALT_KEY" "$(cat "$TMP_DIR/sys/key.txt")" "no-clobber preserves system key"

rc=0
printf '%s\n' "$SAMPLE_KEY" | PATH="$TMP_DIR/bin:$PATH" bash "$TARGET" \
  --no-sudo \
  --force \
  --dotfiles "$TMP_DIR/repo" \
  --system-key "$TMP_DIR/sys/key.txt" \
  --user-key "$TMP_DIR/usr/keys.txt" >/dev/null 2>&1 || rc=$?
assert_eq "0" "$rc" "overwrite succeeds with --force"
assert_eq "$SAMPLE_KEY" "$(cat "$TMP_DIR/sys/key.txt")" "force updated system key"
assert_eq "$SAMPLE_KEY" "$(cat "$TMP_DIR/usr/keys.txt")" "force updated user key"

# 4. test_bw_mode_extracts_note_and_logs_out
setup_env
rc=0
PATH="$TMP_DIR/bin:$PATH" bash "$TARGET" \
  --no-sudo \
  --bw \
  --dotfiles "$TMP_DIR/repo" \
  --system-key "$TMP_DIR/sys/key.txt" \
  --user-key "$TMP_DIR/usr/keys.txt" >/dev/null 2>&1 || rc=$?
assert_eq "0" "$rc" "bw mode succeeds"
assert_eq "$SAMPLE_KEY" "$(cat "$TMP_DIR/sys/key.txt" 2>/dev/null || true)" "bw mode wrote system key"
assert_eq "$SAMPLE_KEY" "$(cat "$TMP_DIR/usr/keys.txt" 2>/dev/null || true)" "bw mode wrote user key"
assert_eq "600" "$(stat -c '%a' "$TMP_DIR/usr/keys.txt" 2>/dev/null || true)" "bw mode user key mode 600"
bw_log="$(cat "$TMP_DIR/logs/bw.log" 2>/dev/null || true)"
assert_contains "lock" "$bw_log" "bw mode called lock"
assert_contains "logout" "$bw_log" "bw mode called logout"

# 5. test_bw_mode_logs_out_on_failure
setup_env
rc=0
BW_STUB_GET_FAIL=1 PATH="$TMP_DIR/bin:$PATH" bash "$TARGET" \
  --no-sudo \
  --bw \
  --dotfiles "$TMP_DIR/repo" \
  --system-key "$TMP_DIR/sys/key.txt" \
  --user-key "$TMP_DIR/usr/keys.txt" >/dev/null 2>&1 || rc=$?
assert_eq "1" "$([ "$rc" -ne 0 ] && echo 1 || echo 0)" "bw failure exits non-zero"
assert_file_absent "$TMP_DIR/sys/key.txt" "bw failure leaves no system key"
assert_file_absent "$TMP_DIR/usr/keys.txt" "bw failure leaves no user key"
bw_log="$(cat "$TMP_DIR/logs/bw.log" 2>/dev/null || true)"
assert_contains "lock" "$bw_log" "bw failure still called lock"
assert_contains "logout" "$bw_log" "bw failure still called logout"

# 6. test_sops_verify_failure_rolls_back_new_keys
setup_env
rc=0
SOPS_STUB_FAIL=1 printf '%s\n' "$SAMPLE_KEY" | SOPS_STUB_FAIL=1 PATH="$TMP_DIR/bin:$PATH" bash "$TARGET" \
  --no-sudo \
  --dotfiles "$TMP_DIR/repo" \
  --system-key "$TMP_DIR/sys/key.txt" \
  --user-key "$TMP_DIR/usr/keys.txt" >/dev/null 2>&1 || rc=$?
assert_eq "1" "$([ "$rc" -ne 0 ] && echo 1 || echo 0)" "sops verify failure exits non-zero"
assert_file_absent "$TMP_DIR/sys/key.txt" "sops verify failure rolls back system key"
assert_file_absent "$TMP_DIR/usr/keys.txt" "sops verify failure rolls back user key"

# 7. test_fix_git_remote_converts_https_and_is_idempotent
setup_env
git -C "$TMP_DIR/repo" init -q
git -C "$TMP_DIR/repo" remote add origin "https://github.com/liljacuuzi/nixos-dotfiles.git"
rc=0
printf '%s\n' "$SAMPLE_KEY" | PATH="$TMP_DIR/bin:$PATH" bash "$TARGET" \
  --no-sudo \
  --fix-git-remote \
  --dotfiles "$TMP_DIR/repo" \
  --system-key "$TMP_DIR/sys/key.txt" \
  --user-key "$TMP_DIR/usr/keys.txt" >/dev/null 2>&1 || rc=$?
assert_eq "0" "$rc" "fix-git-remote succeeds on https github origin"
assert_eq "git@github.com:liljacuuzi/nixos-dotfiles.git" "$(git -C "$TMP_DIR/repo" remote get-url origin)" "origin converted to ssh"

# Re-run on already-SSH origin (idempotent)
rc=0
printf '%s\n' "$SAMPLE_KEY" | PATH="$TMP_DIR/bin:$PATH" bash "$TARGET" \
  --no-sudo \
  --force \
  --fix-git-remote \
  --dotfiles "$TMP_DIR/repo" \
  --system-key "$TMP_DIR/sys/key.txt" \
  --user-key "$TMP_DIR/usr/keys.txt" >/dev/null 2>&1 || rc=$?
assert_eq "0" "$rc" "fix-git-remote idempotent on ssh origin"
assert_eq "git@github.com:liljacuuzi/nixos-dotfiles.git" "$(git -C "$TMP_DIR/repo" remote get-url origin)" "ssh origin preserved"

# Non-GitHub remote untouched
git -C "$TMP_DIR/repo" remote set-url origin "https://codeberg.org/foo/bar.git"
rc=0
printf '%s\n' "$SAMPLE_KEY" | PATH="$TMP_DIR/bin:$PATH" bash "$TARGET" \
  --no-sudo \
  --force \
  --fix-git-remote \
  --dotfiles "$TMP_DIR/repo" \
  --system-key "$TMP_DIR/sys/key.txt" \
  --user-key "$TMP_DIR/usr/keys.txt" >/dev/null 2>&1 || rc=$?
assert_eq "0" "$rc" "fix-git-remote succeeds on non-github remote"
assert_eq "https://codeberg.org/foo/bar.git" "$(git -C "$TMP_DIR/repo" remote get-url origin)" "non-github remote untouched"

# 8. test_force_preserves_existing_keys_when_sops_verify_fails (Critical #2)
setup_env
printf '%s\n' "$ALT_KEY" > "$TMP_DIR/sys/key.txt"
printf '%s\n' "$ALT_KEY" > "$TMP_DIR/usr/keys.txt"
rc=0
err_out="$(printf '%s\n' "$SAMPLE_KEY" | SOPS_STUB_FAIL=1 PATH="$TMP_DIR/bin:$PATH" bash "$TARGET" \
  --no-sudo \
  --force \
  --dotfiles "$TMP_DIR/repo" \
  --system-key "$TMP_DIR/sys/key.txt" \
  --user-key "$TMP_DIR/usr/keys.txt" 2>&1)" || rc=$?
assert_eq "1" "$([ "$rc" -ne 0 ] && echo 1 || echo 0)" "force + sops fail exits non-zero"
assert_eq "$ALT_KEY" "$(cat "$TMP_DIR/sys/key.txt")" "force + sops fail preserves existing system key"
assert_eq "$ALT_KEY" "$(cat "$TMP_DIR/usr/keys.txt")" "force + sops fail preserves existing user key"
assert_contains "failed to get the data key" "$err_out" "sops stderr surfaced on verify failure"

# 9. test_bare_tty_fallback_via_nix_run_when_sops_and_jq_missing (Critical #1)
setup_env
mkdir -p "$TMP_DIR/bare_bin"
for tool in bash cat chmod dirname grep id install mktemp mv rm sed stat; do
  if p="$(command -v "$tool" 2>/dev/null)"; then
    ln -sf "$p" "$TMP_DIR/bare_bin/$tool"
  fi
done
ln -sf "$TMP_DIR/bin/nix" "$TMP_DIR/bare_bin/nix"
rc=0
PATH="$TMP_DIR/bare_bin" bash "$TARGET" \
  --no-sudo \
  --bw \
  --dotfiles "$TMP_DIR/repo" \
  --system-key "$TMP_DIR/sys/key.txt" \
  --user-key "$TMP_DIR/usr/keys.txt" >/dev/null 2>&1 || rc=$?
assert_eq "0" "$rc" "bare TTY fallback via nix run succeeds without sops/jq/bw on PATH"
assert_eq "$SAMPLE_KEY" "$(cat "$TMP_DIR/sys/key.txt" 2>/dev/null || true)" "bare TTY fallback wrote system key"
nix_log="$(cat "$TMP_DIR/logs/nix.log" 2>/dev/null || true)"
assert_contains "nixpkgs#sops" "$nix_log" "bare TTY fell back to nixpkgs#sops"
assert_contains "nixpkgs#jq" "$nix_log" "bare TTY fell back to nixpkgs#jq"
assert_contains "nixpkgs#bitwarden-cli" "$nix_log" "bare TTY fell back to nixpkgs#bitwarden-cli"

# 10. test_bw_login_failure_and_null_notes_cleanup (Important #4)
setup_env
rc=0
BW_STUB_LOGIN_FAIL=1 PATH="$TMP_DIR/bin:$PATH" bash "$TARGET" \
  --no-sudo \
  --bw \
  --dotfiles "$TMP_DIR/repo" \
  --system-key "$TMP_DIR/sys/key.txt" \
  --user-key "$TMP_DIR/usr/keys.txt" >/dev/null 2>&1 || rc=$?
assert_eq "1" "$([ "$rc" -ne 0 ] && echo 1 || echo 0)" "bw login failure exits non-zero"
assert_file_absent "$TMP_DIR/sys/key.txt" "bw login failure writes no system key"
bw_log="$(cat "$TMP_DIR/logs/bw.log" 2>/dev/null || true)"
assert_contains "lock" "$bw_log" "bw login failure still runs lock"
assert_contains "logout" "$bw_log" "bw login failure still runs logout"

setup_env
rc=0
BW_STUB_EMPTY_NOTES=1 PATH="$TMP_DIR/bin:$PATH" bash "$TARGET" \
  --no-sudo \
  --bw \
  --dotfiles "$TMP_DIR/repo" \
  --system-key "$TMP_DIR/sys/key.txt" \
  --user-key "$TMP_DIR/usr/keys.txt" >/dev/null 2>&1 || rc=$?
assert_eq "1" "$([ "$rc" -ne 0 ] && echo 1 || echo 0)" "bw null notes exits non-zero"
assert_file_absent "$TMP_DIR/sys/key.txt" "bw null notes writes no system key"
bw_log="$(cat "$TMP_DIR/logs/bw.log" 2>/dev/null || true)"
assert_contains "logout" "$bw_log" "bw null notes still runs logout"

# 11. test_extract_rejects_multiple_keys_and_user_only_no_clobber (Important #4)
setup_env
rc=0
printf '%s\n%s\n' "$SAMPLE_KEY" "$ALT_KEY" | PATH="$TMP_DIR/bin:$PATH" bash "$TARGET" \
  --no-sudo \
  --dotfiles "$TMP_DIR/repo" \
  --system-key "$TMP_DIR/sys/key.txt" \
  --user-key "$TMP_DIR/usr/keys.txt" >/dev/null 2>&1 || rc=$?
assert_eq "1" "$([ "$rc" -ne 0 ] && echo 1 || echo 0)" "rejects multiple valid keys"

setup_env
printf '%s\n' "$ALT_KEY" > "$TMP_DIR/usr/keys.txt"
rc=0
printf '%s\n' "$SAMPLE_KEY" | PATH="$TMP_DIR/bin:$PATH" bash "$TARGET" \
  --no-sudo \
  --dotfiles "$TMP_DIR/repo" \
  --system-key "$TMP_DIR/sys/key.txt" \
  --user-key "$TMP_DIR/usr/keys.txt" >/dev/null 2>&1 || rc=$?
assert_eq "1" "$([ "$rc" -ne 0 ] && echo 1 || echo 0)" "no-clobber rejects when only user key exists"
assert_file_absent "$TMP_DIR/sys/key.txt" "no-clobber user-only does not write system key"

echo "PASS: $PASS, FAIL: $FAIL"
[ "$FAIL" -eq 0 ]
