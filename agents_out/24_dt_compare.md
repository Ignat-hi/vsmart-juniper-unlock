# 24 — Compare `device_tree_extracted` vs `device_tree_juniper`

Read-only comparison (no adb, no phone access, no subagents; all commands bounded).
Workspace: `C:\Users\Ignat\Downloads\Experiment\vsmart`.

## 1. Bottom line

| | `device_tree_extracted/` | `device_tree_juniper/` |
|---|---|---|
| What it is | Raw, read-only survey dump pulled from the **live Vsmart Joy 4 (juniper)** phone via the temporary root daemon (per its `SUMMARY.md`) | Hand-built **TWRP 3.7.1_12 device tree** for `platform_manifest_twrp_aosp` branch `twrp-12.1` (Android 12.1.0_r4), meant for `device/vsmart/juniper/` |
| Buildable? | **No** — no makefiles, no BoardConfig, no binaries/blobs, no prebuilts | **Yes** (structurally; `verify_device_tree.py` passes 52/52; never build-tested per README) |
| Files / size | **57 files / 1,040,585 B** (~1.02 MiB; 1.2 MB on disk) | **49 files / 13,304,838 B** (13 MB) |
| Timestamps | 2026-12-18 01:00–01:18 | 2026-12-20 01:14–01:51 |
| README / notes | `SUMMARY.md` only (6,239 B) — no other README/notes/hidden files | `README_BUILD.md` (14,608 B) + `verify_device_tree.py` (44,815 B) |

`diff -rq device_tree_extracted device_tree_juniper` reports **zero common relative paths** — every top-level entry exists in only one tree. Comparison is therefore by *role* (fstab, BoardConfig/source measurements, blobs, init scripts), not by byte-diff of identical paths.

## 2. `device_tree_extracted` — contents and origin

Origin (from `SUMMARY.md`): **collected from the live phone on 2026-12-18** through a temporary root daemon, read-only, no reboot. It is a measurement/survey bundle for building the TWRP tree, not a device tree.

```
device_tree_extracted/                      57 files, 1,040,585 B
├── SUMMARY.md                              6,239 B  (only notes file; identity, partitions, display/touch, TWRP notes)
├── configs/                               22 files
│   ├── device-tree_*.bin, dt_qcom,*.bin    device-tree properties (compatible qcom,trinket-qrd/qcom,trinket/qcom,qrd;
│   │                                       model QRD; msm-name trinket; pmic "pm6125 + pmi632")
│   ├── odm_vintf_manifest_nfc.xml, vendor_vintf_manifest.xml, vendor_vintf_compatibility_matrix.xml
│   ├── vintf_manifest/ (5 XML fragments)
│   ├── ueventd.rc, vendor_ueventd.rc
│   └── *_ls.txt, sys_devices_soc0.txt, sys_firmware_devicetree_base_ls.txt
├── fstab/                                  8 files
│   ├── fstab.qcom                         5,493 B  = stock /vendor/etc/fstab.qcom (identical to refs/_ramdisk/fstab.qcom)
│   ├── charger_fstab.qti                    652 B  = stock /vendor/etc/charger_fstab.qti (persist only)
│   ├── vold.fstab                         1,629 B  = stock /system/etc/vold.fstab
│   └── init_hw/ (5 stock init rc files)   init.msm.usb.configfs.rc 80,613; init.qcom.factory.rc 7,902;
│                                          init.qcom.rc 36,634; init.qcom.usb.rc 93,385; init.target.rc 16,914
├── hardware/                               9 files
│   ├── proc_config.gz                     34,983 B (kernel config; sha256 == root/device/config.gz == workspace config.gz)
│   ├── proc_version.txt, proc_bus_input_devices.txt
│   ├── dumpsys_SurfaceFlinger_head.txt, dumpsys_display_head.txt, dumpsys_input_head.txt
│   └── sysfs_drm_hwlibs.txt, sysfs_graphics_backlight_leds_power.txt, sysfs_input_i2c_drm.txt
├── partitions/                            11 files
│   ├── by_name_sizes.txt                  2,714 B (90 GPT partitions: name dev sectors)
│   ├── super_lp_metadata.txt              2,651 B (parsed LP metadata: 4 logical partitions + extents + group max)
│   ├── super_head_512k.bin              524,288 B (raw first 512 KiB of super — largest file in the tree)
│   ├── fstab_and_gpt_check.txt, df.txt, proc_mounts.txt, proc_partitions.txt, proc_cmdline.txt,
│   └── proc_bootconfig.txt ("No such file"), lpdump.txt ("Cannot get lpdump service"), proc_version.txt
└── props/                                  6 files
    ├── getprop_root.txt == getprop_shell.txt (38,303 B each)
    └── odm/system/vendor/product_build.prop
```

