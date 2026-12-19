{
  config,
  lib,
  options,
  pkgs,
  ...
}:

let
  cfg = config.y700.denialMobile;

  phoneSessionUdevRules = pkgs.writeTextDir "lib/udev/rules.d/70-phone-session.rules" ''
    # Unprivileged Denial Mobile session and Droidloom cell access.
    SUBSYSTEM=="drm", KERNEL=="card*", GROUP="video", MODE="0660"
    SUBSYSTEM=="drm", KERNEL=="renderD*", GROUP="render", MODE="0666"
    SUBSYSTEM=="dma_heap", KERNEL=="system", GROUP="video", MODE="0666"
    SUBSYSTEM=="input", GROUP="input", MODE="0660"
    SUBSYSTEM=="backlight", RUN+="${pkgs.coreutils}/bin/chgrp video /sys%p/brightness", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys%p/brightness"
    SUBSYSTEM=="devfreq", DRIVERS=="adreno", RUN+="${pkgs.coreutils}/bin/chgrp video /sys%p/min_freq", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys%p/min_freq"
    ACTION=="add", SUBSYSTEM=="module", TEST=="parameters/ambient", RUN+="${pkgs.coreutils}/bin/chgrp video /sys%p/parameters/ambient", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys%p/parameters/ambient"
    SUBSYSTEM=="pci", TEST=="power_save_allowed", RUN+="${pkgs.coreutils}/bin/chgrp seat /sys%p/power_save_allowed", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys%p/power_save_allowed"
    SUBSYSTEM=="leds", TEST=="multi_intensity", RUN+="${pkgs.coreutils}/bin/chgrp video /sys%p/brightness /sys%p/multi_intensity", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys%p/brightness /sys%p/multi_intensity"
    SUBSYSTEM=="leds", TEST=="flash_strobe", RUN+="${pkgs.coreutils}/bin/chgrp video /sys%p/brightness", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys%p/brightness"
    SUBSYSTEM=="leds", KERNEL=="*:torch*", RUN+="${pkgs.coreutils}/bin/chgrp video /sys%p/brightness", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys%p/brightness"
    SUBSYSTEM=="leds", KERNEL=="*:flash*", RUN+="${pkgs.coreutils}/bin/chgrp video /sys%p/brightness", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys%p/brightness"
    SUBSYSTEM=="power_supply", ATTR{type}=="Battery", TEST=="charge_behaviour", RUN+="${pkgs.coreutils}/bin/chgrp video /sys%p/charge_behaviour", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys%p/charge_behaviour"
  '';

  sessionConfText = lib.concatStringsSep "\n" (
    [
      "# Managed by nixos-tb322fc-linux (y700.denialMobile)."
      "export DENIAL_SHELL_PROFILE=${cfg.shellProfile}"
      "export DENIAL_CPU_PLACEMENT=1"
      "export DENIAL_UI_CPU_MIN=${toString cfg.uiCpuMin}"
      "export DENIAL_RENDER_AHEAD=1"
    ]
    ++ lib.optional (!cfg.gpuHints) "export DENIAL_GPU_HINTS=0"
    ++ lib.optional cfg.noVulkan "export DENIAL_NO_VULKAN=1"
    ++ lib.optional (!cfg.polkitAgent.enable) "export DENIAL_POLKIT_AGENT=0"
    ++ lib.optional (cfg.extraSessionConfig != "") cfg.extraSessionConfig
    ++ [ "" ]
  );

  droidloomPkg = if cfg.droidloom.gapps then cfg.droidloom.gappsPackage else cfg.droidloom.package;

  patchedMesa =
    (pkgs.mesa.override {
      galliumDrivers = [
        "freedreno"
        "llvmpipe"
        "softpipe"
        "virgl"
        "zink"
      ];
      vulkanDrivers = [
        "freedreno"
        "swrast"
        "virtio"
      ];
    }).overrideAttrs
      (old: {
        patches = (old.patches or [ ]) ++ [
          ./patches/mesa-turnip-lazy-memory-report.patch
        ];
        mesonFlags =
          (builtins.filter (f: !(lib.hasPrefix "-Dtools=" f)) (old.mesonFlags or [ ]))
          ++ [ "-Dtools=" ];
        postInstall = (old.postInstall or "") + ''
          mkdir -p "$spirv2dxil" "$cross_tools"
        '';
      });
