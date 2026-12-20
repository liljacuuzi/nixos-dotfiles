# Thin my.* options schema shared by the NixOS and home-manager sides.
#
# Hosts set `my.*` exactly once at the NixOS level. The home-manager mirror
# defaults every option to `osConfig.my.<path>` whenever home-manager is
# integrated via home-manager.nixosModules (osConfig != null), so nothing has
# to be repeated in the user configuration.
{ ... }:
let
  mkMyOptions = { lib, defaults ? { } }:
    let
      inherit (lib) mkOption types;

      osConfig = defaults.osConfig or null;

      # Default for one option: mirror the NixOS-level value when osConfig is
      # available, otherwise fall back to the built-in default.
      inheritOs = path: fallback:
        if osConfig != null && lib.hasAttrByPath path osConfig.my
        then lib.getAttrFromPath path osConfig.my
        else fallback;
    in
    {
      options.my = {
        host.name = mkOption {
          type = types.str;
          default = inheritOs [ "host" "name" ] "nixos-laptop";
          description = "Canonical host identifier.";
        };

        user.name = mkOption {
          type = types.str;
          default = inheritOs [ "user" "name" ] "smalldog";
          description = "Primary user name.";
        };

        user.dotfilesDir = mkOption {
          type = types.str;
          default = inheritOs [ "user" "dotfilesDir" ]
            "/home/${defaults.userName or "smalldog"}/nixos-dotfiles";
          description = "Absolute path to the dotfiles checkout.";
        };

        display.primary = mkOption {
          type = types.str;
          default = inheritOs [ "display" "primary" ] "eDP-1";
          description = "Primary output name (autorandr / compositor).";
        };

        display.mode = mkOption {
          type = types.str;
          default = inheritOs [ "display" "mode" ] "2560x1600@165";
          description = "Primary output resolution and refresh rate.";
        };

        display.scale = mkOption {
          type = types.float;
          default = inheritOs [ "display" "scale" ] 1.5;
          description = "Fractional scaling factor.";
        };

        display.dpi = mkOption {
          type = types.int;
          default = inheritOs [ "display" "dpi" ] 144;
          description = "Panel DPI.";
        };

        display.hdr = mkOption {
          type = types.str;
          default = inheritOs [ "display" "hdr" ] "on";
          description = "HDR state (e.g. \"on\" / \"off\").";
        };

        display.vrr = mkOption {
          type = types.str;
          default = inheritOs [ "display" "vrr" ] "fullscreen";
          description = "Variable refresh rate policy.";
        };

        display.bitDepth = mkOption {
          type = types.int;
          default = inheritOs [ "display" "bitDepth" ] 10;
          description = "Panel bit depth.";
        };

        display.backlightDevice = mkOption {
          type = types.nullOr types.str;
          default = inheritOs [ "display" "backlightDevice" ] "intel_backlight";
          description = "sysfs backlight device name, or null when there is none.";
        };

        display.workspaces = mkOption {
          type = types.listOf types.str;
          default = inheritOs [ "display" "workspaces" ]
            [ "WEB" "WORK1" "WORK2" "GAME" "VIDEO" ];
          description = "Named workspaces for the bar/compositor.";
        };

        power.batteryStopSystemServices = mkOption {
          type = types.listOf types.str;
          default = inheritOs [ "power" "batteryStopSystemServices" ] [ ];
          description = "System services stopped while on battery.";
        };

        power.batteryStopUserServices = mkOption {
          type = types.listOf types.str;
          default = inheritOs [ "power" "batteryStopUserServices" ] [ ];
          description = "User services stopped while on battery.";
        };

        theming.pureBlackDark = mkOption {
          type = types.bool;
          default = inheritOs [ "theming" "pureBlackDark" ] false;
          description = "Use pure-black dark theming (OLED-friendly).";
        };

        theming.obsidianVaultPaths = mkOption {
          type = types.listOf types.str;
          default = inheritOs [ "theming" "obsidianVaultPaths" ]
            [ "/home/smalldog/Documents/2026-2027 Term 1" ];
          description = "Obsidian vaults to scan for notes.";
        };
      };
    };
in
{
  flake.modules.nixos.options = { lib, ... }: mkMyOptions { inherit lib; };

  flake.modules.homeManager.options = { lib, osConfig ? null, ... }:
    mkMyOptions { inherit lib; defaults = { inherit osConfig; }; };
}
