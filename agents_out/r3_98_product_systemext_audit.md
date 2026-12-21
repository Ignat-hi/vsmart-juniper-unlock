# R3-98 — Stock `product` + `system_ext`-equivalent audit (Vsmart Joy 4 `juniper`, SM6125, A10)

Status: DONE (2026-12-21). Host-only (no adb). Sources (read-only): `E:\wsl\stock\ls_product.txt`,
`ls_system.txt`, `links_{product,system}.txt`, `top_product.txt`, `top_system.txt`, extracted text tree
`E:\wsl\stock\tree\{product,system}`, WSL `/root/stock/{product,system,vendor}.img` loop-mounted ro
(`/mnt/r398/*`, umounted after), `device_tree_extracted/partitions/super_lp_metadata.txt`,
`device_tree_extracted/fstab/fstab.qcom`, and peer reports r3_05/r3_06/r3_13/r3_50/r3_80. Scratch scripts:
`agents_out/_r3_98/{manifest_scan,jar_scan2,overlay_scan,axml_dump}.py`.

## 0. Bottom line

- **No `system_ext` exists** on this A10 stock: super holds exactly 4 logical partitions — `system` 1,836,347,392 B,
  `product` 945,614,848 B, `vendor` 620,224,512 B, `csc` 367,349,760 B (`super_lp_metadata.txt`; fstab mounts
  system/product/vendor/csc). `system.img` has **no `/system/system_ext`**; `/system/product -> /product` (symlink),
  `/system/product_services -> /system/product_services` is a **dangling** symlink (target absent). The A11+
  `system_ext` role is split here: **QTI telephony/product framework (jars, apps, permission XMLs, HIDL client libs)
  lives in `/product`**; AOSP system components live in `/system/system/{app,priv-app,etc,framework}`.
- `product` = 113 APKs (39 app, 25 priv-app, 49 overlay), 55 jars, 146+145 QTI HIDL libs — almost all is
  (1) GMS bundle → drop, (2) Vsmart-rebuilt AOSP core (`Settings`, `VinSystemUI`=SystemUI, `SettingsIntelligence`,
  `CarrierConfig`, `EmergencyInfo`, `WallpaperCropper`, same package names as AOSP) → drop, (3) QTI telephony
  product stack (VoLTE/IMS/UIM/embms/DPM/atfwd) → the only part worth porting, hard-coupled to stock vendor IMS.
- Nothing in `product` is required by the crDroid 16 bring-up except (a) re-creating the stock framework RROs
  (`/vendor/overlay/FrameworksResTarget.apk` carries the **display-cutout path, rounded-corner/status-bar
  dimensions and `power_profile.xml`**; `FrameworksResCommon/TelephonyResCommon/TelecommResCommon/SystemUIResCommon/
  CellBroadcastReceiverResCommon/CarrierConfigResCommon` are also in `/vendor/overlay`, NOT product — R3-13's
  "/product/overlay/{CarrierConfigResCommon,TelephonyResCommon}" is wrong), (b) a short prop list, (c) optional QTI
  IMS prebuilts (see §9).

## 1. Partition layout & product top-level

super LP (`device_tree_extracted/partitions/super_lp_metadata.txt`): group `qti_dynamic_partitions` max 4,827,643,904 B;
`system` 1,836,347,392 (1.710 GiB) · `product` 945,614,848 (901.8 MiB) · `csc` 367,349,760 (350.3 MiB) ·
`vendor` 620,224,512 (591.5 MiB). fstab.qcom: `system→/system`, `product→/product`, `vendor→/vendor` (first_stage,
logical, avb), `csc→/csc` (second stage). No `odm`/`system_ext`/`system_dlkm`/`vendor_dlkm`.

`product.img` top level (bytes, from `ls_product.txt`; total 934,913,048 B of 945.6 MB):

| dir/file | bytes | files | contents |
|---|---:|---:|---|
| `priv-app/` | 478,731,650 | 77 | 25 APKs: GMS (GmsCore 94.7 MB, Velvet 190.4 MB, Phonesky 35.3 MB, …) + Vsmart-built Settings/SystemUI + QTI services |
| `app/` | 351,714,094 | 113 | 39 APKs: GMS (WebViewGoogle 68.1 MB, LatinImeGoogle 63.0 MB, TrichromeLibrary 58.6 MB, GoogleTTS 30.0 MB, YTMusic 26.6 MB, Keep 17.2 MB, …) + QTI telephony apps |
| `usr/` | 39,914,301 | 59 | `usr/srec/en-US/*` — Google speech recognizer models (Velvet) |
| `lib64/` | 27,344,784 | 146 | QTI HIDL Java-support client libs (`vendor.qti.*` 84, `vendor.display.*` 22, `com.qualcomm.*` 9, `com.quicinc.*` 5 + ~25 misc) |
| `lib/` | 20,468,524 | 145 | 32-bit twins of the same (needed: QTI services are 32-bit too) |
| `media/` | 8,465,624 | 212 | AOSP alarms/notifications/ringtones/ui OGGs |
| `framework/` | 6,925,569 | 215 | 55 QTI/Vsmart jars + `oat/{arm,arm64}` odex/vdex |
| `overlay/` | 1,191,071 | 49 | 49 RRO APKs (AOSP theme/icon/nav/cutout/GMS overlays + `aptxalsOverlay`, `BluetoothResCommon`, `VinLauncherConfigOverlay`) |
| `etc/` | 108,994 | 50 | 31 permission XMLs, 3 sysconfig, 1 default-permissions, `dpm/dpm.conf`, `init/dpmd.rc`, `public.libraries-qti.txt`, `selinux/*`, `fs_config_*` (0 B), `NOTICE.xml.gz` |
| `bin/` | 41,616 | 1 | `dpmd` (QTI Data Port Mapper / fast dormancy daemon, ELF) |
| `csc/` | 5,650 | 2 | `OPN/build.prop`, `RUS/build.prop` (buyer identity only; consumed by Vsmart-patched init — R3-50 §1.4) |
| `build.prop` | 1,171 | 1 | common `ro.product.build.*` + 8 product props (see §7) |

`links_product.txt`: 3 symlinks inside APK dirs → `/product/lib64/…`: `priv-app/ims/lib/arm64/{libimscamera_jni.so,
libimsmedia_jni.so}`, `app/com.qualcomm.qti.services.systemhelper/lib/arm64/libsystemhelper_jni.so` (the APKs'
native libs are NOT embedded; they resolve to `/product/lib64`).

No `/product/sbin`, no `/product/xbin`, no scripts; only `usr/srec` (Velvet offline speech) under `usr`.

## 2. APKs in product (name, size, role → keep/replace/drop)

Manifest facts via `_r3_98/manifest_scan.py` (package, sharedUserId); signing cert via openssl on `META-INF/*.RSA`:
**every QTI and Vsmart-built APK is signed with the same Vsmart platform cert** (`C=VN, ST=Haiphong, O=VinSmart,
OU=Vsmart, CN=Vsmart, emailAddress=android@vinsmart.net.vn`); only the Google bundle apps carry Google certs.

### 2.1 `product/priv-app` (25 APKs)

| APK (bytes) | package / uid | role | verdict |
|---|---|---|---|
| `Settings/Settings.apk` 57,230,865 | com.android.settings / system | Vsmart-patched AOSP Settings (57 MB vs ~8 MB AOSP — Vsmart additions) | **DROP** (collides with crDroid Settings) |
| `VinSystemUI/VinSystemUI.apk` 21,199,785 | com.android.systemui / systemui | Vsmart's SystemUI (the A10 SystemUI lives HERE, not in /system) | **DROP** (collides with crDroid SystemUI) |
| `SettingsIntelligence/` 2,188,090 | com.android.settings.intelligence | Vsmart build | DROP |
| `CarrierConfig/` 149,180 | com.android.carrierconfig | AOSP CarrierConfig app; needs `com.android.carrierconfig.xml` (READ_PRIVILEGED_PHONE_STATE) | REPLACE (crDroid builds its own CarrierConfig) |
| `EmergencyInfo/` 6,976,894 | com.android.emergency | Vsmart build (EmergencyInfo); perms in `com.android.emergency.xml` | REPLACE |
| `WallpaperCropper/` 127,842 | com.android.wallpapercropper | AOSP | REPLACE |
| `ims/ims.apk` 1,172,747 | org.codeaurora.ims / phone | **QTI IMS service** (VoLTE/VoWiFi/RCS); declares `com.qti.permission.{DIAG,AUDIO,BIND_QTI_IMS_SERVICE}`; NEEDs libimscamera/libimsmedia_jni | **KEEP only if stock QTI IMS stack is ported** |
| `qcrilmsgtunnel/` 86,430 | com.qualcomm.qcrilmsgtunnel / phone | QCRIL message tunnel (hidden API glue to qcrild/QMI) | same |
| `CallEnhancement/` 45,470 | com.qualcomm.qti.callenhancement | QTI call enhancement (needs RECORD_AUDIO, CAPTURE_AUDIO_OUTPUT, READ_BLOCKED_NUMBERS) | same |
| `dpmserviceapp/` 33,182 | com.qti.dpmserviceapp / phone | DPM (fast dormancy/TCM) client; uses `dpmd` + `libdpmframework.so` | same (optional) |
| `seccamservice/` 64,718 | com.qualcomm.qti.seccamservice | QTI secure-camera TEE service; APK embeds `libseccamservice.so`, `/product/lib*` has libseccam*.so | optional, DROP with VsCamera |
| `GmsCore` 94,745,706 (+`m/independent/AndroidPlatformServices.apk` 11,299,778), `Velvet` 190,375,551, `Phonesky` 35,349,829, `CarrierServices` 15,937,517, `Wellbeing` 10,490,806, `SetupWizard` 5,629,932, `ConfigUpdater` 5,395,748, `GoogleRestore` 5,108,206, `GoogleServicesFramework` 4,296,499, `AndroidAutoStub` 1,206,502, `GoogleFeedback` 699,514, `GooglePartnerSetup` 504,457, `GoogleOneTimeInitializer` 163,696 | Google | GMS/Mainline bundle (sharedUserId com.google.uid.shared etc.) | **DROP** (crDroid is no-GMS) |