in
{
  options.y700.denialMobile = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable Denial Mobile Wayland compositor and Phonewave companion services.";
    };

    package = lib.mkOption {
      type = lib.types.package;
      description = "Denial compositor and embedded Flutter shell package.";
    };

    shellProfile = lib.mkOption {
      type = lib.types.enum [
        "mobile"
        "desktop"
      ];
      default = "mobile";
      description = "Default Denial shell profile written to /etc/denial/session.conf.";
    };

    sessionMode = lib.mkOption {
      type = lib.types.enum [
        "display-manager"
        "standalone"
      ];
      default = "display-manager";
      description = ''
        How Denial sessions are launched.
        "display-manager" registers Denial as a Wayland session (coexists with GNOME/GDM).
        "standalone" runs Denial directly on tty1 via denial.service as standaloneUser.
      '';
    };

    standaloneUser = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Account name used when sessionMode is \"standalone\".";
    };

    noVulkan = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Set DENIAL_NO_VULKAN=1 to render Denial with GLES instead of Vulkan/Turnip.";
    };

    uiCpuMin = lib.mkOption {
      type = lib.types.ints.between 0 1024;
      default = 256;
      description = ''
        Linux uclamp_min value (0..1024) requested by Denial compositor frame threads
        while frames are active. 256 avoids pinning SM8750 Oryon cores to 4+ GHz during
        continuous video playback while keeping 165 Hz UI animations responsive.
      '';
    };

    gpuHints = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Allow Denial's GPU interaction floor to pin Adreno devfreq min_freq to max
        (1.1 GHz) during active frame updates. Disabled by default on SM8750 because
        continuous video playback keeps the 250 ms hold timer perpetually armed while
        kernel drm/msm fence-deadline OPP boost already scales GPU clocks on demand.
      '';
    };

    patchTurnipLazyMemory = lib.mkOption {
      type = lib.types.bool;
      default = lib.versionOlder pkgs.mesa.version "26.3";
      defaultText = lib.literalExpression ''lib.versionOlder pkgs.mesa.version "26.3"'';
      description = ''
        Patch hardware.graphics.package (Mesa < 26.3) so Turnip handles lazily
        allocated VkDeviceMemory without a BO in VK_EXT_device_memory_report,
        preventing a SIGSEGV in tu_AllocateMemory under Stagecraft + Impeller Vulkan.
      '';
    };

    extraSessionConfig = lib.mkOption {
      type = lib.types.lines;
      default = "";
      description = "Additional lines appended to /etc/denial/session.conf.";
    };

    polkitAgent = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Run Denial's PolicyKit authentication agent inside denial-session.target.";
      };
      command = lib.mkOption {
        type = lib.types.str;
        default = "${cfg.package}/bin/denial-polkit-agent";
        defaultText = lib.literalExpression ''"''${config.y700.denialMobile.package}/bin/denial-polkit-agent"'';
        description = "Absolute command for Denial's PolicyKit authentication agent.";
      };
    };

    ddc.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Enable I2C device access for external DDC monitor controls.";
    };

    gatekeeper = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable phonewave-gatekeeper software lock PIN service.";
      };
      package = lib.mkOption {
        type = lib.types.package;
        description = "phonewave-gatekeeper package.";
      };
    };

    haptics = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable hapticd D-Bus vibration service for built-in force-feedback motors.";
      };
      package = lib.mkOption {
        type = lib.types.package;
        description = "hapticd package.";
      };
    };

    sensors = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable steinerd Snapdragon Sensor Core D-Bus service for rotation and sensors.";
      };
      package = lib.mkOption {
        type = lib.types.package;
        description = "steinerd package.";
      };
      topAxis = lib.mkOption {
        type = lib.types.enum [
          "+y"
          "+x"
          "-y"
          "-x"
        ];
        default = "+x";
        description = ''
          Sensor hub axis pointing toward the native panel's top edge, linked at
          /usr/lib/modules/%v/steinerd/top for steinerd. Lenovo Legion Tab Y700
          Gen 4 uses "+x".
        '';
      };
    };

    aleph2 = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable aleph2 frame-aware sched_ext CPU scheduler.";
      };
      package = lib.mkOption {
        type = lib.types.package;
        description = "aleph2 package.";
      };
    };

    batteryStats = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable battery-statsd per-state energy accounting daemon.";
      };
      package = lib.mkOption {
        type = lib.types.package;
        description = "battery-stats package.";
      };
    };

    screenRecord = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Install screen-record so Denial's quick settings shade exposes screen recording.";
      };
      package = lib.mkOption {
        type = lib.types.package;
        description = "screen-record package.";
      };
    };

    weather = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Install weatherd session D-Bus weather provider.";
      };
      package = lib.mkOption {
        type = lib.types.package;
        description = "weatherd package.";
      };
    };

    push = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable phonewave-pushd UnifiedPush v2 session distributor.";
      };
      package = lib.mkOption {
        type = lib.types.package;
        description = "phonewave-pushd package.";
      };
    };

    droidloom = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable Droidloom native ARM64 Android runtime in Wayland windows.";
      };
      gapps = lib.mkEnableOption "Google Play apps for Droidloom (must be chosen before first Android boot)";
      package = lib.mkOption {
        type = lib.types.package;
        description = "Droidloom package without Google apps.";
      };
      gappsPackage = lib.mkOption {
        type = lib.types.package;
        description = "Droidloom package with Google apps.";
      };
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        assertions = [
          {
            assertion = pkgs.stdenv.hostPlatform.system == "aarch64-linux";
            message = "y700.denialMobile packages target aarch64-linux.";
          }
          {
            assertion = cfg.sessionMode != "standalone" || cfg.standaloneUser != null;
            message = "y700.denialMobile.standaloneUser must be set when sessionMode = \"standalone\".";
          }
        ];

        # Base desktop/mobile plumbing; mkDefault preserves composition with gnome.nix.
        services.displayManager.gdm.enable = lib.mkDefault (cfg.sessionMode == "display-manager");
        services.displayManager.sessionPackages = [ cfg.package ];
        services.graphical-desktop.enable = lib.mkDefault true;

        # Prevent logind from powering off the tablet on short-press before Denial
        # acquires its handle-power-key inhibitor (e.g. at the GDM login screen).
        services.logind.settings.Login = {
          HandlePowerKey = lib.mkDefault "ignore";
          HandlePowerKeyLongPress = lib.mkDefault "ignore";
        };

        services.pipewire = {
          enable = lib.mkDefault true;
          alsa.enable = lib.mkDefault true;
          pulse.enable = lib.mkDefault true;
          wireplumber.enable = lib.mkDefault true;
        };

        programs.dconf.enable = lib.mkDefault true;
        programs.xwayland.enable = lib.mkDefault true;
        hardware.bluetooth.enable = lib.mkDefault true;
        security.polkit.enable = lib.mkDefault true;
        security.rtkit.enable = lib.mkDefault true;
        services.upower.enable = lib.mkDefault true;
        services.gnome.gnome-keyring.enable = lib.mkDefault true;
        hardware.i2c.enable = lib.mkDefault cfg.ddc.enable;

        environment.systemPackages = [
          cfg.package
          pkgs.zenity
        ]
        ++ lib.optional cfg.haptics.enable cfg.haptics.package
        ++ lib.optional cfg.sensors.enable cfg.sensors.package
        ++ lib.optional cfg.aleph2.enable cfg.aleph2.package
        ++ lib.optional cfg.batteryStats.enable cfg.batteryStats.package
        ++ lib.optional cfg.screenRecord.enable cfg.screenRecord.package
        ++ lib.optional cfg.weather.enable cfg.weather.package
        ++ lib.optional cfg.push.enable cfg.push.package;

        fonts.packages = [
          pkgs.source-han-sans
          pkgs.noto-fonts-color-emoji
        ];

        services.dbus.packages = [
          cfg.package
        ]
        ++ lib.optional cfg.haptics.enable cfg.haptics.package
        ++ lib.optional cfg.sensors.enable cfg.sensors.package
        ++ lib.optional cfg.weather.enable cfg.weather.package
        ++ lib.optional cfg.push.enable cfg.push.package;

        systemd.packages = [
          cfg.package
        ]
        ++ lib.optional cfg.gatekeeper.enable cfg.gatekeeper.package
        ++ lib.optional cfg.haptics.enable cfg.haptics.package
        ++ lib.optional cfg.sensors.enable cfg.sensors.package
        ++ lib.optional cfg.aleph2.enable cfg.aleph2.package
        ++ lib.optional cfg.batteryStats.enable cfg.batteryStats.package
        ++ lib.optional cfg.weather.enable cfg.weather.package
        ++ lib.optional cfg.push.enable cfg.push.package;

        services.udev.packages = [
          phoneSessionUdevRules
        ]
        ++ lib.optional cfg.haptics.enable cfg.haptics.package
        ++ lib.optional cfg.sensors.enable cfg.sensors.package;

        # Real-time priority does not imply a permanent maximum-frequency request.
        boot.kernel.sysctl."kernel.sched_util_clamp_min_rt_default" = lib.mkDefault 0;

        # schedutil honors uclamp and cooperates with aleph2 (sched_ext) instead of
        # jumping SM8750 Oryon cores straight to 4 GHz like ondemand.
        powerManagement.cpuFreqGovernor = lib.mkOverride 900 "schedutil";

        environment.etc."denial/session.conf".text = lib.mkDefault sessionConfText;
        environment.etc."systemd/system-sleep/denial-suspend-mode".source =
          "${cfg.package}/lib/systemd/system-sleep/denial-suspend-mode";

        security.polkit.extraConfig = ''
          // Local wheel users in active Denial Mobile sessions may adjust device settings.
          polkit.addRule(function (action, subject) {
            var allowed = [
              "org.freedesktop.timedate1.set-time",
              "org.freedesktop.timedate1.set-timezone",
              "org.freedesktop.timedate1.set-ntp",
              "org.freedesktop.locale1.set-locale",
              "org.freedesktop.hostname1.set-static-hostname",
              "org.denialwm.phonewave.wifi-country"
            ];
            if (allowed.indexOf(action.id) >= 0 && subject.local && subject.active &&
                subject.isInGroup("wheel")) {
              return polkit.Result.YES;
            }
          });
        '';

        systemd.user.services.denial-polkit-agent = {
          enable = cfg.polkitAgent.enable;
          description = "PolicyKit authentication agent for Denial";
          documentation = [ "https://github.com/denialwm/denial" ];
          wantedBy = [ "denial-session.target" ];
          partOf = [ "denial-session.target" ];
          after = [ "graphical-session-pre.target" ];
          serviceConfig = {
            ExecStart = [
              ""
              cfg.polkitAgent.command
            ];
            Restart = "on-failure";
            RestartSec = "250ms";
          };
        };

        xdg.portal = {
          enable = lib.mkDefault true;
          wlr = {
            enable = true;
            settings.screencast = {
              chooser_type = "dmenu";
              chooser_cmd = "GDK_DEBUG=no-portals ${pkgs.zenity}/bin/zenity --list --title='Share your screen' --text='Choose a source to share' --column='Source' --width=520 --height=320";
            };
          };
          extraPortals = [
            cfg.package
            pkgs.xdg-desktop-portal-gtk
          ];
          config.denial = {
            default = [ "gtk" ];
            "org.freedesktop.impl.portal.Settings" = [
              "denial"
              "gtk"
            ];
            "org.freedesktop.impl.portal.Access" = [
              "denial"
              "gtk"
            ];
            "org.freedesktop.impl.portal.RemoteDesktop" = "denial";
            "org.freedesktop.impl.portal.Inhibit" = "denial";
            "org.freedesktop.impl.portal.ScreenCast" = "wlr";
            "org.freedesktop.impl.portal.Screenshot" = "wlr";
          };
        };
      }

      (lib.optionalAttrs (options.services ? y700-power-key) {
        # Denial handles pmic_pwrkey natively (DPMS toggle + power menu) and holds a
        # logind handle-power-key inhibitor; y700-power-key's EVIOCGRAB is GNOME-only
        # and otherwise blocks Denial from receiving KEY_POWER events.
        services.y700-power-key.enable = lib.mkDefault false;
      })

      (lib.mkIf cfg.patchTurnipLazyMemory {
        hardware.graphics.package = lib.mkOverride 900 patchedMesa;
      })

      (lib.mkIf cfg.gatekeeper.enable {
        users.groups.gatekeeper = { };
        systemd.sockets.phonewave-gatekeeper.wantedBy = [ "sockets.target" ];
      })

      (lib.mkIf cfg.haptics.enable {
        systemd.services.hapticd.wantedBy = [ "multi-user.target" ];
      })

      (lib.mkIf cfg.sensors.enable {
        systemd.tmpfiles.rules = [
          "L+ /usr/lib/modules/%v/steinerd/top - - - - ${
            pkgs.writeText "steinerd-top" "${cfg.sensors.topAxis}\n"
          }"
        ];
        systemd.services.steinerd = {
          wantedBy = [ "multi-user.target" ];
          after = [ "hexagonrpcd-sensors.service" ];
          wants = [ "hexagonrpcd-sensors.service" ];
        };
      })

      (lib.mkIf cfg.aleph2.enable {
        systemd.services.aleph2.wantedBy = [ "multi-user.target" ];
      })

      (lib.mkIf cfg.batteryStats.enable {
        systemd.services.battery-statsd.wantedBy = [ "multi-user.target" ];
      })

      (lib.mkIf cfg.push.enable {
        systemd.user.services.phonewave-pushd.wantedBy = [ "graphical-session.target" ];
      })

      (lib.mkIf (cfg.sessionMode == "standalone") {
        systemd.services."getty@tty1".enable = false;
        systemd.services.denial = {
          description = "Denial Mobile session";
          after = [
            "systemd-logind.service"
            "systemd-user-sessions.service"
            "dbus.service"
            "systemd-udev-trigger.service"
          ];
          conflicts = [ "getty@tty1.service" ];
          wantedBy = [ "multi-user.target" ];
          unitConfig = {
            StartLimitIntervalSec = 120;
            StartLimitBurst = 4;
          };
          serviceConfig = {
            Type = "simple";
            User = cfg.standaloneUser;
            PAMName = "login";
            TTYPath = "/dev/tty1";
            TTYReset = true;
            TTYVHangup = true;
            TTYVTDisallocate = true;
            StandardInput = "tty-fail";
            StandardOutput = "journal";
            StandardError = "journal";
            UtmpIdentifier = "tty1";
            UtmpMode = "user";
            WorkingDirectory = "~";
            ExecStart = "${cfg.package}/bin/denial-session";
            AmbientCapabilities = "CAP_SYS_NICE";
            LimitRTPRIO = 10;
            Restart = "on-failure";
            RestartSec = 3;
            TimeoutStopSec = 15;
          };
          environment = {
            XDG_SESSION_TYPE = "wayland";
            XDG_SESSION_CLASS = "user";
            XDG_SESSION_DESKTOP = "Denial";
            XDG_CURRENT_DESKTOP = "Denial";
            LIBSEAT_BACKEND = "logind";
            DENIAL_SHELL_PROFILE = cfg.shellProfile;
            DENIAL_CPU_PLACEMENT = "1";
            DENIAL_UI_CPU_MIN = toString cfg.uiCpuMin;
            DENIAL_RENDER_AHEAD = "1";
          }
          // lib.optionalAttrs (!cfg.gpuHints) {
            DENIAL_GPU_HINTS = "0";
          };
        };
      })

      (lib.mkIf cfg.droidloom.enable {
        environment.systemPackages = [
          droidloomPkg
          pkgs.android-tools
          pkgs.e2fsprogs
          pkgs.iproute2
          pkgs.iptables
          pkgs.nftables
        ];
        systemd.packages = [ droidloomPkg ];
        services.udev.packages = [ droidloomPkg ];

        # Droidloom expects fixed system paths across host and Android namespaces.
        systemd.mounts = [
          {
            what = "${droidloomPkg}/lib/droidloom";
            where = "/usr/lib/droidloom";
            type = "none";
            options = "bind,ro";
            wantedBy = [ "local-fs.target" ];
            mountConfig.LazyUnmount = true;
          }
        ];
        systemd.tmpfiles.rules = [
          "L+ /usr/share/droidloom - - - - ${droidloomPkg}/share/droidloom"
          "d /usr/lib/systemd/user 0755 root root -"
          "L+ /usr/lib/systemd/user/droidloom.service - - - - ${droidloomPkg}/lib/systemd/user/droidloom.service"
        ]
        ++ map (name: "L+ /usr/bin/${name} - - - - ${droidloomPkg}/bin/${name}") [
          "droidloom-applications"
          "droidloom-supervisor"
          "droidloom-wayland"
          "droidloomctl"
        ];
        systemd.user.services.droidloom = {
          enableDefaultPath = false;
          restartIfChanged = false;
        };
        systemd.services.droidloomd = {
          path = [ "/run/current-system/sw" ];
          restartIfChanged = false;
        };
      })
    ]
  );
}
