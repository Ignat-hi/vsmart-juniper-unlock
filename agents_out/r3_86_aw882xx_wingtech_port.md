# R3-86 — aw882xx smart PA + Wingtech hardware-info drivers port into juniper kernel

Status: COMPLETE (port, integration, full `make -j20 all` rc=0, symbol/CRC/string checks, ABI gate, artifacts exported).

## 1. What was done (summary)

- Ported the Awinic `aw882xx` smart-PA codec driver (source: R3-58 port = Awinic v0.2.0, GPL v2, Nick Li —
  it already carries both the <4.19 `snd_soc_codec` and >=4.19 `snd_soc_component` paths; it was not in
  ginkgo-q-oss `82e7d595` at all) into `sound/soc/codecs/aw882xx/`, built-in via `CONFIG_SND_SOC_AW882XX=y`.
- Ported the Wingtech hardware-info stack (`hardware_info.c` / `/dev/hardwareinfo` ioctl ABI,
  exported `hardwareinfo_set_prop`, `show_boardinfo`, `hardwareinfo_items`/`hardwareinfo_name`, globals
  `Lcm_name`/`Sar_name`/`board_id`/`hardware_id`) matching the stock juniper vmlinux disassembly 1:1
  (ioctl numbers, 29-element name table, string lengths, "Qualcomm" quirk for BT/WIFI/GPS/FM, the
  literal `BOARD_IDHARDWARE_ID` concat quirk of the last items entry, error returns -EINVAL/-ENODEV).
- Ported the stock proinfo `sn` sysfs driver (`proinfo_new.c`, `platform_device_register_full` +
  `root_device_register("proinfo")` + single `sn` attribute) plus its UFS partition helpers
  (`partition_rw.c/.h` with `ufs_partition_rw`/`ufs_disk_partition`, `oem_new_partition.c/.h`).
- Added the stock UFS-disk registry hooks in `drivers/scsi/sd.c` (`ufs_disk[]`, `ufs_disk_count`,
  `ufs_disk_partition = gd` for "sda") and the stock `board_id=` / `hwversion=` cmdline parsers in
  `drivers/input/misc/qpnp-power-on.c` (`probe_board_and_set`, `probe_hardware_and_set`).
- Integrated via Kconfig/Makefile edits, defconfig fragment (`CONFIG_SND_SOC_AW882XX=y`,
  `CONFIG_WINGTECH_HARDWARE_INFO=y`), added `EXPORT_SYMBOL`s so all four stock CRCs match exactly:
  `module_layout 0x28758ded`, `hardwareinfo_set_prop 0x8124e3e6` (GPL),
  `ufs_partition_rw 0xf0060010`, `tid_hardware_info_get 0x258000b3`.
- Full build in `/root/r3_86/src` (copy of `/root/r3_79/src`): `make -j20 all` exit code 0
  (`logs/build.rc` = 0), `Image.gz` 11,056,201 B, `System.map` 4,777,925 B.

## 2. Stock juniper vs ginkgo 4.14.117 (gap analysis — evidence from stock vmlinux ELF / Module.symvers)

Stock (`root/firmware/vmlinux_a5.elf` + `root/dump/Module.symvers.juniper`):
- **aw882xx**: NOT built into stock vmlinux. Stock ships a vendor module
  `vendor/lib/modules/audio_aw882xx.ko` (module name `aw882xx_dlkm`, version v0.1.17) that imports
  techpack audio symbols (`afe_get_topology`, `aw_send_afe_*_apr`). There is no aw882xx source in ginkgo.
- **hardwareinfo**: built-in misc device `/dev/hardwareinfo` (ioctl 0xC04048nn set), platform driver
  `boardinfo` compatible `"wt:boardinfo"` (sysfs `boardinfo`), exports `hardwareinfo_set_prop` (GPL, CRC
  0x8124e3e6), `tid_hardware_info_get` (CRC 0x258000b3, strong prototype
  `int tid_hardware_info_get(char *buf, size_t size)` implemented in touch-info.c), `ufs_partition_rw`
  (CRC 0xf0060010); globals `Lcm_name`, `Sar_name`, `board_id`, `hardware_id`; 25-entry
  `hardwareinfo_items` (last entry is the literal concat `"BOARD_IDHARDWARE_ID"`), `hardwareinfo_name`
  (29 x 64), `show_boardinfo`, `boardinfo_probe/remove`.
