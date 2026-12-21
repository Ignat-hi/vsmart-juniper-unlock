# juniper prebuilts — what goes where

`BoardConfig.mk` builds the boot image from a **prebuilt** kernel (no in-tree kernel
build: `TARGET_PREBUILT_KERNEL` + `TARGET_KERNEL_SOURCE` unset selects the
LineageOS 23.2 `kernel.mk` prebuilt branch; see `agents_out/r3_109_tree_gaps.md` §B).

```
prebuilts/kernel/            (binary payloads are NOT committed — stage them locally)
├── Image.gz        <- R3-103 combined v2 kernel (4.14.117-perf+)
├── dtbo.img        <- stock DTBO table (trimmed: no AVB footer)
└── dtb/            <- 9 stock juniper DTBs, 00.dtb .. 08.dtb (from stock boot.img)
```

Stage / verify with `prebuilts/stage_prebuilts.sh` (`--check` only verifies).
Exact source paths, sizes and sha256: **`prebuilts/PREBUILTS.md`**.

## 1. Kernel — Image.gz  (source: `agents_out/_r3_103/Image.gz`)

- 11,035,191 B, sha256 `94e9d8dfaed9b9f8d6729048a55bae77c44c25ced33db33d8e068e6ee21f69da`
- gzip of a 30,843,392 B ARM64 `Image` (`MZ` header); `kernelrelease` = `4.14.117-perf+`.
- R3-103 = ginkgo-q-oss 4.14.117 `@82e7d595` + R3-53 touch + R3-71 NFC (`sec_nfc`)
  + R3-79 `MODULE_SIG_FORCE` off + R3-55 stock-ABI header repair
  (`agents_out/_r3_103/evidence.txt`, `sha256sums.txt`).
- **Superseded:** R3-79 `Image.gz` (11,032,578 B, sha256 `aaaa56b1…`) — do NOT use.
- **Do NOT use `device_tree_juniper/prebuilt/Image.gz`** — that is the stock boot
  kernel (`boot_kernel.bin`, 11,394,799 B, sha256 `d5c73d25…`), not the crDroid kernel.
- Kernel modules (`.ko`): R3-103 staged none in `agents_out/_r3_103/`; module wiring
  (stock 10 `.ko` vs in-tree qcacld etc.) is tracked by R3-106 — not in this directory.
- `TARGET_KERNEL_VERSION`/`BOARD_KERNEL_VERSION` are empty on purpose: LineageOS
  `kernel.mk` only evaluates them in the full-kernel-build branch (prebuilt branch hits
  the `ifneq ($(TARGET_PREBUILT_KERNEL),)` path first).

## 2. dtbo.img  (source: `device_tree_juniper/prebuilt/dtbo.img`)

- 117,968 B, sha256 `79b1fa6a6b89c9d962a331894612312fedc73d71130e4489997fbac28a8b4498`
  (= `refs/_dtbo_trimmed.img`; DTBO table magic `0xd7b7ab1e`, 1 entry, header
  `total_size` 117,968).
- Equals the first 117,968 B of the stock `dtbo` partition (`refs/_dtbo.img`,
  25,165,824 B = `BOARD_DTBOIMG_PARTITION_SIZE`): the stock partition is this table
  followed by an AVB0 vbmeta footer at offset 118,784 and zero padding.
  `BOARD_AVB_ENABLE := false` in this tree, so the footer is not needed — the trimmed
  table is the right image for `BOARD_PREBUILT_DTBOIMAGE`.
- Carries the camera/eeprom/actuator/flash DT nodes (`qcom,camera@0..4`,
  `qcom,eeprom@0,2,3,4`, `qcom,actuator@0`, `qcom,camera-flash@0` — R3-80 §1).
- Used two ways by AOSP 16 build/make: copied to `$(PRODUCT_OUT)/dtbo.img` and
  passed to `mkbootimg --recovery_dtbo` (`BOARD_INCLUDE_RECOVERY_DTBO := true`).
