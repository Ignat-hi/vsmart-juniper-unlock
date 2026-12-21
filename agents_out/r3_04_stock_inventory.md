# R3-04 — Stock system/vendor configuration inventory (Vsmart Joy 4 `juniper`)

Status: complete (host-only; no adb/phone access in this run).
Scope: whole-device configuration map of the stock Android 10 (API 29) images — identity, VINTF, init/rc services, APEX/VNDK, porting checklist. Individual HAL bring-up is left to the domain agents.

## Evidence base, conventions

- Stock OTA `root/firmware/google_ota_673c346d.zip` → WSL `/root/stock/{vendor,system,product,csc}.img` → text trees `/mnt/e/wsl/stock/tree/<part>/` (= `E:/wsl/stock/tree/<part>/`, cited below as `T:<part>/<file>`), listings `E:/wsl/stock/ls_<part>.txt` / `links_<part>.txt`, OTA metadata `E:/wsl/stock/ota_meta/`.
- Phone-side dump (RUS build, captured earlier host-side, not refreshed): `device_tree_extracted/props/getprop_root.txt`, `device_tree_extracted/partitions/*`.
- Scratch for this task, `agents_out/_r3_stockinv/`: `parse_rc.py` → `fresh_vendor_services.tsv`; `parse_vintf.py` → `vintf_hal_rows.tsv`; `join_hal.py` → `hal_join.tsv`; `gen_tables.py` → `hal_table.md`, `svc_table.md`; `legacy_manifest_rows.tsv`.
- Dead-run scratch re-verified against the fresh trees: `diff -rq` clean and sha256 identical for 16 key files; all 57 files of `device_tree_extracted/` that have a stock counterpart hash-identical. Reuse was valid.
- Confidence: plain text = read directly from a file; `~inferred` = matched by lib/binary-name evidence, not by an rc `interface` line; `UNVERIFIED` = no direct evidence found.

---

## 1. Device identity / properties

Stock images carry one shared build, `juniper_open` (OPN). The retail variant is selected at runtime by CSC: `/csc/{OPN,RUS}/build.prop` are symlinks to `/product/csc/{OPN,RUS}/build.prop`, and `ro.product.property_source_order=csc,odm,vendor,product,product_services,system` (`T:system/system/build.prop:284`) makes the CSC file win for every partition's `*.build.*` and product-name props. The phone runs **RUS** (`juniper_rus`, `V441E_RUS_U_A5_201208`).

| Property | Stock images (OPN) | Phone getprop (RUS) | Source |
|---|---|---|---|
| ro.product.brand / manufacturer | vsmart (via `ro.product.vendor.*`, csc) | vsmart | vendor, csc |
| ro.product.device | juniper | juniper | vendor, phone |
| ro.product.name | juniper_open → juniper_rus (csc) | juniper_rus | vendor.prop, csc RUS |
| ro.product.model | Joy 4 | Joy 4 | vendor, phone |
| ro.product.board / ro.board.platform | trinket / trinket | trinket | `T:vendor/build.prop` |
| ro.product.first_api_level | 29 | 29 | `T:vendor/build.prop:3` |
| ro.build.id | QKQ1.200603.001 | QKQ1.200603.001 | system, vendor, product, odm |
| ro.build.version.release / sdk | 10 / 29 | 10 / 29 | system |
| ro.build.version.security_patch | 2020-12-01 | 2020-12-01 | system |
| ro.vendor.build.security_patch | 2020-12-01 | 2020-12-01 | vendor |
| ro.build.version.incremental | V441A_OPN_U_A5_201208 | V441E_RUS_U_A5_201208 | system; csc RUS |
| ro.build.fingerprint | vsmart/juniper_open/juniper:10/QKQ1.200603.001/V441A_OPN_U_A5_201208:user/release-keys | vsmart/juniper_rus/juniper:10/QKQ1.200603.001/V441E_RUS_U_A5_201208:user/release-keys | system; csc RUS |
| ro.build.flavor | juniper_open-user | juniper_rus-user | system; csc RUS |
| ro.build.type / tags | user / release-keys | user / release-keys | system |
| ro.build.date / date.utc | Tue Dec 8 17:46:57 +07 2020 / 1607424417 | same | all parts |
| ro.build.host / ro.build.user | vsm-build-svr09-pp / vsmart | same | system |
| ro.build.description | juniper_open-user 10 … (csc flips) | juniper_rus-user 10 QKQ1.200603.001 V441E_RUS_U_A5_201208 release-keys | system; csc RUS |
| ro.vendor.build.{id,version.incremental,version.sdk,version.release,date,date.utc} | QKQ1.200603.001 / V441A_OPN_U_A5_201208 / 29 / 10 / same date / 1607424417 | … / V441E_RUS_U_A5_201208 / … | vendor; csc RUS |
| ro.vendor.build.fingerprint | vsmart/juniper_open/juniper:10/…V441A_OPN… | vsmart/juniper_rus/juniper:10/…V441E_RUS… | vendor; csc RUS |
| ro.system.build.* , ro.product.build.* , ro.odm.build.* | same id/date/utc; incremental V441A_OPN_U_A5_201208 (csc flips to RUS); sdk 29; release 10; type user; tags release-keys | V441E_RUS_… | system, product, odm; csc RUS |
| ro.product.vendor.{brand,device,manufacturer,model,name} | vsmart, juniper, vsmart, Joy 4, juniper_open | …, juniper_rus | vendor; csc RUS |
| ro.build.version.{preview_sdk,codename,min_supported_target_sdk} | 0 / REL / 23 | 0 / REL / 23 | system |
| ro.treble.enabled | true | true | `T:system/system/build.prop:304` |
| ro.vndk.version | 29 | 29 | `T:vendor/default.prop` |
| ro.zygote | zygote64_32 | zygote64_32 | `T:vendor/default.prop` |
| ro.product.cpu.abi / abilist | arm64-v8a / arm64-v8a,armeabi-v7a,armeabi | same | system |
| ro.product.locale | en-US → ru-RU (csc RUS) | ru-RU | system; csc RUS |
| persist.sys.timezone | Asia/Ho_Chi_Minh → Europe/Moscow (csc RUS) | Asia/Almaty (runtime) | system; csc RUS; phone |
| ro.hardware / ro.hardware.egl / ro.hardware.vulkan | qcom (boot cmdline) / adreno / adreno | qcom / adreno / adreno | boot, `T:vendor/build.prop:40-41` |
| ro.boot.dynamic_partitions | true | true | vendor |
| ro.apex.updatable | true | true | vendor |
| ro.control_privapp_permissions | enforce | enforce | vendor |
| ro.sf.lcd_density / ro.sf.recovery_density | 480 / xxhdpi | 480 | `T:vendor/build.prop:11` |
| rild.libpath / persist.radio.multisim.config / ro.telephony.default_network | /vendor/lib64/libril-qc-hal-qmi.so / dsds / 9,9 | same | vendor, system |
| ro.crypto.volume.filenames_mode / ro.crypto.allow_encrypt_override | aes-256-cts / true | aes-256-cts; state=encrypted, type=file | vendor |
| ro.secure / ro.debuggable / ro.adb.secure | 1 / 0 / 1 | same | phone; vendor/default.prop |
| ro.oem_unlock_supported | 1 | 1 | `T:vendor/default.prop` |
| ro.frp.pst | /dev/block/bootdevice/by-name/frp | same | vendor |
| ro.vendor.extension_library / vendor.qcom.bluetooth.soc / ro.hardware.keystore_desede | libqti-perfd-client.so / cherokee / true | same | vendor |
| ro.nfc.port / ro.boot.hardware.nfc | I2C / false | I2C / false (but ro.boot.nfc=true, sku nfc) | system |
| ro.com.google.clientidbase | android-vsmart | android-vsmart | system |
| ro.csc.carrier | OPN | RUS | csc OPN / RUS |

`ro.boot.*` observed on the phone (bootloader/DT-provided, `device_tree_extracted/props/getprop_root.txt`):

| Key | Value | Key | Value |
|---|---|---|---|
| ro.boot.avb_version | 1.1 | ro.boot.vbmeta.avb_version | 1.0 |
| ro.boot.vbmeta.size | 9024 | ro.boot.vbmeta.digest | 9d4be4df658e9ddd4fc16ca6714f93a97bd20c4caf272a2dc0090cdd7394d2b8 |
| ro.boot.vbmeta.device_state / verifiedbootstate / veritymode / flash.locked | locked / green / enforcing / 1 | ro.boot.secureboot | yes |
| ro.boot.baseband / hardware / hardware.revision | msm / qcom / MP1.0 | ro.boot.hwversion | MP1.0 |
| ro.boot.board_id / buyercode | K89441BA1_BLK / RUS | ro.boot.serialno | BKG00129482 |
| ro.boot.boot_devices / bootdevice | soc/4804000.ufshc / 4804000.ufshc | ro.boot.bootreason | cbl |
| ro.boot.console / dtb_idx / dtbo_idx | ttyMSM0 / 7 / 0 | ro.boot.dynamic_partitions | true |
| ro.boot.hardware.nfc / nfc / product.hardware.sku | false / true / nfc | ro.boot.keymaster / memcg | 1 / 1 |
| runtime | apexd.status=ready, sys.boot_completed=1, sys.boot.reason=bootloader | | |

Notes:
- Variant (RUS/OPN) is a CSC build.prop overlay only; **no image differences** apart from `/product/csc/*`. Device tree must reproduce the identity by itself (crDroid does not consume `/csc`).
- `ro.hardware=qcom` comes from the boot cmdline (`androidboot.hardware=qcom`).
- Stock system image is system-as-root and contains symlink `system/vendor -> /vendor` (`E:/wsl/stock/links_system.txt:283`) — see §5, it is load-bearing.

---

## 2. VINTF: vendor manifest → compatibility matrix → framework requirements

### 2.1 Files

| File | What it is |
|---|---|
| `T:vendor/etc/vintf/manifest.xml` | vendor device manifest, `target-level=4`, 90 `<hal>` stanzas (87 unique names), all `format="hidl"`, 121 `<fqname>` entries |
| `T:vendor/etc/vintf/manifest/*.xml` (5) | fragments: `android.hardware.atrace@1.0-service.xml`, `android.hardware.cas@1.1-service.xml`, `android.hardware.gnss@2.0-service-qti.xml`, `manifest_android.hardware.drm@1.2-service.widevine.xml`, `vendor.qti.gnss@3.0-service.xml` |
| `T:vendor/odm/etc/vintf/manifest_nfc.xml` | ODM fragment: `android.hardware.nfc` 1.2 `INfc/default` (only source of nfc) |
| `T:vendor/manifest.xml` | legacy root-level copy (91 `<hal>`, old `<interface>` style): same target-level 4, **lacks** atrace, cas, nfc, vTzService and the fragment additions; runtime precedence vs `etc/vintf/manifest.xml` not verified this run |
| `T:vendor/etc/vintf/compatibility_matrix.xml` | vendor device compatibility matrix (what the vendor needs **from** the framework), see §2.3 |
| `T:system/system/etc/vintf/manifest.xml` + `manifest/` (5) | framework manifest: level-4 framework HALs (displayservice, schedulerservice, sensorservice, hidl manager 1.2, hidl.memory passthrough IMapper/ashmem, hidl.token, netd 1.1, wifi.keystore, netutils-wrapper 1.0, `vendor.qti.hardware.radio.atcmdfwd` 1.0 `IAtCmdFwd/AtCmdFwdService`, `vendor.qti.hardware.sigma_miracast` 1.0, `vendor.qti.hardware.systemhelper` 1.0; `vendor-ndk 29`, `system-sdk 28,29`); fragments add stats 1.0, hidl.allocator 1.0, system.suspend 1.0, cameraservice 2.0, media.c2 software |
| `T:system/system/etc/vintf/compatibility_matrix.{1,2,3,4,legacy}.xml` | framework compatibility matrices per FCM level (level 4 = Android 10) |

### 2.2 HAL table (90 unique HAL names; manifest.xml + fragments + ODM)

Legend: `ver` derived from the `@x.y::` prefixes (all `hidl`, all `hwbinder` except the three `passthrough(32+64)` rows); `matching rc/service` plain = direct rc `interface` line or manifest-only HAL whose rc file name matches; `~inferred` = same-process mapping by lib/binary evidence; `UNVERIFIED` = no evidence found in vendor rc/libs.

