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

# libion.so: DT_NEEDED of the vendor decrypt blobs (libQSEEComAPI.so, libsecureui.so,
# libkeymasterdeviceutils.so). Without it qseecomd fails to link ("library libion.so not
# found") and exits at once, so listeners never register, keymaster@4.0 never starts and
# TWRP's vold blocks forever in AServiceManager_waitForService(keystore2) on the splash.
# Soong installs the recovery variant as a separate prebuilt module `libion.recovery`
# (recovery/root/system/lib64/libion.so); plain `libion` only installs the /system variant,
# and nothing in the recovery link graph pulls libion.recovery in, so it must be named here.
PRODUCT_PACKAGES += \
    libion \
    libion.recovery

# Soong namespaces
PRODUCT_SOONG_NAMESPACES += \
    $(LOCAL_PATH)
