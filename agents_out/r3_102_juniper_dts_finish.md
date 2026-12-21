# R3-102 — Juniper DTS/DTSI finish (continuation of R3-63)

Status: **DONE** — authored files compile with 0 errors in both the real kbuild flow (`make dtbs`) and the
manual cpp+dtc flow (dtc 1.4.4 and 1.8.1), and are semantically identical to stock juniper DTB+DTBO
(07.dtb + dtbo_0) after phandle renumbering. Repeated sections 4–8 are appended to
`agents_out/r3_63_juniper_dts.md` (each marked `R3-102 continuation:`).

Host-only work: phone untouched (stuck, no adb), nothing committed or pushed.

## Deliverables

| file | size | sha256 | what |
|---|---|---|---|
| `agents_out/_r3_102/out/trinket-juniper.dtsi` (= `_r3_63/dts/`) | 21,067 B | `c736a572…98693d` | base delta vs ginkgo `trinket.dtsi` (see R3-63 §4) |
| `agents_out/_r3_102/out/trinket-juniper.dts` (= `_r3_63/dts/`) | 877 B | `244c57c7…413d3` | static merged DTS (option a): trinket.dtsi + base delta + overlay payload |
| `agents_out/_r3_102/out/trinket-juniper-overlay.dtsi` (= `_r3_63/dts/`) | 149,813 B | `3444d7f5…a9ed8` | static-merge overlay payload (41 fragments) |
| `agents_out/_r3_102/out/trinket-juniper-overlay-body.dtsi` (= `_r3_63/dts/`) | 149,234 B | `fa5be7da…6575` | pristine stock overlay body |
| `agents_out/_r3_102/out/trinket-juniper-overlay.dts` (= `_r3_63/dts/`) | 203 B | `3c1b80dd…91354` | `/plugin/` overlay wrapper (option b) |
| `agents_out/_r3_102/out/qcom-Makefile-juniper.patch` (= `_r3_63/dts/`) | 984 B | `10212cc0…895b` | 3-hunk patch for `arch/arm64/boot/dts/qcom/Makefile` (dtb + dtbo branch) |
| `agents_out/_r3_102/out/SHA256SUMS.txt` | | | all source + compiled-blob hashes |
| `agents_out/_r3_102/out/kbuild_make_dtbs_summary.txt` | | | make dtbs result summary |
| `agents_out/_r3_102/build/semdiff2_*.txt` | 200–990 B | | diff results (`vs ref_merged`, `vs f15`, `base_only vs 07`, kbuild) |

Full sha256 values are in `out/SHA256SUMS.txt`. `trinket-juniper.dtsi` was replaced with the final
version (the 17,354 B draft from R3-63 was superseded — several remaining diffs fixed, see below).

## Compile results

Kernel cpp flow: `cpp -nostdinc -I arch/arm64/boot/dts/qcom -I include -I include/uapi -I arch/arm64/include
-undef -D__DTS__ -x assembler-with-cpp -P` then `dtc -@ -I dts -O dtb`:

| build | size | sha256 | result |
|---|---|---|---|
| manual, in-tree dtc 1.4.4 -@ (`trinket-juniper-144.dtb`) | 437,201 B | `17f4f20a…302362d` | rc=0, 110 warnings, 0 errors |
| manual, dtc 1.8.1 -@ (`trinket-juniper-181.dtb`) | 420,075 B | `862efeca…65c2` | rc=0, 164 warnings, 0 errors |
| **kbuild** `make dtbs` (scripts/dtc in-tree 1.4.4, no -@) | 351,510 B | `1c69fb77…b74fb3` | rc=0, 0 errors |
| overlay `/plugin/`, dtc 1.8.1 -@ (`trinket-juniper-overlay.dtbo`) | 117,904 B | `bd53e016…e86179` | **byte-identical to stock dtbo_0** |
| base-only (trinket.dtsi + base delta), dtc 1.8.1 -@ | 336,467 B | `be63b6cc…79bd8` | rc=0, 131 warnings, 0 errors |

`make dtbs` (O=/root/r3_102/out, `.config` from /root/r3_79/juniper_defconfig, r3_79 clang env):
olddefconfig rc=0, dtbs rc=0, log 322 lines / 0 ERROR / 204 Warning lines (pre-existing style warnings);
built all 8 trinket dtbs incl. `trinket-juniper.dtb`. **HOSTCFLAGS must be passed on the make command
line** (as R3-79 did): top Makefile overrides env HOSTCFLAGS and without `-fcommon` host `scripts/dtc`
fails to link (`multiple definition of yylloc`).

## Diff vs stock reference (07.dtb base + dtbo_0 overlay)

Reference built with `fdtoverlay` from a locally patched libfdt 1.8.1 (`/root/r3_102/dtc-src`) because stock
fdtoverlay refuses stock dtbo_0 (two libfdt bugs, see below). Semantic diff (`scripts/semdiff2.py`,
phandles mapped by index-of-diff heuristic): **1161 phandle-only prop diffs skipped**, node counts
2458 vs 2458.

