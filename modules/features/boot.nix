{
  flake.modules.nixos.boot = { pkgs, ... }:
  let
    # Patched EDID for the internal Lenovo Legion OLED panel (EDO EF25QBA63.E).
    # The panel advertises BT.2020 / SMPTE ST 2084 (PQ) and its luminance range
    # (1100 cd/m² 10% peak, 507.5 cd/m² full, 0.00017 cd/m² min) solely inside
    # DisplayID 2.0 extension blocks, which neither i915 nor libdisplay-info 0.4.0
    # parses for HDR. Appending a CTA-861 Rev 3 extension block with Colorimetry
    # (BT2020RGB) + HDR Static Metadata Type 1 (SDR + PQ) enables 10-bit HDR10
    # in both i915 and wlroots/Umbriel while preserving all original timing blocks.
    edp1-hdr-edid = pkgs.runCommand "edp1-hdr-edid" {
      nativeBuildInputs = [ pkgs.python3 ];
    } ''
      mkdir -p "$out/lib/firmware/edid"
      python3 - "${../../config/edid/edp1-factory.bin}" "$out/lib/firmware/edid/edp1-hdr.bin" <<'PY'
      import sys

      with open(sys.argv[1], "rb") as f:
          edid = bytearray(f.read())

      assert len(edid) == 384, f"Expected 384-byte factory EDID, got {len(edid)}"
      assert edid[0:8] == b"\x00\xff\xff\xff\xff\xff\xff\x00", "Invalid EDID header"
      assert edid[128] == 0x70 and sum(edid[128:256]) % 256 == 0, "Invalid Block 1 (DisplayID)"
      assert edid[256] == 0x70 and sum(edid[256:384]) % 256 == 0, "Invalid Block 2 (DisplayID)"

      # Increment base block extension count (2 -> 3) and recompute base checksum
      edid[0x7e] = 3
      edid[0x7f] = (-sum(edid[0:127])) & 0xff

      # Build CTA-861 Rev 3 extension block:
      #   Colorimetry Data Block (ext tag 0x05): BT2020RGB (0x80)
      #   HDR Static Metadata Data Block (ext tag 0x06):
      #     EOTF = 0x05 (Traditional gamma SDR + SMPTE ST 2084 PQ)
      #     Static Metadata Type 1 = 0x01
      #     MaxLum = 0x8f (143 -> 1107.128 cd/m², matches DisplayID 1100 cd/m² 10% peak)
      #     MaxFALL = 0x6b (107 -> 507.500 cd/m², matches DisplayID 507.5 cd/m² full)
      #     MinLum = 0x01 (1 -> 0.00017 cd/m², matches DisplayID min luminance)
      data_blocks = bytes([
          0xe3, 0x05, 0x80, 0x00,
          0xe6, 0x06, 0x05, 0x01, 0x8f, 0x6b, 0x01,
      ])
      dtd_offset = 4 + len(data_blocks)
      cta = bytearray(128)
      cta[0] = 0x02  # CTA-861 extension tag
      cta[1] = 0x03  # Revision 3
      cta[2] = dtd_offset
      cta[3] = 0x00  # No native DTDs / basic audio flags
      cta[4:dtd_offset] = data_blocks
      cta[127] = (-sum(cta[0:127])) & 0xff

      patched = bytes(edid + cta)
      assert len(patched) == 512
      expected_tags = [0x00, 0x70, 0x70, 0x02]
      for idx, tag in enumerate(expected_tags):
          blk = patched[idx * 128 : (idx + 1) * 128]
          assert blk[0] == tag, f"Block {idx} tag mismatch: 0x{blk[0]:02x} != 0x{tag:02x}"
          assert sum(blk) % 256 == 0, f"Block {idx} checksum invalid"

      with open(sys.argv[2], "wb") as f:
          f.write(patched)
      PY
    '';
  in
    {
      # Use the systemd-boot EFI boot loader.
      boot.loader.systemd-boot.enable = true;
      boot.loader.efi.canTouchEfiVariables = true;

      # ===== CachyOS kernel – BORE + ThinLTO (best pure AC performance) =====
      boot.kernelPackages = pkgs.cachyosKernels.linuxPackages-cachyos-bore-lto;

      # Disable initrd and console output
      boot.consoleLogLevel = 0;

      hardware.firmware = [ edp1-hdr-edid ];

      boot.kernelParams = [
        # Override eDP-1 EDID with CTA-861 HDR Static Metadata + BT2020RGB block
        "drm.edid_firmware=eDP-1:edid/edp1-hdr.bin"
        # Force PCIe Active State Power Management (ASPM)
        "pcie_aspm=force"
        # ...and prefer the most aggressive ASPM policy available
        "pcie_aspm.policy=powersupersave"
        # Enable deep sleep for NVMe drives
        "nvme_core.default_ps_max_latency_us=5000"
        # Intel i915 power saving features
        "i915.enable_fbc=1"
        "i915.enable_psr=1"
        # Hardware eDP DPCD AUX OLED backlight control (intel_backlight sysfs device)
        "i915.enable_dpcd_backlight=1"
        "acpi_backlight=native"

        "intel_pstate=active"

        # silent boot
        "quiet"
        "splash"
        "loglevel=3"
        "rd.systemd.show_status=false"
        "rd.udev.log_level=3"
        "udev.log_priority=3"
      ];

      # Intel HDA audio codec power management (powers down audio chip after 1s silence)
      boot.extraModprobeConfig = ''
        options snd_hda_intel power_save=1 power_save_controller=Y
        options snd_ac97_codec power_save=1
        # Force runtime D3 (D3cold) on the dGPU; threshold 0 lets it suspend
        # even with a non-zero VRAM allocation.
        options nvidia NVreg_DynamicPowerManagement=0x02
        options nvidia NVreg_DynamicPowerManagementVideoMemoryThreshold=0
      '';
    };
}