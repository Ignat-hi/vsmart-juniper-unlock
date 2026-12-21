# R3-12 — Fingerprint / biometrics research for juniper (Vsmart Joy 4) under crDroid 16

Host-only analysis of the stock images (RUS A5 OTA `google_ota_673c346d.zip`, build
`V441E_RUS_U_A5_201208`; vendor build.prop inside the image says `V441A_OPN_U_A5_201208`).
No phone access. Every stock fact below was re-dumped from the current
`/root/stock/{vendor,system}.img` and the stock `NON-HLOS.bin` extracted from the RUS A5 OTA
(the earlier dead-run `_r3_fp/NON-HLOS.bin` was from the A3 `update.zip` and is not used as
evidence). Scratch: `agents_out/_r3_fp/` (host), `/root/r3_12_fp/` (WSL).

## 0. Verdict (TL;DR)

- **The device has a fingerprint sensor**: a **rear-mounted capacitive ChipOne sensor**
  (ICNF7332AL / ICNF7333ML-family; HAL strings `icnf7332al`, `ICNF7333ML`), SPI to the
  **TEE (QSEE 5.0.3)** via `/dev/fpsensor` + TA **`fngap64`**.
- **Stock HAL**: **HIDL `android.hardware.biometrics.fingerprint@2.1`** — a *vendor-patched*
  AOSP 2.1 default service (`/vendor/bin/hw/android.hardware.biometrics.fingerprint@2.1-service`),
  plus a ChipOne vendor HIDL extension `vendor.fpsensor.hardware.fpsensorhidlsvc@2.0`.
  No AIDL HAL exists on stock.
- **Android 16 (crDroid 16 / LineageOS 23.x lineage)**: the HIDL 2.1–2.3 interfaces and the
  AOSP 2.1 default service are **still present** in `crdroidandroid/android_hardware_interfaces`
  branch `16.0`, and `android_frameworks_base` 16.0 carries the HIDL→AIDL adapter
  (`HidlToAidlSensorAdapter`) that enumerates HIDL fingerprint HALs from VINTF. AIDL is the
  recommended forward path (AOSP comment in 2.3 `.hal`). The SM6125 precedent
  (ginkgo/willow LOS 23.2) actually moved to a **Xiaomi AIDL wrapper**
  (`android.hardware.biometrics.fingerprint-service.xiaomi`, `hardware/xiaomi`) that loads the
  legacy `fingerprint.<vendor>.default.so` C HAL.
