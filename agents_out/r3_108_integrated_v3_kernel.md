# R3-108 — Integrated kernel v3: R3-103 combined-v2 + KernelSU BakaSU v1.0.0 (R3-100) + vsm_class oeminfo (R3-93)

**Result: SUCCESS — integrated v3 builds cleanly (rc=0, 180 s at `-j12`, 0 errors, exact baseline warning counts), stock ABI gate PASS: critical 938/938 match, 0 mismatch, 0 missing; `module_layout` `0x28758ded` MATCH; 39/39 stock vendor `.ko` resolve (3243/3243 `__versions`, 0 mismatch, 0 missing).**
`/root/r3_108/src` = `/root/r3_103/src` (ginkgo-q-oss `82e7d595` + touch R3-53 + NFC R3-71 + MODULE_SIG_FORCE off + R3-55 stock-ABI headers, 33 files)
+ BakaSU v1.0.0 manual hook (`5a0e8dd6`, 7 kernel files incl. `drivers/kernelsu` symlink + 1-line source fixup)
+ `vsm_oeminfo.patch` (3 files) = **43 files** + `KernelSU/` source checkout.
Host-only build (phone untouched, no adb), no commit/push. `/root/r3_103`, `/root/r3_79`, `/root/r3_100`, `/root/r3_93` untouched. `/root/r3_108/out` (2.4 GB) deleted after export.

---

## 0. Verdict