### 2.2 `product/app` (39 APKs)

| APK (bytes) | package / uid | role | verdict |
|---|---|---|---|
| `atfwd/atfwd.apk` 49,566 | com.qualcomm.atfwd | AT command forwarder (HIDL `vendor.qti.hardware.radio.atcmdfwd` service client); `persist.vendor.radio.atfwd.start=true` | QTI set (keep with IMS or drop) |
| `CallFeaturesSetting/` 75,140 | com.qualcomm.qti.callfeaturessetting | Call features UI/activity | QTI set |
| `ConferenceDialer/` 3,026,487 | com.qualcomm.qti.confdialer | Conference dialer | QTI set |
| `ConfURIDialer/` 37,851 | com.qti.confuridialer | Conference URI dialer | QTI set |
| `datastatusnotification/` 29,086 | com.qti.qualcomm.datastatusnotification / phone | data status notifications | QTI set |
| `DeviceInfo/` 29,155 | com.qti.qualcomm.deviceinfo / phone | device info | QTI set |
| `DynamicDDSService/` 250,270 | com.qualcomm.qti.dynamicddsservice / phone | dynamic DDS switch | QTI set (uses ActivityExt/ConnectivityExt) |
| `embms/` 49,566 | com.qualcomm.embms | eMBMS (LTE broadcast) | optional, DROP |
| `imssettings/` 45,540 | com.qualcomm.qti.ims | IMS settings activity | QTI set |
| `ModemTestMode/` 128,429 | com.qualcomm.qti.modemtestmode / phone | modem test mode | DROP (engineering) |
| `QtiSystemService/` 29,086 | com.qualcomm.qti.qtisystemservice / system | QTI system service (declares `android.permission.QTI_SYSTEM_SERVICE`) | QTI set |
| `QtiTelephonyService/` 94,622 | com.qualcomm.qti.telephonyservice / phone | QTI telephony service (binds qcrilhook/QMI) | QTI set |
| `remoteSimLockAuthentication/` 8,607 | com.qualcomm.qti.remoteSimlockAuth | remote SIM lock auth | DROP (no rSIM) |
| `remotesimlockservice/` 24,990 | com.qualcomm.qti.uim / phone | remote SIM lock/UIM service | DROP (no rSIM) |
| `uceShimService/` 217,665 | com.qualcomm.qti.uceShimService / phone | UCE (RCS presence/capability) shim | QTI set |
| `uimgbaservice/` 16,798 | com.qualcomm.qti.uimGbaApp / phone | UIM GBA | QTI set (optional) |
| `uimlpaservice/` 98,799 | com.qualcomm.qti.lpa / phone | LPA (eSIM) | optional, DROP |
| `uimremoteclient/` 74,207 | com.qualcomm.uimremoteclient / phone | UIM remote client | DROP (no rSIM) |
| `uimremoteserver/` 74,207 | com.qualcomm.uimremoteserver / phone | UIM remote server | DROP (no rSIM) |
| `colorservice/` 45,463 | com.qti.service.colorservice | QDCM display color service (no oat; libs libsdm-disp-apis/libsd_sdk_display) | optional, DROP (needs stock display HAL props) |
| `PerformanceMode/` 29,253 | com.qualcomm.qti.performancemode | perf mode toggle | DROP |
| `PowerOffAlarm/` 53,915 | com.qualcomm.qti.poweroffalarm / system | QTI power-off alarm | optional |
| `QdcmFF/` 16,945 | com.qti.snapdragon.qdcm_ff / system | QDCM factory/svc (no oat) | DROP |
| `com.qualcomm.qti.services.secureui/` 24,990 | com.qualcomm.qti.services.secureui / system | secure-UI TEE service (libsecureui*) | optional |
| `com.qualcomm.qti.services.systemhelper/` 16,798 | com.qualcomm.qti.services.systemhelper | HIDL `vendor.qti.hardware.systemhelper@1.0` (ISystemEvent/ISystemResource) server; libsystemhelper_jni; **own SELinux domain `systemhelper_app`** | optional; port needs sepolicy+manifest (see §8) |
| GMS apps: `DeskClockGoogle` 6,149,530, `GoogleAssistant` 1,154,406, `GoogleCalendarSyncAdapter` 2,613,833, `GoogleContactsSyncAdapter` 1,489,876, `GoogleLocationHistory` 45,904, `GoogleTTS` 30,027,975, `Keep` 17,244,457, `LatinImeGoogle` 63,000,264, `ModuleMetadataGooglePrebuilt` 21,064, `PhotoTable` 534,984, `talkback` 12,738,496, `TrichromeLibrary` 58,639,958, `WebViewGoogle` 68,071,268, `YTMusic` 26,572,706 | Google | GMS bundle + Trichrome/WebView | **DROP** |

No Vsmart OPN/RUS buyer apps are in product — those are in the `csc` partition (R3-50 §1.2). No Parcel/`QtiTelephonyService`
ODEX needed if carried: use the APKs' oat only when keeping the stock platform key (see §8 re-signing).

### 2.3 Classification summary (task items a–g)

- **(a) bloat → drop**: all 35 GMS APKs in product (~730 MB incl. Velvet/GmsCore/Phonesky/WebView/Trichrome/LatinIme/TTS/YTMusic/Keep)
  + `usr/srec` (38.1 MB Velvet speech) + `media/` (4.3 MB AOSP sounds) + `remoteSimLock*`/`uimremote*`/`embms`/`ModemTestMode`/`QdcmFF`/`PerformanceMode`/`seccamservice`/`Mobile x`; GMS overlays (7) + AOSP theme overlays (39) + `VinLauncherConfigOverlay`.
- **(b) needed for hardware** (only if the corresponding stock HAL path is kept): `ims`+QTI telephony cluster for VoLTE (vendor IMS HAL 1.5/2.2); `dpmd`+`dpmserviceapp` (fast dormancy); `colorservice`+QDCM (display calibration, vendor td4320 qdcm profile); `seccamservice` (TEE camera); `PowerOffAlarm`; `atfwd` (`persist.vendor.radio.atfwd.start=true` in stock system.prop); `aptxals` app (in /system) + `aptxalsOverlay` (aptX Adaptive). **None** of these is needed by crDroid's own camera/telephony/display stack if Lineage/QCOM-CAF replaces them, except the IMS cluster if VoLTE is targeted with the stock vendor.
- **(c) CarrierConfig / ImsConfig overlays**: none in product. The RROs targeting `com.android.carrierconfig` (`CarrierConfigResCommon.apk`, `res/xml/vendor.xml`) and `com.android.phone` (`TelephonyResCommon.apk`, `res/xml/telephony_injection.xml`) sit in **`/vendor/overlay/`** (with FrameworksResCommon/Target, SystemUIResCommon, TelecommResCommon, CellBroadcastReceiverResCommon). See §4. Product `etc/permissions/com.android.carrierconfig.xml` only grants READ_PRIVILEGED_PHONE_STATE.
- **(d) permission XMLs / sysconfig / default-permissions**: product `etc/` (31 permissions, 3 sysconfig, 1 default-permissions, dpm) — see §3.
- **(e) overlays (RUS locale, carrier)**: none in product besides `csc/{OPN,RUS}/build.prop` (identity/locale/TZ only; no APK overlays). RUS locale `ro.product.locale=ru-RU` is set by `/product/csc/RUS/build.prop` via the Vsmart init property-source hack (R3-50 §5.3) — crDroid has no csc source, bake into device props.
- **(f) RRO overlays stock relies on** (notch/panel/power profile): `/vendor/overlay/{FrameworksResCommon,FrameworksResTarget}.apk` (see §4) — not product.
- **(g) vendor-specific jars/libs**: product/framework (55 QTI jars) + product/lib{,64} (QTI HIDL libs + `libsystemhelper_jni`, `libims*_jni`, `libdpm*`, `libseccam*`, `libsecureui*`, `libsdm-disp-apis.qti`, `libsd_sdk_display.qti`, `libdiag_system`, `libQTEEConnector_system`, `libGPTEE_system.qti`, `libGPQTEEC_system.qti`, `libtrigger-handler`, `libupdateprof.qti`, `libslmiptablemgr`, `libcryptfs_hw`, `lib-imsvt*`). Vsmart-patched `framework.jar`/`services.jar`/`init` are in **system**, not product (R3-50 §1.3).

## 3. `product/etc` — permissions, sysconfig, default-permissions, dpm, init, selinux

