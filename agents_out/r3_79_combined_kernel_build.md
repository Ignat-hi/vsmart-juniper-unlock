# R3-79 — Combined juniper candidate kernel build (ginkgo-q-oss 4.14.117 + R3-53 touch + R3-71 NFC sec_nfc, MODULE_SIG_FORCE off)

**Result: SUCCESS — combined tree builds cleanly, RC=0 (160 s), 0 errors.**
`/root/r3_79/src` = ginkgo-q-oss `82e7d59525bd170160d671ea76c5f8721208d857` + `r3_53_touch_driver_port.patch` (20 files)
+ `nfc_sec_nfc_port.patch` (4 files) = **24 files**; config = R3-61 `juniper_defconfig` (MODULE_SIG_FORCE off)
+ `juniper_sec_nfc_fragment.config`; `olddefconfig` rc=0; `make -j20 all` with R3-61 clang-r416183b env →
`Image.gz` **11,032,578 B sha256 `aaaa56b165e054d65d54542ae1bdcde328bc8975d628f6f64927018222a08cb4`**,
kernelrelease **`4.14.117-perf+`**, 10 `.ko`, 14 `.dtb` (all 14 sha256 byte-identical to R3-61), both touch
(`syna_tcm_*`, `update_tpfw_*`, `wt-touch,touchscreen`) and NFC (`sec_nfc*` ×29 symbols + all DT property strings)
present in the Image, `module_layout` **`0x28758ded` MATCH**, ABI gate **match=905 / mismatch=33 / missing=0**
on the 938 critical symbols (mismatch list identical to R3-61).

Host-only; no adb/phone, no commit/push. `/root/r3_61` untouched (src 20 changed files, Image.gz `91c14d20…`,
Module.symvers `760391ff…`, System.map `5e879a63…`). `/root/r3_79/out` (2.3 GB) deleted after evidence.

---

## 1. Tree preparation (no large copy)

- `/root/r3_61/src` is 1.2 GB (working tree ~1.0 GB + `.git` 195 MB), ext4 (no reflink), `git status` = 20 changed files
  (touch patch is uncommitted working-tree state, HEAD `82e7d5952`). It was left read-only.
- `/root/r3_79/src` made as a **hardlink copy** (`cp -al`) to allocate no working-tree data; only `.git` was copied
  independently (`cp -a`, 195 MB) so no git command in the copy can touch R3-61's index/objects.
- Hardlinks were broken (`cp --remove-destination`) for the only two existing files the NFC patch modifies:
  `drivers/nfc/Kconfig` and `drivers/nfc/Makefile` — verified new inodes (1109247/1109252) distinct from R3-61's
  (995175/995176). New files (`drivers/nfc/sec_nfc.c`, `include/linux/nfc/sec_nfc.h`) are unshared by construction.
- NFC patch `agents_out/_r3_71/nfc_sec_nfc_port.patch` (41,450 B, sha256 `69d89386f3704c05d45c8a1ddf031821d42943972c7a01406453509f8c1029f8`,
  same bytes as `/root/r3_54/nfc_sec_nfc_port.patch`): `git apply --check` → 4 files OK; `git apply` → rc=0
  (2 trailing-whitespace warnings in Jing/Moto source, same as R3-71).
- Tree after: 24 changed/new files = 20 touch (R3-61) + 4 NFC (`drivers/nfc/Kconfig`, `drivers/nfc/Makefile`,
  `drivers/nfc/sec_nfc.c`, `include/linux/nfc/sec_nfc.h`). `sec_nfc.c`/`sec_nfc.h` sha256
  `370e84e8…`/`9fd4e8c9…` = R3-71/R3-54 values.

## 2. Config

- Base `/root/r3_61/juniper_defconfig` (sha256 `7fc973a1…`, `# CONFIG_MODULE_SIG_FORCE is not set`) + appended
  `juniper_sec_nfc_fragment.config` (12 lines, host `_r3_71`, sha256 `3ebbcc49…`) →
  `/root/r3_79/juniper_defconfig` 156,166 B sha256 `47ea97ebb6c1bdb7ab85c5a759dc5fed12b936c6e14d464f424dbf4fec0ac034`.
- `make O=/root/r3_79/out ARCH=arm64 olddefconfig` → rc=0. Resolved `.config`: 156,072 B, 5,864 lines, sha256
  `8c467c3b90e71626da3643365f5e5ee8f9d4a31fdb97218b6e535a95dd140165` (`resolved.config`).
