{
  config,
  lib,
  pkgs,
  ...
}:

let
  stageExtraFirmware = pkgs.writeShellApplication {
    name = "y700-stage-extra-firmware";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.findutils
    ];
    text = ''
      if [ -d /run/firmware ]; then
        ${lib.optionalString (config.y700.audioTopology != null) ''
          mkdir -p /run/firmware/qcom/sm8750
          install -m0444 ${config.y700.audioTopology}/Lenovo-Y700-Gen4-tplg.bin \
            /run/firmware/qcom/sm8750/Lenovo-Y700-Gen4-tplg.bin
        ''}
        if [ -d "${config.y700.extraFirmwareDir}" ]; then
          while IFS= read -r -d "" rel; do
            install -Dm0444 "${config.y700.extraFirmwareDir}/$rel" "/run/firmware/$rel"
          done < <(cd "${config.y700.extraFirmwareDir}" && find . -type f -printf '%P\0')
        fi
        # WCN7861 Bluetooth peripheral setup shares the Peach 2.0 TME-L ELF with ath12k.
        mkdir -p /run/firmware/qca
        if [ -f /run/firmware/ath12k/PEACH/hw2.0/tmel.bin ] && [ ! -e /run/firmware/qca/tmel_peach_20.elf ]; then
          ln -sfn /run/firmware/ath12k/PEACH/hw2.0/tmel.bin /run/firmware/qca/tmel_peach_20.elf
        fi
        printf '%s' /run/firmware > /sys/module/firmware_class/parameters/path
      fi
    '';
  };
in
{
  imports = [
    ./audio.nix
    ./boot-slot.nix
    ./camera.nix
  ];

  options.y700 = {
    audioTopology = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      description = "Generated AudioReach topology package providing Lenovo-Y700-Gen4-tplg.bin.";
    };

    extraFirmwareDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/y700-firmware";
      description = ''
        Persistent directory holding supplemental device-extracted firmware
        files (such as qca/brhperifw20.tlv and qca/brhperinv20.bin for WCN7861
        Bluetooth) staged into /run/firmware before udev probes hardware.
      '';
    };

    hexagonrpc = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Run hexagonrpcd-sensors.service to serve ADSP sensor registry and
          calibration files from dataDir over /dev/fastrpc-adsp-secure.
        '';
      };

      package = lib.mkOption {
        type = lib.types.nullOr lib.types.package;
        default = null;
        description = "Patched hexagonrpc package providing hexagonrpcd.";
      };

      dataDir = lib.mkOption {
        type = lib.types.str;
        default = "/var/lib/hexagonrpc";
        description = ''
          Root directory for ADSP HexagonFS files (acdb, dsp, sensors/config,
          sensors/state, sensors/sns_reg.conf, socinfo).
        '';
      };
    };
  };

  config = lib.mkMerge [
    {
      # Device firmware and calibration are imported from the user's own matching
      # Android build in a later step. No binary firmware is committed here.
      environment.etc."y700/reference-firmware.json".source =
        ../vendor/tb322fc-linux/firmware.json;

      # Stage supplemental firmware (e.g. WCN7861 Bluetooth peripheral TLV/NVM
      # and TME-L alias) into /run/firmware before systemd-udevd loads hci_uart.
      systemd.services.y700-firmware-extra = {
        description = "Stage Y700 supplemental firmware into /run/firmware";
        wantedBy = [ "sysinit.target" ];
        before = [
          "systemd-udevd.service"
          "systemd-modules-load.service"
          "sysinit.target"
          "bluetooth.service"
        ];
        unitConfig.DefaultDependencies = false;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = lib.getExe stageExtraFirmware;
        };
      };

      # The Android initramfs retains this tablet's firmware in RAM. NixOS's
      # default activation otherwise replaces the path with its generic store.
      system.activationScripts.y700Firmware = {
        deps = [ "udevd" ];
        text = "${lib.getExe stageExtraFirmware}";
      };
    }

    (lib.mkIf (config.y700.hexagonrpc.enable && config.y700.hexagonrpc.package != null) {
      environment.systemPackages = [ config.y700.hexagonrpc.package ];

      services.udev.extraRules = ''
        SUBSYSTEM=="misc", KERNEL=="fastrpc-adsp-secure", TAG+="systemd"
      '';

      systemd.services.hexagonrpcd-sensors = {
        description = "Qualcomm ADSP sensor registry service";
        requires = [ "dev-fastrpc\\x2dadsp\\x2dsecure.device" ];
        after = [
          "dev-fastrpc\\x2dadsp\\x2dsecure.device"
          "local-fs.target"
        ];
        before = [
          "steinerd.service"
          "iio-sensor-proxy.service"
        ];
        wantedBy = [ "multi-user.target" ];
        unitConfig = {
          ConditionPathExists = "${config.y700.hexagonrpc.dataDir}/sensors/config";
        };
        serviceConfig = {
          Type = "exec";
          ExecStart = "${config.y700.hexagonrpc.package}/bin/hexagonrpcd -f /dev/fastrpc-adsp-secure -d adsp -s -R ${config.y700.hexagonrpc.dataDir}";
          Restart = "no";
          UMask = "0077";
        };
      };
    })
  ];
}
