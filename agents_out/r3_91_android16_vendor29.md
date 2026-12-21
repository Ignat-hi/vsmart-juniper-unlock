# R3-91 — Running crDroid 16 / Android 16 (LineageOS 23.2) system on stock Android 10 (API 29, VNDK 29) vendor — juniper (SM6125)

Status: DONE (filled 2026-12-21; host-only, no phone, no commit/push). Fresh replacement for R3-25.
Note: items marked "not verified"/"source reading" are analytic conclusions from A16 sources, not runtime tests.

## 0. TL;DR

1. **VNDK 29 is NOT shipped by Android 16.** A16 `packages/modules/vndk/apex/Android.bp` (android16-release) defines only `com.android.vndk.v30 … v34`; A15 had v29..v34. A16 GSI `build/make/target/product/gsi_release.mk` sets `PRODUCT_EXTRA_VNDK_VERSIONS := 30 31 32 33 34` (no 29) and `gsi/Android.bp` depends on vndk APEX v30..v34 only. Official doc: VNDK deprecated from A15; only VNDK APEXes for Android 14 and older are kept "to support existing vendor images".
2. **Consequences for the stock juniper vendor (ro.vndk.version=29, vendor manifest target-level=4, device matrix vendor-ndk 29):**
   - VINTF vendor-ndk: libvintf `checkVendorNdkCompatibility` looks up `<vendor-ndk><version>29</version>` in the *framework manifest* (assembled from `PROVIDED_VNDK_VERSIONS` = `PRODUCT_EXTRA_VNDK_VERSIONS`, i.e. 30–34) → error `Vndk version 29 is not supported. Supported versions in framework manifest are: [ 30 31 32 33 34]` → INCOMPATIBLE. Field report (OneUI8 GSI port): mismatch only → one-shot boot dialog "There's an internal problem with your device" (`Build.isBuildConsistent()` → `VintfObject.verifyBuildAtBoot()`), system still boots.
   - Linker (the hard blocker): A16 linkerconfig (`generator/variableloader.cc`) does `access("/apex/com.android.vndk.v" + ro.vndk.version)` → `PLOG(ERROR) "Unable to access VNDK APEX at path: /apex/com.android.vndk.v29"` and returns **without setting** `VNDK_SAMEPROCESS/CORE_LIBRARIES_VENDOR`, `LLNDK_LIBRARIES_VENDOR`, `PRIVATE_LLNDK_LIBRARIES_VENDOR`, `SANITIZER_DEFAULT_VENDOR` → vendor namespace requires only Bionic links (libc/libm/libdl/libdl_android) → vendor binaries needing LLNDK/VNDK libs (liblog, libutils, libhidlbase…) cannot load. (Derived from A16 source, **not runtime-verified**.)
   - VINTF FCM: stock device manifest is `target-level="4"`; A16 ships matrices 5 (empty deprecated stub), 6, 7, 8, 202404, 202504, 202604 — **no level-4 matrix**. On deviceLevel 4 the combined framework matrix gets only optional HALs and **no sepolicy ranges** → `HalManifest::checkCompatibility` fails with `Sepolicy version 29.0 doesn't satisify the requirements.`; `check_vintf`'s `checkDeprecation` additionally errors `Cannot find framework matrix at FCM version 4. Looked in: …`. (Source reading; not runtime-verified.)
3. **HIDL in A16**: infrastructure stays (hwservicemanager, libhidl, hwbinder, HIDL HAL dirs), but new Android 16 launches (FCM 202504) are **100 % AIDL** (87 AIDL, 0 HIDL). Legacy matrices keep HIDL mandatory: FCM 8 (Android 14) has 11 HIDL HAL families (audio 6.0/7.0-1, audio.effect 6.0/7.0, bluetooth 1.0-1, graphics.mapper 2.1/3.0, media.c2 1.0-2, media.omx 1.0, renderscript 1.0, soundtrigger 2.3, tetheroffload config 1.0/control 1.1); FCM 6 (Android 12) is still mostly HIDL. A16 framework clients: health keeps HIDL 2.0/2.1 path (`HealthServiceWrapperHidl`), lights has HIDL fallback, USB gadget references `android.hardware.usb.gadget@1.0::IUsbGadget`, thermal still imports HIDL V1_0/V1_1 types; **vibrator is AIDL-only** in A16 (`VibratorController` imports only `android.hardware.vibrator.IVibrator`). Stock juniper HIDL HALs (audio@5.0, vibrator@1.0, light@2.0, health@2.0, power@1.0, usb@1.0, keymaster@4.0, gatekeeper@1.0, fingerprint@2.1, sensors@1.0, wifi@1.3, radio@1.2/1.4, gnss@1.1, bluetooth@1.0) do not satisfy any A16 matrix level ≥6 as-is (audio 5.0 < 6.0 minimum).
4. **Real-world SM6125 A14–A16 ROMs (LOS 22.2/23.x/24.0 ginkgo/willow/laurel_sprout, crDroid 16 for realme r5x, FloppyBuilds cr-16 ginkgo) all REBUILD vendor from source** (blobs + qcom-caf + device/qcom/sepolicy_vndr legacy-um); no public tree keeps a stock Android-10 vendor image. Pattern: `PRODUCT_SHIPPING_API_LEVEL := 28`, no `BOARD_VNDK_VERSION`, manifest target-level 7, `DEVICE_MATRIX_FILE := hardware/qcom-caf/common/compatibility_matrix.xml`, `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS := false`, BPF version override, no-GCC kernel. r5x adds `BOARD_SHIPPING_API_LEVEL := 30` in the `# VNDK` block.
5. **juniper checklist (if building crDroid 16)**: `PRODUCT_SHIPPING_API_LEVEL := 29`; do **not** set `BOARD_VNDK_VERSION` (A16 `build/core/config.mk` clears it) nor `TARGET_VNDK_VERSION` (does not exist in AOSP); `TARGET_USES_PREBUILT_VENDOR_SEPOLICY := true` only if the vendor image stays stock (R3-06 Option B) — otherwise omit; never ship stock A10 product_sepolicy (fails, R3-06 Test B); ship own device manifest/matrix (target-level 7 or 202504, qcom-caf matrices) and never keep vendor-ndk 29; set `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS := false` (default becomes true at shipping API ≥ 29); add system_ext, drop csc; 32-bit zygote; `ro.vndk.version=29` cannot be honored by A16 → vendor must be B8 (VNDK 30) or source-rebuilt.
6. **Verdict**: stock-A10-vendor + A16 system is not viable without replacing the vendor base (B8 Android 11 vendor = VNDK 30, target-level 4 still needs a device manifest override) or rebuilding vendor from source (the LOS sm6125-common way).

## 1. Inputs: stock juniper VINTF / VNDK facts (local evidence)