- **proinfo**: sysfs `sn` attribute only, on `root_device_register("proinfo")` with a
  `platform_device_register_full({name="proinfo", id=-1})` ("proinfo" platform driver). Uses
  `ufs_partition_rw` (not emmc). Helpers `oem_offset_get_new`,
  `emmc_partition_read_oem_version2`/`emmc_partition_write_oem_version2` keep their names but call
  `ufs_partition_rw`; statics `.tmp_buf`; printk prefix `[ufs_partition]`.
- **sd.c UFS hooks**: global `struct gendisk *ufs_disk[8]` (+ count), appended after
  `sd_format_disk_name` success (`if (ufs_disk_count <= 7) ufs_disk[ufs_disk_count++] = gd;`);
  `ufs_disk_partition = gd` for `"sda"` after `async_schedule_domain(...)`.
- **qpnp-power-on**: non-static `probe_board_and_set()` / `probe_hardware_and_set()` called in
  `qpnp_pon_probe` after `qpnp_pon_debugfs_init(pon)`, parsing `saved_command_line` for `board_id=`
  (max 13 chars, error `board id len too long!` / `board id not define!`) and `hwversion=`
  (max <16, `hardware id len too long!` / `hardware id not define!`), strlcpy into extern
  `board_id` / `hardware_id` (64-byte arrays).
- **wt_sys / bootloader log / boot reason**: stock config has `CONFIG_WT_SYSTEM`,
  `CONFIG_WT_BOOTLOADER_LOG`, `CONFIG_WT_BOOT_REASON` all unset; stock vmlinux has no wt_sys driver.
  Not ported (not present in stock).
- **touch-info.c / tid_hardware_info_get**: stock strong implementation lives in touch-info.c (not in
  scope, same as R3-79/R3-58 decision); our `hardware_info.c` now provides the same non-weak
  `size_t` signature and `EXPORT_SYMBOL` so the CRC matches stock 0x258000b3.

ginkgo-q-oss `82e7d595` + R3-79 baseline: none of the above drivers exist (`aw882xx`, hardware_info,
proinfo_new, oem_new_partition, partition_rw, ufs_disk hooks, qpnp board/hwversion parsers all absent).

## 3. Files ported (staged canonical copy in `agents_out/_r3_86/port/`, applied to `/root/r3_86/src`)

New files:
- `sound/soc/codecs/aw882xx/aw882xx.c`, `aw882xx.h`, `aw882xx_reg.h`, `awinic_cali.c`, `awinic_cali.h`,
  `awinic_monitor.c`, `awinic_monitor.h`, `Kbuild`, `Makefile`, `Android.mk`
  - Source: Awinic v0.2.0 as carried in `/root/r3_58/port` (GPL v2, Nick Li; upstream Awinic
    aw882xx_dlkm). `awinic_cali.h`: `AWINIC_ADSP_ENABLE` commented out (techpack audio is absent in
    ginkgo -> calibration/ADSP functions fall back to the static stubs for `afe_get_topology` /
    `aw_send_afe_*_apr` in aw882xx.c).
  - Both `<4.19` `snd_soc_codec` and `>=4.19` `snd_soc_component` code paths kept; 4.14 uses the codec path.
  - `Kbuild`/`Makefile`: `snd-soc-aw882xx-objs := aw882xx.o awinic_cali.o awinic_monitor.o`;
    `obj-$(CONFIG_SND_SOC_AW882XX) += snd-soc-aw882xx.o`. Note: the source tree's kbuild only looks at
    `Makefile` (Kbuild kept for Android/GKI parity), so both were written identically.