| HAL | ver | interface / instance (fqname) | transport | matching rc/service |
|---|---|---|---|---|
| `android.hardware.audio` | 5.0 | `@5.0::IDevicesFactory/default` | hwbinder | vendor.audio-hal-2-0 (`android.hardware.audio@2.0-service.rc`; overridden by `hw/init.qcom.rc:1093`) |
| `android.hardware.audio.effect` | 5.0 | `@5.0::IEffectsFactory/default` | hwbinder | vendor.audio-hal-2-0 (same process; `lib64/hw/android.hardware.audio.effect@5.0-impl.so`) ~inferred |
| `android.hardware.biometrics.fingerprint` | 2.1 | `@2.1::IBiometricsFingerprint/default` | hwbinder | vendor.fps_hal (`android.hardware.biometrics.fingerprint@2.1-service.rc`) |
| `android.hardware.bluetooth` | 1.0 | `@1.0::IBluetoothHci/default` | hwbinder | vendor.bluetooth-1-0-qti (`android.hardware.bluetooth@1.0-service-qti.rc`) |
| `android.hardware.bluetooth.audio` | 2.0 | `@2.0::IBluetoothAudioProvidersFactory/default` | hwbinder | vendor.bluetooth-1-0-qti ~inferred (bluetooth.audio@2.0 + qti bt-audio impls in lib64/hw) |
| `android.hardware.camera.provider` | 2.4 | `@2.4::ICameraProvider/legacy/0` | hwbinder | vendor.camera-provider-2-4 (`android.hardware.camera.provider@2.4-service.rc`) |
| `android.hardware.configstore` | 1.1 | `@1.1::ISurfaceFlingerConfigs/default` | hwbinder | vendor.configstore-hal (`android.hardware.configstore@1.1-service.rc`) |
| `android.hardware.drm` | 1.0, 1.1, 1.2 | `@1.0::ICryptoFactory/default`<br>`@1.0::IDrmFactory/default`<br>`@1.1::ICryptoFactory/wfdhdcp`<br>`@1.1::IDrmFactory/wfdhdcp`<br>`@1.2::ICryptoFactory/clearkey`<br>`@1.2::ICryptoFactory/widevine`<br>`@1.2::IDrmFactory/clearkey`<br>`@1.2::IDrmFactory/widevine` | hwbinder | 1.0: vendor.drm-hal-1-0; 1.1 wfdhdcp: wfdhdcphalservice; 1.2 clearkey: vendor.drm-clearkey-hal-1-2; 1.2 widevine: vendor.drm-widevine-hal-1-2 |
| `android.hardware.gatekeeper` | 1.0 | `@1.0::IGatekeeper/default` | hwbinder | gatekeeper-1-0 (`android.hardware.gatekeeper@1.0-service-qti.rc`) |
| `android.hardware.gnss` | 1.0, 1.1, 2.0 | `@1.0::IGnss/gnss_vendor`<br>`@1.1::IGnss/default`<br>`@2.0::IGnss/default` | hwbinder | gnss_service (`android.hardware.gnss@2.0-service-qti.rc`) |
| `android.hardware.graphics.allocator` | 2.0 | `@2.0::IAllocator/default` | hwbinder | vendor.qti.hardware.display.allocator (`vendor.qti.hardware.display.allocator-service.rc`) ~inferred |
| `android.hardware.graphics.composer` | 2.3 | `@2.3::IComposer/default` | hwbinder | vendor.hwcomposer-2-3 (`android.hardware.graphics.composer@2.3-service.rc`) |
| `android.hardware.graphics.mapper` | 2.1 | `@2.1::IMapper/default` | passthrough(32+64) | passthrough, no service (`gralloc.trinket.so`, `android.hardware.graphics.mapper@2.0-impl-qti-display.so`) |
| `android.hardware.health` | 2.0 | `@2.0::IHealth/default` | hwbinder | health-hal-2-0 (`android.hardware.health@2.0-service.rc`) |
| `android.hardware.keymaster` | 4.0 | `@4.0::IKeymasterDevice/default` | hwbinder | keymaster-4-0 (`android.hardware.keymaster@4.0-service-qti.rc`) |
| `android.hardware.light` | 2.0 | `@2.0::ILight/default` | hwbinder | vendor.light-hal-2-0 (`android.hardware.light@2.0-service.rc`) |
| `android.hardware.media.omx` | 1.0 | `@1.0::IOmx/default`<br>`@1.0::IOmxStore/default` | hwbinder | vendor.media.omx (`android.hardware.media.omx@1.0-service.rc`) |
| `android.hardware.memtrack` | 1.0 | `@1.0::IMemtrack/default` | hwbinder | vendor.memtrack-hal-1-0 (`android.hardware.memtrack@1.0-service.rc`) |
| `android.hardware.neuralnetworks` | 1.2 | `@1.2::IDevice/qti-default`<br>`@1.2::IDevice/qti-dsp`<br>`@1.2::IDevice/qti-gpu` | hwbinder | neuralnetworks_hal_service (`android.hardware.neuralnetworks@1.2-service-qti.rc`) |
| `android.hardware.power` | 1.0 | `@1.0::IPower/default` | hwbinder | vendor.power-hal-1-0 (`android.hardware.power@1.0-service.rc`) |
| `android.hardware.radio` | 1.2, 1.4 | `@1.2::ISap/slot1`<br>`@1.2::ISap/slot2`<br>`@1.4::IRadio/slot1`<br>`@1.4::IRadio/slot2` | hwbinder | vendor.qcrild & vendor.qcrild2 (`qcrild.rc`, disabled; started by qcom-c_main-sh `/vendor/bin/init.class_main.sh:92,115`) ~inferred |
| `android.hardware.radio.config` | 1.1 | `@1.1::IRadioConfig/default` | hwbinder | vendor.qcrild ~inferred |
| `android.hardware.renderscript` | 1.0 | `@1.0::IDevice/default` | passthrough(32+64) | passthrough, no service (`lib64/hw/android.hardware.renderscript@1.0-impl.so`) |
| `android.hardware.secure_element` | 1.0 | `@1.0::ISecureElement/SIM1`<br>`@1.0::ISecureElement/SIM2` | hwbinder | UNVERIFIED (no rc/lib with this name in vendor listing) |
| `android.hardware.sensors` | 1.0 | `@1.0::ISensors/default` | hwbinder | vendor.sensors-hal-1-0 (`android.hardware.sensors@1.0-service.rc`) |
| `android.hardware.soundtrigger` | 2.1 | `@2.1::ISoundTriggerHw/default` | hwbinder | vendor.audio-hal-2-0 ~inferred (`lib64/hw/sound_trigger.primary.trinket.so`) |
| `android.hardware.tetheroffload.config` | 1.0 | `@1.0::IOffloadConfig/default` | hwbinder | UNVERIFIED (no rc/lib with this name in vendor listing) |
| `android.hardware.tetheroffload.control` | 1.0 | `@1.0::IOffloadControl/default` | hwbinder | UNVERIFIED (no rc/lib with this name in vendor listing) |
| `android.hardware.thermal` | 1.0 | `@1.0::IThermal/default` | hwbinder | vendor.thermal-hal-1-0 (`android.hardware.thermal@1.0-service.rc`) |
| `android.hardware.usb` | 1.0 | `@1.0::IUsb/default` | hwbinder | vendor.usb-hal-1-0 (`android.hardware.usb@1.0-service.rc`) |
| `android.hardware.vibrator` | 1.0 | `@1.0::IVibrator/default` | hwbinder | vendor.vibrator-1-0 (`android.hardware.vibrator@1.0-service.rc`) |
| `android.hardware.wifi` | 1.3 | `@1.3::IWifi/default` | hwbinder | vendor.wifi_hal_legacy (`android.hardware.wifi@1.0-service.rc`) ~inferred |
| `android.hardware.wifi.hostapd` | 1.1 | `@1.1::IHostapd/default` | hwbinder | hostapd (`hostapd.android.rc`) - rc `interface` |
| `android.hardware.wifi.supplicant` | 1.2 | `@1.2::ISupplicant/default` | hwbinder | wpa_supplicant (`hw/init.qcom.rc:628`) - rc `interface` |
| `com.qualcomm.qti.ant` | 1.0 | `@1.0::IAntHci/default` | hwbinder | UNVERIFIED (`lib64/hw/com.qualcomm.qti.ant@1.0-impl.so` present, no service) |
| `com.qualcomm.qti.dpm.api` | 1.0 | `@1.0::IdpmQmi/dpmQmiService` | hwbinder | dpmQmiMgr (`dpmQmiMgr.rc`) ~inferred |
| `com.qualcomm.qti.imscmservice` | 2.2 | `@2.2::IImsCmService/qti.ims.connectionmanagerservice` | hwbinder | IMS daemons (`imsdatadaemon.rc`/`ims_rtp_daemon.rc`/`imsrcsd.rc`) - UNVERIFIED which |
| `com.qualcomm.qti.uceservice` | 2.1 | `@2.1::IUceService/com.qualcomm.qti.uceservice` | hwbinder | IMS daemons - UNVERIFIED which |
| `vendor.display.color` | 1.3 | `@1.3::IDisplayColor/default` | hwbinder | display-color-hal-1-0 (`vendor.display.color@1.0-service.rc`) |
| `vendor.display.config` | 1.11 | `@1.11::IDisplayConfig/default` | hwbinder | vendor.hwcomposer-2-3 ~inferred (UNVERIFIED) |
| `vendor.display.postproc` | 1.0 | `@1.0::IDisplayPostproc/default` | hwbinder | UNVERIFIED |
| `vendor.fpsensor.hardware.fpsensorhidlsvc` | 2.0 | `@2.0::IFpsensorHidlSvc/default` | hwbinder | vendor.fps_hal ~inferred (`lib64/vendor.fpsensor.hardware.fpsensorhidlsvc@2.0.so`) |
| `vendor.qti.data.factory` | 2.1 | `@2.1::IFactory/default` | hwbinder | UNVERIFIED (maybe vendor.dataqti `/vendor/bin/qti`) |
| `vendor.qti.esepowermanager` | 1.0 | `@1.0::IEsePowerManager/default` | hwbinder | qti_esepowermanager_service (`vendor.qti.esepowermanager@1.0-service.rc`) |
| `vendor.qti.gnss` | 1.2, 2.1, 3.0 | `@1.2::ILocHidlGnss/gnss_vendor`<br>`@2.1::ILocHidlGnss/gnss_vendor`<br>`@3.0::ILocHidlGnss/gnss_vendor` | hwbinder | gnss_service ~inferred (`vendor.qti.gnss@3.0-impl.so`) |
| `vendor.qti.hardware.alarm` | 1.0 | `@1.0::IAlarm/default` | hwbinder | alarm-hal-1-0 - rc `interface` |
| `vendor.qti.hardware.bluetooth_audio` | 2.0 | `@2.0::IBluetoothAudioProvidersFactory/default` | hwbinder | vendor.bluetooth-1-0-qti ~inferred |
| `vendor.qti.hardware.bluetooth_sar` | 1.0 | `@1.0::IBluetoothSar/default` | hwbinder | vendor.bluetooth-1-0-qti ~inferred |
| `vendor.qti.hardware.btconfigstore` | 1.0 | `@1.0::IBTConfigStore/default` | hwbinder | vendor.bluetooth-1-0-qti ~inferred |
| `vendor.qti.hardware.capabilityconfigstore` | 1.0 | `@1.0::ICapabilityConfigStore/default` | hwbinder | vendor.capabilityconfigstore (`vendor.qti.hardware.capabilityconfigstore@1.0-service.rc`) |
| `vendor.qti.hardware.cryptfshw` | 1.0 | `@1.0::ICryptfsHw/default` | hwbinder | cryptfshw-1-0 (`vendor.qti.hardware.cryptfshw@1.0-service-qti.rc`) |
| `vendor.qti.hardware.data.connection` | 1.1 | `@1.1::IDataConnection/slot1`<br>`@1.1::IDataConnection/slot2` | hwbinder | UNVERIFIED (maybe vendor.dataqti) |
| `vendor.qti.hardware.data.latency` | 1.0 | `@1.0::ILinkLatency/default` | hwbinder | UNVERIFIED (maybe vendor.dataqti) |
| `vendor.qti.hardware.display.allocator` | 1.0 | `@1.0::IQtiAllocator/default` | hwbinder | vendor.qti.hardware.display.allocator (`vendor.qti.hardware.display.allocator-service.rc`) |
| `vendor.qti.hardware.display.mapper` | 2.0 | `@2.0::IQtiMapper/default` | passthrough(32+64) | passthrough, no service (`lib64/hw/vendor.qti.hardware.display.mapper@2.0-impl.so`) |
| `vendor.qti.hardware.factory` | 1.1 | `@1.1::IFactory/default` | hwbinder | vendor-factory-hal-1-0 - rc `interface` |
| `vendor.qti.hardware.fm` | 1.0 | `@1.0::IFmHci/default` | hwbinder | vendor.fm (`init.qti.fm.rc`, disabled oneshot script) ~inferred |
| `vendor.qti.hardware.iop` | 2.0 | `@2.0::IIop/default` | hwbinder | iop-hal-2-0 (`vendor.qti.hardware.iop@2.0-service.rc`) |
| `vendor.qti.hardware.perf` | 2.0 | `@2.0::IPerf/default` | hwbinder | perf-hal-2-0 (`vendor.qti.hardware.perf@2.0-service.rc`) |
| `vendor.qti.hardware.qdutils_disp` | 1.0 | `@1.0::IQdutilsDisp/default` | hwbinder | qdutils_disp-1-0 (`vendor.qti.hardware.qdutils_disp@1.0-service-qti.rc`) |
| `vendor.qti.hardware.qseecom` | 1.0 | `@1.0::IQSEECom/default` | hwbinder | qseecom-service (`vendor.qti.hardware.qseecom@1.0-service.rc`) |
| `vendor.qti.hardware.qteeconnector` | 1.0 | `@1.0::IAppConnector/default`<br>`@1.0::IGPAppConnector/default` | hwbinder | qteeconnector-hal-1-0 (`vendor.qti.hardware.qteeconnector@1.0-service.rc`) |
| `vendor.qti.hardware.radio.am` | 1.0 | `@1.0::IQcRilAudio/slot1`<br>`@1.0::IQcRilAudio/slot2` | hwbinder | vendor.qcrild ~inferred |
| `vendor.qti.hardware.radio.ims` | 1.5 | `@1.5::IImsRadio/imsradio0`<br>`@1.5::IImsRadio/imsradio1` | hwbinder | IMS daemons - UNVERIFIED which |
| `vendor.qti.hardware.radio.lpa` | 1.0 | `@1.0::IUimLpa/UimLpa0`<br>`@1.0::IUimLpa/UimLpa1` | hwbinder | vendor.qcrild ~inferred |
| `vendor.qti.hardware.radio.qcriNvOpt` | 1.0 | `@1.0::IqcriNvOpt/qcrinvopt0`<br>`@1.0::IqcriNvOpt/qcrinvopt1` | hwbinder | vendor.qcrild ~inferred |
| `vendor.qti.hardware.radio.qcrilhook` | 1.0 | `@1.0::IQtiOemHook/oemhook0`<br>`@1.0::IQtiOemHook/oemhook1` | hwbinder | vendor.qcrild ~inferred |
| `vendor.qti.hardware.radio.qtiradio` | 1.0, 2.4 | `@1.0::IQtiRadio/slot1`<br>`@1.0::IQtiRadio/slot2`<br>`@2.4::IQtiRadio/slot1`<br>`@2.4::IQtiRadio/slot2` | hwbinder | vendor.qcrild ~inferred |
| `vendor.qti.hardware.radio.uim` | 1.2 | `@1.2::IUim/Uim0`<br>`@1.2::IUim/Uim1` | hwbinder | vendor.qcrild ~inferred |
| `vendor.qti.hardware.radio.uim_remote_client` | 1.0 | `@1.0::IUimRemoteServiceClient/uimRemoteClient0`<br>`@1.0::IUimRemoteServiceClient/uimRemoteClient1` | hwbinder | vendor.qcrild ~inferred |
| `vendor.qti.hardware.radio.uim_remote_server` | 1.0 | `@1.0::IUimRemoteServiceServer/uimRemoteServer0`<br>`@1.0::IUimRemoteServiceServer/uimRemoteServer1` | hwbinder | vendor.qcrild ~inferred |
| `vendor.qti.hardware.scve.objecttracker` | 1.0 | `@1.0::IObjectTracker/objectTracker` | hwbinder | objectTracker (`vendor.qti.hardware.scve.objecttracker@1.0-service.rc`) |
| `vendor.qti.hardware.scve.panorama` | 1.0 | `@1.0::IPanoramaStitching/panoStitching`<br>`@1.0::IPanoramaTracking/panoTracking` | hwbinder | panorama (`vendor.qti.hardware.scve.panorama@1.0-service.rc`) |
| `vendor.qti.hardware.sensorscalibrate` | 1.0 | `@1.0::ISensorsCalibrate/default` | hwbinder | sensorscal-hal-1-0 (`vendor.qti.hardware.sensorscalibrate@1.0-service.rc`) |
| `vendor.qti.hardware.servicetracker` | 1.1 | `@1.1::IServicetracker/default` | hwbinder | vendor.servicetracker-1-1 (`vendor.qti.hardware.servicetracker@1.1-service.rc`) |
| `vendor.qti.hardware.soter` | 1.0 | `@1.0::ISoter/default` | hwbinder | soter-1-0 (`vendor.qti.hardware.soter@1.0-service.rc`) |
| `vendor.qti.hardware.tui_comm` | 1.0 | `@1.0::ITuiComm/default` | hwbinder | tui_comm-1-0 (`vendor.qti.hardware.tui_comm@1.0-service-qti.rc`) |
| `vendor.qti.hardware.wifi.hostapd` | 1.1 | `@1.1::IHostapdVendor/default` | hwbinder | hostapd ~inferred (`vendor.qti.hardware.wifi.hostapd@1.1.so`) |
| `vendor.qti.hardware.wifi.supplicant` | 2.2 | `@2.2::ISupplicantVendor/default` | hwbinder | wpa_supplicant ~inferred (`vendor.qti.hardware.wifi.supplicant@2.2.so`) |
| `vendor.qti.hardware.wifi.wifilearner` | 1.0 | `@1.0::IWifiStats/wifiStats` | hwbinder | vendor.wifilearner - rc `interface` |
| `vendor.qti.hardware.wifidisplaysession` | 1.0 | `@1.0::IWifiDisplaySession/wifidisplaysession`<br>`@1.0::IWifiDisplaySessionAudioTrack/wifidisplaysessionaudiotrack`<br>`@1.0::IWifiDisplaySessionImageTrack/wifidisplaysessionimagetrack`<br>`@1.0::IWifiDisplaySessionVideoTrack/wifidisplaysessionvideotrack` | hwbinder | wifidisplayhalservice (`com.qualcomm.qti.wifidisplayhal@1.0-service.rc`) ~inferred |
| `vendor.qti.hardware.wigig.netperftuner` | 1.0 | `@1.0::INetPerfTuner/default` | hwbinder | wigignpt - rc `interface` |
| `vendor.qti.hardware.wigig.supptunnel` | 1.0 | `@1.0::ISuppTunnelProvider/default` | hwbinder | wigighalsvc - rc `interface` |
| `vendor.qti.ims.callinfo` | 1.0 | `@1.0::IService/default` | hwbinder | IMS daemons - UNVERIFIED which |
| `vendor.qti.imsrtpservice` | 2.1 | `@2.1::IRTPService/imsrtpservice` | hwbinder | vendor.ims_rtp_daemon ~inferred |
| `vendor.qti.power.pasrmanager` | 1.0 | `@1.0::IPasrManager/default` | hwbinder | pasr-hal-1-0 (`vendor.qti.power.pasrmanager@1.0-service.rc`) |
| `vendor.vin.vTzService` | 1.0 | `@1.0::IvTzService/default` | hwbinder | vTzService (`vendor.vin.vTzService@1.0-service.rc`) |
| `android.hardware.atrace` | 1.0 | `@1.0::IAtraceDevice/default` | hwbinder | vendor.atrace-hal-1-0 (`android.hardware.atrace@1.0-service.rc`) |
| `android.hardware.cas` | 1.1 | `@1.1::IMediaCasService/default` | hwbinder | vendor.cas-hal-1-1 (`android.hardware.cas@1.1-service.rc`) |
| `android.hardware.nfc` | 1.2 | `@1.2::INfc/default` | hwbinder | nfc_hal_service (`android.hardware.nfc@1.2-service.sec.rc`, disabled; started on `ro.boot.nfc=true`) |