| comparison | only-A | only-B | props-changed |
|---|---|---|---|
| final 1.8.1 dtb vs `ref_merged.dtb` | 0 | 0 | 1 node (`/soc/msm_cdc_pinctrl_pri` status) — **ref artifact** |
| final 1.8.1 dtb vs `ref_merged_f15.dtb` | 0 | 0 | **0** |
| final 1.4.4 dtb vs `ref_merged_f15.dtb` | 0 | 0 | **0** |
| kbuild dtb vs `ref_merged_f15.dtb` | `/__symbols__` (no -@ in kbuild) | 0 | 0 |
| base-only dtb vs stock `07.dtb` | 0 | 0 | 2 nodes (12 overlay-supplied charger/battery props, values equal) |

Remaining differences (all non-semantic, fully enumerated):
1. `ref_merged.dtb` lacks `status = "ok"` on `/soc/msm_cdc_pinctrl_pri`. The node is created by stock
   overlay fragment@16 (`cdc_pri_mi2s_gpios: msm_cdc_pinctrl_pri`) and fragment@15 sets `status="ok"`;
   fragment@15 targets an overlay-local label, so the patched fdtoverlay skips it. Our build has it
   (static merge applies fragment@15 after fragment@16). With that one prop added to the ref
   (`ref_merged_f15.dtb`) the diff is 0/0/0. (Absent status is "okay" in Linux anyway.)
2. Phandle numbering differs (1161 props, all arrays whose only diff cells are phandles; skipped by tool).
3. kbuild dtb has no `/__symbols__` node because kbuild's `cmd_dtc` does not pass `-@` in this tree.
4. kbuild/manual dtc warning counts differ (110 / 164) — all pre-existing style warnings; 0 errors.

## Fixes made in this continuation (all verified by the rebuild)

- Base label reuse: removed `pil_ipa_fw_mem_juniper` hack -> `pil_ipa_fw_mem`, added `pil_ipa_gsi_mem`,
  `pil_gpu_mem`; `/__symbols__` now byte-equal to stock.
- `vbmeta.parts` order -> "vbmeta,boot,recovery,system,vendor,dtbo".
- `&pmi632_charger`: `/delete-property/ qcom,dc-icl-ua`.
- `qupv3_se5_spi_pins`: restore gpio24 in active mux/config + sleep mux/configs.
- `qupv3_se8_spi_sleep/configs`: bias-disable (drop bias-pull-down/output-low).
- Moved `cam_sensor_mclk3_active/suspend` out of `fpc_reset_int` (ginkgo brace typo) to tlmm top level.
- Moved `pri_i2s_data0/1` under `pri_i2s_sck_ws` and swapped to stock pin content (data0=gpio116
  input-enable, data1=gpio115 output-high).
- Two-block dtc pattern needed for both moves (delete labels + re-add in a later, separate `&tlmm` block);
  same-block delete+re-add leaves the label deleted (dtc prepends subnodes inside a block).

## Reference generation notes (libfdt patches in /root/r3_102/dtc-src)

1. `libfdt/fdt_ro.c`: `fdt_nodename_eq_` @-suffix shadowing — looking up `qcom,dsi-display` matched
   sibling `qcom,dsi-display@0` during the `__local_fixups__` walk -> fixed with two-pass exact-name-first
   subnode lookup.
2. `libfdt/fdt_overlay.c`: fragment whose `target` is an overlay-local node (fragment@15 ->
   `cdc_pri_mi2s_gpios`) returns NOTFOUND in `overlay_merge` -> skip it (no-op).

## Open points (not blocking)

- No hardware test (phone stuck). Flash/boot open point: static merged dtb keeps stock base root ids
  (`qcom,msm-id <394 0x10000>`, `qcom,board-id <0 0>`) while the stock dtbo partition still has dtbo_0
  (`<394 0>`, `<11 0>`); if ABL re-selects and re-applies dtbo_0 on our already-merged dtb it would be
  double-applied. Options: blank dtbo, option (b) with base-only dtb + (byte-identical) dtbo, or a
  non-matching board-id. ABL overlay-selection logic not checked here.
- Option (b) (overlay build): documented in R3-63 §5; needs CONFIG_BUILD_ARM64_DT_OVERLAY=y, base-only
  DTS built with -@, external dtc 1.8.1 (`/root/r3_102/dtc-src/dtc`), Makefile patch already covers it.
- `/root/r3_79/src` hygiene: the initial Makefile edit propagated through the `cp -al` hardlink; restored
  pristine (git status for the qcom dts dir clean, patch dry-run rc=0), r3_102 now has its own inode
  (`scripts/restore_r3_79_makefile.sh`).

## Artifact index

- Authored files + patch: `agents_out/_r3_102/out/` (mirrored in `agents_out/_r3_63/dts/`).
- Diff results: `agents_out/_r3_102/build/` (semdiff2_*.txt only, small).
- Scripts: `agents_out/_r3_102/scripts/` — `apply_and_build.sh` (cpp+dtc both versions), `semdiff2.py`,
  `make_dtbs_test.sh`, `test_base_only.sh`, `make_ref_f15.sh`, `export_and_clean.sh`,
  `restore_r3_79_makefile.sh`, `test_two_block_move.sh`.
- WSL-side blobs (not exported): `/root/r3_102/build/{trinket-juniper-144.dtb,trinket-juniper-181.dtb,
  trinket-juniper-overlay.dtbo,trinket-juniper-base-test-181.dtb,ref_merged_f15.dtb}`,
  `/root/r3_102/ref_merged.dtb`, `/root/r3_102/out/arch/arm64/boot/dts/qcom/trinket-juniper.dtb`.
- Report continuation: `agents_out/r3_63_juniper_dts.md` §4–§8.
