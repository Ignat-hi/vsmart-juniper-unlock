# TWRP 12.1 research for SM6125 and the Vsmart Joy 4 ("juniper")

Date: 2026-12-20
Scope: desktop web/GitHub research plus local inspection of `device_tree_juniper`. No adb, no phone access, no system changes. All repository data below was fetched from the listed branches on 2026-12-20.

Target tree inspected: `C:\Users\Ignat\Downloads\Experiment\vsmart\device_tree_juniper` (referred to as "juniper" below).

---

## 0. Premise corrections (read first)

Several premises in the task need correcting; the rest of the report uses the corrected facts.

1. **The TWRP 12.1 manifest is `platform_manifest_twrp_aosp`, branch `twrp-12.1`, not `platform_manifest_twrp_omni`.**
   - `minimal-manifest-twrp/platform_manifest_twrp_omni` has no `twrp-12.1` branch. Its branches stop at `twrp-10.0-deprecated`.
   - TWRP's official compile page says Android 12.1+ uses `minimal-manifest-twrp/platform_manifest_twrp_aosp` (branch `twrp-12.1`); Omni trees are only for Android 9 and older.
   - Correct init command: `repo init -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git -b twrp-12.1`.

2. **TeamWin device-tree branches are named `android-12.1`, while some independent trees use `twrp-12.1`.**
   - `TeamWin/android_device_xiaomi_ginkgo` has branches `android-9.0`, `android-10`, `android-11`, `android-12`, `android-12.1` — there is no `twrp-12.1` branch.
   - `trinket-common/teamwin_device_motorola_doha` uses `android-12.1`; `realme-trinket-organization/device_realme_trinket-recovery` uses `twrp-12.1`.

3. **Not every named reference device is SM6125 (Snapdragon 665).**
   - `lime` (Redmi 9T / Redmi Note 9 4G) is **Qualcomm SM6115 Snapdragon 662** (Adreno 610), platform `bengal` — not SM6125/`trinket`. Closest TWRP 12.1 reference is `TeamWin/android_device_motorola_guamp` (Moto G9 Play, SM6115 / `bengal`).
   - `odessa` is the **Moto G9 Plus**, Snapdragon 730G (SM7150), not a Moto G8 Power. Moto G8 family codenames: Moto G8 = `rav`, Moto G8 Plus = `doha`, Moto G8 Power = `sofia`/`sofiar`/`sofiap` — all SM6125.
   - Mi A3 (`laurel_sprout`) is SM6125 (`trinket`), but `TeamWin/android_device_xiaomi_laurel_sprout` only has branch `android-9.0`. The only newer tree found is `romreviewer/android_device_xiaomi_laurel_sprout` on `twrp-14.1` (TWRP 14.1, not 12.1), useful as a supplementary SM6125 reference only.
   - Realme 5 `RMX1911` is SM6125; `realme-trinket-organization/device_realme_trinket-recovery` is a twrpdtgen-derived tree whose product fingerprint is `realme/RMX1911/...`.

4. **The `twrp-12.1` manifest already syncs TeamWin's Qualcomm common trees at revision `android-12.1`.**
   - `twrp-default.xml` (included by `default.xml`) contains projects for `device/qcom/common` (`TeamWin/android_device_qcom_common`, revision `android-12.1`) and `device/qcom/twrp-common` (`TeamWin/android_device_qcom_twrp-common`, revision `android-12.1`). `git ls-remote` confirms `TeamWin/android_device_qcom_twrp-common` has an `android-12.1` branch.
   - Therefore the note in `device_tree_juniper/README_BUILD.md` telling the builder to clone `CaptainThrowback/android_device_qcom_twrp-common -b android-10` is stale/over-cautious for a standard `platform_manifest_twrp_aosp` sync. Only if the tree is built outside that manifest would a manual clone be needed, and then the right branch is TeamWin's `android-12.1`.

5. **"Missing `libncurses5`" is an Ubuntu 24.04+ problem, not an Ubuntu 22.04 problem.**
   - Ubuntu 22.04 (jammy) still ships `libncurses5`, `libncurses5-dev`, `libtinfo5` (all 6.3-2ubuntu0.3) and `lib32ncurses5-dev`.
   - It is still a required install: without it, builds fail early (Google Groups android-building reports the same for recent AOSP branches; clang fails on missing `libtinfo.so.5`).

6. **TWRP 12.1 fstab file mechanics (verified in the TWRP 12.1 source).**
   - `bootable/recovery/twrp.cpp` chooses `/etc/twrp.fstab` if present, otherwise `/etc/recovery.fstab`, as the v2 fstab.
   - `bootable/recovery/partitionmanager.cpp` reads `/etc/twrp.flags` (TWRP v1 flags) and uses it to override block devices and to add partitions that are missing from `recovery.fstab`.
   - Juniper ships both `recovery/root/system/etc/recovery.fstab` and `twrp.flags`, which matches modern trees such as ginkgo. Doha's old `twrp.fstab` still works through the fallback path but is legacy.

---

## (a) Reference SM6125 trees and BoardConfig comparison

### A.1 Tree inventory

| Label used below | Repository and branch | Device tree path | Real SoC | Value for juniper |
|---|---|---|---|---|
| **ginkgo** | `TeamWin/android_device_xiaomi_ginkgo` @ `android-12.1` | `device/xiaomi/ginkgo` | SM6125 Snapdragon 665, `trinket`, Adreno 610 (README) | Primary reference: real TWRP 12.1 tree, A-only, recovery partition, dynamic partitions, AVB, FBE v2 |
| **realme_trinket** | `realme-trinket-organization/device_realme_trinket-recovery` @ `twrp-12.1` | `device/realme/realme_trinket` | SM6125 Snapdragon 665, `trinket` (RMX1911 fingerprint) | Minimal twrpdtgen skeleton (A-only, no crypto); useful for minimal flag set |
| **doha** | `trinket-common/teamwin_device_motorola_doha` @ `android-12.1` | `device/motorola/doha` | Moto G8 Plus, SM6125, `trinket` | SM6125 reference, but legacy Omni-era content (README builds `twrp-10.0` Omni, `omni_doha.mk`, `vendor/omni`, old `twrp.fstab`); not drop-in for `twrp-12.1` |
| **sm6125-common** | `trinket-common/teamwin_device_motorola_sm6125-common` @ `general_tree` (only branch) | `device/motorola/sm6125-common` | Moto SM6125 family | Modern common tree: A/B, dynamic partitions, FBE v2, fastbootd; no AVB in common BoardConfig |
| **laurel_sprout** | `romreviewer/android_device_xiaomi_laurel_sprout` @ `twrp-14.1` | `device/xiaomi/laurel_sprout` | Mi A3, SM6125, `trinket` | Supplementary only: TWRP 14.1 (not 12.1), A/B recovery-as-boot, AVB, header v2, FBE |
| **LineageOS** | `LineageOS/android_device_xiaomi_sm6125-common` and `LineageOS/android_device_xiaomi_ginkgo` @ `lineage-19.1` | `device/xiaomi/sm6125-common`, `device/xiaomi/ginkgo` | SM6125, `trinket` | Android 12.1 ROM trees, not TWRP; useful for kernel, fstab, AVB and partition sanity |
| **guamp** (adjacent) | `TeamWin/android_device_motorola_guamp` @ `android-12.1` | `device/motorola/guamp` | Moto G9 Play, SM6115 Snapdragon 662, `bengal` | Only as adjacent `bengal`/662 TWRP 12.1 reference for the misidentified `lime` |
| **juniper** (target) | local `device_tree_juniper` | `device/vsmart/juniper` | Vsmart Joy 4, SM6125, `trinket` | Target: A-only, standard super, recovery 96 MiB, FBE flags present, no AVB block |

### A.2 Platform, architecture, kernel and cmdline

