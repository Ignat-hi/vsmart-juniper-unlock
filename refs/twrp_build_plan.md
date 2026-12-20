# TWRP build plan — Vsmart Joy 4 (`juniper`, SM6125 / trinket, Android 10, A-only, dynamic partitions, AVB 1.1, locked)

Status: static analysis of `root/firmware/*`, `root/device/*`, `root/abl_dec/*.md` + read-only adb root dumps (taken 2026-12-18 01:09–01:15; the `juniper_root` daemon stopped answering at ~01:20 — see §6). No device or host reboot, no writes to device.

Artifacts already extracted in this fork (reused by the device tree):
- `refs/_dtb.bin` (512494 B, exact boot.img dtb region) and `refs/_dtb_split/00.dtb … 08.dtb` (the 9 FDT blobs, order preserved)
- `refs/_dtbo_trimmed.img` (117968 B = dtbo table `0x1ccd0`, first bytes of `update.zip!firmware-update/dtbo.img`)
- `refs/_vbmeta.img` (8192 B), `refs/_vbmeta_system.img` (4096 B) from `update.zip!firmware-update/`
- `refs/_stock_recovery_head.bin` (first 8 KiB of `/dev/block/by-name/recovery`), `refs/_stock_recovery_ramdisk.gz` (10213930 B), `refs/_stock_recovery.cpio` (20 MB, stock recovery ramdisk, 433 entries: `system/etc/recovery.fstab`, `init.recovery.qcom.rc`, `init.rc`, `prop.default`, …)
- `root/firmware/boot_kernel.bin` (11394799 B gzip `Image`), `root/firmware/boot_kernel.raw` (32981504 B, ARM64 `Image`, "Linux version 4.14.117-perf+ (vsmart@vsm-build-svr09-pp) (clang 8.0.12…)")
- root/device/ already holds `qseecomd`, `qseecom_client`, `libQSEEComAPI.so`, `libkeymasterdeviceutils.so`, `libkeymasterutils.so`, `libqtikeymaster4.so`, `android.hardware.keymaster@4.0-service-qti`, `vendor.qti.hardware.qseecom@1.0-service` (the FBE-decrypt blobs)

## 0. Device facts that drive the build

| item | value (source) |
|---|---|
| product / device | `juniper`, `juniper_rus` on this unit (OTA pre-device `juniper`; also `juniper_open`) — assert all three |
| OS / vendor API | Android 10, SDK 29, VNDK 29, treble=true, system-as-root false (`ro.build.system_root_image=false`), A-only (no slot props), `ro.hardware=qcom` → `init.recovery.qcom.rc` |
| SoC / arch | SM6125 trinket, `ro.board.platform=trinket`, arm64-v8a + armeabi-v7a/armeabi; 64-bit binder |
| display | 1080x2340, density 480, portrait; panel `dsi_td4320_tianma_vid_display`; backlight `/sys/class/backlight/panel0-backlight/brightness`, max 255 (stock recovery init writes 200) |
| touch | `synaptics_tcm_touch` (event3) + `touchpanel-input` (event1), driver built into kernel (no touch `.ko` in `/vendor/lib/modules`) |
| USB | UDC `4e00000.dwc3`, `sys.usb.controller=4e00000.dwc3`; `ro.boot.usbcontroller` is NOT set, so recovery init must set the controller explicitly |
| kernel | 4.14.117-perf+ gzip, `CONFIG_RD_GZIP=y`, **no `CONFIG_RD_LZ4`** (ramdisk MUST be gzip), `CONFIG_MODULES=y`, loop, dm-verity, dm-crypt, dm-default-key, F2FS, EXT4, FUSE, FS_ENCRYPTION (ICE), QUOTA, USB_CONFIGFS, USB_F_MASS_STORAGE, SELinux |
| bootloader state | locked: `ro.boot.flash.locked=1`, `ro.boot.verifiedbootstate=green`, `ro.boot.vbmeta.device_state=locked`, `ro.boot.secureboot=yes`, fastboot `unlocked:no secure:yes`; `androidboot.dtb_idx=7`, `androidboot.dtbo_idx=0`, `androidboot.boot_devices=soc/4804000.ufshc` |
| cmdline (stock boot & stock recovery identical) | `console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 msm_rtb.filter=0x237 service_locator.enable=1 swiotlb=1 earlycon=msm_geni_serial,0x4a90000 loop.max_part=7 cgroup.memory=nokmem,nosocket buildvariant=user` |
| partitions (`/proc/partitions`, KiB) | `boot`=sde19 65536 (64 MiB), `recovery`=sda11 98304 (96 MiB), `dtbo`=sde16 24576 (24 MiB), `vbmeta`=sde15 64, `vbmeta_system`=sda13 64, `super`=sda14 4718592 (4.5 GiB), `metadata`=sda16 16384 (16 MiB), `userdata`=sda17 55841612 (~53 GiB), `cache`=sda12 524288, `misc`=sda3 1024, `persist`=sda2 32768, `modem`=sde4 204800, `bluetooth`=sde5 1024; LUNs sda–sdf (USB storage will enumerate as sdg+) |
| dynamic partitions | `super` 4.5 GiB, group `qti_dynamic_partitions` max 4827643904; logical: `system` 1912471552, `product` 945577984, `vendor` 620171264, `csc` 292241408 (A3 OTA `dynamic_partitions_op_list`; A5 build is newer — re-check its op list); no `/dev/block/by-name/{system,vendor,product,csc}`, runtime mapper is `/dev/block/mapper/*` |
| filesystems | system/product/vendor/csc ext4 logical; cache ext4; metadata ext4 `wrappedkey,formattable`; userdata **f2fs** `fileencryption=ice,wrappedkey,reservedsize=128M`; sdcard vfat via `4784000.sdhci` mmc_host*; OTG via `*.ssusb/*.dwc3/xhci-hcd.0.auto*` |
| crypto | FBE (`ro.crypto.type=file`, `ro.crypto.state=encrypted`, `ro.crypto.volume.filenames_mode=aes-256-cts`), metadata encryption with wrapped key; keymaster 4.0 (`/vendor/bin/hw/android.hardware.keymaster@4.0-service-qti`), gatekeeper 1.0 (`/vendor/bin/hw/android.hardware.gatekeeper@1.0-service-qti`), `/vendor/bin/qseecomd`, libs `libQSEEComAPI.so libkeymasterdeviceutils.so libkeymasterprovision.so libkeymasterutils.so libqtikeymaster4.so vendor.qti.hardware.qseecom@1.0.so` |
| stock `recovery.img` (read from sda11) | ANDROID! header v2, page 4096, kernel 11394799 gzip @0x1000, ramdisk 10213930 @0xadf000, `recovery_dtbo_size`=117968 @0x149d000, `header_size`=0x67c, `dtb_size`=512494 @0x14ba000, `dtb_addr`=0x01f00000, os_version 0x1400014c (10.0.0, 2020-12), stock ramdisk = Android recovery with `system/etc/recovery.fstab` (non-A/B: `system/product/vendor` logical first_stage_mount, cache, metadata wrappedkey, data f2fs encryptable, mmcblk1p1 /sdcard) and `init.recovery.qcom.rc` (backlight 200, configfs adb gadget on `${sys.usb.controller}`) |
| AVB | main `vbmeta.img`: AVB0, alg SHA256_RSA4096, **flags=0**, rollback 0, descriptors for `recovery`, chain `vbmeta_system`, `boot` (sha256 hash), `dtbo` (sha256 hash), `vendor` + boot/vendor os_version props (2020-10-01); `vbmeta_system.img`: SHA256_RSA2048, flags=0, hashtree for `system` + `product`; dtbo partition carries AVBf footer (image size 0x1ccd0) |

