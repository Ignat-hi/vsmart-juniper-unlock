#
# Copyright (C) 2026 The crDroid Project
#
# SPDX-License-Identifier: Apache-2.0
#
# BoardConfig for Vsmart Joy 4 (juniper), Qualcomm SM6125 (trinket)
# Source of truth for every measured value: device_tree_extracted/ (live stock
# dumps) and device_tree_juniper/BoardConfig.mk (TWRP 12.1 tree, 54/54 verified).
#
# Design: single device tree (no sm6125-common fork — juniper differs from ginkgo
# in partitions, touch, fingerprint, NFC, sensors, audio, power, kernel; R3-88).
# Vendor side = stock Android 10 vendor blobs + stock prebuilt vendor sepolicy
# (R3-06 Option B).
#

DEVICE_PATH := device/vsmart/juniper

# ---------------------------------------------------------------------------
# Architecture — SM6125 trinket: 4x Cortex-A73 + 4x Cortex-A53, armv8-a
# ---------------------------------------------------------------------------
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

# ---------------------------------------------------------------------------
# Platform / bootloader
# ---------------------------------------------------------------------------
TARGET_BOARD_PLATFORM := trinket
TARGET_BOOTLOADER_BOARD_NAME := trinket
TARGET_NO_BOOTLOADER := true
BOARD_USES_QCOM_HARDWARE := true
TARGET_OTA_ASSERT_DEVICE := juniper,juniper_rus,juniper_open

# ---------------------------------------------------------------------------
# A/B — juniper is A-only (no slot_suffix in stock cmdline, no slot vars)
# ---------------------------------------------------------------------------
AB_OTA_UPDATER := false
TARGET_NO_RECOVERY := false
BOARD_USES_RECOVERY_AS_BOOT := false
BOARD_BUILD_SYSTEM_ROOT_IMAGE := false

# ---------------------------------------------------------------------------
# Kernel — PREBUILT (R3-79 / R3-103 combined v2: ginkgo-q-oss 4.14.117 + touch
# + sec_nfc + MODULE_SIG_FORCE off). Place the artifacts in prebuilts/kernel/
# (see prebuilts/README.md). There is NO in-tree kernel build here.
# ---------------------------------------------------------------------------
TARGET_PREBUILT_KERNEL := $(DEVICE_PATH)/prebuilts/kernel/Image.gz
BOARD_KERNEL_IMAGE_NAME := Image.gz
BOARD_KERNEL_BASE := 0x00000000
BOARD_KERNEL_PAGESIZE := 4096
BOARD_KERNEL_OFFSET := 0x00008000
BOARD_RAMDISK_OFFSET := 0x01000000
BOARD_KERNEL_TAGS_OFFSET := 0x00000100
BOARD_DTB_OFFSET := 0x01f00000
BOARD_BOOTIMG_HEADER_VERSION := 2

# Stock 322-char boot cmdline, verbatim from the boot.img / device_tree_juniper.
# The bootloader already supplies androidboot.* (nfc=true, buyercode=RUS,
# boot_devices=soc/4804000.ufshc, verifiedbootstate, ...) — do NOT add them here.
BOARD_KERNEL_CMDLINE := console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 msm_rtb.filter=0x237 service_locator.enable=1 swiotlb=1 earlycon=msm_geni_serial,0x4a90000 loop.max_part=7 cgroup.memory=nokmem,nosocket buildvariant=user
BOARD_MKBOOTIMG_ARGS := --ramdisk_offset $(BOARD_RAMDISK_OFFSET) --tags_offset $(BOARD_KERNEL_TAGS_OFFSET) --dtb_offset $(BOARD_DTB_OFFSET) --header_version $(BOARD_BOOTIMG_HEADER_VERSION)

BOARD_INCLUDE_DTB_IN_BOOTIMG := true
BOARD_PREBUILT_DTBIMAGE_DIR := $(DEVICE_PATH)/prebuilts/kernel/dtb
BOARD_INCLUDE_RECOVERY_DTBO := true
BOARD_PREBUILT_DTBOIMAGE := $(DEVICE_PATH)/prebuilts/kernel/dtbo.img
BOARD_KERNEL_SEPARATED_DTBO := true
BOARD_RAMDISK_USE_LZ4 := false