| Tree | Platform / board / SoC | Arch / CPU | Kernel image, header, DTB/DTBO | Base / pagesize / offsets | Kernel cmdline (key tokens) |
|---|---|---|---|---|---|
| **ginkgo** | `TARGET_BOARD_PLATFORM := trinket`; `TARGET_BOOTLOADER_BOARD_NAME := trinket`; SM6125 | arm64 armv8-a, `CPU_VARIANT := kryo`; 2nd arm armv7-a cortex-a73; 64-bit binder | prebuilt `Image.gz`; header v2; `TARGET_KERNEL_ARCH`/`TARGET_KERNEL_HEADER_ARCH := arm64`; prebuilt dtbo; `BOARD_INCLUDE_RECOVERY_DTBO := true` | base `0x00000000`; pagesize `4096`; ramdisk `0x01000000`; tags `0x00000100` | `earlycon=msm_geni_serial,0x4a90000`, `cgroup.memory=nokmem,nosocket`, `androidboot.selinux=permissive`, `androidboot.usbconfigfs=true` |
| **realme_trinket** | `trinket`; SM6125 | arm64 armv8-a generic, `RUNTIME cortex-a73`; 2nd arm armv7-a-neon, `RUNTIME cortex-a73` | prebuilt `prebuilt/kernel`; `TARGET_FORCE_PREBUILT_KERNEL := true`; **header v1**; `BOARD_KERNEL_SEPARATED_DTBO := true`; `BOARD_INCLUDE_RECOVERY_DTBO := true`; prebuilt dtbo | base `0x00000000`; pagesize `4096`; ramdisk `0x01000000`; tags `0x00000100` | `earlycon=msm_serial_dm,0x4a90000`, `androidboot.configfs=true`, `androidboot.usbcontroller=4e00000.dwc3`, `loop.max_part=7`, `androidboot.selinux=permissive`, `buildvariant=userdebug` |
| **doha** | `trinket`; SM6125; `TARGET_BOARD_PLATFORM_GPU := qcom-adreno610`; `QCOM_BOARD_PLATFORMS += trinket`; `TARGET_USES_UEFI := true` | arm64 armv8-a generic, `RUNTIME cortex-a53`; 2nd arm armv7-a-neon, `RUNTIME cortex-a73` | kernel 4.14; prebuilt `Image.gz-dtb`; header v2; DTB in boot image (`prebuilt/dtb.img`, `--dtb`); prebuilt dtbo; `BOARD_INCLUDE_RECOVERY_DTBO := true`; `TARGET_KERNEL_CLANG_COMPILE := true` | base `0x00000000`; pagesize `4096`; kernel offset `0x00008000`; ramdisk `0x01000000`; second `0x00f00000`; tags `0x00000100`; dtb `0x01f00000`; DTBO offset `0x01246000` | `earlycon=msm_geni_serial,0x4a90000`, `androidboot.usbcontroller=4e00000.dwc3`, `firmware_class.path=/vendor/firmware_mnt/image`, `androidboot.hab.*`, `androidboot.fastboot=1`, `androidboot.selinux=permissive` |
| **sm6125-common** | `trinket`; SM6125 family; `TARGET_BOARD_PLATFORM_GPU := qcom-adreno610` | arm64 armv8-a generic; 2nd arm armv7-a-neon generic | header v2; `BOARD_KERNEL_IMAGE_NAME := Image.gz` (common part; device trees supply image/DTB details) | base `0x00000000`; pagesize `4096`; kernel offset `0x00008000`; tags `0x00000100`; ramdisk `0x01000000` | `earlycon=msm_geni_serial,0x4a90000`, `androidboot.usbcontroller=4e00000.dwc3`, `printk.devkmsg=on`, `firmware_class.path=/vendor/firmware_mnt/image`, `androidboot.selinux=permissive` |
| **laurel_sprout** (TWRP 14.1) | `trinket`; SM6125 | arm64 armv8-a cortex-a73; 2nd arm cortex-a73; suffix `_64`; 64-bit binder | in-tree kernel source/config; `Image.gz-dtb`; header v2; separated DTBO; include recovery DTBO; `BOARD_INCLUDE_DTB_IN_BOOTIMG := true`; DTB offset `0x01f00000` | base `0x00000000`; pagesize `4096`; ramdisk `0x01000000`; tags `0x00000100` | `earlycon=msm_serial_dm,0x4a90000`, `androidboot.configfs=true`, `androidboot.usbcontroller=4e00000.dwc3`, `androidboot.init_fatal_reboot_target=recovery`, `loop.max_part=7`, `kpti=off` |
| **LineageOS** (sm6125-common / ginkgo) | `trinket`; SM6125 | arm64 armv8-a generic, `RUNTIME cortex-a73`; 2nd arm armv8-a cortex-a73 | header v2; `Image.gz-dtb`; `BOARD_KERNEL_SEPARATED_DTBO := true`; `TARGET_KERNEL_SOURCE := kernel/xiaomi/sm6125` | base `0x00000000`; pagesize `4096`; ramdisk `0x01000000`; tags `0x00000100` | `earlycon=msm_serial_dm,0x4a90000`, `androidboot.configfs=true`, `androidboot.usbcontroller=4e00000.dwc3`, `loop.max_part=7` |
| **juniper** | `trinket`; `BOARD_USES_QCOM_HARDWARE := true`; SM6125 | arm64 armv8-a `cortex-a73`; 2nd arm armv7-a `cortex-a73`; 64-bit binder | prebuilt `prebuilt/Image.gz`; `BOARD_KERNEL_IMAGE_NAME := Image.gz`; header v2; `BOARD_INCLUDE_DTB_IN_BOOTIMG := true`; `BOARD_PREBUILT_DTBIMAGE_DIR := prebuilt/dtb`; `BOARD_INCLUDE_RECOVERY_DTBO := true`; `BOARD_PREBUILT_DTBOIMAGE := prebuilt/dtbo.img`; `BOARD_KERNEL_SEPARATED_DTBO := true`; `BOARD_RAMDISK_USE_LZ4 := false` | base `0x00000000`; pagesize `4096`; kernel offset `0x00008000`; ramdisk `0x01000000`; tags `0x00000100`; dtb offset `0x01f00000` | See full cmdline below |

Full juniper cmdline:

```
console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 msm_rtb.filter=0x237 service_locator.enable=1 swiotlb=1 earlycon=msm_geni_serial,0x4a90000 loop.max_part=7 cgroup.memory=nokmem,nosocket buildvariant=user
```

Full ginkgo cmdline for comparison:

```
console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 msm_rtb.filter=0x237 service_locator.enable=1 swiotlb=1 earlycon=msm_geni_serial,0x4a90000 cgroup.memory=nokmem,nosocket androidboot.selinux=permissive androidboot.usbconfigfs=true
```

Other cmdline notes:
- Compared with juniper, ginkgo adds `androidboot.selinux=permissive` and `androidboot.usbconfigfs=true` (no `usbcontroller=` token; ginkgo puts the controller in `system.prop` as `sys.usb.controller=a600000.dwc3`).
- realme_trinket, doha, sm6125-common, laurel_sprout, LineageOS and guamp all pass `androidboot.usbcontroller=4e00000.dwc3`; all except LineageOS also pass `androidboot.selinux=permissive`. None of those tokens is in juniper's cmdline.
- ginkgo's `TARGET_BOARD_PLATFORM_GPU` value is `qcom-adreno640` in BoardConfig despite its README saying Adreno 610 — do not copy that value blindly.

### A.3 Partitions, A-only/A-B, dynamic super, AVB, encryption