Key measured facts in it: SM6125 trinket / Android 10 API 29, build `QKQ1.200603.001` / `V441E_RUS_U_A5_201208`, kernel `4.14.117-perf+` (clang 8.0.12, 2020-12-08), A-only, UFS, dynamic partitions in `super` (sda14, 4,831,838,208 B), FBE `ice` + `wrappedkey`, separate `recovery` (sda11, 100,663,296 B).

## 3. `device_tree_juniper` — contents and provenance

Origin (from `README_BUILD.md` and verified hashes below): built 2026-12-20 **from** `device_tree_extracted` (measurements) + `root/firmware/` (kernel, A5 OTA vendor image) + `refs/` (DTB/DTBO splits, `twrp_build_plan.md`, `stock_recovery_notes.md`) + `root/device/` (8 blob copies) + makefile/USB-rc idioms adapted from the ginkgo and Mi A3 `laurel_sprout` TWRP trees.

```
device_tree_juniper/                       49 files, 13,304,838 B
├── Android.mk, AndroidProducts.mk, device.mk, twrp_juniper.mk   small makefiles (~1–1.2 KB each)
├── BoardConfig.mk                         5,770 B
├── recovery.fstab                         3,883 B (root mirror)
├── twrp.flags                             2,333 B (root mirror)
├── README_BUILD.md                       14,608 B
├── verify_device_tree.py                 44,815 B (52 checks, PASS/FAIL table)
├── prebuilt/                             12,025,261 B — 93% of tree size
│   ├── Image.gz                      11,394,799 B
│   ├── dtbo.img                         117,968 B
│   └── dtb/00.dtb..08.dtb               512,494 B total (07.dtb = 336,057 B, the qcom,trinket DTB)
└── recovery/root/                            29 files (25 blobs = 1,189,280 B + 2 init rc + 2 etc files)
    ├── init.recovery.qcom.rc                821 B
    ├── init.recovery.usb.rc               7,717 B
    ├── system/etc/recovery.fstab          3,883 B (canonical; root mirror byte-identical)
    ├── system/etc/twrp.flags              2,333 B (canonical; root mirror byte-identical)
    ├── system/bin/ 4 aarch64 ELF           android.hardware.gatekeeper@1.0-service-qti (11,520),
    │                                       android.hardware.keymaster@4.0-service-qti (11,784),
    │                                       qseecomd (19,848), vendor.qti.hardware.qseecom@1.0-service (11,600)
    └── vendor/lib64/ 20 .so + hw/ 1 .so    FBE/keymaster/gatekeeper decrypt stack (see §6)
```

### Provenance checks (all hashes recomputed here)

| Juniper file(s) | Claimed source | Result |
|---|---|---|
| `prebuilt/Image.gz` (`d5c73d254f0236f2…`) | `root/firmware/boot_kernel.bin` | **byte-identical** (11,394,799 B) |
| `prebuilt/dtbo.img` (`79b1fa6a6b89c9d9…`) | `refs/_dtbo_trimmed.img` | **byte-identical** (117,968 B) |
| `prebuilt/dtb/00..08.dtb` | `refs/_dtb_split/00..08.dtb` | **9/9 byte-identical**; concat sha256 `1fd9acf560d9fcee…` == `refs/_dtb.bin` (512,494 B) |
| root `recovery.fstab` / `twrp.flags` | `recovery/root/system/etc/` copies | **byte-identical** (`de3cb155…` / `87128303…`) |
| 8 decrypt blobs | `root/device/*` | **byte-identical** (see §6) |
| 17 other decrypt blobs | `root/firmware/google_ota_673c346d.zip` → `vendor.new.dat.br` → sdat2img → `vendor.img` (per README) | manifest sha256/size verified in tree; vendor.img not re-extracted here |
| BoardConfig dynamic sizes | extracted `super_lp_metadata.txt` + A5 OTA `dynamic_partitions_op_list` | **match** (system 1,836,347,392 / product 945,614,848 / vendor 620,224,512 / csc 367,349,760; group max 4,827,643,904) |
| BoardConfig physical sizes | extracted `partitions/by_name_sizes.txt` (values are 512-B sectors × 512) | **match**: boot 131072→67,108,864; recovery 196608→100,663,296; dtbo 49152→25,165,824; metadata 32768→16,777,216; cache 1048576→536,870,912; userdata 111683224→57,181,810,688; super 9437184→4,831,838,208 |

