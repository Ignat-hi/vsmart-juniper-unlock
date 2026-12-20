# 23 — Proprietary / prebuilt file audit: `device_tree_juniper` vs `device_tree_extracted`

Read-only audit (no adb, no phone, nothing modified in the tree). Tools used: `find`/`stat`, `sha256sum`, `cmp`, `file`, `gzip`/Python 3.13 `-I` (struct parsing of boot/dtbo/FDT/ELF/LP headers), and `python -I verify_device_tree.py` (read-only).

## 1. Verdict

| Directory | Files | Total size | Empty files |
|---|---:|---:|---:|
| `device_tree_juniper/` | 49 | 13,304,838 B (12.69 MiB) | 0 |
| `device_tree_extracted/` | 57 | 1,040,585 B (0.99 MiB) | 0 |

* **Proprietary/prebuilt blobs in the device tree: 36 files, 13,214,541 B (12.60 MiB)**
  * 11 prebuilt boot images: 12,025,261 B — `prebuilt/Image.gz` (11,394,799), `prebuilt/dtbo.img` (117,968), `prebuilt/dtb/00..08.dtb` (9 files, 512,494).
  * 25 recovery-root vendor ELFs: 1,189,280 B — 4 in `recovery/root/system/bin/` (54,752), 20 in `recovery/root/vendor/lib64/` (1,105,504), 1 in `recovery/root/vendor/lib64/hw/` (29,024).
