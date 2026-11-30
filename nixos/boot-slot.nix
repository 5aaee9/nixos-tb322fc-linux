{ config, lib, pkgs, ... }:

let
  cfg = config.y700.markBootSuccessful;
in
{
  options.y700.markBootSuccessful = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Mark the active Qualcomm A/B boot slot as successful once Linux reaches
        multi-user.target via qbootctl, preventing stock ABL from decrementing
        slot-retry-count down to 0 across Linux-only reboots.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ pkgs.qbootctl ];

    systemd.services.y700-mark-boot-successful = {
      description = "Mark active Qualcomm A/B boot slot successful via qbootctl";
      wantedBy = [ "multi-user.target" ];
      after = [
        "local-fs.target"
        "systemd-udevd.service"
      ];
      unitConfig = {
        ConditionPathExists = [
          "/dev/disk/by-partlabel/boot_a"
          "/dev/disk/by-partlabel/boot_b"
        ];
      };
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${pkgs.qbootctl}/bin/qbootctl -m";
      };
    };
  };
}