| item | stock value | source |
|---|---|---|
| vendor manifest | `type="device" target-level="4"`, all HIDL (90 HAL names), `<sepolicy><version>29.0</version></sepolicy>` | `device_tree_extracted/configs/vendor_vintf_manifest.xml` (R3-04 §2) |
| vendor device matrix | `<vendor-ndk><version>29</version></vendor-ndk>`, `<system-sdk><version>29</version></system-sdk>`, requires framework HIDL: `android.frameworks.schedulerservice@1.0`, `android.frameworks.sensorservice@1.0`, `android.hidl.allocator@1.0` IAllocator/ashmem, `android.hidl.manager@1.0` IServiceManager/default, `android.hidl.memory@1.0` IMapper/ashmem, `android.hidl.token@1.0` ITokenManager/default, `android.system.wifi.keystore@1.0`, optional `vendor.qti.hardware.sigma_miracast` | `device_tree_extracted/configs/vendor_vintf_compatibility_matrix.xml` |
| vendor build prop | `ro.vndk.version=29` (in `/vendor/default.prop`), `ro.zygote=zygote64_32` | R3-04 §1, §5.5 |
| stock system VNDK | `/system/lib64/vndk-29` (216 libs), `vndk-sp-29` (36 libs), `/system/etc/ld.config.29.txt` | R3-04 §4.2–4.3 |
| vendor sepolicy | `plat_sepolicy_vers.txt` = `29.0`; `vendor_sepolicy.cil` (6,973 lines); `plat_pub_versioned.cil`; `precompiled_sepolicy` (v30 binary, hash mismatch on A16 → ignored) | R3-06 §1 |
| sepolicy on A16 | vendor CIL compiles with A16 secilc v30 via mapping/29.0 (Test A PASS, exit 0, 1,048,746 B); stock A10 `product_sepolicy.cil` FAILS against A16 plat (Test B) | `r3_06_sepolicy.md` §3.4 |
| vendor HAL versions (required at level 4) | audio 5.0, audio.effect 5.0, fingerprint 2.1, gatekeeper 1.0, allocator 2.0/3.0, composer 2.1–3, mapper 2.1/3.0, health 2.0, keymaster 3.0/4.0; plus the rest of the 90 listed HALs (vibrator 1.0, light 2.0, power 1.0, usb 1.0, thermal 1.0, sensors 1.0, wifi 1.3, radio 1.2/1.4, gnss 1.1, bluetooth 1.0, drm 1.0–1.2, memtrack 1.0, neuralnetworks 1.2, secure_element 1.0, soundtrigger 2.1, tetheroffload 1.0, wifi.hostapd 1.1, wifi.supplicant 1.2, …) | R3-04 §2.2 |
| partitions | dynamic super 4,831,838,208 B; group `qti_dynamic_partitions`; logical `system vendor product csc` (no system_ext/odm); `csc` dropped, `system_ext` added only in B8 | `device_tree_juniper/BoardConfig.mk:74-78`, R3-04 §5.1, R3-39, R3-50 |
| B8 OTA (Android 11, SDK 30) | `ro.vndk.version=30`; vendor manifest v2.0, **target-level 4** (91 entries); AIDL power/light/vibrator; composer 2.4, alloc 4.0; `system_ext` new (`/system/system_ext`), `csc` gone; `com.android.vndk.current.apex` 113 MB; kernel 4.14.190 | `r3_39_b8_ota.md` §3.5–3.6 |
| kernel | 4.14.117 (stock), B8 4.14.190 | R3-02, R3-39 |

Note: the stock vendor manifest and matrix XML are the *source* files in `device_tree_extracted/configs/`; the vendor image also has `/vendor/etc/vintf/{manifest,manifest/*}.xml` fragments and `/vendor/manifest.xml` (R3-04 §2.1).

## 2. VNDK lifecycle in Android 15 / 16

### 2.1 Official position (docs)
- source.android.com/docs/core/architecture/vndk (updated 2026-12-16): **VNDK deprecated starting Android 15**; former VNDK libs move to vendor/product; removed in A15: the VNDK APEX, `ro.vndk.version`/`ro.product.vndk.version` when vendor/product are built for A15, `TARGET_VNDK_USING_CORE_VARIANT`, `use_vndk_as_stable`, vendor snapshot; exception kept: *"VNDK APEXes with VNDK version 14 or lower … required to support existing vendor images"*; LL-NDK is not part of VNDK. (A15 release notes: "Android 15 deprecates VNDK".)
- source.android.com/docs/core/architecture/vintf/match-rules ("VNDK version matches"): *"If the device compatibility matrix does have a `<vendor-ndk>` tag, a `<vendor-ndk>` entry with a matching `<version>` is looked up from the set of VNDK vendor snapshots that's provided by the framework in the framework manifest. If such an entry doesn't exist, there's no match. If … does exist, the set of libraries enumerated in the device compatibility matrix must be a subset of …"*; no `<vendor-ndk>` tag → always a match.

### 2.2 What A16 actually ships (code, android16-release)
- `packages/modules/vndk/apex/Android.bp`: `apex_vndk` modules `com.android.vndk.v34, v33, v32, v31, v30` only (lines 40–70). A15 (`android15-release`) list was v29..v34; A14 had v29..v33.
- A16 `build/make/target/product/gsi_release.mk` (repo `platform/build`, path `target/product/gsi_release.mk`):
  ```
  # Support additional VNDK snapshots
  PRODUCT_EXTRA_VNDK_VERSIONS := \
      30 \
      31 \
      32 \
      33 \
      34 \
  ```
  and `PRODUCT_SHIPPING_API_LEVEL := 34`. `target/product/gsi/Android.bp` `gsi_release` deps list `com.android.vndk.v30..v34` only. (The dir also carries `28.txt … 34.txt`, `current.txt` — VNDK/LLNDK library-list text files, `vndk_lib_lists` filegroup — but no v29 APEX and no v29 libs are built into the GSI.)
