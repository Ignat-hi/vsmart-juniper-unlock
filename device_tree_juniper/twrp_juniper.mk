#
# Copyright (C) 2026 Vsmart Joy 4 (juniper) TWRP device tree
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
# http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#

# Release name
PRODUCT_RELEASE_NAME := juniper

# Inherit from common AOSP config
$(call inherit-product, $(SRC_TARGET_DIR)/product/base.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)

# Inherit from our custom TWRP product configuration
$(call inherit-product, vendor/twrp/config/common.mk)

PRODUCT_DEVICE := juniper
PRODUCT_NAME := twrp_juniper
PRODUCT_BRAND := vsmart
PRODUCT_MODEL := Joy 4
PRODUCT_MANUFACTURER := vsmart

# Inherit from hardware-specific part of the product configuration
$(call inherit-product, device/vsmart/juniper/device.mk)
