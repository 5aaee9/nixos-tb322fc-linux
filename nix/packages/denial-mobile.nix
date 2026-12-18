{
  pkgs,
  inputs,
}:

let
  inherit (pkgs) lib;
  phonewaveSrc = inputs.phonewave-src;
  phonewaveVersion = "0-unstable-2026-12-18";

  denial = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "denial";
    version = "0.7.4";

    srcs = [
      (pkgs.fetchurl {
        url = "https://github.com/denialwm/denial/releases/download/v0.7.4/denial-0.7.4-1-aarch64.pkg.tar.zst";
        hash = "sha256-TcFuinZLqdoqxbLQRwR3Kg79RDLXOLrrw71Olboa9rw=";
      })
      (pkgs.fetchurl {
        url = "https://github.com/denialwm/denial/releases/download/v0.7.4/denial-flutter-engine-1.0.7.4-1-aarch64.pkg.tar.zst";
        hash = "sha256-MsHVN5QDEhtvkdJiEFbtisK4My3NQ4Y1BZbx1FWuE7Q=";
      })
    ];

    nativeBuildInputs = with pkgs; [
      autoPatchelfHook
      libarchive
      makeWrapper
      patchelf
    ];

    buildInputs = with pkgs; [
      fontconfig
      glib
      libgbm
      libinput
      libxkbcommon
      polkit
      seatd
      stdenv.cc.cc.lib
      systemd
    ];

    dontUnpack = true;
    # Never strip Flutter AOT snapshots (libapp.so) or libflutter_engine.so.
    dontStrip = true;
    dontAutoPatchelf = true;

    installPhase = ''
      runHook preInstall
      mkdir -p "$out"
      for archive in $srcs; do
        bsdtar -xf "$archive" -C "$out" --exclude='.BUILDINFO' --exclude='.MTREE' --exclude='.PKGINFO'
      done

      # Merge /usr/* into $out/* while keeping $out/etc intact.
      if [ -d "$out/usr" ]; then
        cp -a "$out/usr/." "$out/"
        rm -rf "$out/usr"
      fi
      rm -rf "$out/lib/elogind"

      # Rewrite hard-coded /usr paths in desktop, D-Bus, and systemd units.
      for file in \
        "$out/share/applications/org.denialwm.Settings.desktop" \
        "$out/share/applications/org.denialwm.Welcome.desktop"; do
        substituteInPlace "$file" \
          --replace-fail '/usr/lib/' "$out/lib/"
      done

      for file in \
        "$out/share/dbus-1/services/org.freedesktop.impl.portal.desktop.denial.service" \
        "$out/share/wayland-sessions/denial.desktop" \
        "$out/lib/systemd/user/denial-polkit-agent.service" \
        "$out/lib/systemd/user/denial-portal.service"; do
        substituteInPlace "$file" \
          --replace-fail '/usr/bin/' "$out/bin/"
      done

      substituteInPlace "$out/lib/systemd/system/denial-protect@.service" \
        --replace-fail '/bin/sh /usr/lib/denial/denial-protect-session' \
          "${pkgs.bash}/bin/sh $out/lib/denial/denial-protect-session"

      patchShebangs \
        "$out/bin/denial-session" \
        "$out/lib/denial/denial-protect-session" \
        "$out/lib/systemd/system-sleep/denial-suspend-mode"

      wrapProgram "$out/bin/denial-session" \
        --prefix PATH : ${
          lib.makeBinPath (
            with pkgs;
            [
              coreutils
              gnused
              systemd
              util-linux
              xwayland
            ]
          )
        }

      runHook postInstall
    '';

    postFixup = ''
      # Patch ELF binaries and the Flutter engine, but leave libapp.so untouched.
      autoPatchelf \
        "$out/bin/deniald" \
        "$out/bin/denialctl" \
        "$out/bin/denial-portal" \
        "$out/lib/denial-apps/polkit" \
        "$out/lib/denial-apps/settings" \
        "$out/lib/denial/flutter/lib/libflutter_engine.so"

      # Libraries loaded via dlopen at runtime.
      patchelf --add-rpath ${
        lib.makeLibraryPath (
          with pkgs;
          [
            ddcutil
            libglvnd
            libpulseaudio
            pam
            vulkan-loader
            wayland
          ]
        )
      } "$out/bin/deniald"

      patchelf --add-rpath ${
        lib.makeLibraryPath (
          with pkgs;
          [
            fontconfig
            libxkbcommon
            vulkan-loader
            wayland
          ]
        )
      } "$out/lib/denial-apps/settings" "$out/lib/denial-apps/polkit"
    '';

    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck
      test -x "$out/bin/deniald"
      test -x "$out/bin/denialctl"
      test -x "$out/bin/denial-portal"
      test -x "$out/bin/denial-session"
      test -x "$out/bin/denial-settings"
      test -x "$out/bin/denial-polkit-agent"
      test -f "$out/lib/denial/flutter/data/icudtl.dat"
      test -f "$out/lib/denial/flutter/lib/libapp.so"
      test -f "$out/lib/denial/flutter/lib/libflutter_engine.so"
      test -f "$out/share/wayland-sessions/denial.desktop"
      test -f "$out/lib/systemd/user/denial-session.target"
      ! grep --recursive --fixed-strings '/usr/bin/denial' \
        "$out/share/wayland-sessions" \
        "$out/share/applications" \
        "$out/share/dbus-1/services" \
        "$out/lib/systemd/user"
      case "$(patchelf --print-rpath "$out/bin/deniald")" in
        *${lib.getLib pkgs.libglvnd}/lib*) ;;
        *)
          echo "deniald is missing libglvnd in RPATH" >&2
          exit 1
          ;;
      esac
      runHook postInstallCheck
    '';

    passthru.providedSessions = [ "denial" ];

    meta = {
      description = "Flutter-native Wayland compositor and mobile/desktop shell (aarch64 release)";
      homepage = "https://denialwm.org/";
      license = with lib.licenses; [
        gpl3Plus
        gpl3Only
        cc-by-sa-40
        ofl
      ];
      mainProgram = "denial-session";
      platforms = [ "aarch64-linux" ];
    };
  });

  droidloomRelease = {
    base = {
      version = "0.1.0-49";
      url = "https://github.com/denialwm/droidloom/releases/download/packages/droidloom-base-0.1.0-49-aarch64.pkg.tar.zst";
      hash = "sha256-QHEqbrG8xFHIxL3SylspUfhF0EHEdGpLsqB7Mlm0lHM=";
    };
    gapps = {
      version = "4.9.20260513-49";
      url = "https://github.com/denialwm/droidloom/releases/download/packages/droidloom-gapps-4.9.20260513-49-aarch64.pkg.tar.zst";
      hash = "sha256-bGltF2d2358Ocm2gh9J4aeUsZ0jUN9z8JkUqkerw1og=";
    };
    image = {
      version = "0.1.0-67";
      url = "https://github.com/denialwm/droidloom/releases/download/packages/droidloom-image-0.1.0-67-aarch64.pkg.tar.zst";
      hash = "sha256-9GpHaXd9XLwFSUPJZ9UpoTD6YIOMh6RUPmewmqdBios=";
    };
    runtime = {
      version = "0.1.0-67";
      url = "https://github.com/denialwm/droidloom/releases/download/packages/droidloom-runtime-0.1.0-67-aarch64.pkg.tar.zst";
      hash = "sha256-kv+8i0DOSTJcpmIJewOMDBxKNAqYZ4Ne7nwYJl9/lVk=";
    };
  };

  droidloomBase = pkgs.stdenvNoCC.mkDerivation {
    pname = "droidloom-base";
    inherit (droidloomRelease.base) version;
    src = pkgs.fetchurl { inherit (droidloomRelease.base) url hash; };
    nativeBuildInputs = [ pkgs.libarchive ];
    dontUnpack = true;
    dontFixup = true;
    installPhase = ''
      mkdir -p "$out"
      bsdtar -xf "$src" -C "$out" --strip-components=1 usr
    '';
    meta.platforms = [ "aarch64-linux" ];
  };

  mkDroidloom =
    {
      gapps ? false,
    }:
    pkgs.stdenv.mkDerivation {
      pname = if gapps then "droidloom-gapps" else "droidloom";
      inherit (droidloomRelease.runtime) version;
      srcs = map (name: pkgs.fetchurl { inherit (droidloomRelease.${name}) url hash; }) (
        [
          "runtime"
          "image"
        ]
        ++ lib.optional gapps "gapps"
      );
      nativeBuildInputs = with pkgs; [
        autoPatchelfHook
        libarchive
      ];
      buildInputs = with pkgs; [
        libdrm
        libgbm
        libgcc
        libxkbcommon
        pipewire
        wayland
      ];
      runtimeDependencies = with pkgs; [
        vulkan-loader
        wayland
      ];
      dontUnpack = true;
      dontStrip = true;
      dontPatchELF = true;
      dontPatchShebangs = true;
      dontAutoPatchelf = true;
      installPhase = ''
        runHook preInstall
        mkdir -p "$out"
        for archive in $srcs; do
          bsdtar -xf "$archive" -C "$out" --strip-components=1 usr
        done
        rm -rf "$out/share/libalpm"
        ln -s ${droidloomBase}/lib/droidloom/images/images/*.img "$out/lib/droidloom/images/images/"
        sed -i "s|/usr/bin/systemctl|${pkgs.systemd}/bin/systemctl|g; s|/usr/bin/env|${pkgs.coreutils}/bin/env|g; s|/usr/bin/|$out/bin/|g" \
          "$out"/lib/systemd/*/*.service
        runHook postInstall
      '';
      postFixup = ''
        autoPatchelf "$out/bin" "$out/lib/droidloom/droidloom-package-helper"
      '';
      meta = {
        description = "Android applications in native Wayland windows (aarch64 release)";
        homepage = "https://github.com/denialwm/droidloom";
        license = lib.licenses.gpl3Plus;
        mainProgram = "droidloomctl";
        platforms = [ "aarch64-linux" ];
      };
    };

  mkPhonewaveRust =
    {
      pname,
      subdir,
      description,
      nativeBuildInputs ? [ ],
      buildInputs ? [ ],
      postInstall ? "",
      postFixup ? "",
      cargoTestFlags ? [ ],
      doCheck ? true,
      license ? lib.licenses.mit,
    }:
    pkgs.rustPlatform.buildRustPackage {
      inherit
        pname
        nativeBuildInputs
        buildInputs
        postInstall
        postFixup
        cargoTestFlags
        doCheck
        ;
      version = phonewaveVersion;
      src = phonewaveSrc + "/${subdir}";
      cargoLock.lockFile = phonewaveSrc + "/${subdir}/Cargo.lock";
      meta = {
        inherit description license;
        homepage = "https://github.com/denialwm/phonewave";
        platforms = lib.platforms.linux;
      };
    };

  phonewave-gatekeeper = mkPhonewaveRust {
    pname = "phonewave-gatekeeper";
    subdir = "services/pin/phonewave-gatekeeper";
    description = "Software lock PIN provider for Denial Mobile and Droidloom";
    nativeBuildInputs = [ pkgs.patchelf ];
    postInstall = ''
      mkdir -p "$out/lib/phonewave-gatekeeper"
      mv "$out/bin/phonewave-gatekeeper" "$out/lib/phonewave-gatekeeper/phonewave-gatekeeper-worker"
      rmdir "$out/bin"
      install -Dm644 packaging/phonewave-gatekeeper.socket \
        "$out/lib/systemd/system/phonewave-gatekeeper.socket"
      install -Dm644 packaging/phonewave-gatekeeper@.service \
        "$out/lib/systemd/system/phonewave-gatekeeper@.service"
      substituteInPlace "$out/lib/systemd/system/phonewave-gatekeeper@.service" \
        --replace-fail '/usr/lib/phonewave-gatekeeper' "$out/lib/phonewave-gatekeeper"
      install -Dm644 packaging/phonewave-gatekeeper.sysusers \
        "$out/lib/sysusers.d/phonewave-gatekeeper.conf"
    '';
    postFixup = ''
      patchelf --add-rpath ${lib.makeLibraryPath [ pkgs.pam ]} \
        "$out/lib/phonewave-gatekeeper/phonewave-gatekeeper-worker"
    '';
  };

  hapticd = mkPhonewaveRust {
    pname = "hapticd";
    subdir = "services/haptics/hapticd";
    description = "D-Bus service for Linux force-feedback and sysfs vibration motors";
    nativeBuildInputs = [ pkgs.pkg-config ];
    buildInputs = [ pkgs.systemd ];
    # tests/dbus.rs spawns a session dbus-daemon that expects host machine-id/bus setup.
    cargoTestFlags = [ "--lib" ];
    postInstall = ''
      install -Dm644 packaging/hapticd.service "$out/lib/systemd/system/hapticd.service"
      install -Dm644 packaging/org.hapticd.service \
        "$out/share/dbus-1/system-services/org.hapticd.service"
      substituteInPlace \
        "$out/lib/systemd/system/hapticd.service" \
        "$out/share/dbus-1/system-services/org.hapticd.service" \
        --replace-fail '/usr/bin/hapticd' "$out/bin/hapticd"
      install -Dm644 packaging/org.hapticd.conf "$out/share/dbus-1/system.d/org.hapticd.conf"
      install -Dm644 packaging/70-hapticd-builtin.rules \
        "$out/lib/udev/rules.d/70-hapticd-builtin.rules"
    '';
  };

  steinerd = mkPhonewaveRust {
    pname = "steinerd";
    subdir = "services/sensors/steinerd";
    description = "Snapdragon Sensor Core D-Bus sensor service for Denial Mobile";
    license = with lib.licenses; [
      mit
      gpl3Plus
    ];
    postInstall = ''
      install -Dm644 packaging/steinerd.service "$out/lib/systemd/system/steinerd.service"
      install -Dm644 packaging/org.steinerd.service \
        "$out/share/dbus-1/system-services/org.steinerd.service"
      substituteInPlace \
        "$out/lib/systemd/system/steinerd.service" \
        "$out/share/dbus-1/system-services/org.steinerd.service" \
        --replace-fail '/usr/bin/steinerd' "$out/bin/steinerd"
      install -Dm644 packaging/org.steinerd.conf "$out/share/dbus-1/system.d/org.steinerd.conf"
      install -Dm644 packaging/70-steinerd-usf.rules \
        "$out/lib/udev/rules.d/70-steinerd-usf.rules"
    '';
  };

  battery-stats = mkPhonewaveRust {
    pname = "battery-stats";
    subdir = "services/power/battery-stats";
    description = "Per-state battery and hardware energy accounting daemon for Phonewave";
    postInstall = ''
      install -Dm644 packaging/battery-statsd.service \
        "$out/lib/systemd/system/battery-statsd.service"
      substituteInPlace "$out/lib/systemd/system/battery-statsd.service" \
        --replace-fail '/usr/bin/battery-statsd' "$out/bin/battery-statsd"
    '';
  };

  screen-record = mkPhonewaveRust {
    pname = "screen-record";
    subdir = "services/screen/screen-record";
    description = "GPU-scaled Wayland screen recorder for Denial Mobile";
    nativeBuildInputs = with pkgs; [
      makeWrapper
      patchelf
      pkg-config
    ];
    buildInputs = with pkgs; [
      libgbm
      wayland
    ];
    postFixup = ''
      patchelf --add-rpath ${
        lib.makeLibraryPath (
          with pkgs;
          [
            libgbm
            libglvnd
            wayland
          ]
        )
      } "$out/bin/screen-record"
      wrapProgram "$out/bin/screen-record" \
        --prefix PATH : ${lib.makeBinPath [ pkgs.ffmpeg ]}
    '';
  };

  weatherd = mkPhonewaveRust {
    pname = "weatherd";
    subdir = "services/weather/weatherd";
    description = "Session D-Bus weather provider for Denial backed by Open-Meteo";
    postInstall = ''
      install -Dm644 packaging/weatherd.service "$out/lib/systemd/user/weatherd.service"
      install -Dm644 packaging/org.denialwm.Weather.service \
        "$out/share/dbus-1/services/org.denialwm.Weather.service"
      substituteInPlace \
        "$out/lib/systemd/user/weatherd.service" \
        "$out/share/dbus-1/services/org.denialwm.Weather.service" \
        --replace-fail '/usr/bin/weatherd' "$out/bin/weatherd"
    '';
  };

  phonewave-pushd = mkPhonewaveRust {
    pname = "phonewave-pushd";
    subdir = "services/push/pushd";
    description = "UnifiedPush v2 session D-Bus distributor for Phonewave and Denial";
    # Spawning a private session dbus-daemon fails inside the Nix sandbox.
    cargoTestFlags = [
      "--"
      "--skip"
      "real_private_dbus_roundtrip"
    ];
    postInstall = ''
      install -Dm644 packaging/phonewave-pushd.service \
        "$out/lib/systemd/user/phonewave-pushd.service"
      install -Dm644 packaging/org.unifiedpush.Distributor.phonewave.service \
        "$out/share/dbus-1/services/org.unifiedpush.Distributor.phonewave.service"
      install -Dm644 packaging/org.denialwm.Push.service \
        "$out/share/dbus-1/services/org.denialwm.Push.service"
      substituteInPlace \
        "$out/lib/systemd/user/phonewave-pushd.service" \
        "$out/share/dbus-1/services/org.unifiedpush.Distributor.phonewave.service" \
        "$out/share/dbus-1/services/org.denialwm.Push.service" \
        --replace-fail '/usr/bin/phonewave-pushd' "$out/bin/phonewave-pushd"
    '';
  };

  aleph2 = pkgs.stdenv.mkDerivation {
    pname = "aleph2";
    version = phonewaveVersion;
    src = phonewaveSrc + "/services/cpu/aleph2";
    nativeBuildInputs = with pkgs; [
      bpftools
      llvmPackages.clang-unwrapped
      pkg-config
      xz
    ];
    buildInputs = with pkgs; [
      elfutils
      libbpf
      zlib
    ];
    hardeningDisable = [ "all" ];
    buildPhase = ''
      runHook preBuild
      mkdir -p build
      xz -dc include/vmlinux/arm64/vmlinux.h.xz > build/vmlinux.h
      clang -g -O2 -ffile-prefix-map="$PWD=." -mcpu=v3 -target bpf -D__TARGET_ARCH_arm64 -mlittle-endian \
        -Ibuild -Iinclude -Iinclude/bpf-compat -I${pkgs.libbpf}/include -I${pkgs.linuxHeaders}/include \
        -Wall -Wno-compare-distinct-pointer-types -Wno-microsoft-anon-tag -fms-extensions \
        -c src/aleph2.bpf.c -o build/aleph2.bpf.o
      bpftool gen object build/aleph2.linked.o build/aleph2.bpf.o
      bpftool gen skeleton build/aleph2.linked.o name aleph2 > build/aleph2.bpf.skel.h
      $CC -O2 -g -ffile-prefix-map="$PWD=." -Wall \
        -Ibuild -Iinclude -Isrc -o build/aleph2 src/aleph2.c -lbpf -lelf -lz -lpthread -lm
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      install -Dm755 build/aleph2 "$out/bin/aleph2"
      install -Dm644 packaging/aleph2.service "$out/lib/systemd/system/aleph2.service"
      substituteInPlace "$out/lib/systemd/system/aleph2.service" \
        --replace-fail '/usr/bin/aleph2' "$out/bin/aleph2"
      runHook postInstall
    '';
    meta = {
      description = "Frame-aware sched_ext CPU scheduler for Denial Mobile";
      homepage = "https://github.com/denialwm/phonewave";
      license = lib.licenses.gpl2Only;
      mainProgram = "aleph2";
      platforms = [ "aarch64-linux" ];
    };
  };
in
{
  inherit
    denial
    phonewave-gatekeeper
    hapticd
    steinerd
    battery-stats
    screen-record
    weatherd
    phonewave-pushd
    aleph2
    ;
  droidloom = mkDroidloom { gapps = false; };
  droidloom-gapps = mkDroidloom { gapps = true; };
}