All 50 files are in `E:\wsl\stock\tree\product\etc\` (read in full). `fs_config_files`/`fs_config_dirs` are 0 B.
`NOTICE.xml.gz` 31,997 B.

**Permissions (`etc/permissions/`, 31 XMLs)** — two groups:

| XML | declares | needed by crDroid? |
|---|---|---|
| `telephony_product_privapp-permissions-qti.xml` (3,571) | privapp perms for `com.qualcomm.qcrilmsgtunnel`, `org.codeaurora.dialer`, `org.codeaurora.qti.qtiNetworkApp`, `org.codeaurora.ims`, `com.qualcomm.qti.carrierswitch`, `com.android.mms`, `com.qualcomm.qti.callenhancement`, `org.codeaurora.qti.nrNetworkSettingApp` | only if QTI APKs carried |
| `com.qualcomm.qti.imscmservice-V2.{0,1,2}-java.xml`, `ims_ext_common.xml`, `qti_telephony_hidl_wrapper.xml`, `qti_telephony_utils.xml`, `qcrilhook.xml`, `telephonyservice.xml`, `UimService.xml`, `UimGba.xml`, `UimGbaManager.xml`, `lpa.xml`, `uimremoteclient.xml`, `uimremoteserver.xml`, `RemoteSimlock.xml`, `RemoteSimlockManager.xml`, `embms.xml`, `embms-noship_product_privapp_permissions_qti.xml`, `dpmapi.xml`, `com.qti.dpmframework.xml`, `vendor.qti.hardware.data.connection-V1.{0,1}-java.xml`, `com.google.android.maps.xml` | `<library name=… file="/product/framework/*.jar">` (some hard-code the `/system/product/framework/…` path, which in A10 is the `/system/product -> /product` symlink; on A16 the path is `/product/framework/…` or `/system_ext/framework/…`) | only with the QTI jars; paths must be fixed if ported |
| `com.android.carrierconfig.xml` (869) | READ_PRIVILEGED_PHONE_STATE for com.android.carrierconfig | replaced by Lineage's own |
| `com.android.emergency.xml`, `com.android.settings.xml` (3,046, 34 perms), `com.android.settings.intelligence.xml`, `com.android.systemui.xml` (3,920, 44 perms) | Vsmart-built A10 packages | DROP with those APKs |
| `privapp-permissions-google.xml` (23,097, 30 packages/295 perms), `split-permissions-google.xml` | GMS bundle | DROP |
| `com.qti.dpmframework.xml` | `com.qti.dpmframework` jar (+ `android.hidl.manager-V1.0-java`) + permission `com.qualcomm.permission.READPROC` → gid readproc | with DPM only |

**`etc/sysconfig/`**: `google.xml` (4,677 — GMS power/backup/app-link whitelist), `google-hiddenapi-package-whitelist.xml` (7,015 — AOSP/Google hidden-API list), `wellbeing.xml` (118 — `com.google.android.feature.WELLBEING`). All GMS → drop.

**`etc/default-permissions/default-permissions-google.xml`** (2,085): default-grant READ/WRITE_EXTERNAL_STORAGE etc. to
`com.google.android.apps.restore`, assistant, gearhead (with sha256 cert digests) → drop with GMS.

**`etc/dpm/`**: `dpm.conf` (2,897 — QTI DPM fast-dormancy/TCM timers, sockets; device-tuned values), **`etc/init/dpmd.rc`** (531):
```
service dpmd /system/product/bin/dpmd
    class late_start
    socket dpmd stream 660 root radio ; socket tcm … ; socket dpmwrapper …
    group system readproc inet radio wakelock oem_2901