- `include/linux/hardware_info.h` — 29-item enum + ioctl macros + externs, matching stock numbering.
- `drivers/misc/hardware_info.c` — stock-matched `/dev/hardwareinfo` (misc device), 29-name table,
  `hardwareinfo_items` (25 entries, trailing literal `"BOARD_IDHARDWARE_ID"`), ioctl map 0x01..0x86,
  `show_boardinfo` ("Qualcomm" for BT/WIFI/GPS/FM indices 8/9/15/16), sysfs `boardinfo`, platform
  driver `"wt:boardinfo"`, `hardwareinfo_set_prop` (EXPORT_SYMBOL_GPL), non-weak
  `tid_hardware_info_get(char *buf, size_t size)` + EXPORT_SYMBOL (fallback string
  "touch info interface is not ready\n"), smartpa ioctl 0x40 prints `smartpa get ic` and returns `AW88258`.
- `drivers/misc/partition_rw.c/.h` — `ufs_partition_rw`, global `ufs_disk_partition`, stock
  `[ufs_partition]` log strings.
- `drivers/misc/oem_new_partition.c/.h` — `oem_offset_get_new`, `emmc_partition_*_oem_version2`
  (names kept, now call `ufs_partition_rw`).
- `drivers/misc/proinfo_new.c` — trimmed to stock scope: only `sn` sysfs attr on root_device
  "proinfo", platform device + driver "proinfo", error unwind, module init/exit.

Modified existing files (only these 6; none belong to the R3-79 24-file baseline):
- `sound/soc/codecs/Kconfig` — `config SND_SOC_AW882XX` tristate, depends on I2C.
- `sound/soc/codecs/Makefile` — `obj-$(CONFIG_SND_SOC_AW882XX) += aw882xx/`.
- `drivers/misc/Kconfig` — `config WINGTECH_HARDWARE_INFO` bool, depends on OF.
- `drivers/misc/Makefile` — `obj-$(CONFIG_WINGTECH_HARDWARE_INFO) += hardware_info.o proinfo_new.o
  oem_new_partition.o partition_rw.o`.
- `drivers/scsi/sd.c` — `#ifdef CONFIG_WINGTECH_HARDWARE_INFO`-style guarded globals `ufs_disk[8]`,
  count, append after `sd_format_disk_name`, `ufs_disk_partition = gd` for `"sda"`.
- `drivers/input/misc/qpnp-power-on.c` — guarded `probe_board_and_set` / `probe_hardware_and_set`
  (NULL-safe end pointer), called in `qpnp_pon_probe` after `qpnp_pon_debugfs_init(pon)`.

## 4. Integration steps into the R3-108/R3-103 (ginkgo 4.14.117) tree

Work was built in `/root/r3_86/src` = copy of R3-79 baseline (`/root/r3_79/src`, ginkgo-q-oss
`82e7d595` + 24-file touch/NFC patch). To apply into any ginkgo-derived tree (R3-108/R3-103):

1. Copy the new files from `agents_out/_r3_86/port/` into the same relative paths in the tree
   (`sound/soc/codecs/aw882xx/*`, `drivers/misc/{hardware_info.c,proinfo_new.c,oem_new_partition.c,
   oem_new_partition.h,partition_rw.c,partition_rw.h}`, `include/linux/hardware_info.h`).
2. Apply the 6 existing-file edits — either `git apply r3_86_delta.patch` (delta vs R3-79 baseline;
   verified with `git apply --reverse --check` OK in our tree) or run `apply_integration.py` against
   the tree root (it asserts each anchor before editing; note a harmless stray dead assignment
   `a2 = ...` immediately overwritten). If the target tree differs, `r3_86_combined.patch` contains
   the full diff vs ginkgo HEAD `82e7d595` (24 R3-79 files + our delta) for reference.
3. Defconfig additions (already in exported `juniper_defconfig`, resolved config in `resolved.config`):
   ```
   CONFIG_SND_SOC_AW882XX=y
   CONFIG_WINGTECH_HARDWARE_INFO=y
   ```
   `CONFIG_SND_SOC=y`, `CONFIG_I2C=y` must be enabled (they are in R3-79 config); `CONFIG_MODULE_SIG_FORCE`
   stays unset; `CONFIG_BUILD_ARM64_DT_OVERLAY` unset (same as R3-79).
4. Run `olddefconfig` then `make -j20 all` with R3-79's clang12 env (`/root/r3_79/env_clang12_android.sh`,
   scripts `build.sh` / `config.sh` exported in `agents_out/_r3_86/`).
