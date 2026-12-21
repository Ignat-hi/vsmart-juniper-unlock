# R3-107 — `device_tree_crdroid16/` v2 (crDroid 16 / Android 16 device tree + vendor skeleton for juniper)

Agent R3-107 (fresh replacement for R3-85). Host-only (phone stuck, no adb), no commit/push.
Tree authored on disk from minute one: `device_tree_crdroid16/`. Verifier:
`device_tree_crdroid16/verify_tree.py` -> **89 checks, 89 PASS, 0 FAIL** (full output:
`agents_out/r3_107_verify_output.txt`).

## 0. What exists on disk

```
device_tree_crdroid16/
├── verify_tree.py                                  (89-check static verifier)
├── device/vsmart/juniper/
│   ├── AndroidProducts.mk                          crdroid_juniper.mk + lineage_juniper.mk + lunch choices
│   ├── crdroid_juniper.mk                          PRODUCT_NAME crdroid_juniper, DEVICE juniper, vsmart / Joy 4
│   ├── lineage_juniper.mk                          compatibility lunch target (inherits crdroid_juniper.mk)
│   ├── BoardConfig.mk                              full board config (see §1)
│   ├── device.mk                                   juniper specifics (CSC drop, RUS props, dynamic partitions, vendor mk)
│   ├── device-common.mk                            SM6125 common, de-Xiaomified, Option-B aware
│   ├── vendor.prop                                 145 props ported from stock /vendor/build.prop
│   ├── system.prop                                 21 props ported from stock /system/build.prop
│   ├── product.prop                                ro.vendor.qti.va_odm.support=1
│   ├── config.fs                                   TARGET_FS_CONFIG_GEN (R1 sm6125-common base + juniper TODO header)
│   ├── proprietary-files.txt                       = R3-96 fixed list, 3329 entries, sha256 493eeea614d8351c..
│   ├── extract-files.py / setup-makefiles.py       from R3-96 (extract-utils, validated)
│   ├── camera/{Android.bp,camera.cpp}              camera.qcom 32-bit shim (from LOS 23.2 sm6125-common)
│   ├── rootdir/Android.bp                          prebuilt_etc fstab.qcom + init.juniper.rc (vendor)
│   ├── rootdir/etc/fstab.qcom                      A16 first-stage syntax (see §2)
│   ├── rootdir/etc/init.juniper.rc                 NFC SKU log hook only; stock vendor rc stays blobs
│   ├── sepolicy/{README.md,private/,product/}      Option B: prebuilt stock vendor policy; no rules authored
│   ├── overlay/README.md                           pending overlay list (no invented values)
│   └── prebuilts/README.md + prebuilts/kernel/     where Image.gz / dtbo.img / dtb/ go, sync manifest, gaps
└── vendor/vsmart/juniper/
    ├── Android.bp                                  R3-96 generated (1.76 MB, soong_namespace + blob modules)
    ├── Android.mk / BoardConfigVendor.mk           R3-96 generated
    └── juniper-vendor.mk                           R3-96 generated (149 KB, PRODUCT_COPY_FILES/soong)
```

## 1. Key decisions (and premise corrections)

1. **Arch**: task said "TARGET_ARCH_VARIANT cortex-a53". Corrected: `TARGET_ARCH_VARIANT := armv8-a`
   and `TARGET_CPU_VARIANT := cortex-a73` (matches BOTH `device_tree_juniper/BoardConfig.mk` and
   LOS 23.2 `sm6125-common BoardConfigCommon.mk`; SM6125 = 4x A73 + 4x A53, A73 is the big cluster
   target and `cortex-a53` is not a valid `TARGET_ARCH_VARIANT`).
2. **Single tree** (no sm6125-common fork), per R3-88 TL;DR: all common parts are inline in
   `device-common.mk`; `crdroid_juniper.mk` inherits `device.mk` -> `device-common.mk` ->
   `vendor/vsmart/juniper/juniper-vendor.mk`.
3. **Vendor side = Option B (R3-06)**: stock Android 10 vendor blobs + stock prebuilt vendor
   sepolicy. `TARGET_USES_PREBUILT_VENDOR_SEPOLICY := true`; `SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS`
   -> `sepolicy/private`; `PRODUCT_PRIVATE_SEPOLICY_DIRS` -> `sepolicy/product`; NO
   `BOARD_VENDOR_SEPOLICY_DIRS`. No active sepolicy rules were authored (README lists what is
   certain vs pending an avc denial).
4. **VINTF**: the validated blob list already ships stock `vendor/etc/vintf/manifest.xml` +
   `compatibility_matrix.xml` (target-level 4; A16 treats level>=5 matrices as optional — R3-80 §2).
   To avoid duplicate `/vendor/etc/vintf` targets we do NOT set `DEVICE_MANIFEST_FILE` /
   `DEVICE_MATRIX_FILE`. This is a deviation from R3-88 P0-06 (which assumed fresh manifest.xml);
   with Option B the stock vendor manifest is kept verbatim, which is self-consistent.
5. **Vendor HAL twin avoidance**: `device-common.mk` lists only system-side pieces the stock vendor
   lacks (camera AIDL provider + shim, AIDL light/vibrator/health/thermal/power, wifi AIDL stack,
   telephony-ext...). All LOS packages that would collide with stock vendor files (audio@7.0-impl,
   audio policy XMLs, 38 permission XMLs, ipacm, drm clearkey, display/memtrack, QTI USB rc) are
   explicitly NOT added — documented in a comment block in `device-common.mk`.
6. **AVB off**: `BOARD_AVB_ENABLE := false` (stock vbmeta is testkey-signed; we re-sign outside).
   The stock `avb=`/`avb_keys=` flags are dropped from fstab.