`python -I verify_device_tree.py` (run here, read-only) → **52 checks, 52 passed, 0 failed → PASS (exit 0)**. Checks cover inventory, prebuilt hashes vs embedded values and vs workspace sources, dtb order/FDT magic, BoardConfig values/paths, makefile cross-refs, fstab/flags agreement with `by_name_sizes.txt`, init directives, blob sha256 manifest, aarch64 ELF + `DT_NEEDED` closure, root mirrors.

## 4. fstab comparison (the main overlapping concept)

`device_tree_extracted/fstab/fstab.qcom` (5,493 B, sha256 `5f443860…`) is the **stock Android 10 `/vendor/etc/fstab.qcom`** (first-stage + main). It is byte-identical to `refs/_ramdisk/fstab.qcom`. It has 17 non-comment entries.

`device_tree_juniper/recovery.fstab` (3,883 B, sha256 `de3cb155…`) is an **AOSP v2 5-column recovery fstab** with 21 entries, "adapted from stock `/vendor/etc/fstab.qcom` and the stock recovery fstab" (README). The stock recovery ramdisk fstab is NOT in `device_tree_extracted` (normal boot has no `/system/etc/recovery.fstab`; SUMMARY says "No recovery.fstab on device") — it lives in `refs/_stock_recovery.cpio` and is transcribed in `refs/stock_recovery_notes.md` §1 (3,308 B, 10 entries).

### Entries in both (11 rows: system/product/vendor/csc/cache/metadata/data/firmware_mnt/dsp/bt_firmware/misc)

| Mount | `fstab.qcom` (extracted) | `recovery.fstab` (juniper) | Difference |
|---|---|---|---|
| `/system` | `wait,avb=vbmeta_system,logical,first_stage_mount,avb_keys=…` | `wait,logical,first_stage_mount` | AVB and `avb_keys` dropped; mount opts same |
| `/product` | `wait,avb=vbmeta_system,logical,first_stage_mount` | `wait,logical,first_stage_mount` | AVB dropped |
| `/vendor` | `wait,avb,logical,first_stage_mount` | `wait,logical,first_stage_mount` | AVB dropped |
| `/csc` | `wait,logical` | `wait,logical` | identical flags (note: no `first_stage_mount` in either) |
| `/cache` | `nosuid,noatime,nodev,barrier=1` / `wait` | `noatime,nosuid,nodev,barrier=1` / `wait,check` | same mount opts (order differs), adds `check` |
| `/metadata` | `/dev/block/by-name/metadata`, `wait,formattable,wrappedkey,first_stage_mount` | `/dev/block/bootdevice/by-name/metadata`, `wait,formattable,wrappedkey` | `first_stage_mount` dropped, by-name path normalised |
| `/data` | f2fs, `…reserve_root=32768,resgid=1065,fsync_mode=nobarrier` / `latemount,wait,check,formattable,fileencryption=ice,wrappedkey,reservedsize=128M,quota,checkpoint=fs` | identical | **no change** |
| `/vendor/firmware_mnt` | modem vfat ro, `…,context=u:object_r:firmware_file:s0` / `wait` | same opts minus `context=…` / `wait,mounttodecrypt` | adds `mounttodecrypt`, drops SELinux context |
| `/vendor/dsp` | dsp ext4 ro,nosuid,nodev,barrier=1 / `wait` | identical | **no change** |
| `/vendor/bt_firmware` | bluetooth vfat ro, `…,context=u:object_r:bt_firmware_file:s0` / `wait` | same opts minus `context=…` / `wait` | drops SELinux context |
| `/misc` | misc emmc defaults / defaults | identical | **no change** |

