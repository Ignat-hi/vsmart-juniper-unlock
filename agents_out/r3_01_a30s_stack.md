# R3-01 — HyperRamzey's Galaxy A30s custom-ROM stack: anatomy and transfer verdict

Scope (per coordinator): anatomy of HyperRamzey's A30s crDroid 16 stack — repo/branch inventory,
device-tree wiring (mk files, flags, prebuilt layout, system_ext/product staging), vendor-blob
approach, KernelSU prebuilt wiring, boot/recovery specifics — plus an actionable template list for
Vsmart Joy 4 `juniper` (Qualcomm SM6125/trinket, Android 10 stock, Treble/VNDK 29, A-only, dynamic
partitions, Linux 4.14.117). KernelSU 4.14 hook internals (R3-21) and generic kernel toolchain
(R3-22) are only touched at the "what is in the stack" level.

Method / evidence base:
- Local read-only clone `refs/device_samsung_a30s` (untouched; branch `crdroid-16`, shallow 1 commit:
  `884e786a0b371acbe4eaee779b139fd909436265 2026-12-10 18:47:33 +0300 a30s: stop inheriting non_ab_device.mk; drop dead filters; doc fixes`).
- Fresh shallow clones under `agents_out/_r3_a30s/` (gitignored):
  `device_samsung_exynos7885-common` (`bumblebee`), `vendor_samsung_a30s` (`crdroid-16`),
  `vendor_samsung_exynos7885-common` (`bumblebee`), `Eureka-Kernel-R24U` (`rom-crdroid16`).
- GitHub API via `gh` for branches/compares/raw files; kernel repo checkout failed on Windows only
  because of `drivers/gpu/drm/nouveau/nvkm/subdev/i2c/aux.c` (reserved filename) — the object store
  is complete and was read with `git ls-tree` / `git show` / `git grep`.
- No phone access, no commits/pushes.

---

## 0. Stack inventory (repos, branches, heads, roles)

| Repo (HyperRamzey/…) | Branch in a30s crDroid 16 build | Head commit | Date | Role / notes |
|---|---|---|---|---|
| `device_samsung_a30s` | `crdroid-16` | `884e786a0b371acbe4eaee779b139fd909436265` | 2026-12-10 18:47 +0300 | a30s device tree, non-fork. Other branches: `ota` (`405af567…`, OTA JSONs, currently `{"response": []}`), `publish-snapshot-20261022` (`e6a2221e…`, Oct-22 snapshot). |
| `device_samsung_exynos7885-common` | **`crdroid-16`** (build content), not `bumblebee` | `fafa012dc05bbe7d8048bc405f755d6e5a661e13` | 2026-12-10 | Fork of `Roynas-Android-Playground/android_device_samsung_exynos7885-common`. Task named `bumblebee` = `703f8559d7fd2aa209d6ef2fbed8f657585bd421` (2026-10-22). `compare/bumblebee...crdroid-16` = **diverged, ahead 58, behind 2**; `crdroid-16` holds pieces the a30s tree depends on (`sepolicy-testing/shell.te`, recovery adb-key `BOARD_RECOVERY_IMAGE_PREPARE`, recovery USB rc, `sysui_stune.*`). Third branch `rom-crdroid16` = `b123ec7a…` (2026-10-18), 48 ahead / 2 behind bumblebee. |
| `vendor_samsung_a30s` | `crdroid-16` | `e43a18c86c6640420012655ff174e53d3e78542b` | 2026-12-04 07:27 +0300 | a30s proprietary blobs; 65 files, 81 MB `proprietary/`; 24-commit history; latest = `camera: checkpoint the camera-lane blob, patch helpers and IDA databases`. |
| `vendor_samsung_exynos7885-common` | `rom-crdroid16` (newest) / `bumblebee` | `15e9eee410…` (2026-11-30) vs `5243f55efa396043ebb6106137c5a8a42b6448c8` (2025-11-30) | — | Fork of Royna's vendor repo; 108 blobs, 118 MB. `bumblebee...rom-crdroid16` = ahead 5, behind 0 (CASS/VaultKeeper prebuilts from stock CWH1, RIL SEH log-flood fix, camera ABI doc, PRODUCT_PACKAGES split). |
| `Eureka-Kernel-R24U` | `rom-crdroid16` | `f3423eae368b91f601dc08b1caf2d99f0530823f` | 2026-12-10 18:55 +0300 | Linux 4.4.302-p6 + KernelSU/SUSFS, crDroid 16 line. `R24U` = `1459a339…`; `rom-crdroid16` is **295 ahead / 1 behind `R24U`**. Other branches: `R24U-asv`, `R24U-final`, `R24U-graft`, `R24U-guard`, `R24U-new`, `R24U-sources`, `R24U-v11`, `crdroid-port-4.9`. `Eureka-Kernel-Export`, `Export2`, `R24U-Safe` are snapshots of a rejected CIP114 experiment. |
| `android_bootable_recovery` | `17.0` | `497e86a601bd78409a6ab6bc7cea1b17d5bfde4a` | 2026-12-10 | Fork of `crdroidandroid/android_bootable_recovery`, **identical to upstream `17.0`** (`compare` status `identical`, ahead 0/behind 0). No a30s code. Also branch `crdroid-16` = `73d2cdad…` (untouched sync). |

Supporting repos (HyperRamzey forks that the crDroid 16 build needs, from `users/HyperRamzey/repos`, 143 repos total):

| Repo | Branch | Delta vs upstream | Why it exists |
|---|---|---|---|
| `android_vendor_crdroid` | `16.0` (head `4a7c142d57`) | 152 commits ahead of `crdroidandroid` `16.0` | crDroid's `vendor/lineage` (manifest snippet maps `vendor/lineage` → this repo). Local a30s edits: `5f3920e831 lineage: drop Gallery2 for a30s…`, `4f9848bbb7 aconfig: enable android.app system_dialer_phone_call_fgs_grant on bp4a (READ_ONLY)` (the bp4a release flag in `vendor/lineage/release/aconfig/bp4a/android.app/`). |
| `android_build` | `16.0` | behind upstream 3 | crDroid `build/make`. |
| `android_build_soong` | `16.0` | mirror | crDroid `build/soong`. |
| `android_build_release` | `lineage-23.2` | fork | release configs (`bp4a`). |
| `android_system_core` | `16.0` | behind upstream 11 | carries the `fs_config.cpp` 00755 entry for `libksud.so` (see §2). |
| `android_hardware_samsung` | `lineage-23.2` | behind LineageOS 4 (effectively upstream) | AIDL fingerprint/vibrator/consumerir, `teegris` hermesd, libudfps_extension. |
| `android_hardware_samsung_slsi-linaro_exynos` | `lineage-23.2` | 1 commit ahead of Royna's | Soong conversions, gralloc namespace. |
| `android_hardware_samsung_slsi-linaro_graphics` | `lineage-23.2` | 94 ahead of Royna's | hwc3 init ordering, libhwjpeg, exynos7885 decon window state. |
| `android_hardware_samsung_slsi-linaro_config` | `lineage-23.2` | 20 ahead of Royna's | typed soong config (`BoardConfig7885.mk`, `hwc.mk`). |
| `android_hardware_samsung_slsi_scsc_wifibt_wifi_hal` | `lineage-23.2` | non-fork, 3 local commits | SCSC debug-response log-flood fix (`17e23491ba`), `README.derp` docs. |
| `android_external_hafnium` | `crdroid-16` | snapshot of AOSP `android-16.0.0_r4` (3de19c1), prebuilts gitlink dropped | manifest normally pulls AOSP `platform/external/hafnium`. |
| `android_prebuilts_build-tools` | `crdroid-16` | snapshot of AOSP `android-16.0.0_r4` (412724a) without toybox date/tar symlinks | fixes build-tools on this tree. |