- **Most likely porting route**: keep the stock vendor service binary + libs + rc + manifest
  fragment + VINTF entries + sepolicy; port the **ChipOne kernel driver** from the Motorola
  SM6150 4.14.190 tree (`chipone_fps_mmi`, matches the stock driver's strings/ABI) into the
  kernel; keep stock DTBO and the stock modem partition (it holds the TA). No `/persist`
  calibration data was found (unlike Xiaomi), templates are in TEE storage, runtime data in
  `/data/vendor_de/0/fpdata`.
- **Main risks**: Android-10/VNDK-29-built vendor binaries vs Android 16 (VNDK-29 support
  scope), the mode of loading the hw module (`fpsensor_fingerprint` — stock service is patched
  for it; the stock module is *not* discoverable by the plain AOSP 2.1 service), VINTF
  target-level assumptions, TA location in the modem firmware partition, SELinux labels,
  and the PM8008 LDO7 `vccfp` supply bookkeeping (see §8.6).

## 1. Hardware

| Evidence | Value |
|---|---|
| Kernel config (stock `config.gz`) | `CONFIG_FINGERPRINT=y`, `CONFIG_CHIPONE_FINGERPRINT=y` (also in R3-02 report) |
| DTBO `fragment@21` node `fpsensor_fp` (under `&soc`) | `compatible = "qcom,fingerprint-gpio"`; `interrupts = <0x5c 0>` (GPIO 92); `fp-gpio-int = <&tlmm 0x5c 0>`; `fp-gpio-reset = <&tlmm 0x5d 0>` (GPIO 93); `vccfp-supply = <&L7P>`; `pinctrl-0 = <&fp_int_default>` (`agents_out/_r3_kernel/dtbo_split/ov0.dump.txt` L1848-1876; fixups L2262+: `L7P = "/fragment@21/__overlay__/fpsensor_fp:vccfp-supply:0"`, `soc = "/fragment@21:target:0"`) |
| pinctrl `fp_int_default` | GPIO 92, function gpio, `bias-disable` (same dump L1864-1874) |
| Supply `L7P` | PM8008 LDO7: base DTB `/soc/i2c@4a84000/qcom,pm8008@9/qcom,pm8008-regulator/qcom,pm8008-l7@4400`, `regulator-name = "pm8008_l7"`, 3.0 V (0x2dc6c0 µV) — `/root/dtb07.dts` L6448-6456; **no `regulator-always-on`/`regulator-boot-on` flags** |
| Kernel symbols/strings (`root/dump/vmlinux.elf`) | `fpsensor_probe/ioctl/irq/open/release/read/write/poll/suspend/resume/remove/dev_setup/...`, `fpsensor_of_match`, `fpsensor_init`, `fp_get_boot_mode`, `g_fpsensor`, `g_ttw_wl` (wakelock), `"qcom,fingerprint-gpio"`, `"fp-gpio-int"`, `"fp-gpio-reset"`, `[fpCoreDriver][SN=%d] ...` (55 fmt strings). **No `vccfp` string, no `fp-gpio-power`** → power-GPIO variant compiled off and supply not requested in code |
| Device node | `/dev/fpsensor` (HAL library string; `init.fpsensor.rc` chmod/chown; `vendor_file_contexts /dev/fpsensor -> fpsensor_fp_device`) |
| Sensor identity (HAL strings) | `icnf7332al` (2.1 service binary), `mengbo_v640_android10.0_qsee5.0.3_sm6150_ICNF7333ML` (vendor lib), `FAE base version: V441U_V1.0_PG_R60a_20200819`, `fpCoreHalJni`, `fpGpioHalAndroid::NavigationKeyReport` / `fp_config_feature_navigator` → capacitive touch-key sensor with navigation-key (rear/front button) support — **not** under-display (no UDFPS code, no display hooks) |
| Placement | **Rear capacitive** button (parts listings: "Vsmart Joy 4 Zinc Fingerprint Sensor ... peeled off the device", "Fingerprint touch button for vsmart joy 4 zin"; ChipOne HAL has navigation-key reporting). No public teardown photo of this unit was found. |
| External chip data | ChipOne ICNF7332: LGA, 64×80 @508dpi, SPI, 2.8–3.3 V, I/O 1.8 V — https://www.chiponeic.com/en/FF/231 |

`/system/data/fpsensor.ini` (the HAL's optional config file) does **not** exist in
`system.img`/`vendor.img` (debugfs `stat` → "File not found"), so the HAL runs with its
compiled defaults (`fp_config_feature_*` keys visible in strings).

## 2. Stock software stack (vendor.img)

All files re-dumped from `/root/stock/vendor.img` to `/root/r3_12_fp/verify/`.

| Path in `/vendor` | Size | SHA-256 | Notes |
|---|---|---|---|
| `bin/hw/android.hardware.biometrics.fingerprint@2.1-service` | 25,744 | `53eda819a2b12618775d06ffa23a913041547554e4526ff2510378c1de8dd435` | HIDL 2.1 service; runs as init service `vendor.fps_hal` |
| `etc/init/android.hardware.biometrics.fingerprint@2.1-service.rc` | — | `595471aa1fee01f0a40daf9b814277d52c5f5fe1bc2356a7c7141e055626351c` | `service vendor.fps_hal /vendor/bin/hw/android.hardware.biometrics.fingerprint@2.1-service`; `class late_start`; `user system`; `group system input uhid`; `writepid /dev/cpuset/system-background/tasks` |
| `etc/init/init.fpsensor.rc` | — | `029c6f45fffcc6a92278be5cc162dd58de6309c3817754c391c4a9feb9c362fc` | `on boot: chmod 0777 /dev/fpsensor; chown system system /dev/fpsensor` |
| `lib64/hw/fpsensor_fingerprint.default.so` | 429,344 | `981e6d12e3baa005a4181e3b3eb16f94c50843480b342ee146bd00634cdd140d` | hw module opened as id `fpsensor_fingerprint` (string in lib; service opens the same id), SONAME `libfpsensor_fingerprint.default.so`; NEEDED: `libQSEEComAPI.so` (vendor), `liblog`, `libc`, `libm`, `libdl` |
| `lib64/vendor.fpsensor.hardware.fpsensorhidlsvc@2.0.so` | 202,896 | `4cff7cae2229675bc40191d50f8f2e44386a47045040e514953677d10fd5cd2e` | vendor HIDL 2.0 `IFpsensorHidlSvc` |
| `lib64/libfp_ext_svc2.so` | 68,648 | `cd8433f33745cfd6d0f6611ac5c69bca773d9d9ca237db60736e85ce34763c62` | extension-socket helper used by the HAL lib |
| `lib64/vendor.qti.hardware.fingerprint@1.0.so` | 391,232 | `c5dbdcd99098d03fa03aabf2877e854c61585bd398746a6e8b78298efb71a412` | generic QTI `IQtiExtendedFingerprint` stub; nothing in the juniper vendor tree references it; harmless leftover |
| `etc/permissions/android.hardware.fingerprint.xml` | — | `2a71ae806bdc70e7f0f72c1ac010cae49fcb520efc4b10de52aaed57fe365662` | `<feature name="android.hardware.fingerprint" />` |
| `lib64/libhfp.so` | 23,680 | `624b75e2fa8627d8a92bdeb8beb2ea40d268a6a910985eb3417a704bdea6c48d` | **NOT fingerprint** — audio HFP (needs libaudioroute/libtinyalsa) |

Not present in `/vendor`: `libfpc*`, `libgoodix*`, `libqti-fingerprint*`, `libsynaptics*`,
any fingerprint firmware file under `/vendor/firmware` (the TA is in the modem partition,
§3). `vendor.qti.hardware.fingerprint@1.0.so` is the only leftover from the generic QTI
fingerprint suite.

### 2.1 VINTF entries (stock `/vendor/manifest.xml`, L942-960)

```xml
<!-- fingerprint Service-->
<hal format="hidl">
    <name>android.hardware.biometrics.fingerprint</name>
    <transport>hwbinder</transport>
    <version>2.1</version>
    <interface><name>IBiometricsFingerprint</name><instance>default</instance></interface>
</hal>
<hal format="hidl">
    <name>vendor.fpsensor.hardware.fpsensorhidlsvc</name>
    <transport>hwbinder</transport>
    <version>2.0</version>
    <interface><name>IFpsensorHidlSvc</name><instance>default</instance></interface>
</hal>
```

Manifest root is `<manifest version="1.0" type="device" target-level="4">` (Android 10 FCM).
The same entries are mirrored in `device_tree_extracted/configs/vendor_vintf_manifest.xml`
(L27-36, L438-448). Stock `getprop` confirms the service actually runs:
`[init.svc.vendor.fps_hal]: [running]`, `[ro.boottime.vendor.fps_hal]: [7828000725]`;
`persist.vendor.sys.fp.vendor` is **not** present in the getprop dumps (unset → HAL default).

### 2.2 What the 2.1 service binary is

Compared against AOSP `hardware/interfaces` `android-10.0.0_r47`
`biometrics/fingerprint/2.1/default/BiometricsFingerprint.cpp`: the stock binary is the AOSP
2.1 default service **plus Vsmart patches**. Extra strings not in AOSP 10 r47:
`persist.vendor.sys.fp.vendor`, `unknow`, `icnf7332al`, `fpsensor_fingerprint`.
Consequences:

- AOSP 10's `openHal()` calls `hw_get_module("fingerprint")`; libhardware
  (`hardware/libhardware/hardware.c` android-10) resolves `fingerprint` →
  `fingerprint.<ro.hardware>.so` (`ro.hardware=qcom`), `fingerprint.<ro.product.board>.so`,
  `fingerprint.<ro.board.platform>.so`, `fingerprint.<ro.arch>.so`, then
  `fingerprint.default.so` — **none of which is the juniper module name**.
- The stock patched service instead opens module id `fpsensor_fingerprint` (string present),
  which libhardware resolves via the default fallback to
  `/vendor/lib64/hw/fpsensor_fingerprint.default.so`, and `load()` checks
  `hmi->id == "fpsensor_fingerprint"` (satisfied).
- **So the stock vendor binary must be kept** (or patched/replaced) — the crDroid-built
  AOSP 2.1 service alone cannot load the stock module (it would need a
  `fingerprint.default.so` symlink AND the module id would still mismatch, because
  `load()` compares `hmi->id` with `"fingerprint"`).

## 3. TEE / QSEE dependency

- HAL library NEEDED: `libQSEEComAPI.so`; QSEE app name (`fpTac_Impl.cpp TEE_NAME`) = **`fngap64`**.
- TA location search order (HAL strings): `/vendor/firmware_mnt/image`, `/vendor/firmware`,
  `/system/etc/firmware`. Stock mounts the modem partition read-only at `/vendor/firmware_mnt`
  (`device_tree_extracted/fstab/fstab.qcom` L46, `vfat ro`, firmware_directories
  `/vendor/firmware_mnt/image/` from `vendor/ueventd.rc` L31; `init.qcom.rc` L39 symlink
  `/vendor/firmware_mnt → /firmware`).
- **TA `fngap64` is inside the modem firmware image `NON-HLOS.bin`** (FAT16):
  `image/fngap64.b00` 512 B, `.b01` 6,952, `.b02` 2,180,464, `.b03` 236, `.b04` 747,320,
  `.b05` 1,784, `.b06` 304, `.b07` 92,131, `fngap64.mdt` 7,464 (RUS A5, dated 2020-11-25;
  `fpCoreDriver|fpsensor_capture` strings in `.b02`/`.b07`).
  RUS A5 `NON-HLOS.bin` SHA-256 `e45dcd3a559e3c0318b4ef1c37d73979383419d1df8a5ebbbf6de49c6f30071a`.
  (A3 from `update.zip` differs only in `b01`/`b02`/`mdt`.)
  `ver_info` (RUS A5): TZ `TZ.XF.5.1.1-00098-NICOBARAAAAANAZT-1`, apps
  `LA.UM.8.11-03800-NICOBAR.0`, modem `MPSS.AT.4.3.1-00376`, timestamp 2020-11-25.
- HAL crypto/lockout plumbing (strings/symbols): `KEYMASTER_GET_AUTH_TOKEN_KEY`,
  `qsee_set_auth_token_key`, `hw_auth_token_t` in `enroll`/`authenticate`,
  `fp_qsee_km_get_encapsulated_key` / `fp_qsee_km_release_encapsulated_key` → gatekeeper/
  keymaster auth-token flow (Strong-biometric-class path); `FEATURE_TEE_STORAGE` → templates
  are stored by the TA (not in the file system).
- Runtime data dir: `/data/vendor_de/0/fpdata` (HAL string; user data, created by the HAL).
- Extension channel: HAL lib has `fpExtension` socket code plus `fp_config_feature_enable_ext_svc2`
  and `load_extsvc2_for_non_fpsensor`; extension service is `vendor.fpsensor.hardware.fpsensorhidlsvc@2.0`
  (`libfp_ext_svc2.so`).

## 4. /persist and calibration

`/root/r3_12_fp/persist/persist.img` (32 MB, from the project's `refs/backup/persist.img.gz`)
extracted to `/root/r3_12_fp/persist_tree`:

- `/data/persist/data/fpdata/` exists but is **empty** (mtime 2020-06-24).
- `/factory/customNv/{CUSTOM_FACTORY_FLAG,CUSTOM_PRODUCT_INFO,USB_PORT_CTR}` are all zero.
- The random Base64-named directories (2020-2022) show no fingerprint naming; nothing
  fingerprint-related elsewhere.
- Conclusion: **no per-unit fingerprint calibration file lives in /persist on this device**
  (unlike Xiaomi ginkgo, where losing persist breaks fingerprint and sensors — see §10).
  Fingerprint templates live in TEE storage; enroll-time files under `/data/vendor_de/0/fpdata`
  and `/data` are recreated at runtime. Still, a persist backup before flashing is standard
  hygiene (and other subsystems may use persist).

## 5. Kernel driver

- Stock: in-tree, built-in (`CONFIG_FINGERPRINT=y`, `CONFIG_CHIPONE_FINGERPRINT=y`), platform
  driver matching `"qcom,fingerprint-gpio"`; registers a char device → `/dev/fpsensor`
  (`class_create`/`device_create`), wakelock `g_ttw_wl`, ioctl ABI 0xf0 (`FPSENSOR_IOC_MAGIC 0xf0`;
  INIT 0, EXIT 1, RESET 2, ENABLE_IRQ 3, DISABLE_IRQ 4, GET_INT_VAL 5, DISABLE_SPI_CLK 6,
  ENABLE_SPI_CLK 7, ENABLE_POWER 8, DISABLE_POWER 9, ENTER_SLEEP_MODE 11, REMOVE 12,
  CANCEL_WAIT 13, GET_FP_STATUS 19, ENABLE_REPORT_BLANKON 21, UPDATE_DRIVER_SN 22), log prefix
  `[fpCoreDriver][SN=%d]`, plus a charger-mode guard (`fp_get_boot_mode`,
  `"%s: Off charger mode!"`, `"%s: off charge mode,do not load fp probe"`).
- Public source match: **Motorola SM6150 4.14.190** `sm6150-motorola/android_kernel_motorola_sm6150`
  (branch `master`), `drivers/input/fingerprint/chipone_fps_mmi/{fpsensor_spi_tee.c,.h,
  fpsensor_wakelock.h,Kconfig,Makefile}` — v1.23.1, `FPSENSOR_USE_QCOM_POWER_GPIO 0`,
  compatible `"qcom,fingerprint-gpio"`, identical ioctl header, 50/55 stock `[fpCoreDriver]`
  format strings byte-identical; the 5 "missing" ones are macro-generated (`FUNC_ENTRY/EXIT`),
  a string-split artifact (`1create device for fpsensor failed`), and the two juniper-only
  charger-mode strings above. The stock juniper driver is a sibling of this source, **not
  proven identical** (charger-mode delta).
- `WeAreFairphone/android_kernel_fairphone_sm7225` `drivers/misc/fpsensor_chipone/` is the same
  family but `FPSENSOR_USE_QCOM_POWER_GPIO=1` → it requires `fp-gpio-power` in DT, which
  juniper's DTBO **does not have** → do not use it as-is. Realme C15 (4.19.95)
  `drivers/input/oppo_fp_drivers/chipone/` is also the same family.
- `ginkgo-q-oss` (best 4.14.117 base, R3-02) has **no ChipOne driver**:
  `drivers/input/fingerprint/Makefile` only has `CONFIG_FINGERPRINT_FPC1020 += fpc1020_tee.o`
  and `CONFIG_FINGERPRINT_GF3208 += gf3208/`; Kconfig only `FINGERPRINT_FPC1020`.

## 6. SELinux (stock vendor policy)

- `vendor_file_contexts`: `/vendor/bin/hw/android.hardware.biometrics.fingerprint@2.1-service -> hal_fingerprint_default_exec`; `/dev/fpsensor -> fpsensor_fp_device`.
- `vendor_hwservice_contexts`: `vendor.fpsensor.hardware.fpsensorhidlsvc::IFpsensorHidlSvc -> fp_ext_svc2_service`; `vendor.qti.hardware.fingerprint::IQtiExtendedFingerprint -> hal_fingerprint_hwservice`.
- `vendor_property_contexts` L163: `persist.vendor.sys.fp.vendor -> vendor_fp_prop`.
- `vendor_sepolicy.cil` (key allows): `hal_fingerprint_default` → `fpsensor_fp_device` chr_file
  (ioctl read write open), `tee_device_29_0` chr_file, `uhid_device_29_0` chr_file,
  `fp_ext_svc2_service` hwservice_manager add, `platform_app_29_0` binder call;
  `platform_app_29_0` → `fp_ext_svc2_service` hwservice find; `init_29_0` →
  `fpsensor_fp_device` chr_file write; `init_29_0` → `hal_fingerprint_default` transition;
  `hal_fingerprint` (client domain) rules exist for input_device/sysfs/leds/uhid.
- Types: `hal_fingerprint_default`, `hal_fingerprint_default_exec`, `fpsensor_fp_device`,
  `fp_ext_svc2_service`, `vendor_fp_prop`, `sysfs_fps_attr`.
- The crDroid 16 device sepolicy must carry the relevant vendor rules forward (R3-06 scope);
  none of these labels exist in stock AOSP policy.

## 7. Android 16 (crDroid 16) requirements — verified in source

- `crdroidandroid/android_hardware_interfaces` branch `16.0` still contains
  `biometrics/fingerprint/{2.1,2.2,2.3,aidl}`. `2.1/default/Android.bp`: `cc_binary` name
  `android.hardware.biometrics.fingerprint@2.1-service`, `vendor: true`,
  `relative_install_path: "hw"`, `init_rc`, `vintf_fragments`; `shared_libs` = `libcutils`,
  `liblog`, `libhidlbase`, `libhardware`, `libutils`, `android.hardware.biometrics.fingerprint@2.1`.
- `biometrics/fingerprint/2.3/IBiometricsFingerprint.hal` header comment: "New use of this
  interface is strongly discouraged. The recommended option is to use the AIDL interface,
  android.hardware.biometrics.fingerprint (IFingerprint)."
- `crdroidandroid/android_frameworks_base` 16.0 keeps
  `services/core/java/com/android/server/biometrics/sensors/fingerprint/hidl/`
  (`FingerprintProvider.java` "Adding HIDL configs" → `HidlToAidlSensorAdapter.java` calling
  `android.hardware.biometrics.fingerprint.V2_1.IBiometricsFingerprint.getService()`).
  HIDL fingerprint HALs declared in VINTF are therefore still supported by the Android 16
  framework.
- **Compatibility matrices** (`hardware/interfaces/compatibility_matrices/` in crDroid 16.0):
  - HIDL `android.hardware.biometrics.fingerprint` @2.1-3 / `IBiometricsFingerprint` appears
    only in `compatibility_matrix.6.xml` and `compatibility_matrix.7.xml`.
  - `compatibility_matrix.8.xml`, `202404`, `202504` (Android 16), `202604` list **only**
    AIDL `android.hardware.biometrics.fingerprint` / `IFingerprint` (v2 / v3-4 / v3-5).
  - libvintf `android16-release`: `CompatibilityMatrix::combine()` adds matrices above the
    device level *as optional*; `HalManifest::checkCompatibility()` no longer rejects extra
    device HALs; `checkDeprecation()`/`checkUnusedHals()` use the combined matrix. With the
    stock manifest's `target-level="4"`, the HIDL fingerprint entry is still covered → **no
    VINTF blocker expected at target-level 4**. If the device tree raises target-level ≥ 8,
    the HIDL entry is not in that level's matrix → switch to AIDL (or stay at level 4).
  - crDroid 16.0 still builds the HIDL interface library
    `android.hardware.biometrics.fingerprint@2.1` (needed by the stock service binary).
- CDD: Android 14 CDD §7.3.10 `[C-SR-17]` – devices "are STRONGLY RECOMMENDED to implement
  the new AIDL interfaces (such as, IFace.aidl and IFingerprint.aidl)" (text from the
  android-14-cdd page). No Android-16-specific fingerprint MUST was found: the android-16-cdd
  page as fetched by curl renders without a biometrics section, and the 14/16 CDD only
  mention `android.hardware.fingerprint` in the secure-lock-screen/keystore paragraphs.
  AOSP's current "Fingerprint HIDL" doc and "Biometrics" page still document HIDL
  `IBiometricsFingerprint` (2.1 / 2.2) and the corresponding VTS requirement.
- **SM6125 precedent — ginkgo/willow, LineageOS 23.2 (Android 16)**:
  - `LineageOS/android_device_xiaomi_sm6125-common` `lineage-23.2`: manifest
    (`target-level="7"`) declares vendor Goodix HIDL `IGoodixFingerprintDaemon/default`, not
    the AOSP HIDL fingerprint HAL; `common.mk` adds
    `android.hardware.biometrics.fingerprint-service.xiaomi`; `PRODUCT_SHIPPING_API_LEVEL 28`.
  - `LineageOS/android_hardware_xiaomi` `lineage-23.2` `aidl/fingerprint/`: AIDL
    `IFingerprint` v4 service (`fingerprint-service.xiaomi.xml`), rc `class late_start`,
    `group system input uhid`, `capabilities SYS_NICE`, `shutdown critical`. `Fingerprint.cpp`
    loops over a fixed module list `{"fortsense","fpc","fpc_fod","goodix","goodix:gf_fingerprint",
    "goodix_fod","goodix_fod6","jiiov","silead","syna"}` and calls
    `hw_get_module_by_class(module_id, class_name)` (legacy C HAL `fingerprint.<class>.default.so`),
    then sets `persist.vendor.sys.fp.vendor=<class>`. A `type` sysprop selects sensor type
    (`rear`, `side`, `home`, `udfps`…).
  - ginkgo branches `lineage-23.2` and `lineage-24.0` exist on
    `LineageOS/android_device_xiaomi_ginkgo`.
  - The Xiaomi wrapper as-is does **not** know the juniper module (`fpsensor_fingerprint`):
    `hw_get_module_by_class("fingerprint", "fpsensor_fingerprint")` would look for
    `fingerprint.fpsensor_fingerprint.default.so`. It is a template, not a drop-in: adapting it
    needs a small patch (or symlink + `{"fpsensor_fingerprint:fpsensor_fingerprint"}` entry).
- AOSP docs: "Fingerprint HIDL" (https://source.android.com/docs/security/features/authentication/fingerprint-hal)
  still describes `IBiometricsFingerprint.hal`; "Biometrics"
  (https://source.android.com/docs/security/features/biometric) adds: devices supporting an AOSP
  HIDL biometric (`fingerprint@2.1`, `fingerprint@2.2`) must pass the relevant VTS test.
- Data point: LineageOS issue #9550 "[sweet] Fingerprint enrollment unresponsive on
  LineageOS 23.0 (Android 16)" — shows legacy-supported fingerprint stack can break on
  Android 16 on other SoCs (not trinket-specific).

## 8. Blockers / risks

1. **TA lives in the modem firmware partition.** `fngap64.*` is in `NON-HLOS.bin` →
   `/vendor/firmware_mnt/image/`. The crDroid install must keep the stock modem partition
   (do not flash a foreign NON-HLOS). Since juniper is A-only there is no slot juggling.
   Do not move the TA to `/vendor/firmware` (HAL looks at `/vendor/firmware_mnt/image`
   first, `/vendor/firmware` second — both valid, but the stock place works if modem is
   untouched).
2. **VNDK-29 / Android-10 vendor binaries on Android 16.** The stock service and vendor libs
   are Android 10 builds depending on VNDK-29 (`libhidlbase`, `libhidltransport`, `libhwbinder`,
   `libcutils`, `libutils`, `libhardware`, `libc++`, `libc`, `libm`, `libdl`) and
   `android.hardware.biometrics.fingerprint@2.1.so`; the vendor HAL lib additionally needs
   `libQSEEComAPI.so` (vendor, stock). crDroid 16 must provide the VNDK-29 runtime (R3-vndk29
   scope) or the service will not load; alternatively rebuild the AIDL wrapper route.
3. **hw-module name mismatch** (§2.2): keep the stock vendor-patched 2.1 service binary
   (or `ro.hardware.fingerprint`-style symlink is *not* enough because of the `hmi->id` check).
   If the ROM builds the AOSP 2.1 service anyway, exclude it / make sure the stock vendor
   binary is the one init starts (`vendor.fps_hal`).
4. **VINTF**: keep both stock entries and `target-level="4"`; avoid raising target-level ≥ 8
   without switching to an AIDL HAL.
5. **SELinux**: carry over the vendor types/rules from §6 (hal_fingerprint_default domain,
   fpsensor_fp_device, fp_ext_svc2_service, vendor_fp_prop + property context, hwservice
   contexts, init transition, tee_device/firmware_file).
6. **`vccfp` supply**: DT assigns `vccfp-supply = <&L7P>` (PM8008 LDO7, 3.0 V) but L7P has no
   `regulator-always-on`/`regulator-boot-on` flag and neither the public Motorola driver nor
   the stock vmlinux contains a `vccfp` regulator request string (nor `fp-gpio-power`).
   Verify LDO7 stays enabled after `regulator_late_cleanup`; if not, add
   `devm_regulator_get(dev, "vccfp")` + `regulator_enable()` in probe (or mark L7P always-on).
7. **No /persist calibration** (§4) — nothing fingerprint-specific to restore; templates live
   in TEE, runtime files in `/data/vendor_de/0/fpdata`. (Xiaomi-style persist loss does not
   appear to apply here, but a persist backup is still wise.)
8. **Kernel work is mandatory**: ginkgo-q-oss lacks `CONFIG_CHIPONE_FINGERPRINT`; without the
   driver there is no `/dev/fpsensor` and the HAL cannot open the sensor.
9. **Unknowns**: exact silicon variant (ICNF7332AL vs ICNF7333ML are both in strings);
   stock driver source is not public (closest = Motorola 4.14.190, 2 charger-mode lines differ);
   VINTF conclusions are from source reading, not a device run.

## 9. Porting plan (recommended)

1. **Kernel** (on the `ginkgo-q-oss` 4.14.117 base, R3-02):
   - add `drivers/input/fingerprint/chipone_fps_mmi/` from Motorola SM6150 4.14.190
     (`fpsensor_spi_tee.c/.h`, `fpsensor_wakelock.h`, Kconfig, Makefile), keep
     `FPSENSOR_USE_QCOM_POWER_GPIO 0`;
   - wire it into `drivers/input/fingerprint/Kconfig` + `Makefile` under a
     `CHIPONE_FINGERPRINT` symbol (stock config name) — e.g.
     `obj-$(CONFIG_CHIPONE_FINGERPRINT) += chipone_fps_mmi/`;
   - set `CONFIG_CHIPONE_FINGERPRINT=y` in the juniper defconfig;
   - check the charger-mode strings / `fp_get_boot_mode` path; consider adding the
     `vccfp` regulator enable (§8.6).
2. **DT**: use the stock DTB + DTBO (the `fpsensor_fp` node is in DTBO `fragment@21`, pinctrl
   `fragment@22`, L7P fixup). If building DTS from ginkgo-q-oss, add the node (GPIO 92 int,
   GPIO 93 reset, `vccfp-supply = <&L7P>`, pinctrl `fp_int_default`) instead of ginkgo's
   `fpc,fpc1020`.
3. **Vendor blobs** (from stock `vendor.img`): the 6 files of §2 (service, `fpsensor_fingerprint.default.so`,
   `fpsensorhidlsvc@2.0`, `libfp_ext_svc2`, optional `vendor.qti.hardware.fingerprint@1.0.so`),
   the two rc files, permissions xml. Do not include `libhfp.so`.
4. **VINTF**: keep the two HIDL entries in the device manifest (target-level 4); do not
   install the crDroid-built `android.hardware.biometrics.fingerprint@2.1-service` as the
   provider (the stock vendor binary is the provider); keep the HIDL interface library in the
   build.
5. **Sepolicy**: port the stock vendor rules/types (§6) into the device vendor sepolicy.
6. **Modem**: keep stock modem/NON-HLOS untouched (TA `fngap64`).
7. **Test**: boot → `getprop init.svc.vendor.fps_hal` = running; `/dev/fpsensor` exists;
   logcat for `FingerprintProvider` HIDL configs / `HidlToAidlSensorAdapter`; VTS/`vintf`
   check; enroll + unlock on lockscreen. If the sensor power/enroll fails, check the L7P
   regulator state and the TEE app load (`start_app fngap64`).
8. **Fallback** (if HIDL path fails on Android 16): adapt `hardware/xiaomi`
   `aidl/fingerprint` (AIDL IFingerprint v4 wrapper) with a module entry for
   `fpsensor_fingerprint` (plus symlink or a tiny loader patch), or write a small AIDL HAL
   over the legacy `fingerprint_device_t` module.

## 10. Sources

- ChipOne ICNF7332 product page — https://www.chiponeic.com/en/FF/231
- AOSP Fingerprint HIDL — https://source.android.com/docs/security/features/authentication/fingerprint-hal
- AOSP Biometrics — https://source.android.com/docs/security/features/biometric
- Android 14 CDD (C-SR-17 AIDL recommendation), §7.3.10 — https://source.android.com/docs/compatibility/14/android-14-cdd
- Android 16 CDD — https://source.android.com/docs/compatibility/16/android-16-cdd
- crDroid 16.0 hardware/interfaces — https://github.com/crdroidandroid/android_hardware_interfaces/tree/16.0/biometrics/fingerprint
  (2.1/Android.bp, 2.1/default/Android.bp, 2.1/default/BiometricsFingerprint.cpp, 2.3/IBiometricsFingerprint.hal,
  compatibility_matrices/compatibility_matrix.{6,7,8,202404,202504,202604}.xml)
- crDroid 16.0 frameworks/base — https://github.com/crdroidandroid/android_frameworks_base/tree/16.0/services/core/java/com/android/server/biometrics/sensors/fingerprint
  (`hidl/HidlToAidlSensorAdapter.java`, `aidl/FingerprintProvider.java`)
- AOSP libvintf android16-release — https://android.googlesource.com/platform/system/libvintf/+/refs/heads/android16-release/
  (`VintfObject.cpp`, `HalManifest.cpp`, `CompatibilityMatrix.cpp`)
- AOSP libhardware android-10.0.0_r47 `hardware.c` — https://android.googlesource.com/platform/hardware/libhardware/+/refs/tags/android-10.0.0_r47/hardware.c
- AOSP hardware/interfaces android-10.0.0_r47 2.1 default service — https://android.googlesource.com/platform/hardware/interfaces/+/refs/tags/android-10.0.0_r47/biometrics/fingerprint/2.1/default/BiometricsFingerprint.cpp
- LineageOS ginkgo — https://github.com/LineageOS/android_device_xiaomi_ginkgo (branches lineage-23.2, lineage-24.0)
- LineageOS sm6125-common `lineage-23.2` — https://github.com/LineageOS/android_device_xiaomi_sm6125-common/tree/lineage-23.2
  (`manifest.xml` L87-89, `common.mk` L86-89, `BoardConfigCommon.mk`)
- LineageOS hardware/xiaomi `lineage-23.2` AIDL fingerprint wrapper — https://github.com/LineageOS/android_hardware_xiaomi/tree/lineage-23.2/aidl/fingerprint
  (`Fingerprint.cpp` kModules/openFingerprintHal, `android.hardware.biometrics.fingerprint-service.xiaomi.{rc,xml}`)
- Motorola SM6150 kernel (ChipOne driver) — https://github.com/sm6150-motorola/android_kernel_motorola_sm6150/tree/master/drivers/input/fingerprint/chipone_fps_mmi
- Fairphone SM7225 kernel (same family, power-GPIO=1) — https://github.com/WeAreFairphone/android_kernel_fairphone_sm7225/tree/master/drivers/misc/fpsensor_chipone
- Xiaomi persist sensor-loss background (not seen on juniper): https://xiaomiwiki.github.io/wiki/Fix_sensor_issues.html ,
  https://xdaforums.com/t/guide-about-repairing-fixing-the-persist-partition.4086297/ ,
  https://droidwin.com/take-a-backup-of-persist-partition-fix-fingerprint-not-working/
- LineageOS issues: #9550 (sweet, Android 16 fingerprint enrollment unresponsive)
  https://gitlab.com/LineageOS/issues/android/-/issues/9550 ; #4838 (ginkgo FP inconsistent)
  https://gitlab.com/LineageOS/issues/android/-/issues/4838

## 11. Verification notes / artifacts

- Re-dumped from the current `/root/stock/vendor.img` (debugfs) into `/root/r3_12_fp/verify/`
  (`bin/hw/...2.1-service`, `lib64/hw/fpsensor_fingerprint.default.so`,
  `lib64/vendor.fpsensor.hardware.fpsensorhidlsvc@2.0.so`, `lib64/libfp_ext_svc2.so`,
  `lib64/vendor.qti.hardware.fingerprint@1.0.so`, `lib64/libhfp.so`,
  `etc/init/*.rc`, `etc/permissions/android.hardware.fingerprint.xml`); SHA-256s in §2.
- `NON-HLOS_rus.bin` extracted from `google_ota_673c346d.zip` (RUS A5) → mounted FAT16
  (`/root/r3_12_fp/nh_rus_mnt`); TA files listed in §3. A3 copy in `/root/r3_12_fp/nh_mnt`.
- `persist.img` → `/root/r3_12_fp/persist_tree` (§4).
- Host scratch: `agents_out/_r3_fp/` — `fpsensor_fingerprint.strings.txt`,
  `hidl_service.strings.txt`, `fpsensorhidlsvc.strings.txt`, `libfp_ext_svc2.strings.txt`,
  `src/` (Motorola/Fairphone driver sources), fetched crDroid/LineageOS files
  (`crd16_*`, `ginkgo_*`, `xiaomi_*`), AOSP files (`aosp16_*`, `aosp10_*`), CDD html.
- DTBO evidence: `agents_out/_r3_kernel/dtbo_split/ov0.dump.txt` L1848-1876, L2262-2416;
  base DTB `/root/dtb07.dts` L6448-6456, L16262.
- vmlinux string scan done on `root/dump/vmlinux.elf` (host python): `vccfp` 0 hits,
  `fp-gpio-power` 0 hits, `fp-gpio-int`/`fp-gpio-reset`/`qcom,fingerprint-gpio` 1 each,
  `fpsensor` 56 hits, `Off charger mode` / `off charge mode,do not load fp probe` present.
- All stock-derived facts above were re-verified after the stock fix; the dead run's
  `_r3_fp/NON-HLOS.bin` (A3) was superseded by the RUS A5 modem image.