```
On A16 the service path `/system/product/bin/dpmd` must become `/product/bin/dpmd` (no `/system/product` symlink in A16)
and the rc must be renamed to `init.dpmd.rc`-style in device tree; group `oem_2901` = `vendor_qti_diag` AID from vendor etc/group (R3-05 §8).

**`etc/public.libraries-qti.txt`**: 2 lines — `libupdateprof.qti.so`, `libthermalclient.qti.so` (adds these product
libs to the public-lib namespace; stock `/system/etc/public.libraries-qti.txt` is 0 B).

**`etc/selinux/`**: `product_sepolicy.cil` (8,405) defines domain `systemhelper_app`, type `hal_systemhelper_hwservice`,
`systemhelper_service` seapp domain rules, hwservice find/add for `vendor.qti.hardware.systemhelper::ISystemResource/ISystemEvent`,
and `base_typeattr_689..693` + neverallows — **the only product SELinux content**; `product_seapp_contexts` (149):
`user=_app seinfo=platform name=com.qualcomm.qti.services.systemhelper:systemhelper_service domain=systemhelper_app`;
`product_hwservice_contexts` (198): the two ISystem* interfaces; `mapping/29.0.cil` maps `hal_systemhelper_hwservice_29_0`,
`systemhelper_app_29_0`; `product_mac_permissions.xml` empty policy; `product_{file,property,service}_contexts` are 0 B;
`product_sepolicy_and_mapping.sha256` = `5ce8d5d0…`.
Only relevant if `com.qualcomm.qti.services.systemhelper` is kept → then port this as device sepolicy (A16) or drop the app
(nothing else in stock depends on the HIDL service; it is declared in the **system** manifest, see §8).

## 4. Overlays (RRO)

### 4.1 `product/overlay` (49 APKs, 1.19 MB) — scanned with `_r3_98/overlay_scan.py`

| group | packages | target | note |
|---|---|---|---|
| Accent colours (7): `AccentColor{Black,Cinnamon,Green,Ocean,Orchid,Purple,Space}` | `com.android.theme.color.*` | android | AOSP theme, prio 1 → drop (crDroid has own) |
| Icon shapes (5): `IconShape{Circle,RoundedRect,Square,Squircle,Teardrop}` | `com.android.theme.icon.*` | android | AOSP → drop |
| Icon packs (14): `IconPack{Circular,Filled,Rounded}{Android,Launcher,Settings,SystemUI,ThemePicker}` | `com.android.theme.icon_pack.*` | android/launcher3/settings/systemui/wallpaper | AOSP → drop |
| Navigation bar (9): `NavigationBarMode{2Button,3Button,Gestural*}` | `com.android.internal.systemui.navbar.*` | android | AOSP → drop |
| Display cutout emulation (3): `DisplayCutoutEmulation{Corner,Double,Tall}` | `com.android.internal.display.cutout.emulation.*` | android | AOSP emulation → drop |
| `FontNotoSerifSource` | `com.android.theme.font.notoserifsource` | android | AOSP → drop |
| 7 GMS overlays: `GmsConfigOverlay`, `GmsGsaConfigOverlay`, `GoogleDocumentsUIOverlay`, `GoogleExtServicesConfigOverlay`, `GooglePermissionControllerOverlay`, `GooglePermissionControllerFrameworkOverlay` | `com.google.android.overlay.*` | android/modules | GMS → drop |
| `BluetoothResCommon.apk` | `com.android.bluetooth.overlay.common` | com.android.bluetooth | AOSP BT res overlay (static) — rebuild/Lineage has its own |
| `aptxalsOverlay.apk` | `com.qualcomm.qtil.aptxalsOverlay` | com.qualcomm.qtil.aptxals | pairs with `/system/app/aptxals` (aptX Adaptive ALS) — keep only with that app |
| `VinLauncherConfigOverlay.apk` | `com.vinsmart.android.overlay.searchlauncherconfig` | android, prio 0, static | Vsmart launcher config (stock Home is `VinLauncher` in /system) → drop |

**No carrier/RUS/panel RRO lives in product.**

### 4.2 `vendor/overlay` (7 APKs — where the stock framework/telephony RROs really are)

| APK (bytes) | pkg → target, prio | content (strings of `resources.arsc` / res) | crDroid action |
|---|---|---|---|
| `FrameworksResCommon.apk` 24,926 | `android.overlay.common` → android, prio 100, static | data-connection pool sizes (`lte:…`, `gprs:…`, `hsdpa:…`), tether regexes (`config_tether_wifi_regexs`), `config_dozeAlwaysOnEnabled`, netd/qualified-networks service package overrides | **re-create** in device overlay (`frameworks/base/core/res` / `config.xml`) or inherit Lineage sm6125-common values |
| `FrameworksResTarget.apk` 12,709 | `android.overlay.target` → android, prio 500, static | **`res/xml/power_profile.xml`** (battery.capacity, cpu.clusters.cores=2, cpu.core_speeds/power cluster0/cluster1, screen/gps/radio/wifi/bluetooth/camera/dsp costs — a real juniper power profile); `config_mainBuiltInDisplayCutout` = **waterdrop notch path** `M 0,0 M 17.8,20.136 C … Z` (dp), `config_fillMainBuiltInDisplayCutout`, `rounded_corner_radius`, `rounded_corner_content_padding`, `status_bar_height_portrait/landscape`, `quick_qs_offset_height`, `quick_qs_total_height`, `config_useDevInputEventForAudioJack`, `config_wifi_softap_ieee80211ax_supported` | **must port**: extract values from the APK `resources.arsc` and put into `device/vsmart/juniper/overlay/frameworks/base/core/res/res/{values/config.xml,xml/power_profile.xml}` (or a rebuilt RRO); this is the stock notch/panel/power-profile source |
| `CarrierConfigResCommon.apk` 24,990 | `com.android.carrierconfig.overlay.common` → com.android.carrierconfig, static | `res/xml/vendor.xml` (OEM default carrier-config values) | replace with Lineage CarrierConfig/sm6125-common values; inspect `vendor.xml` before dropping (RUS carrier defaults) |
| `TelephonyResCommon.apk` 12,715 | `com.android.phone.overlay.common` → com.android.phone, static | `res/xml/telephony_injection.xml`: `config_no_sim_display_network_modes`, `config_support_rtt`, `csp_enabled`, `dtmf_type_enabled`, `send_mic_mute_to_AudioManager`, `world_phone`, `OtaShowListeningScreen` | rebuild in device overlay (telephony target) or Lineage telephony overlays |
| `SystemUIResCommon.apk` 8,542 | `com.android.systemui.overlay.common` → com.android.systemui | `doze_display_state_supported` | rebuild/Lineage |
| `TelecommResCommon.apk` 8,542 | `com.android.server.telecom.overlay.common` → com.android.server.telecom | `dialer_default_class=com.android.dialer.DialtactsActivity`, `incall_default_class=com.android.incallui.InCallServiceImpl`, `tty_enabled` | rebuild/Lineage |
| `CellBroadcastReceiverResCommon.apk` 8,542 | `com.android.cellbroadcastreceiver.overlay.common` → com.android.cellbroadcastreceiver | `show_{brazil,cmas,etws}_settings` | rebuild/Lineage |

Note: all seven are **AOSP common overlays** (AOSP `packages/apps/CarrierConfig/.../overlay`, `frameworks/base/.../overlay`
etc. copied by QSSI into vendor/overlay) plus the **juniper-specific FrameworksResTarget**; `FrameworksResTarget` is the
only genuinely device-specific one (cutout path, rounded corners, status bar, power_profile). R3-13 §2.3/§3 lists
`CarrierConfigResCommon/TelephonyResCommon` as `/product/overlay/…` — **correction: they are `/vendor/overlay/`**
(`ls_product.txt` has 49 overlay APKs, none of those two; `ls_vendor.txt` has them).

## 5. product framework / libs / media / usr / csc / bin

**`product/framework` — 55 jars + `oat/{arm,arm64}`** (all `classes.dex`-only jars; ~6.9 MB):
- QTI telephony/IMS: `qti-telephony-common.jar` 1,058,437 (com.android.ims.*, com.qualcomm.qcrilhook.*, org.codeaurora.*),
  `qti-telephony-hidl-wrapper.jar` 31,385, `qti-telephony-utils.jar` 45,909, `QtiTelephonyServicelibrary.jar` 84,529
  (com.qualcomm.qti.telephonyservice, vendor.qti.hardware.radio), `qcrilhook.jar` 151,121, `ims-ext-common.jar` 84,606
  (org.codeaurora.ims ImsMultiIdentity/ScreenShare/QtiImsExt), `embmslibrary.jar` 25,349,
  `com.qualcomm.qti.imscmservice-V2.{0,1,2}-java.jar` 73,746/110,798/135,006, `com.qualcomm.qti.uceservice-V2.{0,1}-java.jar`
  95,834/150,426, `uimservicelibrary.jar` 77,425, `uimlpalibrary.jar` 24,901, `uimgbalibrary`/`uimgbamanagerlibrary`/
  `uimremoteclientlibrary`/`uimremoteserverlibrary`/`uimremotesimlocklibrary`/`remotesimlockmanagerlibrary`,
  `com.qti.dpmframework.jar` 314,737, `dpmapi.jar`, `vendor.qti.hardware.radio.ims@1.0–1.4`? (vendor.qti.* family:
  `vendor.qti.hardware.radio.ims@1.0–1.4` **not** in product — those are vendor; product has `vendor.qti.hardware.data.{connection-V1.0/1.1,iwlan-V1.0,dynamicdds-V1.0,latency-V1.0,qmi-V1.0,cne.internal.api-V1.0,dynamicdds}`, `vendor.qti.data.factory-V1.0/2.0/2.1`,
  `vendor.qti.data.slm-V1.0`, `vendor.qti.ims.rcsconfig-V1.0/1.1`, `vendor.qti.ims.callinfo-V1.0`, `vendor.qti.latency-V2.0`,
  `vendor.qti.voiceprint-V1.0`, `vendor.qti.hardware.{alarm,bluetooth_dun,capabilityconfigstore,factory-V1.0/1.1,fingerprint,
  sensorscalibrate,slmadapter,soter,wigig.netperftuner,wigig.supptunnel}-V*`), `com.quicinc.cne.api-V1.1` /
  `com.quicinc.cne.constants-V1.0/2.0/2.1`, plus `com.google.android.maps.jar` 152,787 (Maps v1 lib).
- These jars are the **framework-side (Java) halves of QTI services**; `framework/oat/*` holds their A10 odex. In crDroid 16
  the equivalents are built from source (`telephony-ext`, `ims-ext-common`, `qti-telephony-hidl-wrapper`,
  `qti-telephony-utils` per sm6125-common `common.mk:240-251`) but **version-matched to newer vendor IMS**; mixing them
  with juniper's `radio.ims 1.5 / imsrtpservice 2.1` is the R3-13 §6 matched-set risk. Stock `telephony-ext.jar` itself is
  in **system/framework** (see §6), not product.

**`product/lib` + `product/lib64`** (145 + 146 files; 20.5 / 27.3 MB): QTI HIDL Java client `.so`s present in **both 32 and
64-bit**: `vendor.qti.gnss@1.0–3.0`, `vendor.qti.hardware.radio.ims@1.0–1.4`, `vendor.qti.hardware.radio.qtiradio@2.0–2.4`,
`uim@1.0/1.2`, `uim_remote_{client,server}@1.0`, `lpa@1.0`, `qcrilhook@1.0`, `qtiradio`, `internal.deviceinfo`, `data.{connection,
dynamicdds,cne.internal.{api,server},iwlan,qmi,latency}`, `vendor.qti.ims.rcsconfig@1.0/1.1`, `imsrtpservice@2.0/2.1`,
`vendor.qti.voiceprint@1.0`, `vendor.qti.hardware.{fingerprint,systemhelper,qteeconnector,vpp,wifidisplaysession,cvp,
bluetooth_audio,bluetooth_dun,sensorscalibrate,soter,alarm,slmadapter,tui_comm}`, `vendor.display.config@1.6–1.16` (22),
`vendor.display.color@1.0/1.3`, `vendor.qti.hardware.display.composer@2.0/2.1`, `vendor.qti.hardware.scve.{panorama,
objecttracker}@1.0(+adapter-helper)`, `com.quicinc.cne.api@1.0/1.1`, `com.qualcomm.qti.{imscmservice@1.0–2.2,uceservice@2.0/2.1,
bluetooth_audio@1.0,dpm.api@1.0}`, plus the non-HIDL extras listed in §2.3(g). They are client stubs used by the product
jars/apps; vendor.img carries its own copies. On A16 these A10 `.so`s **cannot** be fed to the platform linker (they are
bound against VNDK-29 and HIDL libs that A16 no longer exposes to product) — rebuild from source or use vendor-side copies.

**`product/media`**: stock AOSP `audio/{alarms,notifications,ringtones,ui}` (212 OGG, 8.47 MB) — Lineage ships its own → drop.

**`product/usr/srec/en-US`** (59 files, 39.9 MB): Google offline speech models (pumpkin.mmap 13 MB, lstm, g2p, etc.) for Velvet/Gboard → drop.

**`product/csc/{OPN,RUS}/build.prop`** (5,650 B total, read in full): buyer identity `ro.csc.carrier={OPN,RUS}`,
`ro.build.{flavor,incremental,fingerprint}=juniper_{open,rus}-user / V441A_OPN… / V441E_RUS…`, `ro.product.csc.*`,
`ro.odm.build.*`, `ro.vendor.build.*`, `ro.system.build.*`, `ro.bootimage.build.*`, `ro.product.locale={en-US,ru-RU}`,
`persist.sys.timezone={Asia/Ho_Chi_Minh,Europe/Moscow}`; OPN adds `ro.com.google.clientidbase.{ms,vs}=android-vsmart-rvo2`
(RUS adds none). No telephony/APN/carrier config at all (R3-50 §1.4/5.5). → drop files; convert RUS values to device props.

**`product/bin/dpmd`** 41,616 B ELF (owner root:2000, 0755) — QTI DPM daemon, see §3.

## 6. system partition — system_ext-equivalent + proprietary content

`system.img` root = android root (`init`, `init.rc`, `ueventd.rc`, `default.prop -> system/etc/prop.default`,
`/system/product -> /product` symlink, dangling `/system/product_services -> /system/product_services`,
`/odm/* -> /vendor/odm/*` symlinks, `/bin -> /system/bin`, `/etc -> /system/etc`). No command-line csc symlink
(`csc` mounted at `/csc` by fstab; R3-50 §1.1). **No `/system/system_ext`.**

Sizes (`ls_system.txt`, 1,909,568,279 B): `system/app` 616,308,764 (152 files, 50 APK dirs) · `system/priv-app` 393,202,858
(200 files, 68 dirs) · `system/lib64` 249,959,160 · `system/framework` 213,847,006 · `system/lib` 141,471,056 ·
`system/apex` 138,110,693 (7 APEX: com.android.runtime.release 101.65 MB, com.google.android.media.swcodec 22.25 MB,
com.google.android.media 5.67 MB, com.android.conscrypt 5.45 MB, com.android.resolv 1.82 MB, com.google.android.tzdata 0.95 MB,
com.android.apex.cts.shim 0.31 MB) · `system/fonts` 77,128,476 · `system/etc` 27,748,794 (camera/AR 16.1 MB, mmi 5.29 MB,
selinux 1.49 MB, textclassifier 1.09 MB, apns-conf.xml 837,688, security/cacerts 739,896, vintf 451,520, sensors/proto 253,975)
· `system/bin` 25,774,679 · `res/images` 10,939,590 · `recovery-from-boot.p` 9,472,269 · `system/media` 3,461,968 · `system/usr` 2,064,663.

### 6.1 What in A16 would be `system_ext` — stock A10 placement

| A16 home | stock A10 location here |
|---|---|
| system_ext/app, priv-app (AOSP/QTI core apps) | `/system/system/{app,priv-app}` AOSP telephony/core (`TeleService` 12.8 MB, `Telecom` 12.1 MB, `TelephonyProvider` 0.65 MB, `MmsService`, `CellBroadcastReceiver` 10.1 MB, `SettingsProvider`, `MediaProvider`, `ExternalStorageProvider`, `Shell`, `InProcessNetworkStack`, `PlatformNetworkPermissionConfig`, `FusedLocation`, `MtpDocumentsProvider`, `DownloadProviderUi`, `GooglePackageInstaller`, `GooglePermissionControllerPrebuilt`, `GoogleDocumentsUIPrebuilt`, `GoogleExtServicesPrebuilt`, `WfdService`, `com.qualcomm.location`; `app/{Bluetooth,Stk,WAPPushManager,CertInstaller,KeyChain,PrintSpooler,BuiltInPrintService,PacProcessor,HTMLViewer,SecureElement,CarrierDefaultApp,BluetoothExt,AntHalService,aptxals,VFM,Qmmi,NfcSec,QColor,…}`) |
| system_ext/framework (QTI ext jars) | `/system/system/framework`: **`telephony-ext.jar` 56,314, `ims-common.jar` 154,538, `telephony-common.jar` 2,923,322**, `dpm.jar` 9,193, `tcmclient.jar` 7,105, `tcmiface.jar` 794, `qcom.fmradio.jar` 88,514, `qmapbridge.jar` 22,665, `QPerformance.jar` 16,518, `UxPerformance.jar` 6,254, `VendorPropExt.jar` 46,742, `ActivityExt.jar` 8,721, `ConnectivityExt.jar` 11,449, `oem-services.jar` 1,705, `feature_query.jar` 3,950, `vTzServiceSDK.jar` 24,676, `vendor.vin.vTzService-V1.0-java.jar` 85,870 (vendor.vin.vTzService = Vsmart TEE HIDL), `com.qti.location.sdk.jar` 245,430, `com.qti.snapdragon.sdk.display.jar` 64,389, `wigig-service.jar` 335,685, `WfdCommon.jar`, `izat.xt.srv`/`com.qualcomm.location` jars |
| system_ext/etc/permissions | `/system/system/etc/permissions` (33 XMLs): `privapp-permissions-qti.xml`, `privapp-permissions-vin.xml` (16,264 — Vsmart apps perms), `privapp-permissions-vsmlogger.xml`, `privapp-permissions-com.qualcomm.location.xml`, `privapp-permissions-google-system.xml`, `privapp-permissions-platform.xml`, `qti_permissions.xml` (`com.qti.permission.DIAG`→gid oem_2901, `com.qti.permission.AUDIO`→gid audio), `qti_libpermissions.xml`, `com.qualcomm.location.xml`, `com.qti.location.sdk.xml`, `com.qti.snapdragon.sdk.display.xml`, `com.qualcomm.qti.imscmservice.xml`, `com.vinsmart.software.camera.juniper.xml` (feature), `feature_query_lib.xml`, `izat.xt.srv.xml` |
| system_ext/etc/sysconfig | `/system/system/etc/sysconfig`: `qti_whitelist.xml` (7,485 — QTI telephony apps allow-in-power-save + hidden-API whitelist), `hiddenapi-package-whitelist.xml`, `framework-sysconfig.xml`, `vinsmart_devices_{common,features,3rd_round,version_1_0,vos-3_0}.xml` (features `net.vsmart.config.vsmart_device`, `com.vinsmart.config.vinsmart_faceunlock_support`, `…devices_3rd_round`, `…version_1.0`, `net.vsmart.config.vos.version=30`) |
| system_ext/lib{,64} (QTI libs) | `/system/system/lib{,64}` (QTI: `libdiag_mdlog_system`? in bin; `audio`, etc.), **VNDK-29 snapshot on /system**: `lib64/vndk-29` 216 files, `lib/vndk-29` 216, `lib64/vndk-sp-29` 36, `lib/vndk-sp-29` 36 (R3-05 §10) |

### 6.2 Proprietary apps in `/system/system` a crDroid build will not produce from source

- **Vsmart OEM suite (system/priv-app, same Vsmart platform cert):** `VinFaceID` 76,705,339 (`com.vsmart.android.faceid`),
  `VinMessage` 52,858,209, `VsCamera` 35,652,163 (`com.vinsmart.camera` — uses the ArcSoft/vendor camera path + feature
  `com.vinsmart.software.camera.juniper`), `VinStorageManager` 33,245,352, `VinDialer` 19,458,196, `VinContact` 14,554,809,
  `VsWarranty` 11,979,958, `VinLauncher` 9,210,978 (`com.vinsmart.launcher`), `VCalendar2` 7,357,946,
  `VPermissionController` 6,126,754 (`com.android.permissioncontroller` — Vsmart build), `VFiles` 5,887,142,
  `AssistiveTouch` 4,475,306, `VinSoundRecorder` 4,329,207, `VinWizard` 4,321,458, `VinSecondaryDisplayLauncher` 3,878,161,
  `VDataProtection` 3,029,836, `VCalculator2` 2,983,101, `VinSupportTool` 2,951,574, `Longshot` 2,697,160, `SosMessage` 2,506,130,
  `VinServiceApp` 2,400,348, `VinClipboard` 2,275,587, `Fliptolock` 2,200,056, `VinWifiDirect` 1,784,170, `VinBasicTest` 1,782,445,
  `VAntiSpy` 1,682,467, `SimulateService` 1,240,811 + `{Contacts,Download,Calendar,Media}ProviderSimulate`.
  `system/app`: `VinWallpaperPicker2` 10,775,477, `VFM` 4,082,311 (`com.caf.fmradio` FM radio, uid system, libqcomfm_jni),
  `Qmmi` 2,834,350 (`com.qualcomm.qti.qmmi`), `NfcSec` 2,616,946 (`com.android.nfc`, uid nfc, `libnfc_sec_jni.so` → sec_nfc HAL),
  `QColor` 829,889, `VTzSecureInfo` 261,708 (`net.vsmart.vtzapp.secureinfo`, uid system), `ThemeDefault` 100,594, `ThemeDesign` 100,574,
  `aptxals` 6,148,380 (`com.qualcomm.qtil.aptxals`), `Traceur` 7,106,678, `EasterEgg` 1,553,782, `WAPPushManager` 38,510,
  `Stk`, `SecureElement`, `AntHalService`, `PAI`, `SyncSimContacts`.
  → **all drop** for crDroid (crDroid builds its own Dialer/Contacts/Launcher/Camera/Files/PermissionController etc.).
- **QTI location:** `system/priv-app/com.qualcomm.location` (3,287,060 + `com.qti.location.sdk.jar` 245,430, uid system) — IZat
  location service for `ro.vendor.overlay.izat.optin`/gps; optional, crDroid GNSS works via vendor HAL without it. `com.qualcomm.location.xml`
  declares `com.qualcomm.permission.IZAT`-family perms; `privapp-permissions-com.qualcomm.location.xml` grants 4 perms.
- **Proprietary Vsmart framework extensions** (`ActivityExt` `com.qualcomm.qti.activityextension` + `com.qualcomm.qti.dynamicddsservice`;
  `ConnectivityExt` `org.codeaurora.internal.{IExtTelephony,SignalStrength,…}` + `com.qualcomm.qti.net`; `VendorPropExt`
  `vendor.qti.hardware.data.*`; `feature_query` `net.vsmart.feature_query.FeatureQuery`; `vTzServiceSDK`/`vendor.vin.vTzService`
  `vendor.vin.vTzService@1.0`; `QPerformance`/`UxPerformance` `com.qualcomm.qti.{Performance,UxPerformance}`; `qmapbridge`
  `com.qualcomm.qmapbridge`; `oem-services` `com.qti.server.power`; `telephony-ext` `org.codeaurora.internal.*`; `tcmclient`/`tcmiface`
  `com.qti.tcmclient`/`com.quicinc.tcmiface`; `dpm.jar` `com.android.commands.dpm`; `qcom.fmradio`). Stock **framework.jar/services.jar
  are Vsmart-patched** (csc property source, `getCscDirectory`, `SCAN_AS_CSC`, SystemConfig `/csc` scanning — R3-50 §1.3) — system-side
  and irrelevant on crDroid (its framework is built from A16 source).
- **System vintf framework manifest** (`/system/system/etc/vintf/manifest.xml`, 4,254 B) declares three QTI vendor HALs from the
  system side: `vendor.qti.hardware.radio.atcmdfwd@1.0::IAtCmdFwd/AtCmdFwdService`,
  `vendor.qti.hardware.sigma_miracast@1.0::Isigma_miracast/sigmahal`,
  **`vendor.qti.hardware.systemhelper@1.0::{ISystemEvent,ISystemResource}/default`** (served by the product APK!). If any of
  atfwd/systemhelper apps are kept, their HAL entries must move to the device manifest on A16.
- **VNDK-29**: lives in `/system/system/lib{,64}/vndk-29` (216 each) and `vndk-sp-29` (36 each) — system-side, used by the
  stock vendor HALs (`camera.provider@2.4`, `camera.device@*`, `graphics.mapper@2.0`, `renderscript`, etc. — R3-80 §2).
  crDroid 16 must supply them via `BOARD_VNDK_VERSION`/compat (R3-06/R3-91); they are not shipped as product/vendor blobs.

## 7. `build.prop` properties that matter for juniper (crDroid 16)

### 7.1 `product/build.prop` (33 lines, 1,171 B — read in full)
`ro.product.build.*` / `ro.product.product.*` (identity, A10 fingerprint `vsmart/juniper_open/juniper:10/QKQ1.200603.001/V441A_OPN_U_A5_201208`) — crDroid generates its own, do not carry.
Useful:
```
ro.build.characteristics=nosdcard
audio.sys.noisy.broadcast.delay=600
audio.offload.min.duration.secs=30
audio.sys.offload.pstimeout.secs=3
ro.com.android.prov_mobiledata=false
```
GMS-only (drop): `setupwizard.feature.deferred_setup_suggestion=false`, `setupwizard.theme=glif_v3_light`,
`ro.setupwizard.rotation_locked=true`, `setupwizard.feature.deferred_snooze_allow_never=true`, `ro.opa.eligible_device=true`,
`ro.com.google.gmsversion=10_202008`.

### 7.2 `product/csc/RUS/build.prop` (phone is RUS buyer: `androidboot.buyercode=RUS`) — converted to device props (R3-50 §5.3)
```
ro.csc.carrier=RUS
ro.product.locale=ru-RU
persist.sys.timezone=Europe/Moscow
ro.com.google.clientidbase=android-vsmart
```
(OPN only: `ro.com.google.clientidbase.{ms,vs}=android-vsmart-rvo2`.) Drop the csc files themselves; do **not**
set `ro.product.property_source_order` (A16 init rejects `csc`/`product_services`).

### 7.3 `system/system/build.prop` (8,859 B ≈ 290 lines, read in full) — by area
- **RIL/telephony (keep as seeds in device `system.prop`/`vendor.prop`):** `rild.libpath=/vendor/lib64/libril-qc-hal-qmi.so`,
  `ril.subscription.types=RUIM`, `DEVICE_PROVISIONED=1`, `ro.telephony.default_network=9,9`, `ro.com.android.mobiledata=false`,
  `telephony.lteOnCdmaDevice=0`, `persist.vendor.radio.atfwd.start=true`, `persist.vendor.radio.gyro.{x,y,z}bias=0`,
  `persist.rmnet.data.enable=true`, `persist.data.wda.enable=true`, `persist.data.df.{dl_mode,ul_mode}=5`,
  `persist.data.df.agg.{dl_pkt=10,dl_size=4096}`, `persist.data.df.mux_count=8`, `persist.data.df.iwlan_mux=9`,
  `persist.data.df.dev_name=rmnet_usb0`, `ro.vendor.use_data_netmgrd=true`, `persist.vendor.data.mode=concurrent`,
  `persist.vendor.cne.feature=1`, `persist.dpm.feature=1`? (vendor), `persist.timed.enable=true`.
- **Audio/voice:** `qcom.hw.aac.encoder=true`, `audio.offload.video=true`, `audio.deep_buffer.media=true`,
  `ro.af.client_heap_size_kbyte=7168`, `audio.offload.buffer.size.kb=32`, `av.offload.enable=true`,
  `use.voice.path.for.pcm.voip=true`, `audio.offload.gapless.enabled=true`, `tunnel.audio.encode=true`,
  `ro.qc.sdk.audio.fluencetype=none`, `persist.audio.fluence.{voicecall=true,voicerec=false,speaker=true}`,
  `ro.qc.sdk.audio.ssr=false`, `audio.offload.min.duration.secs` (product). `sys.qca1530=detect`, `persist.debug.coresight.config=stm-events`.
- **Media:** `media.stagefright.enable-{player,http,aac,qcp,fma2dp,scan}=true`, `media.stagefright.thumbnail.prefer_hw_codecs=true`,
  `media.settings.xml=/vendor/etc/media_profiles_vendor.xml`, `mmp.enable.3g2=true`, `media.aac_51_output_enabled=true`,
  `mm.enable.smoothstreaming=true`, `vendor.mm.enable.qcom_parser=131071999`, `persist.mm.enable.prefetch=true`,
  `ro.netflix.bsp_rev=Q8250-19134-1`, `debug.stagefright.ccodec=1`.
- **Bluetooth:** `ro.bluetooth.library_name=libbluetooth_qti.so`, `persist.vendor.btstack.aac_frm_ctl.enabled=true`,
  `persist.vendor.bluetooth.modem_nv_support=true`, `persist.bluetooth.disableinbandringing=false`,
  `persist.vendor.qcom.bluetooth.a2dp_offload_cap=sbc-aptx-aptxhd-aac-ldac-aptxadaptive`,
  `persist.vendor.btstack.a2dp_offload_cap=sbc-aptx-aptxhd-aac-ldac-aptxadaptive`.
- **Display/GPU/WFD:** `debug.sf.enable_hwc_vds=1`, `debug.sf.latch_unsignaled=1`, `persist.sys.wfd.virtual=0`,
  `persist.debug.wfd.enable=1`, `config.disable_rtt=true`, `persist.sys.force_sw_gles=1` (bring-up quirk — **re-evaluate**, may
  force software GLES), `ro.kernel.qemu.gles=0`, `qemu.hw.mainkeys=0`, hwui `ro.hwui.*` cache sizes (9 props).
- **Camera:** `vendor.camera.aux.packagelist=org.codeaurora.snapcam,com.vinsmart.camera,com.vinsmart.camera.debug`,
  `persist.vendor.camera.privapp.list=…`, `persist.camera.privapp.list=…`, `persist.vendor.camera.expose.aux=1`,
  `persist.vendor.camera.is_type=4`, `persist.vendor.camera.is_type_preview=4` (EIS). Replace package list with crDroid
  camera/Aperture if aux cameras are to be exposed.
- **NFC:** `ro.nfc.port=I2C`, `ro.boot.hardware.nfc=false` (SKU gating is via `androidboot.nfc=true` + stock vendor rc — R3-50 §2.3).
- **Location/sensors:** `persist.vendor.overlay.izat.optin=rro`, `persist.vendor.sensors.enable.mag_filter=true`, `persist.backup.ntpServer="0.pool.ntp.org"`.
- **Dalvik/misc:** `dalvik.vm.heapsize=36m`, `dev.pm.dyn_samplingrate=1`, `persist.fuse_sdcard=true`, `ro.treble.enabled=true`,
  `ro.vendor.qti.va_aosp.support=1` (vendor: `ro.vendor.qti.va_odm.support=1` in odm build.prop).
- **Vsmart-added (`device/vinsmart/qssi_juniper/system.prop`):** `ro.com.google.clientidbase=android-vsmart`,
  `persist.sys.timezone=Asia/Ho_Chi_Minh`, `ro.product.property_source_order=csc,odm,vendor,product,product_services,system`
  (set twice: line ~252 `odm,vendor,product,product_services,system` then ~284 with `csc` — later wins),
  `persist.vendor.camera.is_type{,_preview}=4`, camera aux packagelists, `ro.nfc.port=I2C`, `ro.boot.hardware.nfc=false`.
- **System partition drop (crDroid builds it):** `ro.build.*` identity, `ro.build.version.security_patch=2020-12-01`,
  `preloads`/apex/`ro.product.cpu.*`, etc.
- **vendor/odm cloned props**: `ro.vendor.build.*`, `ro.vendor.build.security_patch`, `ro.product.vendor.*`, `ro.product.first_api_level=29`,
  `ro.vndk.version=29` (vendor default.prop) — device tree `vendor.prop` (R3-05 §8).

## 8. Hidden dependencies (native libs, privileged permissions, signatures, VINTF, SELinux)

**Native libs (32/64-bit)**
- In product only the QTI/Vsmart APKs use external `.so`s; libs live in `/product/lib64` (+ 32-bit `/product/lib`) and are
  reachable via APK-dir symlinks (not embedded): `ims.apk` → `libimscamera_jni.so` + `libimsmedia_jni.so`;
  `systemhelper.apk` → `libsystemhelper_jni.so`; `seccamservice.apk` embeds `libseccamservice.so` and `/product/lib*` holds
  `libseccam{service,-ipc,}.so`; `secureui` → `libsecureui_svc*.so`; `colorservice`/`QdcmFF` → `libsdm-disp-apis.qti.so` +
  `libsd_sdk_display.qti.so`; `DynamicDDSService`/`DataStatus` → `libdiag_system.so`; `dpm*` → `libdpm{framework,ctmgr,fdmgr,tcm,
  }.so`; telephony/QMI → `libQTEEConnector_system.so`, `libGPTEE_system.qti.so`, `libGPQTEEC_system.qti.so`, `libtrigger-handler.so`,
  `libupdateprof.qti.so`, `libslmiptablemgr.so`, `libcryptfs_hw.so`, `lib-imsvt*.so`.
  **Both architectures are required**: the QTI product services (atfwd, qcrilmsgtunnel, QtiTelephonyService, dpmd, etc.) exist in
  32-bit and 64-bit on stock; dropping `lib/` breaks 32-bit clients.
- GMS bundle APKs carry their own libs inside the APK (Velvet, GmsCore, WebViewGoogle/TrichromeLibrary, LatinImeGoogle, TTS, YTMusic, Phonesky, CarrierServices) — not relevant for crDroid.
- System apps: `NfcSec` → `libnfc_sec_jni.so` (symlink to /system/lib64), `VFM` → `libqcomfm_jni.so`, `BuiltInPrintService` →
  `libcups.so`/`libwfds.so`, `PrintSpooler`, `PacProcessor`, `Qmmi`→`libmmi_jni.so`, `Bluetooth`→`libbluetooth_jni.so` (all in
  `links_system.txt`).

**Privileged permissions (must ship XML if the APK is kept)**
- product: `telephony_product_privapp-permissions-qti.xml` (qcrilmsgtunnel, org.codeaurora.ims, callenhancement, mms, carrierswitch,
  nrNetworkSettingApp…), `com.android.carrierconfig.xml`, `com.android.emergency.xml`, `com.android.settings.xml`,
  `com.android.settings.intelligence.xml`, `com.android.systemui.xml`, `privapp-permissions-google.xml` (30 pkgs/295 perms),
  `embms-noship_product_privapp_permissions_qti.xml` (`com.qti.ltebc` SEND_EMBMS_INTENTS),
  `com.qti.dpmframework.xml` (`com.qualcomm.permission.READPROC` → gid readproc).
- system: `privapp-permissions-qti.xml` (CNEService, dpmserviceapp, qcrilmsgtunnel, org.codeaurora.{dialer,qtiNetworkApp,ims,
  snapcam}, carrierswitch, wfd.service, mms, soundrecorder, quicinc.voice.activation…), `privapp-permissions-vin.xml` (Vsmart apps),
  `privapp-permissions-vsmlogger.xml` (`com.vinsmart.tool`, `com.vinsmart.vinsubtest` → READ_LOGS/DUMP), `privapp-permissions-com.qualcomm.location.xml`,
  `privapp-permissions-google-system.xml`, `privapp-permissions-platform.xml`, `qti_permissions.xml`
  (`com.qti.permission.DIAG`→`oem_2901`, `com.qti.permission.AUDIO`→`audio`).
- On A16 a missing privapp-permission XML for a prebuilt privileged app = boot **java.lang.IllegalStateException** in
  `PermissionManagerService` (crash at boot) — every carried privileged APK needs its XML (or `PRODUCT_PACKAGES` whitelist patch).

**Signature checks (the big blocker for carrying QTI APKs)**
- All QTI/Vsmart APKs are signed with the **Vsmart platform certificate** (`C=VN, ST=Haiphong, O=VinSmart, OU=Vsmart, CN=Vsmart,
  email=android@vinsmart.net.vn`), and most declare platform shared user IDs:
  `android.uid.phone` (ims, qcrilmsgtunnel, dpmserviceapp, datastatusnotification, DeviceInfo, DynamicDDSService, ModemTestMode,
  QtiTelephonyService, uceShimService, uimgbaservice, uimlpaservice, uimremoteclient, uimremoteserver, remotesimlockservice),
  `android.uid.system` (secureui, QdcmFF, QtiSystemService, PowerOffAlarm, Settings, Qmmi, VFM, WfdService, com.qualcomm.location,
  VTzSecureInfo, VPermissionController), `android.uid.systemui` (VinSystemUI), `android.uid.nfc` (NfcSec), `com.google.uid.shared` (GMS).
- crDroid 16 signs with its own platform key → these prebuilts **will fail the shared-user/platform-signature check** and be
  rejected at scan (`Package … has a signing lineage that diverges…`) unless (a) re-signed with the crDroid platform key
  (all QTI APKs together, so their self-declared signature permissions `com.qualcomm.permission.*`, `com.qti.permission.*`,
  `com.qualcomm.qti.permission.*`, `com.android.systemui.permission.{SELF,PLUGIN}` stay consistent), or (b) the ROM patch
  disabling signature verification is applied. ODEX in `oat/` is tied to the certificate too (drop it; re-odex on first boot).
- QTI jars in `/product/framework` link against QTI-specific APIs added by stock Vsmart-patched `framework.jar`/`services.jar`/
  `telephony-common.jar` (e.g. `org.codeaurora.internal.*`, `com.qualcomm.qti.internal.*`) — crDroid's A16 framework only has
  what Lineage/QCOM-CAF `telephony-ext` provides. **Version mismatches are the main risk** (R3-13 §6: stock vendor IMS HAL
  `radio.ims 1.5`, `imscmservice 2.2`, `uceservice 2.1`, `imsrtpservice 2.1` vs sm6125-common 23.2's 1.6/3.0).
- Product APKs embed custom permission definitions (protectionLevel signature): `com.qualcomm.permission.ATCMD` (atfwd),
  `USE_EMBMS_SERVICE{,_PLATFORM}` (embms), `org.codeaurora.permission.POWER_OFF_ALARM` (PowerOffAlarm),
  `android.permission.QTI_SYSTEM_SERVICE` (QtiSystemService), `com.qualcomm.qti.permission.{USE_QTI_TELEPHONY_SERVICE,
  ACCESS_USER_AUTHENTICATION_APIS}` (QtiTelephonyService), `com.qualcomm.qti.permission.REMOTE_SIMLOCK{,_AUTH}`,
  `com.qualcomm.permission.{USE_UIM_GBA_SERVICE,USE_QCRIL_MSG_TUNNEL,USE_PHONE_SERVICE,UIM_REMOTE_CLIENT,UIM_REMOTE_SERVER}`,
  `com.qti.permission.{USE_UIM_LPA_SERVICE,DIAG,AUDIO,BIND_QTI_IMS_SERVICE}`, `com.qualcomm.permission.READPROC` (dpmserviceapp,
  also granted gid readproc by `com.qti.dpmframework.xml`), `com.qti.snapdragon.sdk.permission.DISPLAY_SETTINGS` (colorservice).

**SELinux (A16 build from source)**
- Only `product_sepolicy.cil` is product SELinux: domain `systemhelper_app`, `hal_systemhelper_hwservice`, seapp
  `com.qualcomm.qti.services.systemhelper:systemhelper_service`; `product_hwservice_contexts` maps
  `vendor.qti.hardware.systemhelper::{ISystemResource,ISystemEvent}`; mapping `29.0.cil` for attributes `*_29_0`.
  `product_file_contexts`/`product_property_contexts`/`product_service_contexts` are empty. `plat_sepolicy.cil` has
  `hal_atfwd_hwservice` (6 refs). If systemhelper/atfwd prebuilts are kept, port these rules to `device/vsmart/juniper/sepolicy`
  (A16) — otherwise drop the apps.

**VINTF**
- System manifest declares `vendor.qti.hardware.radio.atcmdfwd@1.0::IAtCmdFwd/AtCmdFwdService`,
  `vendor.qti.hardware.sigma_miracast`, `vendor.qti.hardware.systemhelper` (see §6.2). Device compatibility matrix declares the
  QTI vendor HAL requirements (`com.qualcomm.qti.{imscmservice,uceservice,dpm.api,ant,wifidisplayhal}`, `com.quicinc.cne.{api,server}`,
  `android.hardware.radio{,.config}`, `IDeviceInfo`, `IImsRadio`, `IEmbms`, `ILinkLatency`, `IDpmQmi`, `ICryptfsHw`, …).
  crDroid device manifest must keep the QTI HAL list for the stock vendor to pass `checkvintf` (R3-13 §7.5).

**Other**
- `dpmd.rc` hard-codes `/system/product/bin/dpmd` (valid stock via `/system/product -> /product`; on A16 use `/product/bin/dpmd`).
- `com.qti.dpmframework.xml`, `telephonyservice.xml`, `vendor.qti.hardware.data.connection*.xml` hard-code
  `/system/product/framework/…` paths → rewrite to `/product/framework/…` (or whatever partition the jars land in) if ported.
- `/product/etc/permissions` entries reference `/product/framework/*.jar` by absolute path; crDroid's `SystemConfig` on A16 only
  scans `/system/etc`, `/system_ext/etc`, `/product/etc`, `/vendor/etc`, `/odm/etc` (and SKU dirs) — `/product/etc` is scanned, OK.
- `com.google.android.maps.xml` → `/product/framework/com.google.android.maps.jar` (Maps v1) — drop with GMS.

## 9. crDroid 16 guidance (copy / rebuild / drop)

**Verdict: do NOT flash or carry stock `/product.img` as a partition.** It holds A10 `com.android.settings`,
`com.android.systemui`, `com.android.settings.intelligence`, `com.android.carrierconfig`, `com.android.emergency` and 35 GMS apps
with the same package names as crDroid's own system apps → guaranteed duplicate-package conflicts and GMS boot crash loops.
Instead carry only what the device tree needs.

### 9.1 DROP (no action)
- Whole stock `csc` partition + `/product/csc/*` (R3-50 §5.1), all GMS APKs in product (`app`/`priv-app`), product
  `usr/srec`, product `media`, product `overlay/*` AOSP/GMS theme + `VinLauncherConfigOverlay`, product `framework` QTI jars
  and `lib{,64}` QTI HIDL stubs **unless** the telephony path below is taken, product `etc/sysconfig/google*.xml`,
  `default-permissions-google.xml`, `split-permissions-google.xml`, `privapp-permissions-google.xml`,
  `com.android.{settings,systemui,emergency,settings.intelligence}.xml`, stock Settings/VinSystemUI/SettingsIntelligence/
  CarrierConfig/EmergencyInfo/WallpaperCropper APKs.
- System-side: all Vsmart Vin*/V*/Vs* apps, stock `framework.jar`/`services.jar`/`VendorPropExt`/`ActivityExt`/`ConnectivityExt`/
  `feature_query`/`vTz`/`QPerformance`/`UxPerformance`/`qmapbridge`/`oem-services`/`tcm*`/`dpm.jar`/`com.qualcomm.location`,
  Vsmart sysconfig features, `privapp-permissions-vin.xml`, `privapp-permissions-vsmlogger.xml`, `com.vinsmart.software.camera.juniper.xml`.