Notes:
- Passthrough HALs (no service process): `android.hardware.graphics.mapper@2.1` (`gralloc.trinket.so`, `android.hardware.graphics.mapper@2.0-impl-qti-display.so`), `android.hardware.renderscript@1.0` (`lib64/hw/android.hardware.renderscript@1.0-impl.so`), `vendor.qti.hardware.display.mapper@2.0` (`lib64/hw/vendor.qti.hardware.display.mapper@2.0-impl.so`).
- Two rc `interface` declarations have **no** entry in any manifest: `android.hardware.contexthub@1.0::IContexthub` (`vendor.contexthub-hal-1-0`) and `vendor.qti.hardware.fstman@1.0::IFstManager` (`fstman_wlan0`; the fstman rc also defines `fstman` without interface). Neither service is running on the phone (`?` in the table: disabled, never started).
- Fragments add: atrace 1.0 and cas 1.1 (new names), gnss `@2.0::IGnss/default` (1.0 `gnss_vendor`/1.1 `default` come from manifest.xml), drm 1.2 `clearkey`/`widevine` factories (+1.1 `wfdhdcp`), vendor.qti.gnss `@3.0::ILocHidlGnss/gnss_vendor` (1.2/2.1 also re-declared).
- Every manifest HAL has a candidate owning service in the column above; only 18 stanzas declare rc `interface` lines, so most rows are name/lib mappings (`~inferred`). HAL families served by one process: audio family (`vendor.audio-hal-2-0`), qcrild family (radio*, data*), IMS family (4 daemons, UNVERIFIED which), Bluetooth family (`vendor.bluetooth-1-0-qti`), qsee/secure family (`qseecom-service`, `qteeconnector-hal-1-0`, `soter-1-0`).
- Suspected-but-unverified resolvers: `android.hardware.secure_element` (1.0 `ISecureElement/SIM1,SIM2`), `android.hardware.tetheroffload.{config,control}`, `com.qualcomm.qti.ant`, `vendor.display.{config,postproc}`, `vendor.qti.data.factory`, `vendor.qti.hardware.data.{connection,latency}` — vendor libs for these are absent from the `ls_vendor.txt` listing (system-side libs only); do not rely on them being functional in stock without further evidence.

### 2.3 Compatibility matrices

Vendor `compatibility_matrix.xml` (`type="device"`, required **from the framework**):
- `optional="false"`: `android.frameworks.schedulerservice` 1.0 `ISchedulingPolicyService/default`; `android.frameworks.sensorservice` 1.0 `ISensorManager/default`; `android.hidl.allocator` 1.0 `IAllocator/ashmem`; `android.hidl.manager` 1.0 `IServiceManager/default`; `android.hidl.memory` 1.0 `IMapper/ashmem`; `android.hidl.token` 1.0 `ITokenManager/default`; `android.system.wifi.keystore` 1.0 `IKeystore/default`.
- `optional="true"`: `vendor.qti.hardware.sigma_miracast` 1.0 `Isigma_miracast/sigmahal`.
- `<vendor-ndk><version>29</version></vendor-ndk>`; `<system-sdk><version>29</version></system-sdk>`.

Framework FCM level 4 (`T:system/system/etc/vintf/compatibility_matrix.4.xml`), `optional="false"` — i.e. **what the framework demands from the vendor** (all 10 are satisfied by the vendor manifest in §2.2):

| HAL | version(s) accepted | interface/instance | vendor manifest provides |
|---|---|---|---|
| android.hardware.audio | 5.0 | IDevicesFactory/default | 5.0 (also 2.0, 4.0) |
| android.hardware.audio.effect | 5.0 | IEffectsFactory/default | 5.0 |
| android.hardware.biometrics.fingerprint | 2.1 | IBiometricsFingerprint/default | 2.1 |
| android.hardware.gatekeeper | 1.0 | IGatekeeper/default | 1.0 |
| android.hardware.graphics.allocator | 2.0 or 3.0 | IAllocator/default | 2.0 |
| android.hardware.graphics.composer | 2.1–2.3 | IComposer/default | 2.3 |
| android.hardware.graphics.mapper | 2.1 or 3.0 | IMapper/default | 2.1 (passthrough) |
| android.hardware.health | 2.0 | IHealth/default | 2.0 |
| android.hardware.keymaster | 3.0 or 4.0 | IKeymasterDevice/default | 4.0 |
| vendor.fpsensor.hardware.fpsensorhidlsvc | 2.0 | IFpsensorHidlSvc/default | 2.0 |

(`compatibility_matrix.legacy.xml` is also shipped, for pre-level-1 checks; not relevant for a level-4 vendor.)

---

## 3. init rc → service → binary → owner (vendor services, 206 stanzas)

### 3.1 Parse order and layout

- `T:system/init.rc` imports `/vendor/etc/init/hw/init.${ro.hardware}.rc` → `ro.hardware=qcom` → **`hw/init.qcom.rc`**.
- `T:vendor/etc/init/hw/init.qcom.rc` (36634 B, 79 stanzas) imports `init.qcom.usb.rc` (93385 B, 1 stanza), `init.msm.usb.configfs.rc` (80613 B, 0 services — USB configfs `on` blocks), `init.target.rc` (16914 B, 20), `init.qcom.factory.rc` (7902 B, 22), and `init.qcom.test.rc` (line 32) — **this last file does not exist** in stock (hw/ holds only the 5 listed); missing import is tolerated.
- init then parses `/vendor/etc/init/*.rc`: 82 files, 84 stanzas. hw/ files are parsed first (through the import), therefore on duplicate service names the **hw/ stanza wins** (see §3.2).
- 206 stanzas total = 84 (vendor/etc/init) + 122 (hw/). 199 unique service names (7 duplicated). 104 disabled (`D`), 78 oneshot (`O`), 18 stanzas carry an rc `interface` line.
- Owners (user): system 84, root 33, none 22, audio 19, radio 16, wifi 10, media 8, bluetooth 3, gps 3, audioserver 2, shell 2, 1 each cameraserver, mediacodec, nfc, vendor_qrtr. Classes: main 55, late_start 46, hal 43, none 28, core 25, early_hal 5, "hal animation" 3, charger 1.
- Runtime state column `run` = phone `init.svc.<service>` from the getprop dump: **91 running, 11 stopped, 104 never started** (`?` = absent from dump).

### 3.2 Duplicates, `override`, and on-demand starts