# ---------------------------------------------------------------------------
# Partitions — sizes in bytes from device_tree_extracted/partitions/
# (super_lp_metadata.txt, by_name_sizes.txt)
# ---------------------------------------------------------------------------
BOARD_FLASH_BLOCK_SIZE := 131072
BOARD_BOOTIMAGE_PARTITION_SIZE := 67108864
BOARD_RECOVERYIMAGE_PARTITION_SIZE := 100663296
BOARD_DTBOIMG_PARTITION_SIZE := 25165824
BOARD_METADATAIMAGE_PARTITION_SIZE := 16777216
BOARD_CACHEIMAGE_PARTITION_SIZE := 536870912
BOARD_USERDATAIMAGE_PARTITION_SIZE := 57181810688

# Dynamic partitions (super, A-only). Stock super has system/product/vendor/csc;
# csc (367,349,760 B) is DROPPED — it is not a valid dynamic-partition name in
# modern build/make (config.mk rejects it) and nothing in crDroid reads it (R3-50).
#   system  1836347392
#   product  945614848
#   vendor   620224512
#   sum     3402586752 <= group max 4827643904 <= super 4831838208
BOARD_SUPER_PARTITION_SIZE := 4831838208
BOARD_SUPER_PARTITION_GROUPS := qti_dynamic_partitions
BOARD_QTI_DYNAMIC_PARTITIONS_SIZE := 4827643904
BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST := system vendor product
BOARD_SYSTEMIMAGE_PARTITION_SIZE := 1836347392
BOARD_PRODUCTIMAGE_PARTITION_SIZE := 945614848
BOARD_VENDORIMAGE_PARTITION_SIZE := 620224512

# ---------------------------------------------------------------------------
# Filesystems
# ---------------------------------------------------------------------------
TARGET_USERIMAGES_USE_EXT4 := true
TARGET_USERIMAGES_USE_F2FS := true
BOARD_USERDATAIMAGE_FILE_SYSTEM_TYPE := f2fs
BOARD_CACHEIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_SYSTEMIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_PRODUCTIMAGE_FILE_SYSTEM_TYPE := ext4
TARGET_COPY_OUT_VENDOR := vendor
TARGET_COPY_OUT_PRODUCT := product
TARGET_USES_MKE2FS := true

# /metadata exists on the device (sda16, 16 MiB) and is mounted first-stage with
# wrappedkey in the stock fstab (it holds the FBE wrapped-key metadata).
BOARD_USES_METADATA_PARTITION := true

# ---------------------------------------------------------------------------
# VNDK
# Stock vendor was built for VNDK 29 (vendor/etc/selinux/plat_sepolicy_vers.txt
# = 29.0). Android 16 deprecates VNDK and the LOS 23.2 reference trees do NOT
# set BOARD_VNDK_VERSION. Whether the stock vendor blobs need VNDK-29 libs from
# the system side is being analysed in R3-91 — left unset until that lands.
# ---------------------------------------------------------------------------
# BOARD_VNDK_VERSION := 29

# ---------------------------------------------------------------------------
# SELinux — R3-06 Option B: vendor image kept as stock (prebuilt vendor CIL,
# compiled on-device by A16 init against mapping/29.0.cil). Never add
# BOARD_VENDOR_SEPOLICY_DIRS unless the vendor image is rebuilt from source.
# New rules may only go into system_ext_private / product dirs.
# ---------------------------------------------------------------------------
TARGET_USES_PREBUILT_VENDOR_SEPOLICY := true
SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS += $(DEVICE_PATH)/sepolicy/private
PRODUCT_PRIVATE_SEPOLICY_DIRS += $(DEVICE_PATH)/sepolicy/product

