{
  # Universal power management: power-profiles-daemon is the single power
  # daemon on every host (TLP conflicts with it). Laptop-specific tuning
  # (powertop, battery-mode/ac-mode, refresh-rate switching) lives in
  # flake.modules.nixos.profile-laptop.
  flake.modules.nixos.power = { lib, ... }:
    {
      services.power-profiles-daemon.enable = true;
      services.tlp.enable = lib.mkForce false;
    };
}