- `override` (2): `hw/init.qcom.rc:1093-1108` `vendor.audio-hal-2-0` replaces `android.hardware.audio@2.0-service.rc:1` (adds group `oem_2901`, cap `SYS_NICE`, `ioprio rt 4`, writepid cpuset/stune, `oneshot`, 3 interface lines); `hw/init.qcom.rc:1110-1116` `vendor.contexthub-hal-1-0` replaces the vendor/etc stanza (adds `interface …IContexthub default` + `disabled`).
- Duplicates **without** `override` (5) — vendor/etc version is discarded, hw version wins (different user! hw = system):
  `time_daemon` (`init.time_daemon.rc:10` vs `hw/init.qcom.rc:1038`), `vendor.ims_rtp_daemon` (`ims_rtp_daemon.rc:7` radio vs `hw/init.target.rc:445` system), `vendor.imsdatadaemon` (`imsdatadaemon.rc:7` radio vs `hw/init.target.rc:368` system), `vendor.imsqmidaemon` (`imsqmidaemon.rc:6` radio vs `hw/init.target.rc:361` system), `vendor.imsrcsservice` (`imsrcsd.rc:5` radio vs `hw/init.target.rc:428` system).
- On-demand start paths seen in rc/scripts and confirmed by phone runtime:
  - `qcrild.rc` (`vendor.qcrild`, `vendor.qcrild2 -c 2`, `vendor.qcrild3 -c 3`, all `disabled`) — started by `qcom-c_main-sh` = `/vendor/bin/init.class_main.sh` (lines 92/115: modem-version dependent; `persist.radio.multisim.config=dsds` → `vendor.qcrild` + `vendor.qcrild2`; phone: qcrild & qcrild2 running, qcrild3 never started). The same script starts `vendor.dataqti` / `vendor.dataadpl` (both running on phone).
  - `nfc_hal_service` (disabled, `android.hardware.nfc@1.2-service.sec.rc`): started on `ro.boot.nfc=true` → phone running (`ro.boot.nfc=true`, `ro.boot.product.hardware.sku=nfc`).
  - disabled but running on phone: `nfc_hal_service`, `vendor.dataadpl`, `vendor.dataqti`, `vendor.imsdatadaemon`, `vendor.qcrild`, `vendor.qcrild2`, `vendor.ssgtzd`, `vendor.hvdcp_opti`, `vendor.sensors.qti`, `vendor.msm_irqbalance`, `vendor.per_proxy`.
  - `hostapd`, `wpa_supplicant`, `wigig_p2p_supplicant`, `vendor.wigig_supplicant`, `hostapd_fst`, `vendor.wigig_hostapd` are disabled, start on `interface_start` (absent from dump = not yet started).
  - oneshot scripts that ran and exited (phone `stopped`): `vendor.qti-chg-policy-sh`, `qcom-c_core-sh`, `qcom-c_main-sh`, `irsc_util`, `qcom-sh`, `vendor-sensor-sh`, `crashdata-sh`, `qcom-post-boot`, `vendor.qcom-usb-sh`, `vendor.cnss_diag`, `wt_tee_check`.
- **`/system/vendor` path dependency**: 35 stanzas exec `/system/vendor/bin/<name>` and 3 more pass `/system/vendor/etc/msm_irqbalance*.conf` (`vendor.msm_irqbalance`, `…_lb`, `…sdm630`): 38 stanzas. 16 of these services are running on the phone: cnss-daemon, dpmQmiMgr, loc_launcher, thermal-engine, vendor.cnd, vendor.dataadpl, vendor.dataqti, vendor.ims_rtp_daemon, vendor.imsdatadaemon, vendor.imsqmidaemon, vendor.imsrcsservice, vendor.ipacm, vendor.ipacm-diag, vendor.msm_irqbalance, vendor.netmgrd, vendor.port-bridge. They rely on the stock system symlink `system/vendor -> /vendor`.
- Stock system/product rc that drive vendor services (outside the vendor table): `T:system/system/etc/init/init.vsmlogger.rc` (vsmloggerd, vsmtcpdump, catch_tcplog, vendor.cnss_diag, vsmlog, catch_aplog, vsmkmsg, vsmlog_sdcard, vsmkmsg_sdcard, mdlog, mdlog_stop; props `persist.sys.vsmlogger.*`, `persist.sys.tcpdump.*`, `persist.sys.qxdm_log.*`, `persist.sys.ril_log.*`), `perfservice.rc` (`vendor.perfservice` `/system/bin/perfservice`), `wfdservice.rc` (disabled oneshot; props `vendor.wfdservice`), `audioserver.rc` (`onrestart restart vendor.audio-hal-2-0`), `init.qcom.display.rc` (`qti-display`, oneshot), `com.qualcomm.qti.sigma_miracast@1.0-service.rc` (`sigmahal`, disabled oneshot, `on sys.sigma`), `apexd.rc`, `art_apex_boot_integrity.rc`; `T:product/etc/init/dpmd.rc` (dpmd, `/system/product/bin/dpmd`; phone: running).

### 3.3 Full rc → service → binary → owner table (206 rows)

Columns: `rc` file under `T:vendor/etc/init/` (`hw/…` = `T:vendor/etc/init/hw/`); `line` = stanza start line in that file; `service` = init service name; `binary (args)`; `user` / `group` / `class`; flags `D`=disabled, `O`=oneshot; `rc interface` = `interface` declarations (the only direct HAL→service links); `run` = phone `init.svc.<service>` (`?` = not present in dump).

