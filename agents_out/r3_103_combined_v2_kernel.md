# R3-103 — Combined kernel v2: touch (R3-53) + NFC (R3-71) + MODULE_SIG_FORCE off (R3-79) + stock ABI header repair (R3-55)

**Result: SUCCESS — combined v2 tree builds cleanly (rc=0, 184 s at `-j12`, 0 errors), ABI gate PASS: critical 938/938 match, 0 mismatch, 0 missing; overall 10,667 match / 763 mismatch (was 10,560 / 870 in R3-79).**
`/root/r3_103/src` = ginkgo-q-oss `82e7d59525bd170160d671ea76c5f8721208d857` + touch 20 files + NFC 4 files (= `/root/r3_79/src`, 24 files)
+ `r3_55_stock_abi_headers.patch` (9 files from CAF LA.UM.8.11.r1-03800) = **33 files**.
Host-only (no adb/phone), no commit/push. `/root/r3_79` and `/root/r3_55` untouched. `/root/r3_103/out` (2.3 GB) deleted after evidence.

---

## 0. Verdict

| item | value |
|---|---|
| build | `make -j12 all` with R3-79 clang-r416183b env, **rc=0**, 2026-12-21T09:50:20Z → 09:53:24Z (**184 s**, fresh `O=`) |
| build log | 409 lines, **0 error lines**, 41 clang warnings, 174 dtc `Warning (`, 2 genksyms `gsi_write_channel_scratch` — exact R3-79 baseline |
| `Image.gz` | **11,035,191 B**, sha256 **`94e9d8dfaed9b9f8d6729048a55bae77c44c25ced33db33d8e068e6ee21f69da`** (gzip -t OK; `zcat` sha256 = Image sha256 `7f17778b…`) |
| `Image` | 30,843,392 B, sha256 `7f17778b17fd6744caf61a7315d9866735fc1060661ea05af2fe3e6423fee59f` |
| `vmlinux` | 270,139,168 B, sha256 `a15781231a3ab283c0baf01dc1a441b66d656a23970e684d14aa18093101b8af` (deleted with `out/`) |
| `System.map` | 4,769,907 B (111,076 lines), sha256 `a04e665ec56f15bc67c665891d982a013953072b955db07b92fd48fdddd7b07e` |
| `Module.symvers` | 632,137 B (11,485 lines), sha256 `28a32f75c06263af0e2da02b7b0e25a92673ad13eb21f5ab6bafdbb8f7019609` |
| `resolved.config` | 156,072 B, sha256 `8c467c3b90e71626da3643365f5e5ee8f9d4a31fdb97218b6e535a95dd140165` — **byte-identical to R3-79** (diff 0 lines) |
| kernelrelease / banner | `4.14.117-perf+` / `Linux version 4.14.117-perf+ (root@DESKTOP-3S2KROU) (Android (7284624, based on r416183b) clang version 12.0.5) #1 SMP PREEMPT Mon Dec 21 14:53:07 +05 2026` |
| touch in Image | 104 `syna_tcm_*` symbols, 130 touch/tpfw-related; `update_tpfw_{register,unregister}_client`, `update_tpfw_notifier_call_chain`, `tpfw_notifier_list`; selected symbols + 32-entry `strings` checklist **identical to R3-79** |
| NFC in Image | **29 `sec_nfc*` symbols** (same checklist as R3-71/R3-79); all `sec-nfc` DT strings present (identical to R3-79) |
| dtbs | **14/14 sha256 identical to R3-79** (sorted diff empty) |
| modules | **10 `.ko`** same set as R3-79; all vermagic `4.14.117-perf+ SMP preempt mod_unload modversions aarch64`; sig=0 |
| module_layout | **`0x28758ded` MATCH** |
| critical gate (938 stock-module symbols) | **match=938, mismatch=0, missing=0** (R3-79: 905/33/0); `compare_symvers.py` **rc=0** |
| totals | stock 11459 / new 11485 / common 11430 / **match 10667 / mismatch 763** / only_in_stock 29 / only_in_new 55 |
| delta vs R3-79 | **107 fixed, 0 newly broken**; all 107 in `_r3_55/fixed_107.txt` now stock-match; remaining 763 ⊂ R3-79's 870 |
| combined patch | 413,980 B, 12,866 lines, **33 files**, sha256 `c4395e9bd4574cab3c7c8161b89b8c2d2e511d7eeb6889c7d02d98cb3e3096dc`; reverse check + pristine-HEAD apply check OK |

---

## 1. Tree preparation

