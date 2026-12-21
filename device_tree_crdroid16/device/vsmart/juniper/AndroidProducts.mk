#
# Copyright (C) 2026 The crDroid Project
#
# SPDX-License-Identifier: Apache-2.0
#

PRODUCT_MAKEFILES := \
    $(LOCAL_DIR)/crdroid_juniper.mk \
    $(LOCAL_DIR)/lineage_juniper.mk

COMMON_LUNCH_CHOICES := \
    crdroid_juniper-user \
    crdroid_juniper-userdebug \
    crdroid_juniper-eng \
    lineage_juniper-user \
    lineage_juniper-userdebug \
    lineage_juniper-eng