| rc (vendor/etc/init/) | line | service | binary (args) | user | group | class | flags | rc interface | run |
|---|---|---|---|---|---|---|---|---|---|
| android.hardware.atrace@1.0-service.rc | 9 | `vendor.atrace-hal-1-0` | `/vendor/bin/hw/android.hardware.atrace@1.0-service` | system | system | early_hal | - | android.hardware.atrace@1.0::IAtraceDevice default | running |
| android.hardware.audio@2.0-service.rc | 1 | `vendor.audio-hal-2-0` | `/vendor/bin/hw/android.hardware.audio@2.0-service` | audioserver | audio camera drmrpc inet media mediadrm net_bt net_bt_admin net_bw_acct wakelock | hal | O | android.hardware.audio@5.0::IDevicesFactory default<br>android.hardware.audio@4.0::IDevicesFactory default<br>android.hardware.audio@2.0::IDevicesFactory default | running |
| android.hardware.biometrics.fingerprint@2.1-service.rc | 1 | `vendor.fps_hal` | `/vendor/bin/hw/android.hardware.biometrics.fingerprint@2.1-service` | system | system input uhid | late_start | - | - | running |
| android.hardware.bluetooth@1.0-service-qti.rc | 1 | `vendor.bluetooth-1-0-qti` | `/vendor/bin/hw/android.hardware.bluetooth@1.0-service-qti` | bluetooth | bluetooth system wakelock oem_2901 | hal | - | - | running |
| android.hardware.camera.provider@2.4-service.rc | 1 | `vendor.camera-provider-2-4` | `/vendor/bin/hw/android.hardware.camera.provider@2.4-service` | cameraserver | audio camera input drmrpc | hal | - | android.hardware.camera.provider@2.4::ICameraProvider legacy/0 | running |
| android.hardware.cas@1.1-service.rc | 1 | `vendor.cas-hal-1-1` | `/vendor/bin/hw/android.hardware.cas@1.1-service` | media | mediadrm drmrpc | hal | - | - | running |
| android.hardware.configstore@1.1-service.rc | 1 | `vendor.configstore-hal` | `/vendor/bin/hw/android.hardware.configstore@1.1-service` | system | system | hal animation | - | - | running |
| android.hardware.contexthub@1.0-service.rc | 1 | `vendor.contexthub-hal-1-0` | `/vendor/bin/hw/android.hardware.contexthub@1.0-service` | system | system | hal | - | - | ? |
| android.hardware.drm@1.0-service.rc | 1 | `vendor.drm-hal-1-0` | `/vendor/bin/hw/android.hardware.drm@1.0-service` | media | mediadrm drmrpc | hal | - | android.hardware.drm@1.0::ICryptoFactory default<br>android.hardware.drm@1.0::IDrmFactory default | running |
| android.hardware.drm@1.1-service.wfdhdcp.rc | 6 | `wfdhdcphalservice` | `/vendor/bin/wfdhdcphalservice` | system | - | main | - | - | running |
| android.hardware.drm@1.2-service.clearkey.rc | 1 | `vendor.drm-clearkey-hal-1-2` | `/vendor/bin/hw/android.hardware.drm@1.2-service.clearkey` | media | media mediadrm | hal | - | android.hardware.drm@1.0::ICryptoFactory clearkey<br>android.hardware.drm@1.0::IDrmFactory clearkey<br>android.hardware.drm@1.1::ICryptoFactory clearkey<br>android.hardware.drm@1.1::IDrmFactory clearkey<br>android.hardware.drm@1.2::ICryptoFactory clearkey<br>android.hardware.drm@1.2::IDrmFactory clearkey | running |
| android.hardware.drm@1.2-service.widevine.rc | 5 | `vendor.move_data_sh` | `/system/bin/move_widevine_data.sh` | media | media mediadrm system | late_start | DO | - | ? |
| android.hardware.drm@1.2-service.widevine.rc | 12 | `vendor.drm-widevine-hal-1-2` | `/vendor/bin/hw/android.hardware.drm@1.2-service.widevine` | media | media mediadrm drmrpc system | hal | - | android.hardware.drm@1.0::ICryptoFactory widevine<br>android.hardware.drm@1.0::IDrmFactory widevine<br>android.hardware.drm@1.1::ICryptoFactory widevine<br>android.hardware.drm@1.1::IDrmFactory widevine<br>android.hardware.drm@1.2::ICryptoFactory widevine<br>android.hardware.drm@1.2::IDrmFactory widevine<br>android.hidl.base@1.0::IBase widevine | running |
| android.hardware.gatekeeper@1.0-service-qti.rc | 1 | `gatekeeper-1-0` | `/vendor/bin/hw/android.hardware.gatekeeper@1.0-service-qti` | system | system | early_hal | - | - | running |
| android.hardware.gnss@2.0-service-qti.rc | 1 | `gnss_service` | `/vendor/bin/hw/android.hardware.gnss@2.0-service-qti` | gps | system gps radio vendor_qti_diag | hal | - | - | running |
| android.hardware.graphics.composer@2.3-service.rc | 1 | `vendor.hwcomposer-2-3` | `/vendor/bin/hw/android.hardware.graphics.composer@2.3-service` | system | graphics drmrpc | hal animation | - | - | running |
| android.hardware.health@2.0-service.rc | 1 | `health-hal-2-0` | `/vendor/bin/hw/android.hardware.health@2.0-service` | system | system | hal | - | - | running |
| android.hardware.keymaster@4.0-service-qti.rc | 4 | `keymaster-4-0` | `/vendor/bin/hw/android.hardware.keymaster@4.0-service-qti` | system | system drmrpc | early_hal | - | - | running |
| android.hardware.light@2.0-service.rc | 1 | `vendor.light-hal-2-0` | `/vendor/bin/hw/android.hardware.light@2.0-service` | system | system | hal | - | android.hardware.light@2.0::ILight default | running |
| android.hardware.media.omx@1.0-service.rc | 1 | `vendor.media.omx` | `/vendor/bin/hw/android.hardware.media.omx@1.0-service` | mediacodec | camera drmrpc mediadrm audio | main | - | - | running |
| android.hardware.memtrack@1.0-service.rc | 1 | `vendor.memtrack-hal-1-0` | `/vendor/bin/hw/android.hardware.memtrack@1.0-service` | system | system | hal | - | - | running |
| android.hardware.neuralnetworks@1.2-service-qti.rc | 6 | `neuralnetworks_hal_service` | `/vendor/bin/hw/android.hardware.neuralnetworks@1.2-service-qti` | system | system | hal | - | - | running |
| android.hardware.nfc@1.2-service.sec.rc | 1 | `nfc_hal_service` | `/vendor/bin/hw/android.hardware.nfc@1.2-service.sec` | nfc | nfc | hal | D | - | running |
| android.hardware.power@1.0-service.rc | 1 | `vendor.power-hal-1-0` | `/vendor/bin/hw/android.hardware.power@1.0-service` | system | system | hal | - | - | running |
| android.hardware.sensors@1.0-service.rc | 1 | `vendor.sensors-hal-1-0` | `/vendor/bin/hw/android.hardware.sensors@1.0-service` | system | system wakelock uhid input | hal | - | - | running |
| android.hardware.thermal@1.0-service.rc | 1 | `vendor.thermal-hal-1-0` | `/vendor/bin/hw/android.hardware.thermal@1.0-service` | system | system | hal | - | - | running |
| android.hardware.usb@1.0-service.rc | 1 | `vendor.usb-hal-1-0` | `/vendor/bin/hw/android.hardware.usb@1.0-service` | system | system | hal | - | - | running |
| android.hardware.vibrator@1.0-service.rc | 1 | `vendor.vibrator-1-0` | `/vendor/bin/hw/android.hardware.vibrator@1.0-service` | system | system | hal | - | - | running |
| android.hardware.wifi@1.0-service.rc | 1 | `vendor.wifi_hal_legacy` | `/vendor/bin/hw/android.hardware.wifi@1.0-service` | wifi | wifi gps | hal | - | - | running |
| cnd.rc | 1 | `vendor.cnd` | `/system/vendor/bin/cnd` | system | system wifi inet radio wakelock net_admin | main | - | - | running |
| com.qualcomm.qti.wifidisplayhal@1.0-service.rc | 6 | `wifidisplayhalservice` | `/vendor/bin/wifidisplayhalservice` | system | inet input audio media uhid | main | - | - | running |
| dataadpl.rc | 8 | `vendor.dataadpl` | `/system/vendor/bin/adpl` | radio | radio oem_2901 diag usb inet | main | D | - | running |
| dataqti.rc | 14 | `vendor.dataqti` | `/system/vendor/bin/qti` | radio | radio oem_2901 diag usb inet | main | D | - | running |
| dpmQmiMgr.rc | 6 | `dpmQmiMgr` | `/system/vendor/bin/dpmQmiMgr` | system | system | main | - | - | running |
| hostapd.android.rc | 14 | `hostapd` | `/vendor/bin/hw/hostapd -dd -g /data/vendor/wifi/hostapd/global` | wifi | wifi net_raw net_admin | main | DO | android.hardware.wifi.hostapd@1.0::IHostapd default<br>android.hardware.wifi.hostapd@1.1::IHostapd default | ? |
| ims_rtp_daemon.rc | 7 | `vendor.ims_rtp_daemon` | `/vendor/bin/ims_rtp_daemon` | radio | radio vendor_qti_diag inet log | main | - | - | running |
| imsdatadaemon.rc | 7 | `vendor.imsdatadaemon` | `/vendor/bin/imsdatadaemon` | radio | radio wifi inet vendor_qti_diag log | main | D | - | running |
| imsqmidaemon.rc | 6 | `vendor.imsqmidaemon` | `/vendor/bin/imsqmidaemon` | radio | radio vendor_qti_diag log | main | - | - | running |
| imsrcsd.rc | 5 | `vendor.imsrcsservice` | `/vendor/bin/imsrcsd` | radio | radio vendor_qti_diag log inet wakelock | main | - | - | running |
| init.qdmastats.rc | 28 | `vendor.qdmastatsd` | `/system/vendor/bin/qdmastatsd` | system | readproc system net_bw_stats radio vendor_rfs_shared sdcard_rw media_rw sdcard_r | late_start | - | - | ? |
| init.qti.fm.rc | 1 | `vendor.fm` | `/vendor/bin/init.qti.fm.sh` | system | system | late_start | DO | - | ? |
| init.time_daemon.rc | 10 | `time_daemon` | `/vendor/bin/time_daemon` | system | system | main | - | - | running |
| ipacm-diag.rc | 12 | `vendor.ipacm-diag` | `/system/vendor/bin/ipacm-diag` | radio | radio diag oem_2901 | main | - | - | running |
| ipacm.rc | 28 | `vendor.ipacm` | `/system/vendor/bin/ipacm` | radio | radio inet | main | - | - | running |
| netmgrd.rc | 31 | `vendor.netmgrd` | `/system/vendor/bin/netmgrd` | - | - | main | - | - | running |
| port-bridge.rc | 16 | `vendor.port-bridge` | `/system/vendor/bin/port-bridge` | radio | radio system inet | main | O | - | running |
| qcrild.rc | 1 | `vendor.qcrild` | `/vendor/bin/hw/qcrild` | radio | radio cache inet misc audio log readproc wakelock oem_2901 | main | D | - | running |
| qcrild.rc | 8 | `vendor.qcrild2` | `/vendor/bin/hw/qcrild -c 2` | radio | radio cache inet misc audio log readproc wakelock oem_2901 | main | D | - | running |
| qcrild.rc | 15 | `vendor.qcrild3` | `/vendor/bin/hw/qcrild -c 3` | radio | radio cache inet misc audio log readproc wakelock oem_2901 | main | D | - | ? |
| qdcmss.rc | 1 | `qdcmss` | `/vendor/bin/qdcmss` | system | system graphics | late_start | D | - | ? |
| qseecomd.rc | 8 | `vendor.qseecomd` | `/vendor/bin/qseecomd` | root | root | core | - | - | running |
| ssgtzd.rc | 10 | `vendor.ssgtzd` | `/vendor/bin/ssgtzd` | system | system | late_start | D | - | running |
| tloc_daemon.rc | 12 | `vendor.tlocd` | `/vendor/bin/tloc_daemon` | system | drmrpc gps net_raw | late_start | - | - | running |
| vendor.display.color@1.0-service.rc | 1 | `display-color-hal-1-0` | `/vendor/bin/hw/vendor.display.color@1.0-service` | system | system | hal | - | - | running |
| vendor.qti.esepowermanager@1.0-service.rc | 1 | `qti_esepowermanager_service` | `/vendor/bin/hw/vendor.qti.esepowermanager@1.0-service` | system | nfc system | hal | - | - | running |
| vendor.qti.hardware.alarm@1.0-service.rc | 5 | `alarm-hal-1-0` | `/vendor/bin/hw/vendor.qti.hardware.alarm@1.0-service` | system | system | hal | DO | vendor.qti.hardware.alarm@1.0::IAlarm default | ? |
| vendor.qti.hardware.capabilityconfigstore@1.0-service.rc | 5 | `vendor.capabilityconfigstore` | `/vendor/bin/hw/vendor.qti.hardware.capabilityconfigstore@1.0-service` | system | system | hal | - | - | running |
| vendor.qti.hardware.charger_monitor@1.0-service.rc | 8 | `vendor.hvdcp_opti` | `/vendor/bin/hvdcp_opti` | system | system wakelock | main | D | - | running |
| vendor.qti.hardware.charger_monitor@1.0-service.rc | 15 | `vendor.qti-chg-policy-sh` | `/vendor/bin/init.qti.chg_policy.sh` | root | - | core | DO | - | stopped |
| vendor.qti.hardware.cryptfshw@1.0-service-qti.rc | 1 | `cryptfshw-1-0` | `/vendor/bin/hw/vendor.qti.hardware.cryptfshw@1.0-service-qti` | system | system | early_hal | - | - | running |
| vendor.qti.hardware.display.allocator-service.rc | 1 | `vendor.qti.hardware.display.allocator` | `/vendor/bin/hw/vendor.qti.hardware.display.allocator-service` | system | graphics drmrpc | hal animation | - | - | running |
| vendor.qti.hardware.factory@1.0-service.rc | 5 | `vendor-factory-hal-1-0` | `/vendor/bin/hw/vendor.qti.hardware.factory@1.0-service` | system | system | hal | DO | vendor.qti.hardware.factory@1.1::IFactory default | ? |
| vendor.qti.hardware.fstman@1.0-service.rc | 29 | `fstman` | `/vendor/bin/fstman -B -ddd -c /data/vendor/wifi/fstman.ini -a 1` | wifi | wifi | main | DO | - | ? |
| vendor.qti.hardware.fstman@1.0-service.rc | 38 | `fstman_wlan0` | `/vendor/bin/fstman -B -ddd -c /data/vendor/wifi/fstman.ini -a 0 @android:vendor_wpa_wlan0` | wifi | wifi | main | DO | vendor.qti.hardware.fstman@1.0::IFstManager default | ? |
| vendor.qti.hardware.iop@2.0-service.rc | 11 | `iop-hal-2-0` | `/vendor/bin/hw/vendor.qti.hardware.iop@2.0-service` | root | root readproc | hal | - | - | running |
| vendor.qti.hardware.perf@2.0-service.rc | 1 | `perf-hal-2-0` | `/vendor/bin/hw/vendor.qti.hardware.perf@2.0-service` | root | root readproc oem_2907 | hal | - | - | running |
| vendor.qti.hardware.qdutils_disp@1.0-service-qti.rc | 1 | `qdutils_disp-1-0` | `/vendor/bin/hw/vendor.qti.hardware.qdutils_disp@1.0-service-qti` | system | system drmrpc | hal | - | - | running |
| vendor.qti.hardware.qseecom@1.0-service.rc | 11 | `qseecom-service` | `/vendor/bin/hw/vendor.qti.hardware.qseecom@1.0-service` | system | system drmrpc | hal | - | - | running |
| vendor.qti.hardware.qteeconnector@1.0-service.rc | 1 | `qteeconnector-hal-1-0` | `/vendor/bin/hw/vendor.qti.hardware.qteeconnector@1.0-service` | system | system | hal | - | - | running |
| vendor.qti.hardware.scve.objecttracker@1.0-service.rc | 1 | `objectTracker` | `/vendor/bin/hw/vendor.qti.hardware.scve.objecttracker@1.0-service` | system | camera system | hal | - | - | running |
| vendor.qti.hardware.scve.panorama@1.0-service.rc | 1 | `panorama` | `/vendor/bin/hw/vendor.qti.hardware.scve.panorama@1.0-service` | system | camera system | hal | - | - | running |
| vendor.qti.hardware.sensorscalibrate@1.0-service.rc | 5 | `sensorscal-hal-1-0` | `/vendor/bin/hw/vendor.qti.hardware.sensorscalibrate@1.0-service` | system | system | hal | - | - | running |
| vendor.qti.hardware.servicetracker@1.1-service.rc | 1 | `vendor.servicetracker-1-1` | `/vendor/bin/hw/vendor.qti.hardware.servicetracker@1.1-service` | system | system | hal | - | - | running |
| vendor.qti.hardware.soter@1.0-service.rc | 5 | `soter-1-0` | `/vendor/bin/hw/vendor.qti.hardware.soter@1.0-service` | system | system drmrpc | hal | - | - | running |
| vendor.qti.hardware.tui_comm@1.0-service-qti.rc | 1 | `tui_comm-1-0` | `/vendor/bin/hw/vendor.qti.hardware.tui_comm@1.0-service-qti` | system | system drmrpc | hal | - | - | running |
| vendor.qti.hardware.wifi.wifilearner@1.0-service.rc | 7 | `vendor.wifilearner` | `/system/vendor/bin/wifilearner` | wifi | wifi | main | DO | vendor.qti.hardware.wifi.wifilearner@1.0::IWifiStats wifiStats | ? |
| vendor.qti.hardware.wigig.supptunnel@1.0-service.rc | 7 | `wigighalsvc` | `/vendor/bin/wigighalsvc` | wifi | wifi | hal | D | vendor.qti.hardware.wigig.supptunnel@1.0::ISuppTunnelProvider default | ? |
| vendor.qti.hardware.wigig.supptunnel@1.0-service.rc | 15 | `wigig_p2p_supplicant` | `/vendor/bin/hw/wpa_supplicant -O/data/vendor/wifi/wigig_sockets -dd -g@android:wigig/wpa_wigig0 -Swigigp2p` | - | - | main | DO | android.hardware.wifi.supplicant@1.0::ISupplicant wigigp2p<br>android.hardware.wifi.supplicant@1.1::ISupplicant wigigp2p | ? |
| vendor.qti.power.pasrmanager@1.0-service.rc | 1 | `pasr-hal-1-0` | `/vendor/bin/hw/vendor.qti.power.pasrmanager@1.0-service` | system | system | hal | - | - | running |
| vendor.qti.rmt_storage.rc | 7 | `vendor.rmt_storage` | `/vendor/bin/rmt_storage` | root | - | core | - | - | running |
| vendor.qti.tftp.rc | 7 | `vendor.tftp_server` | `/vendor/bin/tftp_server` | root | - | core | - | - | running |
| vendor.vin.vTzService@1.0-service.rc | 1 | `vTzService` | `/vendor/bin/hw/vendor.vin.vTzService@1.0-service` | system | system readproc | hal | - | - | running |
| vndservicemanager.rc | 1 | `vndservicemanager` | `/vendor/bin/vndservicemanager /dev/vndbinder` | system | system readproc | core | - | - | running |
| wfdvndservice.rc | 7 | `wfdvndservice` | `/vendor/bin/wfdvndservice` | system | inet | main | - | - | running |
| hw/init.qcom.factory.rc | 30 | `fastmmi` | `/system/bin/mmi` | root | root | - | D | - | ? |
| hw/init.qcom.factory.rc | 35 | `vendor.mmid` | `/vendor/bin/mmid` | root | root | - | D | - | ? |
| hw/init.qcom.factory.rc | 40 | `mmi_diag` | `/system/bin/mmi_diag` | root | root oem_2901 | main | D | - | ? |
| hw/init.qcom.factory.rc | 138 | `vendor.audio_tc53` | `/vendor/bin/mm-audio-ftm -tc 53` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 145 | `vendor.audio_tc51` | `/vendor/bin/mm-audio-ftm -tc 51` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 151 | `vendor.audio_tc56` | `/vendor/bin/mm-audio-ftm -tc 56` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 157 | `vendor.audio_tc222` | `/vendor/bin/mm-audio-ftm -tc 222` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 163 | `vendor.audio_tc228` | `/vendor/bin/mm-audio-ftm -tc 228` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 169 | `vendor.audio_tc229` | `/vendor/bin/mm-audio-ftm -tc 229` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 175 | `vendor.audio_tc230` | `/vendor/bin/mm-audio-ftm -tc 230` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 181 | `vendor.audio_tc225` | `/vendor/bin/mm-audio-ftm -tc 225` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 187 | `vendor.audio_tc246` | `/vendor/bin/mm-audio-ftm -tc 246` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 193 | `vendor.audio_tc247` | `/vendor/bin/mm-audio-ftm -tc 247` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 199 | `vendor.audio_tc250` | `/vendor/bin/mm-audio-ftm -tc 250` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 205 | `vendor.audio_tc251` | `/vendor/bin/mm-audio-ftm -tc 251` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 211 | `vendor.audio_tc252` | `/vendor/bin/mm-audio-ftm -tc 252` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 217 | `vendor.audio_tc253` | `/vendor/bin/mm-audio-ftm -tc 253` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 223 | `vendor.audio_tc11` | `/vendor/bin/mm-audio-ftm -tc 11 -file /data/vendor/audio/ftm_headset_mic_record.wav` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 229 | `vendor.audio_tc101` | `/vendor/bin/mm-audio-ftm -tc 101 -file /data/vendor/audio/ftm_mic1_record.wav` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 235 | `vendor.audio_tc102` | `/vendor/bin/mm-audio-ftm -tc 102 -file /data/vendor/audio/ftm_mic2_record.wav` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 241 | `vendor.audio_tc103` | `/vendor/bin/mm-audio-ftm -tc 103 -file /data/vendor/audio/ftm_mic3_record.wav` | audio | audio | - | DO | - | ? |
| hw/init.qcom.factory.rc | 247 | `vendor.audio_tc104` | `/vendor/bin/mm-audio-ftm -tc 104 -file /data/vendor/audio/ftm_mic4_record.wav` | audio | audio | - | DO | - | ? |
| hw/init.qcom.rc | 434 | `nqnfcinfo` | `/system/vendor/bin/nqnfcinfo` | system | nfc | late_start | O | - | ? |
| hw/init.qcom.rc | 440 | `iop` | `/system/vendor/bin/iop` | root | root | main | D | - | ? |
| hw/init.qcom.rc | 447 | `qcomsysd` | `/system/vendor/bin/qcom-system-daemon` | root | root diag oem_2901 | main | D | - | ? |
| hw/init.qcom.rc | 459 | `vendor.ssr_setup` | `/system/vendor/bin/ssr_setup` | - | - | - | DO | - | ? |
| hw/init.qcom.rc | 463 | `vendor.ss_ramdump` | `/system/vendor/bin/subsystem_ramdump` | system | system | main | D | - | ? |
| hw/init.qcom.rc | 552 | `qcom-c_core-sh` | `/vendor/bin/init.qcom.class_core.sh` | root | - | core | O | - | stopped |
| hw/init.qcom.rc | 557 | `qcom-c_main-sh` | `/vendor/bin/init.class_main.sh` | root | root system | main | O | - | stopped |
| hw/init.qcom.rc | 570 | `vendor.qrtr-ns` | `/vendor/bin/qrtr-ns -f` | vendor_qrtr | vendor_qrtr | core | - | - | running |
| hw/init.qcom.rc | 576 | `irsc_util` | `/vendor/bin/irsc_util "/vendor/etc/sec_config"` | root | - | core | O | - | stopped |
| hw/init.qcom.rc | 581 | `vendor.bt-dun` | `/system/bin/dun-server /dev/smd7 /dev/rfcomm0` | bluetooth | bluetooth net_bt_admin inet | late_start | DO | - | ? |
| hw/init.qcom.rc | 588 | `vendor.bt_logger` | `/system/bin/bt_logger` | bluetooth | bluetooth net_bt_admin sdcard_rw sdcard_r media_rw | late_start | DO | - | ? |
| hw/init.qcom.rc | 595 | `ftmd` | `/system/bin/logwrapper /system/bin/ftmdaemon` | root | bluetooth net_bt_admin misc diag net_bt | late_start | DO | - | ? |
| hw/init.qcom.rc | 602 | `qmiproxy` | `/system/bin/qmiproxy` | radio | radio diag | main | D | - | ? |
| hw/init.qcom.rc | 608 | `vendor.sensors` | `/vendor/bin/sscrpcd sensorspd` | system | system wakelock | early_hal | - | - | ? |
| hw/init.qcom.rc | 614 | `vendor.sensors.qti` | `/vendor/bin/sensors.qti` | system | system | core | D | - | running |
| hw/init.qcom.rc | 628 | `wpa_supplicant` | `/vendor/bin/hw/wpa_supplicant -O/data/vendor/wifi/wpa/sockets -puse_p2p_group_interface=1 -dd -g@android:vendor_wpa_wlan0` | - | - | main | DO | android.hardware.wifi.supplicant@1.0::ISupplicant default<br>android.hardware.wifi.supplicant@1.1::ISupplicant default | ? |
| hw/init.qcom.rc | 642 | `vendor.wigig_supplicant` | `/vendor/bin/hw/wpa_supplicant -iwigig0 -Dnl80211 -c/data/vendor/wifi/wigig_supplicant.conf -m/data/vendor/wifi/wigig_p2p_supplicant.conf -O/data/vendor/wifi/wigig_sockets -dd -e/data/vendor/wifi/wigig_entropy.bin -g@android:wigig/wpa_wigig0 -S wigigsvc` | - | - | main | DO | - | ? |
| hw/init.qcom.rc | 658 | `vendor.move_wifi_data` | `/system/bin/move_wifi_data.sh` | wifi | wifi | main | DO | - | ? |
| hw/init.qcom.rc | 665 | `wigignpt` | `/vendor/bin/wigignpt` | system | wifi | hal | D | vendor.qti.hardware.wigig.netperftuner@1.0::INetPerfTuner default | ? |
| hw/init.qcom.rc | 677 | `vendor.sensingdaemon` | `/vendor/bin/sensingdaemon` | system | wifi | hal | D | - | ? |
| hw/init.qcom.rc | 684 | `dhcpcd_wlan0` | `/system/bin/dhcpcd -ABKLG` | - | - | late_start | DO | - | ? |
| hw/init.qcom.rc | 689 | `dhcpcd_bond0` | `/system/bin/dhcpcd -ABKLG` | - | - | late_start | DO | - | ? |
| hw/init.qcom.rc | 694 | `dhcpcd_p2p` | `/system/bin/dhcpcd -ABKLG` | - | - | late_start | DO | - | ? |
| hw/init.qcom.rc | 699 | `dhcpcd_wigig0` | `/system/bin/dhcpcd -ABKLG` | - | - | late_start | DO | - | ? |
| hw/init.qcom.rc | 704 | `iprenew_wlan0` | `/system/bin/dhcpcd -n` | - | - | late_start | DO | - | ? |
| hw/init.qcom.rc | 709 | `iprenew_bond0` | `/system/bin/dhcpcd -n` | - | - | late_start | DO | - | ? |
| hw/init.qcom.rc | 714 | `iprenew_p2p` | `/system/bin/dhcpcd -n` | - | - | late_start | DO | - | ? |
| hw/init.qcom.rc | 719 | `iprenew_wigig0` | `/system/bin/dhcpcd -n` | - | - | late_start | DO | - | ? |
| hw/init.qcom.rc | 724 | `ptt_socket_app` | `/system/vendor/bin/ptt_socket_app -d` | wifi | wifi system inet net_admin | main | O | - | ? |
| hw/init.qcom.rc | 731 | `ptt_ffbm` | `/system/vendor/bin/ptt_socket_app -f -d` | root | root | - | DO | - | ? |
| hw/init.qcom.rc | 737 | `wifi_ftmd` | `/system/vendor/bin/wifi_ftmd` | system | system inet net_admin | - | DO | - | ? |
| hw/init.qcom.rc | 747 | `cnss-daemon` | `/system/vendor/bin/cnss-daemon -n -l` | system | system inet net_admin wifi | late_start | - | - | running |
| hw/init.qcom.rc | 757 | `dhcpcd_bt-pan` | `/system/bin/dhcpcd -BKLG` | - | - | late_start | DO | - | ? |
| hw/init.qcom.rc | 762 | `iprenew_bt-pan` | `/system/bin/dhcpcd -n` | - | - | late_start | DO | - | ? |
| hw/init.qcom.rc | 767 | `ssgqmigd` | `/vendor/bin/ssgqmigd` | radio | radio gps system | late_start | - | - | running |
| hw/init.qcom.rc | 773 | `mlid` | `/vendor/bin/mlid` | gps | gps | late_start | - | - | running |
| hw/init.qcom.rc | 779 | `loc_launcher` | `/system/vendor/bin/loc_launcher` | gps | gps | late_start | - | - | running |
| hw/init.qcom.rc | 784 | `drmdiag` | `/system/vendor/bin/drmdiagapp` | root | - | late_start | DO | - | ? |
| hw/init.qcom.rc | 796 | `qcom-sh` | `/vendor/bin/init.qcom.sh` | root | root system radio | late_start | O | - | stopped |
| hw/init.qcom.rc | 802 | `vendor-sensor-sh` | `/vendor/bin/init.qcom.sensors.sh` | root | - | core | O | - | stopped |
| hw/init.qcom.rc | 807 | `crashdata-sh` | `/vendor/bin/init.qcom.crashdata.sh` | root | - | late_start | O | - | stopped |
| hw/init.qcom.rc | 812 | `qcom-post-boot` | `/vendor/bin/init.qcom.post_boot.sh` | root | root system wakelock graphics | late_start | DO | - | stopped |
| hw/init.qcom.rc | 819 | `wifi-sdio-on` | `/vendor/bin/init.qcom.sdio.sh` | - | wifi inet | late_start | DO | - | ? |
| hw/init.qcom.rc | 825 | `wifi-crda` | `/vendor/bin/init.crda.sh` | root | - | late_start | DO | - | ? |
| hw/init.qcom.rc | 837 | `qvop-daemon` | `/vendor/bin/qvop-daemon` | system | system drmrpc | late_start | - | - | ? |
| hw/init.qcom.rc | 842 | `vendor.atfwd` | `/vendor/bin/ATFWD-daemon` | system | system radio | late_start | - | - | running |
| hw/init.qcom.rc | 847 | `hostapd_fst` | `/vendor/bin/hw/hostapd -dd -g /data/vendor/wifi/hostapd/global` | wifi | wifi | main | DO | - | ? |
| hw/init.qcom.rc | 855 | `vendor.wigig_hostapd` | `/vendor/bin/hw/hostapd -dd -j wigighostapd /data/vendor/wifi/hostapd/wigig_hostapd.conf` | wifi | wifi inet keystore | late_start | DO | - | ? |
| hw/init.qcom.rc | 863 | `ims_regmanager` | `/system/vendor/bin/exe-ims-regmanagerprocessnative` | - | net_bt_admin inet radio wifi | late_start | D | - | ? |
| hw/init.qcom.rc | 875 | `battery_monitor` | `/system/bin/battery_monitor` | system | system | - | D | - | ? |
| hw/init.qcom.rc | 880 | `vendor.ril-daemon2` | `/vendor/bin/hw/rild -c 2` | radio | radio cache inet misc audio sdcard_r sdcard_rw diag oem_2901 log | main | D | - | ? |
| hw/init.qcom.rc | 887 | `vendor.ril-daemon3` | `/vendor/bin/hw/rild -c 3` | radio | radio cache inet misc audio sdcard_r sdcard_rw diag oem_2901 log | main | D | - | ? |
| hw/init.qcom.rc | 894 | `profiler_daemon` | `/system/bin/profiler_daemon` | root | root | late_start | D | - | ? |
| hw/init.qcom.rc | 900 | `charger` | `/system/bin/charger` | system | system graphics input | charger | - | - | ? |
| hw/init.qcom.rc | 907 | `vendor.ssr_diag` | `/system/vendor/bin/ssr_diag` | system | system | late_start | D | - | ? |
| hw/init.qcom.rc | 913 | `hvdcp` | `/system/bin/hvdcp` | root | - | core | D | - | ? |
| hw/init.qcom.rc | 924 | `charger_monitor` | `/system/bin/charger_monitor` | root | root | - | D | - | ? |
| hw/init.qcom.rc | 929 | `qbcharger` | `/charger -m 1` | - | - | - | DO | - | ? |
| hw/init.qcom.rc | 939 | `diag_mdlog_start` | `/system/vendor/bin/diag_mdlog` | shell | system oem_2901 sdcard_rw sdcard_r media_rw | late_start | DO | - | ? |
| hw/init.qcom.rc | 946 | `diag_mdlog_stop` | `/system/vendor/bin/diag_mdlog -k` | shell | system oem_2901 sdcard_rw sdcard_r media_rw | late_start | DO | - | ? |
| hw/init.qcom.rc | 953 | `qlogd` | `/system/xbin/qlogd` | - | - | main | D | - | ? |
| hw/init.qcom.rc | 962 | `vm_bms` | `/vendor/bin/vm_bms` | root | root | - | D | - | ? |
| hw/init.qcom.rc | 967 | `vendor.msm_irqbalance` | `/vendor/bin/msm_irqbalance -f /system/vendor/etc/msm_irqbalance.conf` | root | root | core | D | - | running |
| hw/init.qcom.rc | 973 | `vendor.msm_irqbal_lb` | `/vendor/bin/msm_irqbalance -f /system/vendor/etc/msm_irqbalance_little_big.conf` | root | root | core | D | - | ? |
| hw/init.qcom.rc | 979 | `vendor.msm_irqbl_sdm630` | `/vendor/bin/msm_irqbalance -f /system/vendor/etc/msm_irqbalance_sdm630.conf` | root | root | core | D | - | ? |
| hw/init.qcom.rc | 986 | `vendor.LKCore-dbg` | `/vendor/bin/LKCore` | root | root system log diag net_raw | late_start | DO | - | ? |
| hw/init.qcom.rc | 994 | `vendor.LKCore-rel` | `/vendor/bin/LKCore` | system | system log diag | late_start | DO | - | ? |
| hw/init.qcom.rc | 1001 | `qseeproxydaemon` | `/system/vendor/bin/qseeproxydaemon` | system | system | late_start | - | - | ? |
| hw/init.qcom.rc | 1006 | `esepmdaemon` | `/system/vendor/bin/esepmdaemon` | system | nfc | core | - | - | ? |
| hw/init.qcom.rc | 1017 | `poweroffhandler` | `/system/vendor/bin/poweroffhandler` | media | graphics audio | core | DO | - | ? |
| hw/init.qcom.rc | 1028 | `logdumpd` | `/system/bin/logcat -b all -v threadtime -D -w /dev/block/bootdevice/by-name/logdump` | - | - | core | D | - | ? |
| hw/init.qcom.rc | 1038 | `time_daemon` | `/vendor/bin/time_daemon` | system | system | main | - | - | running |
| hw/init.qcom.rc | 1051 | `seemp_healthd` | `/vendor/bin/seemp_healthd` | system | system | late_start | - | - | ? |
| hw/init.qcom.rc | 1056 | `vendor.power_off_alarm` | `/vendor/bin/power_off_alarm` | - | system | core | DO | - | ? |
| hw/init.qcom.rc | 1062 | `vendor.move_time_data` | `/system/bin/move_time_data.sh` | system | system | main | DO | - | ? |
| hw/init.qcom.rc | 1069 | `chre` | `/vendor/bin/chre` | system | system | late_start | - | - | ? |
| hw/init.qcom.rc | 1079 | `bugreport` | `/system/bin/dumpstate -d -p -B -z -o /data/user_de/0/com.android.shell/files/bugreports/bugreport` | - | - | main | DO | - | ? |
| hw/init.qcom.rc | 1093 | `vendor.audio-hal-2-0` | `/vendor/bin/hw/android.hardware.audio@2.0-service` | audioserver | audio camera drmrpc inet media mediadrm net_bt net_bt_admin net_bw_acct oem_2901 wakelock | hal | O | android.hardware.audio@5.0::IDevicesFactory default<br>android.hardware.audio@4.0::IDevicesFactory default<br>android.hardware.audio@2.0::IDevicesFactory default | running |
| hw/init.qcom.rc | 1110 | `vendor.contexthub-hal-1-0` | `/vendor/bin/hw/android.hardware.contexthub@1.0-service` | system | system | hal | D | android.hardware.contexthub@1.0::IContexthub default | ? |
| hw/init.qcom.usb.rc | 119 | `vendor.qcom-usb-sh` | `/vendor/bin/init.qcom.usb.sh` | root | - | core | DO | - | stopped |
| hw/init.target.rc | 81 | `sec_nvm` | `/vendor/bin/sec_nvm` | system | system | core | - | - | ? |
| hw/init.target.rc | 187 | `vendor.pd_mapper` | `/vendor/bin/pd-mapper` | system | system | core | - | - | running |
| hw/init.target.rc | 193 | `vendor.per_mgr` | `/vendor/bin/pm-service` | system | system | core | - | - | running |
| hw/init.target.rc | 199 | `vendor.per_proxy` | `/vendor/bin/pm-proxy` | system | system | core | D | - | running |
| hw/init.target.rc | 237 | `spdaemon` | `/vendor/bin/spdaemon` | system | system | core | - | - | ? |
| hw/init.target.rc | 251 | `thermal-engine` | `/system/vendor/bin/thermal-engine` | root | root | main | - | - | running |
| hw/init.target.rc | 273 | `adsprpcd_root` | `/vendor/bin/adsprpcd` | media | media | main | - | - | running |
| hw/init.target.rc | 278 | `adsprpcd` | `/vendor/bin/adsprpcd audiopd` | media | media | main | - | - | running |
| hw/init.target.rc | 283 | `adsprpcd_sensorspd` | `/vendor/bin/adsprpcd sensorspd` | system | system | main | - | - | running |
| hw/init.target.rc | 288 | `cdsprpcd` | `/vendor/bin/cdsprpcd` | system | system | main | - | - | running |
| hw/init.target.rc | 361 | `vendor.imsqmidaemon` | `/system/vendor/bin/imsqmidaemon` | system | radio log diag | main | - | - | running |
| hw/init.target.rc | 368 | `vendor.imsdatadaemon` | `/system/vendor/bin/imsdatadaemon` | system | system wifi radio inet log diag | main | D | - | running |
| hw/init.target.rc | 428 | `vendor.imsrcsservice` | `/system/vendor/bin/imsrcsd` | system | radio diag inet log wakelock | main | - | - | running |
| hw/init.target.rc | 439 | `vendor.cnss_diag` | `/system/vendor/bin/cnss_diag -q -f -t HELIUM` | system | system wifi inet sdcard_rw media_rw diag | main | O | - | stopped |
| hw/init.target.rc | 445 | `vendor.ims_rtp_daemon` | `/system/vendor/bin/ims_rtp_daemon` | system | radio diag inet log | main | - | - | running |
| hw/init.target.rc | 453 | `ppd` | `/vendor/bin/mm-pp-dpps` | system | system graphics | late_start | D | - | ? |
| hw/init.target.rc | 487 | `qfp-daemon` | `/vendor/bin/qfp-daemon` | system | system drmrpc diag input | late_start | - | - | ? |
| hw/init.target.rc | 492 | `energy-awareness` | `/system/vendor/bin/energy-awareness` | system | system | main | O | - | ? |
| hw/init.target.rc | 498 | `smcinvoked` | `/system/bin/smcinvoked` | system | system | main | - | - | ? |
| hw/init.target.rc | 507 | `wt_tee_check` | `/vendor/bin/wt_tee_check --tee_set` | root | root | core | DO | - | stopped |