## 1. TWRP source manifest

**Primary: `platform_manifest_twrp_aosp`, branch `twrp-12.1` (TWRP 3.7.1_12).**
- Verified: `TeamWin/android_bootable_recovery` branch `android-12.1` `variables.h` defines `TW_MAIN_VERSION_STR "3.7.1_12"`; minimal manifest branch list = `twrp-11`, `twrp-12.1`, `twrp-14`, `twrp-14.1`. README: `repo init -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git -b twrp-12.1`, product prefix `twrp` (`lunch twrp_juniper-…`), `mka recoveryimage` builds for a recovery-partition device (our case).
- Why: only maintained line alongside twrp-14 (omni's Android 10 tree is explicitly `twrp-10.0-deprecated`); TWRP 3.7.1_12 has header-v2 boot image support, liblp/super dynamic-partition handling, and the Qualcomm FBE/metadata decrypt path (`BOARD_USES_QCOM_FBE_DECRYPTION`, `qcom_decrypt_fbe`) that this device needs; builds on Ubuntu 22.04 with OpenJDK 11. Note README: FDE decrypt is not supported in this branch — irrelevant, juniper is FBE.
- Fallback 1: `platform_manifest_twrp_aosp` branch `twrp-11` (Android 11 base, product prefix `twrp`; README marks the branch WIP). Same device tree works; swap only if 12.1 toolchain/build fails.
- Fallback 2 (last resort): `platform_manifest_twrp_omni` branch `twrp-10.0-deprecated` (closest to stock SDK 29; product prefix `omni_`, lunch `omni_juniper-eng`; expects the older Android-10 toolchain — python2/JDK 8–9 era — more friction on 22.04; `qcom_decrypt` package names on the Android-10 tree are documented in the twrp-common README).
- Qualcomm decrypt helper tree: clone `https://github.com/CaptainThrowback/android_device_qcom_twrp-common` → `device/qcom/twrp-common` (branch matching the manifest) if the minimal manifest does not already carry the `qcom_decrypt` packages. Its README (authoritative): FBE devices set `BOARD_USES_QCOM_FBE_DECRYPTION := true`; add `PRODUCT_PACKAGES_ENG += qcom_decrypt qcom_decrypt_fbe` (Android-10 wording: only `qcom_decrypt` for FDE, both for FBE; newer trees use `PRODUCT_PACKAGES`); add `import /init.recovery.qcom_decrypt.rc` to `init.recovery.qcom.rc` (the build warns if the import is missing). The binary blobs it needs are already copied in `root/device/` and verified present on the phone (§0).

## 2. Device tree (`device/vsmart/juniper/`) and BoardConfig.mk

Files:
```
device/vsmart/juniper/
├── Android.mk                    # trivial: include $(call all-makefiles-under,$(LOCAL_PATH))
├── AndroidProducts.mk            # PRODUCT_MAKEFILES += twrp_juniper.mk; COMMON_LUNCH_CHOICES += twrp_juniper-eng
├── BoardConfig.mk
├── device.mk                     # PRODUCT_PACKAGES(_ENG) += qcom_decrypt qcom_decrypt_fbe; optional TARGET_RECOVERY_DEVICE_MODULES
├── twrp_juniper.mk               # inherit base.mk, core_64_bit.mk, vendor/twrp/config/common.mk, device.mk; PRODUCT_DEVICE := juniper; PRODUCT_NAME := twrp_juniper; BRAND/MANUFACTURER := vsmart; MODEL := Joy 4
├── prebuilt/
│   ├── Image.gz                  # = root/firmware/boot_kernel.bin (gzip, 11394799 B, sha256 d5c73d254f0236f2…)
│   ├── dtb/00.dtb … 08.dtb       # = refs/_dtb_split/* (9 blobs, exact order; index 7 = trinket!)
│   └── dtbo.img                  # = refs/_dtbo_trimmed.img (117968 B)
└── recovery/root/
    ├── init.recovery.qcom.rc
    └── system/etc/
        ├── twrp.flags            # TWRP partition table (authoritative for TWRP)
        └── recovery.fstab        # AOSP-format fallback + TARGET_RECOVERY_FSTAB
```
Optional recovery blobs if not installed by twrp-common: `recovery/root/system/bin/{qseecomd,android.hardware.keymaster@4.0-service-qti,android.hardware.gatekeeper@1.0-service-qti,vendor.qti.hardware.qseecom@1.0-service}` and `recovery/root/system/lib64/{libQSEEComAPI.so,libkeymasterdeviceutils.so,libkeymasterprovision.so,libkeymasterutils.so,libqtikeymaster4.so,vendor.qti.hardware.qseecom@1.0.so}` (pull the remaining libs read-only from `/vendor/lib64` with root if twrp-common doesn't bundle them).

`BoardConfig.mk` (all values measured, not copied from another board):
```make
DEVICE_PATH := device/vsmart/juniper
ALLOW_MISSING_DEPENDENCIES := true

# Arch — SM6125 trinket: 4x Cortex-A73 + 4x Cortex-A53, armv8-a
TARGET_ARCH := arm64
TARGET_ARCH_VARIANT := armv8-a
TARGET_CPU_ABI := arm64-v8a
TARGET_CPU_ABI2 :=
TARGET_CPU_VARIANT := cortex-a73
TARGET_2ND_ARCH := arm
TARGET_2ND_ARCH_VARIANT := armv8-a
TARGET_2ND_CPU_ABI := armeabi-v7a
TARGET_2ND_CPU_ABI2 := armeabi
TARGET_2ND_CPU_VARIANT := cortex-a73
TARGET_USES_64_BIT_BINDER := true

# Platform
TARGET_BOARD_PLATFORM := trinket
TARGET_BOOTLOADER_BOARD_NAME := trinket
BOARD_USES_QCOM_HARDWARE := true
TARGET_RECOVERY_QCOM_RTC_FIX := true
TARGET_OTA_ASSERT_DEVICE := juniper,juniper_rus,juniper_open

# A-only, separate recovery partition (sda11, 96 MiB): never set TARGET_NO_RECOVERY / BOARD_USES_RECOVERY_AS_BOOT / AB_OTA_UPDATER
AB_OTA_UPDATER := false
TARGET_NO_RECOVERY := false
BOARD_USES_RECOVERY_AS_BOOT := false

# Partition sizes (bytes)
BOARD_FLASH_BLOCK_SIZE := 131072
BOARD_BOOTIMAGE_PARTITION_SIZE := 67108864
BOARD_RECOVERYIMAGE_PARTITION_SIZE := 100663296
BOARD_DTBOIMG_PARTITION_SIZE := 25165824
BOARD_METADATAIMAGE_PARTITION_SIZE := 16777216
BOARD_CACHEIMAGE_PARTITION_SIZE := 536870912
BOARD_USERDATAIMAGE_PARTITION_SIZE := 57181810688
# Dynamic partitions: only needed for full-ROM/super builds; sizes from the A3 OTA op-list, re-check on A5
BOARD_SUPER_PARTITION_SIZE := 4831838208
BOARD_SUPER_PARTITION_GROUPS := qti_dynamic_partitions
BOARD_QTI_DYNAMIC_PARTITIONS_SIZE := 4827643904
BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST := system vendor product csc
BOARD_SYSTEMIMAGE_PARTITION_SIZE := 1912471552
BOARD_PRODUCTIMAGE_PARTITION_SIZE := 945577984
BOARD_VENDORIMAGE_PARTITION_SIZE := 620171264

# Filesystems
TARGET_USERIMAGES_USE_EXT4 := true
TARGET_USERIMAGES_USE_F2FS := true
BOARD_USERDATAIMAGE_FILE_SYSTEM_TYPE := f2fs
BOARD_CACHEIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_SYSTEMIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_PRODUCTIMAGE_FILE_SYSTEM_TYPE := ext4
TARGET_COPY_OUT_VENDOR := vendor
TARGET_COPY_OUT_PRODUCT := product
BOARD_BUILD_SYSTEM_ROOT_IMAGE := false
TARGET_USES_MKE2FS := true
BOARD_SUPPRESS_SECURE_ERASE := true

# Kernel: reuse the stock 4.14.117-perf+ gzip kernel from boot.img
TARGET_PREBUILT_KERNEL := $(DEVICE_PATH)/prebuilt/Image.gz
BOARD_KERNEL_IMAGE_NAME := Image.gz
BOARD_KERNEL_BASE := 0x00000000
BOARD_KERNEL_PAGESIZE := 4096
BOARD_KERNEL_OFFSET := 0x00008000
BOARD_RAMDISK_OFFSET := 0x01000000
BOARD_KERNEL_TAGS_OFFSET := 0x00000100
BOARD_DTB_OFFSET := 0x01f00000
BOARD_BOOTIMG_HEADER_VERSION := 2
BOARD_KERNEL_CMDLINE := console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 msm_rtb.filter=0x237 service_locator.enable=1 swiotlb=1 earlycon=msm_geni_serial,0x4a90000 loop.max_part=7 cgroup.memory=nokmem,nosocket buildvariant=user
BOARD_MKBOOTIMG_ARGS := --ramdisk_offset $(BOARD_RAMDISK_OFFSET) --tags_offset $(BOARD_KERNEL_TAGS_OFFSET) --dtb_offset $(BOARD_DTB_OFFSET) --header_version $(BOARD_BOOTIMG_HEADER_VERSION)
BOARD_INCLUDE_DTB_IN_BOOTIMG := true
BOARD_PREBUILT_DTBIMAGE_DIR := $(DEVICE_PATH)/prebuilt/dtb
BOARD_INCLUDE_RECOVERY_DTBO := true
BOARD_PREBUILT_DTBOIMAGE := $(DEVICE_PATH)/prebuilt/dtbo.img
BOARD_KERNEL_SEPARATED_DTBO := true
BOARD_RAMDISK_USE_LZ4 := false

# Recovery / TWRP
TARGET_RECOVERY_PIXEL_FORMAT := RGBX_8888
TARGET_RECOVERY_FSTAB := $(DEVICE_PATH)/recovery/root/system/etc/recovery.fstab
TARGET_RECOVERY_DEVICE_DIRS += $(DEVICE_PATH)
TW_THEME := portrait_hdpi
TW_DEVICE_VERSION := 1
TW_BRIGHTNESS_PATH := "/sys/class/backlight/panel0-backlight/brightness"
TW_MAX_BRIGHTNESS := 255
TW_DEFAULT_BRIGHTNESS := 200
TW_FRAMERATE := 60
TW_EXCLUDE_DEFAULT_USB_INIT := true
TW_USE_TOOLBOX := true
TW_EXCLUDE_APEX := true
TW_EXCLUDE_TWRPAPP := true
TW_INCLUDE_NTFS_3G := true
TW_EXTRA_LANGUAGES := true
TW_DEFAULT_LANGUAGE := en
TW_SCREEN_BLANK_ON_BOOT := true
RECOVERY_SDCARD_ON_DATA := true
# FBE + metadata encryption (stock: fileencryption=ice,wrappedkey)
TW_INCLUDE_CRYPTO := true
TW_INCLUDE_CRYPTO_FBE := true
TW_INCLUDE_FBE_METADATA_DECRYPT := true
BOARD_USES_QCOM_FBE_DECRYPTION := true
BOARD_USES_METADATA_PARTITION := true
```
Notes on the less-obvious flags:
- `BOARD_PREBUILT_DTBIMAGE_DIR` / `BOARD_INCLUDE_DTB_IN_BOOTIMG` are the documented AOSP-10 way to embed a DTB in boot/recovery: every `*.dtb` in the dir is concatenated (sorted). Our boot.img dtb region is 9 concatenated FDT blobs that must stay in exact order because ABL reports `dtb_idx=7`; hence `00.dtb…08.dtb` split verbatim from `refs/_dtb.bin` (blob 7 = `qcom,trinket`, 336057 B, `qcom,msm-id = 0x18a 0x10000`; blobs 0–6 are stock quirks: apq8016-sbc, apq8096-db820c, ipq8074-hk01, msm8916-mtp, lg bullhead, huawei angler, msm8996-mtp; blob 8 is 173 B). Do not "clean" them.
- `BOARD_INCLUDE_RECOVERY_DTBO := true` + 117968-byte `dtbo.img`: stock recovery embeds exactly the dtbo table (`recovery_dtbo_size=0x1ccd0`, `recovery_dtbo_offset=0x149d000`), not the padded 24 MiB partition image and not the AVBf footer.
- `BOARD_RAMDISK_USE_LZ4 := false`: kernel has `CONFIG_RD_GZIP=y` and no LZ4 ramdisk support; AOSP 12.1 defaults to lz4, so force gzip and verify the produced ramdisk starts with `1f 8b 08`.

`device/vsmart/juniper/recovery/root/init.recovery.qcom.rc`:
```
import /init.recovery.qcom_decrypt.rc

on init
    write /sys/class/backlight/panel0-backlight/brightness 200

on fs
    wait /dev/block/platform/soc/${ro.boot.bootdevice}
    symlink /dev/block/platform/soc/${ro.boot.bootdevice} /dev/block/bootdevice

on boot
    setprop sys.usb.controller 4e00000.dwc3
    setprop sys.usb.config adb
```
(`sys.usb.controller` is hard-set because `ro.boot.usbcontroller` is empty on this ABL cmdline; UDC is `/sys/class/udc/4e00000.dwc3`.)

`recovery/root/system/etc/twrp.flags` — A-only, no `slotselect`; logical entries mirror the validated trinket/laurel_sprout twrp-14.1 tree, which TWRP resolves against `super` via liblp even though `/dev/block/by-name/system` does not exist:
```
/boot          emmc  /dev/block/bootdevice/by-name/boot       flags=display="Boot";backup=1;flashimg=1
/recovery      emmc  /dev/block/bootdevice/by-name/recovery   flags=display="Recovery";backup=1;flashimg=1
/dtbo          emmc  /dev/block/bootdevice/by-name/dtbo       flags=display="Dtbo";backup=1;flashimg=1
/vbmeta        emmc  /dev/block/bootdevice/by-name/vbmeta     flags=display="VBMeta";backup=1;flashimg=1
/system        ext4  /dev/block/bootdevice/by-name/system     flags=display="System";backup=1;wipeingui;flashimg=1
/vendor        ext4  /dev/block/bootdevice/by-name/vendor     flags=display="Vendor";backup=1;wipeingui;flashimg=1
/product       ext4  /dev/block/bootdevice/by-name/product    flags=display="Product";backup=1;wipeingui;flashimg=1
/csc           ext4  /dev/block/bootdevice/by-name/csc        flags=display="CSC";backup=1;wipeingui;flashimg=1
/metadata      ext4  /dev/block/bootdevice/by-name/metadata   flags=wrappedkey;wipeingui
/data          f2fs  /dev/block/bootdevice/by-name/userdata   flags=fileencryption=ice;wrappedkey;display="Data"
/cache         ext4  /dev/block/bootdevice/by-name/cache      flags=display="Cache";backup=1;wipeingui
/persist       ext4  /dev/block/bootdevice/by-name/persist    flags=display="Persist";backup=1
/misc          emmc  /dev/block/bootdevice/by-name/misc
/modem         emmc  /dev/block/bootdevice/by-name/modem      flags=display="Modem";backup=1;flashimg=1
/bluetooth     emmc  /dev/block/bootdevice/by-name/bluetooth  flags=display="Bluetooth";backup=1;flashimg=1
/sdcard1       auto  /dev/block/mmcblk0p1                     flags=display="MicroSD";storage;wipeingui;removable
/usb-otg       auto  /dev/block/sdg1 /dev/block/sdg           flags=removable;storage;display="USB OTG"
```
Open items to confirm on-device: SD node (`mmcblk0p1` vs `mmcblk1p1`; controller `4784000.sdhci`, no card present when probed) and the OTG block letter (UFS uses sda–sdf → first USB disk should be sdg; confirm with `ls /dev/block/sd*` in TWRP). `recovery.fstab` (AOSP format for `TARGET_RECOVERY_FSTAB`) can be the stock recovery fstab adapted from `/vendor/etc/fstab.qcom` plus `/dev/block/by-name/userdata` line (TWRP reads `twrp.flags` first).

## 3. Kernel and boot-image reuse (header v2)

Stock `boot.img` (67,108,864 B, sha256 `0b8dd5aae0ae76c7…`) parsed header (`ANDROID!`, little-endian, v2 tail at 0x660):
| field | value |
|---|---|
| kernel_size / kernel_addr | 11394799 (0xaddeef) / 0x00008000 (gzip @0x1000) |
| ramdisk_size / ramdisk_addr | 809598 (0xc5a7e) / 0x01000000 (gzip newc cpio @0xadf000) |
| second_size / second_addr | 0 / 0x00f00000 |
| tags_addr / page_size / header_version | 0x00000100 / 4096 (0x1000) / 2 |
| os_version | 0x1400014c → 10.0.0, patch 2020-12 (header_size 0x67c) |
| recovery_dtbo_size / offset | 0 / 0 |
| dtb_size / dtb_addr | 512494 (0x7d1ee) / 0x01f00000 (file @0xba5000..0xc221ee) |
| cmdline | see §0; extra_cmdline empty; name empty |

Stock `recovery.img` (partition sda11) uses the identical kernel gzip (same 11394799 B) and the same cmdline; its ramdisk is 10213930 B; it adds `recovery_dtbo` = 117968 B (dtbo table) and the same 512494 B dtb region. Therefore the TWRP recovery image must be: stock kernel + TWRP ramdisk (gzip) + dtbo table + the 9-blob dtb region, header v2, base 0.

Bootloader selects DTB by index (`androidboot.dtb_idx=7`), and `LoadImageAndAuth` verifies recovery against vbmeta on a locked device; there is no kernel modification needed — reuse stock kernel as-is (touch/display/USB/storage drivers are built in; only audio/wlan are modules in `/vendor/lib/modules`).

Build-system route (see BoardConfig): TARGET_PREBUILT_KERNEL + BOARD_INCLUDE_DTB_IN_BOOTIMG/BOARD_PREBUILT_DTBIMAGE_DIR + BOARD_PREBUILT_DTBOIMAGE/BOARD_INCLUDE_RECOVERY_DTBO produce `out/target/product/juniper/recovery.img`. Because AOSP's Makefile may also inject `--os_version`/`--os_patch_level` from the Android 12.1 tree, always check the output header; if anything differs from stock recovery, do the deterministic manual repack from the TWRP-built ramdisk (in WSL, from the source root):

```sh
python3 system/tools/mkbootimg/mkbootimg.py \
  --kernel device/vsmart/juniper/prebuilt/Image.gz \
  --ramdisk out/target/product/juniper/ramdisk-recovery.img \
  --cmdline "console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 msm_rtb.filter=0x237 service_locator.enable=1 swiotlb=1 earlycon=msm_geni_serial,0x4a90000 loop.max_part=7 cgroup.memory=nokmem,nosocket buildvariant=user" \
  --base 0x00000000 --kernel_offset 0x00008000 --ramdisk_offset 0x01000000 \
  --second_offset 0x00f00000 --tags_offset 0x00000100 --pagesize 4096 \
  --header_version 2 --os_version 10.0.0 --os_patch_level 2020-12 \
  --dtb out/target/product/juniper/dtb.img --dtb_offset 0x01f00000 \
  --recovery_dtbo device/vsmart/juniper/prebuilt/dtbo.img \
  --output twrp-3.7.1_12-juniper.img
```
(`out/target/product/juniper/dtb.img` is the build's concat of `BOARD_PREBUILT_DTBIMAGE_DIR`; its sha256 must equal `refs/_dtb.bin`. If building the dtb.img target is awkward, `cat prebuilt/dtb/*.dtb > dtb.img` reproduces it.) The expected layout of the repacked image is: header @0x0, kernel @0x1000, ramdisk @0xadf000, recovery_dtbo immediately after page-aligned ramdisk, dtb after page-aligned recovery_dtbo; `mkbootimg.py` computes both offsets.

Offline verification gate (before any device test): parse the output header and assert kernel_size=11394799, kernel_addr=0x8000, ramdisk_addr=0x1000000, second_addr=0xf00000, tags_addr=0x100, pagesize=4096, header_version=2, os_version=0x1400014c, header_size=0x67c, recovery_dtbo_size=117968, dtb_size=512494, dtb_addr=0x1f00000; assert the dtb region sha256 == `refs/_dtb.bin` and the dtbo table sha256 == `refs/_dtbo_trimmed.img`; assert `ramdisk-recovery.img` starts `1f 8b 08` and `gzip -dc | cpio -t` lists `init`, `sbin/recovery`, `system/etc/twrp.flags`, `init.recovery.qcom.rc`, decrypt scripts; image size < 100663296.

## 4. Build steps in WSL Ubuntu 22.04

Current host state: Windows 11, i7-12700 (12C/20T), 31.7 GB RAM, **C: 36.2 GB free, E: 101.8 GB free**; WSL 3.0.5.0 installed, `VirtualMachinePlatform` + `Microsoft-Windows-Subsystem-Linux` enabled, `Ubuntu-22.04` downloaded but not registered, and `wsl --status` says WSL2 cannot start until the pending **Windows reboot** (main session owns that). Docker is not installed and is not needed.

1. After the reboot: `wsl --status`, `wsl -l -v`; finish `Ubuntu-22.04` registration (`wsl --install -d Ubuntu-22.04 --no-launch` if `wsl -l -v` is still empty, then `wsl -d Ubuntu-22.04` to create the user), `wsl --update`.
2. Disk: keep the distro and the source tree on E:. Either `wsl --shutdown; wsl --manage Ubuntu-22.04 --move E:\WSL\Ubuntu-22.04` (supported by WSL 2.4+/3.x; check `wsl --help`), or `wsl --export Ubuntu-22.04 E:\wsl\u.tar` → `wsl --unregister` → `wsl --import Ubuntu-22.04 E:\WSL\Ubuntu-22.04 E:\wsl\u.tar --version 2` (+ `/etc/wsl.conf [user] default=…`). Put sources under `~/twrp` (ext4, never `/mnt/c`). Memory: WSL2 defaults to 50 % RAM (≈16 GB) — enough, but cap parallelism (`mka -j12`) or set `memory=24GB` in `C:\Users\Ignat\.wslconfig`.
3. Packages (inside Ubuntu 22.04):
```sh
sudo dpkg --add-architecture i386 && sudo apt update
sudo apt install -y bc bison build-essential ccache curl flex g++-multilib gcc-multilib git git-lfs \
  gnupg gperf imagemagick lib32z1-dev libelf-dev libssl-dev libxml2 libxml2-utils lz4 lzop rsync \
  schedtool squashfs-tools xsltproc zip unzip zlib1g-dev python3 python-is-python3 openjdk-11-jdk \
  cpio file wget repo android-sdk-libsparse-utils dosfstools e2fsprogs
sudo update-alternatives --set java /usr/lib/jvm/java-11-openjdk-amd64/bin/java
```
(If `lib32z1-dev` is unavailable after adding i386, drop it; it is not needed for a recovery build. If a prebuilt tool complains about libncurses5, install `libncurses5`/`libtinfo5` from a matching source — jammy may need the focal .deb.)
4. Source sync:
```sh
mkdir -p ~/twrp && cd ~/twrp
git config --global user.name "Ignat" && git config --global user.email "ignat@localhost"
repo init --depth=1 -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git -b twrp-12.1
repo sync -c -j$(nproc) --force-sync --no-clone-bundle --no-tags
```
5. Device tree: copy `device/vsmart/juniper/` into `~/twrp/device/vsmart/juniper/` (materialized from §2; `prebuilt/Image.gz` = `root/firmware/boot_kernel.bin`, `prebuilt/dtb/` = `refs/_dtb_split/*`, `prebuilt/dtbo.img` = `refs/_dtbo_trimmed.img`). Clone twrp-common only if `qcom_decrypt` modules are not in the synced tree.
6. Build:
```sh
cd ~/twrp
export ALLOW_MISSING_DEPENDENCIES=true LC_ALL=C
export USE_CCACHE=1 CCACHE_DIR=$HOME/.ccache CCACHE_EXEC=/usr/bin/ccache   # optional; ccache -M 20G
source build/envsetup.sh
lunch            # pick the single twrp_juniper entry shown; on twrp-12.1 it carries the manifest's release suffix (reference tree: twrp_laurel_sprout-ap2a-eng), on twrp-11 it is twrp_juniper-eng
mka -j12 recoveryimage
```
Outputs: `out/target/product/juniper/recovery.img`, `ramdisk-recovery.img`, `dtb.img`. Run the §3 verification gate; if the header deviates, repack with the §3 `mkbootimg.py` command.
7. Estimates: source with `--depth=1` ≈ 20–35 GB, `out/` ≈ 15–25 GB, ccache up to 20 GB → 40–70 GB peak, fits E: 101.8 GB but not C: 36 GB (hence step 2). Time: `repo sync` 15–60 min (network-dependent), first build 20–45 min on 12 cores/32 GB, incremental rebuild 2–5 min. Fallback branch `twrp-11` is a drop-in (change `-b`, re-run `lunch`); `twrp-10.0-deprecated` needs python2/older JDK and product prefix `omni_`.

## 5. Testing / verification path (after unlock)

Locked state — nothing can be tested on hardware (static ABL evidence, `root/abl_dec/agent_fastboot_reach_findings.md`):
- fastboot gate (`sub_3B0A0`): `flash:` is denied when locked (`byte_6A985==0`) with "permission denied, auth needed."; `erase:`, `set_active`, `flashing get_unlock_ability` always denied; `flashing unlock` / `flashing lock` always denied and have no handler (unlock only via `vsm unlock` → RSA-signed VSM session → `sub_3AAC4` → `sub_22A08`, still unsolved).
- The 25-entry fastboot handler table contains no `boot` command (`download:` only buffers data; `continue` = normal AVB-verified boot) → `fastboot boot twrp.img` is not a testing route on this ABL either.
- So until the unlock exploit lands, the only verification is the offline gate in §3 (header/dtb/dtbo/ramdisk assertions).

Pre-unlock backups to take now (needs the temp root; currently the daemon is down): stream read-only dumps of `boot` (64 MiB, already have `root/firmware/boot.img`), `recovery` (96 MiB — only first 8 KiB + 10.2 MiB ramdisk pulled so far), `dtbo` (24 MiB, same as `refs/_dtbo.img` from OTA), `vbmeta`, `vbmeta_system`, `misc`, `persist`, `metadata`, `modemst1/2`, `fsg`, `fsc` into `refs/backup/` (base64/exec-out through `juniper_root`, as done for the recovery header). Unlock will wipe userdata (ABL `sub_3AAC4` → Reset_State + wipe), so also back up user data through Android.

After unlock (`ro.boot.flash.locked=0`, expected `verifiedbootstate=orange`):
1. `adb reboot bootloader`; `fastboot getvar unlocked` → `yes`; `fastboot oem device-info`.
2. Disable AVB verification/verity, because stock `vbmeta.img` (flags=0) carries descriptors for `recovery`, `boot`, `dtbo`, `vbmeta_system` chain and `vendor` — an unsigned TWRP recovery and any later modified boot/dtbo would otherwise fail `LoadImageAndAuth`:
   `fastboot --disable-verity --disable-verification flash vbmeta refs/_vbmeta.img`
   `fastboot --disable-verity --disable-verification flash vbmeta_system refs/_vbmeta_system.img`
   (or flash a vbmeta made with `avbtool make_vbmeta_image --flags 3`; unlocked libavb tolerates the signature mismatch, the flags bits are what init/fs_mgr read).
3. `fastboot flash recovery twrp-3.7.1_12-juniper.img` (96 MiB partition; image ≈ 25–45 MB).
4. Boot recovery: `fastboot reboot recovery` (ABL's `reboot-recovery` handler writes the misc BCB and reboots), or hardware key combo / `adb reboot recovery`.
5. On-device checklist (capture `adb shell cat /tmp/recovery.log` and `dmesg`): TWRP splash renders correctly at 1080x2340 (`TW_THEME=portrait_hdpi`, `RGBX_8888` colors); touch works (`synaptics_tcm_touch`/`touchpanel-input`; if dead, add the other node to `TW_INPUT_BLACKLIST`); brightness slider drives `panel0-backlight`; USB adb enumerates via UDC `4e00000.dwc3`; MTP; mount `/system /vendor /product /csc` from super (liblp), `/metadata`, `/cache`, `/persist`; decrypt `/data` with the lock PIN (FBE + metadata wrapped key through qseecomd/keymaster64/gatekeeper); backup boot/recovery/dtbo/metadata to SD/OTG and `adb pull`; flash a test ZIP; sideload a ZIP; reboot to system and confirm Android still boots; confirm SD card (`/sdcard1`) and USB OTG (`/usb-otg`) mount with real media inserted.
6. Rollback if TWRP misbehaves: `fastboot flash recovery <stock recovery dump>` and reflash stock `vbmeta`/`vbmeta_system` (flags=0). Do **not** run `fastboot flashing lock` while any custom image is installed. Keep the stock boot.img untouched (TWRP lives only in `recovery`).

## 6. Open questions / risks

1. **Unlock is not solved yet.** TWRP build/offline verification can be completed now, but flashing/booting TWRP depends on the VSM-auth bypass or the fastboot heap-overflow work (agents D/E/F pending). No locked-state flash/boot path exists in ABL.
2. **FBE decrypt may fail in recovery.** Requires TZ/keymaster64 TA + qseecomd + RPMB working under the recovery boot; ABL burns the TZ sw-fuse milestone during normal boot (`TA cmd 0x204`) while fastboot starts with a clean fuse — if keymaster behaves differently on a recovery boot, TWRP will show "Unable to decrypt" and `/data` stays unreadable. Do not wipe/format `/data` until decrypt is verified; test flashing via SD/OTG/sideload first. Fallback: format data (loses data) or keep using stock.
3. **DTB index fragility.** `dtb_idx=7` of 9 concatenated blobs; any reordering/dropping (e.g. build system globbing/sorting differently, or including only the trinket dtb) breaks boot. Names `00.dtb…08.dtb` fix the sort; assert the rebuilt dtb region byte-identical to `refs/_dtb.bin` (sha256 `1fd9acf560d9fcee…`).
4. **recovery_dtbo trimming / header fields.** AOSP 12.1 may inject its own `--os_version`/`--os_patch_level` (12.x instead of stock 10.0.0/2020-12) or expect a full dtbo.img; ABL may compare boot/recovery os_patch_level against rollback state. Prefer the manual `mkbootimg.py` repack (§3) and verify the header equals stock recovery field-for-field.
5. **Ramdisk compression.** Kernel lacks LZ4 ramdisk support; a default-lz4 AOSP 12.1 ramdisk would fail to unpack silently at boot. Gate on gzip magic.
6. **AVB / OTA side effects.** Disabling verity/verification changes verified-boot state (orange) and may break OTA updates and Play Integrity; flashing TWRP over `recovery` invalidates the `recovery` descriptor — harmless only with disabled vbmeta. Keep stock vbmeta/vbmeta_system/recovery dumps to restore.
7. **twrp-12.1 vs Android 10 vendor.** The recovery userspace is Android 12.1 while vendor is Q (VNDK 29); the qcom_decrypt/qseecomd/keymaster stack and HIDL vintf manifest may need tweaks (the reference twrp-14.1 tree for the same SoC ships a `manifest.xml` + `vintf/manifest/*.xml` and `task_profiles.json` in `recovery/root/system/etc/`; copy that pattern if services refuse to start). Fallback branches listed in §1.
8. **twrp-common dependency.** `qcom_decrypt` / `qcom_decrypt_fbe` packages and the `init.recovery.qcom_decrypt.rc` import must exist in the tree (check after sync; clone CaptainThrowback's tree into `device/qcom/twrp-common` if absent). Missing libs beyond `root/device/` (e.g. `libkeymaster_messages`, `libsoftkeymasterdevice`) may need pulling from `/vendor/lib64` read-only.
9. **Display/touch/input assumptions.** `TARGET_RECOVERY_PIXEL_FORMAT := RGBX_8888`, `TW_THEME := portrait_hdpi`, brightness max 255 and path `panel0-backlight` are taken from the stock recovery init and the trinket reference tree; pixel format/rotation may need one iteration. Two input nodes exist (`touchpanel-input`, `synaptics_tcm_touch`) — TWRP may pick the wrong one; `getevent`/`TW_INPUT_BLACKLIST` fix.
10. **Removable media paths.** SD node could not be probed (no card inserted; controller `4784000.sdhci`); OTG expected at sdg after UFS sda–sdf but unverified. The `twrp.flags` lines for `/sdcard1` and `/usb-otg` are guesses to confirm on hardware.
11. **Super layout A5 vs A3.** Dynamic partition sizes in §0/§2 come from the A3 OTA op-list (the `update.zip` in `root/firmware` is V441A_OPN_U_A3_201022 per its metadata); this phone runs V441E_RUS_U_A5_201208. Only relevant for full-ROM builds; TWRP reads the real metadata from `super` at runtime. `lpdump` on the live device fails ("Cannot get lpdump service") even as root, so verify logical sizes from within TWRP or via a root raw read of super metadata.
12. **Build-environment risks.** WSL2 is not active until the host reboots; C: has only 36 GB free, so the distro must be moved to E: first; Ubuntu 22.04 packages for an Android 12.1 tree may need one or two iterations (`libncurses5`, 32-bit libs, JDK 11). `twrp-10.0-deprecated` would additionally need python2/older JDK.
13. **Root daemon state.** At 01:10–01:15 the `juniper_root` su client worked (all root reads above); at ~01:20 it returned `vsmart root daemon unavailable: Connection refused` while plain `adb shell` still worked. Not restarted from this fork (read-only rule). Re-run `/data/local/tmp/juniper_root` from the main session before taking the §5 backups or any further root action.
