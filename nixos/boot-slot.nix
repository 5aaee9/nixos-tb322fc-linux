{ config, lib, pkgs, ... }:

let
  cfg = config.y700.markBootSuccessful;
  markBootSuccessful = pkgs.writeShellApplication {
    name = "y700-mark-boot-successful";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.qbootctl
      pkgs.util-linux
    ];
    text = ''
      set -euo pipefail

      suffix="$(qbootctl -x | tr -d '_\n')"
      case "$suffix" in
        a|b) ;;
        *)
          echo "Unexpected active slot suffix: '$suffix'" >&2
          exit 1
          ;;
      esac

      if qbootctl -n "$suffix" | grep -Fq "is marked successful"; then
        echo "Slot _$suffix is already marked successful; leaving block devices untouched."
        exit 0
      fi

      unlocked=()
      relock() {
        local d
        for d in "''${unlocked[@]}"; do
          blockdev --setro "$d" || true
        done
      }
      trap relock EXIT

      for part in /dev/disk/by-partlabel/boot_a /dev/disk/by-partlabel/vbmeta_system_a; do
        [ -e "$part" ] || continue
        parent="/dev/$(lsblk -no pkname "$part" | head -n 1)"
        [ -b "$parent" ] || continue
        if [ "$(blockdev --getro "$parent")" = 1 ]; then
          blockdev --setrw "$parent"
          unlocked+=("$parent")
        fi
      done

      qbootctl -m "$suffix"
      qbootctl -n "$suffix" | grep -Fq "is marked successful"
    '';
  };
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
        ExecStart = "${markBootSuccessful}/bin/y700-mark-boot-successful";
      };
    };
  };
}