| Tree | A-only / A-B and root layout | Board sizes | Super / dynamic partitions | AVB | FBE / decryption flags |
|---|---|---|---|---|---|
| **ginkgo** | **A-only** (no `AB_OTA_UPDATER`); `BOARD_BUILD_SYSTEM_ROOT_IMAGE := false` | flash block `262144`; boot `134217728` (128 MiB); recovery `67108864` (64 MiB); userdata `52554612224` | **Retrofit dynamic**: `PRODUCT_USE_DYNAMIC_PARTITIONS := true`, `PRODUCT_RETROFIT_DYNAMIC_PARTITIONS := true`; `BOARD_SUPER_PARTITION_BLOCK_DEVICES := vendor system`; metadata device `system`; vendor device size `1610612736`; system device size `4831838208`; super size sum `6442450944`; group `qti_dynamic_partitions`; list `odm product system system_ext vendor`; group size = super - `4194304` | `BOARD_AVB_ENABLE := true`; recovery key `external/avb/test/data/testkey_rsa4096.pem`; `SHA256_RSA4096`; rollback index `1`; location `1`; `BOARD_AVB_MAKE_VBMETA_IMAGE_ARGS += --flag 2` | `BOARD_USES_METADATA_PARTITION := true`; `TW_INCLUDE_CRYPTO := true`; `TW_INCLUDE_CRYPTO_FBE := true`; `TW_INCLUDE_FBE_METADATA_DECRYPT := true`; `BOARD_USES_QCOM_FBE_DECRYPTION := true`; `TW_USE_FSCRYPT_POLICY := 2`; `TW_FORCE_KEYMASTER_VER := true`; `TW_PREPARE_DATA_MEDIA_EARLY := true`; fstab userdata `fileencryption=aes-256-xts:aes-256-cts:v2+inlinecrypt_optimized+wrappedkey_v0,metadata_encryption=...` |
| **realme_trinket** | **A-only**; `BOARD_BUILD_SYSTEM_ROOT_IMAGE := true`; `BOARD_HAS_LARGE_FILESYSTEM := true` | flash block `262144`; boot `67108864`; recovery `67108864`; system ext4; userdata **ext4**; vendor ext4 | none (no super/dynamic flags) | `BOARD_AVB_ENABLE := true`; `BOARD_AVB_MAKE_VBMETA_IMAGE_ARGS += --flags 3`; recovery key `testkey_rsa4096.pem`; `SHA256_RSA4096`; rollback `1`; location `1` | none (no `TW_INCLUDE_CRYPTO`, no FBE flags) |
| **doha** (legacy Omni) | **A/B**: `AB_OTA_UPDATER := true` (device.mk); `BOARD_USES_RECOVERY_AS_BOOT := true`; `TARGET_NO_RECOVERY := true`; `BOARD_BUILD_SYSTEM_ROOT_IMAGE := true`; `TARGET_USES_MKE2FS := true` | flash block `262144`; boot `67108864`; dtbo `8388608`; metadata `16777216`; system `3238002688`; userdata `53359918592`; vbmeta `65536`; vendor `620756992`; system/vendor ext4, userdata f2fs | none (no super/dynamic flags) | none in BoardConfig | `BOARD_USES_QCOM_FBE_DECRYPTION := true`; fstab userdata `fileencryption=ice:aes-256-cts,quota,reservedsize=128M`; no `TW_INCLUDE_CRYPTO` in BoardConfig |
| **sm6125-common** | **A/B** (`AB_OTA_UPDATER := true` and AB partitions boot dtbo odm product system system_ext vbmeta vbmeta_system vendor in `common.mk`) | not fixed in common BoardConfig (device-specific) | `PRODUCT_USE_DYNAMIC_PARTITIONS := true`; `BOARD_USE_DYNAMIC_PARTITIONS := true` (non-standard variable name, also present); group `motorola_dynamic_partitions`; list `system system_ext product vendor odm`; sizes are device-specific | none in common BoardConfig | `BOARD_USES_QCOM_FBE_DECRYPTION := true`; `TW_INCLUDE_CRYPTO := true`; `TW_INCLUDE_CRYPTO_FBE := true`; `TW_INCLUDE_FBE_METADATA_DECRYPT := true`; `TW_USE_FSCRYPT_POLICY := 2`; fstab data `fileencryption=aes-256-xts:aes-256-cts:v2+inlinecrypt_optimized+wrappedkey_optimized` |
| **laurel_sprout** (TWRP 14.1) | **A/B**: `AB_OTA_UPDATER := true`; AB partitions boot dtbo system vbmeta vendor; `TARGET_NO_RECOVERY := true`; `BOARD_USES_RECOVERY_AS_BOOT := true` | flash block `131072`; boot `67108864`; dtbo `8388608`; system `3221225472`; userdata `51861713715`; vendor `1073741824`; metadata `16777216`; system/vendor ext4, userdata ext4 | none (no super/dynamic flags) | `BOARD_AVB_ENABLE := true`; `--flags 3`; vbmeta_system key `testkey_rsa4096.pem` / `SHA256_RSA4096`; recovery same key/alg; rollback `$(PLATFORM_SECURITY_PATCH_TIMESTAMP)`; location `2` | `TW_INCLUDE_CRYPTO`, `TW_INCLUDE_CRYPTO_FBE`, `BOARD_USES_QCOM_FBE_DECRYPTION`, `BOARD_USES_METADATA_PARTITION`, `TW_INCLUDE_FBE_METADATA_DECRYPT` |
| **LineageOS** (ginkgo/sm6125-common) | A-only non-AB fstab in `rootdir/etc/fstab.qcom`; `BOARD_BUILD_SYSTEM_ROOT_IMAGE := true` | flash block `131072`; boot `0x04000000`; DTBO `8388608`; cache `402653184`; recovery `0x04000000`; ginkgo adds system `4831838208`, vendor `1610612736` | no super/dynamic strings in `BoardConfigCommon.mk` | `BOARD_AVB_ENABLE := true`; `--set_hashtree_disabled_flag`; `--flags 2`; recovery key `testkey_rsa2048.pem`; `SHA256_RSA2048`; rollback `1`; location `1` | ginkgo: `BOARD_USES_METADATA_PARTITION := true`; fstab userdata f2fs `fileencryption=ice,wrappedkey,reservedsize=128M,quota` |
| **juniper** | **A-only**: `AB_OTA_UPDATER := false`; `TARGET_NO_RECOVERY := false`; `BOARD_USES_RECOVERY_AS_BOOT := false`; `BOARD_BUILD_SYSTEM_ROOT_IMAGE := false`; `TARGET_USES_MKE2FS := true`; `BOARD_SUPPRESS_SECURE_ERASE := true` | flash block `131072`; boot `67108864` (64 MiB); recovery `100663296` (96 MiB); dtbo `25165824`; metadata `16777216`; cache `536870912`; userdata `57181810688`; system/vendor/product/csc ext4; userdata/cache f2fs | **Standard (non-retrofit) dynamic**: super `4831838208`; group `qti_dynamic_partitions`; `BOARD_QTI_DYNAMIC_PARTITIONS_SIZE := 4827643904`; list `system vendor product csc`; sizes system `1836347392`, product `945614848`, vendor `620224512`, csc `367349760` | **none** (no AVB flags at all, although `vbmeta`/`vbmeta_system` are in fstab) | `TW_INCLUDE_CRYPTO := true`; `TW_INCLUDE_CRYPTO_FBE := true`; `TW_INCLUDE_FBE_METADATA_DECRYPT := true`; `BOARD_USES_QCOM_FBE_DECRYPTION := true`; `BOARD_USES_METADATA_PARTITION := true`; **no** `TW_USE_FSCRYPT_POLICY`, `TW_FORCE_KEYMASTER_VER`, `TW_PREPARE_DATA_MEDIA_EARLY` |

Adjacent SM6115/bengal reference (`guamp`, TeamWin @ android-12.1, Moto G9 Play):
- Platform `bengal`, GPU `qcom-adreno610`, `TARGET_USES_UEFI := true`, `BOARD_PROVIDES_GPTUTILS := true`, arm64 generic / RUNTIME kryo260, kernel header v2, base 0, pagesize 4096, kernel offset 0x8000, ramdisk 0x01000000, tags 0x100, dtb offset 0x01f00000.
- `AB_OTA_UPDATER := true` in `device.mk`, `PRODUCT_USE_DYNAMIC_PARTITIONS := true`, super `9763291136`, group `mot_dynamic_partitions` size `4877451264`, list `system system_ext product vendor`.
- BoardConfig keeps `TARGET_NO_RECOVERY := false`, `BOARD_USES_RECOVERY_AS_BOOT := false`, `BUILD_SYSTEM_ROOT_IMAGE := false` despite AB_OTA_UPDATER.
- AVB: `BOARD_AVB_ENABLE := true` with vbmeta_system only (`testkey_rsa2048.pem`, `SHA256_RSA2048`, rollback `$(PLATFORM_SECURITY_PATCH_TIMESTAMP)`, location `1`).
- FBE: same FBE flags as ginkgo plus `TW_USE_FSCRYPT_POLICY := 2`, `TW_PREPARE_DATA_MEDIA_EARLY := true`, `TW_FORCE_KEYMASTER_VER := true`, metadata partition true.
- TWRP: portrait_hdpi, EXTRA_LANGUAGES, SCREEN_BLANK_ON_BOOT, INPUT_BLACKLIST `hbtp_vm`, RECOVERY_SDCARD_ON_DATA, RTC fix, panel0 brightness max 2047 default 1000, custom LUN, INCLUDE_REPACKTOOLS, INCLUDE_FB2PNG, EXCLUDE_DEFAULT_USB_INIT, INCLUDE_NTFS_3G, INCLUDE_RESETPROP, TW_HAS_EDL_MODE, TW_INCLUDE_FASTBOOTD, LOGCAT/LOGD.

### A.4 TWRP / UI / feature flags

