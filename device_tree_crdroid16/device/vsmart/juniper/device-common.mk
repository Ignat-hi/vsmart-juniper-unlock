#
# Copyright (C) 2026 The crDroid Project
#
# SPDX-License-Identifier: Apache-2.0
#
# SM6125 (trinket) common product config for juniper — patterned on
# LineageOS 23.2 android_device_xiaomi_sm6125-common/common.mk (reference clone
# agents_out/_r3_78/clones/los_sm6125-common_23.2), with every Xiaomi-only item
# removed (R3-88 P0-05).
#
# ARCHITECTURE NOTE (R3-06 Option B): the vendor image is rebuilt from the stock
# Android 10 vendor blobs (vendor/vsmart/juniper/proprietary) and keeps the stock
# prebuilt vendor sepolicy + stock VINTF manifest. The stock vendor therefore
# already ships its HIDL HAL services, audio policy/mixer XMLs, media codecs,
# permissions XMLs and public.libraries.txt. Anything that would install to the
# SAME /vendor path is intentionally NOT listed here (duplicate PRODUCT_COPY_FILES
# targets are build errors).
#

# Audio — support libs used by the 32-bit stock QTI audio HAL (stock vendor blob
# android.hardware.audio@2.0-service + audio.primary.trinket.so).
PRODUCT_PACKAGES += \
    liba2dpoffload \
    libaudio-resampler \
    libqcompostprocbundle \
    libqcomvisualizer \
    libqcomvoiceprocessing \
    libvolumelistener

# Bluetooth
PRODUCT_PACKAGES += \
    libldacBT_enc \
    libldacBT_abr

# Camera (R3-80 rank 1) — Lineage AIDL provider wrapper + 32-bit shim that
# dlopen()s the stock 32-bit /vendor/lib/hw/camera.trinket.so (QCamera2/mm-camera2,
# 5 juniper sensors). The stock HIDL provider@2.4-service blob is superseded by
# the AIDL service (remove it from proprietary-files.txt when the dual-provider
# clash is confirmed on device — R3-80 §3).
# PREREQ: hardware/lineage/interfaces camera/aidl (LOS 23.2; missing on crDroid
# 16.0 branch per R3-80 — cherry-pick or vendor locally as device/vsmart/juniper/camera).
PRODUCT_PACKAGES += \
    android.hardware.camera.provider-service_32.lineage \
    camera.qcom

# Charger
PRODUCT_PACKAGES += \
    libsuspend

# Health (AIDL health HAL — Android 16 requires AIDL; stock vendor only has HIDL 2.0)
PRODUCT_PACKAGES += \
    android.hardware.health-service.qti \
    android.hardware.health-service.qti_recovery

# Kernel
PRODUCT_ENABLE_UFFD_GC := true
PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS := false

# Lights (AIDL — Android 16 LightsService; R3-88 P1-02). Needs juniper light config
# (panel0-backlight max 255, RGB tri-LED red/green/blue) in the lineage light HAL.
PRODUCT_PACKAGES += \
    android.hardware.light-service.lineage

# Lineage Health
PRODUCT_PACKAGES += \
    vendor.lineage.health-service.default

# Power (libperfmgr) + perf client. NOTE: juniper needs a powerhint.json converted
# from stock /vendor/etc/powerhint.xml (still a blob) — R3-88 P2-01 (TODO).
PRODUCT_PACKAGES += \
    android.hardware.power-service.lineage-libperfmgr \
    libqti-perfd-client

# Sensors: stock vendor ships android.hardware.sensors@1.0-service + HMI
# sensors.ssc.so / sensors.rp.so and 38 JSON configs as blobs (route A, R3-88
# P1-01). Do NOT add the Xiaomi multihal (android.hardware.sensors-service.xiaomi-multihal).

# Telephony
PRODUCT_PACKAGES += \
    ims-ext-common \
    ims_ext_common.xml \
    qti-telephony-hidl-wrapper \
    qti_telephony_hidl_wrapper.xml \
    qti-telephony-utils \
    qti_telephony_utils.xml \
    telephony-ext

PRODUCT_BOOT_JARS += \
    telephony-ext

# Thermal (AIDL; stock vendor has HIDL thermal@1.0-service blob)
PRODUCT_PACKAGES += \
    android.hardware.thermal-service.qti