`hm_mod` — **not published**. It is the author's local build-helper suite, referenced only in comments
(`device_samsung_a30s/BoardConfig.mk:29,50,106`, `device.mk:221`, `lineage_a30s.mk:20,55`, overlay
`strings.xml`s; kernel `docs/BUILD_GUIDE.md`: `/mnt/g/projects/Derp/hm_mod/rebuild2.sh`). Scripts named:
`lib/derp_env.sh`, `build_variants.sh`, `prep_flash.sh`, `gate_vendor_recovery.sh`, `gate_ota_channel.sh`,
`gate_carrierconfig.sh`, `make_ota_json.py`, `ship_fox_recovery.sh`, `erofs_repart_zip/repart_eroefs.sh`.
No `hm_mod`/`Derp` repo exists among the 143 HyperRamzey repos.

---

## 1. Android version and build system

- **crDroid 16 = Android 16 (LineageOS 23.2)**. Manifest: `crdroidandroid/android` branch `16.0`
  (`682ead12…`), default revision `lineage-23.2`, AOSP remote tag `android-16.0.0_r4`.
  `snippets/crdroid.xml` maps:
  - `build/make` → `crdroidandroid/android_build`
  - `build/soong` → `crdroidandroid/android_build_soong`
  - `bootable/recovery` → `crdroidandroid/android_bootable_recovery` (the `17.0` branch HyperRamzey forks)
  - `vendor/lineage` → `crdroidandroid/android_vendor_crdroid`
  - plus `lineage.xml` for LineageOS projects (`hardware/samsung/nfc`, etc.).
- **Products** (`AndroidProducts.mk`): `lineage_a30s`, `lineage_a30s_testing`, `lineage_a30s_gapps`.
  Test device on the A30s is `a30s` (SM-A307FN), release config `bp4a`.
- **Build commands** (kernel `docs/BUILD_GUIDE.md`, rom-crdroid16):

  ```sh
  cd /root/rom/crdroid16
  export PATH=/root/rom/crdroid16/build/soong:/root/rom/crdroid16/out/host/linux-x86/bin:$PATH
  source build/envsetup.sh
  breakfast lineage_a30s-bp4a-userdebug        # never pipe breakfast (subshell loses TARGET_RELEASE)
  m bootimage -j8                              # kernel + boot.img only
  m bacon -j8                                  # full ROM + boot/dtb/dtbo
  ```

  Outputs: `out/target/product/a30s/{boot.img,dtb.img,dtbo.img,kernel,System.map}` +
  `obj/KERNEL_OBJ/arch/arm64/boot/Image`. Zip: `crDroidAndroid-16.0-YYYYMMDD-a30s-v12.12.zip`.
- **Local manifest** is not in any published repo; BUILD_GUIDE notes the kernel fork
  (`kernel/samsung/exynos7885`) is wired "into the ROM's local_manifest" on the build host
  (`/root/rom/crdroid16/.repo/local_manifests/`). The set of fork repos in §0 is what that
  local manifest pins beyond the crDroid manifest.

---

## 2. Device tree anatomy — `device_samsung_a30s` (`crdroid-16`)

### 2.1 File inventory

```
Android.bp                         soong_namespace {}
AndroidProducts.mk                lists the 3 lineage_a30s* products
BoardConfig.mk                    6.3 KB  board flags
device.mk                         25.7 KB product wiring + long "why" comments
lineage_a30s.mk / _testing.mk / _gapps.mk
fstab.exynos7904                  copied to /system/etc/fstab.exynos7904
manifest_touch_a30s.xml           replaces common manifest_touch.xml
vendor.prop                       TARGET_VENDOR_PROP
proprietary-files.txt             86 lines (61 blob lines), from A307FNXXU4CWH7 (Android 11)
extract-files.sh, setup-makefiles.sh   delegate to exynos7885-common
rootdir/adb_keys_empty            -> /product/etc/security/adb_keys (empty file)
audio/mixer_paths.xml             50 KB in-tree (replaces vendor blob copy)
prebuilt/Android.bp               AGC + KernelSU android_app_import
prebuilt/Changelog.txt            -> /system/etc/Changelog.txt
prebuilt/kernelsu-libs/arm64/*.so 5 tracked JNI/ksud libs (see §2.3)
prebuilt/source/base.apk, split_config.arm64_v8a.apk   tracked (70 MB + 32 MB; Google Photos bundle base + arm64 split; NOT referenced by any .bp)
gphotos/Android.bp                4 prebuilt_etc modules; *.apk gitignored
overlay/                          frameworks/base core config.xml, power_profile.xml,
                                  SettingsProvider defaults.xml, SystemUI config + udfps_geometry.xml,
                                  CarrierConfig vendor.xml
overlay-lineage/                  SystemUI fod_icon_pressed.png, GooglePhotosGalleryOverlay, Updater strings.xml
overlay-lineage-{gapps,release,testing}/   only packages/apps/Updater strings.xml (OTA feed URL per product)
udfps_settings_overlay/           A30sUdfpsEnrollGeometryOverlay (Android.bp, manifest, res)
.gitignore                        prebuilt/*.apk, gphotos/*.apk
```

### 2.2 `BoardConfig.mk` — flags that matter

- `DEVICE_PATH := device/samsung/a30s`; `include device/samsung/exynos7885-common/BoardConfigCommon.mk`.
- **UDFPS**: `soong_config_set,surfaceflinger,udfps_lib,//hardware/samsung/fingerprint:libudfps_extension.samsung`;
  `samsungUdfpsVars,dim_layer_zorder,0x20000001u`.