| item | value |
|---|---|
| base | `/root/r3_108/src` = `cp -a /root/r3_103/src` (rc=0, 7 s); `diff -rq --exclude=.git` vs source empty; `git status --short` 33 files; HEAD `82e7d59525bd170160d671ea76c5f8721208d857`; `r3_103_combined_v2.patch` reverse-check OK |
| KernelSU | re-cloned (checkout was absent from WSL): `https://github.com/Baka-SU/BakaSU` full clone, tag `v1.0.0` = `5a0e8dd6cbfe62690d8060a3c3e98d35fe686eac`, `git rev-list --count HEAD` = **4641** -> version code **35341**; fixup patch applied (`kernel/policy/uid_policy.c` +1 line `#include <linux/eventpoll.h>`); hooks patch applied (7 files, symlink `drivers/kernelsu -> ../KernelSU/kernel`) |
| vsm | `vsm_oeminfo.patch` applied cleanly (`git apply`, 3 files: `drivers/misc/Kconfig`, `drivers/misc/Makefile`, new `drivers/misc/vsm_oeminfo.c`, sha256 `1b47dd24…` == R3-93) |
| conflicts | **none** (all 3 patches `git apply --check` OK; 33 + 7 + 3 = 43 files, 0 overlap, no rejects/fuzz) |
| config | `/root/r3_108/juniper_defconfig` (156,696 B, sha256 `4d0e311f…`) = R3-100 defconfig (R3-79 + 13 KSU lines) + VSM fragment (`CONFIG_SYSFS_VSM_CLASS=y`, `CONFIG_VSM_OEMINFO=y`); `olddefconfig` rc=0; resolved `.config` 157,013 B sha256 `a3c2bc39…`; delta vs R3-103 resolved = 48 lines **only KSU/VSM** |
| build | `make -j12 all`, **rc=0**, `2026-12-21T11:07:37Z -> 11:10:37Z` (**180 s**, fresh `O=`); log 485 lines, **0 error lines**, 41 clang warnings, 174 dtc `Warning (`, 2 genksyms `gsi_write_channel_scratch` = exact R3-79/R3-100/R3-103 baseline; 72 KSU log lines (no KSU warnings), 0 vsm lines |
| `Image.gz` | **11,098,802 B**, sha256 **`ad5c9a4d0a3aaa6dfd203d8896f9fe90c0f2b0e66f908aa0caad7fe2a2e41fd8`** (`gzip -t` OK; `zcat` sha256 = `Image` sha256 `6865e34a…`) |
| `Image` | 30,845,440 B, sha256 `6865e34ab7e64bb10bbc73c4e7aef0c777281e1978bbf53299ac3a9e0b1128e2` |
| `vmlinux` (deleted with `out/`) | 274,045,272 B, sha256 `bddfcc2768d849e91571053e1a0d29b4a81f33af74729db54456c796f443c612` |
| `System.map` | 4,791,143 B (111,609 lines), sha256 `39ce64e4477e9ad2de153fafbef09cff9189d138c18f53e5369b51378f40b4b9` |
| `Module.symvers` | 632,289 B (11,488 lines), sha256 `2670996ae1e19d3f8c8f9504e46172ff2e6b047d14f9b8e76c543f0a6685a21b` = R3-103 + **exactly 3 vsm exports**, 0 KSU exports |
| kernelrelease / banner | `4.14.117-perf+` / `Linux version 4.14.117-perf+ (root@DESKTOP-3S2KROU) (Android (7284624, based on r416183b) clang version 12.0.5) #1 SMP PREEMPT Mon Dec 21 16:10:18 +05 2026` |
| KSU in Image | **269 `ksu_*` symbols** (218 in text), 2 `kernelsu*`; strings `KernelSU` 385, `kernelsu` 6, `ksud` 12, `/data/adb/ksud` 8, `u:r:ksu:s0` 5, `v1.0.0-5a0e8dd6-dirty` 1, init.rc injection lines 4 (identical checklist to R3-100) |
| vsm in Image | `vsm_device_create/find/destroy` **T** exported (`0x64fb824a`, `0x9664fa53`, `0xb9214283`); `vsm_class_create` (`__initcall_vsm_class_create3s`), `vsm_stub_init` (`__initcall_vsm_stub_init6`), `vsm_buyer_code_setup` (`__setup_vsm_buyer_code_setup`), 7 `dev_attr_vsm_*`, 2 attr groups; stock strings present (`Gesture Mode:%s`, `IC:td4320`, `synaptics_tcm`, `buyer_code`, `doubletap_enable`, `get_fw_ver_*`, `get_ic_*`, `androidboot.buyercode=`, `vsm class created`, `devinfo:get_buyer_code_bl()`) |
| touch / NFC | `syna_tcm_*` **104** symbols, 29 `sec_nfc*` symbols, all selected touch symbols present (identical to R3-103) |
| `module_layout` | **`0x28758ded` MATCH** |
| critical gate (938 stock-module symbols) | **match=938, mismatch=0, missing=0**; `compare_symvers.py` **rc=0** |
| totals | stock 11459 / new 11488 / common 11433 / **match 10667 / mismatch 766** / only_in_stock 26 / only_in_new 55 |
| 39 stock `.ko` | **39/39 pass**: 3243/3243 `__versions` = 2784 kernel match + 459 module-provided, 0 mismatch, 0 missing, layout_ok 39/39, vermagic 39/39 |
| modules | 10 `.ko` (same set as R3-103), all vermagic `4.14.117-perf+ SMP preempt mod_unload modversions aarch64`, sig=0 |
| dtbs | **14/14 sha256 identical to R3-103** (`dtb_diff_vs_r3_103.txt` empty) |
| combined patch | `r3_108_integrated_v3.patch`: 435,934 B, 13,582 lines, **43 files**, 6601+/2221−, sha256 `b7ea1b86…`; reverse check + pristine-HEAD apply check OK. Delta vs R3-103: `r3_108_delta_vs_r3_103.patch` 21,954 B, 10 files, sha256 `0422612f…` |

---

## 1. Inputs verified on disk

- Reports read: `agents_out/r3_103_combined_v2_kernel.md`, `r3_100_kernelsu_build.md`, `r3_93_vsm_stub_driver.md`.
- WSL `/root/r3_103/src`: ginkgo `82e7d595` + 33 changed files; `/root/r3_103/{keep,logs,env_clang12_android.sh,build.sh,r3_103_combined_v2.patch}` present; `keep/Image.gz` `94e9d8df…` unchanged after work.
- WSL `/root/r3_100/{keep,logs,build.sh,env_clang12_android.sh,juniper_defconfig}` present (src/out had been deleted by R3-100).
- WSL `/root/r3_93/{src,keep,logs,vsm_oeminfo.patch,juniper_defconfig}` present.
- **BakaSU checkout was NOT on WSL disk** (`find /root /opt /usr/local /home /mnt` -> 0 hits), so re-cloned from `https://github.com/Baka-SU/BakaSU` (network `git ls-remote` OK). Verified tag `v1.0.0` -> commit `5a0e8dd6cbfe62690d8060a3c3e98d35fe686eac`, commit count 4641 (required by `KernelSU/kernel/Kbuild` for version 35341).
- WSL disk before: 1007 G total, 96 G used, 861 G free.

