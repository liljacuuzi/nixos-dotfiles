# Universal graphics stack. NVIDIA dGPU + Intel iGPU PRIME specifics (driver,
# offload, specialisation, intel-igpu symlink, autorandr profiles) live in
# profile-gpu-nvidia-prime.
{
  flake.modules.nixos.graphics = { pkgs, ... }:
    {
      # Enable hardware accelerated graphics
      hardware.graphics = {
        enable = true;
        enable32Bit = true;
        extraPackages = with pkgs; [
          mesa
          libva
          libva-utils
        ];
      };
    };
}