### 9.2 REBUILD as device-tree overlays / props (mandatory for a juniper-feeling ROM)
- **`FrameworksResTarget`** → `device/vsmart/juniper/overlay/frameworks/base/core/res/res/values/config.xml`:
  cutout path from `FrameworksResTarget.apk` (`M 0,0 M 17.8,20.136 C … 41.475,37.973 … Z` for
  `config_mainBuiltInDisplayCutout`; `config_fillMainBuiltInDisplayCutout`), `rounded_corner_radius`,
  `rounded_corner_content_padding`, `status_bar_height_portrait/landscape`, `quick_qs_offset_height`, `quick_qs_total_height`,
  `config_useDevInputEventForAudioJack`, `config_wifi_softap_ieee80211ax_supported`, `config_dozeAlwaysOnEnabled`; and
  `overlay/frameworks/base/core/res/res/xml/power_profile.xml` extracted from the APK (juniper battery/cpu cluster values).
  (Values are compiled in `resources.arsc`; decode with aapt2/axml when building — the APK itself is the source of truth at
  `/vendor/overlay/FrameworksResTarget.apk` in the stock vendor image.)
- **Telephony/Telecom/SystemUI/CellBroadcast/CarrierConfig overlays** (`/vendor/overlay/*ResCommon`) → replace with
  LineageOS `sm6125-common` device overlays (carrier config, telephony injection, dialer/incall classes), or copy the stock
  `vendor.xml`/`telephony_injection.xml` values if they differ.