* Non-blob build files: 13 files, 90,297 B — 5 `.mk` (9,904), 2 init rc (8,538), 4 fstab/flags (12,432: 2 canonical + 2 root mirrors), `README_BUILD.md` (14,608), `verify_device_tree.py` (44,815).
* **Makefile references: 0 missing, 0 empty.** All 5 `BoardConfig.mk` file/dir refs, the `AndroidProducts.mk` -> `twrp_juniper.mk` ref and the `twrp_juniper.mk` -> `device.mk` ref resolve to existing, non-empty files. (External AOSP/TWRP/twrp-common refs are outside the tree, see §3.)
* **Binary validity: all pass** — gzip kernel, dtbo table, 9 FDT blobs, 25 aarch64 ELFs, and the extraction captures (LP metadata, gzip config, device-tree property `.bin`s).
* **No `proprietary-files.txt`, no busybox, no prebuilt TWRP/recovery image** anywhere in the workspace (blobs are shipped directly under `recovery/root/`; `TW_USE_TOOLBOX := true` uses TWRP's built-in toybox).
* `verify_device_tree.py`: **52 checks, 52 PASS, exit 0**.

## 2. Device tree blob inventory

### 2.1 Prebuilt kernel / dtbo / dtb — 11 files, 12,025,261 B

| File | Size (B) | Magic / parse result | SHA-256 | Provenance check |
|---|---:|---|---|---|
| `prebuilt/Image.gz` | 11,394,799 | gzip `1f 8b 08`, max compression; decompresses to 32,981,504 B = ARM64 `Image` (magic `ARMd` @0x38, "Linux version 4.14.117-perf+") | `d5c73d254f0236f21d81117724fe5533738f1c1d76d4c881621b10c018ca8767` | == `root/firmware/boot_kernel.bin`; == kernel slice of stock `root/firmware/boot.img` (`ANDROID!`, hdr v2, kernel 11394799 @0x1000, kernel_addr 0x8000, ramdisk 809598 @0xadf000, ramdisk_addr 0x01000000, tags 0x100, pagesize 4096, dtb_size 512494 @0x01f00000, os_version 0x1400014c = 10.0.0/2020-12; cmdline == `BoardConfig.mk`) |
| `prebuilt/dtbo.img` | 117,968 | dt_table_header BE magic `0xd7b7ab1e`, total_size 117,968 (== file size), header_size 32, entry_size 32, count 1, entries_off 32, page 4096, ver 0; entry0: size 117,904 @0x40, id/rev/custom 0, FDT magic `d00dfeed` | `79b1fa6a6b89c9d962a331894612312fedc73d71130e4489997fbac28a8b4498` | == `refs/_dtbo_trimmed.img`; == first 117,968 B of full 24 MiB `refs/backup/dtbo.img.gz` (full image also has `AVBf` footer at 0x17ffc00); == stock `recovery.img` `recovery_dtbo` (size 117,968 @ offset 0x149d000) |
| `prebuilt/dtb/00.dtb` | 54,743 | FDT v17, totalsize 54,743 == file size; `qcom,apq8016-sbc` | `b9157f69ca534ee022aeab18f00fc61b345c06372189af7cad1c7bf84ece04c1` | == `refs/_dtb_split/00.dtb` |
| `prebuilt/dtb/01.dtb` | 33,269 | FDT v17, totalsize == size; `qcom,apq8096-db820c` | `073fb1995bc30c53d9db6f0a702b8c9e61a1bf626cea7e23f33a5d7a29db5c42` | == `refs/_dtb_split/01.dtb` |
| `prebuilt/dtb/02.dtb` | 4,065 | FDT v17, totalsize == size; `qcom,ipq8074-hk01` | `c870adec605c0109630d34f4f5207655c09bdb58f382278f5891587faa8955c6` | == `refs/_dtb_split/02.dtb` |
| `prebuilt/dtb/03.dtb` | 46,749 | FDT v17, totalsize == size; `qcom,msm8916-mtp` | `75df380a33f37803e360c7c25f181ae57a4dacdd6e1e22061470edbef0f76b97` | == `refs/_dtb_split/03.dtb` |
| `prebuilt/dtb/04.dtb` | 5,306 | FDT v17, totalsize == size; `lg,bullhead` | `daac83fa3cf8e5ca0bc4a387cb830dd3021151197f9d60ea438c53ac546dd640` | == `refs/_dtb_split/04.dtb` |
| `prebuilt/dtb/05.dtb` | 4,753 | FDT v17, totalsize == size; `huawei,angler` | `aef4a1c033c98c54dfc3dbe54d18c13babe7573eb6aa04862ee7af1070832151` | == `refs/_dtb_split/05.dtb` |
| `prebuilt/dtb/06.dtb` | 27,379 | FDT v17, totalsize == size; `qcom,msm8996-mtp` | `1cb26c9a5b46ce04f4d750f2442770eca00cddf365df96cbe220640e338acc3a` | == `refs/_dtb_split/06.dtb` |
| `prebuilt/dtb/07.dtb` | 336,057 | FDT v17, totalsize == size; `qcom,trinket` (**the device DTB, `dtb_idx=7`**) | `360c8521c0e787e732586f335959dc1ee99960fa50b1d9af8e600ef797667142` | == `refs/_dtb_split/07.dtb` |
| `prebuilt/dtb/08.dtb` | 173 | FDT v17, totalsize 173 == file size; `qcom,rtic-id` (tiny but valid stock blob) | `c3c97b718d3ad95bb97337cde512600530c0b31c550e203972b52371cdcfff38` | == `refs/_dtb_split/08.dtb` |

Concatenation `00..08.dtb` = 512,494 B, sha256 `1fd9acf560d9fcee2ec79fdd9f7c747b92d473e8a9fe65afffe61cb3d3eeacc8` == `refs/_dtb.bin` == the dtb region embedded in stock `boot.img` (at 0xba5000, 512,494 B) and in stock `recovery.img` (`dtb_size` 512,494). Order matters: ABL selects index 7.

### 2.2 Recovery-root proprietary blobs — 25 files, 1,189,280 B

All 25 are ELF64 LSB, `e_machine` 183 (AArch64), ET_DYN, stripped, linked for Android 29; the 4 executables have interpreter `/system/bin/linker64`. Sizes and SHA-256 match the `BLOBS` manifest in `verify_device_tree.py`.

**`recovery/root/system/bin/` — 4 files, 54,752 B**

| File | Size (B) |
|---|---:|
| `qseecomd` | 19,848 |
| `android.hardware.gatekeeper@1.0-service-qti` | 11,520 |
| `android.hardware.keymaster@4.0-service-qti` | 11,784 |
| `vendor.qti.hardware.qseecom@1.0-service` | 11,600 |

**`recovery/root/vendor/lib64/` — 20 files, 1,105,504 B**

| File | Size (B) | | File | Size (B) |
|---|---:|---|---|---:|
| `libGPreqcancel.so` | 23,768 | | `libqisl.so` | 23,944 |
| `libGPreqcancel_svc.so` | 27,792 | | `libqtikeymaster4.so` | 96,000 |
| `libQSEEComAPI.so` | 35,968 | | `librpmb.so` | 36,456 |
| `libStDrvInt.so` | 15,336 | | `libsecureui.so` | 33,192 |
| `libdiag.so` | 186,968 | | `libsecureui_svcsock.so` | 38,440 |
| `libdrmfs.so` | 36,472 | | `libssd.so` | 15,320 |
| `libdrmtime.so` | 19,464 | | `libtime_genoff.so` | 15,152 |
| `libkeymasterdeviceutils.so` | 19,536 | | `vendor.display.config@1.0.so` | 135,968 |
| `libkeymasterprovision.so` | 32,272 | | `vendor.qti.hardware.qseecom@1.0.so` | 127,064 |
| `libkeymasterutils.so` | 42,696 | | `vendor.qti.hardware.tui_comm@1.0.so` | 143,696 |

**`recovery/root/vendor/lib64/hw/` — 1 file, 29,024 B**

| File | Size (B) |
|---|---:|
| `android.hardware.gatekeeper@1.0-impl-qti.so` | 29,024 |

Provenance: 8 blobs are byte-identical to `root/device/` copies (`qseecomd`, `android.hardware.keymaster@4.0-service-qti`, `libQSEEComAPI.so`, `libkeymasterdeviceutils.so`, `libkeymasterutils.so`, `libqtikeymaster4.so`, `vendor.qti.hardware.qseecom@1.0.so`, `vendor.qti.hardware.qseecom@1.0-service` — independently re-hashed, all MATCH). The other 17 come from `root/firmware/google_ota_673c346d.zip` (`vendor.new.dat.br` -> ext4) per `README_BUILD.md`; that OTA source is not unpacked in the workspace, so those 17 rest on the embedded SHA manifest only.

`DT_NEEDED` closure (parsed from all 25 ELFs): 31 unique names — 13 resolve to local `vendor/lib64` `.so`s; the other 18 are expected from the TWRP 12.1 recovery system image and are **not in the tree**: `android.hardware.gatekeeper@1.0.so`, `android.hardware.keymaster@4.0.so`, `libbase.so`, `libbinder.so`, `libc++.so`, `libc.so`, `libcrypto.so`, `libcutils.so`, `libdl.so`, `libhardware.so`, `libhidlbase.so`, `libhidltransport.so`, `libhwbinder.so`, `libion.so`, `liblog.so`, `libm.so`, `libutils.so`, `libxml2.so`. All 18 are on the script's `TWRP_PROVIDED_LIBS` allow-list (which cannot be verified offline without the TWRP source tree).

## 3. Makefile references vs present files

| Makefile | Reference | Resolves to | Status |
|---|---|---|---|
| `Android.mk` | `$(call all-makefiles-under,$(LOCAL_PATH))` | no `.mk` in subdirectories (5 `.mk` only at tree root) | OK (nothing to include) |
| `AndroidProducts.mk` | `$(LOCAL_DIR)/twrp_juniper.mk` | `twrp_juniper.mk` | exists, 1,182 B |
| `twrp_juniper.mk` | `$(SRC_TARGET_DIR)/product/base.mk` | external AOSP build tree | external (not in tree, expected) |
| `twrp_juniper.mk` | `$(SRC_TARGET_DIR)/product/core_64_bit.mk` | external AOSP build tree | external (expected) |
| `twrp_juniper.mk` | `vendor/twrp/config/common.mk` | external TWRP source tree | external (expected) |
| `twrp_juniper.mk` | `device/vsmart/juniper/device.mk` | `device.mk` | exists, 1,097 B |
| `BoardConfig.mk` | `TARGET_PREBUILT_KERNEL := $(DEVICE_PATH)/prebuilt/Image.gz` | `prebuilt/Image.gz` | exists, 11,394,799 B |
| `BoardConfig.mk` | `BOARD_PREBUILT_DTBIMAGE_DIR := $(DEVICE_PATH)/prebuilt/dtb` | `prebuilt/dtb/` | dir, 9 files, 512,494 B |
| `BoardConfig.mk` | `BOARD_PREBUILT_DTBOIMAGE := $(DEVICE_PATH)/prebuilt/dtbo.img` | `prebuilt/dtbo.img` | exists, 117,968 B |
| `BoardConfig.mk` | `TARGET_RECOVERY_FSTAB := $(DEVICE_PATH)/recovery/root/system/etc/recovery.fstab` | canonical fstab | exists, 3,883 B |
| `BoardConfig.mk` | `TARGET_RECOVERY_DEVICE_DIRS += $(DEVICE_PATH)` | tree dir; build copies `recovery/root/*` | dir exists; 29 files, 1,204,034 B |
| `device.mk` | `PRODUCT_SOONG_NAMESPACES += $(LOCAL_PATH)` | tree dir | exists |
| `device.mk` | `PRODUCT_PACKAGES_ENG += qcom_decrypt qcom_decrypt_fbe` | external `device/qcom/twrp-common` packages | external (README documents the required clone) |
| `recovery/root/init.recovery.qcom.rc` | `import /init.recovery.qcom_decrypt.rc` | external `device/qcom/twrp-common` | external (expected) |

`recovery.fstab` / `twrp.flags` by-name devices: 17 names referenced, 13 physical names present in `device_tree_extracted/partitions/by_name_sizes.txt`; the 4 logical (`system`, `product`, `vendor`, `csc`) are in `super_lp_metadata.txt` (`qti_dynamic_partitions`). No missing partition names.

**Referenced vs present:** 49 files present, 0 missing, 0 empty. 42 files are consumed by the build (11 prebuilts + canonical fstab directly + 2 makefiles + 29 files under `recovery/root/` via `TARGET_RECOVERY_DEVICE_DIRS`). The remaining 7 files are not referenced by any `.mk`:

| Unreferenced file | Size (B) | Note |
|---|---:|---|
| `recovery.fstab` (root mirror) | 3,883 | byte-identical duplicate of canonical `recovery/root/system/etc/recovery.fstab` (sha `de3cb155…426725`) — NOT copied into ramdisk by the build |
| `twrp.flags` (root mirror) | 2,333 | byte-identical duplicate of canonical `recovery/root/system/etc/twrp.flags` (sha `87128303…3070ee`) — NOT copied into ramdisk |
| `README_BUILD.md` | 14,608 | docs |
| `verify_device_tree.py` | 44,815 | offline validation script |
| `Android.mk` | 1,143 | build entry-point makefile |
| `AndroidProducts.mk` | 712 | build entry-point makefile |
| `BoardConfig.mk` | 5,770 | build entry-point makefile |

## 4. `device_tree_extracted/` inventory

57 files, 1,040,585 B, 0 empty. 48 text dumps (481,230 B: `props/`, `fstab/`, `fstab/init_hw/`, `partitions/*.txt`, `configs/*.txt|.xml`, `hardware/` dumps, `SUMMARY.md`) + 9 binary captures (559,355 B). **No ELF/vendor blobs, no `proprietary-files.txt`, no busybox/twrp binary here.**

| Binary capture | Size (B) | Validation |
|---|---:|---|
| `partitions/super_head_512k.bin` | 524,288 | LP metadata: geometry magic `0x616c4467` @0x1000, header magic `0x414c5030` @0x3000; sizes agree with `super_lp_metadata.txt` (system 1836347392, product 945614848, csc 367349760, vendor 620224512) |
| `hardware/proc_config.gz` | 34,983 | gzip `1f8b08`; decompresses to 156,165 B (`IKCFG_ST`, `CONFIG_ARM64=y`); sha `7119636e…e6300` == `root/device/config.gz` == `../config.gz` |
| `configs/device-tree_compatible.bin` | 39 | strings `qcom,trinket-qrd`, `qcom,trinket`, `qcom,qrd` |
| `configs/device-tree_model.bin` | 4 | `QRD\0` |
| `configs/dt_name.bin` | 1 | `00` (empty DT name) |
| `configs/dt_qcom,board-id.bin` | 8 | BE `0000000b 00000000` (board-id 11, 0) |
| `configs/dt_qcom,msm-id.bin` | 8 | BE `0000018a 00000000` (msm-id 394, 0) |
| `configs/dt_qcom,msm-name.bin` | 8 | `trinket\0` |
| `configs/dt_qcom,pmic-name.bin` | 16 | `pm6125 + pmi632\0` |

## 5. Missing / unreferenced / suspicious

**Missing:** none — 0 missing, 0 empty in both directories; `verify_device_tree.py` 52/52 PASS.

**Unreferenced:** 7 files listed in §3; only 2 are genuinely extraneous (`recovery.fstab`, `twrp.flags` root mirrors), and they are byte-identical duplicates kept in sync by `verify_device_tree.py`.

**Suspicious / noteworthy (none blocking):**
1. **Exec bits:** 48/49 tree files are mode 0644 on NTFS (only `verify_device_tree.py` is 0755). The 4 `recovery/root/system/bin/*` ELFs are not executable in the workspace; `README_BUILD.md` requires `chmod 755 .../recovery/root/system/bin/*` after copying into WSL. Skipping that step would leave services non-executable in the ramdisk. Libraries do not need +x.
2. **External dependencies not in the tree** (expected but unverifiable offline): AOSP `base.mk` / `core_64_bit.mk`, `vendor/twrp/config/common.mk`, `device/qcom/twrp-common` (`qcom_decrypt`, `qcom_decrypt_fbe`, `/init.recovery.qcom_decrypt.rc`), and the 18 TWRP system libraries in §2.2.
3. **Plan-vs-tree deviation (documented):** `refs/twrp_build_plan.md` line 62 suggested `recovery/root/system/lib64/` for 6 libs; the tree ships 20 libs + `hw/` under `recovery/root/vendor/lib64/` (README deviation #3; consistent with the ELFs' `DT_NEEDED` and the `hw/` HIDL passthrough dlopen path).
4. **`dtbo.img` reads as plain "data" under `file`** — expected; it is an Android dt_table_header (`0xd7b7ab1e`), not an FDT. The full 24 MiB partition backup carries an `AVBf` footer at 0x17ffc00; the tree intentionally uses the 117,968-byte trimmed table (matches stock recovery's `recovery_dtbo`).
5. **`08.dtb` is only 173 B** — a valid tiny FDT (`qcom,rtic-id`) and part of the stock boot dtb concat; must not be removed/reordered (index 7 = trinket is load-bearing).
6. **Root mirrors are dead weight for the build**: `recovery.fstab`/`twrp.flags` at the tree root are not read by any makefile or copied to the ramdisk (only `recovery/root/*` is); drift risk if edited without updating the canonical copies. Currently identical.
7. **No build/device test was performed** (per README): ELF closure relies on TWRP 12.1 supplying the 18 system libs; AOSP 12.1 boot-header behavior (`BOARD_INCLUDE_RECOVERY_DTBO`, os_version injection) is unverified offline.

## 6. Evidence snapshot

```
$ python -I verify_device_tree.py            # in device_tree_juniper/
SUMMARY: 52 checks, 52 passed, 0 failed -> PASS   (exit 0)

$ sha256sum prebuilt/Image.gz ../root/firmware/boot_kernel.bin
d5c73d254f0236f21d81117724fe5533738f1c1d76d4c881621b10c018ca8767 *prebuilt/Image.gz
d5c73d254f0236f21d81117724fe5533738f1c1d76d4c881621b10c018ca8767 *../root/firmware/boot_kernel.bin

$ sha256sum prebuilt/dtbo.img ../refs/_dtbo_trimmed.img
79b1fa6a6b89c9d962a331894612312fedc73d71130e4489997fbac28a8b4498 *prebuilt/dtbo.img
79b1fa6a6b89c9d962a331894612312fedc73d71130e4489997fbac28a8b4498 *../refs/_dtbo_trimmed.img

$ cat prebuilt/dtb/*.dtb | sha256sum
1fd9acf560d9fcee2ec79fdd9f7c747b92d473e8a9fe65afffe61cb3d3eeacc8 *-
```
