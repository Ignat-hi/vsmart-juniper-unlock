#
# Copyright (C) 2026 The crDroid Project
#
# SPDX-License-Identifier: Apache-2.0
#
# Compatibility lunch target (lineage_juniper) — same tree, same device.
# Several crDroid 15/16 build scripts look for lineage_<device>.mk
# (the crdroidandroid ginkgo 15.0 tree still uses lineage_ginkgo.mk).
#

$(call inherit-product, device/vsmart/juniper/crdroid_juniper.mk)

PRODUCT_NAME := lineage_juniper