Also in both (changed form): `/persist` — `fstab.qcom` mounts persist at **`/mnt/vendor/persist`**, juniper at **`/persist`** (same opts/flags).

### Added in juniper `recovery.fstab` (not in `fstab.qcom`)

- `boot`, `recovery`, `dtbo`, `vbmeta`, `vbmeta_system` — all `emmc defaults`, from `/dev/block/bootdevice/by-name/<name>` (boot/recovery/misc exist in stock recovery fstab; dtbo/vbmeta/vbmeta_system are new — twrp.flags covers all but vbmeta_system).
- `modem /modem emmc`, `bluetooth /bluetooth emmc` — full-partition entries for TWRP backup/flash.
- `/sdcard1`: `/dev/block/mmcblk0p1 auto nosuid,nodev wait`.
- `/usb-otg`: `/dev/block/sdg1 auto nosuid,nodev wait`.

### Dropped from `fstab.qcom` in juniper `recovery.fstab`

- Legacy sysfs/voldmanaged lines: `4784000.sdhci/mmc_host* /storage/sdcard1`, `1da4000.ufshc_card/host* /storage/sdcard1`, `*.ssusb/*.dwc3/xhci-hcd.0.auto* /storage/usbotg` (replaced by block nodes above).
- `/cache_wt` duplicate cache entry, `/dev/block/zram0 swap`.
- RECOVERY-specific: stock recovery fstab's `/data … encryptable=footer` (legacy FDE) was replaced by the boot fstab's `fileencryption=ice,wrappedkey,…` line; stock recovery fstab's `/sdcard` on **`/dev/block/mmcblk1p1`** was NOT carried over (juniper uses `mmcblk0p1` per plan; see §7).

### `twrp.flags` (2,333 B, 17 entries)

Mirrors `refs/twrp_build_plan.md` §2 (laurel_sprout twrp-14.1 layout). Adds TWRP UI/backup flags (`display=`, `backup=1`, `flashimg=1`, `wipeingui`, `storage`, `removable`, `wrappedkey`, `fileencryption=ice`). It deliberately omits `logical`/`avb` (those stay in `recovery.fstab`; verify check 38 confirms block devices agree). `/sdcard1` and `/usb-otg` live only in `twrp.flags`/`recovery.fstab` as above.

### Not carried into juniper

`charger_fstab.qti` (persist-only charger fstab), `vold.fstab` (dev_mount sdcard), the 5 stock `init_hw/*.rc` boot init scripts, `ueventd.rc`/`vendor_ueventd.rc`, VINTF manifests, build.prop dumps, and all hardware/sysfs dumps in `device_tree_extracted` — these were **reference inputs** for values, not copied files. Juniper's two `init.recovery.*.rc` are new TWRP recovery scripts (see §7), not copies of the stock init rc dumps.

## 5. BoardConfig comparison

`device_tree_extracted` contains **no BoardConfig.mk / makefiles** (it is a dump, not a tree). `device_tree_juniper/BoardConfig.mk` values map to the extracted dumps as follows, all confirmed by `verify_device_tree.py` checks 19–26 and by reading the dumps:

- Arch/platform: `TARGET_ARCH arm64`, `cortex-a73`, `TARGET_BOARD_PLATFORM trinket`, `TARGET_BOOTLOADER_BOARD_NAME trinket` ← `props/vendor_build.prop` `ro.board.platform=trinket`, `SUMMARY.md`, `device-tree_compatible.bin`.
- A-only: `AB_OTA_UPDATER=false`, `TARGET_NO_RECOVERY=false`, `BOARD_USES_RECOVERY_AS_BOOT=false` ← `partitions/fstab_and_gpt_check.txt` (separate `recovery` sda11; no `_a/_b` slots).
- Partition sizes: byte values = extracted `by_name_sizes.txt` sectors × 512 (see provenance table).
- Dynamic partitions: `BOARD_SUPER_PARTITION_SIZE 4831838208`, group `qti_dynamic_partitions` max `4827643904`, partition sums 3,769,536,512 ← `partitions/super_lp_metadata.txt`; **A5 OTA `dynamic_partitions_op_list`** (read from `root/firmware/google_ota_673c346d.zip`) confirms system 1836347392 / product 945614848 / vendor 620224512 / csc 367349760. This corrects `refs/twrp_build_plan.md` §2, which used older **A3 OTA** (`update.zip`) numbers 1912471552 / 945577984 / 620171264 / 292241408.
- Filesystems: userdata f2fs, cache/system/vendor/product/csc ext4 ← `fstab.qcom` and `df.txt`/`proc_mounts.txt`.
- Kernel/boot: `TARGET_PREBUILT_KERNEL prebuilt/Image.gz`, base `0x00000000`, pagesize 4096, kernel offset 0x8000, ramdisk offset 0x01000000, tags 0x100, header v2, DTB offset 0x01f00000, `BOARD_INCLUDE_DTB_IN_BOOTIMG`, `BOARD_PREBUILT_DTBIMAGE_DIR prebuilt/dtb`, `BOARD_PREBUILT_DTBOIMAGE prebuilt/dtbo.img` ← SUMMARY's boot.img header + `proc_cmdline.txt` (`androidboot.dtbo_idx=0 androidboot.dtb_idx=7`). `BOARD_KERNEL_CMDLINE` matches the kernel portion of `partitions/proc_cmdline.txt` (same console/androidboot/video/msm_rtb/swiotlb/earlycon/loop/cgroup/buildvariant tokens; bootloader-only `androidboot.*` and `rcu*` excluded).
- Recovery/TWRP flags: backlight `panel0-backlight` max 255, 60 Hz, RGBX_8888, portrait_hdpi ← `hardware/*` dumps and SUMMARY; `TW_EXCLUDE_DEFAULT_USB_INIT := true` paired with the new `init.recovery.usb.rc`; FBE flags (`TW_INCLUDE_CRYPTO`, `TW_INCLUDE_CRYPTO_FBE`, `TW_INCLUDE_FBE_METADATA_DECRYPT`, `BOARD_USES_QCOM_FBE_DECRYPTION`, `BOARD_USES_METADATA_PARTITION`) ← extracted fstab encryption flags.
- No `BOARD_RECOVERY_DEVICE_TREE` style stock recovery copy: `TARGET_RECOVERY_FSTAB` points at `recovery/root/system/etc/recovery.fstab`; `TARGET_RECOVERY_DEVICE_DIRS += $(DEVICE_PATH)`.

## 6. Blobs by sha256 / size

`device_tree_extracted` contains **no binaries/blobs at all** (only `super_head_512k.bin`, `proc_config.gz`, and text dumps). Every blob in `device_tree_juniper` is therefore **net-new** relative to the extracted tree. 25 blobs (1,189,280 B total), all aarch64 ELF, hash/size verified against the `BLOBS` manifest in `verify_device_tree.py` (checks 46–51 PASS):