## 2. Stage log — what applied cleanly / conflicts

1. **Copy base**: `mkdir -p /root/r3_108/{logs,keep,patches}`; `cp -a /root/r3_103/src /root/r3_108/src` rc=0 (7 s); `diff -rq --exclude=.git /root/r3_103/src /root/r3_108/src` empty; `git log -1` = `82e7d59525bd…`; `git status --short` = 33 files (`logs/git_status_base.txt`); `git apply --reverse --check r3_103_combined_v2.patch` = OK.
2. **KernelSU (R3-100 recipe, same as r3_100_kernelsu_build.md §9)**:
   - `git clone https://github.com/Baka-SU/BakaSU KernelSU` (full, rc=0, 9.8 s) + `git checkout v1.0.0` inside `/root/r3_108/src`;
   - `git -C KernelSU apply r3_100_bakasu_v1.0.0_local_fixups.patch` (check OK, applied: `kernel/policy/uid_policy.c | 1 +`); KernelSU worktree now `dirty=1` (` M kernel/policy/uid_policy.c`), full version name `v1.0.0-5a0e8dd6-dirty`;
   - `git apply r3_100_ksu_kernel_hooks_vs_ginkgo.patch` (check OK, applied; creates `drivers/kernelsu -> ../KernelSU/kernel` symlink itself; `fs/exec.c`, `fs/open.c`, `fs/stat.c`, `kernel/reboot.c`, `drivers/Kconfig`, `drivers/Makefile`);
   - no `path_umount` backport (BakaSU weak fallback `W path_umount` linked, same as R3-100).
3. **vsm (R3-93)**: `git apply vsm_oeminfo.patch` (check OK, applied; `drivers/misc/Kconfig`, `drivers/misc/Makefile`, new `drivers/misc/vsm_oeminfo.c` mode 755, sha256 `1b47dd2413e5c8c15b8653791a4152b4d87f4cfdba1adf007a3b95ccc5a1bd2b` == R3-93 export).
4. **Conflicts**: none. `git status --short` after patches (excl. `?? KernelSU/`) = **43 files** (33 R3-103 + 7 KSU + 3 vsm); no `.rej`/`.orig`, no fuzz. `r3_103`, `r3_55` files not touched by KSU/vsm patches.
5. **Config**: `/root/r3_108/juniper_defconfig` = `/root/r3_100/juniper_defconfig` (R3-79 + 13 KSU lines) + blank + `# Vsmart vsm class / oeminfo stub (R3-93)` + `CONFIG_SYSFS_VSM_CLASS=y` + `CONFIG_VSM_OEMINFO=y` (from `_r3_93/juniper_vsm_fragment.config`). Diff vs `r3_103/juniper_defconfig` = only those 15 KSU/VSM lines. `out/.config` = defconfig; `olddefconfig` rc=0 (`logs/olddefconfig.log`, only the usual host gcc `-Wdangling-pointer` warning from kconfig). Resolved delta vs R3-103 `keep/resolved.config` = 48 diff lines, **all** `CONFIG_KSU*` / `CONFIG_SYSFS_VSM_CLASS` / `CONFIG_VSM_OEMINFO` (`config_delta_vs_r3_103_resolved.diff`); no other option changed.
   Key values: `CONFIG_LOCALVERSION="-perf"`, `CONFIG_MODVERSIONS=y`, `CONFIG_MODULE_SIG=y`, `# CONFIG_MODULE_SIG_FORCE is not set`, `CONFIG_MODULE_SIG_ALL=y`, `CONFIG_MODULE_SIG_SHA512=y`, `CONFIG_KALLSYMS_ALL=y`, `# CONFIG_KPROBES is not set`, `CONFIG_COMPAT=y`, `CONFIG_SECURITY_SELINUX=y`, `CONFIG_CFG80211=y`, `CONFIG_SEC_NFC=y`, `CONFIG_TOUCHSCREEN_SYNAPTICS_TCM=y`, `CONFIG_KSU=y`, `CONFIG_KSU_MANUAL_HOOK=y`, `# CONFIG_KSU_TRACEPOINT_HOOK is not set`, `# CONFIG_KSU_SUSFS is not set`, `CONFIG_KSU_MULTI_MANAGER_SUPPORT=y`, `CONFIG_KSU_MANUAL_HOOK_AUTO_{SETUID,INITRC,INPUT}_HOOK=y`, `CONFIG_SYSFS_VSM_CLASS=y`, `CONFIG_VSM_OEMINFO=y`.