---

## 4. Stock APEX, VNDK snapshot, sphal / vndk-sp

### 4.1 APEX

`system/apex/` contains 7 APEX packages (`E:/wsl/stock/ls_system.txt`):

| file | bytes |
|---|---|
| com.android.apex.cts.shim.apex | 314,644 |
| com.android.conscrypt.apex | 5,454,455 |
| com.android.resolv.apex | 1,819,051 |
| com.android.runtime.release.apex | 101,654,022 |
| com.google.android.media.apex | 5,665,103 |
| com.google.android.media.swcodec.apex | 22,249,799 |
| com.google.android.tzdata.apex | 953,619 |

- apexd present: `system/bin/apexd` (456,080), `system/etc/init/apexd.rc`, `system/bin/art_apex_boot_integrity` + rc, `system/lib64/apex_aidl_interface-cpp.so`. Phone: `init.svc.apexd=running`, `apexd-bootstrap=stopped`, `apexd.status=ready`, `ro.apex.updatable=true`.
- No APEX in vendor / product / csc (`grep -c apex` = 0 in those listings).
- **No `apex-info-list.xml` / `apex_manifest.json` is visible in any image listing** (apex-info is written at runtime to `/data/apex/apex-info-list.xml`; absent from images is expected).

### 4.2 VNDK snapshot

