# Maintained kernel patches

Kernel builds fetch the official Linux repository and apply the ordered
`kernel.patches` list in `../../sources.json`. The third-party device fork is
not a build input. Linux source remains an external, pinned upstream input;
downloaded checkouts are not committed to this repository.

## Baseline and provenance

- Upstream: official Linux 7.2.15 (`stable/linux`), commit
  `497791a0a96b866d90add64041c47acdff49cae6`.
- Upstream source tree: `75784224530ba7f3e44021466d16fe2646c8b9e2`.
- Current patched source tree: `f2b70a864c547bae24e24551c162c27f1fae81e7`.
- Patch stack: 91 ordered commits (`0001`..`0091`):
  - `0001`..`0082` rebased cleanly from
    `h0cheung/tb322fc-linux-kernel@v7.2.8-elden`
    (`bf96c3d4048973298ede78487177c6f1b4f6bc0f`) onto official `v7.2.15`.
  - `0083`..`0090` ported from `denialwm/linux-perpetua@perpetua/v7.3` for
    Denial Mobile and Droidloom support: Binder freezer PID-namespace
    translation, Adreno fence-deadline rollover and step-OPP boost, DPU CTM
    sign/row-order/DSPP reservation fixes, and `qcom_battmgr` GLINK detach
    safety + `charge_behaviour` (`inhibit-charge`) bypass charging.
  - `0091` fixes `qcom-iris` system error / watchdog recovery by resuming
    runtime PM before `iris_core_init()` in `iris_sys_error_handler()`,
    reinitializing `core_init_done`, and canceling pending error work in
    `iris_remove()`.
- Original device commit:
  `GEEKiDoS/linux@b0c05eb72e10140f87efd0e499ad840e6c3e6975` (retaining Pengyu
  Luo's board bring-up work and subsequent community hardware fixes including
  WCD9395 audio/mic capture, AW99706 display blanking, 165 Hz preferred mode,
  IRIS video codec, Adreno GMU/DPU/DSI fixes, ath12k/WCN7861 fixes, dual-port
  USB-C/DWC3 handover fixes, CPU/GPU thermal cooling, battery/PMIC watchdog,
  and SM8750 PSCI reboot reasons).

All patches retain their original authors, dates, commit messages, sign-offs,
and attribution. Current NixOS acceptance is recorded separately in
[the target status](../../../../docs/public/status.md).

This import keeps the complete tested board and driver dependencies together.
It does not add firmware/calibration payloads. Reproducing the exact source
tree is the acceptance criterion for this packaging change. It does not promise
byte-identical images across different toolchains, build metadata or Git
histories.

## Making a change

1. Use a separate development checkout of the pinned official base. Apply
   this directory's patches in manifest order, using `git am` to preserve
   their authors when preparing additional commits.
2. Make one focused commit per hardware fix. Preserve attribution and avoid
   unrelated cleanup in the imported baseline.
3. Export each new commit with `git format-patch --full-index --binary`.
   Add its numbered patch path to `kernel.patches` in `sources.json`.
4. Update `kernel.tree` to the final `git write-tree` value. When changing the
   upstream base, update `kernel.commit` and `kernel.base_tree` as well.
5. Verify a fresh fetch, build a separate image and complete the appropriate
   RAM-only `fastboot boot` regressions before marking changed behavior tested.

The production fetcher uses `git apply --index` and leaves HEAD at the pinned
upstream commit. Staged changes in that generated checkout are expected.
The build scripts verify its full index tree and reject unstaged changes.
Existing source directories are never reset automatically.

When upstream provides equivalent support, remove the corresponding local
patch after checking the resulting source and target behavior. The initial
aggregate patch may need to be split by subsystem during that rebase.

Run the repository checks from `vendor/tb322fc-linux`:

```sh
python3 scripts/check.py
python3 scripts/test-fetch-sources.py
```
