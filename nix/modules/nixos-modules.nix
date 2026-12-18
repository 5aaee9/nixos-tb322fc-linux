{ self, inputs, ... }:

{
  flake.nixosModules = {
    managed-kernel = { pkgs, ... }: {
      y700.useKernelPackages = true;
      boot.kernelPackages = pkgs.linuxPackagesFor (import ../packages/managed-kernel.nix {
        inherit pkgs;
        src = inputs.kernel-src;
        firmware = self.packages.${pkgs.stdenv.hostPlatform.system}.firmware;
      });
    };
    default = { lib, pkgs, ... }: {
      imports = [ ../../nixos/y700.nix ];
      y700.audioTopology = lib.mkDefault self.packages.${pkgs.stdenv.buildPlatform.system}.audio-topology;
      y700.hexagonrpc.package = lib.mkDefault self.packages.${pkgs.stdenv.hostPlatform.system}.hexagonrpc;
    };
    y700 = { lib, pkgs, ... }: {
      imports = [ ../../nixos/y700.nix ];
      y700.audioTopology = lib.mkDefault self.packages.${pkgs.stdenv.buildPlatform.system}.audio-topology;
      y700.hexagonrpc.package = lib.mkDefault self.packages.${pkgs.stdenv.hostPlatform.system}.hexagonrpc;
    };
    gnome = ../../nixos/gnome.nix;
    denial-mobile =
      { lib, pkgs, ... }:
      let
        denialPkgs = import ../packages/denial-mobile.nix { inherit pkgs inputs; };
      in
      {
        imports = [ ../../nixos/denial-mobile.nix ];
        y700.denialMobile = {
          package = lib.mkDefault denialPkgs.denial;
          gatekeeper.package = lib.mkDefault denialPkgs.phonewave-gatekeeper;
          haptics.package = lib.mkDefault denialPkgs.hapticd;
          sensors.package = lib.mkDefault denialPkgs.steinerd;
          aleph2.package = lib.mkDefault denialPkgs.aleph2;
          batteryStats.package = lib.mkDefault denialPkgs.battery-stats;
          screenRecord.package = lib.mkDefault denialPkgs.screen-record;
          weather.package = lib.mkDefault denialPkgs.weatherd;
          push.package = lib.mkDefault denialPkgs.phonewave-pushd;
          droidloom = {
            package = lib.mkDefault denialPkgs.droidloom;
            gappsPackage = lib.mkDefault denialPkgs.droidloom-gapps;
          };
        };
      };
    # The old desktop export also included development account/USB policy.
    # Keep its name, but require consumers to opt into diagnostics separately.
    desktop = ../../nixos/gnome.nix;
    hardware = ../../nixos/hardware.nix;
    device = { lib, pkgs, ... }: {
      imports = [ ../../nixos/device.nix ];
      y700.audioTopology = lib.mkDefault self.packages.${pkgs.stdenv.buildPlatform.system}.audio-topology;
      y700.hexagonrpc.package = lib.mkDefault self.packages.${pkgs.stdenv.hostPlatform.system}.hexagonrpc;
    };
    development = ../../nixos/development.nix;
    power-key = ../../nixos/power-key.nix;
    usb-nbd = ../../nixos/usb-nbd.nix;
    persistent = ../../nixos/persistent.nix;
    generation-boot = { lib, pkgs, ... }: {
      imports = [ ../../nixos/generation-boot.nix ];
      y700.generationBoot = {
        artifacts = lib.mkDefault self.packages.${pkgs.stdenv.hostPlatform.system}.generation-boot-artifacts;
        installer = lib.mkDefault self.packages.${pkgs.stdenv.hostPlatform.system}.generation-boot-installer;
      };
    };
  };
}