# ---------------------------------------------------------------------------
# AVB — disabled. Stock top-level vbmeta is signed with the public testkey and we
# re-sign/flash vbmeta outside the build (unlocked bootloader workflow).
# ---------------------------------------------------------------------------
BOARD_AVB_ENABLE := false

# ---------------------------------------------------------------------------
# HIDL / VINTF
# The stock vendor image already ships its own device manifest + compatibility
# matrix (vendor/etc/vintf/{manifest.xml,compatibility_matrix.xml}, target-level 4)
# as part of the validated blob list — R3-06 Option B keeps that vendor side
# byte-faithful for now. Do NOT add DEVICE_MANIFEST_FILE / DEVICE_MATRIX_FILE
# here: the build would collide with the stock files at /vendor/etc/vintf/.
# R3-109 §C: this is NOT an A16-clean final state. A16 ships no FCM level-4
# matrix (only 5,6,7,8,202404,202504,202604), libvintf checkDeprecation()
# errors "Cannot find framework matrix at FCM version 4", and the stock device
# matrix <vendor-ndk>29 is rejected by the A16 framework (30..34, R3-91 F2).
# Replace with a target-level 7 device manifest (LOS 23.2 sm6125-common
# convention, R3-88 P0-06) before the first full build — see
# agents_out/r3_109_tree_gaps.md §C.
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# Audio
# ---------------------------------------------------------------------------
BOARD_USES_ALSA_AUDIO := true
BOARD_SUPPORTS_SOUND_TRIGGER := true
AUDIO_FEATURE_ENABLED_EXTENDED_COMPRESS_FORMAT := true
AUDIO_FEATURE_ENABLED_EXTN_FORMATS := true
AUDIO_FEATURE_ENABLED_HDMI_SPK := true
AUDIO_FEATURE_ENABLED_PROXY_DEVICE := true

# ---------------------------------------------------------------------------
# Filesystem config (AIDs / caps) — generated by setup-makefiles from config.fs
# ---------------------------------------------------------------------------
TARGET_FS_CONFIG_GEN := $(DEVICE_PATH)/config.fs

# ---------------------------------------------------------------------------
# RIL / Telephony
# ---------------------------------------------------------------------------
ENABLE_VENDOR_RIL_SERVICE := true

# ---------------------------------------------------------------------------
# Recovery — custom TWRP 12.1 (device_tree_juniper) is what we flash; the
# crDroid-built recovery is not used on device. Fstab below is shared.
# ---------------------------------------------------------------------------
TARGET_RECOVERY_PIXEL_FORMAT := RGBX_8888
TARGET_RECOVERY_FSTAB := $(DEVICE_PATH)/rootdir/etc/fstab.qcom

# ---------------------------------------------------------------------------
# WiFi / Bluetooth (QCA WCN3990 via qcwcn, same family as sm6125-common)
# ---------------------------------------------------------------------------
BOARD_WLAN_DEVICE := qcwcn
BOARD_HOSTAPD_DRIVER := NL80211
BOARD_HOSTAPD_PRIVATE_LIB := lib_driver_cmd_$(BOARD_WLAN_DEVICE)
BOARD_WPA_SUPPLICANT_DRIVER := NL80211
BOARD_WPA_SUPPLICANT_PRIVATE_LIB := lib_driver_cmd_$(BOARD_WLAN_DEVICE)
WIFI_DRIVER_DEFAULT := qca_cld3
WIFI_DRIVER_STATE_CTRL_PARAM := "/dev/wlan"
WIFI_DRIVER_STATE_OFF := "OFF"
WIFI_DRIVER_STATE_ON := "ON"
WIFI_HIDL_FEATURE_AWARE := true
WIFI_HIDL_FEATURE_DUAL_INTERFACE := true
WIFI_HIDL_UNIFIED_SUPPLICANT_SERVICE_RC_ENTRY := true
WPA_SUPPLICANT_VERSION := VER_0_8_X

# ---------------------------------------------------------------------------
# Inherit from the proprietary version (generated by R3-96; header-only today)
# ---------------------------------------------------------------------------
include vendor/vsmart/juniper/BoardConfigVendor.mk