- `mkdir -p /root/r3_103/{logs,keep}`; `cp -al /root/r3_79/src /root/r3_103/src` (hardlink copy; working-tree data not duplicated).
- `.git` copied independently: `rm -rf /root/r3_103/src/.git && cp -a /root/r3_79/src/.git /root/r3_103/src/.git` (195 MB) — no git operation in the copy can touch R3-79's index/objects.
- `git status --short` before patch: **24 files** = 20 touch + 4 NFC (`drivers/nfc/Kconfig`, `drivers/nfc/Makefile`, `drivers/nfc/sec_nfc.c`, `include/linux/nfc/sec_nfc.h`; the four ` A` entries are the intent-to-add new files from R3-79). Log: `git_status_before.txt`.
- Input patch `agents_out/_r3_55/r3_55_stock_abi_headers.patch` sha256 `e4e45370bfbf16cd344efdeb27669699e289cac631e6197813ff87ec19733d86` (== `/root/r3_55/patches/` copy), 1138 lines, 9 files; **0 overlap** with the 24 touch/NFC files.
- The 9 target files were un-hardlinked first with `cp --remove-destination /root/r3_79/src/<f> /root/r3_103/src/<f>`; inode pairs verified distinct (e.g. `arch/arm64/mm/dma-mapping.c` 963593 → 1320919, `include/uapi/linux/msm_ipa.h` 1011597 → 1320929).
- `patch -p1 --dry-run` → rc=0; `patch -p1` → **rc=0, all 9 files clean, no rejects/fuzz, no `.rej`/`.orig`** (`patch_dryrun.log`, `patch_apply.log`).
- `git status --short` after patch: **33 files** (`git_status_after.txt`).
- md5 of the 9 patched files == CAF 03800 expectations from the R3-55 report (`md5_9files.txt`):
  `e79c7e01` arch/arm64/mm/dma-mapping.c, `3c9b9fb5` drivers/iommu/arm-smmu.c, `1b2f4244` drivers/iommu/dma-mapping-fast.c,
  `9f1213a9` drivers/iommu/io-pgtable-fast.c, `141dd936` drivers/iommu/io-pgtable.h, `6e277532` include/linux/dma-mapping-fast.h,
  `d3c61542` include/linux/iommu.h, `26938af3` include/linux/io-pgtable-fast.h, `d48aad3d` include/uapi/linux/msm_ipa.h.

## 2. Config

- `/root/r3_103/juniper_defconfig` = `/root/r3_79/juniper_defconfig` (156,166 B, sha256 `47ea97eb…`).
- `make O=/root/r3_103/out ARCH=arm64 CC=… olddefconfig` → rc=0 (`olddefconfig.log`).
- Resolved `.config`: 156,072 B sha256 `8c467c3b90e71626da3643365f5e5ee8f9d4a31fdb97218b6e535a95dd140165`, **identical to R3-79** (`config_diff_vs_r3_79.diff` empty).
- Key: `CONFIG_LOCALVERSION="-perf"`, `CONFIG_MODVERSIONS=y`, `CONFIG_MODULE_SIG=y`, `# CONFIG_MODULE_SIG_FORCE is not set`,
  `CONFIG_MODULE_SIG_ALL=y`, `CONFIG_MODULE_SIG_SHA512=y`, `CONFIG_SEC_NFC=y`, `CONFIG_TOUCHSCREEN_SYNAPTICS_TCM=y`
  (+SPI/CORE/DEVICE/TESTING/RECOVERY/ZEROFLASH/DIAGNOSTICS), `# CONFIG_SEC_ESE_COLDRESET is not set`.

## 3. Build

- `/root/r3_103/build.sh` sources `/root/r3_103/env_clang12_android.sh` (identical R3-79 clang-r416183b env: `CC=clang`,
  `CLANG_TRIPLE=aarch64-linux-gnu-`, `CROSS_COMPILE=aarch64-linux-android-`, `HOSTCFLAGS="… -fcommon"`), then:
  `make -j12 O=/root/r3_103/out ARCH=arm64 CC="$CC" CLANG_TRIPLE="$CLANG_TRIPLE" CROSS_COMPILE="$CROSS_COMPILE" HOSTCFLAGS="$HOSTCFLAGS" all > /root/r3_103/logs/build.log 2>&1`.
- **rc=0**; start `2026-12-21T09:50:20Z` → end `09:53:24Z` = **184 s** (fresh `O=`).
- Log 409 lines, **0 error lines** (`error:`/`Error N`/`undefined reference`), 41 clang `warning:`, 174 dtc `Warning (`, 2 genksyms `gsi_write_channel_scratch` — exactly the R3-79 baseline; 0 lines mention `sec_nfc.c`; the touch `synaptics_tcm_zeroflash.c:983` warning is present as in R3-79.

## 4. Verification

### Artifacts (from `/root/r3_103/out`, before cleanup)