| Tree | TWRP flags and features | Notes |
|---|---|---|
| **ginkgo** | `TW_THEME := portrait_hdpi`; pixel `BGRA_8888`; brightness panel0-backlight max `2047`, default `1200`; `Y_OFFSET := 80`, `H_OFFSET := -80`; `TW_FRAMERATE := 60`; `TW_INPUT_BLACKLIST := hbtp_vm`; `TW_EXCLUDE_DEFAULT_USB_INIT := true`; `TW_EXTRA_LANGUAGES := true`; `TW_INCLUDE_NTFS_3G := true`; `TW_NO_SCREEN_TIMEOUT := true`; `TW_EXCLUDE_APEX/NANO/BASH/PYTHON := true`; `RECOVERY_SDCARD_ON_DATA := true`; RTC fix; `TARGET_USES_MKE2FS := true`; `BOARD_SUPPRESS_SECURE_ERASE := true`; `BOARD_HAS_LARGE_FILESYSTEM := true`; `TW_INCLUDE_RESETPROP := true`; `TW_INCLUDE_REPACKTOOLS := true`; `TWRP_INCLUDE_LOGCAT := true`; `TARGET_USES_LOGD := true`; `TW_FORCE_KEYMASTER_VER := true`; `TW_PREPARE_DATA_MEDIA_EARLY := true`; `TW_USE_FSCRYPT_POLICY := 2`; `TW_OVERRIDE_SYSTEM_PROPS := "ro.build.fingerprint=ro.system.build.fingerprint;ro.build.version.incremental"`; `TW_DEVICE_VERSION := FbeV2-A14`; `TARGET_SYSTEM_PROP += system.prop`; `TW_INCLUDE_FASTBOOTD := true` (in `device.mk`); `PRODUCT_ENFORCE_VINTF_MANIFEST := true`; recovery module relinks `libion`, `libxml2`; `TARGET_INIT_VENDOR_LIB := libinit_ginkgo`; product inherits `core_64_bit_only.mk` and `emulated_storage.mk` | `system.prop`: `sys.usb.controller=a600000.dwc3`, rndis/rmnet names, `persist.sys.isUsbOtgEnabled=true`, `vendor.gatekeeper.disable_spu=true`, AVB version props, `keymaster_ver=4.0`, `ro.crypto.dm_default_key.options_format.version=2`, `ro.crypto.volume.metadata.method=dm-default-key`, `ro.crypto.volume.filenames_mode=aes-256-cts`, `ro.crypto.volume.options=::v2`. `twrp_ginkgo.mk` inherits `base.mk`, `core_64_bit_only.mk`, `emulated_storage.mk`, `vendor/twrp/config/common.mk`, `device.mk`; lunch `twrp_ginkgo-eng`. `device.mk`: `PRODUCT_SHIPPING_API_LEVEL := 28`, `qcom_decrypt qcom_decrypt_fbe`, `TARGET_OTA_ASSERT_DEVICE := ginkgo,willow`, dynamic + retrofit dynamic, `TW_INCLUDE_FASTBOOTD := true`. `twrp.dependencies` lists `android_device_qcom_common` -> `device/qcom/common` and `android_device_qcom_twrp-common` -> `device/qcom/twrp-common`. |
| **realme_trinket** | `TW_THEME := portrait_hdpi`; `TW_EXTRA_LANGUAGES := true`; `TW_SCREEN_BLANK_ON_BOOT := true`; `TW_INPUT_BLACKLIST := hbtp_vm`; `TW_USE_TOOLBOX := true`; `TW_EXCLUDE_DEFAULT_USB_INIT := true`; `TARGET_SCREEN_DENSITY := 320`; `OVERRIDE_TARGET_FLATTEN_APEX := true` | No crypto flags, no brightness override, no fastbootd, no logcat, no repacktools. `twrp_realme_trinket.mk` inherits `core_64_bit.mk`, `full_base_telephony.mk`, `vendor/twrp/config/common.mk`, `device.mk`; lunch choices `twrp_realme_trinket-user`, `-userdebug`, `-eng`. `init.recovery.qcom.rc` writes backlight 200 and `sys.usb.configfs 1`; `init.recovery.usb.rc` defines configfs gadget (Realme IDs). |
| **doha** (legacy) | `TW_THEME := portrait_hdpi`; pixel `RGBX_8888`; `RECOVERY_SDCARD_ON_DATA := true`; RTC fix; brightness panel0 max `255`, default `150`; `TW_INPUT_BLACKLIST := "hbtp_vm"`; `TW_USE_TOOLBOX := true`; `TW_EXCLUDE_DEFAULT_USB_INIT := true`; `TW_EXCLUDE_TWRPAPP := true`; `TW_EXTRA_LANGUAGES := true`; `TW_HAS_EDL_MODE := true`; `TW_INCLUDES_NTFS_3G := true` (sic, plural typo); `TW_NEW_ION_HEAP := true`; `TW_NO_SCREEN_TIMEOUT := true`; `TW_SCREEN_BLANK_ON_BOOT := true`; `Y_OFFSET := 80`, `H_OFFSET := -80`; `RECOVERY_INSTALLER_PATH := bootable/recovery/installer`; `USE_RECOVERY_INSTALLER := true`; custom LUN path; `TARGET_USES_LOGD := true`; `TW_INCLUDE_REPACKTOOLS := true`; `TWRP_INCLUDE_LOGCAT := true`; `BOARD_ROOT_EXTRA_FOLDERS := bluetooth dsp firmware persist`; `BOARD_PROVIDES_GPTUTILS := true`; `TARGET_USES_UEFI := true` | No `TW_INCLUDE_CRYPTO`/`TW_INCLUDE_CRYPTO_FBE` in BoardConfig (only `BOARD_USES_QCOM_FBE_DECRYPTION := true`). `AndroidProducts.mk` builds `omni_doha.mk`; `omni_doha.mk` inherits `vendor/omni/config/common.mk` and `vendor/omni/config/gsm.mk`, which do not exist in the `twrp-12.1` manifest. `omni.dependencies` points to `android-10` qcom twrp-common. |
| **sm6125-common** | `TW_THEME := portrait_hdpi`; pixel `RGBX_8888`; `RECOVERY_SDCARD_ON_DATA := true`; RTC fix; custom LUN path; brightness `/sys/class/leds/lcd-backlight/brightness`; `TW_EXCLUDE_DEFAULT_USB_INIT := true`; `TW_EXCLUDE_TWRPAPP := true`; `TW_INCLUDE_NTFS_3G := true`; `TW_INCLUDE_REPACKTOOLS := true`; `TW_INPUT_BLACKLIST := "hbtp_vm"`; `TW_NEW_ION_HEAP := true`; `TW_SCREEN_BLANK_ON_BOOT := true`; `TW_USE_TOOLBOX := true`; `Y_OFFSET := 110`, `H_OFFSET := -110`; `TWRP_INCLUDE_LOGCAT := true`; `TARGET_USES_LOGD := true`; `RECOVERY_INSTALLER_PATH := bootable/recovery/installer`; `USE_RECOVERY_INSTALLER := true`; crypto flags as in A.3 | `common.mk` inherits `base.mk`, `core_64_bit_only.mk`, `gsi_keys.mk`; sets `AB_OTA_UPDATER := true`, AB partitions, update_engine, `bootctrl.trinket`, dynamic partitions, fastbootd packages, `qcom_decrypt qcom_decrypt_fbe`, props (`ro.crypto.volume.filenames_mode=aes-256-cts`, `ro.crypto.allow_encrypt_override=true`, `keymaster_ver=4.0`, `sys.usb.controller=4e00000.dwc3`, `ro.hardware.keystore/gatekeeper/bootctrl=trinket`), `tzdata_twrp`, init scripts and HALs. `recovery.fstab` uses TWRP flags format; has logical system/vendor/product/system_ext/odm. |
| **laurel_sprout** (TWRP 14.1) | `TW_THEME := portrait_hdpi`; pixel `RGBX_8888`; `RECOVERY_SDCARD_ON_DATA := true`; RTC fix; brightness `/sys/class/leds/lcd-backlight/brightness`; `TW_EXCLUDE_DEFAULT_USB_INIT := true`; `TW_EXTRA_LANGUAGES := true`; `TW_DEFAULT_LANGUAGE := en`; `TW_INCLUDE_NTFS_3G := true`; `TW_INPUT_BLACKLIST := "hbtp_vm"`; `TW_EXCLUDE_APEX := true`; `TW_USE_TOOLBOX := true`; `TW_INCLUDE_RESETPROP := true`; `TW_INCLUDE_LIBRESETPROP := true`; `TW_FRAMERATE := 60`; `TWRP_INCLUDE_LOGCAT := true`; `TARGET_USES_LOGD := true`; `TW_INCLUDE_PYTHON := true` (for ABX); `TW_NO_LEGACY_PROPS := true`; `TARGET_USES_MKE2FS := true`; `BOARD_SUPPRESS_SECURE_ERASE := true` | Also adds Android 15 build fixes (`BUILD_BROKEN_PLUGIN_VALIDATION`, etc.), previously had comments about "TWRP 12.1 requirements". `AndroidProducts.mk` uses `twrp_laurel_sprout-ap2a-eng`. Extra lines such as `PLATFORM_SECURITY_PATCH := 2127-12-31`, `PLATFORM_VERSION := 99.87.36`. |
| **LineageOS** | Not a TWRP tree; recovery pixel `RGBX_8888` only | Do not use for TWRP feature flags. |
| **juniper** | `TW_THEME := portrait_hdpi`; `TW_DEVICE_VERSION := 1`; brightness panel0-backlight max `255`, default `200`; `TW_FRAMERATE := 60`; `TW_EXCLUDE_DEFAULT_USB_INIT := true`; `TW_USE_TOOLBOX := true`; `TW_EXCLUDE_APEX := true`; `TW_EXCLUDE_TWRPAPP := true`; `TW_INCLUDE_NTFS_3G := true`; `TW_EXTRA_LANGUAGES := true`; `TW_DEFAULT_LANGUAGE := en`; `TW_SCREEN_BLANK_ON_BOOT := true`; `RECOVERY_SDCARD_ON_DATA := true`; RTC fix; pixel `RGBX_8888`; `BOARD_SUPPRESS_SECURE_ERASE := true`; `TARGET_USES_MKE2FS := true`; crypto flags as in A.3 | No AVB flags, no `TW_USE_FSCRYPT_POLICY`, no `TW_FORCE_KEYMASTER_VER`, no `TW_PREPARE_DATA_MEDIA_EARLY`, no `system.prop`, no fastbootd, no logcat/LOGD, no resetprop, no repacktools, no `BOARD_HAS_LARGE_FILESYSTEM`. `twrp_juniper.mk` inherits `base.mk`, `core_64_bit.mk`, `vendor/twrp/config/common.mk`, `device.mk` (no `emulated_storage.mk`). `device.mk`: `PRODUCT_SHIPPING_API_LEVEL := 29`, `PRODUCT_USE_DYNAMIC_PARTITIONS := true`, `PRODUCT_PACKAGES_ENG += qcom_decrypt qcom_decrypt_fbe`. |

### A.5 What ginkgo (and the other SM6125 trees) have that juniper does not

These are observations from the fetched trees, not claims that every flag is required on juniper.

