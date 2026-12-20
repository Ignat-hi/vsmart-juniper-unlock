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

# Shipping API level (stock ro.product.first_api_level=29)
PRODUCT_SHIPPING_API_LEVEL := 29

# Dynamic partitions (super: system/vendor/product/csc), A-only
# (do NOT set PRODUCT_RETROFIT_DYNAMIC_PARTITIONS: this device is not retrofit)
PRODUCT_USE_DYNAMIC_PARTITIONS := true

# Qualcomm FBE / metadata decryption scripts and rc (device/qcom/twrp-common)
PRODUCT_PACKAGES_ENG += \
    qcom_decrypt \
    qcom_decrypt_fbe

# Soong namespaces
PRODUCT_SOONG_NAMESPACES += \
    $(LOCAL_PATH)
