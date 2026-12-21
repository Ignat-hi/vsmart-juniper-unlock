# R3-80 — Camera bring-up (Vsmart Joy 4 `juniper`, SM6125/trinket) on crDroid 16 (Android 16) + stock A5 vendor

Host-only (phone stuck, no adb). Evidence: `E:\wsl\stock\` trees/lists, WSL `/root/stock/vendor.img` (debugfs, read-only),
AOSP `android16-release` (googlesource), LineageOS `lineage-23.2` trees on GitHub, crDroid `16.0`/`17.0` GitHub trees.
**Premise correction:** there is NO CAMX/CHI on juniper (`grep -ci 'camx|libchi' ls_vendor.txt` = 0; no `/vendor/etc/camera/camx*`).
It is the legacy **QCamera2 / mm-camera2** stack wrapped in HIDL 2.4. So the task's option (B) is "same-generation ginkgo blobs", not camx.

## 1. Stock camera stack inventory (A5, Android 10 / API 29)

| Item | Evidence |
|---|---|
| Provider | HIDL **`android.hardware.camera.provider@2.4`**, instance `legacy/0` (`vendor/etc/vintf/manifest.xml:57-66`; legacy copy `vendor/manifest.xml:231-240`, version 2.4, `ICameraProvider/legacy/0`) |
| Service | `/vendor/bin/hw/android.hardware.camera.provider@2.4-service` (ELF32, 11,276 B) + `vendor/etc/init/android.hardware.camera.provider@2.4-service.rc`: `service vendor.camera-provider-2-4`, `interface android.hardware.camera.provider@2.4::ICameraProvider legacy/0`, `class hal`, `user cameraserver`, `group audio camera input drmrpc`, `ioprio rt 4`, `writepid /dev/cpuset/camera-daemon/tasks /dev/stune/foreground/tasks` |
| Provider impl | `vendor/lib{,64}/hw/android.hardware.camera.provider@2.4-impl.so` → `lib/android.hardware.camera.provider@2.4-{legacy,external}.so`, `lib/camera.device@{1.0,3.2,3.3,3.4,3.5}-{,external-}impl.so`, `lib/vendor.qti.hardware.camera.device@1.0.so` (QTI ext), `libtinyxml2`. Service ELF NEEDs `android.hardware.camera.device@{1.0,3.2..3.5}.so`, `provider@2.4.so`, `vendor.qti.hardware.camera.device@1.0.so` |
| Camera HAL module | `/vendor/lib/hw/camera.trinket.so` — **ELF32 ARM**, 1,309,596 B, exports `HMI` (camera_module, HAL3; QCamera2/QCamera3HWI + ArcSoft). 32-bit only (no lib64 twin); `hw_get_module("camera")` finds it via `ro.product.board=trinket`/`ro.board.platform=trinket` |
| mm-camera2 (vendor/lib, 32-bit) | `libmmcamera2_{mct,mct_shimlayer,sensor_modules,iface_modules,isp_modules,pproc_modules,imglib_modules,q3a_core,stats_modules,stats_algorithm,stats_lib,cpp_module,c2d_module,frame_algorithm,is,pp_buf_mgr}.so`, `libmmcamera_{csidtg,interface,imglib,dbg,faceproc,faceproc2,arcrtb_wrapper_lib,tuning,tuning_lookup,pdaf,pdafcamif,…}.so`, `libmmjpeg_interface`, `libmm-qcamera`, `libflash_pmic`, 21 `libactuator_*`, 48 `libchromatix_*` (most unused, D02) |
| ArcSoft (32-bit only) | `libarcsoft_{low_light_hdr,low_light_shot,singlecam_bokeh,beautyshot,hdr_detection,high_dynamic_range,dualcam_refocus_image}.so` NEEDed by camera.trinket.so; `libmmcamera_arcrtb_wrapper_lib` → `libarcsoft_dualcam_refocus_video`; 15 blobs, 88.6 MiB (r3_05) |
| Configs | `vendor/etc/camera/camera_config.xml` (5 `CameraModuleConfig`), `csidtg_camera.xml`, `csidtg_chromatix.xml`, `cameraconfig.txt`; chromatix XMLs for the 5 juniper sensors (+48 extras) |

**Sensors — 5 slots in `camera_config.xml` = 4 rear + 1 front** (matches spec 16+8+2+2 MP rear / 13 MP front, GSMchoice/DroidAfrica):

| ID | Pos | Sensor | EEPROM | Actuator | Flash | Chromatix | CSI |
|---|---|---|---|---|---|---|---|
| 0 | BACK | `s5k2p6sq` (16 MP, f/1.8, AF) | `s5k2p6sq` | `gt9769` | `pmic` | `s5k2p6sq_chromatix` | core 1, 4-lane |
| 1 | BACK_AUX | `gc2375h_jsl_depth` (2 MP depth) | — | — | — | `gc2375h_jsl_depth_chromatix` | core 0, 2-lane |
| 2 | FRONT | `s5k3l6` (13 MP) | `s5k3l6_p24s64e` | — | — | `s5k3l6_chromatix` | core 2, 4-lane |
| 3 | BACK_AUX | `gc8034_helitai` (8 MP wide) | `gc8034_helitai_bl24sa64` | — | `pmic` | `gc8034_helitai_chromatix` | core 2, 4-lane |
| 4 | BACK_AUX | `gc2375h_jsl_macro` (2 MP macro) | `gc2375h_jsl_macro_p24c64e` | — | — | `gc2375h_jsl_macro_chromatix` | core 0, lanes 0x18, ComboMode 1 |

Flash: PMIC flash `libflash_pmic.so` on ID0 + ID3. Kernel DT: sensor/eeprom/actuator/flash nodes live in **stock DTBO**
(`refs/_dtbo_trimmed.img`: `qcom,camera@0..4`, `qcom,eeprom@0,2,3,4`, `qcom,actuator@0`, `qcom,camera-flash@0`); base DTB
`07.dtb` has `cci@5c0c000`, VFE/CPP/JPEG bus and `pil_camera_mem`. Custom kernel defconfig keeps `CONFIG_MSM_CAMERA=y`,
`CONFIG_MSMB_CAMERA=y`, `CONFIG_MSM_CAMERA_SENSOR=y`, `CONFIG_MSM_CCI=y`, `CONFIG_LEDS_QPNP_FLASH_V2=y`.

## 2. Android 16 / crDroid 16 compatibility

**Verdict: A16 did NOT remove HIDL camera provider 2.4–2.7 — the framework still enumerates and drives it.** AIDL `ICameraProvider` is the
alternative path, and it is what LineageOS 23.2's SM6125 common tree uses for ginkgo/willow (not the stock HIDL provider).

- AOSP `android16-release` `frameworks/av/services/camera/libcameraservice/common/CameraProviderManager.cpp` (3654 lines): `initialize()` calls
  `tryToInitAndAddHidlProvidersLocked()` then `tryToAddAidlProvidersLocked()` (L221-245). HIDL discovery: `hwservicemanager`
  `listManifestByInterface(provider::V2_4::ICameraProvider::descriptor)` (L126) + `registerForNotifications("")`.
- `.../common/hidl/HidlProviderInfo.cpp` (1112 lines): `mMinorVersion = 4` base, then `castFrom` 2.5 / 2.6 / 2.7 (L130-160) → **2.4–2.7 all supported**.
  Device side `getCameraDeviceInterface_V3_x` + casts to 3.5/3.7. `hardware/interfaces/camera/provider/{2.4..2.7}` and `camera/device/{1.0,3.2..3.7}` still exist in `android16-release`.
- AIDL path: `tryToAddAidlProvidersLocked()` uses `getDeclaredInstances("android.hardware.camera.provider.ICameraProvider")`; service name
  `android.hardware.camera.provider.ICameraProvider/<instance>` (reference instance `internal/0`).
- Docs (source.android.com/docs/core/camera/camera3, fetched 2026-12): "For devices running Android 13 or higher, the camera framework includes support for AIDL
  camera HALs. The camera framework also supports HIDL camera HALs, however camera features added in Android 13 or higher are available only through the AIDL camera HAL interfaces."
- **VINTF FCM** (`hardware/interfaces/compatibility_matrices/`, android16-release): HIDL `camera.provider` 2.4-7 appears only in `compatibility_matrix.6.xml:166`
  and `.7.xml:176`. `8.xml`, `202404`, `202504` (A16), `202604` list **only AIDL** `android.hardware.camera.provider` v1-3. `5.xml` is a 7-line empty stub.
- **VINTF at runtime**: libvintf `CompatibilityMatrix::combine()` (L335-385): level == deviceLevel → `addAll` (required); higher levels → `addAllAsOptional`.
  Stock manifest `target-level="4"` ⇒ every A16 matrix (level ≥ 5) is optional; `HalManifest::checkCompatibility()` (L453-500) checks only sepolicy + kernel
  (no "extra device HAL" rejection; `checkUnusedHals` is a separate host/test check and sees the optional 6/7 entries). **No VINTF blocker** at target-level 4
  (nor at the A30s target-level-5 pattern). Stock manifest already declares camera 2.4 — hwservicemanager will accept the service.

So: stock vendor HIDL camera is accepted by A16 in principle, **but** it needs the system-side VNDK-29 libs stock keeps in `/system/lib{,64}/vndk-29`
(`android.hardware.camera.provider@2.4.so`, `camera.device@{1.0,3.2..3.5}.so`, `camera.common@1.0.so`, `camera.metadata@3.{2,3,4}.so`, `graphics.mapper@2.0.so`,
`hidl.allocator@1.0`, `hidl.memory@1.0`, `libcamera_metadata.so`, `libui.so`, `libhidlbase/transport.so`, `libtinyxml2.so`) — none in vendor (ls_system.txt:2329-2370, 3025-3064).
`camera.trinket.so` itself NEEDs: `libui, libcutils, libutils, libsync, libbinder, libion, libcamera_metadata, libhardware, libhidlbase, libhidltransport,
android.hidl.base@1.0, android.frameworks.displayservice@1.0` + vendor libs (`libmmcamera_interface, libmmjpeg_interface, libqdMetaData, libqservice, libmpbase, libhal_dbg, 7×libarcsoft`).

## 3. Options ranked

### Rank 1 — LineageOS 23.2 AIDL provider wrapper + stock juniper HAL module (recommended; this is what LOS 23.2 SM6125 does)
- `device/xiaomi/sm6125-common` `lineage-23.2` `common.mk:44-47`: `PRODUCT_PACKAGES += android.hardware.camera.provider-service_32.lineage camera.qcom`.
- Sources: `hardware/lineage/interfaces/camera/aidl/{provider,device}` (LineageOS `lineage-23.2`): AIDL `ICameraProvider/internal/0` + AIDL `ICameraDevice`;
  `CameraProvider.cpp:189-204` loads the HAL via `hw_get_module(CAMERA_HARDWARE_MODULE_ID)`; `checkCameraVersion()` accepts device HAL 1.0 / 3.2–3.6; rc registers
  `interface aidl android.hardware.camera.provider.ICameraProvider/internal/0`; VINTF fragment: `<hal format="aidl"><name>android.hardware.camera.provider</name><version>1</version><fqname>ICameraProvider/internal/0</fqname>`.
- `camera.qcom` = 32-bit `cc_library_shared` shim in `device/xiaomi/sm6125-common/camera/{Android.bp,camera.cpp}`: `dlopen("/vendor/lib/hw/camera.trinket.so")`,
  `dlsym("HMI")`, re-exports `HMI` (+ ginkgo-only logical-camera physical-ID patch when `camera_id==61`, inert on juniper IDs 0–4). Needed because `hw_get_module("camera")`
  tries `camera.<ro.hardware>.so` (ro.hardware=qcom) before `camera.trinket.so` (A16 `hardware/libhardware/hardware.c:64-68, 243-265`).
- ginkgo `proprietary-files.txt` ships ONLY the HAL module stack (camera.trinket.so, libmmcamera*, libchromatix*, libarcsoft*, libflash_pmic, configs) — **no**
  `android.hardware.camera.provider@2.4-service`, no `-impl/-legacy.so`, no `camera.device@*`, no `vendor.qti.hardware.camera.device@1.0.so` → stock HIDL provider is dropped.
- **Gap found**: crDroid's `crdroidandroid/android_hardware_lineage_interfaces` **`16.0` branch lacks `camera/`** (head 2025-07-12); the camera AIDL wrapper landed in
  LineageOS `lineage-23.2` in Aug 2025 → present in crDroid **17.0** tree. For crDroid 16: cherry-pick `camera/aidl` onto `hardware/lineage/interfaces` or vendor it locally
  in the device tree (e.g. `device/vsmart/juniper/camera/{provider,device}` + `PRODUCT_SOONG_NAMESPACES`), then add `android.hardware.camera.provider-service_32.lineage`.
- **Next step**: (1) confirm crDroid 16.0 build picks up `hardware/lineage/interfaces` 16.0 + add the `camera/aidl` sources; (2) add `camera.qcom` shim + packages to juniper device mk;
  (3) keep stock camera blobs from r3_05 (camera.trinket.so 32-bit, mmcamera/chromatix/arcsoft/actuator/flash, the 5 juniper sensor libs+XMLs+camera_config.xml);
  (4) remove/disable stock HIDL provider blobs (`bin/hw/android.hardware.camera.provider@2.4-service`, `etc/init/...rc`, `lib{,64}/android.hardware.camera.provider@2.4-*.so`,
  `lib{,64}/camera.device@*.so`, `lib{,64}/hw/android.hardware.camera.provider@2.4-impl.so`, `vendor.qti.hardware.camera.device@1.0.so`) so two providers do not fight over camera IDs;
  (5) sepolicy: `hal_camera_default` (stock A10 CIL compiles on A16, r3_06 Test A); carry ginkgo's `hal_camera_default.te` allows (hal_power, hal_configstore,
  hal_graphics_allocator, vendor_sysfs_kgsl, camera_persist_file, vendor_camera_prop…).
- **Device test checklist**: build-time: `android.hardware.camera.provider-service_32.lineage` + `vendor/lib/hw/camera.qcom.so` + `vendor/lib/hw/camera.trinket.so`
  (ELF32) in installed-files; AIDL `ICameraProvider/internal/0` in VINTF fragments; `vendor/etc/camera/camera_config.xml` + 5 chromatix XMLs. Boot: `getprop ro.hardware`,
  `ro.board.platform`, `ro.product.board`; `lshal | grep -i camera` (expect AIDL `ICameraProvider/internal/0`; if stock HIDL kept: `@2.4::ICameraProvider/legacy/0`);
  `service check media.camera`; `dumpsys media.camera` (device list, static metadata, provider name); `logcat -b all -d | grep -iE "CamPrvdr|CameraProviderManager|CameraService|QCamera2|QCamera3|mm-camera|arcsoft"`;
  `dmesg | grep -iE "cci|msm_camera|s5k|gc2375|gc8034|eeprom|gt9769|flash"`; `am start -a android.media.action.STILL_IMAGE_CAMERA`; check `avc: denied` in logcat for `hal_camera_default`;
  test all 5 IDs (0 main, 1 depth, 2 front, 3 wide, 4 macro), torch/flash, actuator focus.

### Rank 2 — Keep stock HIDL 2.4 provider as-is (option A)
Accepted by A16 (§2), zero new code, stock manifest/rc already declare it. Blockers: needs VNDK-29 system libs listed in §2 (crDroid 16 must ship them; LOS 23.2 ginkgo dropped
this path, so unproven) and keep all stock provider blobs (`provider@2.4-service`, `-impl.so`, `-legacy.so`, `-external.so`, `camera.device@*-impl.so`, `vendor.qti.hardware.camera.device@1.0.so`,
`libtinyxml2`?). Use only as a quick A/B sanity check if Rank 1 has trouble.

### Rank 3 — Xiaomi ginkgo/willow SM6125 camera HAL blobs (option B)
Same QCamera2/mm-camera2 generation + same trinket SoC; ginkgo blobs are newer (MIUI A11-era) and proven under LOS 23.2 AIDL wrapper. But ginkgo sensors differ
(imx582, s5kgm1, ov8856, ov13855, gc02m1, ov02a10, hi259, s5k4h7…), so only generic modules (`camera.trinket.so`, `libmmcamera2_*`, arcsoft) are candidates; juniper sensor libs,
chromatix, `camera_config.xml` would still have to match the newer stack's ABI. Fallback only if juniper stock camera.trinket.so misbehaves on A16 (ION/gralloc/qdMetaData).

### Rank 4 — Defer camera (first crDroid 16 boot without camera; `PRODUCT_NO_CAMERA` not needed, just no provider).

## 4. Risks / blockers

- **VNDK-29 / A10 vendor binaries**: stock camera HAL is 32-bit, A10-era, built against `/system/lib/vndk-29` (libui, libcutils, libion, libcamera_metadata, libhidlbase/transport,
  android.frameworks.displayservice@1.0, HIDL camera stubs). Vendor has no copy. crDroid 16 must provide them (VNDK-29 snapshot / compat libs) or Rank 1 fails at dlopen —
  `android.frameworks.displayservice@1.0.so` is a framework HIDL lib still in AOSP16 `frameworks/hardware/interfaces/displayservice/1.0`, but LOS/crDroid may not build it for 32-bit vendor.
- **crDroid 16.0 lacks `hardware/lineage/interfaces/camera`** (crDroid 17.0 has it) → must vendor/cherry-pick the AIDL provider + device sources.
- **32→64 bit / multilib**: camera stack is 32-bit only (`camera.trinket.so`, all mmcamera/arcsoft, provider `_32.lineage`); vendor must ship 32-bit libs, `ro.zygote=zygote64_32`.
- **Kernel/DT**: stock DTBO holds camera@0..4/eeprom/actuator/flash; keep dtbo stock. Custom kernel must keep CCI/VFE/CPP/pil_camera_mem in DTB; **R3-63 (juniper DTS) is still a TODO skeleton**
  → verify the custom DTB before blaming the HAL.
- **Sepolicy**: stock vendor CIL compiles on A16 with mapping/29.0 (r3_06 Test A); with prebuilt vendor sepolicy put new camera rules in system_ext/product dirs; `hal_camera_default`
  needs vendor_sysfs_kgsl, camera_persist_file, vendor_camera_prop, hal_power/graphics_allocator/configstore.
- **check_elf**: r3_05 draft has no `;DISABLE_CHECKELF`; camera HALs (camera.trinket.so etc.) NEED old VNDK/arcsoft libs → expect extract-utils check_elf flags; add `;DISABLE_CHECKELF` only to flagged camera lines (A30s does).
- **Duplicate providers**: never register stock HIDL 2.4 and AIDL `internal/0` at once (camera ID collision).
- **Flash/actuator/EEPROM**: `libflash_pmic` + `libactuator_gt9769` + `libmmcamera_*_eeprom` blobs and vendor sepolicy/props (camera_persist_file) must be present for torch/AF/calibration.

## 5. Sources

- Local: `E:\wsl\stock\tree\vendor\{build.prop,manifest.xml,etc\vintf\manifest.xml,etc\init\android.hardware.camera.provider@2.4-service.rc,etc\camera\camera_config.xml}`,
  `E:\wsl\stock\ls_{vendor,system}.txt`; WSL `/root/stock/vendor.img` (debugfs dumps: camera.trinket.so ELF32 `HMI`, NEEDED list); `agents_out/r3_05_blobs.md`, `r3_06_sepolicy.md`, `r3_04_stock_inventory.md`, `r3_11_sensors_misc.md`, `r3_15_media_drm.md`;
  `refs/_dtb_split/*.dtb` (dtc), `refs/_dtbo_trimmed.img`; `kernel_juniper/arch/arm64/configs/juniper_defconfig`; `agents_out/r3_63_juniper_dts.md` (skeleton).
- AOSP android16-release: `frameworks/av/services/camera/libcameraservice/common/CameraProviderManager.cpp`, `.../common/hidl/HidlProviderInfo.cpp`,
  `hardware/interfaces/camera/provider/`, `hardware/interfaces/camera/device/`, `hardware/interfaces/compatibility_matrices/compatibility_matrix.{5,6,7,8,202404,202504,202604}.xml`,
  `system/libvintf/{CompatibilityMatrix,VintfObject,HalManifest}.cpp`, `hardware/libhardware/hardware.c`.
- LineageOS `lineage-23.2`: `android_device_xiaomi_sm6125-common` (`common.mk`, `camera/{Android.bp,camera.cpp}`, `sepolicy/vendor/hal_camera_default.te`),
  `android_device_xiaomi_ginkgo` (`proprietary-files.txt`), `android_hardware_lineage_interfaces` (`camera/aidl/provider/{Android.bp,CameraProvider.cpp,service.cpp,*.rc,*.xml}`, `camera/aidl/device/`).
- crDroid: `android_hardware_lineage_interfaces` branches `16.0` (no camera/) and `17.0` (has camera/aidl).
- Docs/specs: source.android.com/docs/core/camera/camera3; GSMchoice + DroidAfrica Vsmart Joy 4 camera specs (16+8+2+2 MP rear, 13 MP front).