| Item | ginkgo | Other trees | juniper | Comment |
|---|---|---|---|---|
| `BOARD_AVB_ENABLE` block | yes | realme_trinket, laurel_sprout, LineageOS: yes; doha, sm6125-common, guamp: no | no | If juniper's bootloader enforces vbmeta/AVB, an unsigned recovery image may be rejected. ginkgo uses test key RSA4096 with `--flag 2`; realme/laurel use `--flags 3`; LineageOS uses `--set_hashtree_disabled_flag` + `--flags 2`. Do not mix these without checking the device's vbmeta layout. |
| `TW_USE_FSCRYPT_POLICY := 2` | yes | sm6125-common, guamp: yes | no | Candidate if userdata is FBE v2; ginkgo's fstab uses `aes-256-xts:aes-256-cts:v2+...wrappedkey_v0`; juniper's fstab currently uses `fileencryption=ice,wrappedkey,reservedsize=128M,quota,checkpoint=fs`. |
| `TW_FORCE_KEYMASTER_VER := true` | yes | guamp: yes | no | Related to FBE/keymaster compatibility. |
| `TW_PREPARE_DATA_MEDIA_EARLY := true` | yes | guamp: yes | no | Related to data/media setup before decryption. |
| `TARGET_SYSTEM_PROP += system.prop` | yes | doha has `system.prop` content but not reviewed for TARGET_SYSTEM_PROP; sm6125-common has `TW_OVERRIDE_SYSTEM_PROPS` | no `system.prop` | ginkgo's `system.prop` carries USB controller, gatekeeper, AVB props, keymaster 4.0 and FBE v2 crypto props. This is the most direct way to supply props missing from juniper's cmdline. |
| `TW_INCLUDE_FASTBOOTD := true` | yes (`device.mk`) | guamp: yes; sm6125-common: fastbootd packages in `common.mk` | no | Optional unless fastbootd is wanted; dynamic partitions exist on juniper. |
| `TW_INCLUDE_RESETPROP`, `TW_INCLUDE_REPACKTOOLS`, `TWRP_INCLUDE_LOGCAT`, `TARGET_USES_LOGD` | yes | doha, sm6125-common, guamp: yes (various) | no | Optional tooling/diagnostics; resetprop is useful for debugging OS props. |
| `BOARD_HAS_LARGE_FILESYSTEM := true` | yes | realme_trinket, laurel_sprout, LineageOS: yes | no | Juniper userdata is 57,181,810,688 bytes (> 4 GiB); all listed SM6125 references that set a large userdata size set this flag. |
| `emulated_storage.mk` | yes (`twrp_ginkgo.mk`) | — | no | Ginkgo inherits it alongside `core_64_bit_only.mk`; juniper inherits `core_64_bit.mk` only. Check if `/sdcard` emulation via `/data/media` is required. |
| `TW_OVERRIDE_SYSTEM_PROPS` | yes | sm6125-common: yes | no | Ginkgo overrides fingerprint/incremental props; sm6125-common uses it for system props. Optional. |
| `TW_INPUT_BLACKLIST := hbtp_vm` | yes | realme, doha, sm6125-common, laurel, guamp: yes | no | Check whether juniper actually has `hbtp_vm` touchscreen before copying; it may be a Xiaomi/Moto-specific input device. |
| recovery relink modules (`libion`, `libxml2`, etc.) | yes | doha/sm6125-common: more modules (ashmemd, libcap, libpcrecpp, libicu, etc.) | no | May be needed if the build fails linking missing libs; copy only what errors demand. |
| `TARGET_INIT_VENDOR_LIB` / `libinit_<device>` | yes (`libinit_ginkgo`) | sm6125-common/common.mk has Moto HALs and props; doha relies on `ro.hardware.*` props and qcom decrypt | no | Ginkgo needs a device init library for its `ro.hardware.*`/init properties; juniper may or may not. |
| cmdline `androidboot.selinux=permissive` | yes | realme, doha, sm6125-common, laurel, guamp: yes | no | Bring-up difference; juniper's cmdline has `buildvariant=user` and no selinux override. |
| cmdline `androidboot.usbconfigfs=true` / `sys.usb.controller` | yes (`system.prop` `a600000.dwc3` + cmdline `usbconfigfs=true`) | realme/doha/sm6125-common/laurel/LineageOS/guamp: `androidboot.usbcontroller=4e00000.dwc3` | no | `TW_EXCLUDE_DEFAULT_USB_INIT := true` means the device tree must supply its own USB init; verify USB/adb/MTP in recovery. Ginkgo uses `ro.hardware`/`sys.usb.controller`; most Moto/Realme trees pass `androidboot.usbcontroller=4e00000.dwc3` on the cmdline. |
| firmware mount | `/firmware` via `by-name/modem` vfat `mounttodecrypt` | doha/sm6125-common/guamp use `/vendor/firmware_mnt/image` paths or symlinks | `/vendor/firmware_mnt` vfat `wait,mounttodecrypt`; no `/firmware` | TWRP-visible path difference; README_BUILD already flags this as an open question. |
| external SD / OTG mount names and block nodes | `/external_sd` = `/dev/block/mmcblk1p1`; `/usb_otg` = `/dev/block/sda1` | doha/sm6125-common: `/external_sd` mmcblk1p1, `/usb_otg` sda1 | `/sdcard1` = `/dev/block/mmcblk0p1`; `/usb-otg` = `/dev/block/sdg1` | TWRP-recognized names are normally `/external_sd` and `/usb_otg`; juniper's `mmcblk0p1` (eMMC, not `mmcblk1p1`) and `sdg1` (UFS-style naming) need on-device verification. Already open in README_BUILD. |
| product inherits | `base.mk`, `core_64_bit_only.mk`, `emulated_storage.mk`, `vendor/twrp/config/common.mk`, `device.mk` | doha (legacy): `base.mk`, `core_64_bit.mk`, `full_base_telephony.mk`, `languages_full.mk`, `vendor/omni/...`; realme: `core_64_bit.mk`, `full_base_telephony.mk`, `vendor/twrp/config/common.mk`, `device.mk`; laurel: TWRP 14.1 | `base.mk`, `core_64_bit.mk`, `vendor/twrp/config/common.mk`, `device.mk` | Juniper's `twrp_juniper.mk`/`AndroidProducts.mk` already follow the `twrp_` naming required by TWRP 12.1. |

Additional reference facts:
- Ginkgo recovery fstab (`recovery/root/system/etc/recovery.fstab`) has logical `system`, `system_ext`, `product`, `vendor`, `odm` with `wait,avb,logical,first_stage_mount`; `cache`; `metadata` at `/dev/block/by-name/metadata`; `userdata` f2fs with `inlinecrypt,latemount,wait,check,formattable,fileencryption=aes-256-xts:aes-256-cts:v2+inlinecrypt_optimized+wrappedkey_v0,metadata_encryption=aes-256-xts:wrappedkey_v0,keydirectory=/metadata/vold/metadata_encryption,quota,reservedsize=128M,checkpoint=fs`; `misc`. Its `twrp.flags` includes `system_root` ext4 `/dev/block/by-name/system`, `vendor` ext4 `/dev/block/dm-1`, `system_image`, `vendor_image`, `/firmware` vfat by-name/modem with `display="Firmware";mounttodecrypt`, modem, bluetooth/dsp as `subpartitionof modem`, efs1/2/c/g, persist, `/usb_otg` sda1, `/external_sd` mmcblk1p1.
- Ginkgo's `init.recovery.qcom.rc` imports `/init.recovery.qcom_decrypt.rc`, sets `prepdecrypt.loglevel 2`, creates `/dev/block/platform/soc/${ro.boot.bootdevice}` symlink on `fs`, creates and mounts `/firmware` from `by-name/modem` (vfat, ro), and starts `health-hal-2-0` on boot. `init.recovery.usb.rc` uses configfs gadget `g1`/`g2` with ffs adb/fastboot, mtp/others and `${sys.usb.controller}`.
- Realme `recovery.fstab` uses `/` ext4 by-name/system, `/vendor`, `/cache`, `/metadata`, `/data` f2fs, `/sdcard` vfat `/dev/block/mmcblk1p1`, `/boot`, `/recovery`, `/misc`; there is no `twrp.flags` file.
- Doha `recovery/root/system/etc/twrp.fstab` (legacy name) has boot/data/dtbo/system/vendor/efs/persist/firmware/fsg/oem/dsp/metadata/misc/logo/keymaster/bt_firmware/external_sd/usb_otg with `slotselect`; its fstab userdata is f2fs with `fileencryption=ice:aes-256-cts,quota,reservedsize=128M`.
- sm6125-common `recovery.fstab` is in TWRP-flags format with logical system/vendor/product/system_ext/odm and `slotselect`, metadata ext4 `wrappedkey`, data f2fs `fileencryption=aes-256-xts:aes-256-cts:v2+inlinecrypt_optimized+wrappedkey_optimized,keydirectory=/metadata/vold/metadata_encryption`, firmware vfat modem `mounttodecrypt slotselect ro`, external_sd mmcblk1p1, usb_otg sda1. There is a typo `wipeinit` in its flags.
- TeamWin/android_device_qcom_twrp-common @ `android-12.1` README: FDE devices use `BOARD_USES_QCOM_DECRYPTION := true`; FBE devices use `BOARD_USES_QCOM_FBE_DECRYPTION := true`; `device.mk` needs `PRODUCT_PACKAGES += qcom_decrypt qcom_decrypt_fbe` (both are needed for FBE); `init.recovery.$(ro.hardware).rc` should import `/init.recovery.qcom_decrypt.rc` (the build adds this automatically if `init.recovery.qcom.rc` exists); device needs qseecomd/keymaster/gatekeeper binaries; Android 10+ binaries live in `system/bin`; ldcheck is used to check linking. Its `Android.mk` sets `BOARD_USES_QCOM_DECRYPTION := true` when FBE is enabled, and `qcom_decrypt_fbe` copies `crypto_fbe` and init files.

---

## (b) Host packages, repo tool, manifest command, build commands

### B.1 Host: Ubuntu 22.04 (jammy) x86_64

AOSP 12.1 itself is built with the in-tree prebuilt JDK 11, Make, and Python 3. Ubuntu 22.04 is sufficient. Install the base toolchain plus the classic TWRP extras. All packages in the first command below were checked on packages.ubuntu.com for jammy; the "commonly listed extras" line is from TWRP build guides and was not individually version-checked here.

```
sudo apt update
sudo apt install -y \
  git-core gnupg flex bison build-essential zip curl \
  zlib1g-dev gcc-multilib g++-multilib libc6-dev-i386 \
  libncurses5 libncurses5-dev libtinfo5 \
  lib32ncurses5-dev lib32z1-dev lib32readline-dev \
  x11proto-core-dev libx11-dev libgl1-mesa-dev \
  libxml2-utils xsltproc unzip fontconfig \
  python-is-python3 openjdk-11-jdk
```

Commonly listed extras from the TWRP guides (optional, convenient):

```
sudo apt install -y bc ccache gperf libssl-dev liblz4-tool lz4 lzop pngcrush rsync schedtool squashfs-tools libxml2
```

Verified jammy package facts:

