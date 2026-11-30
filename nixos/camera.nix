{
  config,
  lib,
  pkgs,
  ...
}:

let
  patchedLibcamera = pkgs.libcamera.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./patches/libcamera-tb322fc.patch ];
  });
  patchedPipewire = pkgs.pipewire.override { libcamera = patchedLibcamera; };
  dmaHeapUdevRules = pkgs.writeTextDir "lib/udev/rules.d/70-libcamera-dma-heap.rules" (
    builtins.readFile ../vendor/tb322fc-linux/rootfs/camera/70-libcamera-dma-heap.rules
  );
in
{
  options.y700.camera = {
    patchLibcamera = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Patch libcamera with TB322FC s5kjns/gc08a8 sensor metadata and idle lens power-off.";
    };
  };

  config = {
    # Install at priority 70 (before 73-seat-late.rules) so TAG+="uaccess"
    # grants the active desktop session access to /dev/dma_heap/system.
    services.udev.packages = [ dmaHeapUdevRules ];

    services.pipewire = lib.mkIf (config.services.pipewire.enable && config.y700.camera.patchLibcamera) {
      package = lib.mkDefault patchedPipewire;
      wireplumber.package = lib.mkIf config.services.pipewire.wireplumber.enable (
        lib.mkDefault (pkgs.wireplumber.override { pipewire = patchedPipewire; })
      );
    };
  };
}
