# Intel CPU platform profile: KVM, I2C and coretemp kernel modules, the
# active pstate driver and NPU microcode support. Extracted from the Legion
# laptop hardware scan so any Intel host can reuse it.
{
  flake.modules.nixos.profile-cpu-intel = { config, lib, ... }:
    {
      boot.kernelModules = [ "kvm-intel" "i2c-i801" "coretemp" ];

      boot.kernelParams = [ "intel_pstate=active" ];

      hardware.cpu.intel.npu.enable = true;
      hardware.cpu.intel.updateMicrocode =
        lib.mkDefault config.hardware.enableRedistributableFirmware;
    };
}