# Vibrator (AIDL qti vibrator service — R3-88 P1-03; juniper node
# qcom,qpnp-vibrator-ldo -> /sys/class/leds/vibrator). The stock HIDL
# vibrator@1.0-service blob stays unused on A16.
PRODUCT_PACKAGES += \
    vendor.qti.hardware.vibrator.service

# WiFi (AIDL wpa_supplicant/hostapd + wifi-service — R3-14 §4.1; same package list as
# LineageOS 23.2 sm6125-common common.mk L271-279).
# The stock vendor wifi configs are already in proprietary-files.txt (active):
#   vendor/etc/wifi/WCNSS_qcom_cfg.ini;SYMLINK=vendor/firmware/wlan/qca_cld/WCNSS_qcom_cfg.ini
#   vendor/etc/wifi/grippower.info;SYMLINK=vendor/firmware/wlan/qca_cld/grippower.info
#   wpa_supplicant.conf / wpa_supplicant_overlay.conf / p2p_supplicant_overlay.conf
# and are installed by juniper-vendor.mk (the two ;SYMLINK= entries become the generated
# modules vendor_firmware_wlan_qca_cld_{WCNSS_qcom_cfg_ini,grippower_info}, already in
# juniper-vendor.mk PRODUCT_PACKAGES).
PRODUCT_PACKAGES += \
    android.hardware.wifi-service \
    hostapd \
    libwifi-hal-ctrl \
    libwifi-hal-qcom \
    wpa_supplicant \
    wpa_supplicant.conf

# Only the persist MAC symlink is device-side (target outside /vendor cannot be written
# as ;SYMLINK=): defined in device/vsmart/juniper/Android.bp. Do NOT add
# firmware_WCNSS_qcom_cfg.ini_symlink here — that name is undefined and the same
# installed_location is already provided by vendor_firmware_wlan_qca_cld_WCNSS_qcom_cfg_ini.
PRODUCT_PACKAGES += \
    firmware_wlan_mac.bin_symlink

# Mount points for the stock vendor fstab entries
PRODUCT_PACKAGES += \
    vendor_bt_firmware_mountpoint \
    vendor_dsp_mountpoint \
    vendor_firmware_mnt_mountpoint

# QCOM common definitions (hardware/qcom-caf/common)
$(call inherit-product, hardware/qcom-caf/common/common.mk)

# Speed Profiles
PRODUCT_SYSTEM_SERVER_COMPILER_FILTER := speed-profile

# Soong namespaces
PRODUCT_SOONG_NAMESPACES += \
    hardware/google/interfaces \
    hardware/google/pixel \
    hardware/lineage/interfaces/power-libperfmgr \
    hardware/qcom-caf/common/libqti-perfd-client

# Explicitly NOT included (stock vendor blobs already provide them; adding the LOS
# system-side twin would collide on /vendor or run two HALs for one interface):
#   - android.hardware.audio@7.0-impl / .audio.service / audio.primary.trinket  (stock HIDL 5.0 audio)
#   - android.hardware.graphics.composer@2.4-service, memtrack, display.allocator, gralloc/hwcomposer
#   - android.hardware.drm-service.clearkey (stock drm@1.2 clearkey/widevine blobs)
#   - ipacm / IPACM_cfg.xml (stock vendor ipacm blob + rc)
#   - android.hardware.usb@1.3-service.dual_role_usb / usb.gadget-service.qti /
#     init.qcom.usb.rc / usb_compositions.conf (stock USB 1.0 HIDL blob + init.qcom.usb.rc;
#     switching to the QTI AIDL USB stack requires pruning the stock rc blobs first — R3-88 P1-06)
#   - android.frameworks.sensorservice@1.0 + sensors multihal (Xiaomi only)
#   - android.hardware.biometrics.fingerprint-service.xiaomi (Xiaomi only; juniper uses the
#     stock ChipOne HIDL fingerprint@2.1 + vendor.fpsensor.hardware.fpsensorhidlsvc@2.0 blob)
#   - FM2 / ir-service (juniper has no FM node / no IR)
#   - frameworks/native/data/etc/*.xml -> /vendor/etc/permissions/* (all 38 already in stock blobs)
#   - frameworks/av audio policy XMLs -> /vendor/etc/* (stock vendor has its own juniper set)
#   - LOS overlay / overlay-lineage from sm6125-common (Xiaomi-specific; juniper overlays TODO)