| Path under `recovery/root/` | Size (B) | SHA-256 | Origin |
|---|---:|---|---|
| `system/bin/qseecomd` | 19848 | `af1b37d4710c45ba5e1191514f6e375d8d481d2c66e807fc8bd6c90a070f2adb` | `root/device/qseecomd` (byte-identical) |
| `system/bin/android.hardware.gatekeeper@1.0-service-qti` | 11520 | `c208528886a56b51b080bf6460e9271a4c076875639bb068060a2c99a10ccb2b` | A5 OTA vendor.img |
| `system/bin/android.hardware.keymaster@4.0-service-qti` | 11784 | `5a7b3b0f461deef10efdad6dfb53b27054cb7fde21652dba1e13dde3600bea24` | `root/device/…` (byte-identical) |
| `system/bin/vendor.qti.hardware.qseecom@1.0-service` | 11600 | `d1208d6621ee2457bb533c81347055b6db85132c1f6efa2d650bac665b4bad76` | `root/device/…` (byte-identical) |
| `vendor/lib64/libGPreqcancel.so` | 23768 | `d9d20d43e14e4e0907393c541e2f713c328f3d79ea026a312ea391747148bc08` | A5 OTA vendor.img |
| `vendor/lib64/libGPreqcancel_svc.so` | 27792 | `2e59a78f4924ff375d59cdf7fdded18d363a749ff81fcb82d663ffc8f368d480` | A5 OTA vendor.img |
| `vendor/lib64/libQSEEComAPI.so` | 35968 | `5c4c2baf68c45eccab49d96f73d9d55b2df94f0dae17104467e9100f1f0ac4b1` | `root/device/…` (byte-identical) |
| `vendor/lib64/libStDrvInt.so` | 15336 | `60b4d0ed0813eeaa85aec1cb958872c4b574c37e5b72e571859702b7435ff4f5` | A5 OTA vendor.img |
| `vendor/lib64/libdiag.so` | 186968 | `0146b112644789738f13249c5de8733b792140ba5c29b584f77bea7dc8981544` | A5 OTA vendor.img |
| `vendor/lib64/libdrmfs.so` | 36472 | `b76372e448381881bb5dcd3a236d81ec2d959afe4e2a096be21ae2b677146b0c` | A5 OTA vendor.img |
| `vendor/lib64/libdrmtime.so` | 19464 | `8746ce319d075af082fb751fa6060325d937514237672f6d5fe021e74e720b8a` | A5 OTA vendor.img |
| `vendor/lib64/libkeymasterdeviceutils.so` | 19536 | `68054a35b96f0cc84d7e756daee5892fb2e5891f1e9d963707ca11790ed78f12` | `root/device/…` (byte-identical) |
| `vendor/lib64/libkeymasterprovision.so` | 32272 | `c277a9d1a0caa801fb27357342b2056a32e873cdfe348290a2e12596a760c154` | A5 OTA vendor.img |
| `vendor/lib64/libkeymasterutils.so` | 42696 | `6467856ec023cbb220f4cc778a92ef3525ad3455b3f9ed0c090a0a8745073fb6` | `root/device/…` (byte-identical) |
| `vendor/lib64/libqisl.so` | 23944 | `245ebee6993398ed4d51ffe1739b1440d8ed0ee3f916fabdae883e3e477611b7` | A5 OTA vendor.img |
| `vendor/lib64/libqtikeymaster4.so` | 96000 | `2c9efdc6a0c3d80be8a0513b8a592774ab79a79432c6db1ef11c56a02571aba0` | `root/device/…` (byte-identical) |
| `vendor/lib64/librpmb.so` | 36456 | `7c7aefeb71de9f8a74c12eddee6b09f0279ddf2d56739cd9d00666cf73d98316` | A5 OTA vendor.img |
| `vendor/lib64/libsecureui.so` | 33192 | `a3923b3e379de7865903f8e0412a6ca0a80394b1ee7c6925e951fbed921ad56f` | A5 OTA vendor.img |
| `vendor/lib64/libsecureui_svcsock.so` | 38440 | `1ae9a1bf78d464df1c2e3fe50f6b87fd6f77d16ec0e58d2e56bd3ee5ae756747` | A5 OTA vendor.img |
| `vendor/lib64/libssd.so` | 15320 | `f3d5dd11aeb4a35c887753688ccc82d83213f23d55039f546fa08dc1e2c3086e` | A5 OTA vendor.img |
| `vendor/lib64/libtime_genoff.so` | 15152 | `be42c2676025fad859720fe01de0c7db63376305a1d9d57e657f6a327733d5ea` | A5 OTA vendor.img |
| `vendor/lib64/vendor.display.config@1.0.so` | 135968 | `8f7bcc32e029898270a2b3741eaf3e88c1672a83e817295114256feb4e839e7f` | A5 OTA vendor.img |
| `vendor/lib64/vendor.qti.hardware.qseecom@1.0.so` | 127064 | `41c72ae25ae12ccd9ca8bacbbe2aea06c638d2d35c0064454f3587fc0dbea5e1` | `root/device/…` (byte-identical) |
| `vendor/lib64/vendor.qti.hardware.tui_comm@1.0.so` | 143696 | `593763a6d0fd70165360d385ad4cfbad908458e45da94698ded3454ad35ffb8c` | A5 OTA vendor.img |
| `vendor/lib64/hw/android.hardware.gatekeeper@1.0-impl-qti.so` | 29024 | `c993d440c510cfd4aa4dc09a2953aeed4f8f0f3375281cb5a3c83a47fd8fec56` | A5 OTA vendor.img |

Notes: the A5 OTA zip is confirmed to contain `vendor.new.dat.br` (217,698,234 B) and `dynamic_partitions_op_list` (825 B) matching the BoardConfig numbers; the 17 A5-sourced blobs were not re-extracted in this comparison (README states the extraction chain; tree hashes match the embedded manifest). `qseecomd` dlopens `libspl.so`/`libops.so`, which do not exist in the juniper vendor image, so they were omitted (README).