5. Hazard seen: a concurrent agent had modified `/root/r3_79/src/arch/arm64/boot/dts/qcom/Makefile`
   at 17:06 (adding trinket-juniper dtb/dtbo without the .dts files) which broke `make all` dtbs.
   That edit was NOT part of R3-79's baseline patch; it was reverted in `/root/r3_86/src`
   (`git checkout -- arch/arm64/boot/dts/qcom/Makefile`). `/root/r3_79` itself was not touched.
   Before integrating, check that Makefile is clean.

## 5. Build and verification evidence

- Full build `/root/r3_86/build.sh` (sources `env_clang12_android.sh`, `make -j20 O=/root/r3_86/out
  ARCH=arm64 ... all`): **rc=0** (`/root/r3_86/logs/build.rc` = 0; `logs/build.log` captured; incremental
  rebuild after the tid prototype fix also rc=0).
- Exported CRCs (`/root/r3_86/out/Module.symvers`, all match stock `Module.symvers.juniper`):
  - `0x28758ded module_layout vmlinux EXPORT_SYMBOL` (stock 0x28758ded) — MATCH
  - `0x8124e3e6 hardwareinfo_set_prop vmlinux EXPORT_SYMBOL_GPL` — MATCH
  - `0xf0060010 ufs_partition_rw vmlinux EXPORT_SYMBOL` — MATCH
  - `0x258000b3 tid_hardware_info_get vmlinux EXPORT_SYMBOL` — MATCH
    (fixed from 0xd522e548/0x7d401d30 by making it non-weak `size_t`, like stock touch-info.c)
- `System.map` symbols present (addresses in `out/System.map`): `T hardwareinfo_set_prop`
  0xffffff8008801e28, `T tid_hardware_info_get` 0xffffff8008801e60, `t hardwareinfo_ioctl`,
  `t boardinfo_probe/remove`, `t show_boardinfo`, `t proinfo_sn_show/store`, `T oem_offset_get_new`,
  `T emmc_partition_write/read_oem_version2`, `T ufs_partition_rw`, `T probe_board_and_set`,
  `T probe_hardware_and_set`, `d hardwareinfo_items`, `b hardwareinfo_name`, `B Lcm_name/Sar_name/
  board_id/hardware_id`, `B ufs_disk_partition`, `B ufs_disk`; aw882xx: `T aw882xx_smartpa_cfg`,
  `aw882xx_set_volume`, `aw882xx_get_volume`, `aw882xx_i2c_probe/remove`, `aw882xx_codec_read`,
  `aw882xx_add_codec_controls`, `t aw882xx_probe/remove`, etc.
- `strings` on uncompressed `out/arch/arm64/boot/Image` (full log `evidence_checks.txt`): found
  `awinic,aw882xx_smartpa` (+ `_l`/`_r`), `aw882xx_smartpa_cfg`, `aw882xx driver version %s`,
  `smartpa get ic`, `AW88258`, `WCN3980`, `S3NRN82`, `BOARD_IDHARDWARE_ID`, `wt:boardinfo`,
  `proinfo_sn_show/store`, `wt_proinfo_read/write`, `touch info interface is not ready`,
  `[ufs_partition]` strings, `board id not define!`, `hardware id not define!`.
- ABI gate `agents_out/_r3_modabi/compare_symvers.py agents_out/_r3_86/Module.symvers`:
  `module_layout: stock=0x28758ded new=0x28758ded -> MATCH`;
  **critical (938 symbols imported by stock modules): match=905 mismatch=33 missing=0** — identical
  to R3-79 baseline (905/33/0), no regression. The 33 mismatches are the pre-existing icnss/ipa/SMMU
  set (same as R3-79).

## 6. Exported artifacts (`agents_out/_r3_86/`), sha256

