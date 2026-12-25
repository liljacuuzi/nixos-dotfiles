# Flake checks exposed via `nix flake check`.
#
# Path literals (../../scripts, ...) are used instead of `self + "/..."`
# because this file is auto-imported by vic/import-tree and receives no
# `self` binding here.
{ config, ... }:
{
  perSystem =
    { pkgs, ... }:
    {
      checks = {
        # Lint every shell script in scripts/ and scripts/rofi-applets/ at
        # warning severity. SC1090/SC1091 are excluded for dynamic `source`
        # of ~/.cache/matugen/* state files (false positives).
        shellcheck =
          pkgs.runCommand "check-shellcheck"
            {
              nativeBuildInputs = [ pkgs.shellcheck ];
            }
            ''
              status=0
              for f in ${../../scripts}/*.sh ${../../scripts}/rofi-applets/*.sh; do
                shellcheck -S warning -e SC1090,SC1091 "$f" || status=1
              done
              [ "$status" -eq 0 ]
              touch "$out"
            '';

        # Run the qwen-task.sh stub-based test suite. The test creates its
        # own mktemp sandbox and stubs curl/t3/opencode on PATH.
        qwen-task-test =
          pkgs.runCommand "check-qwen-task-test"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.jq
                pkgs.coreutils
                pkgs.gnugrep
                pkgs.gnused
              ];
            }
            ''
              export TMPDIR="''${TMPDIR:-$PWD}"
              mkdir -p "$TMPDIR"
              cp -r ${../../scripts} "$TMPDIR/scripts"
              chmod -R u+w "$TMPDIR/scripts"
              # The Nix build sandbox has no /usr/bin/env, so retarget the
              # env-bash shebangs (test script header plus the runtime-created
              # curl/t3/opencode stub heredocs) to the bash from
              # nativeBuildInputs.
              bash_path="$(command -v bash)"
              sed -i "s|^#!/usr/bin/env bash|#!$bash_path|" "$TMPDIR/scripts/test-qwen-task.sh"
              bash "$TMPDIR/scripts/test-qwen-task.sh"
              touch "$out"
            '';

        # Run the uxplay-daemon.sh stub-based test suite.
        uxplay-daemon-test =
          pkgs.runCommand "check-uxplay-daemon-test"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.jq
                pkgs.coreutils
                pkgs.gnugrep
                pkgs.gnused
                pkgs.gawk
              ];
            }
            ''
              export TMPDIR="''${TMPDIR:-$PWD}"
              mkdir -p "$TMPDIR"
              cp -r ${../../scripts} "$TMPDIR/scripts"
              chmod -R u+w "$TMPDIR/scripts"
              bash_path="$(command -v bash)"
              sed -i "s|^#!/usr/bin/env bash|#!$bash_path|" \
                "$TMPDIR/scripts/uxplay-daemon.sh" \
                "$TMPDIR/scripts/test-uxplay-daemon.sh"
              bash "$TMPDIR/scripts/test-uxplay-daemon.sh"
              touch "$out"
            '';

        # Run the secrets-init.sh stub-based test suite.
        secrets-init-test =
          pkgs.runCommand "check-secrets-init-test"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.jq
                pkgs.coreutils
                pkgs.gnugrep
                pkgs.gnused
                pkgs.git
              ];
            }
            ''
              export TMPDIR="''${TMPDIR:-$PWD}"
              mkdir -p "$TMPDIR"
              cp -r ${../../scripts} "$TMPDIR/scripts"
              chmod -R u+w "$TMPDIR/scripts"
              bash_path="$(command -v bash)"
              sed -i "s|^#!/usr/bin/env bash|#!$bash_path|" \
                "$TMPDIR/scripts/secrets-init.sh" \
                "$TMPDIR/scripts/test-secrets-init.sh"
              bash "$TMPDIR/scripts/test-secrets-init.sh"
              touch "$out"
            '';

        # Run the ai-control.sh stub-based test suite.
        ai-control-test =
          pkgs.runCommand "check-ai-control-test"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.jq
                pkgs.coreutils
                pkgs.gnugrep
                pkgs.gnused
                pkgs.gawk
              ];
            }
            ''
              export TMPDIR="''${TMPDIR:-$PWD}"
              mkdir -p "$TMPDIR"
              cp -r ${../../scripts} "$TMPDIR/scripts"
              chmod -R u+w "$TMPDIR/scripts"
              bash_path="$(command -v bash)"
              sed -i "s|^#!/usr/bin/env bash|#!$bash_path|" \
                "$TMPDIR/scripts/ai-control.sh" \
                "$TMPDIR/scripts/test-ai-control.sh"
              bash "$TMPDIR/scripts/test-ai-control.sh"
              touch "$out"
            '';

        # Unit tests for the Matugen Chrome native-messaging host. The tests
        # resolve REPO_ROOT = Path(__file__).parents[3] and read
        # REPO_ROOT/config/dusky_sites, so mirror that layout under $TMPDIR.
        matugen-chrome-host-test =
          pkgs.runCommand "check-matugen-chrome-host-test"
            {
              nativeBuildInputs = [ pkgs.python3 ];
            }
            ''
              export TMPDIR="''${TMPDIR:-$PWD}"
              mkdir -p "$TMPDIR/repo/config/chrome"
              cp -r ${../../config/chrome/matugen-host} "$TMPDIR/repo/config/chrome/matugen-host"
              cp -r ${../../config/dusky_sites} "$TMPDIR/repo/config/dusky_sites"
              PYTHONPATH="$TMPDIR/repo/config/chrome/matugen-host" \
                python3 -m unittest discover -s "$TMPDIR/repo/config/chrome/matugen-host" -v
              touch "$out"
            '';

        # Guard against accidentally committing plaintext files under secrets/.
        sops-encrypted-check =
          pkgs.runCommand "check-sops-encrypted"
            {
              nativeBuildInputs = [ pkgs.findutils pkgs.gnugrep ];
            }
            ''
              count=0
              while IFS= read -r -d "" f; do
                count=$((count + 1))
                case "$f" in
                  *.yaml|*.yml) ;;
                  *)
                    echo "ERROR: unexpected non-YAML file under secrets/: $f" >&2
                    exit 1
                    ;;
                esac
                if ! grep -q '^sops:' "$f" \
                  || ! grep -qE 'recipient:[[:space:]]*age1' "$f" \
                  || ! grep -q -- '-----BEGIN AGE ENCRYPTED FILE-----' "$f"; then
                  echo "ERROR: $f is missing SOPS/age encryption envelope metadata!" >&2
                  exit 1
                fi
                if grep -qE 'BEGIN ([A-Z0-9 ]+ )?PRIVATE KEY|AGE-SECRET-KEY-1' "$f"; then
                  echo "ERROR: $f contains a plaintext private or age secret key!" >&2
                  exit 1
                fi
              done < <(find ${../../secrets} -type f -print0)
              if [ "$count" -eq 0 ]; then
                echo "ERROR: no secret files found under secrets/" >&2
                exit 1
              fi
              touch "$out"
            '';

        # Force-evaluate the nixos-laptop toplevel derivation path without
        # building the ~10 GB closure: the .drv path is written into $out
        # with its string context discarded, so the check output stays a
        # plain text file.
        nixos-laptop-eval =
          pkgs.runCommand "check-nixos-laptop-eval" { } ''
            echo "${
              builtins.unsafeDiscardStringContext config.flake.nixosConfigurations.nixos-laptop.config.system.build.toplevel.drvPath
            }" > $out
          '';
      };
    };
}
