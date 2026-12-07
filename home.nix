{ config, pkgs, lib, inputs, ... }:
{
  imports = [
    ./modules/_legacy/koharu.nix
    ./modules/_legacy/t3code.nix
  ];

  # AI assistant shell aliases (remote/tailscale/syncthing aliases live in the
  # networking feature module; base shell aliases live in the shell feature module)
  programs.zsh.shellAliases = {
    t3-start        = "systemctl --user start t3code.service && echo 'T3 Code server active (https://nixos-laptop.tail900a7d.ts.net — run t3-pair for iPhone QR)'";
    t3-stop         = "systemctl --user stop t3code.service && echo 'T3 Code server stopped'";
    t3-pair         = "t3 pair --tailscale";
    t3-status       = "systemctl --user status t3code.service --no-pager";
    acp-start       = "systemctl --user start agy-acp.service && echo 'AGY ACP WebSocket bridge active (ws://<tailscale-ip>:8765)'";
    acp-stop        = "systemctl --user stop agy-acp.service && echo 'AGY ACP WebSocket bridge stopped'";
  };

  home.packages = with pkgs; [
    # antigravity-cli
    inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli
  ];

  # Declarative Antigravity remote-control daemon (on-demand via remote-start / remote-stop; stopped by battery-mode if left running)
  systemd.user.services.antigravity-cli-daemon = {
    Unit = {
      Description = "antigravity remote-control daemon";
      After = [ "network.target" ];
      StartLimitIntervalSec = 0;
    };
    Service = {
      Type = "simple";
      ExecStart = "${inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli}/bin/agy remote-control serve";
      Restart = "on-failure";
      RestartSec = "10s";
      RestartPreventExitStatus = 3;
      TimeoutStopSec = "30s";
      StandardOutput = "journal";
      StandardError = "journal";
    };
  };

  # Declarative Antigravity ACP WebSocket bridge for Agmente iOS over Tailscale
  # (on-demand via acp-start / remote-start / Rofi; stopped by battery-mode if left running;
  # port 8765 is reachable over trusted tailscale0 and blocked on public Wi-Fi).
  systemd.user.services.agy-acp = {
    Unit = {
      Description = "Antigravity ACP WebSocket bridge (stdio-to-ws on :8765)";
      After = [ "network.target" ];
      StartLimitIntervalSec = 0;
    };
    Service = {
      Type = "simple";
      WorkingDirectory = "%h";
      Environment = [
        "PATH=%h/.gemini/antigravity-cli/bin:/run/wrappers/bin:/etc/profiles/per-user/smalldog/bin:/run/current-system/sw/bin"
      ];
      ExecStart = "${pkgs.nodejs}/bin/npx --yes @rebornix/stdio-to-ws@0.2.0 --persist --grace-period 604800 --port 8765 \"${inputs.antigravity-nix.packages.${pkgs.stdenv.hostPlatform.system}.google-antigravity-cli}/bin/agy acp\"";
      Restart = "on-failure";
      RestartSec = "5s";
      TimeoutStopSec = "15s";
      StandardOutput = "journal";
      StandardError = "journal";
    };
  };
}