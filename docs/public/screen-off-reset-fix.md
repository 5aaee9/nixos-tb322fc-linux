# Screen-off hard reset fix

The installed tablet no longer hard-resets when the screen turns off.

## Root cause

The stock ABL handoff device tree marks `adsp-rpc-remote-heap` as
`status = "disabled"`, while the mainline `sm8750.dtsi` fastrpc node
references that heap as its memory-region. The disabled shared-dma-pool
leaves the ADSP remote heap unresolved and breaks ADSP/panel power
sequencing: the SoC locks up when the screen turns off and the watchdog
hard-resets the tablet.

## Fix

The RAM UEFI provider (`vendor/tb322fc-linux/uefi/memory.c`) re-enables the
heap in the OS handoff device tree during board setup
(`disabled` !’ `okay`). Verified on the installed system:

- `/proc/device-tree/reserved-memory/adsp-rpc-remote-heap/status` = `okay`
- three screen blank/unblank cycles keep the same boot id
- `echo mem > /sys/power/state` (s2idle) completes without reset or link loss

`systemctl suspend` is disabled by the desktop configuration; use the
kernel-native `/sys/power/state` path when testing suspend directly.

## AVB signing is required before installation

A self-built boot image without an AVB footer fails chainload and falls back
to fastboot. Sign it with the testkey template using
`tools/sign-boot-avb.py` before flashing. The template must be a boot image
that is itself testkey-signed (the device's slot-b boot image, public key
sha1 `2597c218aae470a130f61162feaae70afd97f011`); the stock slot-a boot
vbmeta parameters are not the right template. The signing script enforces
that the signed key fingerprint matches the template fingerprint.

`fastboot boot` does not accept the 96 MiB installable images (Load Error):
they must be flashed and chainloaded. Only the RAM trial format is suitable
for `fastboot boot`.

## Reaching fastboot without buttons

`reboot bootloader` works from the installed Linux session through the
Qualcomm nvmem reboot-mode channel (PMIC SDAM reboot reason,
mode-bootloader). No physical key combination is needed.

The running Linux maps boot partitions read-only, so `dd` into the boot
partition fails with `Operation not permitted` even after
`blockdev --setrw`. Flashing must go through fastboot.

## Built-in DTB remains rejected

`CONFIG_BUILTIN_DTB=y` overrides the EFI handoff device tree and produces a
grey screen in this chain. The build-time contract in
`tools/build-efi-generation.py` keeps it forbidden.