- **Delta resolved vs R3-61 resolved (`config_delta_vs_r3_61_resolved.diff`): +11 lines only** — the NFC block
  (`CONFIG_SEC_NFC=y`, `SEC_NFC_PRODUCT_N5=y`, `SEC_NFC_IF_I2C=y`, `SEC_NFC_GPIO_CLK=y`, `SEC_NFC_LDO_EN=y`,
  N3/UART/I2C_GPIO/DEDICATED_CLK/PMIC_LDO unset) plus `# CONFIG_SEC_ESE_COLDRESET is not set` (added by olddefconfig).
  Delta draft vs resolved (`config_delta_draft_vs_resolved.diff`): NFC block relocated to line 1289 and the stale
  `# CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_TOUCH is not set` dropped (same as R3-61).
- Key values: `CONFIG_LOCALVERSION="-perf"`, `CONFIG_MODVERSIONS=y`, `CONFIG_MODULE_SIG=y`,
  `# CONFIG_MODULE_SIG_FORCE is not set`, `CONFIG_MODULE_SIG_ALL=y`, `CONFIG_MODULE_SIG_SHA512=y`,
  `CONFIG_TOUCHSCREEN_SYNAPTICS_TCM=y` (+SPI/CORE/DEVICE/TESTING/RECOVERY/ZEROFLASH/DIAGNOSTICS), `CONFIG_SEC_NFC=y`.

## 3. Build

- `/root/r3_79/build.sh` (copy of R3-61 layout, env in `/root/r3_79/env_clang12_android.sh`): sources env,
  `make -j20 O=/root/r3_79/out ARCH=arm64 CC="$CC" CLANG_TRIPLE="$CLANG_TRIPLE" CROSS_COMPILE="$CROSS_COMPILE" HOSTCFLAGS="$HOSTCFLAGS" all > /root/r3_79/logs/build.log 2>&1`.
- **exit status 0**; start `2026-12-21T08:10:56Z` → end `2026-12-21T08:13:29Z` = **160 s** (fresh `O=`), WSL poll ran 0→140 s.
  (A first `nohup` launch died with the WSL session before creating the log; re-launched inside a held WSL session —
  the recorded build is the clean full run.)
