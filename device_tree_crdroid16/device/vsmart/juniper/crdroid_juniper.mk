#
# Copyright (C) 2026 The crDroid Project
#
# SPDX-License-Identifier: Apache-2.0
#
# Vsmart Joy 4 (juniper) — SM6125 / trinket — crDroid 16 (Android 16 / LineageOS 23.2 base)
#

# Inherit from those products. Most specific first.
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base_telephony.mk)

# Inherit some common Lineage/crDroid stuff.
# NOTE: crDroid 15/16 trees still ship their common phone config under
# vendor/lineage/config/ (see the crdroidandroid 15.0 ginkgo reference clone).
$(call inherit-product, vendor/lineage/config/common_full_phone.mk)

# Inherit from juniper device
$(call inherit-product, device/vsmart/juniper/device.mk)

PRODUCT_NAME := crdroid_juniper
PRODUCT_DEVICE := juniper
PRODUCT_MANUFACTURER := vsmart
PRODUCT_BRAND := vsmart
PRODUCT_MODEL := Joy 4

PRODUCT_GMS_CLIENTID_BASE := android-vsmart

# Stock RUS buyer build (V441E_RUS_U_A5_201208 / QKQ1.200603.001).
# crDroid has no CSC / buyer-code support; the RUS identity is baked in here
# and in the converted properties in device.mk (R3-50 §5.3).
BUILD_FINGERPRINT := vsmart/juniper_rus/juniper:10/QKQ1.200603.001/V441E_RUS_U_A5_201208:user/release-keys

# Stock properties that must be overridden for the RUS + NFC SKU (see device.mk).
TARGET_PRODUCT_PROP += $(LOCAL_DIR)/product.prop
