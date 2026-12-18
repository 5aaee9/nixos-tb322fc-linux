{
  inputs,
  self,
  pkgs,
}:

let
  lib = inputs.nixpkgs.lib;
  mkSystem =
    modules:
    lib.nixosSystem {
      modules = [
        self.nixosModules.default
        { system.stateVersion = "26.05"; }
      ]
      ++ modules;
    };

  denialOnly = mkSystem [ self.nixosModules.denial-mobile ];
  coexistGnome = mkSystem [
    self.nixosModules.gnome
    self.nixosModules.denial-mobile
  ];
  standalone = mkSystem [
    self.nixosModules.denial-mobile
    {
      y700.denialMobile = {
        sessionMode = "standalone";
        standaloneUser = "owner";
        droidloom.gapps = true;
      };
    }
  ];

  d = denialOnly.config;
  c = coexistGnome.config;
  s = standalone.config;

  evaluated =
    lib.mapAttrs
      (_: system: builtins.unsafeDiscardStringContext system.config.system.build.toplevel.drvPath)
      {
        inherit
          denialOnly
          coexistGnome
          standalone
          ;
      };
in
assert d.services.displayManager.gdm.enable;
assert lib.any (p: (p.pname or "") == "denial") d.services.displayManager.sessionPackages;
assert d.users.groups ? gatekeeper;
assert lib.elem "sockets.target" d.systemd.sockets.phonewave-gatekeeper.wantedBy;
assert lib.elem "multi-user.target" d.systemd.services.hapticd.wantedBy;
assert lib.elem "multi-user.target" d.systemd.services.steinerd.wantedBy;
assert lib.any (r: lib.hasInfix "/usr/lib/modules/%v/steinerd/top" r) d.systemd.tmpfiles.rules;
assert lib.elem "multi-user.target" d.systemd.services.hexagonrpcd-sensors.wantedBy;
assert lib.elem "sysinit.target" d.systemd.services.y700-firmware-extra.wantedBy;
assert d.hardware.bluetooth.enable;
assert lib.elem "multi-user.target" d.systemd.services.aleph2.wantedBy;
assert lib.elem "multi-user.target" d.systemd.services.battery-statsd.wantedBy;
assert lib.any (m: m.where == "/usr/lib/droidloom") d.systemd.mounts;
assert d.boot.kernel.sysctl."kernel.sched_util_clamp_min_rt_default" == 0;
assert d.powerManagement.cpuFreqGovernor == "schedutil";
assert c.services.displayManager.gdm.enable && c.services.desktopManager.gnome.enable;
assert !c.services.y700-power-key.enable;
assert d.services.logind.settings.Login.HandlePowerKey == "ignore";
assert c.services.logind.settings.Login.HandlePowerKey == "ignore";
assert
  !(lib.versionOlder pkgs.mesa.version "26.3")
  || lib.any (p: lib.hasInfix "mesa-turnip-lazy-memory-report" (toString p)) (
    d.hardware.graphics.package.patches or [ ]
  );
assert lib.any (p: (p.pname or "") == "denial") c.services.displayManager.sessionPackages;
assert lib.any (p: (p.pname or "") == "gnome-session") c.services.displayManager.sessionPackages;
assert !s.services.displayManager.gdm.enable;
assert !s.services.y700-power-key.enable;
assert s.systemd.services.denial.serviceConfig.User == "owner";
assert lib.any (m: lib.hasInfix "droidloom-gapps" m.what) s.systemd.mounts;
pkgs.runCommand "y700-denial-mobile-contracts"
  {
    receipt = builtins.toJSON evaluated;
    sessionConf = d.environment.etc."denial/session.conf".text;
  }
  ''
    printf '%s' "$sessionConf" | grep -Fx 'export DENIAL_SHELL_PROFILE=mobile'
    printf '%s' "$sessionConf" | grep -Fx 'export DENIAL_CPU_PLACEMENT=1'
    printf '%s' "$sessionConf" | grep -Fx 'export DENIAL_UI_CPU_MIN=256'
    printf '%s' "$sessionConf" | grep -Fx 'export DENIAL_GPU_HINTS=0'
    printf '%s\n' "$receipt" > "$out"
  ''