- Log: 409 lines, **0 error lines** (`error:`/`Error N`/`undefined reference`), 174 dtc `Warning (…)`, 2 genksyms
  `gsi_write_channel_scratch` warnings, 41 clang `warning:` lines — the exact baseline of R3-61's build warnings
  (R3-61's 42nd warning line was the kconfig `scripts/kconfig/symbol.c` one, which here is in `olddefconfig.log`).
  **0 lines mention `sec_nfc.c`** (driver compiled with zero warnings). The touch `synaptics_tcm_zeroflash.c:983`
  warning is present as in R3-61.

## 4. Verification

### Artifacts (from `/root/r3_79/out`, before cleanup)

| artifact | bytes | sha256 |
|---|---:|---|
| `arch/arm64/boot/Image.gz` | **11,032,578** | **`aaaa56b165e054d65d54542ae1bdcde328bc8975d628f6f64927018222a08cb4`** |
| `arch/arm64/boot/Image` | 30,843,392 | `64e05af40b0efe535d51726d7b819335b3c24877421e670b316d561683cb3744` (= `zcat Image.gz`) |
| `vmlinux` (deleted) | 270,106,584 | `ed096067e6214c2ca1513d4d82ccd918ca33aa231cf69c18f8e7992be7d9d51d` |
| `System.map` (kept) | 4,769,499 (111,067 lines) | `61b77eac8a704466783e7e2fea32052d48a133b787b2a96bcaee0a76e90e20bb` |
| `Module.symvers` (kept) | 632,137 (11,485 lines) | `760391ff9a763c18ccdfa414edfe065240ac4ec543337f6985a033a6dba2f541` |

- `gzip -t` OK; `zcat Image.gz | sha256sum` = Image sha256; `file Image`: *Linux kernel ARM64 boot executable Image,
  little-endian, 4K pages*. kernelrelease `4.14.117-perf+`.
- Banner: `Linux version 4.14.117-perf+ (root@DESKTOP-3S2KROU) (Android (7284624, based on r416183b) clang version 12.0.5) #1 SMP PREEMPT Mon Dec 21 13:13:12 +05 2026`.

### Symbols and strings (both drivers are in the Image)

- Touch: `update_tpfw_register_client`, `update_tpfw_unregister_client`, `update_tpfw_notifier_call_chain`,
  `tpfw_notifier_list`, `syna_tcm_spi_probe`, `syna_tcm_probe`, `syna_resume_work_queue`,
  `syna_update_tpfw_fb_notifier_callback`, `zeroflash_syncbox`, `zeroflash_do_f35_firmware_download`,
  `zeroflash_do_romboot_firmware_download`, `zeroflash_sysfs_hdl_store` (+ full `syna_tcm_*` set) — as R3-61.
- NFC: **29 `sec_nfc*` symbols** in `System.map` (`sec_nfc_i2c_probe/remove/irq_clear`, `sec_nfc_probe`,
  `sec_nfc_remove`/`__sec_nfc_remove`, `sec_nfc_irq_thread_fn`, `sec_nfc_clk_irq_thread`,
  `sec_nfc_clk_ctl_enable/disable`, `sec_nfc_read/write/poll/ioctl/open/close/set_mode/suspend/resume`,
  `sec_nfc_fops`, `sec_nfc_pm_ops`, `sec_nfc_driver`, `sec_nfc_id_table`, `sec_nfc_init/exit`,
  `__initcall_sec_nfc_init6`, + `is_charging_mode`, `is_poweroff_charging_mode`, `__setup_is_poweroff_charging_mode`,
  3 `__key`s) — identical checklist to R3-71.
- `strings -a Image`: touch set unchanged (`wt-touch,touchscreen` 1, `synaptics,tcm-spi` 1, `hdl_firmware.img` 1,
  `synaptics/hdl_firmware.img` 0, `/vendor/firmware/` 1, `synaptics_tcm_touch` 1, `syna_tcm_check_f35` 1,
  `zeroflash_do_{f35,romboot}_firmware_download` 1/1, `zeroflash_sysfs_hdl_store` 1, `Failed to register update_tpfw_notif client` 1,
  `Prepare F35 firmware download` 1); NFC set present (`sec-nfc` 9, `sec-nfc,{ven,firm,irq,clk_req}-gpio` 1 each,
  `sec-nfc,ldo_en` 1, `sec-nfc,boot_nfc-gpio` 1, `boot_nfc` 2, `nfc_ldo` 1, `OSC_NFC` 2, `nfc_wake_lock` 1,
  `androidboot.mode` 1, `The phone have nfc` 1, `The phone no nfc` 1, `sec_nfc is busy` 1, `sec_nfc is not enabled` 1,
  `failed to allocate memory for sec_nfc_info->buf` 1, `NFC mode is : %d` 1; `S3NRN82` 0, comment-only, same as R3-71).

### Modules and DTBs

- **10 `.ko`**, same set and byte sizes as R3-61: `rdbg`, `mpq-adapter`, `mpq-dmx-hw-plugin`, `msm-geni-ir`, `mmc_test`,
  `wil6210`, `msm_11ad_proxy`, `lcd`, `efivarfs`, `br_netfilter`; all `vermagic=4.14.117-perf+ SMP preempt mod_unload modversions aarch64`,
  0/10 with `~Module signature appended~` (hashes differ from R3-61 only via `.debug_str` build-path `/root/r3_79/src`).
- **14 `.dtb`** — all 14 sha256 **byte-identical to R3-61** (7 trinket `06de467b…`/`b06e6a81…`/`5ff9b4ca…`/`427fc56b…`/`b5eb3bd4…`/`f65a02f9…`/`3af8e930…`
  + 7 unrelated; diff of hash lists = empty). No juniper DTS in tree — pair with stock juniper DTB/DTBO as before.

### ABI / signing gate

- `module_layout` in `Module.symvers`: **`0x28758ded` = stock MATCH**; `CONFIG_MODULE_SIG_FORCE` not set (stock vendor
  modules load tainted `'E'`, same policy as R3-61 §7).
- `agents_out/_r3_modabi/compare_symvers.py` (output `agents_out/_r3_79/symvers_gate.txt`, script rc=1 as expected while
  the 33 CRCs remain):
  - totals: stock 11459, new 11485, common 11430, **match 10560, mismatch 870**, only_in_stock 29, only_in_new 55
  - **critical (938 symbols imported by stock modules): match=905 mismatch=33 missing=0**
  - mismatch list: **identical to R3-61** (`diff _r3_61/symvers_gate.txt _r3_79/symvers_gate.txt` → empty; the same 33
    known icnss / ipa / arm_iommu / DMA symbols owned by R3-55). Not fewer because `Module.symvers` is **byte-identical**
    to R3-61's (`760391ff…`, `cmp` equal): the touch exports were already in R3-61, and the NFC driver adds **zero**
    exports — its 3 `EXPORT_SYMBOL`s (`trig_cold_reset`, `trig_nfc_wakeup`, `trig_nfc_sleep`) sit inside
    `#ifdef CONFIG_SEC_ESE_COLDRESET` (not set); the rest of `sec_nfc.c` is static.

## 5. Exported artifacts — `agents_out/_r3_79/`

- `r3_79_combined.patch` — **375,112 B, 11,710 lines, 24 files, sha256
  `62a518ed493c44005a4496dbe7c4d56e0697a342d5ab50f995ebb9fa8ccf3a41`** (touch 20 files + NFC 4 files vs ginkgo HEAD;
  generated with `git add -N` on the 4 new files + `git diff HEAD`). Validated: `git apply --reverse --check` on built
  tree OK; `git apply --cached --check` against a pristine `HEAD` index OK (`make_patch.sh`).
- `Image.gz` (`aaaa56b1…`), `System.map` (`61b77eac…`), `Module.symvers` (`760391ff…`), `resolved.config` (`8c467c3b…`),
  `juniper_defconfig` (`47ea97eb…`), `kernel.release` (`4.14.117-perf+`).
- `evidence.txt`, `evidence_wsl.txt`, `symvers_gate.txt`, `sha256sums.txt`,
  `config_delta_vs_r3_61_resolved.diff`, `config_delta_draft_vs_resolved.diff`, `build.log`, `olddefconfig.log`,
  `build.{sh,rc,start,end}`, `env_clang12_android.sh`, and the helper scripts used (`config_step.sh`,
  `make_patch.sh`, `collect_evidence.sh`, `copy_out.sh`, `run_build_wait.sh`, `cleanup.sh`).

## 6. Files / WSL state

- WSL kept: `/root/r3_79/{src (24-file combined tree), keep/{Image.gz, System.map, Module.symvers, resolved.config,
  kernel.release, logs/}, logs/, r3_79_combined.patch, juniper_defconfig, build.sh, env_clang12_android.sh}`.
  `/root/r3_79/out` (2.3 GB) deleted; WSL `/` usage 95 G → 93 G.
- `/root/r3_61` untouched (`src` still 20 changed files; `Image.gz` `91c14d20…`; `Module.symvers` `760391ff…`;
  `System.map` `5e879a63…`). No commit, no push, no phone/adb.

## 7. Reproduction (WSL Debian root)

```bash
mkdir -p /root/r3_79/{logs,keep}
cp -al /root/r3_61/src /root/r3_79/src
rm -rf /root/r3_79/src/.git && cp -a /root/r3_61/src/.git /root/r3_79/src/.git
cp --remove-destination /root/r3_61/src/drivers/nfc/Kconfig  /root/r3_79/src/drivers/nfc/Kconfig
cp --remove-destination /root/r3_61/src/drivers/nfc/Makefile /root/r3_79/src/drivers/nfc/Makefile
cd /root/r3_79/src && git apply /root/r3_54/nfc_sec_nfc_port.patch
cp /root/r3_61/juniper_defconfig /root/r3_79/juniper_defconfig
cat /mnt/c/Users/Ignat/Downloads/Experiment/vsmart/agents_out/_r3_71/juniper_sec_nfc_fragment.config >> /root/r3_79/juniper_defconfig
mkdir -p /root/r3_79/out && cp /root/r3_79/juniper_defconfig /root/r3_79/out/.config
source /root/r3_79/env_clang12_android.sh && export LC_ALL=C LANG=C
make O=/root/r3_79/out ARCH=arm64 CC="$CC" CLANG_TRIPLE="$CLANG_TRIPLE" CROSS_COMPILE="$CROSS_COMPILE" HOSTCFLAGS="$HOSTCFLAGS" olddefconfig
make -j20 O=/root/r3_79/out ARCH=arm64 CC="$CC" CLANG_TRIPLE="$CLANG_TRIPLE" CROSS_COMPILE="$CROSS_COMPILE" HOSTCFLAGS="$HOSTCFLAGS" all   # rc=0, ~160 s
python -I -X utf8 agents_out/_r3_modabi/compare_symvers.py agents_out/_r3_79/Module.symvers
```
