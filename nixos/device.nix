{ config, lib, ... }:

{
  imports = [
    ./audio.nix
    ./boot-slot.nix
    ./camera.nix
  ];

  options.y700.audioTopology = lib.mkOption {
    type = lib.types.nullOr lib.types.package;
    default = null;
    description = "Generated AudioReach topology package providing Lenovo-Y700-Gen4-tplg.bin.";
  };

  config = {
    # Device firmware and calibration are imported from the user's own matching
    # Android build in a later step. No binary firmware is committed here.
    environment.etc."y700/reference-firmware.json".source =
      ../vendor/tb322fc-linux/firmware.json;

    # The Android initramfs retains this tablet's firmware in RAM. NixOS's
    # default activation otherwise replaces the path with its generic store.
    system.activationScripts.y700Firmware = {
      deps = [ "udevd" ];
      text = ''
        if [ -d /run/firmware ]; then
          ${lib.optionalString (config.y700.audioTopology != null) ''
            mkdir -p /run/firmware/qcom/sm8750
            install -m0444 ${config.y700.audioTopology}/Lenovo-Y700-Gen4-tplg.bin \
              /run/firmware/qcom/sm8750/Lenovo-Y700-Gen4-tplg.bin
          ''}
          echo -n /run/firmware > /sys/module/firmware_class/parameters/path
        fi
      '';
    };
  };
}