- `target/product/gsi/init.gsi.rc`: `import /system/system_ext/etc/gsi/init.vndk-${ro.vndk.version:-nodef}.rc`; `init.vndk-nodef.rc` = `on early-init: exec - root -- /system/bin/reboot bootloader` (reboots if `ro.vndk.version` is not defined on a GSI boot).
- How the framework manifest advertises vendor-ndk: `build/soong/android/vintf_data.go:109` passes `PROVIDED_VNDK_VERSIONS="$(ExtraVndkVersions)"` (from product var `PRODUCT_EXTRA_VNDK_VERSIONS`) when assembling the **system_ext manifest** (`/system_ext/etc/vintf/manifest.xml`); `system/libvintf/AssembleVintf.cpp:610` appends `<vendor-ndk><version>V</version></vendor-ndk>` per entry. Default `system_ext_manifest.default.xml` is an empty `<manifest>`; `system_ext_manifest.default.xml` installs the entries only when `PRODUCT_EXTRA_VNDK_VERSIONS` is set.
- Device side: `AssembleVintf.cpp:718-731` reads env `REQUIRED_VNDK_VERSION` (from `BOARD_VNDK_VERSION`) and writes/validates `<vendor-ndk><version>` in the device compatibility matrix: *"Hard-coded `<vendor-ndk>` version in device compatibility matrix (…), 'X', does not match value inferred from BOARD_VNDK_VERSION 'Y'"*.
- `build/make/core/config.mk:1308-1313` (A16): `ifdef BOARD_VNDK_VERSION → BOARD_VNDK_VERSION=` and `ifdef PLATFORM_VNDK_VERSION → PLATFORM_VNDK_VERSION=` — **the variable is silently cleared**; no VNDK build logic uses it. `core/board_config.mk` only checks `PRODUCT_EXTRA_VNDK_VERSIONS` against `prebuilts/vndk/v<N>/*/Android.bp` (function `check_vndk_version`); A16 `prebuilts/vndk` manifest has v30..v34 only (A15 had v29..v34). `core/main.mk:996` adds `com.android.vndk.v$(v)` to PRODUCT_PACKAGES per `PRODUCT_EXTRA_VNDK_VERSIONS`.
- Note: the stock A10 `ro.vndk.version=29` is read by linkerconfig and libvintf at runtime; nothing in the A16 system image provides `/apex/com.android.vndk.v29`.

### 2.3 Linker namespace consequences (A16 `system/linkerconfig`, source read)
`generator/variableloader.cc` (A16, cloned to WSL `/root/lc16`):
```cpp
void LoadVndkLibraryListVariables(root, vndk_version, partition) {
  if (vndk_version == "") return;
  const std::string vndk_path = root + "/apex/com.android.vndk.v" + vndk_version;
  if (::access(vndk_path.c_str(), F_OK) != 0) {      // <-- v29 → ENOENT
    PLOG(ERROR) << "Unable to access VNDK APEX at path: " << vndk_path;
    return;                                          // no Variables::AddValue
  }
  … vndksp.libraries.<v>.txt / vndkcore.libraries.<v>.txt / vndkprivate.libraries.<v>.txt …
}
void LoadLlndkLibraryListVariables(root, vndk_version, partition) {
  if (vndk_version == "") { … /system/etc/llndk.libraries.txt … }
  else { vndk_path = root + "/apex/com.android.vndk.v" + vndk_version;
         if (access(...) != 0) { PLOG(ERROR) << "Unable to access VNDK APEX at path: " << vndk_path; return; }
         … llndk.libraries.<v>.txt + vndkprivate.libraries.<v>.txt … }
}
```
- `LoadLibraryListVariables(root)` calls both for `GetVendorVndkVersion()` (from `ro.vndk.version`) and product version (`ro.product.vndk.version`); with vendor = 29 the access fails → **none of** `VNDK_SAMEPROCESS_LIBRARIES_VENDOR`, `VNDK_CORE_LIBRARIES_VENDOR`, `LLNDK_LIBRARIES_VENDOR`, `PRIVATE_LLNDK_LIBRARIES_VENDOR`, `SANITIZER_DEFAULT_VENDOR` get set.
- Namespace builders (`contents/namespace/vendordefault.cc`, `vndk.cc`, `system_links.cc`):
  - `BuildVendorDefaultNamespace`: `AddRequires(LLNDK_LIBRARIES_VENDOR)` (empty); if `IsVendorVndkVersionDefined()` → `GetLink("vndk").AddSharedLib({VNDK_SAMEPROCESS_LIBRARIES_VENDOR, VNDK_CORE_LIBRARIES_VENDOR})` (empty); search paths `/odm/${LIB}`, `/vendor/${LIB}`, `/vendor/${LIB}/hw`, `/vendor/${LIB}/egl`.
  - `BuildVndkNamespace` (vendor vndk ns): `/odm/${LIB}/vndk-sp`, `/vendor/${LIB}/vndk-sp`, `/vendor/${LIB}/vndk`, `/apex/com.android.vndk.v${VENDOR_VNDK_VERSION}/${LIB}` (missing dir), `AddLlndkLibraries` (empty list), permitted path `/apex/com.android.vndk.v29/${LIB}/hw`.
  - `AddStandardSystemLinks`: every namespace always links `system` ns with bionic only: `libc.so, libdl.so, libdl_android.so, libm.so`.
- **Net effect** (from source, not runtime-verified): with `ro.vndk.version=29` and no v29 APEX, vendor processes can only resolve the four Bionic libs from `system`; any vendor binary needing LLNDK libs (`liblog.so`, `libutils.so`, `libcutils.so`, `libhidlbase.so`, `libbase.so`, `libz.so`, …) or VNDK-29 libs fails at load with "library … not found" / namespace errors. Since vendor init/HALs are all dynamically linked to these, a stock-A10 vendor under an A16 system should fail at early boot — this is the fundamental blocker, independent of VINTF paper checks.
- Also: `ro.vndk.version=29` itself lives in `/vendor/default.prop`; a system-side property override cannot remove it from the vendor partition (no runtime test attempted).

### 2.4 VINTF checks in A16 libvintf (android16-release source, `system/libvintf`)
- `HalManifest::checkCompatibility` (HalManifest.cpp:453): framework manifest vs device matrix → `checkVendorNdkCompatibility` + `checkSystemSdkCompatibility`; device manifest vs framework matrix → sepolicy range match (`for range in mat.framework.mSepolicy.sepolicyVersions(): range.supportedBy(device.mSepolicyVersion)`) + kernel requirement check (host only).
  - vendor-ndk miss error: `Vndk version 29 is not supported. Supported versions in framework manifest are: [ 30 31 32 33 34]` (exact list = whatever `PRODUCT_EXTRA_VNDK_VERSIONS` of the build; AOSP GSI = 30..34).
  - system-sdk error: `The following System SDK versions are required by device compatibility matrix but not supported by the framework manifest: [...]. Supported versions are: [...]`.
  - sepolicy error: `Sepolicy version 29.0 doesn't satisify the requirements.` [sic]