6. **Build**: `/root/r3_108/build.sh` (same env as R3-103: `env_clang12_android.sh` clang-r416183b, `CC=clang`, `CLANG_TRIPLE=aarch64-linux-gnu-`, `CROSS_COMPILE=aarch64-linux-android-`), launched detached (`nohup setsid`), polled. **rc=0**, start `2026-12-21T11:07:37Z`, end `11:10:37Z` = **180 s**. `logs/build.log` 485 lines; 0 error lines; 41 clang `warning:`; 174 dtc `Warning (`; 2 genksyms `gsi_write_channel_scratch` — exactly R3-79/R3-100/R3-103 baseline. KSU lines in log: `BakaSU version code: 35341`, `version name: v1.0.0-5a0e8dd6-dirty`, `Supported Managers: KernelSU Official, KOWSU, BakaSU`, `KERNEL_TYPE: Non-GKI`, `using Manual Hook`, `ksu_handle_{execveat,faccessat,stat,newfstat_ret,fstat64_ret,sys_reboot} found`, `LSM hooks for setuid hooks`, `LSM hooks for init rc hooks`, `input_handler for input hooks`, all compat probes found. 0 log lines mention vsm (no warnings from `vsm_oeminfo.c`).

## 3. Verification (from `/root/r3_108/out`, before cleanup; full log `evidence_wsl.txt`)

### 3.1 Artifacts

| artifact | bytes | sha256 |
|---|---:|---|
| `arch/arm64/boot/Image.gz` | **11,098,802** | **`ad5c9a4d0a3aaa6dfd203d8896f9fe90c0f2b0e66f908aa0caad7fe2a2e41fd8`** |
| `arch/arm64/boot/Image` | 30,845,440 | `6865e34ab7e64bb10bbc73c4e7aef0c777281e1978bbf53299ac3a9e0b1128e2` (= zcat Image.gz) |
| `vmlinux` (deleted) | 274,045,272 | `bddfcc2768d849e91571053e1a0d29b4a81f33af74729db54456c796f443c612` |
| `System.map` | 4,791,143 (111,609 lines) | `39ce64e4477e9ad2de153fafbef09cff9189d138c18f53e5369b51378f40b4b9` |
| `Module.symvers` | 632,289 (11,488 lines) | `2670996ae1e19d3f8c8f9504e46172ff2e6b047d14f9b8e76c543f0a6685a21b` |
| `.config` | 157,013 | `a3c2bc392179749e73b81bb833e6302be711117fe1b0ec30b4adf13c8a65bf96` |

`gzip -t` OK; `zcat Image.gz | sha256sum` = Image sha256; `file Image`: `Linux kernel ARM64 boot executable Image, little-endian, 4K pages`; `kernelrelease=4.14.117-perf+`; banner above.

### 3.2 Symbols / strings