7. **Kernel is PREBUILT**: `TARGET_PREBUILT_KERNEL := $(DEVICE_PATH)/prebuilts/kernel/Image.gz`,
   `BOARD_PREBUILT_DTBIMAGE_DIR := .../prebuilts/kernel/dtb`, `BOARD_PREBUILT_DTBOIMAGE := .../dtbo.img`.
   Kernel base/offsets/header_version and the **322-char cmdline are byte-identical to
   `device_tree_juniper/BoardConfig.mk`** and the cmdline is a verbatim substring of the live
   `/proc/cmdline` dump (verifier checks length 322 + equality).
8. **Dynamic partitions** (A-only): super 4,831,838,208; group qti_dynamic_partitions max
   4,827,643,904; list **system vendor product** (csc dropped — invalid partition name in modern
   build/make); sizes 1,836,347,392 / 945,614,848 / 620,224,512 cross-checked against stock
   `super_lp_metadata.txt`. `PRODUCT_USE_DYNAMIC_PARTITIONS := true`,
   `PRODUCT_BUILD_SUPER_PARTITION := true` in device.mk. `AB_OTA_UPDATER := false`, no
   PRODUCT_VIRTUAL_AB_OTA.
9. **VNDK**: `BOARD_VNDK_VERSION` left unset (commented with R3-91 note) — LOS 23.2 reference
   trees do not set it; Android 16 deprecates VNDK.
10. **Product naming**: `crdroid_juniper.mk` (`PRODUCT_NAME := crdroid_juniper`) + a thin
    `lineage_juniper.mk` (`PRODUCT_NAME := lineage_juniper`) because every crDroid 15 reference
    tree cloned here still uses `lineage_<device>`. Inherits `vendor/lineage/config/common_full_phone.mk`
    (crDroid 15 reference path) — if crDroid 16 moved to `vendor/crdroid/config`, change one line.
11. **CSC / RUS (R3-50)**: csc dropped from fstab/super/blobs; RUS identity via
    `PRODUCT_SYSTEM_PROPERTIES` (`ro.product.name=juniper_rus`, `ro.product.locale=ru-RU`,
    `ro.csc.carrier=RUS`, `persist.sys.timezone=Europe/Moscow`, `ro.nfc.port=I2C`);
    `ro.product.property_source_order` deliberately NOT set (A16 rejects `csc`).
12. **ODM NFC**: stock `vendor/odm/...` files (manifest_nfc.xml, sku_nfc permissions, csc build.props)
    are in the blob list; SKU gating stays with the stock `init.nfc.sec.rc` blob. No
    `android.hardware.nfc@1.2-service` (NXP ginkgo service) added.

## 2. fstab.qcom (rootdir/etc/fstab.qcom)

Adapted from stock: logical `system`/`product`/`vendor` (`wait,logical,first_stage_mount`, no
avb flags); `/metadata` `wait,check,formattable,wrappedkey,first_stage_mount`;
`/data` f2fs `latemount,wait,check,formattable,fileencryption=ice,wrappedkey,reservedsize=128M,quota,checkpoint=fs`
(no `metadata_encryption=`, no `keydirectory=` — R3-64); stock cache/misc/modem/dsp/persist/bluetooth,
both sdcard paths, usbotg, zram; **no csc line**.

## 3. Verifier output (summary)

`python device_tree_crdroid16/verify_tree.py` -> exit 0:
`=== 89 checks, 89 PASS, 0 FAIL ===` (full log `agents_out/r3_107_verify_output.txt`).
Checks include: proprietary-files.txt sha256 == R3-96 fixed list and 3329 entries; vendor generated
files present + namespace/imports; product mk inherit chain; RUS props; cmdline == stock 322-char
and == TWRP tree; kernel base/offsets match TWRP; super/partition sizes vs super_lp_metadata;
Option-B sepolicy flags; fstab tokens; no active xiaomi/ginkgo/willow references.

## 4. Gaps / open items

- **BOARD_VNDK_VERSION** pending R3-91 (stock vendor is VNDK 29).
- **R3-103 kernel** still IN PROGRESS; prebuilts/kernel is empty (R3-79 Image.gz sha256
  `aaaa56b165e054d65d54542ae1bdcde328bc8975d628f6f64927018222a08cb4` documented in prebuilts/README.md).
- **vendor/etc/wifi/WCNSS_qcom_cfg.ini** (juniper stock 13,502 B) not yet in proprietary-files.txt;
  re-run extract-utils and add (also confirm vendor/etc/wifi/*).
- **Camera**: drops of stock HIDL provider@2.4 blobs and the crDroid-16 camera AIDL cherry-pick
  (hardware/lineage/interfaces camera/aidl missing on crDroid 16.0 per R3-80).
- **USB**: still stock USB 1.0 HIDL blob; switching to QTI AIDL USB requires pruning stock rc blobs.
- **Overlays**: none authored (power_profile, autobrightness, light capabilities, powerhint.json,
  Aperture overlay) — listed in overlay/README.md.
- **VINTF**: stock vendor manifest kept (target-level 4) instead of a fresh target-level-7 manifest
  (R3-88 P0-06 divergence, justified in §1.4). If the stock manifest proves incompatible on device,
  the fallback is to comment out `vendor/etc/vintf/manifest.xml` from the blob list and author a
  target-level-7 manifest from the stock entries.
- No blob extraction run (no stock images on host; `proprietary-files.txt` + generated vendor files
  are staged from R3-96).
- Nothing was built: no crDroid 16 source tree on this host.