| file | sha256 |
|---|---|
| Image.gz (11,056,201 B) | bdc05771ae89a0778b10d5c0ecfbb56adeffec2830c4369c379a85951694c67d |
| System.map (4,777,925 B) | 156628116f4eb78de35098dfb5d6f782d318fe92f1be336252df9a16ceb02278 |
| Module.symvers (632,462 B) | e95d2179ae1f45ffdf6e4bdce8d892ff0cb3edf0886e0ef5af289c5a68eeba1c |
| resolved.config | c57a93986a35b52539852f0d3b8da0e931e5050ebb8460acb3790e131a188b7b |
| juniper_defconfig | 395c3036d5b8d3d82b2395f1da203f50c1bd89bc6e98c30273f0326eae051de9 |
| kernel.release (4.14.117-perf+) | 6b82964d04846beb03f3c407d4d48f54bb904a0ed37bf0d3da1b9ebc0c9ef957 |
| r3_86_delta.patch (delta vs R3-79, 8,696 lines) | d33a1b9284b7b38a7697c22cc2f59c1cbd13e8fc873fc8e2a78ab1ae5c146d90 |
| r3_86_combined.patch (vs ginkgo HEAD 82e7d595, 20,406 lines) | b7bd8862ec1400e5192ed3f6b9cfc9076b0c3c9d461662d45c7becfb9a13a5fb |
| build.log | b19f4be1f9b424c4cfa1f42116a2811aa2c194ab3aabc51b39aa4393e5b0d304 |
| olddefconfig.log | 60384a9b323dc71e4a056f54f5440364c35485042ad16cc56f46b6be0ed75e2e |
| build.rc / olddefconfig.rc | 9a271f2a916b0b6ee6cecb2426f0b3206ef074578be55d9bc94f6f3fe3ab86aa (= "0\n") |

Also in `agents_out/_r3_86/`: `port/` (canonical new-file sources), `apply_integration.py`,
`build.sh`, `config.sh`, `build.start`, `build.end`, `evidence_checks.txt`, `evidence_crcs.txt`,
`abi_gate.txt` (full compare_symvers.py output; exit code 1 because of the pre-existing 33 critical
mismatches), `sha256sums.txt` (machine-readable list). Report sha256:
82e82ec405d2700b54241313132adfb23632da38b32800e633fc5fc7acf317d3 (before this line edit).

## 7. Open items / risks

- **aw882xx version**: ported source is Awinic v0.2.0 (from R3-58 port), stock ships v0.1.17 module
  (`audio_aw882xx.ko`, built against techpack). ABI/ioctl behaviours targeted at stock hardware-info
  (`smartpa get ic` -> `AW88258`), but the codec driver itself differs in version from stock; DT bindings
  expected by v0.2.0 (`awinic,aw882xx_smartpa[_l|_r]`, reset/pinctrl) must exist in juniper DT for probe.
- **ADSP/techpack**: `AWINIC_ADSP_ENABLE` disabled because ginkgo tree lacks techpack audio; DSP
  calibration features are stubbed. Firmware/cali files (if used on stock) are not shipped by the kernel
  driver in this port beyond the source's code paths.
- **tid_hardware_info_get**: exported non-weak from hardware_info.c to match stock CRC. If a touch-info.c
  with its own strong `tid_hardware_info_get` is later integrated (R3-103?), duplicate-symbol link error
  will occur — then remove the export/stub or use the touch one (stock CRC is from touch-info.c, so
  keep only one definition).
- **Stock quirks intentionally reproduced**: `hardwareinfo_items` trailing concatenated
  `"BOARD_IDHARDWARE_ID"` (no comma between last two entries), smartpa/battery/etc. name lengths,
  `hardwareinfo_name` 29x64, `show_boardinfo` "Qualcomm" substitution, `proinfo` only `sn`.
- **wt_sys / bootloader log / boot reason**: not ported because stock config has them disabled and
  stock vmlinux has no such driver.
- **Not verified on device** (host-only, no phone): runtime probe of `/dev/hardwareinfo`, `boardinfo`
  sysfs, `proinfo/sn`, aw882xx i2c probe, module load against this Image. Only build-level + symbol/
  CRC/string/ABI verification done.
- **qcacld/icnss etc. 33 ABI mismatches** remain as in R3-79 (unchanged).
- Scratch `/root/r3_86/out` deleted after export; `/root/r3_86/src` kept (port tree copy). No commit,
  no push, `/root/r3_79` untouched.