| artifact | bytes | sha256 |
|---|---:|---|
| `arch/arm64/boot/Image.gz` | **11,035,191** | **`94e9d8dfaed9b9f8d6729048a55bae77c44c25ced33db33d8e068e6ee21f69da`** |
| `arch/arm64/boot/Image` | 30,843,392 | `7f17778b17fd6744caf61a7315d9866735fc1060661ea05af2fe3e6423fee59f` (= `zcat Image.gz`) |
| `vmlinux` (deleted) | 270,139,168 | `a15781231a3ab283c0baf01dc1a441b66d656a23970e684d14aa18093101b8af` |
| `System.map` | 4,769,907 (111,076 lines) | `a04e665ec56f15bc67c665891d982a013953072b955db07b92fd48fdddd7b07e` |
| `Module.symvers` | 632,137 (11,485 lines) | `28a32f75c06263af0e2da02b7b0e25a92673ad13eb21f5ab6bafdbb8f7019609` |
| `.config` | 156,072 | `8c467c3b90e71626da3643365f5e5ee8f9d4a31fdb97218b6e535a95dd140165` |

- `gzip -t` OK; `zcat Image.gz | sha256sum` = Image sha256; `file Image`: *Linux kernel ARM64 boot executable Image, little-endian, 4K pages*. kernelrelease `4.14.117-perf+`.

### Symbols and strings (both drivers present, identical to R3-79)

- Touch: 104 `syna_tcm_*` symbols, 130 touch/tpfw-related; `update_tpfw_register_client`, `update_tpfw_unregister_client`, `update_tpfw_notifier_call_chain`, `tpfw_notifier_list`, `syna_tcm_spi_probe`, `syna_tcm_probe`, `syna_resume_work_queue`, `syna_update_tpfw_fb_notifier_callback`, `zeroflash_syncbox`, `zeroflash_do_f35_firmware_download`, `zeroflash_do_romboot_firmware_download`, `zeroflash_sysfs_hdl_store`.
- NFC: **29 `sec_nfc*` symbols** (`sec_nfc_i2c_probe/remove/irq_clear`, `sec_nfc_probe`, `sec_nfc_remove`/`__sec_nfc_remove`, `sec_nfc_irq_thread_fn`, `sec_nfc_clk_irq_thread`, `sec_nfc_clk_ctl_enable/disable`, `sec_nfc_read/write/poll/ioctl/open/close/set_mode/suspend/resume`, `sec_nfc_fops`, `sec_nfc_pm_ops`, `sec_nfc_driver`, `sec_nfc_id_table`, `sec_nfc_init/exit`, `__initcall_sec_nfc_init6`, `is_charging_mode`, `is_poweroff_charging_mode`, `__setup_is_poweroff_charging_mode`, 3 `__key`s).
- `strings -a Image` 32-entry checklist (`wt-touch,touchscreen` 1, `synaptics,tcm-spi` 1, `hdl_firmware.img` 1, `synaptics/hdl_firmware.img` 0, `/vendor/firmware/` 1, `synaptics_tcm_touch` 1, `syna_tcm_check_f35` 1, `zeroflash_do_{f35,romboot}_firmware_download` 1/1, `zeroflash_sysfs_hdl_store` 1, `Failed to register update_tpfw_notif client` 1, `Prepare F35 firmware download` 1; `sec-nfc` 9, `sec-nfc,{ven,firm,irq,clk_req}-gpio` 1 each, `sec-nfc,ldo_en` 1, `sec-nfc,boot_nfc-gpio` 1, `boot_nfc` 2, `nfc_ldo` 1, `OSC_NFC` 2, `nfc_wake_lock` 1, `androidboot.mode` 1, `The phone have nfc` 1, `The phone no nfc` 1, `sec_nfc is busy` 1, `sec_nfc is not enabled` 1, `failed to allocate memory for sec_nfc_info->buf` 1, `NFC mode is : %d` 1, `S3NRN82` 0) — **diff vs R3-79 checklist: empty**.

### Modules and DTBs

- **10 `.ko`** (same set as R3-79): `rdbg`, `mpq-adapter`, `mpq-dmx-hw-plugin`, `msm-geni-ir`, `mmc_test`, `wil6210`, `msm_11ad_proxy`, `lcd`, `efivarfs`, `br_netfilter`. All `vermagic=4.14.117-perf+ SMP preempt mod_unload modversions aarch64`; 0/10 `~Module signature appended~`.
- **14 `.dtb`** — all 14 sha256 **byte-identical to R3-79** (`r3_103_dtbs.sha256` == `r3_79_dtbs.sha256` sorted; `dtb_diff_vs_r3_79.txt` empty): 7 trinket (`06de467b` dp-idp, `b06e6a81` external-codec-idp, `5ff9b4ca` idp, `427fc56b` qrd, `b5eb3bd4` rumi, `f65a02f9` usbc-external-codec-idp, `3af8e930` usbc-idp) + 7 unrelated.

### ABI / signing gate (`agents_out/_r3_modabi/compare_symvers.py agents_out/_r3_103/Module.symvers`)

