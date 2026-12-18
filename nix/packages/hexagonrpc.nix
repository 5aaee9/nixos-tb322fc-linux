{ pkgs, inputs }:

pkgs.stdenv.mkDerivation {
  pname = "hexagonrpc";
  version = "0-unstable-2026-09-14";

  src = inputs.hexagonrpc-src;
  patches = [ ../../vendor/tb322fc-linux/patches/hexagonrpc.patch ];

  nativeBuildInputs = [
    pkgs.meson
    pkgs.ninja
    pkgs.pkg-config
    pkgs.python3
  ];

  doCheck = true;

  meta = with pkgs.lib; {
    description = "Qualcomm Hexagon FastRPC userspace listener and ADSP sensor filesystem daemon";
    homepage = "https://github.com/linux-msm/hexagonrpc";
    license = licenses.gpl3Plus;
    platforms = platforms.linux;
    mainProgram = "hexagonrpcd";
  };
}