- `TARGET_OTA_ASSERT_DEVICE := a30s,a30sdd`; `TARGET_SCREEN_DENSITY := 280`.
- **Kernel cmdline**: `BOARD_KERNEL_CMDLINE := androidboot.hardware=exynos7904 psi=1`
  (comment: first-stage init finds `fstab.${hardware}` / `init.${hardware}.rc` via
  `androidboot.hardware`; "Known-good TWRP/OrangeFox and stock images all carry this; our
  mkbootimg images had an empty cmdline field (bootloop)").
- **Kernel config/toolchain**: `TARGET_KERNEL_CONFIG := full/exynos7885-a30s_defconfig`;
  `TARGET_KERNEL_CLANG_PATH ?= $(HOME)/toolchains`; `TARGET_KERNEL_ADDITIONAL_FLAGS` =
  `HOSTCC/HOSTCXX=$(shell pwd)/prebuilts/clang/host/linux-x86/clang-r563880c/bin/clang…`,
  `CLANG_TRIPLE=aarch64-linux-gnu- CROSS_COMPILE=aarch64-linux-gnu- STRIP=…llvm-strip`.
- **Partitions** (measured live comments): recovery `55574528` (53 MiB); system EROFS
  `2600468480` (2480 MiB, `mmcblk0p25`), vendor EROFS `268435456` (256 MiB, `p26`),
  cache `209715200`. Conditional repartitioner target 2900 MiB (not applied).
- `TARGET_VENDOR_PROP += $(DEVICE_PATH)/vendor.prop`; `VENDOR_SECURITY_PATCH := 2021-11-01`.
- **Touch manifest**: filters `$(COMMON_PATH)/manifest_touch.xml` out of `DEVICE_MANIFEST_FILE`
  and adds `manifest_touch_a30s.xml` (IGloveMode + IStylusMode + ITouchscreenGesture +
  IHighTouchPollingRate + IKeyDisabler) — A16 servicemanager rejects undeclared interfaces.
- **Testing-only sepolicy**: `ifeq ($(TARGET_PRODUCT),lineage_a30s_testing)`
  `SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS += device/samsung/exynos7885-common/sepolicy-testing`
  (`sepolicy-testing/shell.te` exists only on common branch `crdroid-16`).
- No `BOARD_SUPER_PARTITION*` / dynamic-partition / product/system_ext image sizes here — those come
  from the crDroid/Lineage common product config; the a30s tree only sizes recovery/system/vendor/cache.

### 2.3 `device.mk` — ROM wiring highlights (and system/system_ext/product staging)

Staging destinations used in the tree: `TARGET_COPY_OUT_SYSTEM` (13×), `TARGET_COPY_OUT_VENDOR` (2×),
`TARGET_COPY_OUT_PRODUCT` (1×); the common tree adds `TARGET_COPY_OUT_ODM` (4×, NFC SKU permissions),
`TARGET_COPY_OUT_RAMDISK`, `TARGET_COPY_OUT_RECOVERY`, `TARGET_COPY_OUT_VENDOR` (58×).
There is no explicit `system_ext` staging in these trees; sepolicy is placed in system_ext via
`SYSTEM_EXT_*_SEPOLICY_DIRS` (BoardConfigCommon + testing gate above).

- `fstab.exynos7904` → `/system/etc/fstab.exynos7904`.
- `inherit-product`: `device/samsung/exynos7885-common/exynos7885-common.mk`,
  `vendor/samsung/a30s/a30s-vendor.mk`, `frameworks/native/build/phone-xhdpi-4096-dalvik-heap.mk`.
- **aconfig note**: release flag `android.app:system_dialer_phone_call_fgs_grant` must live in
  `vendor/lineage/release/aconfig/bp4a/android.app/` (default namespace); a device-namespace value
  set is invisible to default-namespace aconfig modules.
- **lmkd/PSI**: 17 `ro.lmk.*` keys emitted into **`PRODUCT_PRODUCT_PROPERTIES`** (not only vendor)
  because `phone-xhdpi-4096-dalvik-heap.mk` contributes `ro.lmk.medium?=700` to
  `/product/etc/build.prop`, loaded after vendor; same block also in `PRODUCT_PROPERTY_OVERRIDES`.
- **KernelSU manager wiring** (prebuilt):
  - `PRODUCT_PACKAGES += KernelSU`; `prebuilt/Android.bp`:
    `android_app_import { name:"KernelSU", apk:"KernelSU.apk", filename:"com.resukisu.resukisu.apk", presigned:true, preprocessed:true, skip_preprocessed_apk_checks:true, enforce_uses_libs:false, dex_preopt:{enabled:false} }`.
    Comment: BakaSU v4.2.0-rc3, KSU_VERSION 35171; APK download URL
    `https://github.com/Baka-SU/BakaSU/releases/download/v4.2.0-rc3/ReSukiSU_v4.2.0-rc3_35171-arm64-v8a-release.apk`,
    sha256 `25657bc449439687608fffa04b4b586de90fc405e3dc6217bd997fc71ba0a0a1`.
    `filename` must equal the APK package (`com.resukisu.resukisu`) because the kernel reads
    `/data/system/packages.list` and learns the package from the APK filename.
  - `PRODUCT_COPY_FILES`: 5 libs → `/system/app/KernelSU/lib/arm64/`
    (`libadbroot.so`, `libandroidx.graphics.path.so`, `libdatastore_shared_counter.so`,
    `libkernelsu.so`, `libksud.so`) because a pristine system app never extracts compressed JNI
    libs; `libksud.so` is also copied to `/system/bin/ksud` (kernel `KSUD_PATH`; built-in kernel
    has no kpimg payload to create `/data/adb/ksud`).
  - Exec bit: `libksud.so` mode 00755 is declared in `system/core/libcutils/fs_config.cpp`
    (mkfs.erofs fs_config forces 0644 under `system/app/*`).
- `rootdir/adb_keys_empty` → `/product/etc/security/adb_keys` (so `/adb_keys` symlink resolves, empty).
- `prebuilt/Changelog.txt` → `/system/etc/Changelog.txt` (must be a declared output or it exists in
  the OTA zip but not the packed image).
- Overlays: `DEVICE_PACKAGE_OVERLAYS += overlay, overlay-lineage`; explicit
  `PRODUCT_PACKAGES += A30sUdfpsEnrollGeometryOverlay` (auto-installed Soong module was staged but
  missing from `file_list.txt`).
- `PRODUCT_SOONG_NAMESPACES += $(LOCAL_PATH)` (needs `Android.bp` `soong_namespace {}`).
- Props:
  - `PRODUCT_VENDOR_PROPERTIES += ro.enable_boot_charger_mode=true`;
  - `PRODUCT_SYSTEM_PROPERTIES += ro.bpf.kver_override=4.13.0` (netbpfload on 4.4 kernel: honest
    claim below 4.14 JIT gate; picks 4_9 program variants);
  - `PRODUCT_SYSTEM_PROPERTIES += persist.device_config.mglru_native.lru_gen_config=core`
    (MGLRU backport);
  - `PRODUCT_PROPERTY_OVERRIDES += persist.camera.HAL3.enabled=1, persist.vendor.camera.HAL3.enabled=1,
    ro.telephony.default_network=9,9, dalvik.vm.dex2oat-threads=8, dalvik.vm.dex2oat-cpu-set=0,1,…,7`
    (+ background pair).
- `PRODUCT_PACKAGES += sehradiomanager` (Samsung SEH radio manager, binds
  `vendor.samsung.hardware.radio ISehRadio`, sends FW_READY); `android.hardware.biometrics.fingerprint-service.samsung`.
- In-tree `audio/mixer_paths.xml` → `/vendor/etc/mixer_paths.xml` (replaces blob copy).
- **First-boot helper scripts** (all `PRODUCT_COPY_FILES` + init `.rc`, run in shell domain at
  `sys.boot_completed=1`):
  - `derp_charger_token.rc` → `/system/etc/init/`: `on property:ro.bootmode=charger` →
    `class_stop charger; trigger late-init` (charger-token boot handoff; PMIC root cause fixed in kernel).
  - `agc_boot_update.{sh,rc}`: `pm install -r /system/app/AGC/AGC.apk` once per clean `/data`
    (PairIP SIGSEGV in /system context) + runtime pre-grants.
  - `derp-gphotos-install.{sh,rc}`: installs 4 staged splits from `/system/etc/derp-gphotos/` in one
    `pm install -r` session (Google Photos is bundle-only; Soong cannot import splits).
  - `gphotos/Android.bp`: 4 `prebuilt_etc` modules `derp_gphotos_{base,split_arm64_v8a,split_xxxhdpi,split_en}`
    (APKs gitignored; sha256s recorded in device.mk comments).
- `PRODUCT_PACKAGES += AGC GooglePhotosGalleryOverlay` (in `lineage_a30s.mk`).

### 2.4 Product makefiles

- `lineage_a30s.mk`: inherits `product_launched_with_p`, `core_64_bit`, `full_base_telephony`,
  **not** `non_ab_device.mk` (its `applypatch` installs `vendor_flash_recovery.rc`, which runs
  `install-recovery.sh` and writes `/vendor/etc/recovery.img` over OrangeFox on first boot — measured
  2026-12-10), `vendor/lineage/config/common_full_phone.mk`, `device/samsung/a30s/device.mk`.
  `TARGET_SUPPORTS_BLUR := false` (Mali-G71 MP2); `PRODUCT_NO_CAMERA := true`;
  `PRODUCT_MODEL := SM-A307F`; `PRODUCT_BRAND/MANUFACTURER := samsung`;
  `PRODUCT_GMS_CLIENTID_BASE := android-samsung`;
  `PRODUCT_BUILD_PROP_OVERRIDES += BuildDesc="a30sxx-user 11 RP1A.200720.012 A307FNXXU4CWH7 release-keys"
  BuildFingerprint=…`; `DEVICE_PACKAGE_OVERLAYS += overlay-lineage-release`;
  `WITH_ADB_INSECURE` unset and `PRODUCT_ADB_KEYS` unset (ro.adb.secure=1 everywhere).
- `lineage_a30s_testing.mk`: `DERP_TESTING := 1` before inherit; clears
  `PRODUCT_NOT_DEBUGGABLE_IN_USERDEBUG`; `PRODUCT_NAME := lineage_a30s_testing`; PREPENDS
  `overlay-lineage-testing` (aapt2 `-R` last-wins); `PRODUCT_PRODUCT_PROPERTIES += service.adb.root=1`.
- `lineage_a30s_gapps.mk`: inherit `lineage_a30s.mk`; `PRODUCT_NAME := lineage_a30s_gapps`;
  `inherit-product-if-exists vendor/gapps/arm64/arm64-vendor.mk`; prepends `overlay-lineage-gapps`.
- `vendor.prop`: BT name; UDFPS optical (`ro.vendor.fingerprint.type=udfps_optical`,
  `sensor_location=360|1350|119`, `force_calibrate=false`, `request_touch_event=true`).

### 2.5 Generic ROM-wiring vs Exynos-specific in this tree

- **Generic (pattern reusable)**: product split + per-variant overlay prepend; `PRODUCT_COPY_FILES`
  for init rc/scripts; prebuilt-app layout (presigned import + JNI libs beside APK + fs_config exec
  bit + `prebuilt_etc` splits + first-boot `pm install`); empty `adb_keys` store; explicit
  `PRODUCT_PACKAGES` for overlay APKs; `PRODUCT_SOONG_NAMESPACES`/`soong_namespace`; product-vs-vendor
  property load-order; declared `Changelog.txt`; EROFS + content-sized image caps; `ro.bpf.kver_override`
  and `mglru_native` sysprops for old kernels; testing-product isolation.
- **Exynos 7885/7904-specific (not reusable)**: `androidboot.hardware=exynos7904`, dwmmc0 `by-name`
  paths, exynos7904 HAL package names (`audio.primary.exynos7904`, `camera.exynos7904`,
  `gatekeeper.exynos7904`, `sensors.exynos7904`), Egis UDFPS + `hardware/samsung` fingerprint
  extension, `sehradiomanager`, TEE/TEEGris blobs, Dolby/mixer/Samsung camera blobs, charger-token
  PMIC quirk, the concrete LMK numbers/dalvik heap for 2.7 GB, Mali blur disable.

---

## 3. Common device tree — `device_samsung_exynos7885-common`

- README: common tree for Exynos7885 family (A10, A20, A20e, A30, A30s, A40); 7884B/7904 are
  clock-reduced revisions of 7885.
- `BoardConfigCommon.mk` (bumblebee):
  - `COMMON_PATH := device/samsung/exynos7885-common`; `BOARD_VENDOR := samsung`;
    `include hardware/samsung_slsi-linaro/config/BoardConfig7885.mk`; `BOARD_HWJPEG_ANDROID_VERSION := 11`.
  - Arch: arm64 `armv8-a` + 2nd arm; `BUILD_BROKEN_DUP_RULES`, `BUILD_BROKEN_ELF_PREBUILT_PRODUCT_COPY_FILES`.
  - Camera soong var `exynos7885CameraVars,extra_ids,50` (non-a10).
  - `BOARD_KERNEL_SEPARATED_DTBO := true`, `BOARD_DTBO_CFG := configs/kernel/$(TARGET_DEVICE).cfg`.
  - `soong_config_set,libinit,vendor_init_lib,//$(COMMON_PATH):libinit_exynos7885`.
  - Kernel: Image, base `0x10000000`, offset `0x8000`, pagesize `2048`, ramdisk offset `0x01000000`,
    tags `0x100`, header v1; `TARGET_KERNEL_SOURCE := kernel/samsung/exynos7885`, `TARGET_KERNEL_NO_GCC := true`.
  - `samsungVars,target_keymaster4_library,//vendor/samsung/exynos7885-common:libskeymaster4device`.
  - Manifest: `manifest.xml` + `compatibility_matrix.xml` + `hardware/samsung/vintf/samsung_framework_compatibility_matrix.xml`;
    touch manifest chosen per device (`manifest_touch_tsgesture.xml` for a30 else `manifest_touch.xml`).
  - NFC ODM SKU (`ODM_MANIFEST_SKUS += NFC`).
  - Partitions: boot `37748736`, dtb `8388608`, dtbo `8388608`, flash block `131072`,
    `BOARD_USES_METADATA_PARTITION := true`; `TARGET_BOARD_PLATFORM := exynos7885`.
  - Recovery: `TARGET_RECOVERY_FSTAB`, `TARGET_RECOVERY_PIXEL_FORMAT := ABGR_8888`,
    `BOARD_INCLUDE_RECOVERY_DTBO := true`.
  - `TARGET_RELEASETOOLS_EXTENSIONS := $(COMMON_PATH)/releasetools`; root symlink `/factory:/efs`;
    `ENABLE_VENDOR_RIL_SERVICE := true`; sepolicy (teegris, `device/lineage/sepolicy/exynos`,
    `device/samsung_slsi/sepolicy`, `hardware/samsung-ext/interfaces/sepolicy`);
    `OVERRIDE_ENABLE_UFFD_GC := false`; vibrator duration_amplitude; WLAN `slsi`.
- `crdroid-16` branch adds to BoardConfigCommon: explicit LLVM binutils
  (`OBJCOPY/OBJDUMP/NM/AR/STRIP=$(TARGET_KERNEL_CLANG_PATH)/bin/llvm-*`), `include hardware/samsung_slsi-linaro/config/hwc.mk`,
  and **recovery root shell + adb key**:
  `RECOVERY_ADBKEY_PUB := device/samsung/exynos7885-common/recovery/adbkey.pub`,
  `BOARD_RECOVERY_IMAGE_PREPARE` = sed `ro.secure=0`/`ro.adb.secure=0` in `prop.default`, copy
  `adbkey.pub` → `/adb_keys` (a `user` product otherwise leaves recovery adbd uid 2000 + unauthorized;
  the phone boots green so auth is not auto-relaxed).
- `exynos7885-common.mk`: audio 7.0 HIDL impls + `SamsungDAP`; BT 1.1 + libbt-vendor; camera
  `android.hardware.camera.provider@2.5-service.exynos7885`, `libGrallocWrapper:32`, `libhwjpeg:32`;
  gatekeeper 1.0; graphics allocator 2.0 / mapper 2.1 / `hwc3-service.slsi` / `gralloc.$(TARGET_SOC)`;
  health `android.hardware.health-service.samsung(-recovery)`; init rc/fstab/ueventd per SoC;
  keymaster 4.0 samsung; lineage health (charging control `batt_slate_mode`, fast charge `afc_disable`);
  Exynos OMX libs + media configs; memtrack; NFC 1.2 samsung; permissions XML list (45 files);
  power `pixel-libperfmgr` + `powerhint.json`; protobuf 3.9.1 vendorcompat; `public.libraries.txt`;
  `secril_config_svc`; `FlashControl`; sensors@1.0 exynos7885; `gsi_skip_mount.cfg`;
  SOONG namespaces (`hardware/google/interfaces`, `hardware/google/pixel`, `hardware/samsung`,
  `bootable/deprecated-ota`, `gralloc3`, `libbt`); task_profiles; thermal pixel; touch
  `vendor.lineage.touch-service.samsung`; usb/vibrator samsung; wifi hostapd/wpa_supplicant/WifiOverlay(5GHz);
  `PRODUCT_CFI_INCLUDE_PATHS += hardware/samsung_slsi/scsc_wifibt/wpa_supplicant_lib`.
- `rootdir/` (`crdroid-16` differences in parentheses): `etc/init.exynos7885.rc` (~30 KB),
  `init.exynos7885.usb.rc` (~20 KB), `fstab.exynos7885` (ext4 first, then erofs — reverse of a30s
  device fstab), `fstab.enableswap`, `ueventd.rc`, `zzz-early-adb.rc` (early adb + `/data/misc/adb`
  repair), `init.recovery.exynos7885.rc` (recovery USB; see §6), `rootdir/Android.bp` (prebuilt_etc
  for exynos7884B/exynos7904 names); crdroid-16 adds `sysui_stune.rc/.sh` and `sepolicy-testing/shell.te`.
- Other pieces: `camera/provider/` (SamsungCameraProvider wrapper), `init/init_exynos7885.cpp`,
  `libshims/libsensorndkbridge`, `sensors/`, `rro_overlays/WifiOverlay(5GHz)`,
  `configs/{audio,media,nfc,power,task_profiles,thermal,wifi,kernel/*.cfg}`,
  `releasetools/releasetools.py` (OTA_InstallEnd flashes `dtb.img`→`/dev/block/by-name/dtb`,
  `dtbo.img`→`dtbo`, `recovery.img`→`recovery`), `build/tasks/dtbimage.mk` (mkdtboimg cfg_create
  `dtb.img` from `arch/arm64/boot/dts/exynos`), `lineage.dependencies` (`krazey/ims` → `packages/apps/PhhIms`).
- `extract-files.sh` `blob_fixup()`: patchelf `libtinyalsa→libtinyalsa.exynos7885`,
  `libaudioroute→libaudioroute.exynos7885`, `libril→libril-samsung`, `libcrypto→libcrypto-v33`,
  add `libshim_sensorndkbridge`, add `libcrypto_shim`, binary-patch `rild`/`libsec-ril*`, `gps.sh→gpsd`.
- `setup-makefiles.sh` `vendor_imports()` writes extra imports into generated `soong_namespace`:
  `device/samsung/exynos7885-common`, `hardware/samsung`, `hardware/samsung_slsi-linaro/exynos`,
  `hardware/samsung_slsi-linaro/graphics`.

---

## 4. Vendor blobs — organisation and extraction

- `vendor_samsung_a30s` (`crdroid-16`): auto-generated `Android.bp`, `Android.mk`,
  `BoardConfigVendor.mk`, `a30s-vendor.mk` + `camera/patch_*.py`.
  - `Android.bp`: `soong_namespace { imports: [ "vendor/samsung/exynos7885-common", "hardware/samsung",
    "device/samsung/exynos7885-common", "hardware/samsung_slsi-linaro/exynos",
    "hardware/samsung_slsi-linaro/graphics" ] }` — the extra imports are injected by common
    `setup-makefiles.sh` `vendor_imports()` (added for `libteecl` on gatekeeper, commit `6e40502d`
    "a30s: import hardware/samsung namespace (libteecl for gatekeeper)"); 21 `cc_prebuilt_library_shared`.
  - `a30s-vendor.mk`: 27 `PRODUCT_COPY_FILES` (etc/firmware/tee) + 21 `PRODUCT_PACKAGES`
    (`camera.exynos7904`, `gatekeeper.exynos7904`, `sensors.exynos7904`, `audio.primary.exynos7904`,
    `libswdap`, 11 camera libs, 5 fingerprint libs; `DISABLE_CHECKELF` in `check_elf_files: false`).
  - `proprietary/`: 65 files, 81 MB (`vendor/lib`, `lib64`, `etc`, `firmware`, `tee`).
  - `camera/patch_{aux_ids,crop_table,fence_size,twin_ids}.py`: binary patch helpers for
    `libexynoscamera3.so` (aux camera enumeration, crop table 4320→4312, Fence heap overflow, twin
    stream id). A30s camera lane only.
- `vendor_samsung_exynos7885-common` (`rom-crdroid16`): 108 files, 118 MB — TEEGris (`tzdaemon`,
  `libteecl`), RIL (`rild`, `libsec-ril(-dsds)`, `libril-samsung`), GNSS (`gpsd`,
  `vendor.samsung.hardware.gnss@2.0`), Widevine, audio, `libGLES_mali` (40 MB/52 MB), camera
  provider legacy libs, sensorlistener, keymaster helper/skeymaster4device. Same expanded
  `soong_namespace` imports.
- Extraction flow:
  - `device_samsung_a30s/extract-files.sh` exports `DEVICE=a30s`, `DEVICE_COMMON=exynos7885-common`,
    `VENDOR=samsung` and execs `./../../samsung/exynos7885-common/extract-files.sh "$@"`.
  - common `extract-files.sh`: sources `tools/extract-utils/extract_utils.sh` from the android tree
    root; `CLEAN_VENDOR=true`; `blob_fixup()` (above); `setup_vendor "${DEVICE_COMMON}" "${VENDOR}"
    "${ANDROID_ROOT}" true`; `extract proprietary-files.txt` (common, 101 blob lines, source
    `samsung/a30cis/a30:11/RP1A.200720.012/A305FNXXS6CWA3`); re-init for the device and extract
    device `proprietary-files.txt`; then `setup-makefiles.sh`.
  - `setup-makefiles.sh`: `vendor_imports()`; `lib_to_package_fixup_vendor_variants` (`libuuid` →
    `libuuid_vendor`); `lib_to_package_fixup` (clang_rt_ubsan, protobuf 3.9.1);
    `write_headers "a10 a20 a20e a30 a30s a40"`; `write_makefiles proprietary-files.txt true`; then
    the same for the device.
  - Blob-list directives in use: `;DISABLE_CHECKELF`, `;MODULE=libaudioroute.exynos7885`,
    `;MODULE_SUFFIX=_vendor`, `;FIX_SONAME`, `-vendor/lib64/libskeymaster4device.so` (excluded).
  - `reorder-libs.py` in common tree (relinks 32/64-bit lib ordering for generated makefiles).

---

## 5. Kernel repo — `Eureka-Kernel-R24U`, branch `rom-crdroid16`

- **Version**: Linux **4.4.302-p6** (`Makefile`: VERSION 4 / PATCHLEVEL 4 / SUBLEVEL 302 /
  EXTRAVERSION `-p6`; `localversion` = `-Eureka`); built string per BUILD_GUIDE:
  `4.4.302-p6-Eureka_rom-crdroid16`. Base: `eurekadevelopment/Eureka-Kernel` R24U (Samsung Exynos7885
  BSP: a10 a20 a20e a30 a30s a40 m20 jackpotlte). 59,339 files at HEAD.
- **Defconfigs**: `arch/arm64/configs/full/exynos7885-<dev>_defconfig` (8 files; a30s = 5303 lines,
  1573 `=y`); also top-level `arch/arm64/configs/exynos7885-*_defconfig`, `stock/`, `oneui.config`.
  `TARGET_KERNEL_CONFIG := full/exynos7885-a30s_defconfig`.
- **Key a30s defconfig flags** (grep evidence): `CONFIG_ARCH_EXYNOS=y`, `CONFIG_SOC_EXYNOS7885=y`,
  `CONFIG_SOC_EXYNOS7884=y`, `CONFIG_SOC_EXYNOS7885_ANDROID_VERSION_P=y`,
  `CONFIG_CC_OPTIMIZE_FOR_PERFORMANCE_O3_OFAST_SUB_OPTIONS=y`, `CONFIG_LTO=y`, `CONFIG_THINLTO=y`,
  `CONFIG_LTO_CLANG=y`, `CONFIG_EROFS_FS=y` (+`EROFS_FS_ZIP`), `CONFIG_PSI=y`, `CONFIG_LRU_GEN=y`
  + `CONFIG_LRU_GEN_ENABLED=y` (MGLRU backport), `CONFIG_UKSM=y`, `CONFIG_ZRAM=y` zstd + writeback,
  `CONFIG_BPF_SYSCALL=y`, `CONFIG_BPF_JIT=y`, `CONFIG_CGROUP_BPF=y`, `CONFIG_SECURITY_SELINUX=y`,
  `CONFIG_DM_VERITY=y`, `CONFIG_TEEGRIS_VERSION=3`, `CONFIG_MALI_TMIX/MIDGARD=y`, `CONFIG_SEC_*`.
- **KernelSU in the tree**:
  - defconfig: `CONFIG_KSU=y`, `CONFIG_KSU_SUSFS=y` + 13 `CONFIG_KSU_SUSFS_*` options (comment block
    explains the BakaSU hook-method choice group: `KSU_TRACEPOINT_HOOK` 5.10+ only, `KSU_MANUAL_HOOK`,
    `KSU_SUSFS`; SUSFS needs `THREAD_INFO_IN_TASK`, which `arch/arm64/Kconfig` `select`s).
  - `.gitmodules`: `KernelSU` → `https://github.com/HyperRamzey/KernelSU.git`; gitlink
    `8bd432ce6f81fb44eb394e064d05ec69b92af1d3` = fork branch `derp/susfs-4.4` (fork of
    `rksuorg/KernelSU`; local commits `f68ffa9a8e "derp: crown a system-app manager…"`,
    `8bd432ce "derp: check track_throne() allocation…"`). Other fork branch `eureka-r24u` = `667eafc2…`.
  - `drivers/kernelsu` is a **symlink** (git mode 120000) → `../KernelSU/kernel`; `drivers/Kconfig`
    sources `drivers/kernelsu/Kconfig`; `drivers/Makefile`: `obj-$(CONFIG_KSU) += kernelsu/`.
  - SUSFS in-tree: `fs/susfs.c`, `include/linux/susfs.h` (`#define SUSFS_VERSION "v2.3.0"`,
    `SUSFS_VARIANT "NON-GKI"` for <5.0), `include/linux/susfs_def.h`; `fs/Makefile`:
    `obj-$(CONFIG_KSU_SUSFS) += susfs.o`.
  - Manual hooks present at `fs/exec.c`, `fs/open.c`, `fs/stat.c`, `fs/read_write.c`,
    `drivers/input/input.c`, `kernel/reboot.c`, `kernel/sys.c`, `security/selinux/{hooks,avc}.c`,
    `fs/namespace.c`, `fs/proc_namespace.c`, `fs/super.c`, `kernel/kallsyms.c` (details are R3-21 scope).
  - `path_umount()` backport (Linux 5.9) in `fs/namespace.c`, declared `include/linux/mount.h:79`.
  - Version: `KernelSU/kernel/Kbuild` computes `KSU_VERSION := 30000 + $(git rev-list --count HEAD) + 700`,
    `REPO_NAME := ReSukiSU`; device.mk records **KSU_VERSION 35171**, paired with manager APK
    `ReSukiSU_v4.2.0-rc3_35171` (package `com.resukisu.resukisu`). Kernel README still says
    "rsuntk v3.2.2-10-legacy / KSU v32473" (stale vs the ROM-tree branch; commits `4d71d065`
    "KernelSU: bump for preinstalled-manager crowning", `03afbdea` "enable the BakaSU SuSFS hook
    method on this 4.4 tree").
- **Build recipes** (`docs/BUILD_GUIDE.md` + `README.md` + `tools_eureka/build_device.sh`):
  - Modern (recommended; used since `kernel-20261007`): ROM tree `breakfast lineage_a30s-bp4a-userdebug`
    + `m bootimage` / `m bacon`.
  - Legacy standalone (`tools_eureka/build_device.sh a30s`): env `TC=/root/toolchains` (Neutron Clang 24),
    `ARCH=arm64`, `CROSS_COMPILE=aarch64-linux-gnu-`, `CROSS_COMPILE_ARM32=arm-linux-gnueabi-`,
    `CLANG_TRIPLE=aarch64-linux-gnu-`, `ANDROID_MAJOR_VERSION=r`, `LOCALVERSION=-R24U-KSU`,
    `PLATFORM_VERSION=11`, `echo > .scmversion`; then
    `make O=$OUT -j8 ARCH=arm64 ANDROID_MAJOR_VERSION=r CC=clang HOSTCC=clang HOSTCXX=clang++
    LLVM_DIS=llvm-dis AR=llvm-ar NM=llvm-nm LD=ld.lld OBJDUMP=llvm-objdump STRIP=llvm-strip
    CLANG_TRIPLE=aarch64-linux-gnu- CROSS_COMPILE=aarch64-linux-gnu- CROSS_COMPILE_ARM32=arm-linux-gnueabi-`
    (vendor flag style, **no `LLVM=1`** — lld-native ThinLTO link hangs the bootlogo, per README).
    `tools_eureka/build_device.sh` hardcodes `cd /root/kbuild/eureka_r24`; outputs
    `out/arch/arm64/boot/{Image,dtb.img}`; packages `Eureka-R24U-KSU_<dev>.zip` (AnyKernel3).
  - apt deps listed in README: `git bc bison flex build-essential cpio zstd gcc-aarch64-linux-gnu
    binutils-aarch64-linux-gnu gcc-arm-linux-gnueabi binutils-arm-linux-gnueabi device-tree-compiler`.
- **Packaging**:
  - `kernel_zip/anykernel/` (AK3 template; `.gitmodules` `AnyKernel3` → `Roynas-Android-Playground/kernel_packaging_anykernel3`
    @ `0c497121…`). `anykernel.sh`: `do.devicecheck=0`, `do.systemless=1`, block
    `/dev/block/platform/13500000.dwmmc0/by-name/BOOT|boot`, `split_boot; flash_boot; flash_dtb; flash_dtbo`,
    copies `tools/espectrum.zip` + `changelog.txt` to `/data/media/0`.
  - `kernel_zip/dtbo/<dev>/dtbo.img` + `tools_eureka/dtbo_gen.py`: rebuilds a **DM-verity-patched
    dtbo** from stock — strips the Samsung AVB `firmware` node (`parts="vbmeta,boot,…"`) and sets
    `customs=(hw_rev, hw_rev_end, 0, 0)`; byte-identical to the original R24U a30s release dtbo.
    m20/jackpotlte (no stock dtbo) ship kernel-only.
  - `kernel_zip/aroma/` template; AROMA packager in separate repo `eureka`
    (`scripts/package_aroma.sh`, `assets/zipdiff/original`, `assets/zipdiff/origkernel_aosp`,
    `assets/changelogs/`). `eureka/AGENTS.md`: "AROMA zips are the only release artifact (~40 MB)";
    "a manual magiskboot repack lost the ramdisk once and bricked the a30s".
  - `tools_eureka/publish_release.py`: packages boot.img/Image/dtb/dtbo into the AK3 zip and creates
    GitHub release `kernel-YYYYMMDD` on `HyperRamzey/Eureka-Kernel-R24U`.
- Recent kernel commits worth knowing (rom-crdroid16): `f3423eae` susfs 4.4 port correction;
  `941d6c35` susfs userspace ABI v2.3.0; `03afbdea` enable BakaSU SuSFS hook; `4d71d065` KSU bump
  for preinstalled-manager crowning; generic Linux backports (MGLRU, UKSM, NTSYNC, BPF_JIT split,
  zram/zsmalloc, lazyfree, util_est, wireguard, HWLAT tracer) and Exynos fixes (mali MSYNC,
  dpu_7885, ist40xx).
- `Eureka-Kernel-Export`/`Export2`/`R24U-Safe`: CIP114 experiment snapshots (4.4.302-cip114,
  O2/ThinLTO/ICF, `LLVM=1`) — explicitly deprecated in `eureka/AGENTS.md` ("Never resurrect CIP114").

---

## 6. Recovery / TWRP / OrangeFox

- **No TWRP or OrangeFox device tree is published by HyperRamzey.** Only `android_bootable_recovery`
  branch `17.0`, which is a byte-identical fork of `crdroidandroid/android_bootable_recovery` `17.0`
  (GitHub compare: `identical`, ahead 0 / behind 0) — crDroid's AOSP-based recovery source, with no
  a30s commits.
- **What the device actually uses**: OrangeFox. From common `crdroid-16` commit `8f89db9df7`
  (2026-11-25): "STATUS: unproven on hardware, and deliberately not shipped. 0.8.1 release zips keep
  using OrangeFox as the recovery image (`hm_mod/ship_fox_recovery.sh`), so this file is not what a
  user boots… Rollback for the recovery partition: **OrangeFox `f7d286a9fbdff1be6eaa042946539ed8`**."
  Testers also pre-authorize host keys "from OrangeFox before first boot" (`lineage_a30s_testing.mk:33`).
- **Boot/recovery specifics in the tree**:
  - Kernel cmdline `androidboot.hardware=exynos7904 psi=1` is required by first-stage init
    (`fstab.${hardware}`, `init.${hardware}.rc`); BoardConfig comment flags "Known-good TWRP/OrangeFox
    and stock images all carry this" (BoardConfig.mk:18-23).
  - `lineage_a30s.mk` avoids `non_ab_device.mk` because `applypatch`'s `vendor_flash_recovery.rc`
    overwrites OrangeFox on first boot (`persist.vendor.recovery_update=true` → `install-recovery.sh`
    writes `/vendor/etc/recovery.img`); the rc is emptied in `bootable/deprecated-ota` too.
  - `BoardConfigCommon.mk` (crdroid-16): `TARGET_RECOVERY_FSTAB`, `TARGET_RECOVERY_PIXEL_FORMAT := ABGR_8888`,
    `BOARD_INCLUDE_RECOVERY_DTBO := true`, and `BOARD_RECOVERY_IMAGE_PREPARE` (patch `prop.default`
    `ro.secure=0`, `ro.adb.secure=0`, ship `recovery/adbkey.pub` as `/adb_keys`; commit `04669176a6`).
  - `exynos7885-common.mk`: `init.exynos7885.usb.rc` → recovery `init.recovery.usb.rc`,
    `init.recovery.exynos7885.rc` → recovery `init.recovery.$(TARGET_SOC).rc`, plus
    `android.hardware.health-service.samsung-recovery`.
  - Recovery USB failure on this board (`8f89db9df7` + `init.recovery.exynos7885.rc` header, crdroid-16):
    crDroid recovery never enumerated USB because the Samsung 4.4 kernel's configfs gadget
    (`CONFIG_USB_CONFIGFS_UEVENT` + `CONFIG_USB_ANDROID_SAMSUNG_COMPOSITE`) swallows function
    symlinks unless the config string is `"Conf 1"`, and `android0/enable` does the D+ pull-up.
    Fix 6 recipe is unproven/unshipped. Purely Exynos/Samsung-kernel specific.
- Installer scripts: AnyKernel3 zip (`kernel_zip/anykernel`) and AROMA zip (`eureka` repo); flashed
  from recovery over boot/dtb/dtbo (a30s also flashes recovery.img in OTA via `releasetools.py`).

---

## 7. Verdict — what transfers to `juniper` and what does not

| Item (A30s stack) | Transfers to juniper (SM6125, Android 10 stock, VNDK 29, A-only, dynamic partitions, 4.14.117)? | Reasoning |
|---|---|---|
| Repo split `device/<oem>/<dev>` + `device/...-common` + `vendor/...` + `vendor/...-common`; `AndroidProducts.mk`/`lineage_*.mk`/`device.mk`/`board.mk` | **YES (as template)** | Layout convention of LineageOS/crDroid 16; tree-independent. |
| `extract-files.sh` / `setup-makefiles.sh` with LineageOS `tools/extract-utils`, `blob_fixup`, `vendor_imports`, `soong_namespace` imports | **YES (method)** | Standard Lineage workflow; reuse the scripts verbatim with juniper blobs (VNDK 29 stock). Blob contents themselves are Exynos — not reusable. |
| Prebuilt KernelSU manager wiring: `android_app_import` (`filename=<package>.apk`, presigned, `skip_preprocessed_apk_checks`), 5 libs copied to `/system/app/<name>/lib/arm64`, `libksud.so` → `/system/bin/ksud`, `fs_config.cpp` 00755 entry | **YES (pattern)** | Kernel-agnostic. Directly reusable for a ReSukiSU/KSUN manager on juniper's 4.14 kernel; the fs_config exec-bit trap applies to any EROFS/erofs mkfs image. |
| `ro.bpf.kver_override` + BPF backports for Android 16 on pre-4.19 kernels; `mglru_native` DeviceConfig | **YES (idea; value must be re-derived)** | Android 16 `netbpfload` gates BPF on kernel version; a30s (4.4) claims 4.13.0. Juniper's 4.14.117 kernel will hit the same class of issue; exact override/backports depend on Vsmart's 4.14 config. |
| Product/vendor prop load-order lesson (`PRODUCT_PRODUCT_PROPERTIES` vs `PRODUCT_PROPERTY_OVERRIDES`), per-variant Updater overlays (prepend for aapt2 last-wins), declared `Changelog.txt`, explicit overlay `PRODUCT_PACKAGES`, empty `adb_keys` store | **YES (lessons)** | Android 16 / crDroid 16 build-system behaviour, not hardware. |
| First-boot helper pattern (`prebuilt_etc` splits + `.rc` in shell domain `pm install`; `pm install -r` of system app) | **YES (pattern)** | Device-agnostic; needed only if same apps/variants are used. |
| `erofs` system/vendor + content-sized caps | **Optional / verify** | EROFS is in 4.14 too, but Vsmart's 4.14 kernel must have `CONFIG_EROFS_FS(_ZIP)`; juniper has dynamic partitions (`super`), so image layout is different anyway. |
| `BOARD_SUPER_PARTITION*`, dynamic partitions, Treble/VNDK 29 vendor | **NOT in this tree** | A30s is non-dynamic (raw `system` 2480 MiB, `vendor` 256 MiB, `omr`→metadata, no super); juniper needs the dynamic-partition/Treble wiring from a Qualcomm/Treble device tree instead. |
| Kernel cmdline `androidboot.hardware=exynos7904 psi=1`, `fstab.exynos7904`, dwmmc0 `by-name` paths | **NO** | Exynos hardware name/block paths; juniper needs its own hardware name, fstab and partition paths. The *requirement* that first-stage init finds `fstab.${hardware}` is generic. |
| HAL wiring (audio 7.0 exynos, camera provider exynos7885, gralloc/hwc slsi, gatekeeper/keymaster samsung, sensors exynos7885, SCSC Wi-Fi, samsung touch, `sehradiomanager`) and Exynos blobs (`libGLES_mali`, `libexynoscamera3`, `libsec-ril`, `libteecl`/TEEGris, `mx140`) | **NO** | Samsung Exynos 7885 BSP vs Qualcomm SM6125: entirely different vendors/HALs (Qualcomm uses `vendor/qcom/...`, `hardware/qcom`, different graphics/display/camera/audio stacks). |
| UDFPS overlays/props, `hardware/samsung` fingerprint extension, `manifest_touch_a30s.xml` | **NO** | Egis optical sensor + Samsung touch firmware; juniper hardware differs. |
| `derp_charger_token.rc` (charger-token boot handoff) + PMIC `s2mpu08` kernel fix | **NO** | Samsung bootloader/PMIC quirk. |
| LMK/PSI numbers, UKSM/zram/MGLRU tuning values, dex2oat thread count | **Tuning: NO; mechanism: YES** | Values target 2.7 GB RAM + 8x Cortex-A53; the PSI/lmkd/mglru mechanism is generic for a 4.14 Qualcomm device. |
| Recovery: OrangeFox image `f7d286a9…` (shipped by `hm_mod/ship_fox_recovery.sh`), crDroid recovery source (`17.0`, untouched upstream), recovery USB configfs fix, `BOARD_RECOVERY_IMAGE_PREPARE` root/adb key | **Recovery images: NO; adb-in-recovery pattern: YES (verify)** | a30s OrangeFox/recovery are Exynos-specific; the configfs USB bug is Samsung-kernel specific. The pattern (user-product recovery needs `ro.secure=0` + `ro.adb.secure=0` + a key, or unlocked/orange boot state) is generic; juniper has its own TWRP 12.1 tree in `device_tree_juniper/`. |
| Kernel source / defconfig / toolchain recipe (Eureka 4.4.302, `full/exynos7885-*_defconfig`, Neutron Clang 24, no `LLVM=1`) | **NO** | Exynos 4.4 BSP vs Vsmart 4.14.117 kernel; use Vsmart source. (Toolchain specifics are R3-22 scope.) |
| KernelSU/SUSFS integration shape (submodule + `drivers/kernelsu` symlink + manual hooks + `fs/susfs.c` v2.3.0 + `path_umount` backport) | **Shape: YES; code: NO** | The integration recipe is generic for old kernels; the 4.4 port itself is version-specific (R3-21 covers 4.14 hooks). |
| DTBO DM-verity patch (`dtbo_gen.py` strips Samsung AVB `firmware` node) | **NO** | Samsung bootloader AVB-in-DTBO scheme; Qualcomm AVB 2.0 uses vbmeta different mechanism. |
| `fstab.exynos7904` structure (erofs+ext4 `first_stage_mount`, `reservedsize=128M`, `/mnt/vendor/efs`) | **Pattern YES, paths NO** | fstab syntax is generic; device paths/labels are Exynos. |

### Actionable template list for juniper

1. **Use the A30s repo skeleton, not its hardware**: copy the structural patterns from
   `refs/device_samsung_a30s` (`device.mk`, `lineage_<dev>.mk` + `_testing`/`_gapps` variants,
   `AndroidProducts.mk`, overlay-per-channel, `vendor.prop`, `rootdir/`, `prebuilt/`, `gphotos/`);
   fill hardware wiring from a Qualcomm trinket/SM6125 tree.
2. **Blob workflow**: reuse the common `extract-files.sh`/`setup-makefiles.sh` + `extract_utils`
   pattern; write juniper `proprietary-files.txt` from its Android 10/VNDK 29 stock; use
   `patchelf` fixups only where needed; add `soong_namespace` imports as required.
3. **KernelSU prebuild template** (kernel-agnostic): `android_app_import` with
   `filename` = manager package; copy `libkernelsu.so`/`libksud.so`/androidx libs to
   `/system/app/KernelSU/lib/arm64/`; `libksud.so` → `/system/bin/ksud`; add 00755 fs_config entry;
   point kernel `KSUD_PATH` at `/system/bin/ksud` when building the kernel into `boot.img`.
4. **Android 16 on a 4.14 kernel**: plan for `ro.bpf.kver_override` (and/or BPF backports) and
   PSI/MGLRU sysprops the same way the A30s tree does; verify against Vsmart's 4.14 config.
5. **Dynamic partitions / Treble**: the A30s tree has no `super`/VNDK-29 wiring — take
   `BOARD_SUPER_PARTITION*`, `BOARD_VENDORIMAGE`, product/system_ext image config, and VNDK/namespace
   setup from a Qualcomm Android-16 device tree; keep the A30s lessons (EROFS options, property
   load-order, declared outputs).
6. **Recovery**: use the existing `device_tree_juniper` TWRP 12.1 tree; apply the A30s lesson that a
   `user` recovery needs `ro.secure=0`/`ro.adb.secure=0` + adb key (or rely on orange boot state),
   and that first-stage init requires `androidboot.hardware=<hw>` on the cmdline.
7. **Boot image / dtbo**: do not port `dtbo_gen.py` (Samsung AVB node) — use Qualcomm's AVB2/vbmeta
   handling for juniper.

---

### Caveats
- `device_samsung_exynos7885-common` was requested at `bumblebee`; evidence shows the build-relevant
  branch is `crdroid-16` (and `rom-crdroid16` for the vendor common repo). Both were inspected.
- Kernel source was read from the shallow object store via `git show`/`git grep` (Windows checkout
  blocked by `…/nouveau/nvkm/subdev/i2c/aux.c`); no build was attempted.
- `hm_mod/` scripts and the build-host local manifest are not published anywhere on GitHub, so
  their internals are unknown beyond the comments quoted.
- All commit hashes, dates and compare numbers are from `gh api` responses captured during this run
  (2026-12-21).