| Package | jammy status / version |
|---|---|
| `repo` | 2.17.3-3 |
| `git` | 2.34.1 |
| `libncurses5` | 6.3-2ubuntu0.3 |
| `libncurses5-dev` | 6.3-2ubuntu0.3 |
| `libtinfo5` | 6.3-2ubuntu0.3 |
| `lib32ncurses5-dev`, `lib32ncurses-dev` | available |
| `lib32z1-dev` | 1:1.2.11.dfsg-2ubuntu9.2 |
| `lib32readline-dev` | 8.1.2-1 |
| `x11proto-core-dev` | 2021.5-1 (transitional to `x11proto-dev` 2021.5-1) |
| `openjdk-11-jdk` | 11.0.33 |
| `openjdk-17-jdk` | 17.0.21 (exists, but do not select it for this build) |
| `default-jdk` | 2:1.11-72build2 (OpenJDK 11 on jammy) |
| `python-is-python3` | 3.9.2-2 |
| `python2`, `python2-minimal` | exist in jammy; not needed for TWRP 12.1 unless a legacy script explicitly calls python2 |

If apt cannot find a multilib package (`lib32ncurses5-dev`, `lib32readline-dev`), enable the `universe` component (`sudo add-apt-repository universe`).

### B.2 Repo tool

Option 1, Ubuntu package (verified version 2.17.3-3, which is newer than the 2.4+ the AOSP docs ask for):

```
sudo apt install -y repo
repo --version
```

Option 2, current launcher from Google storage (the launcher is Python 3: starts `#!/usr/bin/env python3`, requires Python >= 3.6; jammy has Python 3.10):

```
mkdir -p "$HOME/.local/bin"
curl -o "$HOME/.local/bin/repo" https://storage.googleapis.com/git-repo-downloads/repo
chmod +x "$HOME/.local/bin/repo"
export PATH="$HOME/.local/bin:$PATH"
repo --version
```

Configure git identity (required by repo/git; missing identity breaks commits during sync):

```
git config --global user.name "Your Name"
git config --global user.email "you@example.com"
```

### B.3 Minimal manifest and repo init

Correct manifest (do not use `platform_manifest_twrp_omni`):

- Repository: `https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git`
- Branch: `twrp-12.1` (Android 12.1.0_r4 base)
- The branch's `default.xml` includes `twrp-default.xml` and `remove-minimal.xml`. `twrp-default.xml` replaces TeamWin/AOSP projects for recovery (bootable/recovery, build/make, build/soong, external/icu, libxml2, python3, sqlite, adb, system/core, libhidl, libhwbinder, security, update_engine, vold, extras, vendor/twrp, external/zip, magisk-prebuilt, lineage bash/libncurses/nano/ntfs-3g, hardware/interfaces, qcom repos, GCC 4.9 prebuilts) and **already includes `device/qcom/common` and `device/qcom/twrp-common` at revision `android-12.1`**.

Commands:

```
mkdir -p "$HOME/twrp12"
cd "$HOME/twrp12"
repo init -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git -b twrp-12.1 --depth=1
repo sync -c -j4 --force-sync --no-clone-bundle --no-tags
```

If GitHub connectivity or repo load is an issue, reduce `-j` (for example `-j2`). `--depth=1` keeps the sync shallow and is appropriate for a one-off build.

### B.4 Add the juniper device tree

The standard manifest already supplies the Qualcomm common projects, so no manual clone of `android_device_qcom_twrp-common` is required. Copy the local tree into the source tree:

```
cp -a /path/to/device_tree_juniper "$HOME/twrp12/device/vsmart/juniper"
```

Expected placement of files:

- `device/vsmart/juniper/BoardConfig.mk`
- `device/vsmart/juniper/AndroidProducts.mk` (`twrp_juniper.mk`, lunch choice `twrp_juniper-eng`)
- `device/vsmart/juniper/twrp_juniper.mk`
- `device/vsmart/juniper/device.mk`
- `device/vsmart/juniper/recovery/root/system/etc/recovery.fstab`
- `device/vsmart/juniper/recovery/root/system/etc/twrp.flags` (juniper has this)
- prebuilt kernel/DTB/DTBO under `device/vsmart/juniper/prebuilt/` as referenced in `BoardConfig.mk`

If the tree is kept in its own git repository and you prefer `repo` to manage it, a `.repo/local_manifests/juniper.xml` with a `<project path="device/vsmart/juniper" .../>` entry also works; otherwise the plain copy above is enough. If you ever need to add the qcom common projects manually outside the manifest, use `TeamWin/android_device_qcom_twrp-common` and `TeamWin/android_device_qcom_common`, both branch `android-12.1` (not `android-10`).

### B.5 Build commands

From the TWRP 12.1 manifest README and the ginkgo/guamp READMEs:

```
cd "$HOME/twrp12"
export ALLOW_MISSING_DEPENDENCIES=true
source build/envsetup.sh
lunch twrp_juniper-eng
mka recoveryimage
```

- `ALLOW_MISSING_DEPENDENCIES=true` is required for standalone device trees; juniper's BoardConfig also sets `ALLOW_MISSING_DEPENDENCIES`, `SOONG_ALLOW_MISSING_DEPENDENCIES`, `BUILD_BROKEN_DUP_RULES`, `BUILD_BROKEN_ELF_PREBUILT_PRODUCT_COPY_FILES`, and `BUILD_BROKEN_MISSING_REQUIRED_MODULES`.
- `mka recoveryimage` is the target for a recovery-partition device. The manifest README lists `mka bootimage` for recovery-as-boot (not juniper) and `mka vendorbootimage`.
- Output is under `out/target/product/juniper/` (for example `recovery.img`). If `mka` is inconvenient or OOMs, use `make -jN recoveryimage` with a smaller `N`.
- `juniper` is A-only (`AB_OTA_UPDATER := false`) and uses a normal recovery partition; do not set `BOARD_USES_RECOVERY_AS_BOOT` or `TARGET_NO_RECOVERY` for it.
- `TB` tool / `repo` prefix notes: TWRP 12.1 manifest README explicitly says the device makefile and dependencies file should use the `twrp` prefix (juniper already does: `twrp_juniper.mk`, `twrp_juniper-eng`, `vendor/twrp/config/common.mk`).

---

## (c) Known build pitfalls on Ubuntu 22.04

### C.1 Python 2 vs Python 3
- AOSP 12.1 builds with Python 3; the current repo launcher is Python 3 and requires >= 3.6. Ubuntu 22.04 has Python 3.10 by default and **does not install a `/usr/bin/python` symlink**.
- Some AOSP 12.1 build scripts still use `#!/usr/bin/env python` (verified in fetched TeamWin `android_build` tools), so invoke the build with `python-is-python3` installed, which supplies `/usr/bin/python` -> python3.10. Without it you can see `/usr/bin/env: 'python': No such file or directory` (reported in the XDA TWRP build guide for repo init on a fresh machine; fix there was `sudo apt install python-is-python3`).
- Do not install `python2` as a default remedy; jammy only has it as a legacy package, and TWRP 12.1 does not require host Python 2. The manifest still carries `external/python/cpython2` and `prebuilts/python/linux-x86/2.7.5` for in-tree legacy tools; that is build-internal, not a host requirement.
- If you use an ancient `repo` script that begins with a Python 2 shebang, python-is-python3 alone may not satisfy it; install the jammy `repo` package (2.17.3-3) or the current Python 3 launcher instead.

### C.2 JDK version
- AOSP 12.1 uses an in-tree JDK 11 (`prebuilts/jdk/jdk11`; the manifest also includes `jdk8` and `jdk9`). `TeamWin/android_build/android-12.1/envsetup.sh` exports `ANDROID_JAVA_HOME` and `JAVA_HOME` from the build variables during `source build/envsetup.sh`, so the build uses the in-tree JDK.
- Do not set `JAVA_HOME` to JDK 17 or 21 or install a non-11 default, and do not add `openjdk-17-jdk` as the selected JDK. If you want a host fallback, `openjdk-11-jdk` (11.0.33 on jammy) is the matching version; `default-jdk` on jammy is also 11.
- If you see unexpected `javac`/Soong errors after sourcing envsetup, check `echo "$JAVA_HOME"`; it should point into the source tree's prebuilt JDK, not `/usr/lib/jvm/java-17-...`.

### C.3 libncurses5 / libtinfo5
- On Ubuntu 22.04, install `libncurses5`, `libncurses5-dev`, `libtinfo5`, and `lib32ncurses5-dev` (all available, 6.3-2ubuntu0.3). They are no longer in the short AOSP install line but are still needed by `clang`/ncurses links and TWRP guides.
- Failure mode without them: `clang: error while loading shared libraries: libtinfo.so.5: cannot open shared object file` (StackOverflow; solution on Ubuntu 22.04: `sudo apt install libtinfo5`); Google Groups android-building also reports builds failing very early without `libncurses5`, even on newer AOSP branches, with the 22.04 package as the fix.
- On Ubuntu 24.04+ the packages are removed, and guides use manual 22.04 `.deb` installation or a `.so.5` -> `.so.6` symlink. That workaround is **not** needed on 22.04, where the real packages are available.

### C.4 Multilib and 32-bit host tools
- Do not drop the classic 32-bit dependencies: `gcc-multilib`, `g++-multilib`, `libc6-dev-i386`, `lib32z1-dev`, `lib32ncurses5-dev`, `lib32readline-dev`. AOSP 12.1's host toolchain and some prebuilt 32-bit tools need them.
- If apt reports "unable to locate package" for `lib32ncurses5-dev` or `lib32readline-dev`, enable `universe`.

