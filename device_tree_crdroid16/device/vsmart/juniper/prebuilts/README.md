# juniper prebuilts — what goes where

`BoardConfig.mk` builds the boot image from a **prebuilt** kernel (no in-tree
kernel build; see `TARGET_PREBUILT_KERNEL`, `BOARD_PREBUILT_DTBIMAGE_DIR`,
`BOARD_PREBUILT_DTBOIMAGE`).

```
prebuilts/kernel/
├── Image.gz        <- combined v2 kernel (R3-79 / R3-103)
├── dtbo.img        <- stock dtbo (device_tree_extracted / stock OTA; 24 MiB part / 49152 sectors)
└── dtb/            <- the 14 stock DTB files (one per .dtb, extracted from stock DTBO/boot)
```

## 1. Kernel — Image.gz

- Source: `agents_out/_r3_103/` (combined v2 = ginkgo-q-oss 4.14.117 `@82e7d595` +
  R3-53 touch + R3-71 NFC `sec_nfc` + R3-79 MODULE_SIG_FORCE off + R3-55 header
  repair) — **R3-103 is still IN PROGRESS**; the last finished artifact is R3-79:
  - Image.gz 11,032,578 B
    sha256 `aaaa56b165e054d65d54542ae1bdcde328bc8975d628f6f64927018222a08cb4`
  - kernelrelease `4.14.117-perf+`, 10 `.ko`, 14 `.dtb`
    (see `agents_out/r3_79_combined_kernel_build.md`).
- When R3-103 finishes, take its Image.gz + dtb/ and record the sha256 in
  `prebuilts/kernel/SHA256SUMS`.
- The module `.ko` files (10) must be placed in the matching vendor module path
  (or in `vendor/vsmart/juniper/proprietary/vendor/lib/modules/` + `modules.load`)
  before booting — that wiring is a TODO (R3-106 stock-modules audit owns the
  stock module list).

## 2. dtbo.img

- Stock `dtbo` partition (by-name `dtbo`, 49152 sectors = 25,165,824 B,
  `BOARD_DTBOIMG_PARTITION_SIZE`). Contains the camera/eeprom/actuator/flash
  DT nodes (`qcom,camera@0..4`, `qcom,eeprom@0,2,3,4`, `qcom,actuator@0`,
  `qcom,camera-flash@0` — R3-80 §1). Use the stock image verbatim
  (`refs/_dtbo_trimmed.img` / stock OTA `dtbo.img`).

## 3. dtb/

- `BOARD_PREBUILT_DTBIMAGE_DIR` — the 14 stock DTBs (same 14 sha256 that R3-79
  verified identical to R3-61). Extract from stock boot.img/dtbo.img or copy
  from the kernel build's `arch/arm64/boot/dts/qcom/`.

## 4. Vendor blobs

`extract-files.py` / `setup-makefiles.py` (in the device dir) expect the stock
images in `../../../vendor/vsmart/juniper/` layout or `--kang`/`--path`:
stock `/root/stock/vendor.img` (sha1 dc0e5ddc08569cfc50d6c6a20f2af4bcb6e12f7a,
size 620,224,512) from `google_ota_673c346d.zip` (Vsmart Joy 4 A5 OTA).
`proprietary-files.txt` (3329 entries, validated by R3-96) already has the
generated `vendor/vsmart/juniper/{Android.bp,Android.mk,BoardConfigVendor.mk,juniper-vendor.mk}`
staged in this tree.

## 5. Local manifest snippet (sync)

```xml
<manifest>
  <!-- device tree: this tree (device/vsmart/juniper), vendor: generated above -->
  <project path="device/vsmart/juniper" name="android_device_vsmart_juniper" remote="local" revision="crdroid-16" />
  <project path="vendor/vsmart/juniper" name="android_vendor_vsmart_juniper" remote="local" revision="crdroid-16" />
</manifest>
```

- Place the two dirs from this tree as `device/vsmart/juniper` and
  `vendor/vsmart/juniper` inside a crDroid 16 source tree (manifest branch
  `crdroid-16.0` / Android 16; the fork of LineageOS 23.2).
- Requires `hardware/lineage/interfaces` camera AIDL (LOS 23.2; missing on
  crDroid 16.0 per R3-80) — cherry-pick or vendor locally.
- `vendor/lineage/config/common_full_phone.mk` is inherited by
  `crdroid_juniper.mk` (crDroid 15 reference clone uses that path).

## 6. Status / gaps (see agents_out/r3_107_device_tree_v2.md for the full list)

- Kernel is prebuilt: no kernel build integration (`TARGET_KERNEL_SOURCE` unset).
- `BOARD_VNDK_VERSION` pending R3-91.
- `vendor/etc/wifi/WCNSS_qcom_cfg.ini` (juniper stock, 13,502 B) is NOT yet in
  `proprietary-files.txt` — add via extract-utils before the first Wi-Fi boot.
- Camera: drop stock HIDL provider@2.4 blobs once the AIDL provider works.
- Vendor blobs are not extracted yet (no stock images on this host; phone stuck).