## 7. What was added / differences worth flagging

Added in `device_tree_juniper` (everything; no file path is shared with `device_tree_extracted`):

1. **Build system**: `Android.mk`, `AndroidProducts.mk`, `BoardConfig.mk`, `device.mk`, `twrp_juniper.mk`, `README_BUILD.md`, `verify_device_tree.py`.
2. **Prebuilts**: stock kernel `Image.gz`, trimmed DTBO `dtbo.img`, 9 ordered DTBs (all byte-copies of `root/firmware` / `refs/`).
3. **Recovery ramdisk overlay**: `init.recovery.qcom.rc`, `init.recovery.usb.rc`, `system/etc/recovery.fstab`, `system/etc/twrp.flags`, 4 binaries, 21 libraries.
4. **FBE decrypt stack**: 25 blobs + `qcom_decrypt`/`qcom_decrypt_fbe` packages from `device/qcom/twrp-common` (makefile-only upstream, hence blobs vendored in-tree), `BOARD_USES_QCOM_FBE_DECRYPTION`, `TW_INCLUDE_FBE_METADATA_DECRYPT`.
5. **USB rc**: `init.recovery.usb.rc` added because `TW_EXCLUDE_DEFAULT_USB_INIT := true`; adapted from ginkgo/laurel_sprout, hard-sets UDC `4e00000.dwc3` (stock uses `${ro.boot.usbcontroller}`, empty on juniper's ABL cmdline). Stock `init.recovery.qcom.rc` (3,343 B, from `refs/_stock_recovery.cpio`) is the source of the bootdevice symlink/backlight idioms; juniper's is 821 B with `import /init.recovery.qcom_decrypt.rc`.

Differences / discrepancies observed:

- **SD card block node conflict (unresolved in tree)**: juniper `recovery.fstab` + `twrp.flags` use `/dev/block/mmcblk0p1` (from plan §2), while the stock recovery fstab (transcribed in `refs/stock_recovery_notes.md` §1) uses `/dev/block/mmcblk1p1`, and the stock boot fstab uses sysfs `voldmanaged` on `4784000.sdhci/mmc_host*` (`1da4000.ufshc_card` does not exist in the 07.dtb). `README_BUILD.md` documents this as an open question; `stock_recovery_notes.md` recommends `mmcblk1p1` — the tree has not applied that change.
- **Dynamic partition sizes corrected vs plan**: juniper uses A5 values (verified against extracted super metadata AND the A5 OTA op list) instead of `refs/twrp_build_plan.md` §2's A3 values; README documents the deviation.
- **`/persist` mountpoint** changed from stock `/mnt/vendor/persist` to `/persist`; `context=` SELinux options dropped from `/vendor/firmware_mnt` and `/vendor/bt_firmware`; AVB flags dropped from logical system/product/vendor in fstab; `mounttodecrypt` added to `/vendor/firmware_mnt`.
- **Identity nuance in extracted props**: live `getprop_root.txt` reports `ro.build.fingerprint=vsmart/juniper_rus/juniper:10/QKQ1.200603.001/V441E_RUS_U_A5_201208:user/release-keys`, while the extracted partition `*_build.prop` files carry `juniper_open` / `V441A_OPN_U_A5_201208` for all component fingerprints (same build ID/date 2020-12-08). `SUMMARY.md` quotes the live `juniper_rus` runtime fingerprint. Not used by the TWRP tree except as identity context.
- **Removed/absent entries**: `/cache_wt`, `zram0` swap, duplicate sdcard1 host line, `1da4000.ufshc_card` are not in juniper's fstab.
- **Mirrors**: `recovery.fstab`/`twrp.flags` exist twice (tree root + `recovery/root/system/etc/`); verified byte-identical; README says edit the canonical copies under `recovery/root/system/etc/`.
- **Untested on device**: no build or device run has been done; blobs verified only as local hashes/ELF closure; `PLATFORM_VERSION 16.1.0` / `PLATFORM_SECURITY_PATCH 2099-12-31` are ginkgo idioms not build-tested here (README §Assumptions).