### C.5 Deprecated `git://` URLs
- GitHub disabled the unauthenticated `git://` protocol in 2022. Several older TWRP guides and device READMEs (including ginkgo's and the Zillion docs) still show `git://github.com/...`. Use `https://github.com/...` for `repo init`, remotes, and manual clones.
- Symptoms of hitting `git://`: hangs, connection resets/timeouts, or `fatal: remote error: ...` during `repo init`/`repo sync`.

### C.6 Repo tool and manifest branch pitfalls
- Use `platform_manifest_twrp_aosp` branch `twrp-12.1`. `platform_manifest_twrp_omni` has no `twrp-12.1` branch; `twrp-11`, `twrp-10.0-deprecated`, etc. are the wrong Android base.
- `repo` from jammy apt is 2.17.3-3, above the 2.4+ requirement in AOSP docs; the current launcher from `storage.googleapis.com` works on Python 3.10. Avoid very old repo versions that still rely on Python 2.
- Always set `git config --global user.name` and `user.email` before `repo sync`/build; missing identity causes failures in git operations.
- Shallow init (`--depth=1`) is supported and saves a lot of download, but re-running later without care may leave a shallow tree; keep the same flag or re-init.

### C.7 Device tree / TWRP 12.1 conventions
- TWRP 12.1 requires `twrp_<device>.mk` product naming, a `twrp_<device>-eng` lunch choice, inheritance of `vendor/twrp/config/common.mk`, and a `twrp.dependencies` (if present). `twrp-12.1` has no `vendor/omni/config/common.mk`, so Omni-era trees (such as doha) cannot simply be dropped in; port the flags, not the product makefile.
- FDE decryption is not supported in the `twrp-12.1` branch per the manifest README; only FBE is supported. Juniper's data fstab uses `fileencryption=ice,wrappedkey,...` (FBE), `device.mk` includes `qcom_decrypt qcom_decrypt_fbe`, and its BoardConfig sets `TW_INCLUDE_CRYPTO_FBE` / `TW_INCLUDE_FBE_METADATA_DECRYPT` / `BOARD_USES_QCOM_FBE_DECRYPTION`, so it is on the FBE path. Do not add FDE-only flags from old trees.
- `twrp.flags` and `recovery.fstab` both matter: TWRP 12.1 reads `/etc/twrp.fstab` else `/etc/recovery.fstab` as the main fstab, then overlays `/etc/twrp.flags`. Juniper has both files; make sure dynamic/logical partitions in `recovery.fstab` and TWRP-only partitions in `twrp.flags` are both present in the ramdisk paths (`recovery/root/system/etc/`). The old `twrp.fstab` name used by doha still works as the fallback base but lacks flags overlay support if no `twrp.flags` is added.
- The manifest already provides `device/qcom/common` and `device/qcom/twrp-common` at `android-12.1`; do not overwrite them with an `android-10` CaptainThrowback clone (README_BUILD is outdated on this point). If the build still complains about qcom decrypt sources, verify those two paths exist after sync and are on revision `android-12.1`.

### C.8 Build environment and resource pitfalls
- AOSP's current build requirements page lists 400 GB disk and 64 GB RAM for a full AOSP tree. The minimal TWRP manifest is much smaller, but still expect a multi-GB checkout and build output; use `--depth=1` and prune unused projects if space is tight.
- For RAM, 8 GB is a practical minimum for TWRP builds; the XDA guide reports `mka` stalling near 96% on a low-RAM machine (users fixed it by ensuring 8 GB). If the machine has less, add swap and limit parallel jobs (`make -j2 recoveryimage` or `mka recoveryimage -j2`).
- `mka` picks its own job count from the host; if it gets OOM-killed or the machine becomes unresponsive, switch to `make -jN recoveryimage` with a smaller `N`.
- Run the build in a persistent terminal or detached session with a log; a dropped SSH/WSL session can leave a half-written `out/` directory. Re-run `mka recoveryimage` after cleaning only the failing target's intermediates if needed.
- Optional `ccache` is available on jammy; TWRP trees often benefit from `export USE_CCACHE=1` with `ccache -M 20G` (not required by the manifest).

### C.9 Juniper-specific risk checklist (from the comparison)
1. **AVB/vbmeta**: juniper has no `BOARD_AVB_*` block while ginkgo, realme_trinket, laurel_sprout, and LineageOS all have one. If the bootloader rejects the recovery image or vbmeta verification blocks boot, add an AVB block modeled on ginkgo (testkey_rsa4096, SHA256_RSA4096, rollback 1, location 1, `--flag 2`) or the syntax used by the closest verified tree, and understand that test keys are not production keys.
2. **FBE v2/config**: juniper has FBE flags but lacks `TW_USE_FSCRYPT_POLICY := 2`, `TW_FORCE_KEYMASTER_VER := true`, `TW_PREPARE_DATA_MEDIA_EARLY := true`, and a `system.prop`. Ginkgo's `system.prop` is the reference for the missing `sys.usb.controller`, `vendor.gatekeeper.disable_spu`, `keymaster_ver`, and FBE v2 crypto props. Without these, decryption may fail or hang at boot depending on the vendor's keymaster/crypto setup.
3. **USB**: juniper sets `TW_EXCLUDE_DEFAULT_USB_INIT := true` but has neither `androidboot.usbconfigfs=true` nor `androidboot.usbcontroller=4e00000.dwc3` in the cmdline and no `system.prop` `sys.usb.controller`. Verify USB init in the tree (or adopt the Moto/Realme pattern: `androidboot.usbcontroller=4e00000.dwc3` plus configfs init, or ginkgo's `system.prop` + `init.recovery.usb.rc`).
4. **Storage nodes/names**: `/sdcard1` -> `mmcblk0p1` and `/usb-otg` -> `sdg1` differ from every SM6125 reference (which use `/external_sd` `mmcblk1p1` and `/usb_otg` `sda1`, or UFS `sdg1` on different hardware). Confirm the actual block device names and consider TWRP-standard mount point names so backups, MTP, and UI show them correctly.
5. **Firmware path**: juniper mounts modem at `/vendor/firmware_mnt` (vfat, `mounttodecrypt`); ginkgo mounts it at `/firmware` and adds a `twrp.flags` entry. If recovery reports missing firmware/modem or decryption needs `/firmware`, add a symlink or a `/firmware` mount as ginkgo does.
6. **Large userdata**: consider `BOARD_HAS_LARGE_FILESYSTEM := true` (set by ginkgo, realme_trinket, laurel_sprout, LineageOS) because juniper's userdata is ~57.2 GB.
7. **Optional features**: fastbootd, resetprop, repacktools, logcat/LOGD, and `TW_OVERRIDE_SYSTEM_PROPS` are absent from juniper but present in ginkgo/most Moto trees. Add them only as needed; they are not required for a first boot.
8. **Prebuilt DTB handling**: juniper includes DTB in boot image (`BOARD_INCLUDE_DTB_IN_BOOTIMG := true`, prebuilt dtb dir) and a separated prebuilt dtbo, matching modern trinket trees; keep the `--dtb_offset 0x01f00000` / header v2 alignment in mind if you replace the prebuilt images.

---

## (d) URLs fetched

All URLs below were fetched during this research on 2026-12-20 (some via `mcp__ddg-search__fetch_content`/`mcp__scrapling__make_request`, some via `curl`). Search-engine result URLs that were not fetched are not listed except where noted.

### D.1 TWRP 12.1 manifest and build system

- https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp (branch `twrp-12.1`)
- https://raw.githubusercontent.com/minimal-manifest-twrp/platform_manifest_twrp_aosp/twrp-12.1/default.xml
- https://raw.githubusercontent.com/minimal-manifest-twrp/platform_manifest_twrp_aosp/twrp-12.1/twrp-default.xml
- https://raw.githubusercontent.com/minimal-manifest-twrp/platform_manifest_twrp_aosp/twrp-12.1/remove-minimal.xml
- https://raw.githubusercontent.com/minimal-manifest-twrp/platform_manifest_twrp_aosp/twrp-12.1/README.md
- https://github.com/minimal-manifest-twrp/platform_manifest_twrp_omni (branches checked; no `twrp-12.1`)
- https://github.com/TeamWin/android_device_qcom_twrp-common (branch `android-12.1`)
- https://raw.githubusercontent.com/TeamWin/android_device_qcom_twrp-common/android-12.1/README.md
- https://raw.githubusercontent.com/TeamWin/android_device_qcom_twrp-common/android-12.1/Android.mk
- https://github.com/TeamWin/android_device_qcom_common (branch `android-12.1`)
- https://github.com/TeamWin/android_vendor_twrp (branches checked via `git ls-remote`)
- https://github.com/TeamWin/android_bootable_recovery (branch `android-12.1`; shallow clone for source check)
- https://raw.githubusercontent.com/TeamWin/android_bootable_recovery/android-12.1/twrp.cpp
- https://raw.githubusercontent.com/TeamWin/android_bootable_recovery/android-12.1/partitionmanager.cpp
- https://raw.githubusercontent.com/TeamWin/android_bootable_recovery/android-12.1/partition.cpp
- https://raw.githubusercontent.com/TeamWin/android_build/android-12.1/envsetup.sh
- https://raw.githubusercontent.com/TeamWin/android_build/android-12.1/tools/check_elf_file.py
- https://raw.githubusercontent.com/TeamWin/android_build/android-12.1/tools/merge-event-log-tags.py
- https://raw.githubusercontent.com/TeamWin/android_build_soong/android-12.1/java/config/config.go
- https://storage.googleapis.com/git-repo-downloads/repo (current launcher script)

### D.2 Device trees (raw GitHub files fetched)

**ginkgo (TeamWin/android_device_xiaomi_ginkgo, branch `android-12.1`)**
- https://raw.githubusercontent.com/TeamWin/android_device_xiaomi_ginkgo/android-12.1/BoardConfig.mk
- https://raw.githubusercontent.com/TeamWin/android_device_xiaomi_ginkgo/android-12.1/AndroidProducts.mk
- https://raw.githubusercontent.com/TeamWin/android_device_xiaomi_ginkgo/android-12.1/twrp_ginkgo.mk
- https://raw.githubusercontent.com/TeamWin/android_device_xiaomi_ginkgo/android-12.1/device.mk
- https://raw.githubusercontent.com/TeamWin/android_device_xiaomi_ginkgo/android-12.1/twrp.dependencies
- https://raw.githubusercontent.com/TeamWin/android_device_xiaomi_ginkgo/android-12.1/system.prop
- https://raw.githubusercontent.com/TeamWin/android_device_xiaomi_ginkgo/android-12.1/recovery/root/system/etc/recovery.fstab
- https://raw.githubusercontent.com/TeamWin/android_device_xiaomi_ginkgo/android-12.1/recovery/root/system/etc/twrp.flags
- https://raw.githubusercontent.com/TeamWin/android_device_xiaomi_ginkgo/android-12.1/recovery/root/init.recovery.qcom.rc
- https://raw.githubusercontent.com/TeamWin/android_device_xiaomi_ginkgo/android-12.1/recovery/root/init.recovery.usb.rc
- https://raw.githubusercontent.com/TeamWin/android_device_xiaomi_ginkgo/android-12.1/README.md

**realme_trinket (realme-trinket-organization/device_realme_trinket-recovery, branch `twrp-12.1`)**
- https://raw.githubusercontent.com/realme-trinket-organization/device_realme_trinket-recovery/twrp-12.1/BoardConfig.mk
- https://raw.githubusercontent.com/realme-trinket-organization/device_realme_trinket-recovery/twrp-12.1/AndroidProducts.mk
- https://raw.githubusercontent.com/realme-trinket-organization/device_realme_trinket-recovery/twrp-12.1/twrp_realme_trinket.mk
- https://raw.githubusercontent.com/realme-trinket-organization/device_realme_trinket-recovery/twrp-12.1/device.mk
- https://raw.githubusercontent.com/realme-trinket-organization/device_realme_trinket-recovery/twrp-12.1/recovery.fstab
- https://raw.githubusercontent.com/realme-trinket-organization/device_realme_trinket-recovery/twrp-12.1/recovery/root/init.recovery.qcom.rc
- https://raw.githubusercontent.com/realme-trinket-organization/device_realme_trinket-recovery/twrp-12.1/recovery/root/init.recovery.usb.rc

**doha (trinket-common/teamwin_device_motorola_doha, branch `android-12.1`)**
- https://raw.githubusercontent.com/trinket-common/teamwin_device_motorola_doha/android-12.1/BoardConfig.mk
- https://raw.githubusercontent.com/trinket-common/teamwin_device_motorola_doha/android-12.1/AndroidProducts.mk
- https://raw.githubusercontent.com/trinket-common/teamwin_device_motorola_doha/android-12.1/omni_doha.mk
- https://raw.githubusercontent.com/trinket-common/teamwin_device_motorola_doha/android-12.1/device.mk
- https://raw.githubusercontent.com/trinket-common/teamwin_device_motorola_doha/android-12.1/recovery/root/system/etc/recovery.fstab
- https://raw.githubusercontent.com/trinket-common/teamwin_device_motorola_doha/android-12.1/recovery/root/system/etc/twrp.fstab
- https://raw.githubusercontent.com/trinket-common/teamwin_device_motorola_doha/android-12.1/system.prop

**sm6125-common (trinket-common/teamwin_device_motorola_sm6125-common, branch `general_tree`)**
- https://raw.githubusercontent.com/trinket-common/teamwin_device_motorola_sm6125-common/general_tree/BoardConfigCommon.mk
- https://raw.githubusercontent.com/trinket-common/teamwin_device_motorola_sm6125-common/general_tree/common.mk
- https://raw.githubusercontent.com/trinket-common/teamwin_device_motorola_sm6125-common/general_tree/recovery.fstab

**laurel_sprout (romreviewer/android_device_xiaomi_laurel_sprout, branch `twrp-14.1`)**
- https://raw.githubusercontent.com/romreviewer/android_device_xiaomi_laurel_sprout/twrp-14.1/BoardConfig.mk
- https://raw.githubusercontent.com/romreviewer/android_device_xiaomi_laurel_sprout/twrp-14.1/AndroidProducts.mk

**LineageOS (lineage-19.1)**
- https://raw.githubusercontent.com/LineageOS/android_device_xiaomi_sm6125-common/lineage-19.1/BoardConfigCommon.mk
- https://raw.githubusercontent.com/LineageOS/android_device_xiaomi_ginkgo/lineage-19.1/BoardConfig.mk
- https://raw.githubusercontent.com/LineageOS/android_device_xiaomi_ginkgo/lineage-19.1/lineage_ginkgo.mk
- https://raw.githubusercontent.com/LineageOS/android_device_xiaomi_ginkgo/lineage-19.1/rootdir/etc/fstab.qcom

**guamp (TeamWin/android_device_motorola_guamp, branch `android-12.1`, adjacent SM6115 reference)**
- https://raw.githubusercontent.com/TeamWin/android_device_motorola_guamp/android-12.1/BoardConfig.mk
- https://raw.githubusercontent.com/TeamWin/android_device_motorola_guamp/android-12.1/device.mk
- https://raw.githubusercontent.com/TeamWin/android_device_motorola_guamp/android-12.1/README.md

**GitHub API/listing checks**
- https://api.github.com/orgs/TeamWin/repos (and repo/branch listing endpoints; later rate-limited)
- https://api.github.com/orgs/trinket-common/repos
- https://api.github.com/orgs/realme-trinket-organization/repos
- https://api.github.com/orgs/motorola-sm6125/repos
- `git ls-remote --heads` on `TeamWin/android_device_qcom_twrp-common`, `TeamWin/android_device_qcom_common`, `TeamWin/android_vendor_twrp`, `TeamWin/android_bootable_recovery`, `TeamWin/android_device_xiaomi_ginkgo`

### D.3 Guides, docs, threads

- https://twrp.me/faq/howtocompiletwrp.html
- https://source.android.com/docs/setup/start/initializing (redirects to https://source.android.com/docs/setup/start/requirements)
- https://source.android.com/docs/setup/start/requirements
- https://xdaforums.com/t/guide-to-twrp-building.4515895/
- https://devzillion.github.io/Documentation/guides/android/twrp/BuildingTWRP.html
- https://gist.github.com/lopestom/3c1f3eaa66248c56e61acf19ddd4b96c
- https://groups.google.com/g/android-building/c/DbDKuaIik3M
- https://stackoverflow.com/questions/48674104/clang-error-while-loading-shared-libraries-libtinfo-so-5-cannot-open-shared-o (direct fetch returned 403; used only the search-result snippet stating `sudo apt install libtinfo5` fixes it on Ubuntu 22.04)

### D.4 Ubuntu jammy package pages

- https://packages.ubuntu.com/jammy/repo
- https://packages.ubuntu.com/jammy/git
- https://packages.ubuntu.com/jammy/libncurses5
- https://packages.ubuntu.com/jammy/libncurses5-dev
- https://packages.ubuntu.com/jammy/libtinfo5
- https://packages.ubuntu.com/jammy/lib32ncurses5-dev
- https://packages.ubuntu.com/jammy/lib32ncurses-dev
- https://packages.ubuntu.com/jammy/lib32z1-dev
- https://packages.ubuntu.com/jammy/lib32readline-dev
- https://packages.ubuntu.com/jammy/x11proto-core-dev
- https://packages.ubuntu.com/jammy/x11proto-dev
- https://packages.ubuntu.com/jammy/openjdk-11-jdk
- https://packages.ubuntu.com/jammy/openjdk-17-jdk
- https://packages.ubuntu.com/jammy/default-jdk
- https://packages.ubuntu.com/jammy/python2
- https://packages.ubuntu.com/jammy/python2-minimal
- https://packages.ubuntu.com/jammy/python-is-python3

### D.5 Device/SoC fact checks

- https://www.gsmarena.com/xiaomi_redmi_9t-10670.php (Redmi 9T = Snapdragon 662, SM6115-class)
- https://www.mi.com/global/product/redmi-9t/specs/ (Redmi 9T = Snapdragon 662)
- https://www.gsmarena.com/motorola_moto_g9_plus-10432.php (Moto G9 Plus = Snapdragon 730G; `odessa` premise corrected)
- https://www.gsmarena.com/motorola_moto_g8_plus-9916.php (Moto G8 Plus = Snapdragon 665; `doha` README also says trinket/SM6125)
- https://www.gsmarena.com/motorola_moto_g8_power-10052.php (Moto G8 Power = SDM665 Snapdragon 665, Adreno 610, eMMC 5.1)
- https://www.gsmarena.com/motorola_moto_g8-10051.php (Moto G8 = SM6125 Snapdragon 665, Adreno 610, eMMC 5.1)
- `devicespecifications` and `gsmchoice` Realme 5 RMX1911 pages were also fetched via search results earlier in the research (SM6125 Snapdragon 665); those search-result redirect URLs were not retained.