| Location | Content |
|---|---|
| `system/lib64/vndk-29/` | 216 libs |
| `system/lib/vndk-29/` | 216 libs |
| `system/lib64/vndk-sp-29/` | 36 libs |
| `system/lib/vndk-sp-29/` | 36 libs |
| `vendor/lib/vndk/` | only 2 files: `libstagefright_foundation.so` (140,148), `libstagefright_omx.so` (212,832) |
| `vendor/lib64/vndk*`, `vendor/lib*/vndk-sp*` | **absent** (0 hits in `ls_vendor.txt`) |
| `T:system/system/etc/llndk.libraries.29.txt`, `vndksp.libraries.29.txt` | LLNDK and VNDK-SP allow-lists shipped system-side |

- The vendor partition ships **no VNDK-29 snapshot**; it relies on the system's `/system/lib(64)/vndk-29` and `vndk-sp-29` (all vendor blobs are VNDK-29-built against them).
- Vendor HAL shared objects live in `vendor/lib64/hw/` (`android.hardware.audio@2/4/5-impl`, `audio.effect@2/4/5-impl`, `bluetooth@1.0-impl-qti`, `camera.provider@2.4-impl`, `composer@2.3-impl` + `hwcomposer.trinket`, `gralloc.trinket`, `sound_trigger.primary.trinket`, `vendor.qti.gnss@3.0-impl`, `vendor.fpsensor.hardware.fpsensorhidlsvc@2.0`, etc.) and in `vendor/lib64/`.

### 4.3 Linker namespaces (`T:system/system/etc/ld.config.29.txt`)

- `additional.namespaces = runtime,conscrypt,media,resolv,sphal,vndk,rs`; system-side `[system]` default namespace, then `[vendor]` section for vendor processes.
- sphal (`namespace.sphal`): `search = /odm/${LIB} : /vendor/${LIB} : /vendor/${LIB}/hw`; `permitted = /odm/${LIB} : /vendor/${LIB} : /system/vendor/${LIB}`; links `rs,default,vndk`.
- vendor `[vendor]` → `namespace.vndk`: `search = /odm/${LIB}/vndk : /odm/${LIB}/vndk-sp : /vendor/${LIB}/vndk : /vendor/${LIB}/vndk-sp : /system/${LIB}/vndk-sp-29 : /system/${LIB}/vndk-29`; links `system,default,runtime`.
- System-side `namespace.vndk` (for platform processes): `search = /odm/${LIB}/vndk-sp : /vendor/${LIB}/vndk-sp : /system/${LIB}/vndk-sp-29`; `namespace.rs` searches `/system/${LIB}/vndk-sp-29`.
- `dir.vendor = /odm/bin/, /vendor/bin/, …`; the config is selected via `ro.vndk.version=29` (files named `ld.config.29.txt`). `/system/vendor` appears in permitted paths (`namespace.sphal.permitted.paths`, default permitted paths) — again depending on the symlink.

---

## 5. Porting implications checklist for the crDroid 16 (Android 16 / LOS 23.2) device tree

Marked **[confirm in R3-03/crDroid 16 tree]** where the Android 16 behaviour is not measured here. All stock values below are verified in the files cited above.

### 5.1 Board identity, partitions, dynamic super

- [ ] `TARGET_BOARD_PLATFORM := trinket` (SM6125), `TARGET_ARCH arm64`, `TARGET_2ND_ARCH arm`, `TARGET_2ND_ARCH_VAR_PREFIX TARGET_2ND_`, `TARGET_USES_64_BIT_BINDER` per LOS 23 conventions; `TARGET_KERNEL_ARCH arm64` (kernel 4.14.117, R3-02).
- [ ] Identity props: `PRODUCT_DEVICE := juniper`, `PRODUCT_NAME := juniper` (+ `TARGET_PRODUCT`), `PRODUCT_MODEL := Joy 4`, `PRODUCT_BRAND/MANUFACTURER := vsmart`, `PRODUCT_SHIPPING_API_LEVEL := 29` (`first_api_level=29`), `TARGET_SHIPPING_API_LEVEL`.
- [ ] CSC variant cannot be inherited (crDroid has no `/csc` and no `property_source_order=csc,…`): set `ro.product.name`, `ro.build.flavor`, `ro.product.locale`, `ro.com.google.clientidbase=android-vsmart`, carrier props, timezone directly in device.mk (`PRODUCT_PROPERTY_OVERRIDES` / `PRODUCT_SYSTEM_PROPERTIES`), or keep shipping the stock `/csc` partition and its `ro.product.property_source_order`.
- [ ] DSDS telephony props: `persist.radio.multisim.config=dsds`, `ro.telephony.default_network=9,9`, `rild.libpath=/vendor/lib64/libril-qc-hal-qmi.so` (system-side, set from device tree); vendor/default.prop already has dsds.
- [ ] 32-bit zygote: `ro.zygote=zygote64_32` (vendor/default.prop sets it; the ROM must build `zygote64_32` + 32-bit libs because vendor/lib (32-bit) blobs exist).
- [ ] Density/panel: `ro.sf.lcd_density=480` (panel 1080x2340; see `device_tree_extracted/SUMMARY.md`).
- [ ] Dynamic partitions: `PRODUCT_USE_DYNAMIC_PARTITIONS := true`; `BOARD_SUPER_PARTITION_SIZE := 4831838208`; `BOARD_SUPER_PARTITION_GROUPS := qti_dynamic_partitions`; `BOARD_QTI_DYNAMIC_PARTITIONS_SIZE := 4827643904`; per-partition sizes ≥ stock: `BOARD_SYSTEMIMAGE_PARTITION_SIZE := 1836347392`, `BOARD_PRODUCTIMAGE_PARTITION_SIZE := 945614848`, `BOARD_VENDORIMAGE_PARTITION_SIZE := 620224512`, `BOARD_CSCIMAGE_PARTITION_SIZE := 367349760` (or drop csc and shrink). Layout: first_logical_sector 2048, alignment 524288, alignment_offset 425984, logical_block_size 4096, metadata_max_size 65536, metadata_slot_count 2, LP metadata 10.0 (v10). Sum of logical = 3769536512, free ≈ 1058107392 B (~1.0 GiB).
- [ ] A-only: no `AB_OTA_UPDATER`, no `_a/_b` slots (LP `metadata_slot_count=2` is metadata copies only).
- [ ] Physical partitions (sectors × 512, from `device_tree_extracted/partitions/by_name_sizes.txt`):