- **Props**: from `system/build.prop` + `product/build.prop` + `csc/RUS/build.prop`: put RIL/telephony/audio/media/BT/camera/NFC
  groups (§7.3) into `device/vsmart/juniper/{system.prop,vendor.prop}`; RUS identity (`ro.csc.carrier=RUS`,
  `ro.product.locale=ru-RU`, `persist.sys.timezone=Europe/Moscow`, `ro.com.google.clientidbase=android-vsmart`) into
  `PRODUCT_SYSTEM_PROPERTIES`; `ro.build.characteristics=nosdcard` if applicable; `ro.product.first_api_level=29`,
  `ro.vndk.version=29` in vendor props (R3-05 §8). Do not carry `ro.product.property_source_order`,
  `setupwizard.*`/`ro.opa.eligible_device`/`ro.com.google.gmsversion`, stock fingerprints.
  Re-check `persist.sys.force_sw_gles=1` (likely delete) and the camera aux package list.

### 9.3 COPY as prebuilts — only the optional QTI telephony stack (VoLTE/IMS)
Required for stock-vendor VoLTE (R3-13 §7.3, R3-89): either (A) **do nothing** and use crDroid/Lineage 23.2 source-built
`telephony-ext`, `ims-ext-common`, `qti-telephony-hidl-wrapper`, `qti-telephony-utils` (sm6125-common `common.mk:240-251`;
risk: version skew vs stock vendor `radio.ims 1.5`/`imscmservice 2.2`/`uceservice 2.1`/`imsrtpservice 2.1`), or (B) **carry the
stock QTI product set** as prebuilts placed in `system_ext`/`product` (ginkgo 23.2 ships newer equivalents at
`system_ext/priv-app/ims/ims.apk` + `system_ext/app/QtiTelephonyService/QtiTelephonyService.apk`):
  - APKs (25-ish): `ims`, `qcrilmsgtunnel`, `QtiTelephonyService`, `qcrilmsgtunnel`, `CallEnhancement`, `dpmserviceapp`, `atfwd`,
    `imssettings`, `uceShimService`, `uimlpaservice`, `uimgbaservice`, `CallFeaturesSetting`, `ConferenceDialer`, `ConfURIDialer`,
    `DynamicDDSService`, `datastatusnotification`, `DeviceInfo`, `embms`, `QtiSystemService`, `PowerOffAlarm`, `remotesimlockservice`,
    `remoteSimLockAuthentication`, `uimremote{client,server}`, `com.qualcomm.qti.services.systemhelper`, `com.qualcomm.qti.services.secureui`.
  - Jars (55, `/product/framework`): `qti-telephony-common`, `qti-telephony-hidl-wrapper`, `qti-telephony-utils`,
    `QtiTelephonyServicelibrary`, `qcrilhook`, `ims-ext-common`, `embmslibrary`, `com.qti.dpmframework`, `dpmapi`,
    `com.qualcomm.qti.imscmservice-V2.{0,1,2}-java`, `com.qualcomm.qti.uceservice-V2.{0,1}-java`, `uim*` jars, `vendor.qti.*` jars.
  - libs (product `lib/` + `lib64/`, 145+146 files) + the 3 symlinks in APK dirs; `bin/dpmd` + `etc/dpm/dpm.conf` + `dpmd.rc`
    (fix path to `/product/bin/dpmd` or `/system_ext/bin/dpmd`).
  - permission XMLs: `telephony_product_privapp-permissions-qti.xml`, `com.qualcomm.qti.imscmservice-V2.*-java.xml`, `ims_ext_common.xml`,
    `qti_telephony_{hidl_wrapper,utils}.xml`, `qcrilhook.xml`, `telephonyservice.xml`, `Uim*.xml`, `lpa.xml`, `uimremote*.xml`,
    `RemoteSimlock*.xml`, `embms*.xml`, `dpmapi.xml`, `com.qti.dpmframework.xml`, `vendor.qti.hardware.data.connection-V1.{0,1}-java.xml`
    (fix `/system/product/…` paths), `qti_whitelist.xml`, `qti_permissions.xml`, `privapp-permissions-qti.xml` (system side).
  - **Re-sign all of them with the crDroid platform key** (or keep the stock platform key by using Vsmart's cert? not available —
    the cert is public, the private key is not). Without re-signing, shared-user/system apps are rejected. Drop all A10 `oat/` odex/vdex.
  - SELinux/VINTF: port `systemhelper_app`/`hal_systemhelper_hwservice` rules + seapp, and add the 3 QTI HAL entries
    (`vendor.qti.hardware.systemhelper`, `…radio.atcmdfwd`, `…sigma_miracast`) to the device manifest if kept.