- Matrix combining (`VintfObject::getCombinedFrameworkMatrix` → `CompatibilityMatrix::combine(deviceLevel, kernelLevel, …)`): matrix at `level == deviceLevel` added with `addAll` (incl. sepolicy/vendor-ndk/avb); higher levels `addAllAsOptional` (HALs optional, **sepolicy/avb ignored**); lower levels only kernels. No level-4 fragment in A16 ⇒ for a target-level-4 device the combined matrix has **(a) only optional HALs and (b) no sepolicy ranges** ⇒ `Sepolicy version 29.0 doesn't satisify the requirements.` is the first checkCompatibility error (source-derived).
- `VintfObject::checkDeprecation` (run by `check_vintf`, and by `vintf` shell): `VintfObject.cpp:1021` → `Cannot find framework matrix at FCM version 4. Looked in:\n    /system/etc/vintf/compatibility_matrix.5.xml …` (NAME_NOT_FOUND).
- Where the sepolicy ranges come from on device: `build/core/config.mk:869-888` — `PLATFORM_SEPOLICY_VERSION := $(BOARD_API_LEVEL)`, `PLATFORM_SEPOLICY_COMPAT_VERSIONS := 29.0 30.0 31.0 32.0 33.0 34.0` (+202404/202504 conditionally); `assemble_vintf` injects them into the framework matrices (AssembleVintf.cpp:762-786) — so **sepolicy 29.0 is still accepted by A16**, consistent with R3-06 Test A.
- system-sdk 29 is still accepted: `build/core/version_util.mk:176-191` — `PLATFORM_SYSTEMSDK_MIN_VERSION := 29` ⇒ `PLATFORM_SYSTEMSDK_VERSIONS := 29..36`.
- On-device fallout of an INCOMPATIBLE VINTF check (field report, device running an Android-16-based GSI with vendor VNDK 34 vs a framework manifest declaring only 33): `adb shell vintf` prints `Framework HAL Manifest <==> Device Compatibility Matrix? INCOMPATIBLE, Vndk version 34 is not supported. Supported versions in framework manifest are: [ 33]` and `VintfObject::checkCompatibility? INCOMPATIBLE, …`; `ActivityManagerService.showSystemReadyErrorDialogsIfNeeded()` → `Build.isBuildConsistent()` → `VintfObject.verifyBuildAtBoot()` false → one-shot dialog "There's an internal problem with your device"; otherwise the device boots and 36 vendor processes ran (doc: https://github.com/Nekover2/OneUI8-Tablet-GSI/blob/main/docs/bug-13-vintf-vndk.md). In that report the libraries were present in the image; for VNDK 29 on A16 they are not, so the linker consequence (§2.3) applies on top.

### 2.5 A16 FCM matrix files (hardware/interfaces/compatibility_matrices, android16-release)
| file | level | HIDL HALs | AIDL HALs | notes |
|---|---:|---:|---:|---|
| compatibility_matrix.5.xml | 5 | – | – | 7 lines, empty stub; comment: "Android R FCM has been deprecated, but this file is kept to help manage the android11-5.4 kernel config requirements…" |
| compatibility_matrix.6.xml | 6 | 57 | 22 | Android 12 |
| compatibility_matrix.7.xml | 7 | 45 | 50 | Android 13 |
| compatibility_matrix.8.xml | 8 | 11 | 74 (+1 native) | Android 14 |
| compatibility_matrix.202404.xml | 202404 | 0 | 82 | Android 15 (vendor API 202404) |
| compatibility_matrix.202504.xml | 202504 | 0 | 87 (+1 native) | Android 16 (matches `sdk-to-vendor-api-level(36)`) |
| compatibility_matrix.202604.xml | 202604 | 0 | 87 (+1 native) | next release |
| compatibility_matrix.4.xml | — | — | — | **absent** |
The source XML has no `<sepolicy>` / `<avb>` / `<vendor-ndk>` blocks; sepolicy ranges are injected at build by `assemble_vintf` (§2.4).

## 3. HIDL support in Android 16

### 3.1 Infrastructure still present (android16-release)
- `system/hwservicemanager` exists, incl. `hwservicemanager.xml` (framework manifest fragment) declaring `android.hidl.manager@1.2 IServiceManager/default` and `android.hidl.token@1.0 ITokenManager/default`, both `max-level="8"`.
- `system/libhidl/vintfdata/manifest.xml` (framework manifest source) declares: `android.hidl.memory@1.0` (passthrough, max-level 8), `android.frameworks.displayservice@1.0` (max-level 6), `android.frameworks.schedulerservice@1.0` (max-level 5), `android.frameworks.sensorservice` (AIDL 1 + HIDL 1.0, max-level 8), `android.system.net.netd@1.1` (max-level 7), `android.system.wifi.keystore@1.0` (max-level 7), `netutils-wrapper 1.0`.
- `base_system_ext.mk` still packages `android.hidl.allocator@1.0-service` and `android.hidl.memory@1.0-impl`.
- `hardware/interfaces/*` still contains HIDL HAL source dirs (vibrator 1.0–1.3, health 2.0/2.1, power 1.0–1.3, light 2.0, usb 1.0–1.3, thermal 1.0–2.0, keymaster 3.0/4.0/4.1, gatekeeper 1.0, sensors 1.0–2.1, gnss, nfc, wifi, bluetooth, fingerprint 2.1–2.3, dumpstate, drm, camera (empty), …). `hardware/interfaces/rebootescrow` and `security/keymint` are AIDL only.
- `max-level="N"` on a framework manifest HAL = the entry is only offered to devices whose manifest target-level ≤ N (filtered by `VintfObject::filterHalsByDeviceManifestLevel`).

### 3.2 What A16 requires — the FCM matrices (see §2.5 census)
- **FCM 202504 (Android 16 launch, new devices): 0 HIDL HALs, 87 AIDL.** New hardware must be AIDL.
- **FCM 8 (Android 14, "upgrade" level) HIDL survivors (11 families)** — still required/allowed as HIDL: `android.hardware.audio@6.0, 7.0-1`; `android.hardware.audio.effect@6.0, 7.0`; `android.hardware.bluetooth@1.0-1`; `android.hardware.graphics.mapper@2.1, 3.0`; `android.hardware.media.c2@1.0-2`; `android.hardware.media.omx@1.0`; `android.hardware.renderscript@1.0`; `android.hardware.soundtrigger@2.3`; `android.hardware.tetheroffload.config@1.0`; `android.hardware.tetheroffload.control@1.1`.
  At FCM 8 the following are **AIDL-only** (no HIDL alternative in the matrix): health@1-2, thermal@1, power@4, light@2, vibrator@1-2, usb@1-2, gatekeeper@1, keymint@1-3, secureclock/sharedsecret/authsecret, rebootescrow@1, dumpstate, fingerprint@3-4, gnss@2-3, nfc, radio.*@2, sensors@2, wifi@1, wifi.hostapd@1, wifi.supplicant@2, graphics.allocator@1-2, graphics.composer3@2, memtrack@1, …
- **FCM 6 (Android 12) still HIDL** for: audio@6.0/7.0, audio.effect@6.0/7.0, camera.provider@2.4-7, keymaster@4.0, radio@1.6/1.2, radio.config@1.1/1.3, health@2.1, thermal@2.0, usb@1.0-3, wifi@1.3-5, sensors@1.0/2.0-1, gnss@2.0-1, nfc@1.2, graphics.allocator/mapper/composer (HIDL), gatekeeper@1.0, drm@1.3-4, dumpstate@1.1, soundtrigger@2.3, bluetooth@1.0-1, bluetooth.audio@2.0-1, media.c2/omx, neuralnetworks@1.0-3, secure_element@1.0-2, weaver@1.0; AIDL at FCM 6: power@1-2, power.stats, health.storage, security.keymint@1, secureclock, sharedsecret, rebootescrow, oemlock, authsecret, light@1, memtrack@1, vibrator@1-2, weaver@1, neuralnetworks, identity, gnss, biometrics.fingerprint, biometrics.face.
- FCM 7 (Android 13) sits between (45 HIDL / 50 AIDL).

### 3.3 Framework-side HIDL clients in A16 (Java source, `frameworks/base` android16-release)
- **health**: `HealthServiceWrapper` still wires `HealthServiceWrapperHidl`; `HealthServiceWrapperHidl` imports `android.hardware.health.V2_0.IHealth` (HIDL 2.0/2.1 path alive); `BatteryService` imports AIDL `android.hardware.health.HealthInfo` + `V2_1.BatteryCapacityLevel`.
- **lights**: `LightsService` uses AIDL `android.hardware.light.ILights` when `mVintfLights != null`, otherwise dump path prints "Service: hidl" (HIDL fallback branch still present).
- **vibrator**: `VibratorController` imports only AIDL `android.hardware.vibrator.IVibrator` → **HIDL vibrator@1.0 is no longer consumed** by the A16 framework.
- **USB**: `services/usb/java/com/android/server/usb/UsbDeviceManager.java` still references the HIDL gadget service string `"android.hardware.usb.gadget@1.0::IUsbGadget"` (line 2290) and imports `android.hidl.manager.V1_0.IServiceNotification` → HIDL gadget path exists alongside AIDL.
- **thermal**: `services/core/java/com/android/server/power/ThermalManagerService.java` imports AIDL `android.hardware.thermal.IThermal` / `IThermalChangedCallback` and HIDL types `android.hardware.thermal.V1_0.ThermalStatus`, `V1_0.ThermalStatusCode`, `V1_1.IThermalCallback` (mixed; AIDL primary).
- Not checked (not verified): exact A16 client behaviour for fingerprint, gnss, nfc, sensors, radio (their services live in mainline modules / different dirs; A16 FCM 8 lists them as AIDL).

### 3.4 Stock juniper HALs vs A16 matrices (what would still work as HIDL)
| stock juniper HAL | stock ver | A16 state |
|---|---|---|
| audio / audio.effect | 5.0 HIDL | **below minimum**: every A16 legacy matrix (6+) requires audio@6.0/7.0 HIDL (202504: AIDL audio.core/effect) → incompatible as-is |
| vibrator | 1.0 HIDL | FCM 8 requires AIDL vibrator@1-2; A16 `VibratorController` AIDL-only and AIDL vibrator service is provided by the **system** (mainline) — vendor 1.0 HIDL unused |
| light | 2.0 HIDL | FCM 8 AIDL light@2; A16 `LightsService` has a HIDL fallback path (unverified whether it reaches HIDL light 2.0 on device) |
| health | 2.0 HIDL | FCM 8 AIDL health@1-2; A16 still has `HealthServiceWrapperHidl` (2.0/2.1) → probably works via HIDL fallback (unverified) |
| power | 1.0 HIDL | FCM 8 AIDL power@4; A16 power HAL is an AIDL mainline implementation |
| usb | 1.0 HIDL | FCM 8 AIDL usb@1-2; HIDL gadget string still referenced in UsbDeviceManager |
| keymaster / gatekeeper | 4.0 / 1.0 HIDL | FCM 8 AIDL keymint@1-3 / gatekeeper@1 → HIDL not in matrix; FBE depends on them (R3-64) → migration to keymint/gatekeeper AIDL needed (LOS sm6125-common ships device sepolicy for fingerprint/tee etc.) |
| fingerprint | 2.1 HIDL | FCM 8 AIDL fingerprint@3-4; A16 client not verified |
| sensors / gnss / nfc / radio / wifi / bluetooth / drm / memtrack / neuralnetworks / camera.provider 2.4 / soundtrigger 2.1 / tetheroffload 1.0 | HIDL | FCM 8: sensors@2, gnss@2-3, nfc, radio.*@2, wifi@1 AIDL; bluetooth 1.0 HIDL survives; camera.provider HIDL dropped from FCM 8 (202504: AIDL camera); etc. |
| `vendor.qti.*`, `vendor.vin.vTzService` etc. | HIDL/native vendor HALs | vendor-specific; not in framework matrices (must be added to a device compatibility matrix / DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE if checked — cf. LOS's xiaomi_framework_compatibility_matrix.xml) |
**Bottom line for HIDL**: HIDL is not removed in A16, but the stock A10 set is a poor match: audio 5.0 is below the minimum of every A16 legacy matrix, and several HALs the A16 framework now consumes only via AIDL (vibrator at least; likely fingerprint/gnss/nfc/sensors/radio/keymint/gatekeeper) would simply be ignored.

## 4. Real-world examples: A14–A16 ROMs on A10-era SM6125 devices

**Premise correction**: there is **no public SM6125 device tree that keeps a stock Android-10 vendor image**. All A14–A16 trees for ginkgo/willow/laurel_sprout/sm6125-common/r5x **rebuild the vendor partition from source** (vendor blobs + `hardware/qcom-caf`, `device/qcom/sepolicy_vndr`, device vendor sepolicy) and only reuse the stock *blobs*. What they do keep from the A10 era is the *device shipping API level* and the old kernel (4.14), handled with explicit VINTF/BPF overrides. Evidence gathered live from GitHub API this session (`r3_81_sm6125_devices.md` has the branch survey).

### 4.1 LineageOS `sm6125-common` + ginkgo/willow/laurel_sprout (branches …22.2, 23.0, 23.1, 23.2, **24.0**)
- `LineageOS/android_device_xiaomi_ginkgo`, `_laurel_sprout` (and `_willow` via common): branches lineage-17.1/18.1/19.1/20/22.2/23.0/23.1/23.2/24.0. `LineageOS/android_device_xiaomi_sm6125-common` same branch set.
- `PRODUCT_SHIPPING_API_LEVEL := 28` in ginkgo/laurel device mk; **no `BOARD_VNDK_VERSION`** anywhere.
- `BoardConfigCommon.mk` (ginkgo, 23.2): `DEVICE_MATRIX_FILE += hardware/qcom-caf/common/compatibility_matrix.xml`; `DEVICE_MANIFEST_FILE += hardware/qcom-caf/sm8150/media/conf_files/sm6150/c2_manifest.xml` and `$(COMMON_PATH)/manifest.xml`; `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE += hardware/qcom-caf/common/vendor_framework_compatibility_matrix.xml hardware/xiaomi/vintf/xiaomi_framework_compatibility_matrix.xml`.
- `sm6125-common/manifest.xml` @lineage-23.2: `<manifest version="2.0" type="device" target-level="7">` (Android 13 level, not 202504).
- `sm6125-common/common.mk`: `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS := false`.
- `sm6125-common` @lineage-23.2 commits vs 22.2 (what an A16 port had to do): "Set FCM level to 7"; "Disable PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS (* Until we fix kernel)"; "Override kernel BPF version" / "Bump kernel BPF version override to 5.10.239"; "Remove vendor/lineage device framework matrix inclusion"; "Update some soong config variables to bool type"; "Compile the kernel without GCC".
- These trees build vendor from source: `BoardConfigVendor.mk` + vendor blobs under `vendor/xiaomi/*`, `device/qcom/sepolicy_vndr` (legacy-um), `hardware/qcom-caf/*` display/audio/media.

### 4.2 crDroid official (crdroidandroid)
- `android_device_xiaomi_ginkgo`: branches 10.0 … 15.0 (no 16.0); `android_device_xiaomi_sm6125-common`: 15.0 only.
- **crDroid 16.0 exists for realme 5 `r5x` (SM6125)**: `crdroidandroid/android_device_realme_r5x` @16.0. `device.mk`: `PRODUCT_SHIPPING_API_LEVEL := 28`, `# VNDK` block with `BOARD_SHIPPING_API_LEVEL := 30`, `PRODUCT_USE_DYNAMIC_PARTITIONS := true`, no `BOARD_VNDK_VERSION`; super group `r5x_dynpart`, partitions `odm product system system_ext vendor`. `BoardConfig.mk`: `DEVICE_MATRIX_FILE := hardware/qcom-caf/common/compatibility_matrix.xml`; `DEVICE_MANIFEST_FILE += $(DEVICE_PATH)/configs/manifests/manifest.xml` + `c2_manifest.xml`; `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE += device_framework_compatibility_matrix.xml hardware/qcom-caf/common/vendor_framework_compatibility_matrix.xml …_legacy.xml`. (Manifest `target-level` inside r5x `manifest.xml` not fetched — not verified.)
- Community crDroid 16 for ginkgo: `FloppyBuilds/android_device_xiaomi_ginkgo` @cr-16 (from R3-81).

### 4.3 What this means for a stock-vendor strategy
- None of these projects tried stock-A10-vendor + A16 system; they all carry a vendor built from blobs. That is consistent with §2.3: no A16 system can serve `ro.vndk.version=29` vendor processes.
- The nearest "vendor base upgrade" option in our data is the **B8 Android 11 OTA** (R3-39): `ro.vndk.version=30` (A16 still ships `com.android.vndk.v30`), AIDL power/light/vibrator, composer 2.4, alloc 4.0, `system_ext`; but its vendor manifest is still `target-level="4"`, so a device-tree-provided manifest/matrix (target-level ≥ 5, e.g. 7 like LOS) would still be needed, plus the stock A11 vendor HAL set must satisfy that matrix (unverified whether B8's HAL versions do).

## 5. Concrete checklist for juniper device tree (crDroid 16 / LOS 23.2)

### 5.1 Variables: what exists in A16 and what does nothing
| variable | verdict | evidence |
|---|---|---|
| `TARGET_VNDK_VERSION` | **does not exist in AOSP** — not a build variable (grep of build/core + soong: no such symbol). Do not set. | A16 `build/core`, `build/soong` |
| `BOARD_VNDK_VERSION` | **silently cleared** in A16: `core/config.mk:1308-1311` (`ifdef BOARD_VNDK_VERSION → BOARD_VNDK_VERSION=`; same for PLATFORM_VNDK_VERSION). Still referenced in an `assemble_vintf` error message as env `REQUIRED_VNDK_VERSION`, but with the variable cleared nothing is inferred. Setting it has no effect; harmless but misleading. | `core/config.mk` |
| `PRODUCT_EXTRA_VNDK_VERSIONS` | the only knob that adds VNDK APEXes + `<vendor-ndk>` entries to the system_ext framework manifest; each version must exist in `prebuilts/vndk/v<N>/*/Android.bp` (`core/board_config.mk` `check_vndk_version`). A16 has v30..v34 only ⇒ **cannot be used to resurrect 29**. Leave unset. | `core/board_config.mk`, `core/main.mk:996`, soong `vintf_data.go:109` |
| `PRODUCT_SHIPPING_API_LEVEL` | use **29** (juniper's real launch API; `ro.product.first_api_level=29`). Effects: `PRODUCT_ENFORCE_PRODUCT_PARTITION_INTERFACE` only when unset or >29 (line 570-576) → stays off at 29; `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS` defaults **true at ≥29** (lines 511-518) → must explicitly set false; `PRODUCT_SET_DEBUGFS_RESTRICTIONS` true only at ≥31; `VSR_VENDOR_API_LEVEL := sdk-to-vendor-api-level(29) = 29` ⇒ `CHECK_VENDOR_SEAPP_VIOLATIONS`/`CHECK_DEV_TYPE_VIOLATIONS` stay false (lines 614-651). | `/tmp/pc16.mk` (A16 product_config.mk) |
| `BOARD_SHIPPING_API_LEVEL` | optional; r5x sets `:= 30` in its `# VNDK` block. In A16 it only caps `VSR_VENDOR_API_LEVEL` via `math_min(…, RELEASE_BOARD_API_LEVEL)` (lines 621-631) — with PRODUCT_SHIPPING_API_LEVEL 29 that min is already 29. Harmless; not needed. | same |
| `TARGET_USES_PREBUILT_VENDOR_SEPOLICY` | `:= true` **only if the vendor image stays stock** (R3-06 Option B: Lineage dynamic/system policy dirs move to system_ext; keep `/vendor/etc/selinux/{vendor_sepolicy.cil,plat_pub_versioned.cil,plat_sepolicy_vers.txt}`). **Do not set** if vendor is rebuilt from source (Option A, R3-06). | R3-06 §4 |
| `PRODUCT_ENFORCE_VINTF_MANIFEST` | recommended true in the tree (validates device manifest vs A16 matrices at build time via `check_vintf`); it is the escape hatch if the VINTF check must be relaxed. | `check_vintf.cpp`, `VintfObject.cpp` |
| `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS` | **`:= false`** — stock kernel 4.14.117 is not in A16 kernel matrices; LOS sm6125-common does exactly this. | LOS common.mk; product_config.mk:511-518 |
| `BOARD_API_LEVEL` / `RELEASE_BOARD_API_LEVEL` | do not set manually (`core/board_config.mk`: must not be set; automatically = RELEASE_BOARD_API_LEVEL). | board_config.mk |
| `PRODUCT_PRODUCT_VNDK_VERSION` | default `current` in A16 ("From Android V"); leave default. | product_config.mk:580-583 |

### 5.2 Build shape (source-built vendor — the LOS sm6125-common way, R3-06 Option A)
- [ ] `TARGET_BOARD_PLATFORM := trinket`, `TARGET_ARCH arm64`, `TARGET_2ND_ARCH arm`, `TARGET_USES_64_BIT_BINDER`; 32-bit zygote: `ro.zygote=zygote64_32` (vendor/default.prop sets it; ROM must build zygote64_32 + 32-bit libs).
- [ ] `PRODUCT_SHIPPING_API_LEVEL := 29`; `PRODUCT_USE_DYNAMIC_PARTITIONS := true`; `BOARD_SUPER_PARTITION_SIZE := 4831838208`, group `qti_dynamic_partitions`, `BOARD_QTI_DYNAMIC_PARTITIONS_SIZE := 4827643904`; sizes per R3-04 §5.1; **add `system_ext`** (B8 layout), **drop `csc`** (crDroid has no /csc; stock csc dropped per R3-50/R3-39); no ODM partition.
- [ ] SePolicy (Option A): `include device/qcom/sepolicy_vndr/SEPolicy.mk` (legacy-um, trinket), `include device/lineage/sepolicy/libperfmgr/sepolicy.mk`, `BOARD_VENDOR_SEPOLICY_DIRS += device/vsmart/juniper/sepolicy/vendor`, `SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS += device/vsmart/juniper/sepolicy/private` (exact 4 lines from ginkgo/sm6125-common, R3-06 §4); do NOT ship stock `/vendor/etc/selinux/*`; never ship stock A10 product policy (Test B fails).
- [ ] VINTF (device tree): ship own manifest + device matrix:
  - `DEVICE_MANIFEST_FILE += $(DEVICE_PATH)/manifest.xml` with `target-level` = a level A16 has (LOS uses **7**; 202504 only if HALs are AIDL-level);
  - `DEVICE_MATRIX_FILE := hardware/qcom-caf/common/compatibility_matrix.xml` (plus own overlays) — must NOT contain `<vendor-ndk>29`;
  - `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE += hardware/qcom-caf/common/vendor_framework_compatibility_matrix.xml hardware/xiaomi/vintf/xiaomi_framework_compatibility_matrix.xml` + own `device_framework_compatibility_matrix.xml` for vendor.qti/vendor.vin HALs;
  - `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS := false`; kernel: BPF version override (5.10.239 like sm6125-common), no-GCC build patches (kernel 4.14.117 stock → will need the same bring-up LOS did).
- [ ] HALs the A16 framework needs that differ from stock: audio (HIDL 7.0 or AIDL audio.core), vibrator/light/power/health/usb/thermal, keymint/gatekeeper, fingerprint (AIDL 3-4), sensors/gnss/nfc/radio/wifi (AIDL @2/…). See §3.4 — a rebuild-from-source vendor can ship the same HAL versions LOS ginkgo ships.
- [ ] AVB: re-chain with testkey (unlocked boot) or disabled verity; `ro.oem_unlock_supported=1`; fstab per R3-04 §5.2 (csc line removed, system_ext added); keep `/system/vendor` symlink or edit 38 rc references (R3-04 §5.3); FBE props per R3-64.
- [ ] `/system_ext` + `system_product` compat symlinks as in GSI (Android 10 vendor reads `/system/system_ext`? not needed if vendor rebuilt).

### 5.3 Build shape (stock vendor kept: Option B — NOT recommended, listed for completeness)
- [ ] `TARGET_USES_PREBUILT_VENDOR_SEPOLICY := true`; new rules into `SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS`/product dirs; no `BOARD_VENDOR_SEPOLICY_DIRS`.
- [ ] VINTF: device manifest override with `target-level` ≥ 6 + own device compatibility matrix **without `<vendor-ndk>29</vendor-ndk>`** (matches-rules: no tag ⇒ always a match) — because 29 is unsupported; stock HAL versions still fail a level-6+ matrix (audio 5.0 < 6.0 required) ⇒ you would have to rewrite the manifest as if the vendor had newer HALs (i.e. lie), and even then the *linker* kills it (§2.3).
- [ ] This is why the only realistic "keep the vendor image" route is **B8**: vndk 30 exists in A16; still needs manifest target-level > 4 (overlay) and verification whether B8 HAL versions satisfy the chosen A16 matrix level.

## 6. Expected failures and mitigations

Ordered by when they hit (all from source reading; none run on hardware — `not verified`):

| # | failure / symptom | cause | mitigation |
|---|---|---|---|
| F1 | vendor processes die early: linker can't load `liblog.so`/`libutils.so`/`libhidlbase.so`… ; logcat/linkerconfig log `Unable to access VNDK APEX at path: /apex/com.android.vndk.v29` | A16 linkerconfig: `access("/apex/com.android.vndk.v"+ro.vndk.version)` fails → VNDK/LLNDK library variables never set (§2.3) | no patch of the stock vendor makes this go away: use a vendor with `ro.vndk.version` ∈ {30..34} (B8 = 30) or rebuild vendor from source; `PRODUCT_EXTRA_VNDK_VERSIONS` cannot add 29 (no prebuilts/vndk/v29, no v29 APEX source in A16). Building a v29 APEX from A15 sources is an untested research option. |
| F2 | `vintf` INCOMPATIBLE: `Framework manifest and device compatibility matrix are incompatible: Vndk version 29 is not supported. Supported versions in framework manifest are: [ 30 31 32 33 34]`; one-shot boot dialog "There's an internal problem with your device" | framework manifest (system_ext) advertises only `PRODUCT_EXTRA_VNDK_VERSIONS`; stock device matrix has `<vendor-ndk>29` | ship own device compatibility matrix **without** `<vendor-ndk>` (match rule: absent ⇒ always match) or with a version A16 lists; this is only cosmetic if F1 is solved (B8/30 or source-built vendor). |
| F3 | `check_vintf` / `vintf`: `Cannot find framework matrix at FCM version 4. Looked in: …` | stock manifest `target-level="4"`; A16 has no compatibility_matrix.4.xml (lowest is empty 5) | ship own `DEVICE_MANIFEST_FILE` with `target-level="7"` (LOS) or 202504; do not keep target-level 4. |
| F4 | `Device manifest and framework compatibility matrix are incompatible: Sepolicy version 29.0 doesn't satisify the requirements.` | at deviceLevel 4 the combined matrix has no sepolicy ranges (no level-4 fragment; higher-level fragments add sepolicy only via addAllAsOptional which ignores it) | same as F3: own manifest at a level A16 has (sepolicy 29.0 IS in `PLATFORM_SEPOLICY_COMPAT_VERSIONS` → once a real matrix level is used, sepolicy 29.0 matches; R3-06 Test A). |
| F5 | HAL compatibility fails at the chosen level: audio@5.0 below min 6.0; AIDL-only HALs missing (vibrator, light, health, power, usb, thermal, gatekeeper, keymint, fingerprint 3-4, gnss 2-3, sensors 2, wifi 1, radio 2, nfc …) | stock A10 vendor manifest is FCM-4 era; A16 FCM 6+ requires newer versions (§2.5, §3.2) | rebuild vendor from source with matching HAL versions (LOS sm6125-common) or B8 vendor (verify per-HAL) — cannot be papered over by editing the manifest; do not ship stock vendor manifest verbatim. |
| F6 | HIDL HALs ignored: e.g. vibrator never starts / `VibratorController` only talks AIDL | A16 framework client is AIDL-only for those HALs (§3.3) | vendor must provide AIDL HAL or framework fallback path must exist (health/lights HIDL fallbacks do exist). Check per HAL. |
| F7 | `Unable to open SELinux policy` / compile error `Failed to resolve typeattributeset statement at product_sepolicy.cil:1` | stock Android-10 product_sepolicy.cil references removed types (R3-06 Test B) | build product/system_ext from A16 sources; stock product partition can never be kept. |
| F8 | kernel VINTF requirement failure at build/OTA | `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS` defaults true for `PRODUCT_SHIPPING_API_LEVEL >= 29` | set `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS := false` (LOS sm6125-common does) |
| F9 | build error `VNDK version 29 not found` | setting `PRODUCT_EXTRA_VNDK_VERSIONS := 29`; `check_vndk_version` looks for `prebuilts/vndk/v29/*/Android.bp` | don't set it; never set `BOARD_VNDK_VERSION` (cleared in A16 anyway) or `TARGET_VNDK_VERSION` (nonexistent) |
| F10 | `PRODUCT_ENFORCE_PRODUCT_PARTITION_INTERFACE` forced on / product-vendor interface failures | `PRODUCT_SHIPPING_API_LEVEL` unset (default 10000) or >29 | set `PRODUCT_SHIPPING_API_LEVEL := 29` |
| F11 | platform feature/partition mismatches: `/csc` referenced by old props (missing), missing `system_ext`, dynamic partition size overflow | stock layout has csc, no system_ext; B8/A16 layout is system/product/system_ext/vendor, no csc | update BoardConfig super group/sizes (R3-04 §5.1), add system_ext, drop csc; props per R3-04 §5.1 (csc property_source_order → put props directly in device.mk) |
| F12 | kernel won't boot/BPF failures with 4.14.117 | A16 userspace expects newer BPF/kernel patches | LOS patches: BPF version override, no-GCC kernel build, 4.14.190 B8 kernel binaries as base (R3-39); unverified for juniper |

**Recommended plan** (matches R3-06 and all real-world SM6125 trees): Option A — rebuild vendor from source in the crDroid 16 tree (lineage sm6125-common as template + juniper device tree + stock/B8 blobs + legacy-um sepolicy + own manifest target-level 7 + qcom-caf matrices + kernel bring-up). Correspondingly `TARGET_USES_PREBUILT_VENDOR_SEPOLICY` stays unset; `PRODUCT_SHIPPING_API_LEVEL := 29`; `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS := false`; no BOARD/TARGET_VNDK variables. Fallback experiment: B8 Android 11 vendor (VNDK 30) + device-tree manifest/matrix overlay with target-level ≥ 5 (whether B8 HAL versions pass is unverified).

## 7. Open questions / sibling-agent handoff

- **Not verified** (host-only): any of the linkerconfig/VINTF failure modes on real hardware (no A16 system was booted). A cheap runtime check when a crDroid 16 build exists: `adb shell vintf` (prints both checkCompatibility and deprecation verdicts), `adb logcat | grep -i "VNDK APEX\|linkerconfig"`, `adb shell ls /apex | grep vndk`.
- **Open**: does crDroid 16 set `PRODUCT_EXTRA_VNDK_VERSIONS`? (determines the framework-manifest vendor-ndk list on a crDroid build; AOSP GSI uses 30–34). Check `vendor/crdroid` / build tree when available.
- **Open**: r5x `manifest.xml` target-level (not fetched); B8 vendor manifest target-level is 4 (R3-39 §3.5) — B8 + A16 would need a manifest overlay; whether B8's HAL versions satisfy any A16 matrix level ≥6 is unverified.
- **Open**: building a VNDK 29 APEX from A15 sources into an A16 tree (theoretical; A16 linkerconfig would then find `/apex/com.android.vndk.v29`, but the compatibility and build-system support are untested).
- **Open**: A16 framework client behaviour for fingerprint/gnss/nfc/sensors/radio/keymint/gatekeeper HIDL (not checked).
- **Handoff**: sepolicy details in `r3_06_sepolicy.md` §4 (Option A/B); stock layout & fstab in `r3_04_stock_inventory.md` §5; B8 delta in `r3_39_b8_ota.md`; SM6125 tree survey in `r3_81_sm6125_devices.md`; GSI path in `r3_87_gsi_path.md`.

## 8. Sources (verified this session unless marked)
- AOSP android16-release (android.googlesource.com, `?format=TEXT`): `platform/packages/modules/vndk/apex/Android.bp`; `platform/build` (`target/product/gsi_release.mk`, `target/product/gsi/Android.bp`, `target/product/gsi/init.gsi.rc`, `target/product/gsi/init.vndk-nodef.rc`, `core/config.mk`, `core/board_config.mk`, `core/product_config.mk`, `core/main.mk`, `core/version_util.mk`, `core/soong_config.mk`); `platform/system/linkerconfig` (shallow clone `/root/lc16`: `generator/variableloader.cc`, `contents/namespace/{vendordefault,vndk,rs}.cc`, `contents/common/system_links.cc`); `platform/system/libvintf` (`HalManifest.cpp`, `VintfObject.cpp`, `CompatibilityMatrix.cpp`, `AssembleVintf.cpp`, `check_vintf.cpp`, `parse_xml.cpp`); `platform/system/libhidl/vintfdata/manifest.xml`; `platform/system/hwservicemanager/hwservicemanager.xml`; `platform/hardware/interfaces/compatibility_matrices/*` (copies in WSL `/root/r3_16/`); `platform/build/soong` (`android/vintf_data.go`, `android/config.go`, `apex/vndk.go`); `platform/frameworks/base` (HealthServiceWrapperHidl, BatteryService, LightsService, VibratorController, UsbDeviceManager, ThermalManagerService); `platform/system/sepolicy/compat`, Android.bp.
- Docs: source.android.com/docs/core/architecture/vndk; …/vintf/match-rules (fetched).
- Field report: github.com/Nekover2/OneUI8-Tablet-GSI/blob/main/docs/bug-13-vintf-vndk.md (fetched).
- GitHub live API (via `gh api`): LineageOS `android_device_xiaomi_{sm6125-common,ginkgo,laurel_sprout}` @lineage-23.2/24.0; crdroidandroid `android_device_realme_r5x` @16.0; crdroidandroid ginkgo/sm6125-common branches; FloppyBuilds ginkgo cr-16.
- Local sibling reports: `r3_04_stock_inventory.md`, `r3_06_sepolicy.md`, `r3_39_b8_ota.md`, `r3_81_sm6125_devices.md`; local stock files `device_tree_extracted/configs/vendor_vintf_manifest.xml`, `vendor_vintf_compatibility_matrix.xml`, `device_tree_juniper/BoardConfig.mk`.
