# R3-73 — B8 (Android 11) vendor / system_ext / product blob set as a base for crDroid 16 (Android 16): viability vs A5

Status: complete. Host-only analysis (no phone, no adb), no commit/push.
Inputs: `r3_39_b8_ota.md`, `r3_05_blobs.md`, `r3_06_sepolicy.md`, `r3_23_kernel_flash_avb.md`,
B8 OTA extraction `/root/b8` + `agents_out/_r3_b8/`, A5 vendor tree `/root/r3_09_camera/vtree`
(+ `agents_out/_r3_blobs/vendor_inventory.tsv`), A16 source clones in
`agents_out/_r3_vndk29/` (build, build_soong, system_core, libvintf files) and A16
`prebuilts/vndk/v30` + `v30` library lists in WSL `/root/r373/vndk30`, VNDK-29 lists in
`/root/r373/vndk29`.

**Question**: is the B8 (A11) `vendor`/`system_ext`/`product` blob set a better base for crDroid 16
(Android 16) than A5?
**Answer**: **yes for the vendor blob set** (adopt B8 offline), **no for flashing the phone to B8**
(same split as r3_39: B8 = blob/props/VINTF base; A5 = base of record for bootloader/AVB/TWRP/kernel).
B8 is the only one of the two that is *VNDK-30 / vendor-sepolicy-30.0* native — the VNDK version a
stock A16 tree still ships (30..34); A5 (VNDK 29, 29.0) needs the VNDK-29 snapshot backported into
an A16 tree that no longer has it, and its vendor ELFs need 4 sonames that the A16 VNDK-30 snapshot
does not provide. Both stock manifests are `target-level="4"`, which A16's build-time `checkvintf
--check-compat` **rejects** (no FCM level-4 fragment since A15) → the device tree must ship a
target-level-5 manifest (the crDroid-16 A30s pattern) plus a device framework compatibility-matrix
fragment for the vendor HALs (§2.3).

## TL;DR table

| axis | A5 (stock, Android 10) | B8 (OTA, Android 11) | read for crDroid 16 |
|---|---|---|---|
| `ro.vndk.version` | 29 | **30** | A16 ships only VNDK 30..34 (`prebuilts/vndk` v30..v34, `com.android.vndk.v30..v34` APEX, GSI `PRODUCT_EXTRA_VNDK_VERSIONS := 30 31 32 33 34`); **v29 is not in android16-release at all** |
| vendor ELF deps vs the only VNDK snapshot A16 has (30) | **4 sonames missing** — `libhidltransport.so` (515 ELFs), `libhwbinder.so` (367), `libprotobuf-cpp-full.so` (20), `libprotobuf-cpp-lite.so` (8) | **0 missing**; 170 distinct VNDK libs, all in VNDK 30 (B8 also ships its own `libhidltransport.so`/`libhwbinder.so` shims + `libprotobuf-cpp-*-3.9.1.so`) | B8 is the only one of the two that runs against a stock A16 VNDK set without backporting VNDK 29 |
| vendor VINTF manifest | v1.0, `target-level="4"`, 96 `<hal>` entries | v2.0, `target-level="4"`, 91 `<hal>` entries, AIDL power/light/vibrator, audio 6.0, composer 2.4, mapper/allocator 4.0, gnss 2.1/4.0, health 2.1 … | **target-level 4 fails A16 `checkvintf`** (no FCM level-4 fragment → `checkDeprecation` error); device tree needs target-level 5 + `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE` for vendor HALs (76 of B8's 124 instances / 82 of A5's 124 are not in the A16 FCM union). B8 is the newer HAL set |
| device compat matrix | `<vendor-ndk>29</vendor-ndk>`, `<system-sdk>29</system-sdk>` | `<vendor-ndk>30</vendor-ndk>`, `<system-sdk>29</system-sdk>` | A16: `PLATFORM_SYSTEMSDK_VERSIONS` starts at 29; framework manifest must advertise `vendor-ndk 30` ⇒ `PRODUCT_EXTRA_VNDK_VERSIONS += 30` |
| vendor sepolicy | `plat_sepolicy_vers.txt` = 29.0 | **30.0** | A16 `PLATFORM_SEPOLICY_COMPAT_VERSIONS := 29.0 30.0 31.0 32.0 33.0 34.0` → both inside; 30.0 mapping exists in A16 (`mapping/30.0.cil`) |
| vendor files | 3499 files + 240 symlinks, 738.22 MiB | 3662 files + 244 symlinks, 700.18 MiB | +414 added (70.66 MB), −247 removed (74.12 MB), 2923 changed, 569 identical |
| partitions | system / product / vendor / **csc** | system / product / vendor / **system_ext** | tree: add system_ext, drop csc |
| kernel modules | 39 `.ko`, vermagic **4.14.117** | 39 `.ko`, vermagic **4.14.190** (+`modules.load`, `modules.softdep`) | modules must match the running kernel: decision point (A5 4.14.117 kernel has source; B8 4.14.190 has none) |
| top `vbmeta` | testkey RSA-4096, CHAIN **recovery** + CHAIN vbmeta_system, rollback 0 | same testkey, **no CHAIN recovery**, CHAIN vbmeta_system | TWRP verification path on B8 unresolved; do not flash |
| `vbmeta_system` | Vsmart RSA-2048, rollback index 1606780800 | same key, rollback index **1619827200** | one-way door if RPMB enforcement is active; do not flash |

**Verdict in one line**: take B8's `/vendor` (blobs + VINTF manifest/matrix + vendor sepolicy +
props + fstab) as the blob base for crDroid 16; keep the A5 bootloader/`vbmeta` chain (and, unless
decided otherwise, the A5 4.14.117 kernel with A5 modules); do **not** flash any B8 firmware blob
(xbl/abl/tz/vbmeta_system) or the B8 OTA to the phone.

---

## 1. Inventory: B8 vs A5 vendor

Method: the complete B8 vendor image was rdumped in WSL (`/root/r373/vendor`, 708 MB image) and
walked with `agents_out/_r3_73/inventory.py` (sha1 per file, symlink-aware). A5 baseline is
`agents_out/_r3_blobs/vendor_inventory.tsv` (same format, same walker). Area censuses and deltas in
`agents_out/_r3_73/{census_a5.txt,census_b8.txt,delta_*.txt,diff_added.txt,diff_removed.txt,diff_changed.txt}`.

### 1.1 Size and counts

| | A5 | B8 | Δ |
|---|---:|---:|---:|
| entries (files + symlinks) | 3739 | 3906 | +167 |
| files | 3499 | 3662 | +163 |
| symlinks | 240 | 244 | +4 |
| bytes | 774,078,577 (738.22 MiB) | 734,176,198 (700.18 MiB) | −39.9 MB |
| `lib/*.so` (+ subdirs) | 2031 files, 369.5 MB | 2070 files, 325.1 MB | |
| `lib64/*.so` (+ subdirs) | 503 files, 243.2 MB | 549 files, 240.4 MB | |
| `bin` (incl. `bin/hw`) | 139 + 52 | 134 + 48 | |
| `etc` (root) | 99 files | 111 files (B8 adds `recovery-from-boot.p` 10,713,168 B) | |
| `firmware/` | 84 files | 61 files | |
| `app/` | 21 | 15 | |
| `overlay/` | 7 | 3 | |
| `.ko` modules | 39 + `modules.alias`, `modules.dep` | 39 + `modules.alias`, `modules.dep`, `modules.load`, `modules.softdep` | |
| `etc/vintf` | 7 files | 25 files (23 fragments + manifest + matrix) | |
| `etc/selinux` | 12 files | 15 files (+3 sha256 claim files, denial metadata) | |

Diff vs A5 (`inventory_stats.json`):

| change | count | bytes | top dirs |
|---|---:|---:|---|
| added | 414 | 70,657,052 | lib 91, lib64 97, etc 179, bin 36, odm 5, overlay 2, app 1, firmware 1, radio 1, `recovery-from-boot.p` 1 |
| removed | 247 | 74,123,015 | lib 59, lib64 54, etc 46, bin 41, firmware 25, app 8, odm 7, overlay 6, `manifest.xml` 1 |
| changed (same path, different content) | 2923 | 557.2 MB (A5) → 520.7 MB (B8) | lib 2099, lib64 524, bin 149, etc 112 |
| identical | 569 | — | — |

Note on "blobs count": of the 3662 B8 vendor files, the bulk are shared libraries (lib 2070,
lib64 549 — MLP/ox2/ox3 platform blobs) plus the 39 kernel modules; the vendor manifest is 91 HAL
entries (B8) vs 96 (A5).

### 1.2 Identity / build props

| prop | A5 | B8 |
|---|---|---|
| `ro.vndk.version` (`vendor/default.prop`) | 29 | **30** |
| `ro.vendor.build.version.sdk` | 29 | 30 |
| `ro.vendor.build.version.release` | 10 | 11 |
| `ro.vendor.build.fingerprint` | `vsmart/juniper_open/juniper:10/QKQ1.200603.001/V441A_OPN_U_A5_201208:user/release-keys` | `vsmart/juniper_open/juniper:11/RKQ1.201105.002/V441A_OPN_U_B8_210521:user/release-keys` |
| `ro.vendor.build.security_patch` | 2020-12-01 | 2021-05-01 |
| `ro.product.first_api_level` | 29 | 29 |
| `ro.vendor.build.tags` | release-keys | release-keys (but `vbmeta_system` product/system_ext props say `user/test-keys`, see §2.6) |

### 1.3 VINTF device manifest (vendor)

- A5: `vendor/etc/vintf/manifest.xml` — `<manifest version="1.0" type="device" target-level="4">`,
  96 `<hal>` entries (all `format="hidl"`), plus a legacy root-level `vendor/manifest.xml`.
- B8: `vendor/etc/vintf/manifest.xml` — `<manifest version="2.0" type="device" target-level="4">`,
  91 `<hal>` entries; 23 fragment files in `vendor/etc/vintf/manifest/` (25 files in `etc/vintf`
  incl. `compatibility_matrix.xml`).
- `target-level` is **4 (Q) on both** → from the framework's point of view A5 and B8 are the same
  generation (see §2.4).

HAL deltas A5 → B8 (`_r3_b8/{a5,b8}_hal.txt`, full lists; notable lines):

| area | A5 | B8 |
|---|---|---|
| audio | `android.hardware.audio 5.0`, effect 5.0 | **6.0** (`audio@6.0-impl`, `audio.effect@6.0-impl`, AIDL-named `bin/hw/android.hardware.audio.service`) |
| power / light / vibrator | HIDL power 1.0, light 2.0, vibrator 1.0 | **AIDL**: `android.hardware.power.IPower/default`, `android.hardware.light.ILights/default`, `android.hardware.vibrator.IVibrator/default` (`android.hardware.power-service`, `android.hardware.lights-service.qti`, `vendor.qti.hardware.vibrator.service`) |
| composer | 2.3 | **2.4** (`android.hardware.graphics.composer@2.4-service`) |
| allocator / mapper | allocator 2.0, mapper 2.1 | **allocator 3.0,4.0; mapper 3.0,4.0** (+ `vendor.qti.hardware.display.allocator/mapper 3.0,4.0`) |
| gnss | 1.1 (vendor.qti.gnss 1.2/2.1/3.0) | **2.1** (`gnss@2.1-service-qti`) + vendor.qti.gnss **4.0** |
| health | 2.0 | **2.1** (`health@2.1-service`, `health@2.0-impl-2.1-qti`) |
| keymaster | 4.0 | **4.0 and 4.1** (`keymaster@4.0-service-qti` old + new `keymaster@4.1-service-qti`) |
| drm | 1.0/1.2 (`drm@1.2-service.widevine`, clearkey) | **1.3** (`drm@1.3-service.widevine`, `drm@1.3-service.clearkey`) |
| cas | 1.1 | **1.2** |
| neuralnetworks | 1.2 | **1.3** (`neuralnetworks@1.3-service-qti` 2.4 MB) |
| secure_element | 1.0 | **1.2** |
| sensors | 1.0 | **2.0** (`sensors@2.0-service.multihal`) |
| thermal | 1.0 | **1.0, 2.0** (`thermal@2.0-service.qti`) |
| wifi | 1.3 / hostapd 1.1 / supplicant 1.2 | **1.4 / hostapd 1.2 / supplicant 1.3** |
| uceservice | 2.1 | **2.2** |
| ims / imsrtp | radio.ims 1.5, imsrtpservice 2.1 | **radio.ims 1.6, imsrtpservice 3.0**, + `vendor.qti.ims.factory 1.0` |
| dropped in B8 | `vendor.fpsensor.hardware.fpsensorhidlsvc 2.0`, `vendor.qti.hardware.qdutils_disp 1.0`, `vendor.qti.hardware.scve.{objecttracker,panorama} 1.0`, `vendor.qti.hardware.wigig.* 1.0`, `vendor.qti.hardware.radio.qcriNvOpt 1.0`, `vendor.qti.hardware.bluetooth_sar 1.0` (→1.1), `btconfigstore 1.0` (→2.0), `esepowermanager 1.0` (→1.1), `perf 2.0` (→2.2), `servicetracker 1.1` (→1.2), `vendor.display.config 1.11` (→2.0), `com.qualcomm.qti.ant` (→`com.dsi.ant`), `com.qualcomm.qti.uceservice 2.1` (→2.2) | (adds `vendor.qti.hardware.cacert 1.0`, `dsp 1.0`, `embmssl 1.1`, `qccvndhal 1.0`) |
| unchanged key HALs | keymaster 4.0, gatekeeper 1.0, fingerprint 2.1 (`android.hardware.biometrics.fingerprint 2.1`), radio 1.4/1.2 (HIDL), bluetooth 1.0, usb, memtrack, omx 1.0, soundtrigger 2.1, schedulerservice/sensorservice framework HALs | same |

### 1.4 Device compatibility matrix (`vendor/etc/vintf/compatibility_matrix.xml`)

| | A5 | B8 |
|---|---|---|
| root | `<compatibility-matrix version="1.0" type="device">` | same |
| vendor-ndk | `<version>29</version>` (no `<library>` children) | `<version>30</version>` |
| system-sdk | `<version>29</version>` | `<version>29</version>` |
| required framework HALs | `schedulerservice`, `sensorservice`, `android.hidl.allocator`, `manager`, `memory`, `token`, `android.system.wifi.keystore` (`optional="false"`) | same set |
| optional extras | `vendor.qti.hardware.sigma_miracast` | same + `vendor.qti.hardware.qccsyshal 1.0` added |

### 1.5 Kernel modules

- A5: 39 `.ko` + `modules.alias` + `modules.dep`, vermagic `4.14.117-perf+`.
- B8: the **same 39 module names**, vermagic `4.14.190-perf+`, plus new `modules.load` and
  `modules.softdep` (modprobe metadata; B8's `vendor/bin/install-recovery.sh` era init scripts
  use them). Module set adds nothing new by name; content/vermagic differ.
- A B8 vendor + A5 kernel (4.14.117) cannot load B8's `.ko` (vermagic mismatch): either use the
  B8 4.14.190 kernel (prebuilt only — no public 4.14.190 SM6125 source, r3_39 §4.2) or swap the
  vendor modules for A5's 4.14.117 `.ko` set. Kernel sees the same module list either way
  (r3_39: module names identical), so the A5 module set is the matching pair for the buildable
  4.14.117 kernel.

### 1.6 Vendor SELinux files

| file | A5 | B8 |
|---|---:|---:|
| `plat_sepolicy_vers.txt` | 29.0 (5 B) | **30.0** (5 B) |
| `vendor_sepolicy.cil` | 530,016 B | 642,994 B (7273 lines; `_30_0` 5248 occurrences on 3183 lines, `_29_0` 0) |
| `plat_pub_versioned.cil` | 764,329 B | 874,159 B |
| `precompiled_sepolicy` | 708,920 B | 794,636 B (sha256 `755674ed…`) |
| `precompiled_sepolicy.plat_sepolicy_and_mapping.sha256` | (A10 plat hash) | `33f33d5a4df55942ee34cfc67708f30d26d07cfcc1bed30bb69abf30b01b623c` |
| `…product_sepolicy_and_mapping.sha256` | — | `4cf6ecbf736976c77c7ab659c18c0f0b15f0d248dad59fbaf1ac2ae4550ab858` |
| `…system_ext_sepolicy_and_mapping.sha256` | — | `b0a47b453b90c52ca8f9fd92e26aa08e5124f5a305bd3fe48f8b6442b1ace1cb` |
| `vendor_file_contexts` | — | 77,024 B / 765 lines |
| `vendor_property_contexts` | — | 17,467 B / 330 lines |
| `vendor_hwservice_contexts` | — | 10,726 B / 102 lines |
| `vendor_service_contexts`, `vndservice_contexts`, `vendor_seapp_contexts`, `selinux_denial_metadata` | — | 214 B, 553 B, 1624 B, 1459 B |
| `vendor_mac_permissions.xml` | — | 6,227 B |

(sha256: `vendor_sepolicy.cil` `3b51a5a4…`, `plat_pub_versioned.cil` `e945fc99…`.)
B8 `vendor_sepolicy.cil` is a 30.0 policy (all versioned attributes `*_30_0`), A5 is 29.0.

### 1.7 Notable content changes (non-HAL)

- **NFC is removed in B8**: `android.hardware.nfc@1.2-service.sec`, `libnfc-nci.conf`,
  `libnfc-sec-vendor.conf`, `sec_s3nrn81/82` rfreg+firmware, `nfc_nci_sec.so`, `libnfc-*SN100*.conf`,
  `odm/etc/permissions/sku_nfc/*`, `odm/etc/vintf/manifest_nfc.xml`; B8 has
  `odm/etc/vintf/manifest_nonnfc.xml` (B8 OPN build is the non-NFC SKU). The RUS phone is NFC
  (`androidboot.nfc=true`), so NFC becomes an explicit **A5→B8 hybrid** item (see r3_71).
- **ODM CSC removed**: `odm/csc/OPN/build.prop`, `odm/csc/RUS/build.prop` gone in B8 (B8 is
  `juniper_open`, no region csc); `odm/etc/media_profiles_V1_0.xml` added; `odm/etc/passwd`,
  `group`, `NOTICE.xml.gz` added.
- **apps**: `apps/ConnectionSecurityService` and `TrustZoneAccessService` APKs removed; left:
  CACertService, CneApp, IWlanService, TimeService, pasrservice.
- **overlay**: adds `WifiResTarget.apk`, `aptxalsOverlay.apk`; removes the 6 `*ResCommon.apk`.
- **vendor shims for HIDL**: B8 adds `lib/libhidltransport.so` (2812 B), `lib/libhwbinder.so`
  (2796 B) and 64-bit `lib64/libhidltransport.so`, `lib64/libhwbinder.so` (10824 B each) — so
  B8 does not rely on the VNDK for them (A5 does; see §2.2). Also `libprotobuf-cpp-full-3.9.1.so`
  / `libprotobuf-cpp-lite-3.9.1.so` (B8) replace the unversioned A5 `libprotobuf-cpp-full.so` /
  `-lite.so`.
- **install-recovery**: B8 moves the script to `vendor/bin/install-recovery.sh` (+
  `vendor/recovery-from-boot.p` 10,713,168 B, `vendor/bin/applypatch` 279,512 B); r3_39 §3.9.
- **fstab**: B8 `vendor/etc/fstab.default` (5310 B, UFS) + `fstab.emmc` (5424 B, eMMC FBE v2),
  suffix-driven; A5 `fstab.qcom` + DT fstab. `vendor/etc/init` 87→92 files.
- **other adds**: `lib/hw/vulkan.adreno.so` 1.45 MB / lib64 1.89 MB, `libVkLayer_q3dtools.so`,
  `libgpudataproducer.so`, `libwvdrmengine.so` dropped (`libwvhidl.so` → lib64),
  `lib/libril-qc-logger.so`; `etc/sensors` 40→129 files (protobuf `.proto`), `etc/seccomp_policy`
  2→9 files, `etc/permissions` 38→42, `etc/vintf` 7→25; `firmware/` 84→61 (adds `a618_gmu.bin`;
  drops the a225/a300/a330/a420/a530/a540/leia GPU fw, `AbovCapSense.BIN`, sec_s3nrn8x firmware,
  wigig); `bin/hw` audio/cas/drm/gnss/composer/health/keymaster 4.1/lights/neuralnetworks/power/
  sensors 2.0/thermal 2.0/esepowermanager/perf 2.2/qccvndhal/servicetracker 1.2/vibrator.

---
## 2. Compatibility with crDroid 16 (Android 16)

"crDroid 16 system" here = A16 platform (`android16-release`, API 36 / vFRC 202504) built for the
juniper device tree. The A16 facts below are from source cloned under `agents_out/_r3_vndk29/`
(`build.a16/core/{config.mk,board_config.mk,product_config.mk,Makefile,version_util.mk,main.mk}`,
`build.a16/target/product/gsi_release.mk`, `build_soong.a16/android/{vintf_data.go,vintf_fragment.go}`,
`system_linkerconfig.a16`, `system_core.a16`, fetched libvintf `*16.{cpp,h}`, `web/`), plus
`list_repo.py`/`fetch_project_list.py` probes of android15/16-release. Each subsection: what A16
requires, then how A5 vs B8 measure up.

### 2.1 VNDK 30 vs 29 on Android 16: A16 ships only VNDK 30..34

- **android16-release has no VNDK 29 at all.** `prebuilts/vndk` on android16-release lists only
  `v30 .. v34` (v29 = 404; v29 exists only on ≤ android15-release). `packages/modules/vndk/apex/Android.bp`
  defines `apex_vndk` for 30..34 (`system_ext_specific: true`); GSI
  `gsi_release.mk:64`: `PRODUCT_EXTRA_VNDK_VERSIONS := 30 31 32 33 34`.
- **How extra VNDK versions get into a build** (the knob the juniper tree must set for B8):
  - `build.a16/core/main.mk:996` auto-includes `com.android.vndk.v$(vndk_ver)` for every
    `PRODUCT_EXTRA_VNDK_VERSIONS` entry (+ `llndk.libraries.txt`).
  - `board_config.mk:992-1002` (`check_vndk_version`) errors out with **`VNDK version N not found`**
    if `prebuilts/vndk/vN/*/Android.bp` does not exist — so `PRODUCT_EXTRA_VNDK_VERSIONS += 29` on a
    clean A16 tree is a build error, `+= 30` is valid.
  - `vintf_data.go:108-115` → `AssembleVintf.cpp:609-612`: the **system_ext framework manifest** gets
    `<vendor-ndk><version>N</version></vendor-ndk>` entries from `PROVIDED_VNDK_VERSIONS` =
    `ExtraVndkVersions()` = `PRODUCT_EXTRA_VNDK_VERSIONS` (this is what satisfies the device
    compatibility matrix's `<vendor-ndk>` check, §2.3). `PLATFORM_SYSTEMSDK_VERSIONS` =
    29..36 (`version_util.mk:181-190`, `PLATFORM_SYSTEMSDK_MIN_VERSION := 29`), so the device
    matrix's `<system-sdk>29</system-sdk>` is covered on any A16 build.
- **ELF dependency census** (`agents_out/_r3_73/elfscan.py`, full DT_NEEDED walk of every ELF in the
  tree; `elf_compat.json`): A5 classified against its own `vndk29` lists, B8 against `vndk30` lists
  (lists extracted in WSL `/root/r373/vndk29`, `/root/r373/vndk30`):

  | | A5 (vs VNDK 29) | B8 (vs VNDK 30) |
  |---|---:|---:|
  | ELF files | 2954 (2163×32, 791×64) | 3012 (2188×32, 824×64) |
  | DT_NEEDED entries | 23335 | 23457 |
  | resolved in `/vendor/lib*` (vendor-owned) | 2801 | 3050 |
  | VNDK core (`vndkcore`) | 980 | 1052 |
  | VNDK-SP | 8141 | 7688 |
  | VNDK-private | 0 | 0 |
  | LLNDK | 11404 | 11658 |
  | unresolved | 9 → `libgcc.so` only | 9 → `libgcc.so` only |
  | distinct VNDK libs used | 157 | 170 |

  `libgcc.so` is referenced only by Qualcomm DSP skeleton libs (`lib*/rfsa/adsp/*_skel.so`), loaded
  by the ADSP loader, not by the vendor linker namespace — same in both trees, not an issue.
- **Cross-version check** (`cross()` in `elfscan.py`):
  - `a5_used_not_in_vndk30` = **4 sonames**, i.e. an A5 vendor tree pointed at a stock A16 VNDK 30
    lacks these (the whole VNDK-29 snapshot would have to be backported to get them — that is the
    r3_91 path, not stock A16):

    | soname | in VNDK 29 | in VNDK 30 lists | A5 vendor ELFs needing it (32/64; in `bin/`) | examples |
    |---|---|---|---:|---|
    | `libhidltransport.so` | `vndksp.libraries.29.txt` | **absent** (core/sp/priv/llndk) | 515 (286/229; 66) | `bin/hw/android.hardware.audio@2.0-service`, camera provider 2.4, `lib/android.hidl.base@1.0.so`, almost every `bin/hw/*` |
    | `libhwbinder.so` | `vndksp.libraries.29.txt` | **absent** | 367 (197/170; 41) | HIDL services (`audio@2.0-service`, `keymaster@4.0-service-qti`, `health@2.0-service`, …) |
    | `libprotobuf-cpp-full.so` | `vndkcore.libraries.29.txt` | **absent** | 20 (10/10; 2) | `sensors.qti`, `neuralnetworks@1.2-service-qti`, `libril-qc-hal-qmi.so`, `libssc.so`, `libsettings.so` |
    | `libprotobuf-cpp-lite.so` | `vndkcore.libraries.29.txt` | **absent** | 8 (5/3; 1) | `drm@1.2-service.clearkey`, `libwvhidl.so`, `libwebrtc_audio_preprocessing.so`, `libmediadrm/libwvdrmengine.so` |

    In Android 11 HIDL's transport layer was folded into **`libhidlbase.so`** (which *is* in
    `vndksp.libraries.30.txt`, next to `libhidlmemory.so`; `libhidltransport.so`/`libhwbinder.so`
    are in no VNDK-30 list). `libprotobuf-cpp-{full,lite}` were VNDK-core in 29 and are not VNDK
    libs in 30.
  - `b8_used_not_in_vndk29` = **25 sonames** (the reverse test): `android.frameworks.cameraservice.service@2.1.so`,
    `android.hardware.audio@6.0.so`, `audio.effect@6.0.so`, `audio.common@6.0.so`, `camera.device@3.6.so`,
    `cas@1.2.so`, `drm@1.3.so`, `gnss@2.1.so`, `gnss.measurement_corrections@1.1.so`, `allocator@4.0.so`,
    `composer@2.4.so`, `mapper@4.0.so`, `health@2.1.so`, `keymaster@4.1.so`, `light-V1-ndk_platform.so`,
    `neuralnetworks@1.3.so`, `power-V1-ndk_platform.so`, `radio@1.5.so`, `secure_element@1.2.so`,
    `sensors@2.1.so`, `vibrator-V1-ndk_platform.so`, `wifi@1.4.so`, `wifi.hostapd@1.2.so`,
    `wifi.supplicant@1.3.so`, `libgralloctypes.so`. So B8 is *not* usable on a VNDK-29 system
    (irrelevant for crDroid 16, but it pins the direction: **B8 needs 30, and 30 is what A16 has**).
- **B8 ships its own shims for the 4 vanished sonames**:
  - `vendor/lib{,64}/libhidltransport.so` and `libhwbinder.so` are **empty stub ELFs** (2812/2796 B
    32-bit, 10824 B 64-bit; SONAME + `NEEDED libc++ libc libm libdl`; `readelf -sW`: 2 dynsym
    entries, the only symbol is an undefined `__cxa_finalize@LIBC`). They exist only so the
    23 (resp. 13) B8 vendor ELFs whose `DT_NEEDED` still names them load; the HIDL symbols come
    from `libhidlbase.so` (22 of the 23 also need `libhidlbase`). They sit in `/vendor/lib*`, which
    is the first search path of the vendor `default` namespace (§2.2).
  - `vendor/lib{,64}/libprotobuf-cpp-full-3.9.1.so` (2.31 MB / 1.65 MB) and
    `libprotobuf-cpp-lite-3.9.1.so` (499 KB / 358 KB); 9 and 17 B8 vendor ELFs use them.
  - Both trees also ship the VNDK-extension dir `/vendor/lib/vndk/` (`libstagefright_foundation.so`,
    `libstagefright_omx.so`), searched first by the `vndk` namespace.
- **Verdict §2.1**: B8's vendor ELF set is complete against a stock A16 VNDK 30 apex (0 missing
  VNDK sonames); A5's is only complete against VNDK 29, which stock A16 no longer contains. Cost
  B8-on-A16: `PRODUCT_EXTRA_VNDK_VERSIONS += 30` (one line). Cost A5-on-A16: backport the whole
  VNDK-29 snapshot + apex definition (r3_91), or hack the 4 sonames.

### 2.2 Linker namespaces on A16 (`system/linkerconfig`)

- **Vendor process `default` namespace** (`contents/namespace/vendordefault.cc`): search paths
  `/odm/${LIB}`, `/vendor/${LIB}`, `/vendor/${LIB}/hw`, `/vendor/${LIB}/egl`; requires
  `LLNDK_LIBRARIES_VENDOR`; and **only if `IsVendorVndkVersionDefined()`** links to the `vndk`
  namespace with `VNDK_SAMEPROCESS_LIBRARIES_VENDOR` + `VNDK_CORE_LIBRARIES_VENDOR`.
- **`vndk` namespace** (`contents/namespace/vndk.cc:57-110`): search order
  1. VNDK extensions: `/odm/${LIB}/vndk-sp`, `/vendor/${LIB}/vndk-sp` (+ `/odm/${LIB}/vndk`,
     `/vendor/${LIB}/vndk` outside the system section);
  2. **`/apex/com.android.vndk.v<VENDOR_VNDK_VERSION>/${LIB}`** (line 82), plus permitted
     `…/${LIB}/hw` for vendor SP-HALs (lines 94-95);
  3. LLNDK libraries from the system (`AddLlndkLibraries`).
  `VENDOR_VNDK_VERSION` = `ro.vndk.version`
  (`generator/variableloader.cc:42` → `GetVendorVndkVersion()`); `contents/context/context.cc`
  `IsVndkAvailable()` = "any installed apex named `com.android.vndk.*`", `IsSectionVndkEnabled()`
  for vendor = `IsVendorVndkVersionDefined()`.
- **Consequence**:
  - B8 vendor carries `ro.vndk.version=30` (`vendor/default.prop:4`) → vendor binaries look in
    `/apex/com.android.vndk.v30/lib{,64}`. With `PRODUCT_EXTRA_VNDK_VERSIONS += 30` the A16 build
    installs exactly that apex (main.mk:996); `prebuilts/vndk/v30` provides its contents. The
    vendor's own `/vendor/lib (lib64)` stubs/sonamed protobuf resolve in step 3 of `default`
    (search path `/vendor/${LIB}`), before any vndk link is consulted.
  - A5 vendor carries `ro.vndk.version=29` → `/apex/com.android.vndk.v29/lib{,64}` **does not exist**
    on a stock A16 build → not only the 4 sonames above, but every VNDK-core / VNDK-SP lookup through
    the vndk namespace fails, unless the v29 apex is backported too (r3_91). Pointing A5's vendor at
    the v30 apex by editing `ro.vndk.version` would still leave the 4 sonames missing (no shims in
    A5 vendor) plus symbol-version skew.
- **LLNDK**: A5 11,404 and B8 11,658 DT_NEEDED entries resolve against the A16 LLNDK list
  (`llndk.libraries.txt` auto-included by main.mk:997); LLNDK is the ABI-stable vendor<->system
  surface on A16, so both trees benefit equally. `libgcc.so` (DSP skels) is outside all namespaces
  in both.

### 2.3 VINTF on A16: `target-level="4"` fails the build; target-level 5 + a device framework matrix fragment works

**What the two vendors ship**

| | A5 | B8 |
|---|---|---|
| `vendor/etc/vintf/manifest.xml` | v1.0, `target-level="4"`, + 5 fragments → 96 `<hal>` | v2.0, `target-level="4"`, + 22 fragments (23 files in `manifest/`) → 91 `<hal>` |
| distinct manifest instances (HIDL+AIDL) | 124 | 124 |
| `vendor/etc/vintf/compatibility_matrix.xml` | v1.0, 8 `<hal>` (7 required + 1 optional), `<vendor-ndk>29</vendor-ndk>`, `<system-sdk>29</system-sdk>` | v2.0, 9 `<hal>` (7 required + 2 optional), `<vendor-ndk>30</vendor-ndk>`, `<system-sdk>29</system-sdk>` |

**What A16 does (all build-time; no boot-time VINTF gate)**

- `PRODUCT_ENFORCE_VINTF_MANIFEST := true` is forced readonly (`config.mk:779-785`, overrides obsolete).
  Full builds run `checkvintf --check-compat --dirmap /system,/vendor,/odm,/product,/system_ext,/apex`
  (`Makefile:5451-5510`) with `--property ro.product.first_api_level=$(PRODUCT_SHIPPING_API_LEVEL)`.
  `--kernel` is passed **only** if `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS=true`
  (`Makefile:5464-5469`), which defaults to true when `PRODUCT_SHIPPING_API_LEVEL >= 29`
  (`product_config.mk:512-517`) → the device tree **must** set
  `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS := false` (as LineageOS 23.2 sm6125-common
  `common.mk:106` does); `checkvintf` then skips kernel requirements
  (`check_vintf.cpp:337-339`, `:398-399 flags.disableRuntimeInfo()`). With `--kernel`, a 4.14
  kernel cannot match A16's FCM kernels (4.19…6.12) → INCOMPATIBLE.
- A full `--check-compat` run = `checkAllFiles` (`check_vintf.cpp:392-450`):
  1. `checkCompatibility` (`VintfObject.cpp:696-752`):
     - device manifest vs **combined framework matrix** — `CompatibilityMatrix::combine(deviceLevel,
       kernelLevel, fragments)` (`cm16.cpp:335-387`): UNSPECIFIED-level fragments (the generated
       `compatibility_matrix.device.xml` = "device_fcm": `<sepolicy>` ranges from
       `PLATFORM_SEPOLICY_VERSION`/`PLATFORM_SEPOLICY_COMPAT_VERSIONS` + `<avb>`, see
       `vintf_compatibility_matrix.go:259-271`) are filled to `deviceLevel` and `addAll`'d;
       `level == deviceLevel` → `addAll`; `level > deviceLevel` → `addAllAsOptional` (HALs, xmlfiles,
       kernels only; sepolicy/avb/vndk/system-sdk ignored).
       `HalManifest::checkCompatibility` for a DEVICE manifest (`hm16.cpp:453-501`) checks **only**
       sepolicy version ∈ ranges and the kernel — **A16 removed the HAL-presence check and
       `MatrixHal::optional`** (`hm15.cpp:328` still has it; docs: "the optional tag isn't supported
       in Android 16 and higher").
     - framework manifest vs **device compatibility matrix** (`hm16.cpp:393-469`):
       `checkVendorNdkCompatibility` — the device matrix's `<vendor-ndk><version>` (30 for B8, 29
       for A5) must appear in the framework manifest's `<vendor-ndk>` list, and every `<library>`
       child of the matrix must be present in it (our matrices list **no** `<library>` children →
       version match only). The framework manifest gets its `<vendor-ndk>` entries from
       `PROVIDED_VNDK_VERSIONS` = `PRODUCT_EXTRA_VNDK_VERSIONS` (`vintf_data.go:108-115` →
       `AssembleVintf.cpp:609-612`) ⇒ **`PRODUCT_EXTRA_VNDK_VERSIONS += 30` is mandatory for a B8
       vendor** (else: "Vndk version 30 is not supported").
       `checkSystemSdkCompatibility` — device `<system-sdk>29</system-sdk>` ⊆
       `PLATFORM_SYSTEMSDK_VERSIONS` (29..36, `version_util.mk:181-190`) → OK for both.
  2. **`checkDeprecation`** (`VintfObject.cpp:978-1057`): picks the fragments whose
     `level() == deviceManifest->level()`; **if there is none → NAME_NOT_FOUND "Cannot find framework
     matrix at FCM version N."** → error → build fails.
  3. `checkUnusedHals` only when `targetFcm >= 5` (R) or a product/system_ext FCM extension exists
     (`check_vintf.cpp:439-443`).
- **A16 ships no FCM level 4.** Installed framework matrices (`hardware/interfaces/compatibility_matrices/Android.bp`
  SYSTEM_MATRIX_DEPS + `cm_Android.bp`): levels **5, 6, 7, 8, 202404, 202504** (+202604 only with
  `release_aidl_use_unfrozen`) and `compatibility_matrix.device.xml`. `android14-release` still has
  `compatibility_matrix.4.xml` (518 lines); **`android15-release` and `android16-release` do not**.
  A16's `compatibility_matrix.5.xml` is an empty stub:
  `<compatibility-matrix version="1.0" type="framework" level="5">` — kept only to carry
  `kernel_config_r_5.4` (`cm_Android.bp`).
  ⇒ **Both stock manifests (`target-level="4"`) fail the crDroid 16 build** with
  `Cannot find framework matrix at FCM version 4.` This is not theoretical: the same failure hit
  LineageOS 21 trees after AOSP's "Remove Q matrices" change (LineageOS `android_hardware_interfaces`
  commit `7ad5797` "Revert^2 Remove Q matrices", deletes `compatibility_matrix.4.xml`; see
  whatawurst/android_device_sony_lilac issue #62, Nov 2024). Prior notes in r3_11/r3_13/r3_15/r3_107
  ("target-level 4 or 5 passes") considered only the `combine`/optional path, not `checkDeprecation`.
  - Escape hatch if level 4 must be kept: a `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE` fragment
    carrying `level="4"` is merged into `/system/etc/vintf/compatibility_matrix.device.xml`
    (`vintf_compatibility_matrix.go:206-236`; `mergeField` accepts a level when the other side is
    UNSPECIFIED) → supplies a level-4 fragment; you end up hand-writing a level-4 matrix anyway.
- **Target-level 5 is the practical choice** (the crDroid-16 A30s template: `manifest.xml:1`
  `target-level="5"`, 17 `<hal>`, with `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE :=
  hardware/samsung/vintf/samsung_framework_compatibility_matrix.xml`; LineageOS 23.2 sm6125-common
  goes further with a hand-written `target-level="7"` manifest, 49 `<hal>`, plus
  `hardware/qcom-caf/common/vendor_framework_compatibility_matrix.xml`):
  - `checkDeprecation`: level-5 fragment exists → pass (all ≥6 fragments skipped as `> deviceLevel`).
  - `checkUnusedHals` **now runs** (`targetFcm=5 >= R`, `VintfObject.cpp:1112-1138` →
    `HalManifest::checkUnusedHals`, `hm16.cpp:349-391`): every instance in the device manifest
    (HIDL and AIDL) must match the combined framework matrix (level-5 stub + device_fcm + all level
    ≥6 fragments added as optional; HIDL child-inheritance allowed via `hidlMetadata`).
  - Offline approximation against the A16 fragments 5..202504 (version-range semantics per
    `parse_string.cpp`: HIDL `2.0-1` = 2.0..2.1, AIDL `1-2` = 1..2): `agents_out/_r3_73/vintf_unused_check.py`:
    - **B8: 76 of 124 instances unmatched** — 71 vendor HALs (`vendor.*`, `com.qualcomm.*`,
      `com.dsi.ant`) + 5 AOSP ones that no longer exist as HIDL in the A16 FCM:
      `android.hardware.configstore@1.1 ISurfaceFlingerConfigs/default`,
      `android.hardware.gnss@1.0 IGnss/gnss_vendor`, `gnss@1.1 IGnss/default`,
      `android.hardware.memtrack@1.0 IMemtrack/default`, `android.hardware.thermal@1.0 IThermal/default`
      (memtrack/thermal are AIDL-only in A16 FCM; configstore is gone).
    - **A5: 82 of 124 unmatched** — the same 77 vendor entries plus A10-era HIDL
      `audio@5.0`, `audio.effect@5.0`, `light@2.0`, `power@1.0`, `vibrator@1.0` (A16 FCM has them only
      as AIDL or ≥6.0).
    - B8's structural matches include audio 6.0, camera.provider 2.4, cas 1.2, drm 1.3, gnss 2.1,
      allocator/mapper 4.0, composer 2.4, health 2.1, keymaster 4.1, sensors 2.1, wifi 1.4,
      AIDL power/light/vibrator (v1), plus child-inherited radio 1.4→1.6, soundtrigger 2.1,
      tetheroffload.control 1.0.
    - Fix (standard): list the device's own HALs in a **device framework compatibility matrix
      fragment** via `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE` (what LOS sm6125-common and the
      A30s template do) and/or drop stale AOSP entries from the manifest. B8 needs 76 entries, A5
      needs 82 (and 6 additional AOSP HIDL versions to replace with AIDL or drop).
  - Do **not** raise to 6/7/8 with stock B8 blobs: level 6+ fragments enumerate AIDL-only HALs
    (level 6: AIDL sensors/light/vibrator; 7: AIDL sensors 2.x; 8: AIDL power 4, sensors 2, thermal 1,
    memtrack 1, light 2; 202504: AIDL gnss 2-6 …). With `targetFcm` 7/8 the device would be required
    to expose AIDL variants that B8 does not ship; level 5 keeps the mandatory surface empty
    (`checkUnusedHals` is the only extra gate).
- **No boot-time gate**: A16 `init` does not link libvintf (checked `system_core.a16` clone
  android16-release @ 68be0c2: no `vintf`/`VintfObject` in init/*.cpp, no libvintf in init/Android.bp;
  android10–15 `selinux.cpp` likewise). `hwservicemanager` uses libvintf manifest getters for
  registration, not `checkCompatibility`. So the build-time `checkvintf --check-compat` is the gate.
- `Makefile:5276/:5316` also run `checkvintf --check-one` for `/system` (AOSP metadata vs its own
  matrices, device-independent) and `/vendor` (vendor manifest/matrix internal consistency — both
  stock trees are self-consistent).

| A16 build-time check | A5 (stock, as-is) | B8 (stock, as-is) |
|---|---|---|
| target-level 4 → `checkDeprecation` | **FAIL** (no FCM 4) | **FAIL** (no FCM 4) |
| target-level 5 + `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE` | PASS, needs 82 entries (incl. 6 stale AOSP HIDL versions) | PASS, needs 76 entries (5 AOSP + 71 vendor) |
| sepolicy version in range (29.0 / 30.0) | PASS | PASS |
| `<vendor-ndk>` match | needs v29 in framework manifest → v29 snapshot backport (r3_91) | `PRODUCT_EXTRA_VNDK_VERSIONS += 30` → PASS |
| `<system-sdk>29</system-sdk>` | PASS (29..36) | PASS (29..36) |
| kernel check (with `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS := false`) | skipped | skipped |
| `checkUnusedHals` (after level 5) | 82 unmatched → list/drop | 76 unmatched → list/drop |

### 2.4 Vendor SELinux: 30.0 (B8) vs 29.0 (A5) on A16

- Files: B8 `vendor/etc/selinux/plat_sepolicy_vers.txt` = **30.0**; `vendor_sepolicy.cil` 642,994 B /
  7273 lines, every versioned reference is `_30_0` (5248 occurrences on 3183 lines; zero `_29_0`);
  `plat_pub_versioned.cil` 874,159 B; `precompiled_sepolicy` 794,636 B; 3 sha256 claim files
  (plat `33f33d5a…`, product `4cf6ecbf…`, system_ext `b0a47b45…`) + `selinux_denial_metadata`.
  A5: 29.0; `vendor_sepolicy.cil` 530,016 B; `plat_pub_versioned.cil` 764,329 B;
  `precompiled_sepolicy` 708,920 B; 2 claim files (no system_ext).
- A16 mechanism (r3_06): `init` compares `/vendor/etc/selinux/precompiled_sepolicy.*_sepolicy_and_mapping.sha256`
  with the system's `/system/etc/selinux/*_sepolicy_and_mapping.sha256` (= sha256(plat_sepolicy.cil ‖
  mapping/<ver>.cil)); mismatch → **on-device `secilc`** compile:
  `plat_sepolicy.cil -m -M true -G -N -c 30 mapping/<vend_plat_vers>.cil -o … mapping/<ver>.compat.cil
  + system_ext/product policy + plat_pub_versioned.cil + vendor_sepolicy.cil`. On A16 the claim
  hashes differ from both A5's and B8's (different plat policy) → the on-device compile always runs
  for a stock vendor.
- A16 support for both versions: `PLATFORM_SEPOLICY_COMPAT_VERSIONS := 29.0 30.0 31.0 32.0 33.0 34.0`
  (+ 202404; + 202504 only if `< PLATFORM_SEPOLICY_VERSION`) — `config.mk:876-887`; the device_fcm
  `<sepolicy>` range is built from that list (`vintf_compatibility_matrix.go:259-271`) → 29.0 and
  30.0 both in range. `system/sepolicy/prebuilts/api/` on android16-release contains `29.0, 30.0,
  31.0, 32.0, 33.0, 34.0, 202404, 202504` → A16 builds generate `mapping/30.0.cil` and
  `30.0.compat.cil` (r3_06 saw `mapping/{30.0..34.0,202404,202504}.cil(+.compat.cil)` in the A16 GSI).
- Empirical: r3_06 **Test A** compiled A5's 29.0 vendor CIL against the A16 GSI plat_policy.cil +
  mapping/29.0.cil + 29.0.compat.cil with host secilc 3.12 `-c 30` → exit 0, 1,048,746 B output.
  The same replay for **B8's 30.0** was not run in this round (the A16 GSI image is no longer in WSL
  `/root/r306/gsi`); source-level evidence says it compile like 29.0. Baseline sanity run done this
  round: B8's own plat_sepolicy.cil + mapping/30.0.cil + system_ext/product/vendor CILs compile
  cleanly with secilc 3.12 `-c 30` (exit 0, 0 warnings, 798,390 B output,
  `agents_out/_r3_73/b8_self_30.bin`).
- Verdict: both 30.0 and 29.0 are accepted by A16; B8's 30.0 is the current-API path (no compat shim,
  mapping/30.0 is an A16 first-class compat level) — A5's 29.0 works via the same mechanism.
  Open check: actual 30.0 compile on A16 plat (GSI replay) at first build/boot.

### 2.5 AVB / vbmeta chain and the flashing risk of B8 firmware (do NOT flash B8 to the phone)

Re-verified this round with `agents_out/_r3_b8/vbcheck.py` (WSL `/root/b8/tools/dump_desc.py`):

| | A5 top `vbmeta` | B8 top `vbmeta` |
|---|---|---|
| image / blob | 8192 B / 4800 B | 8192 B / 4160 B |
| algorithm / key | 2 SHA256_RSA4096; **AOSP testkey** blob (pk sha256 `7728e30f…defef6`) | same AOSP testkey blob |
| rollback index / flags / RIL | 0 / 0 / 0 | 0 / 0 / 0 |
| descriptors | CHAIN **recovery** (ril 1, testkey pk); CHAIN vbmeta_system (ril 2, pk `22de3994…`); 6 PROP; HASH boot (size 12,726,272, salt `dc82a720…`); HASH dtbo (117,968); HASHTREE vendor (610,353,152) | CHAIN vbmeta_system (ril 2, pk `22de3994…`); **no CHAIN recovery**; 8 PROP (vendor/boot/dtbo fingerprints); HASH boot (size 15,425,536, salt `61ef174f…`); HASH dtbo (118,966); HASHTREE vendor (587,300,864, tree 4,632,576) |
| embedded boot vbmeta (AVBf) | 704 B | 896 B |

`vbmeta_system` (both): alg 1 SHA256_RSA2048, **Vsmart key** `22de3994…`; rollback index
**A5 1606780800 → B8 1619827200**; HASHTREE A5 product 930,607,104 / system 1,807,282,176; B8 product
1,498,243,072 / system 1,703,858,176 / **system_ext 344,961,024**. B8 quirk: product and system_ext
PROP fingerprints read `user/test-keys`.

What this means:

- The phone's current unlock/TWRP/AVB state (r3_23, r3_39 §4.1) rests on: A5 top vbmeta signed by
  the **AOSP testkey**, which the A5 ABL's `ValidateVbmetaPublicKey()` accepts regardless of lock
  state (RE'd `sub_AEB4`); `CHAIN recovery` (testkey) lets a testkey TWRP pass; the A5 boot wrapper
  neutralises `install-recovery.sh`.
- **Flashing the B8 OTA / B8 firmware / B8 `vbmeta_system` to the phone is a one-way, unverified
  risk and is not needed for the crDroid 16 blob port**:
  - `vbmeta_system` B8 rollback index 1619827200 > A5 1606780800; libavb rejects a lower rollback
    index against the stored one (`libavb 823-845`). If the A5 bootloader persists/compares RI in
    RPMB (unverified on juniper), reverting to A5 `vbmeta_system` afterwards fails.
  - All 17 `firmware-update/` blobs differ (abl.elf, xbl.elf, xbl_config, tz, km4, hyp, cmnlib,
    cmnlib64, devcfg, rpm, storsec, uefi_sec, imagefv, qupv3fw, BTFM, NON-HLOS/modem, dspso). The B8
    `abl.elf` (184,320 B, same size, different bytes) is **not** the binary that was RE'd for the
    testkey acceptance; B8 top vbmeta also has **no CHAIN recovery** → how B8's ABL verifies
    recovery/TWRP is unknown. Anti-rollback fuse behaviour (ARB) on juniper is unknown.
  - Consequence: stay on the A5 bootloader/firmware/vbmeta state on the phone (r3_39 §5).
- **The blob-port workflow needs none of that**: the crDroid 16 device tree builds its own `vendor`,
  `product`, `system`, `system_ext`, `boot` and `vbmeta*` images from the extracted B8 files
  (proprietary-files list), computing fresh hashtrees and signing with the tree's AVB keys
  (testkey re-sign flow of r3_23 — `build_boot_vbmeta.py` patches HASH + re-signs; for a built
  vbmeta_system the build signs it and the top vbmeta chains it). Only if the *stock B8 vendor
  partition image* were flashed byte-for-byte would B8's own vbmeta/hashtree matter — not the plan.
- If the project ever deliberately moves the phone to B8 firmware, the prerequisites are: RE B8
  `abl.elf` for `ValidateVbmetaPublicKey` + recovery verification, confirm RI enforcement/RPMB and
  ARB, then re-sign top vbmeta (testkey, rollback 0, flags 0, RIL 0) and chain a testkey
  vbmeta_system (r3_23 flow).

### 2.6 Kernel / modules / fstab / recovery coupling (B8 vendor on the A5 kernel)

- **Kernel modules are version-locked to the kernel**: A5 39 `.ko` modules vermagic
  `4.14.117-perf+`; B8 39 `.ko` (same names) vermagic `4.14.190-perf+` (+ `modules.load`,
  `modules.softdep`). B8's modules will not load on the A5 4.14.117 kernel and vice versa.
- B8's 4.14.190 kernel has **no public SM6125 source** (ginkgo-q-oss is 4.14.117) and is hardened
  (PAN, STATIC_USERMODEHELPER, DEBUG_FS=n, MODULE_FORCE_UNLOAD=n, CORESIGHT=n) → can only be used as
  a prebuilt boot image; the temp-root exploit (v3) targets the A5 4.14.117 config.
- For crDroid 16 built on the 4.14.117 kernel source (the only buildable SM6125 4.14 base): use the
  **A5 module set** (39 `.ko`, vermagic 4.14.117) with the B8 vendor blob set, or rebuild modules
  from the 4.14.117 source. Whether any B8 blob requires a 4.14.190-only kernel symbol is an open
  item (not verifiable host-side); the 39 module names are the same, so the delta is small.
- **fstab**: B8 `vendor/etc/fstab.default` (5310 B, UFS: ICE/wrappedkey/inlinecrypt/resize) +
  `fstab.emmc` (5424 B, FBE v2), suffix-driven; A5 `fstab.qcom` + DT fstab. A5's bootloader cmdline
  provides `androidboot.hardware=qcom`; without `androidboot.fstab_suffix=default` first-stage mount
  would look for `fstab.qcom`, which B8's vendor does not have → the built boot image cmdline
  (device tree) or a `fstab.qcom` copy must bridge this (r3_39 §4.3). `vendor/etc/init` 87→92 files.
- **install-recovery**: B8 moved to `vendor/bin/install-recovery.sh` + `vendor/etc/recovery-from-boot.p`
  (10,713,168 B) + `vendor/bin/applypatch` (279,512 B); the A5 `/init` BLKROSET wrapper does not
  carry over (r3_39 §3.9/§4.2).
- **NFC dropped in B8** (OPN non-NFC SKU): `android.hardware.nfc@1.2-service.sec`, `libnfc-*`,
  `sec_s3nrn81/82` firmware, `odm/etc/permissions/sku_nfc/*`, `manifest_nfc.xml` all removed; B8
  ships `odm/etc/vintf/manifest_nonnfc.xml` instead. The RUS phone has NFC → hybrid item: bring the
  A5 NFC stack + its manifest fragment/perms/firmware into the B8-based tree (r3_71).
- **Other content deltas** already inventoried in §1.7 (region `odm/csc` removed, apps/overlays
  changed, `firmware/` 84→61 — the 25 removed files are non-SM6125 GPU firmwares, NFC fw, wigig and
  `AbovCapSense.BIN`; SM6125's `a610_zap.*`/`a612_rgmu.bin` are kept and `a618_gmu.bin` is added).

## 3. Verdict

**Use the B8 (Android 11) vendor / system_ext / product blob set as the base for crDroid 16 —
offline, extracted into the device tree. Keep A5 on the phone (bootloader, firmware, vbmeta,
kernel). Do NOT flash the B8 OTA, B8 `firmware-update/` blobs, or B8 `vbmeta`/`vbmeta_system`.**

Reasons (all evidence in §1–§2):

1. B8 is the only one of the two that matches what A16 ships: vendor API 30 = VNDK 30 (= the lowest
   `prebuilts/vndk` in android16-release), SELinux policy version 30.0, 25 HAL sonames newer than
   A5's API 29 set, real `libprotobuf-cpp-full/lite-3.9.1.so`, AIDL light/power/vibrator.
2. A5 would need a VNDK 29 snapshot backported into the A16 tree (r3_91) **and** four sonames
   that no A16 VNDK ships (`libhidltransport.so`, `libhwbinder.so`, `libprotobuf-cpp-full.so`,
   `libprotobuf-cpp-lite.so`; 910 ELF DTs in A5 vs 0 in VNDK 30) — A5's copies exist and could be
   pulled in as shims, but B8 removes the problem (the HIDL transport pair is already an empty stub).
3. The A5 stock manifest is not "safer": both stock `target-level="4"` manifests **fail** the A16
   `checkDeprecation` (no level-4 framework matrix in A15/A16), so the device tree must ship its
   own `target-level="5"` manifest + `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE` fragment anyway —
   and B8 then needs 76 matrix entries vs 82 for A5 (and 6 fewer stale AOSP HIDL versions).
4. Not using B8 firmware: the gain would be zero for the crDroid 16 blob port (the crDroid build
   produces its own vendor/product/system_ext/system images and its own AVB-signed vbmeta), and the
   risk is real: B8 `vbmeta_system` rollback index 1619827200 > A5 1606780800 (libavb rejects a
   lower RI), B8 `abl.elf` was not the binary RE'd for testkey acceptance, B8 top vbmeta has no
   `CHAIN recovery`, ARB/fuse behaviour unknown, 17 firmware blobs differ (r3_39).

**Hybrid = B8 base + the A5-only pieces the RUS phone needs** (recommended form of "B8"):

| item | source | why |
|---|---|---|
| vendor / system_ext / product blobs (HALs, libs, etc, init, VINTF) | **B8** | §1, §2.1–2.4 |
| kernel + 39 `.ko` modules | **A5** (4.14.117) or rebuilt from the 4.14.117 source; B8 4.14.190 modules are vermagic-locked and have no source | §2.6 |
| NFC stack (`nfc@1.2-service.sec`, `libnfc-*`, `sec_s3nrn81/82` fw, `sku_nfc` perms, manifest fragment) | **A5** | B8 OPN non-NFC SKU dropped it (§2.6, r3_71) |
| region / `odm/csc` customisation, `AbovCapSense.BIN` (if touch fw is loaded from vendor) | **A5** | removed in B8 (§1.7) |
| `install-recovery` neutralisation + boot AVB wrapper | **A5 flow** (r3_23) ported to the crDroid boot image, adapted to B8's `vendor/bin/install-recovery.sh` | §2.6 |
| fstab bridge (`androidboot.fstab_suffix=default` in boot cmdline or `fstab.qcom` copy) | device tree | §2.6 |
| vbmeta / vbmeta_system / boot / dtbo | built & signed by the crDroid tree (testkey flow, r3_23) | §2.5 |

**Prerequisites checklist if a B8 vendor tree is built on crDroid 16 / android16-release**

1. `PRODUCT_EXTRA_VNDK_VERSIONS += 30` (board/device mk) — makes the framework manifest advertise
   `<vendor-ndk><version>30</version>`; also `BOARD_VNDK_VERSION := 30` (equivalently
   `ro.vndk.version=30` stays in `vendor/build.prop`).
2. `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS := false` (4.14 kernel vs A16 FCM kernels).
3. Device manifest: raise `target-level` to **5** (or keep 4 only with a hand-written level-4 fragment
   in `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE`); add `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE`
   with the 76 unmatched B8 instances (5 AOSP HIDL: `configstore@1.1`, `gnss@1.0` IGnss/gnss_vendor,
   `gnss@1.1` IGnss/default, `memtrack@1.0`, `thermal@1.0` + 71 vendor HALs; full list reproducible
   with `agents_out/_r3_73/vintf_unused_check.py`) or drop dead AOSP entries from the manifest.
   Keep `BOARD_SEPOLICY_VERS := 30.0` / `TARGET_KERNEL_VERSION` metadata consistent;
   `PLATFORM_SEPOLICY_VERSION` 202504 ∈ device_fcm range automatically.
4. Device compatibility matrix: keep `<vendor-ndk>30</vendor-ndk>`, `<system-sdk>29</system-sdk>`
   (the device_fcm generator fills `<sepolicy>` from `PLATFORM_SEPOLICY_COMPAT_VERSIONS` = 29.0…34.0).
5. SELinux: keep B8 `vendor/etc/selinux/*` (30.0) + `plat_sepolicy_vers.txt`; expect on-device
   `secilc` compile at first boot (claims differ from A16's hashes) — **verify** the 30.0 compile
   against the A16 plat policy (r3_06 replay for 29.0 PASSED; B8 self-compile PASSED; A16-plat 30.0
   replay still open, §2.4).
6. Kernel/modules: A5 39 modules (4.14.117) with the 4.14.117 kernel, or B8 prebuilt 4.14.190 boot
   (hardened, no source, breaks the v3 exploit path). Check that no B8 blob needs a 4.14.190-only
   symbol (open item).
7. fstab suffix bridge; adapt `install-recovery.sh`/`recovery-from-boot.p` handling in the boot
   wrapper.
8. Hybrid additions listed above (NFC, csc, touch fw, region props).
9. AVB: build signs `vbmeta`/`vbmeta_system` (chain, RI) with the tree's keys; phone stays on A5
   firmware. No B8 `firmware-update/*` flash.
10. `vendor/etc/vintf/manifest.xml` 22-fragment merge (the build's VINTF assembly copies them with
    `PRODUCT_COPY_FILES`/`vintf_fragments`); keep `checkvintf --check-one` clean for the vendor dir.

**Open items (not resolvable host-only)**: actual first boot with B8 blobs on 4.14.117; 30.0
A16-plat secilc compile (GSI replay); running the real `checkvintf` binary on assembled images;
B8 ABL/rollback/ARB verification (only if the phone is ever moved to B8 firmware); kernel-symbol
compatibility of B8 vendor blobs on 4.14.117; whether any B8 blob calls a 4.14.190-only symbol.

## 4. Artifacts

- Report: `agents_out/r3_73_b8_blobs_viability.md` (this file).
- Scratch `agents_out/_r3_73/`:
  - `shimcheck.py` — ELF/DT_NEEDED/symbol check of B8's `libhidltransport.so`/`libhwbinder.so` stubs;
  - `vintf_unused_check.py` — offline `checkUnusedHals` approximation (B8 76/124, A5 82/124);
  - `elfscan.py`, `elf_compat.json`, `b8_elf_needed.json`, `a5_elf_needed_scan.json`,
    `census_*.txt`, `analyze.py`, `inventory.py`, `inventory_stats.json`,
    `b8_vendor_inventory.tsv`, `diff_*.txt`, `delta_*.txt` — ELF census + inventory/diff data
    (§1, §2.1);
  - `a5_vintf/` (A5 vendor VINTF metadata), `a5_compatibility_matrix.xml`, `b8_self_30.bin`
    (798,390 B secilc output, B8 self-compile exit 0);
  - fetched AOSP android16-release sources: `VintfObject16.cpp`, `VintfObject15.cpp`,
    `CheckFlags16.h`, `Level16.h`, `HalManifest16.cpp/.h`, `hm15.cpp`, `cm16.cpp`, `vo16.cpp`,
    `parse_xml16.cpp`, `parse_string16.cpp`, `parse_xml_internal16.h`, `VintfObjectUtils16.h`,
    `cm4_14.xml`, `cm5_16.xml`, `cmempty16.xml`, `mh16.h`, `hg16.h`, `manh16.h`,
    `init10/11.*`, `sel10..15.cpp`, `check_vintf15.cpp`;
  - `fetch_project_list.py`, `list_repo.py` — android.googlesource fetchers.
- `agents_out/_r3_b8/`: `vbcheck.py` (AVB descriptor dumper; run via WSL python3),
  `b8_art/vendor_etc/vintf/{manifest.xml, manifest/, compatibility_matrix.xml}`,
  `b8_tree/{system,system_ext,product}/etc/selinux/`, `b8_art/vendor_selinux/`.
- `agents_out/_r3_vndk29/`: build (`build.a16/core/{config.mk,Makefile,main.mk,board_config.mk,
  product_config.mk,version_util.mk}`, `build.a16/target/product/gsi_release.mk`),
  build_soong (`android/{vintf_data.go,vintf_fragment.go}`), system_linkerconfig
  (`contents/namespace/{vndk.cc,vendordefault.cc,sphal.cc}`, `contents/context/context.cc`,
  `generator/variableloader.cc`), system_core.a16, `web/{libvintf/*,check_vintf.cpp,
  AssembleVintf.cpp,cm_Android.bp,cm_compatibility_matrix.*.xml,vintf_compatibility_matrix.go,
  parse_string.cpp}`, `los23_2_common/{BoardConfigCommon.mk,common.mk,manifest.xml}`.
- `agents_out/_r3_a30s/device_samsung_exynos7885-common/` — crDroid 16 level-5 template.
- WSL: `/root/r373/vendor` (B8 vendor), `/root/r373/vndk30`, `/root/r373/vndk29`,
  `/root/r3_09_camera/vtree` (A5 vendor), `/root/r306` (r3_06 scratch; A16 GSI image gone),
  `/usr/bin/secilc` 3.12.
- Inputs read first: `agents_out/r3_39_b8_ota.md`, `agents_out/r3_05_blobs.md`;
  cross-refs r3_06, r3_11/13/15/107 (VINTF), r3_23 (AVB/testkey flow), r3_71 (NFC), r3_91 (VNDK 29).

## 5. Method / limits

- Host-only: no phone, no adb, no build of crDroid/LineageOS executed; all Android 16 facts come
  from reading `android16-release` (android.googlesource) sources and prebuilt VNDK/GSI metadata
  fetched into the scratch dirs above. B8/A5 tree data from the WSL extractions.
- VINTF: the exact `checkvintf` binary was not run. `checkCompatibility`/`checkDeprecation` reading
  is from `VintfObject.cpp`/`cm16.cpp`/`hm16.cpp` (android16-release); `checkUnusedHals` is an
  offline approximation (`vintf_unused_check.py`): exact-instance match, HIDL child-inheritance
  approximated by same-major/higher-minor, AIDL by integer version range; matrix fragment set =
  A16 `compatibility_matrices` levels 5…202504 (+202604 tested: no change).
- SELinux: r3_06 Test A (A5 29.0 on A16 GSI plat) and this round's B8 self-compile were run with
  host secilc 3.12 `-c 30`; the B8-30.0-on-A16-plat replay was not run (GSI image removed from
  `/root/r306`) → listed as open.
- AVB/vbmeta figures re-verified this round from the image headers with `vbcheck.py`; the ABL
  analysis (testkey acceptance, no rollback enforcement for top vbmeta) is from r3_23/r3_39 RE,
  not re-verified here.
- Kernel: no kernel source comparison was done; "4.14.190 has no public SM6125 source" is from
  r3_39; vermagic read from the B8/A5 `modules.dep`/`.ko` metadata.
- No `/tmp` helper scripts were used for reads; all commands bounded; no commit/push.