- **Skip copying**: stock GMS/WebView/Trichrome (crDroid ships its own WebView/Trichrome), `QtiSystemService`-like test apps,
  `ModemTestMode`, `QdcmFF`, `colorservice` (needs stock display pipeline), `seccamservice`/`secureui` (no secure-camera consumer
  in crDroid), `embms`/UIM-rSIM apps (no rSIM/eMBMS in RU networks), `PerformanceMode`.

### 9.4 Files to copy verbatim from `system`/`product` (cheap wins)
- `/vendor/overlay/FrameworksResTarget.apk` values (§9.2) — the only device-specific stock overlay.
- `/product/etc/public.libraries-qti.txt` only if `libupdateprof.qti.so`/`libthermalclient.qti.so` are shipped as product libs
  (the file is 2 lines; add `PRODUCT_PACKAGES` entries `libupdateprof.qti`/`libthermalclient.qti` if used by `QPerformance`).
- `system/etc/apns-conf.xml` (837,688 B, 3,858 APNs incl. mcc 250 RU — confirm `ims` APN type for RU operators) — Lineage builds
  its own `apns-conf.xml` from `device/…/apns-conf.xml`/`vendor`; check RU `ims` entries exist (R3-13 §6.4).

### 9.5 Device-tree diff vs ginkgo/sm6125-common (for the R3-85 tree)
Lineage `sm6125-common` 23.2 already puts the QTI telephony pieces in `system_ext` (`system_ext/priv-app/ims/ims.apk`,
`system_ext/app/QtiTelephonyService/QtiTelephonyService.apk`, `system_ext/framework/com.qti.dpmframework.jar`,
`system_ext/lib64/com.qualcomm.qti.dpm.api@1.0.so`, `system_ext/etc/permissions/…`) and builds
`ims-ext-common/qti-telephony-hidl-wrapper/qti-telephony-utils/telephony-ext` from source — use that layout for juniper,
but point the blobs at the **juniper stock A10 `product` files** (versions 1.5/2.2/2.1) instead of ginkgo's newer
system_ext blobs, or skip IMS prebuilts for first boot and accept stock-vendor-only telephony (R3-89).