- **KernelSU** (`System.map`): **269 `ksu_*`** entries (218 `T/t`), 2 `kernelsu*` (`kernelsu_init`, `kernelsu_exit`), `__initcall_kernelsu_init6`; key hooks present: `ksu_handle_execveat`, `ksu_handle_post_execveat`, `ksu_handle_faccessat`, `ksu_handle_stat`, `ksu_handle_newfstat_ret`, `ksu_handle_fstat64_ret`, `ksu_handle_sys_reboot`, `ksu_handle_setuid`, `ksu_handle_setresuid`, `ksu_handle_initrc`, `ksu_handle_umount`, `ksu_handle_devpts`, `ksu_ksud_init`, `ksu_supercall_handle_ioctl`, `ksu_supercalls_init`, `ksu_lsm_hook_built_in_init`. Image strings: `KernelSU` 385, `kernelsu` 6, `ksud` 12, `/data/adb/ksud` 8, `u:r:ksu:s0` 5, `v1.0.0` 1, `5a0e8dd6` 1, `v1.0.0-5a0e8dd6-dirty` 1, `ksu_handle_execveat` 1, `BakaSU` 0 (same as R3-100); init.rc injection lines (`exec u:r:ksu:s0 root -- /data/adb/ksud post-fs-data|services|boot-completed`) present (4 lines).
- **vsm** (`System.map`): `vsm_device_create` `ffffff8008804f10 T`, `vsm_device_find` `ffffff8008804f88 T`, `vsm_device_destroy` `ffffff8008804ff0 T` (exported; CRCs in symvers `0x64fb824a`, `0x9664fa53`, `0xb9214283` — identical to R3-93 build); `vsm_class_create` (`t`) + `__initcall_vsm_class_create3s`; `vsm_stub_init` (`t`) + `__initcall_vsm_stub_init6`; `vsm_buyer_code_setup` + `__setup_vsm_buyer_code_setup`; `vsm_match_name`, `vsm_doubletap_enable_{show,store}`, `vsm_get_fw_ver_ic_show`, `vsm_get_fw_ver_bin_show`, `vsm_get_ic_name_show`, `vsm_get_ic_vendor_show`, `vsm_sku_{show,store}`, `vsm_buyer_code_{show,store}`, `vsm_oeminfo_write_partition`; data: `vsm_tsp_attr_group`, `vsm_oeminfo_attr_group`, `vsm_tsp_attrs`, `vsm_oeminfo_attrs`, 7 `dev_attr_vsm_*`, `vsm_class`. Image strings: `Gesture Mode:%s` 1, `IC:td4320` 1, `synaptics_tcm` 6, `buyer_code` 5, `doubletap_enable` 1, `get_fw_ver_ic` 1, `get_fw_ver_bin` 1, `get_ic_name` 1, `get_ic_vendor` 1, `androidboot.buyercode=` 1, `vsm class created` 1, `devinfo:get_buyer_code_bl()` 1, `vsm,oem-devinfo` 0 (expected, ginkgo has no DT node — same R3-93 checklist).
- **Touch / NFC preserved**: `syna_tcm_*` 104 symbols; `update_tpfw_register_client`, `update_tpfw_unregister_client`, `update_tpfw_notifier_call_chain`, `syna_tcm_spi_probe`, `syna_tcm_probe`, `syna_resume_work_queue`, `syna_update_tpfw_fb_notifier_callback`, `zeroflash_syncbox`, `zeroflash_do_f35_firmware_download`, `zeroflash_do_romboot_firmware_download`, `zeroflash_sysfs_hdl_store`; **29 `sec_nfc*`** symbols (full list in `evidence_wsl.txt`); strings `sec-nfc` 9, `wt-touch,touchscreen` 1, `synaptics,tcm-spi` 1, `hdl_firmware.img` 1.

### 3.3 Modules / DTBs

- **10 `.ko`** (same set as R3-103): `rdbg`, `mpq-adapter`, `mpq-dmx-hw-plugin`, `msm-geni-ir`, `mmc_test`, `wil6210`, `msm_11ad_proxy`, `lcd`, `efivarfs`, `br_netfilter`; all `vermagic=4.14.117-perf+ SMP preempt mod_unload modversions aarch64`; 0/10 signed.
- **14 `.dtb`** — all 14 sha256 **byte-identical to R3-103** (`r3_108_dtbs.sha256` dir-diff vs `_r3_103/r3_103_dtbs.sha256` empty).

### 3.4 Stock ABI gate and stock-module audit

```
$ python -I -X utf8 agents_out/_r3_modabi/compare_symvers.py agents_out/_r3_108/Module.symvers
stock symbols: 11459   new symbols: 11488   common: 11433   match: 10667   mismatch: 766
only_in_stock: 26   only_in_new: 55
module_layout: stock=0x28758ded new=0x28758ded -> MATCH
critical (938 symbols imported by stock modules): match=938 mismatch=0 missing=0
rc=0 (PASS)
```

- Full list saved `symvers_gate_all.txt` (766 mismatches); `--all` rc=0.
- **Delta vs R3-103** symvers: **only +3 lines** (`vsm_device_create` `0x64fb824a`, `vsm_device_find` `0x9664fa53`, `vsm_device_destroy` `0xb9214283`); **0 KSU exports** (KernelSU adds no exports, as in R3-100). Hence match stays 10667, mismatch 763 -> 766 (the 3 new vsm exports mismatch stock CRCs `0x8c3d2c26` / `0x12872df6` / `0xe1d33643` — expected, documented in R3-93: ginkgo struct/API layout differs; no stock `.ko` imports any of them), only_in_stock 29 -> 26, only_in_new 55 (3 symbols were already in stock symvers so they did not add to only_in_new).
- **Premise note**: the task expected "totals >= 10667 match / <=763 mismatch"; the correct expectation with the R3-93 vsm driver is **766 mismatch** (763 + 3 vsm CRCs), because those 3 exports exist in stock symvers but cannot have stock CRC on ginkgo. Match (10667) and the stock-module gate (938/0/0) are exactly as required.
- **39 stock vendor `.ko` audit** (`check_stock_modules.py`, reuses R3-106 parser; output `stock_modules_audit.txt`): total `__versions` entries **3243**, kernel match **2784**, module-provided ok **459**, **mismatch 0, missing 0**, `layout_ok=39/39`, **39/39 modules pass all checks** (vermagic exact match + layout + all CRCs). Requires `pyelftools` from user site-packages (do not use `-I`).
- `CONFIG_MODULE_SIG_FORCE` not set -> stock signed `.ko` load with taint `'E'` (unchanged from R3-79/R3-103).