- `BOARD_KERNEL_SEPARATED_DTBO := true` is inert in the prebuilt-kernel path of
  LineageOS 23.2 `kernel.mk` (the dtbo source rules only exist in the
  `FULL_KERNEL_BUILD` block); it is harmless and documents intent.

## 3. dtb/  (source: `device_tree_juniper/prebuilt/dtb/`)

- **9 stock juniper DTBs** from the stock boot image dtb section (concatenated =
  512,494 B, sha256 `1fd9acf560d9fcee2ec79fdd9f7c747b92d473e8a9fe65afffe61cb3d3eeacc8`,
  = `refs/_dtb.bin` = `refs/_dtb_split/` = `agents_out/_keycheck/boot_dtb.bin`).
  All 9 are FDT (`0xd00dfeed`); per-file sha256 in `PREBUILTS.md`.
- AOSP 16 `board_config.mk`: `BOARD_PREBUILT_DTBIMAGE_DIR` requires
  `BOARD_INCLUDE_DTB_IN_BOOTIMG := true` (both set) and the Makefile **concatenates
  the sorted `*.dtb`** into `$(PRODUCT_OUT)/dtb.img` for `mkbootimg --dtb`. The
  00..08 names are what fixes the order.
- **NOT the 14 DTBs built by R3-103** (`agents_out/_r3_103/r3_103_dtbs.sha256`):
  those are generic kernel `dts` files — 7 trinket reference boards
  (`trinket-idp/qrd/rumi/...`) + 7 unrelated SoCs (`apq8016`, `msm8996`, …). They are
  not juniper's board DTBs (juniper's 07.dtb is 336,057 B, stock only).
- `BOARD_PREBUILT_DTBIMAGE_DIR := $(DEVICE_PATH)/prebuilts/kernel/dtb`.
- DTBO table (section 2) and boot dtb (this section) are different data: the boot dtb
  is the kernel's appended DTB section, the dtbo table is the overlay partition.

## 4. Vendor blobs (unchanged, R3-96)

`extract-files.py` / `setup-makefiles.py` expect `tools/extract-utils` in an AOSP tree
(LineageOS 23.2 @ 44e3b073). `proprietary-files.txt` (3329 active entries, validated
by R3-96, sha256 == `agents_out/_r3_96/proprietary-files.fixed.txt`) has the generated
`vendor/vsmart/juniper/{Android.bp,Android.mk,BoardConfigVendor.mk,juniper-vendor.mk}`
staged in this tree. Stock `vendor.img` (620,224,512 B, sha256
`b4f113877d8bd5c2c0d5732f85514afea9e9758ed669872fc5b134be159314ca`).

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

## 6. Status / gaps (full list: `agents_out/r3_109_tree_gaps.md`)

- Kernel prebuilt wiring verified against AOSP 16 `board_config.mk` + LOS 23.2
  `kernel.mk` (R3-109 §B). Binaries are staged locally by `stage_prebuilts.sh`,
  not committed.
- `BOARD_VNDK_VERSION` pending R3-91.
- WLAN: stock `WCNSS_qcom_cfg.ini` **is** in `proprietary-files.txt` (line 3333,
  `;SYMLINK=vendor/firmware/wlan/qca_cld/WCNSS_qcom_cfg.ini`); the earlier
  "not in list" note was wrong (R3-109 §A). Device `Android.bp` supplies the
  persist MAC symlink `firmware_wlan_mac.bin_symlink`.
- WLAN blocker (R3-109 §A.4): the blob list still carries the stock HIDL wifi stack
  (`hostapd`, `wpa_supplicant`, `hostapd_cli`, `wpa_cli`, `libwifi-hal-ctrl`,
  `libwifi-hal-qcom`, `hostapd.android.rc`, wifi HIDL libs/service) whose generated
  vendor modules collide by module name with the AIDL source modules that
  `device-common.mk` requests (AOSP 16 `base_rules.mk` duplicate-module error).
  Must be moved to a drop block and the vendor makefiles regenerated with
  extract-utils (see report).
- Camera: drop stock HIDL provider@2.4 blobs once the AIDL provider works.
- Vendor blobs are not extracted yet (no stock images in the build tree; phone stuck).