```
stock symbols: 11459   new symbols: 11485   common: 11430   match: 10667   mismatch: 763
only_in_stock: 29   only_in_new: 55
module_layout: stock=0x28758ded new=0x28758ded -> MATCH
critical (938 symbols imported by stock modules): match=938 mismatch=0 missing=0
```
- script **rc=0** (PASS). Output saved: `symvers_gate.txt`; full list `symvers_gate_all.txt` (763 lines).
- Delta vs R3-79 (`_r3_79/Module.symvers` sha256 `760391ff…`): **107 symbols fixed** (all 107 from `_r3_55/fixed_107.txt` now match stock), **0 newly broken**, remaining 763 = R3-79's 870 − 107 (strict subset of R3-79's mismatch set).
- The one non-critical mismatch beyond R3-55's 762 is `update_tpfw_notifier_call_chain` (touch-port export, stock `0x9d49ec8f` vs new `0x5039eabf`; EXPORT_SYMBOL_GPL; not in the 938 critical list, already mismatched in R3-79).
- Optional stock-module vermagic check (`agents_out/_r3_modabi/modules`, 39 stock `.ko`): **39/39** `vermagic=4.14.117-perf+ SMP preempt mod_unload modversions aarch64` = new kernelrelease; 39/39 carry `~Module signature appended~` (pkcs7); `CONFIG_MODULE_SIG_FORCE` not set → stock modules load (tainted `'E'` as in R3-79).

## 5. Exported artifacts — `agents_out/_r3_103/`

- `r3_103_combined_v2.patch` — **413,980 B, 12,866 lines, 33 files** (24 touch/NFC + 9 ABI), 6033 insertions / 2220 deletions, sha256
  `c4395e9bd4574cab3c7c8161b89b8c2d2e511d7eeb6889c7d02d98cb3e3096dc`. Validated: `git apply --reverse --check` on built tree OK; `git apply --cached --check` against pristine `HEAD` index OK; sequential check (apply `r3_79_combined.patch` then `r3_55_stock_abi_headers.patch` on pristine `HEAD` index) OK.
- `Image.gz` (`94e9d8df…`), `System.map` (`a04e665e…`), `Module.symvers` (`28a32f75…`), `resolved.config` (`8c467c3b…`), `juniper_defconfig` (`47ea97eb…`), `kernel.release` (`4.14.117-perf+`).
- `evidence.txt`, `evidence_wsl.txt`, `symvers_gate.txt`, `symvers_gate_all.txt`, `sha256sums.txt`, `r3_103_dtbs.sha256`, `r3_79_dtbs.sha256`, `dtb_diff_vs_r3_79.txt` (empty), `config_diff_vs_r3_79.diff` (empty),
  `build.log`, `olddefconfig.log`, `build.sh`, `env_clang12_android.sh`, `build.rc`/`build.start`/`build.end`,
  `git_status_before.txt`, `git_status_after.txt`, `md5_9files.txt`, `patch_dryrun.log`, `patch_apply.log`, and helper scripts (`setup_tree.sh`, `prep_config.sh`, `make_patch.sh`, `verify_wsl.sh`, `export.sh`).

## 6. Files / WSL state

- WSL kept: `/root/r3_103/{src (33-file combined tree), keep/{Image.gz, System.map, Module.symvers, resolved.config, kernel.release, logs/}, logs/, r3_103_combined_v2.patch, juniper_defconfig, build.sh, env_clang12_android.sh}`.
- `/root/r3_103/out` (2.3 GB) deleted; WSL `/` usage 96 G (861 G free).
- `/root/r3_79` untouched (`/root/r3_79/src` still 24 changed files; Image.gz `aaaa56b1…`, Module.symvers `760391ff…`, System.map `61b77eac…`); `/root/r3_55` untouched. No commit, no push, no phone/adb.

## 7. Reproduction (WSL Debian root)

```bash
bash agents_out/_r3_103/setup_tree.sh     # cp -al /root/r3_79/src; independent .git; break 9 links; patch -p1 (rc=0)
bash agents_out/_r3_103/prep_config.sh    # copy juniper_defconfig + env + build.sh; olddefconfig (rc=0; resolved == R3-79)
MSYS_NO_PATHCONV=1 wsl -d Debian -u root -- bash /root/r3_103/build.sh   # make -j12 all, rc=0, ~184 s
bash agents_out/_r3_103/verify_wsl.sh     # /root/r3_103/logs/evidence_wsl.txt
python -I -X utf8 agents_out/_r3_modabi/compare_symvers.py agents_out/_r3_103/Module.symvers   # rc=0, 938/0/0
bash agents_out/_r3_103/make_patch.sh     # 33-file combined patch
bash agents_out/_r3_103/export.sh         # copy to agents_out/_r3_103; then rm -rf /root/r3_103/out
```
