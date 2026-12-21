#
# TWRP BoardConfig for Vsmart Joy 4 (juniper)
# SoC: Qualcomm SM6125 (trinket), 4x Cortex-A73 + 4x Cortex-A53, armv8-a
# Platform: Android 10 (Q), A-only, dynamic partitions, UFS, FBE + metadata encryption
#
# Values are measured from the device dump (device_tree_extracted/) and the
# local A5 OTA (root/firmware/google_ota_673c346d.zip); see README_BUILD.md
# for the list of corrections against refs/twrp_build_plan.md.
#

DEVICE_PATH := device/vsmart/juniper

# TWRP 12.1 minimal-manifest build hardening (same idioms as the ginkgo twrp-12.1 tree)
ALLOW_MISSING_DEPENDENCIES := true
SOONG_ALLOW_MISSING_DEPENDENCIES := true
BUILD_BROKEN_DUP_RULES := true
BUILD_BROKEN_ELF_PREBUILT_PRODUCT_COPY_FILES := true
BUILD_BROKEN_MISSING_REQUIRED_MODULES := true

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

# A-only, separate recovery partition (sda11, 96 MiB): never set
# TARGET_NO_RECOVERY / BOARD_USES_RECOVERY_AS_BOOT / AB_OTA_UPDATER
AB_OTA_UPDATER := false
TARGET_NO_RECOVERY := false
BOARD_USES_RECOVERY_AS_BOOT := false

# TWRP build version properties (override the Android 12.1 tree defaults so
# prepdecrypt / keymaster do not trip over version or anti-rollback mismatches)
PLATFORM_SECURITY_PATCH := 2099-12-31
VENDOR_SECURITY_PATCH := 2099-12-31
PLATFORM_VERSION := 16.1.0
PLATFORM_VERSION_LAST_STABLE := $(PLATFORM_VERSION)

# Partition sizes (bytes) — from device_tree_extracted/partitions/by_name_sizes.txt
BOARD_FLASH_BLOCK_SIZE := 131072
BOARD_BOOTIMAGE_PARTITION_SIZE := 67108864
BOARD_RECOVERYIMAGE_PARTITION_SIZE := 100663296
BOARD_DTBOIMG_PARTITION_SIZE := 25165824
BOARD_METADATAIMAGE_PARTITION_SIZE := 16777216
BOARD_CACHEIMAGE_PARTITION_SIZE := 536870912
BOARD_USERDATAIMAGE_PARTITION_SIZE := 57181810688

# Dynamic partitions (super, A-only)
# Sizes from the phone's own super metadata (super_lp_metadata.txt) and the A5
# OTA (google_ota_673c346d.zip!dynamic_partitions_op_list). NOTE: the plan's
# §2 numbers were from the older A3 OTA (update.zip); see README_BUILD.md.
#   system  1836347392
#   product  945614848
#   vendor   620224512
#   csc      367349760
#   sum     3769536512 <= group max 4827643904 <= super 4831838208
BOARD_SUPER_PARTITION_SIZE := 4831838208
BOARD_SUPER_PARTITION_GROUPS := qti_dynamic_partitions
BOARD_QTI_DYNAMIC_PARTITIONS_SIZE := 4827643904
BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST := system vendor product csc
BOARD_SYSTEMIMAGE_PARTITION_SIZE := 1836347392
BOARD_PRODUCTIMAGE_PARTITION_SIZE := 945614848
BOARD_VENDORIMAGE_PARTITION_SIZE := 620224512
BOARD_CSCIMAGE_PARTITION_SIZE := 367349760

# Filesystems
TARGET_USERIMAGES_USE_EXT4 := true
TARGET_USERIMAGES_USE_F2FS := true
BOARD_USERDATAIMAGE_FILE_SYSTEM_TYPE := f2fs
BOARD_CACHEIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_SYSTEMIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_PRODUCTIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_CSCIMAGE_FILE_SYSTEM_TYPE := ext4
TARGET_COPY_OUT_VENDOR := vendor
TARGET_COPY_OUT_PRODUCT := product
BOARD_BUILD_SYSTEM_ROOT_IMAGE := false
TARGET_USES_MKE2FS := true
BOARD_SUPPRESS_SECURE_ERASE := true

# Kernel: reuse the stock 4.14.117-perf+ gzip kernel from boot.img verbatim
# (prebuilt/Image.gz = root/firmware/boot_kernel.bin)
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
# NOTE: TW_EXCLUDE_TWRPAPP is intentionally not set -- TWRP 12.1 never reads it
# (me.twrp.twrpapp.apk and privapp-permissions-twrpapp.xml are unconditional
# TWRP_REQUIRED_MODULES in bootable/recovery/Android.mk:502-503), so it was a
# no-op (R3-30 audit).
TW_INCLUDE_NTFS_3G := true
TW_EXTRA_LANGUAGES := true
TW_DEFAULT_LANGUAGE := en
TW_SCREEN_BLANK_ON_BOOT := true
# Battery: the recovery ramdisk ships only the health@2.1 HAL (no startable
# health@2.0 service), so TWRP's GetBatteryInfo() logged "Could not find
# 'android.hardware.health@2.0::IHealth/default'" once per second (59x in the
# R3-30 cold-boot dmesg) and showed a fake battery level. With this flag
# (bootable/recovery/Android.mk:390-391 -> twrp.cpp:426-456) TWRP reads
# /sys/class/power_supply/battery/capacity and /status directly; the qpnp-smb5
# battery psy exposes both
# (device_tree_extracted/hardware/sysfs_graphics_backlight_leds_power.txt:78).
TW_USE_LEGACY_BATTERY_SERVICES := true
RECOVERY_SDCARD_ON_DATA := true
# FBE + metadata encryption (stock: fileencryption=ice,wrappedkey)
TW_INCLUDE_CRYPTO := true
TW_INCLUDE_CRYPTO_FBE := true
TW_INCLUDE_FBE_METADATA_DECRYPT := true
BOARD_USES_QCOM_FBE_DECRYPTION := true
BOARD_USES_METADATA_PARTITION := true