## 4. Exported artifacts — `agents_out/_r3_108/` (sha256sums.txt, 31 entries, `sha256sum -c` all OK)

- `Image.gz` (11,098,802 B, `ad5c9a4d…`), `System.map` (4,791,143 B, `39ce64e4…`), `Module.symvers` (632,289 B, `2670996a…`), `resolved.config` (`a3c2bc39…`), `juniper_defconfig` (`4d0e311f…`), `kernel.release` (`4.14.117-perf+`), `vsm_fragment.config`.
- `r3_108_integrated_v3.patch` (435,934 B, 13,582 lines, 43 files, 6601+/2221−, sha256 `b7ea1b86f59d8ef1798525d911045f8a1c8cf47833e2fe35bd8839bb70fbdb9e`; validated: `git apply --reverse --check` on built tree OK, `GIT_INDEX_FILE` pristine-HEAD `git apply --cached --check` OK).
- `r3_108_delta_vs_r3_103.patch` (21,954 B, 10 files: 6 KSU hooks + `drivers/kernelsu` symlink + 2 misc Kconfig/Makefile + `vsm_oeminfo.c`, sha256 `0422612f6388d351b5a447d801ba2a24add75d542c250164d8bb40012c724bd5`; reverse check OK).
- `patches/`: `r3_100_ksu_kernel_hooks_vs_ginkgo.patch` (`38ed13cc…`), `r3_100_bakasu_v1.0.0_local_fixups.patch` (`7290a895…`), `vsm_oeminfo.patch` (`64b12b58…`), `r3_103_combined_v2.patch` (`c4395e9b…`).
- `build.log`, `build.rc` (`0`), `build.start`, `build.end`, `build_wrapper.log`, `build.sh`, `env_clang12_android.sh`, `olddefconfig.log`.
- `evidence_wsl.txt`, `symvers_gate.txt`, `symvers_gate_all.txt`, `stock_modules_audit.txt`, `check_stock_modules.py`, `config_delta_vs_r3_103_resolved.diff`, `r3_108_dtbs.sha256`, `dtb_diff_vs_r3_103.txt` (empty), `git_status_base.txt`, `git_status_after_patches.txt`, `sha256sums.txt`.
- Note: `KernelSU/` source (full git clone, tag v1.0.0 + 1-line fixup) is **not** in the combined patch (separate repo); it lives in `/root/r3_108/src/KernelSU` and is reproduced by `git clone https://github.com/Baka-SU/BakaSU KernelSU && git -C KernelSU checkout v1.0.0 && git -C KernelSU apply patches/r3_100_bakasu_v1.0.0_local_fixups.patch`.

## 5. WSL state / disk

- Kept: `/root/r3_108/{src (43-file tree + KernelSU checkout, 1.3 GB), keep/{Image.gz,System.map,Module.symvers,resolved.config,kernel.release}, logs/, patches/, build.sh, env_clang12_android.sh, juniper_defconfig, vsm_fragment.config, r3_108_integrated_v3.patch, r3_108_delta_vs_r3_103.patch}`.
- Deleted: `/root/r3_108/out` (2.4 GB) after export. WSL `/` = 97 G used / **860 G free** (1007 G total).
- Untouched verified: `/root/r3_103` (33 changed files; Image.gz `94e9d8df…`, Module.symvers `28a32f75…`, System.map `a04e665e…` unchanged), `/root/r3_79` (24 files, `aaaa56b1…`), `/root/r3_100` (`979e7bca…`), `/root/r3_93` (`b09366d3…`). Phone not touched; no commit/push.