| partition | dev | bytes (MiB) | notes |
|---|---|---|---|
| boot / bootbak | sde19 / sde38 | 67108864 (64) | `BOARD_BOOTIMAGE_PARTITION_SIZE` |
| recovery | sda11 | 100663296 (96) | separate partition → `TARGET_NO_RECOVERY=false`, `BOARD_RECOVERYIMAGE_PARTITION_SIZE 100663296` |
| dtbo / dtbobak | sde16 / sde35 | 25165824 (24) | `BOARD_DTBOIMG_PARTITION_SIZE`; dtb_idx 7, dtbo_idx 0 |
| vbmeta / vbmeta_system (+bak) | sde15 / sda13 (sda15) | 65536 (0.06) each | vbmeta (boot/vendor/dtbo), vbmeta_system (system/product) |
| super | sda14 | 4831838208 (4608) | logical: system, product, vendor, csc |
| metadata | sda16 | 16777216 (16) | `BOARD_USES_METADATA_PARTITION := true`, first_stage_mount, wrappedkey |
| misc | sda3 | 1048576 (1) | |
| cache | sda12 | 536870912 (512) | ext4; fstab also has `/cache_wt` |
| persist | sda2 | 33554432 (32) | `/mnt/vendor/persist` |
| userdata | sda17 | 57181810688 (54532) | f2fs, fileencryption=ice, wrappedkey, reservedsize=128M, quota, checkpoint=fs |
| modem | sde4 | 209715200 (200) | `/vendor/firmware_mnt` |
| oem / oeminfo / frp | sda6 / sda10 / sda5 | 67108864 / 1048576 / 524288 | frp = `ro.frp.pst` |
| dsp / bluetooth | sde9 / sde5 | 33554432 / 1048576 | `/vendor/dsp`, `/vendor/bt_firmware` |

### 5.2 fstab / AVB

- [ ] Device-tree fstab (and/or vendor `T:vendor/etc/fstab.qcom` kept as-is) must preserve: `system`, `product` (ext4 ro, `avb=vbmeta_system`, `logical`, `first_stage_mount`), `vendor` (ext4 ro, `avb`, `logical`, `first_stage_mount`), `csc` (ext4 ro, `logical`), `metadata` (ext4, `formattable`, `wrappedkey`, `first_stage_mount`), `userdata` (f2fs `fileencryption=ice,wrappedkey,reservedsize=128M,quota,checkpoint=fs`, latemount), `zram0` swap 1073741824, `cache` ext4, `persist` `/mnt/vendor/persist`, `modem` `/vendor/firmware_mnt` vfat, `dsp` `/vendor/dsp`, `bluetooth` `/vendor/bt_firmware`, `sdcard1` voldmanaged via `4784000.sdhci/mmc_host*` and `1da4000.ufshc_card/host*`, `usbotg` voldmanaged via `*.ssusb/*.dwc3/xhci-hcd.0.auto*`, `misc` emmc.
- [ ] AVB: stock vbmeta 1.1 (size 9024, sha256, `invalidate_on_error=yes`), device locked/green/enforcing; boot chain: vbmeta (boot/vendor/dtbo) + vbmeta_system (system/product). Build either matching `BOARD_AVB_*` chain config, or ship disabled-verity/verification vbmeta (unlock required; `ro.oem_unlock_supported=1` present). `fstab.qcom` references `avb_keys=/avb/q-gsi.avbpubkey:/avb/r-gsi.avbpubkey:/avb/s-gsi.avbpubkey`, but **no `/avb` directory exists in the stock system.img root** (debugfs check) — the GSI keys are absent on this device; with unlocked boot the keys are irrelevant, but if you keep the fstab line on a locked build, AVB key lookup fails.
- [ ] AVB values reported by the phone at runtime: `ro.boot.vbmeta.digest=9d4be4df658e9ddd4fc16ca6714f93a97bd20c4caf272a2dc0090cdd7394d2b8`, `ro.boot.vbmeta.size=9024`, `hash_alg=sha256`, `ro.boot.vbmeta.avb_version=1.0`, `ro.boot.avb_version=1.1`, `invalidate_on_error=yes`. Compare with `avbtool info_image` on the OTA vbmeta before flashing a new chain.

### 5.3 `/system/vendor` symlink (load-bearing)

- [ ] Stock system image has `system/vendor -> /vendor` (`links_system.txt:283`), and **38 vendor rc stanzas call `/system/vendor/bin/...` or read `/system/vendor/etc/...`** (adpl, qti, dpmQmiMgr, ipacm(-diag), netmgrd, port-bridge, cnd, cnss-daemon, loc_launcher, thermal-engine, qcomsysd, iop, nqnfcinfo, ims*, qseeproxydaemon, esepmdaemon, msm_irqbalance×3, …; 16 of them verified running on the phone). Modern Android system images (system-as-root gone, `/system` is not a merged view) do **not** provide `/system/vendor`: either recreate the symlink at `/system/vendor -> /vendor` (product/rootdir symlink or init), or edit the rc files (vendor rc is in vendor image; symlink is the cheaper path). Without it, radio/data/IPA/thermal/GPS/loc/netmgrd/ims fail to start. **[confirm symlink creation method in crDroid 16 tree]**

### 5.4 VINTF for Android 16 **[confirm checkvintf in R3-03]**

- [ ] Stock vendor manifest is Android-10 era: `target-level=4`, all HIDL, plus vendor compatibility matrix requiring `vendor-ndk 29` / `system-sdk 29` and 7 framework HIDL services (schedulerservice, sensorservice, hidl.allocator, hidl.manager, hidl.memory, hidl.token, wifi.keystore) + optional sigma_miracast. Android 16 must keep providing those framework HIDL services (or the device compatibility matrix override that relaxes them) — LOS 23's framework compatibility matrix for legacy targets is the place to look.
- [ ] Device tree must ship a device-side compatibility matrix / manifest overlay if the 29-level stock files are rejected by the Android 16 `libvintf` (`DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE`, `DEVICE_MANIFEST_FILE`, `PRODUCT_ENFORCE_VINTF_MANIFEST`). The device manifest must still declare the 90 vendor HAL names/versions listed in §2.2 (the vendor partition files stay as-is; fragments and `odm/etc/vintf/manifest_nfc.xml` come with vendor/odm).
- [ ] The 10 level-4 framework-required HALs (audio 5.0, audio.effect 5.0, fingerprint 2.1, gatekeeper 1.0, allocator 2.0/3.0, composer 2.1–3, mapper 2.1/3.0, health 2.0, keymaster 3.0/4.0, vendor.fpsensor.hardware.fpsensorhidlsvc 2.0) are all declared by this vendor manifest — the device tree does not re-implement them; it must not remove them from the vendor manifest.
- [ ] Watch the two rc-only interfaces not declared in any manifest: `android.hardware.contexthub@1.0` (vendor.contexthub-hal-1-0 is disabled anyway) and `vendor.qti.hardware.fstman@1.0` (fstman/fstman_wlan0, disabled oneshot). If Android 16 VINTF validation complains, they are the first suspects.
- [ ] Legacy `/vendor/manifest.xml` duplicate exists next to `/vendor/etc/vintf/manifest.xml` (older copy, 91 stanzas, lacks atrace/cas/nfc/vTzService); do not confuse the two when diffing manifests.
- [ ] Unknown/absent HALs: secure_element, tetheroffload.{config,control}, com.qualcomm.qti.ant, vendor.display.{config,postproc}, vendor.qti.data.factory, vendor.qti.hardware.data.{connection,latency} have manifest entries but no visible vendor service/lib — expect them to be non-functional or served in ways not visible here; do not build features on them without checking the live device.

### 5.5 VNDK / linker (top risk)

- [ ] Stock vendor is **VNDK 29 with no vendor-side snapshot**: every vendor binary links against `/system/lib(64)/vndk-29` + `vndk-sp-29` selected by `ro.vndk.version=29` and `ld.config.29.txt` (sphal: `/odm/${LIB}:/vendor/${LIB}:/vendor/${LIB}/hw`; vendor vndk ns also `/system/${LIB}/vndk-sp-29` + `/system/${LIB}/vndk-29`). crDroid 16 must still provide those VNDK-29 libs/namespaces (or replace vendor blobs) or vendor HALs will not load. **[confirm VNDK-29 handling in crDroid 16 / R3-03, R3-05]**
- [ ] `ro.vndk.version=29` lives in `vendor/default.prop`; if the ROM overrides it or ships a different VNDK, linker config selection breaks. Keep `BOARD_VNDK_VERSION` consistent with the vendor (29) — LOS 23 may reject VNDK 29 products; plan fallback (vendor snapshot / compat libs) accordingly.
- [ ] Keep `ro.treble.enabled=true`, and the system-vs-vendor ABI boundary intact (vendor is prebuilt, never rebuilt).
- [ ] APEX: vendor ships none; no action. Stock system had 7 APEX (conscrypt, resolv, runtime.release, media, media.swcodec, tzdata, cts.shim) + apexd; crDroid 16 brings its own.

### 5.6 Init / services

- [ ] crDroid 16 must keep importing `/vendor/etc/init/hw/init.${ro.hardware}.rc`; this depends on `ro.hardware=qcom` (from boot cmdline `androidboot.hardware=qcom`). Do not drop `androidboot.hardware=qcom` from the kernel cmdline / bootconfig.
- [ ] Missing `init.qcom.test.rc` import is harmless (stock quirk); do not "fix" it by adding a file from another device.
- [ ] Do not duplicate vendor services in system/product rc. Services the vendor starts on demand need their triggers intact: `ro.boot.nfc=true` (bootloader, not a ROM prop) for `nfc_hal_service`; `persist.radio.multisim.config=dsds` for qcrild/qcrild2 via `init.class_main.sh`; interface_start triggers for hostapd/wpa_supplicant.
- [ ] Stock system/product rc features (vsmlogger/vsmtcpdump/vsmlog, perfservice, wfdservice, qti-display, sigma_miracast, dpmd) disappear with the crDroid system/product image. Their vendor-side consumers must tolerate that: `vendor.perfservice` is started only by system `perfservice.rc`; `sigmahal` only by system sigma rc; dpmd is a product binary. Check whether missing them (perf, miracast, vsmlog, dpm) affects the vendor HALs you keep.
- [ ] FBE: keymaster 4.0 + gatekeeper 1.0 HIDL only (no AIDL equivalents); metadata encrypted + wrappedkey. Keep `ro.hardware.keystore_desede=true`, `ro.crypto.volume.filenames_mode=aes-256-cts`, `ro.crypto.allow_encrypt_override=true`; FCM keymaster version regex allows 3.0/4.0.

### 5.7 Misc device-tree properties to declare (from §1)

- [ ] `ro.hardware.egl=adreno`, `ro.hardware.vulkan=adreno` (vendor build.prop sets them; vendor-side).
- [ ] `ro.control_privapp_permissions=enforce`, `ro.adb.secure=1`, `ro.oem_unlock_supported=1`, `ro.com.google.clientidbase=android-vsmart`, `ro.sf.lcd_density=480`, `persist.sys.timezone`/locale per variant.
- [ ] NFC: `ro.nfc.port=I2C`, `ro.boot.product.hardware.sku=nfc`, `ro.boot.nfc=true` (bootloader); ODM manifest nfc 1.2; vendor rc uses `/dev/sec-nfc`; `nfc_hal_service` disabled → relies on `ro.boot.nfc=true`.
- [ ] Kernel/DT values that the ROM must not contradict: `ro.boot.dtb_idx=7`, `dtbo_idx=0` (boot image header carries the DTBO index; R3-02 covers kernel), `ro.boot.dynamic_partitions=true`, `ro.boot.boot_devices=soc/4804000.ufshc`.

---

*Generated from the stock OTA images at WSL `/root/stock/*.img` (trees `E:/wsl/stock/tree/`), phone getprop dump `device_tree_extracted/props/getprop_root.txt`, and the scratch tables in `agents_out/_r3_stockinv/` (`hal_table.md`, `svc_table.md`, `vintf_hal_rows.tsv`, `fresh_vendor_services.tsv`, `hal_join.tsv`).*