## 6. Caveats

- **KernelSU is a non-stock ABI addition in code only**: it adds 0 exported symbols (`Module.symvers` diff vs R3-103 = 3 vsm lines only), so the stock CRC gate remains 938/0/0 and 39/39 `.ko` resolve. It hooks `fs/exec.c`, `fs/open.c`, `fs/stat.c`, `kernel/reboot.c` (manual hook), LSM setuid/init.rc + input_handler auto hooks; `path_umount` only weak fallback (no `fs/namespace.c` backport); no SUSFS/KPROBES.
- **vsm exports**: 3 symbols in stock symvers have different CRCs (ginkgo vs stock struct layout) — harmless for stock `.ko` (none import them); userspace `/sys/class/vsm/{oeminfo/tsp}` ABI reproduces stock strings/modes (R3-93). `vsm,oem-devinfo` DT string absent (stub creates devices from initcall).
- **Android 16 userspace risks** for BakaSU remain exactly those of R3-100 §6 (init.rc path `/system/etc/init/hw/init.rc`, SELinux `u:r:ksu:s0`, manager `BakaSU_v1.0.0_35341-arm64-v8a-release.apk` package `com.resukisu.resukisu`, sideload/`ksud install`). Untested on phone.
- **Boot-test pair**: R3-103's pair is marked "NOT FLASHED; do not flash before R3-95 diagnosis" — same caution applies before using any boot pair.

## 7. Boot-pair build command hint (NOT run here)

From repo root `C:\Users\Ignat\Downloads\Experiment\vsmart` (host Python 3.13; `cryptography` needed; all input paths verified on disk):

```bash
python -I -X utf8 agents_out/_r3_boottest/build_boot_k37test.py \
  --boot-new     agents_out/_keycheck/newavb/boot_new.img \
  --boot-stock   agents_out/_keycheck/boot_stock.img \
  --kernel       agents_out/_r3_108/Image.gz \
  --vbmeta-stock refs/backup/vbmeta.img \
  --vbmeta-new   agents_out/_keycheck/newavb/vbmeta_new.img \
  --key          root/avb_unlock/testkey_rsa4096.pem \
  --out-dir      agents_out/_r3_boottest/out_r3_108
```

Expected output: `out_r3_108/boot_r3_108.img` (kernel_size 11,098,802; ramdisk 833,898; dtb 512,494; deterministic) + `out_r3_108/vbmeta_r3_108.img` (64 KB, top blob 4800 B, HASH boot recomputed to the new boot image). `--vbmeta-new` is optional (structural diff reference only).

## 8. Reproduction (WSL Debian root)

```bash
mkdir -p /root/r3_108/{logs,keep,patches,out}
cp -a /root/r3_103/src /root/r3_108/src
cp /root/r3_103/env_clang12_android.sh /root/r3_108/
cd /root/r3_108/src
git clone https://github.com/Baka-SU/BakaSU KernelSU && git -C KernelSU checkout v1.0.0
git -C KernelSU apply /root/r3_108/patches/r3_100_bakasu_v1.0.0_local_fixups.patch
git apply /root/r3_108/patches/r3_100_ksu_kernel_hooks_vs_ginkgo.patch
git apply /root/r3_108/patches/vsm_oeminfo.patch
cp /root/r3_100/juniper_defconfig /root/r3_108/juniper_defconfig   # + 2 VSM lines (see §2.5)
cp /root/r3_108/juniper_defconfig /root/r3_108/out/.config
source /root/r3_108/env_clang12_android.sh && export LC_ALL=C LANG=C
make O=/root/r3_108/out ARCH=arm64 CC="$CC" CLANG_TRIPLE="$CLANG_TRIPLE" CROSS_COMPILE="$CROSS_COMPILE" HOSTCFLAGS="$HOSTCFLAGS" olddefconfig
bash /root/r3_108/build.sh     # make -j12 all -> out/..., rc=0, ~180 s
cd /root/r3_108/src && git add -N drivers/kernelsu drivers/misc/vsm_oeminfo.c
git diff HEAD > /root/r3_108/r3_108_integrated_v3.patch
# host:
python -I -X utf8 agents_out/_r3_modabi/compare_symvers.py agents_out/_r3_108/Module.symvers   # rc=0, 938/0/0
python -X utf8 agents_out/_r3_108/check_stock_modules.py                                       # 39/39
```
