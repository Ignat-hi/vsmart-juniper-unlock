# R3-13 — Telephony / RIL / modem bring-up research for `juniper` (SM6125/trinket) under crDroid 16

Host-only research (no adb, no phone). Scratch: `agents_out/_r3_telephony/`, WSL `/root/r3_13/`.

## 0. Evidence base (re-verified against the post-05:12 stock extraction)

- Stock text trees `E:\wsl\stock\tree\{vendor,system,product,csc}` and listings `E:\wsl\stock\ls_{vendor,system,product,csc}.txt`.
  The vendor text tree is text-only (737 files) — ELF binaries were dumped from `/root/stock/vendor.img`
  with WSL `debugfs` into `/root/r3_13/bin/` (`qcrild`, `libril-qc-hal-qmi.so`).
- Phone dump: `device_tree_extracted/props/{vendor_build.prop,system_build.prop,product_build.prop,odm_etc_build.prop,getprop_root.txt}`
  (939-line runtime `getprop`; `getprop_shell.txt` identical), `device_tree_extracted/fstab/fstab.qcom`, `device_tree_extracted/SUMMARY.md`.
- Modem image: `agents_out/_r3_telephony/NON-HLOS.bin` — 111,767,552 B, CRC32 `0x4a617952` **equals** OTA
  `firmware-update/NON-HLOS.bin`; FAT listing via `agents_out/_r3_telephony/fatls.py` (recursion bug fixed:
  directory entries have size 0); flashed to `/dev/block/bootdevice/by-name/modem` by `agents_out/_r3_telephony/updater-script:82`.
- AOSP `android16-release` via gitiles: `hardware/interfaces/radio`, `hardware/interfaces/compatibility_matrices`,
  `frameworks/opt/telephony`, `system/libvintf`, `build/core` (copies in `agents_out/_r3_telephony/ginkgo/`:
  `RIL.java`, `telephony_Android.bp`, `soong_vars.mk`, `fcm_*.xml`, `VintfObject.cpp`, `CompatibilityMatrix.cpp`).
- Reference device trees: `LineageOS/android_device_xiaomi_ginkgo` and `android_device_xiaomi_sm6125-common`,
  branch `lineage-23.2` (downloads in `agents_out/_r3_telephony/ginkgo/`).
- Web sources in §9.

## 1. Verdict (TL;DR)

| Question | Answer (evidence) |
|---|---|
| RIL implementation | **QCRIL-HAL**: `/vendor/bin/hw/qcrild` (15,912 B stub linking `libril-qc-hal-qmi.so`, ~32 MB), instances `vendor.qcrild` + `vendor.qcrild2` (`-c 2`). No legacy rild in use: `init.class_main.sh` picks qcrild because modem AT version 4.3.1 ≥ 3.1. |
| Radio HAL | HIDL `android.hardware.radio@1.4::IRadio/slot1,slot2` + `@1.2::ISap/slot1,slot2`; `android.hardware.radio.config@1.1::IRadioConfig/default`. **No radio 1.5**; `radio.deprecated` libs exist in /system but are **not declared/needed**. |
| SIM | **Dual-SIM DSDS** (2 slots exposed everywhere: slot1/2, Uim0/1, imsradio0/1, SIM1/SIM2; `persist.radio.multisim.config=dsds`; two qcrild instances running). |
| qcril config | **No** `/vendor/etc/qcril*.conf`, no `/vendor/etc/ims*`, no qcril.conf. Config is compiled into libril + `/vendor/radio/qcril_database/qcril.db` (98,304 B, copied by init to `/data/vendor/radio/qcril_prebuilt.db`) + props + `/vendor/firmware_mnt` MCFG profiles. |
| IMS stack | Full QTI IMS on stock and running: `imsqmidaemon`, `imsdatadaemon`, `imsrcsd` (`vendor.imsrcsservice`), `ims_rtp_daemon`; `vendor.qti.hardware.radio.ims@1.5`, `com.qualcomm.qti.imscmservice@2.2`, `uceservice@2.1`, `vendor.qti.imsrtpservice@2.1`, QTI telephony jars/APKs in /product. (No `libqti-ims*` — that name does not exist here.) |
| Android 16 requirement | AIDL radio (frozen v3–4 on FCM 202504) is required only for **Android-16-launch** devices. AOSP 16 still ships HIDL radio 1.0–1.6; `RIL.java` accepts HIDL 1.4+ (`"IRadio <1.4 is no longer supported."`). A target-level-4 vendor with HIDL 1.4 remains valid → **no AIDL radio HAL work needed**; must set `ENABLE_VENDOR_RIL_SERVICE := true`. |
| Main risk | QTI **IMS/VoLTE** (matched vendor-blob + product-jar set, carrier MCFG profile, IMS APN/carrier config) — not basic RIL. |

## 2. Stock telephony architecture

### 2.1 Modem / baseband

| Item | Value | Source |
|---|---|---|
| SoC / baseband | `ro.board.platform=trinket`, `ro.baseband=msm` | getprop_root.txt |
| Baseband string | `gsm.version.baseband=V441A_OPN_U_A5_201125,V441A_OPN_U_A5_201125` | getprop_root.txt:70 |
| RIL impl | `gsm.version.ril-impl=Qualcomm RIL 1.0`; `rild.libpath=/vendor/lib64/libril-qc-hal-qmi.so` | getprop_root.txt:71, build.prop `system_build.prop:62` / `vendor_build.prop:181` |
| Modem image | `NON-HLOS.bin` 111,767,552 B → `/dev/block/bootdevice/by-name/modem` (partition 209,715,200 B) | updater-script:82; SUMMARY.md |
| Mount | `/vendor/firmware_mnt` vfat ro shortname=lower (fstab.qcom:46); `persist`→`/mnt/vendor/persist` (48); `bluetooth`→`/vendor/bt_firmware` (52) | device_tree_extracted/fstab/fstab.qcom |
| VER_INFO.TXT | modem `MPSS.AT.4.3.1-00376-NICOBAR_GEN_PACK-1.326116.1.340135.1` (2020-11-25), "Nicobar"; APPS `LA.UM.8.11-03800-NICOBAR`; WLAN `WLAN.HL.3.0.2`; ADSP `ADSP.VT.5.4`; CDSP `CDSP.VT.2.4`; BTFM `BTFM.CHE.2.1.4` | NON-HLOS FAT `VERINFO/VER_INFO.TXT` |
| FAT IMAGE/ | MODEM.B00–B29 + MODEM.MDT, ADSP.*, CDSP.*, WCNSS/WLANMDSP, CPE_9340.* (WDSP), BDWLAN.*, DATA.MSC | fatls.py output |
| MCFG (VoLTE profiles) | `MODEM_PR/MCFG/CONFIGS/MCFG_HW/.../NICOBAR/{LA/7+7_MODE/SR_DSDS,LA/SS,CMCC_SUB/SR_DSDS}/MCFG_HW.MBN`; `MCFG_SW/GENERIC/...` **141** `MCFG_SW.MBN` profiles, incl. `RUSSIA/{MTS,MEGAFON,BEELINE}` (no Tele2/Yota); index `MBN_SW.TXT` | fatls.py output |
| Factory NV | `persist.radio.mbn0/1=0x08010808_ROW`; `gsm.efs_ver=20200709-K89441AA1-V003` | getprop_root.txt:278-279,62 |

The active MCFG profile is stored in modem NV (`modemst1/2`), not in the system image → it survives a custom-ROM
flash; only a `modemst` wipe resets it. Carrier-profile switching = QMI PDC / QPST (see §9 XDA guide).

### 2.2 RIL: QCRIL-HAL (`qcrild`), not legacy `rild`

- `/vendor/etc/init/qcrild.rc` defines three **disabled** services: `vendor.qcrild /vendor/bin/hw/qcrild`,
  `vendor.qcrild2 /vendor/bin/hw/qcrild -c 2`, `vendor.qcrild3 /vendor/bin/hw/qcrild -c 3`;
  `class main`, `user radio`, groups `radio cache inet misc audio log readproc wakelock oem_2901`,
  caps `BLOCK_SUSPEND NET_ADMIN NET_RAW`.
- Start chain: `init.qcom.rc:557` service `qcom-c_main-sh /vendor/bin/init.class_main.sh` (class main, root, oneshot)
  is started by `on property:vold.decrypt=trigger_restart_framework` (`init.qcom.rc:563-564`).
- `init.class_main.sh` (read in full): for `ro.baseband=msm…` it reads `/vendor/firmware_mnt/verinfo/ver_info.txt`,
  extracts modem version (`MPSS.AT.4.3.1…` → `AT 4.3.1` ≥ 3.1 → `qcrild_status=true`), then
  `stop ril-daemon; stop vendor.ril-daemon; start vendor.qcrild`; when `persist.radio.multisim.config` is
  `dsds|dsda` → `start vendor.qcrild2`; when `persist.vendor.data.mode=concurrent` → `start vendor.dataqti; start vendor.dataadpl`.
  Legacy `ril-daemon` path exists only as the old-modem fallback (not taken on juniper).
- Runtime: `init.svc.vendor.qcrild=running`, `init.svc.vendor.qcrild2=running`; `vendor.radio.db_upgrade=1`,
  `vendor.radio.qcril_pre_init_lock_held=0`.
- Data / QMI libs (vendor/lib64, 32-bit copies in vendor/lib): `libril-qc-hal-qmi.so` (~32 MB, linked by qcrild),
  `libril-qc-qmi-1.so` (16.7 MB), `libril-qc-ltedirectdisc.so`, `libril-qc-radioconfig.so`, `libril-qcril-hook-oem.so`,
  `librilqmiservices.so`, `libril.so`, `librilutils.so`, `qcrild_librilutils.so`, `libreference-ril.so`,
  `libqcrilFramework.so`, `libqcrildatactl.so`, `libqmi.so`, `libqmi_cci.so`, `libqmi_csi.so`, `libqmi_encdec.so`,
  `libqmi_client_qmux.so`, `libqmi_client_helper.so`, `libqmiservices.so`, `libdsi_netctrl.so`, `libdpmqmihal.so`,
  `libcneqmiutils.so`, `libqsap_sdk.so`, `vendor.qti.hardware.data.qmi@1.0.so`,
  `vendor.qti.hardware.radio.atcmdfwd@1.0.so`, `vendor.qti.hardware.radio.internal.deviceinfo@1.0.so`,
  `vendor.qti.data.slm@1.0.so`.
- qcril DB: `/vendor/radio/qcril_database/qcril.db` (98,304 B) + upgrade SQL `0_initial.sql` …
  `6_version_update_ecc_table.sql`. `init.qcom.rc` post-fs-data: `copy /vendor/radio/qcril_database/qcril.db
  /data/vendor/radio/qcril_prebuilt.db` + `prebuilt_db_support 1` (lines 392-406), `mkdir /dev/socket/qmux_radio 0770 radio radio`
  (146), `mkdir /data/vendor/radio 0770 system radio` (326), `mkdir /data/vendor/modem_config 0570 radio root` (330),
  `ro.vendor.radio.noril` → `ro.radio.noril` (1048-1049), `persist.radio.data_no_toggle=1` when
  `persist.env.fastdorm.enabled=true` (567-568).
- `/vendor/etc/ueventd.rc`: telephony nodes `/dev/smd*`, `/dev/ipa`, `/dev/rmnet_mux_ctrl`, `/dev/hsicctl*`,
  `/dev/smdcntl*`, `/dev/radio0` etc.
- `dataqti.rc` / `dataadpl.rc`: `vendor.dataqti /system/vendor/bin/qti`, `vendor.dataadpl /system/vendor/bin/adpl`
  (`/system/vendor` is the legacy symlink path). `dpmQmiMgr.rc`: `dpmQmiMgr /system/vendor/bin/dpmQmiMgr`.
  `init-qcril-data.rc` only sets `ro.telephony.iwlan_operation_mode legacy` for msmnile (not trinket).

### 2.3 VINTF — vendor manifest (`E:\wsl\stock\tree\vendor\etc\vintf\manifest.xml`, `target-level="4"`)

| HAL | Declared instances / versions |
|---|---|
| `android.hardware.radio` | `@1.4::IRadio/slot1`, `@1.4::IRadio/slot2`, `@1.2::ISap/slot1`, `@1.2::ISap/slot2` (no 1.5, no 1.0–1.3 fqnames) |
| `android.hardware.radio.config` | `@1.1::IRadioConfig/default` |
| `android.hardware.radio.deprecated` | **not declared** (only `/system/lib64/android.hardware.radio.deprecated@1.0.so` exists) |
| `android.hardware.secure_element` | `@1.0::ISecureElement/SIM1`, `/SIM2` |
| `android.hardware.tetheroffload.config` / `.control` | `@1.0::IOffloadConfig/default` (per manifest; tethering) |
| `vendor.qti.hardware.radio.am` | `@1.0::IQcRilAudio/slot1`, `/slot2` |
| `vendor.qti.hardware.radio.ims` | `@1.5::IImsRadio/imsradio0`, `imsradio1` (1.6 libs exist on vendor: `vendor.qti.hardware.radio.ims@1.0–1.6.so`) |
| `vendor.qti.hardware.radio.lpa` | `@1.0::IUimLpa/UimLpa0`, `UimLpa1` |
| `vendor.qti.hardware.radio.qcriNvOpt` | `@1.0::IqcriNvOpt/qcrinvopt0`, `qcrinvopt1` |
| `vendor.qti.hardware.radio.qcrilhook` | `@1.0::IQtiOemHook/oemhook0`, `oemhook1` |
| `vendor.qti.hardware.radio.qtiradio` | `@1.0::IQtiRadio/slot1,/slot2` and `@2.4::IQtiRadio/slot1,/slot2` |
| `vendor.qti.hardware.radio.uim` | `@1.2::IUim/Uim0`, `Uim1` |
| `vendor.qti.hardware.radio.uim_remote_client` | `@1.0::IUimRemoteServiceClient/uimRemoteClient0`, `uimRemoteClient1` |
| `vendor.qti.hardware.radio.uim_remote_server` | `@1.0::IUimRemoteServiceServer/uimRemoteServer0`, `uimRemoteServer1` |
| `vendor.qti.hardware.data.connection` | `@1.1::IDataConnection/slot1`, `/slot2` |
| `vendor.qti.hardware.data.latency` | `@1.0::ILinkLatency/default` |
| `vendor.qti.data.factory` | `@2.1` |
| `com.qualcomm.qti.imscmservice` | `@2.2::IImsCmService/qti.ims.connectionmanagerservice` |
| `com.qualcomm.qti.uceservice` | `@2.1::IUceService/com.qualcomm.qti.uceservice` |
| `vendor.qti.ims.callinfo` | `@1.0::IService/default` |
| `vendor.qti.imsrtpservice` | `@2.1::IRTPService/imsrtpservice` |

- `/vendor/manifest.xml` (root copy) duplicates the radio entries (1.4 / ISap 1.2 / config 1.1) and lists fewer entries — legacy copy.
- `/vendor/etc/vintf/*.xml` fragments (atrace, cas, gnss, drm widevine, vendor.qti.gnss): none radio.
- `/vendor/etc/vintf/compatibility_matrix.xml` = device compatibility matrix (vendor→framework requirements):
  `android.frameworks.schedulerservice@1.0`, `sensorservice@1.0`, `android.hidl.allocator@1.0 (ashmem)`,
  `hidl.manager@1.0`, `hidl.memory@1.0`, `hidl.token@1.0`, `android.system.wifi.keystore@1.0`, optional
  `vendor.qti.hardware.sigma_miracast`, `vendor-ndk 29`, `system-sdk 29`.
- Stock system side: `/system/etc/vintf/compatibility_matrix.4.xml` (FCM level 4) required radio 1.4 / ISap 1.2 /
  radio.config 1.1; `/system/etc/vintf/compatibility_matrix.device.xml` (level-4 device framework matrix) carries the
  QTI vendor-HAL requirement list (vendor.qti.hardware.radio.*, ims, uim, data.connection, etc.) — i.e. the QTI
  telephony jars require them.
- System libs: `/system/lib64/android.hardware.radio@1.0–1.4.so`, `android.hardware.radio.config@1.0.so`,
  `android.hardware.radio.deprecated@1.0.so` (vndk-29 variants add config 1.1/1.2); **no radio@1.5** in /system.
- Product telephony stack (see §3): QTI jars (`qti-telephony-common.jar` (odex), `qti-telephony-hidl-wrapper.jar`,
  `qti-telephony-utils.jar`, `QtiTelephonyServicelibrary.jar`, `ims-ext-common.jar`,
  `com.qualcomm.qti.imscmservice-V2.0/2.1/2.2-java.jar`, `com.qualcomm.qti.uceservice-V2.0/2.1-java.jar`,
  `vendor.qti.hardware.data.connection-V1.0/1.1-java.jar`, `vendor.qti.data.slm-V1.0-java.jar`, `com.qti.dpmframework.jar`),
  apps (`ims`, `imssettings`, `QtiTelephonyService`, `qcrilmsgtunnel`, `uceShimService`, `ConferenceDialer`,
  `ConfURIDialer`, `CallFeaturesSetting`, `DynamicDDSService`, `ModemTestMode`, `atfwd`, `datastatusnotification`,
  `embms`, `uimlpaservice`, `uimgbaservice`, `uimremoteclient`, `uimremoteserver`, `remoteSimLockAuthentication`,
  `remotesimlockservice`, `com.qualcomm.qti.services.secureui/systemhelper`, `CallEnhancement`, `CarrierConfig`,
  `dpmserviceapp`), permission XMLs (`qti_telephony_hidl_wrapper.xml`, `qti_telephony_utils.xml`,
  `telephony_product_privapp-permissions-qti.xml`, `ims_ext_common.xml`, `com.qualcomm.qti.imscmservice-V2.x-java.xml`,
  `UimService.xml`, `UimGba.xml`, `uimremoteclient.xml`, `uimremoteserver.xml`, `com.qti.dpmframework.xml`,
  `embms-noship_product_privapp_permissions_qti.xml`, `telephonyservice.xml`, `com.android.carrierconfig.xml`,
  `vendor.qti.hardware.data.connection-V1.0/1.1-java.xml`), overlays `overlay/CarrierConfigResCommon.apk`,
  `overlay/TelephonyResCommon.apk`.
- APNs: `/system/etc/apns-conf.xml` 837 KB, 3858 APNs incl. mcc 250 (Russia); `/csc` (32 entries) contains only
  Vsmart/Yandex apps + permissions — **no** carrier/IMS/APN config; `ro.csc.carrier=RUS` is informational.

### 2.4 IMS stack (QTI, running on stock)

- Daemons: `/vendor/bin/imsqmidaemon`, `imsdatadaemon`, `imsrcsd`, `ims_rtp_daemon`; script `/vendor/bin/init.qti.ims.sh`.
- rc (`/vendor/etc/init/`):
  - `imsqmidaemon.rc`: service `vendor.imsqmidaemon`, class main, user radio, socket `ims_qmid` 0660 system radio,
    groups `radio vendor_qti_diag log`.
  - `imsdatadaemon.rc`: service `vendor.imsdatadaemon` **disabled**, socket `ims_datad` 0660 system radio,
    groups `radio wifi inet vendor_qti_diag log`; `on property:vendor.ims.QMI_DAEMON_STATUS=1 → start vendor.imsdatadaemon`.
  - `imsrcsd.rc`: service `vendor.imsrcsservice /vendor/bin/imsrcsd`, class main, user radio,
    groups `radio vendor_qti_diag log inet wakelock`.
  - `ims_rtp_daemon.rc`: service `vendor.ims_rtp_daemon`, class main, user radio, `radio vendor_qti_diag inet log`;
    `on property:vendor.ims.DATA_DAEMON_STATUS=1 → restart vendor.ims_rtp_daemon`.
- `init.qti.ims.sh`: `persist.vendor.ims.disabled` = 0 → `vendor.service.qti.ims.enabled 1`; = 1 → 0; unset → 1.
- Duplicates exist in `/vendor/etc/init/hw/init.target.rc` (`vendor.imsqmidaemon`, `vendor.imsdatadaemon`,
  `vendor.imsrcsservice`, `vendor.ims_rtp_daemon` lines 360-451) with stale `/system/vendor/bin/...` paths and
  the same QMI/DATA trigger props; runtime shows all four services running, so on stock the duplicate
  definitions are benign (one definition wins; do not add a third).
- Vendor IMS libs (vendor/lib64; 32-bit copies in vendor/lib): `lib-imscmservice.so`, `lib-imsdpl.so`, `lib-imsqimf.so`,
  `lib-imsrcsbaseimpl.so`, `lib-imsrcs-v2.so`, `lib-imsvtcore.so`, `lib-imsxml.so`,
  `com.qualcomm.qti.imscmservice@1.0–2.2.so`, `vendor.qti.hardware.radio.ims@1.0–1.6.so`,
  `vendor.qti.ims.callinfo`, `vendor.qti.ims.rcsconfig`, `vendor.qti.imsrtpservice`.
- Runtime: `init.svc.vendor.imsqmidaemon=running`, `init.svc.vendor.imsdatadaemon=running`,
  `init.svc.vendor.imsrcsservice=running`, `init.svc.vendor.ims_rtp_daemon=running`;
  `vendor.ims.QMI_DAEMON_STATUS=1`, `vendor.ims.DATA_DAEMON_STATUS=1`, `vendor.ims.ENABLE_HELPER=1`,
  `vendor.ims.activesub=0`, `vendor.ims.modem.multisub.cap=2`, `vendor.ims.rcs_loaded_version=2`, `vendor.ims.rcs_version=0`.
- No `libqti-ims*` in the tree (name from the brief is wrong) and no `/vendor/etc/ims*` config files (ls negative).
- Audio coupling: `vendor.qti.hardware.radio.am@1.0::IQcRilAudio/slot1,2` (voice session), plus stock audio props.

### 2.5 SIM configuration — DSDS

`persist.radio.multisim.config=dsds` (vendor_build.prop:183, runtime); `gsm.sim.state=ABSENT,ABSENT`;
`gsm.current.phone-type=1,1`; `gsm.operator.iso-country=kz`; `persist.vendor.radio.msim.stackid_0/1=0/1`,
`persist.vendor.radio.stack_id_0/1=0/1`; `vendor.qcrild` + `vendor.qcrild2` running; every HAL exposes slot1/slot2,
Uim0/Uim1, imsradio0/1, SIM1/SIM2. `ril.subscription.types=RUIM`, `telephony.lteOnCdmaDevice=0`,
`ro.telephony.default_network=9,9` (LTE/GSM/WCDMA), `ro.telephony.iwlan_operation_mode=legacy`
(`vendor_build.prop:175`), `keyguard.no_require_sim=true`, `ro.carrier=unknown`, `ro.csc.carrier=RUS`,
`ril.ecclist=911,*911,112,000,110,08,#911,999,119,118` (same ecclist1).

## 3. Blob / config inventory (what must be preserved in the port)

| Area | Paths (vendor tree unless noted) | Notes |
|---|---|---|
| RIL daemon + init | `bin/hw/qcrild`; `etc/init/qcrild.rc`; `bin/init.class_main.sh`; `etc/init/hw/init.qcom.rc`; `etc/init/hw/init.target.rc`; `etc/init/hw/init.qcom.usb.rc` | qcrild script/rc live only on vendor — must stay if vendor is kept |
| RIL libs (64+32) | `lib64/libril-qc-hal-qmi.so`, `libril-qc-qmi-1.so`, `libril-qc-ltedirectdisc.so`, `libril-qc-radioconfig.so`, `libril-qcril-hook-oem.so`, `librilqmiservices.so`, `libril.so`, `librilutils.so`, `qcrild_librilutils.so`, `libreference-ril.so`, `libqcrilFramework.so`, `libqcrildatactl.so`, `libqmi*.so`, `libqmiservices.so`, `libdsi_netctrl.so`, `libdpmqmihal.so`, `libcneqmiutils.so`, `libqsap_sdk.so`, `vendor.qti.hardware.data.qmi@1.0.so`, `vendor.qti.hardware.radio.atcmdfwd@1.0.so`, `vendor.qti.hardware.radio.internal.deviceinfo@1.0.so`, `vendor.qti.data.slm@1.0.so` | 32-bit copies in `lib/` |
| qcril DB | `radio/qcril_database/qcril.db` (98,304 B) + `*.sql` | copied to `/data/vendor/radio/qcril_prebuilt.db` by init; `prebuilt_db_support 1` |
| Data/init | `etc/data/dsi_config.xml`; `etc/ueventd.rc` (smd*, ipa, rmnet_mux_ctrl, hsicctl*, smdcntl*, radio0); `etc/init/dataqti.rc`, `dataadpl.rc`, `dpmQmiMgr.rc`, `init-qcril-data.rc` | `vendor.dataqti`, `vendor.dataadpl`, `dpmQmiMgr` |
| IMS vendor | `bin/{imsqmidaemon,imsdatadaemon,imsrcsd,ims_rtp_daemon,init.qti.ims.sh}`; `etc/init/{imsqmidaemon,imsdatadaemon,imsrcsd,ims_rtp_daemon}.rc`; IMS libs from §2.4; `etc/init/hw/init.target.rc` duplicates | |
| IMS / QTI product | `/product/app/*` and `/product/priv-app/*` lists in §2.3; `/product/framework/*.jar` (QTI); `/product/etc/permissions/*.xml`; `/product/overlay/{CarrierConfigResCommon,TelephonyResCommon}.apk`; `/vendor/overlay/*` (same two overlays) | the QTI jars/APKs are odex/vdex on stock product |
| Permissions (vendor) | `etc/permissions/android.hardware.telephony.{gsm,cdma,ims}.xml` | also copied by sm6125-common to `/vendor/etc/permissions` |
| APN | `/system/etc/apns-conf.xml` (837 KB, 3858 APNs, mcc 250) | carrier APNs incl. `ims` type must be checked |
| VINTF | `etc/vintf/manifest.xml`, `manifest.xml` (root), `etc/vintf/compatibility_matrix.xml` | see §2.3 |
| Modem | `firmware_mnt/` (mounted from `modem` partition); `firmware-update/NON-HLOS.bin` in OTA | see §2.1 |
| Props | `build.prop` (vendor); system `build.prop`; product/odm props | see §4 |

## 4. Stock properties (telephony)

Vendor `build.prop` (`device_tree_extracted/props/vendor_build.prop`):
`persist.vendor.radio.enableadvancedscan=true` (142), `ro.telephony.iwlan_operation_mode=legacy` (175),
`persist.vendor.radio.apm_sim_not_pwdn=1` (178), `persist.vendor.radio.sib16_support=1` (179),
`persist.vendor.radio.custom_ecc=1` (180), `rild.libpath=/vendor/lib64/libril-qc-hal-qmi.so` (181),
`persist.vendor.radio.procedure_bytes=SKIP` (182), `persist.radio.multisim.config=dsds` (183),
`persist.vendor.radio.rat_on=combine` (184).

System `build.prop` (`device_tree_extracted/props/system_build.prop`):
`rild.libpath=/vendor/lib64/libril-qc-hal-qmi.so` (62), `persist.rild.nitz_*` empty (64-72),
`ril.subscription.types=RUIM` (74), `ro.telephony.default_network=9,9` (77), `persist.vendor.data.mode=concurrent` (118),
`telephony.lteOnCdmaDevice=0` (127), `persist.rmnet.data.enable=true` (165), `persist.data.df.iwlan_mux=9` (172),
`persist.vendor.radio.atfwd.start=true` (228), `persist.vendor.cne.feature=1` (91),
`ro.vendor.use_data_netmgrd=true` (117).

Runtime-only (getprop_root.txt): `persist.vendor.radio.adb_log_on=0`, `ril_payload_on=0`, `sglte_target=0`,
`msim.stackid_0/1=0/1`, `stack_id_0/1=0/1`, `persist.vendor.radio.gsensor.*`/`gyro.*`/`psensor.*` calibration values,
`ro.vendor.ril.mbn_copy_completed=1`, `ro.vendor.ril.svdo=false`, `ro.vendor.ril.svlte1x=false`,
`persist.vendor.bluetooth.modem_nv_support=true`, `vendor.peripheral.modem.state=ONLINE`,
`persist.data.df.dev_name=rmnet_usb0`, `keyguard.no_require_sim=true`, `ro.carrier=unknown`, `ro.csc.carrier=RUS`.

## 5. Android 16 radio HAL requirements vs juniper (AIDL "2.0"? HIDL 1.x compat)

Verified from AOSP `android16-release`:

1. `hardware/interfaces/radio/` still contains HIDL `1.0`–`1.6`, `config`, `deprecated`, and `aidl`.
   `radio/aidl/aidl_api/android.hardware.radio` frozen versions: `1, 2, 3, 4, current`.
2. `frameworks/opt/telephony/Android.bp` (`telephony-common`) links **both** HIDL `android.hardware.radio-V1.0..V1.6-java`
   and the AIDL radio jars (`android.hardware.radio.{config,data,ims,messaging,modem,network,sim,voice}-V*-java`),
   plus HIDL `radio.config` V1.0–1.3 (shallow).
3. `frameworks/opt/telephony/src/java/com/android/internal/telephony/RIL.java` `getRadioProxy()` probes, in order,
   HIDL `android.hardware.radio.V1_6.IRadio.getService(name, true)` → `V1_5` → `V1_4` (slots 1/2), and logs
   `"IRadio <1.4 is no longer supported."` when none answers; it also builds AIDL proxies.
   → **HIDL 1.4 is the minimum accepted on Android 16; juniper's `@1.4::IRadio` vendor HAL is accepted.**
4. Compatibility-matrix levels in `hardware/interfaces/compatibility_matrices/` on `android16-release`:
   - `compatibility_matrix.5.xml` = stub: "Android R FCM has been deprecated";
   - `.6` (Android 12): HIDL radio IRadio **1.6** slot1-3, ISap 1.2, HIDL radio.config 1.1/1.3;
   - `.7` (Android 13): AIDL radio.\* **v1** + HIDL ISap 1.2;
   - `.8` (Android 14): AIDL radio **v2**;
   - `.202404` (Android 15): AIDL radio **v3**;
   - `.202504` (Android 16): AIDL radio.\* **v3–4**, radio.sap v1, radio.ims 2–3, radio.ims.media 2–3;
   - `.202604` exists; `.empty` is an empty framework matrix.
   - **There is no level-4 FCM in Android 16.**
   - "AIDL radio 2.0" is not a real version label: AIDL radio is integer-versioned (1=A13, 2=A14, 3=A15, 4=A16).
     AIDL is mandatory only for devices **launching** on Android 16 (FCM 202504). An upgraded target-level-4 vendor
     does not need it.
5. `system/libvintf` (`VintfObject.cpp`, `CompatibilityMatrix.cpp::combine(deviceLevel, kernelLevel, …)`):
   fragments with level < deviceLevel are ignored (kernel only); == deviceLevel are `addAll` (required);
   > deviceLevel are `addAllAsOptional`. Juniper manifest `target-level="4"` ⇒
   - the device matrix `/vendor/etc/vintf/compatibility_matrix.xml` (level 4) is the required check;
   - platform FCM 6, 7, 8, 202404, 202504 are all > 4 ⇒ optional; HIDL radio 1.4 / ISap 1.2 / config 1.1 fall within
     FCM 6's optional HIDL radio 1.0–1.6 ranges ⇒ **VINTF compatibility passes**.
   - Stock `compatibility_matrix.device.xml` (the framework-side, device-specific matrix that listed the QTI HALs)
     must have an equivalent in the crDroid device tree via `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE`
     (sm6125-common: `hardware/qcom-caf/common/vendor_framework_compatibility_matrix.xml` +
     `hardware/xiaomi/vintf/xiaomi_framework_compatibility_matrix.xml`), otherwise the QTI framework jars lose their
     declared HAL requirements.
6. Build flag (verified in `build/core/android_soong_config_vars.mk`):
   `$(call soong_config_set,ril,sim_count,$(SIM_COUNT))`; `ifneq ($(ENABLE_VENDOR_RIL_SERVICE), true) → soong_config_set_bool,ril,use_aosp_rild,true`.
   LineageOS sm6125-common sets `ENABLE_VENDOR_RIL_SERVICE := true` (`BoardConfigCommon.mk:96-97`, does **not** set SIM_COUNT).
7. Reference sm6125-common manifest (lineage-23.2) differs from juniper: declares HIDL radio **@1.5** IRadio, ISap 1.2,
   config 1.1, secure_element **@1.2**, vendor.qti.hardware.radio.ims **@1.6**, vendor.qti.imsrtpservice **@3.0**,
   vendor.qti.ims.factory@1.0, optional vendor.qti.hardware.data.iwlan@1.0, tetheroffload 1.0/1.1,
   com.qualcomm.qti.dpm.api@1.0. These match newer Xiaomi blobs — **do not copy this manifest onto juniper stock**;
   keep the stock vendor manifest (radio 1.4 / ims 1.5 / imsrtpservice 2.1).

## 6. IMS / VoLTE risks

1. **Matched-set risk (highest).** Stock vendor IMS binaries are a matched set with the stock /product QTI jars/APKs
   (`ims.apk`, `qti-telephony-common.jar`, hidl-wrapper, etc.). sm6125-common (23.2) instead ships newer
   `system_ext`/`vendor` IMS blobs and manifest entries `radio.ims 1.6` + `imsrtpservice 3.0`; juniper has
   `radio.ims 1.5` + `imsrtpservice 2.1`. Mixing the two will fail HIDL interface/version negotiation.
   Prefer keeping the stock /product telephony stack unchanged (plus stock vendor), or build the exact stock-matching
   jars; do not drop in Xiaomi IMS blobs.
2. **Product packages present?** The crDroid system/product build must still provide the QTI telephony jars/APKs,
   permission XMLs, and overlays (§2.3/§3) — either by shipping stock /product (as with the stock vendor) or by
   `PRODUCT_PACKAGES` + `PRODUCT_BOOT_JARS += telephony-ext` (sm6125-common `common.mk:240-251` adds
   `ims-ext-common ims_ext_common.xml qti-telephony-hidl-wrapper qti_telephony_hidl_wrapper.xml qti-telephony-utils
   qti_telephony_utils.xml telephony-ext`; it also copies `android.hardware.telephony.{gsm,cdma,ims}.xml` to
   `/vendor/etc/permissions`, `common.mk:163-166`). If crDroid's product does not include them, IMS UI/services vanish.
3. **Daemon handshake.** `vendor.ims.QMI_DAEMON_STATUS=1` starts `vendor.imsdatadaemon`; `vendor.ims.DATA_DAEMON_STATUS=1`
   restarts `vendor.ims_rtp_daemon`; `vendor.service.qti.ims.enabled` comes from `init.qti.ims.sh` +
   `persist.vendor.ims.disabled`. If the `/vendor/etc/init/ims*.rc` set is missing/overridden or the
   `vendor.ims.*_STATUS` props never get set, IMS silently never comes up (stock shows all 4 daemons running).
   `init.target.rc` duplicates the services with stale `/system/vendor/bin/...` paths — ensure the `/vendor/etc/init`
   ones win (stock runtime proves they do).
4. **Carrier side.** IMS needs an `ims` APN for the operator in `/system/etc/apns-conf.xml` (mcc 250 entries exist)
   and carrier config from the `CarrierConfig` app + QTI overlays. `/csc` holds no telephony config. A missing IMS APN
   is a classic QCOM LineageOS VoLTE failure (see §9, lavender #2924 — non-SM6125 but same class).
5. **IMS provisioning.** LineageOS wiki install page (ginkgo): *"Make sure that you can send and receive SMS and place
   and receive calls (also via WiFi and LTE, if available), otherwise it won't work on LineageOS either! Additionally,
   some devices require that VoLTE/VoWiFi be utilized once on stock to provision IMS."* → On juniper: boot stock with
   SIM, use VoLTE once if the carrier supports it, and do **not** wipe `modemst`/EFS before flashing.
6. **MCFG profile.** Russian profiles exist in the modem image (`RUSSIA/{MTS,MEGAFON,BEELINE}`; no Tele2/Yota).
   Active profile lives in modem NV; if VoLTE doesn't register, check/activate via PDC (XDA guide 4573331):
   `setprop sys.usb.config diag,serial_cdev,rmnet,adb`, PDC → carrier `MCFG_SW.MBN` → SUB0/SUB1 → activate.
   Modem-NV changes need an EFS backup first.
7. **Force-flag props are cosmetic.** `persist.dbg.volte_avail_ovr=1`, `vt_avail_ovr=1`, `wfc_avail_ovr=1`,
   `persist.dbg.allow_ims_off=1`, `persist.sys.phh.ims.caf=true` (khrj/volte-fix; sm6125-common `system.prop`) make the
   UI claim VoLTE is available; they do not make IMS register. Stock juniper sets none of them — use only for diagnosis.
8. **Xiaomi-specific tuning props (do not blindly copy).** sm6125-common adds `persist.vendor.ims.dropset_feature=1`,
   `persist.vendor.radio.force_on_dc=true`, `ignore_dom_time=5`, `persist.vendor.radio.atfwd.start=true`,
   `persist.dpm.feature=1`, `persist.vendor.cne.feature=1`, `persist.vendor.data.mode=concurrent` (system.prop),
   `persist.vendor.radio.add_power_save=1`, `vdp_on_ims_cap=1`, `ro.telephony.default_network=22,22` (vendor.prop),
   `persist.vendor.qti.telephony.vt_cam_interface=2`, `persist.vendor.radio.report_codec=1`,
   `persist.vendor.radio.vdp_on_ims_cap=1` (product.prop), `persist.radio.NO_STAPA=1`, `persist.rcs.supported=1`.
   Juniper stock has only: `persist.vendor.radio.{enableadvancedscan,apm_sim_not_pwdn,sib16_support,custom_ecc,procedure_bytes,rat_on,atfwd.start}`
   + `persist.radio.multisim.config=dsds`, `ro.telephony.default_network=9,9`, `iwlan_operation_mode=legacy`,
   `persist.vendor.data.mode=concurrent`, `persist.rmnet.data.enable=true`, `persist.data.df.iwlan_mux=9`,
   `ro.vendor.use_data_netmgrd=true`, `persist.vendor.cne.feature=1`. Start from stock; add Xiaomi props only if logs demand.
9. **Audio / voice path.** IMS voice goes through `vendor.qti.hardware.radio.am@1.0::IQcRilAudio` + stock audio HAL.
   The current ginkgo 23.2 "no VoIP audio in WhatsApp" bug (#727/#728) is a Fluence audio-path issue (workaround
   `persist.vendor.audio.fluence.voicecall=false`, `voicecomm=false`) — not RIL/IMS, but it looks like "calls broken".
10. **iwlan.** Stock `ro.telephony.iwlan_operation_mode=legacy`; no iwlan HAL is declared in the stock manifest.
    Do not enable the AOSP iwlan HAL path; keep the legacy setting.

## 7. Porting steps for juniper crDroid 16 (telephony scope)

1. **Keep the stock vendor partition** (radio 1.4 manifest, qcrild + init.class_main.sh + qcrild.rc,
   `vendor/radio/qcril_database/qcril.db`, `vendor/etc/init/ims*.rc`, IMS libs, vendor sepolicy). No vendor-side
   RIL/IMS change is needed for a first boot.
2. **BoardConfig parity with sm6125-common** (`agents_out/_r3_telephony/ginkgo/common/BoardConfigCommon.mk`):
   `ENABLE_VENDOR_RIL_SERVICE := true` (line 97); `BOARD_USES_QCOM_HARDWARE := true`, `TARGET_BOARD_PLATFORM := trinket`
   (82-83); `include device/qcom/sepolicy_vndr/SEPolicy.mk` (100); VINTF wiring:
   `DEVICE_MATRIX_FILE += hardware/qcom-caf/common/compatibility_matrix.xml`,
   `DEVICE_MANIFEST_FILE += $(COMMON_PATH)/manifest.xml` (only where it does not contradict stock),
   `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE += hardware/qcom-caf/common/vendor_framework_compatibility_matrix.xml`
   (37-42). Do **not** copy sm6125-common's manifest radio 1.5/IMS 1.6/imsrtpservice 3.0 entries onto juniper.
3. **Product telephony stack**: either carry the stock `/product` (with QTI jars/APKs/permissions/overlays per §3) or
   add the sm6125-common `PRODUCT_PACKAGES`/`PRODUCT_BOOT_JARS` block (common.mk:240-251) plus the permission XMLs.
   Verify `qti-telephony-hidl-wrapper`, `qti-telephony-utils`, `ims-ext-common`, `telephony-ext` land in the build.
4. **Props**: seed from stock vendor/system radio props (§4). Keep `persist.radio.multisim.config=dsds`,
   `ro.telephony.default_network=9,9`, `ro.telephony.iwlan_operation_mode=legacy`, `persist.vendor.data.mode=concurrent`.
   Do not adopt Xiaomi's `22,22`.
5. **VINTF**: final merged device manifest must still expose `android.hardware.radio@1.4::IRadio/slot1,2`,
   `@1.2::ISap/slot1,2`, `radio.config@1.1::IRadioConfig/default` and the QTI HAL list of §2.3. Never claim 1.5/1.6.
   Keep the framework compatibility matrix contribution for the QTI HALs.
6. **First-boot checks (later, on device)**: `getprop | grep -E 'gsm\.|vendor\.ims|persist\.radio'`;
   `lshal | grep -E 'android.hardware.radio|vendor.qti.hardware.radio|ims'`; `service list | grep -E 'radio|ims'`;
   `logcat -b radio -d | head -200`; `dumpsys telephony.registry`; `*#*#4636#*#*` → IMS status.
   Expected: `init.svc.vendor.qcrild{,2}=running`, all four IMS daemons running, `gsm.sim.state` not empty.
7. **VoLTE bring-up order**: (a) provision on stock — SIM inserted, VoLTE/VoWiFi used once; (b) flash crDroid
   preserving modemst/EFS; (c) verify IMS daemons + IMS APN (`ims` type) + carrier config; (d) if IMS fails:
   inspect `logcat -b radio`/`vendor.ims.*` props, check active MCFG profile via PDC; (e) only then try
   `persist.dbg.*_ovr` diag flags.
8. **Modem safety**: don't flash `NON-HLOS.bin` unless the modem partition is broken; never erase `modemst1/2`.
   OTA updater-script only writes `firmware-update/NON-HLOS.bin` → `by-name/modem` (line 82).
9. **SELinux**: stock vendor image keeps its compiled vendor sepolicy (qcrild/IMS domains, file contexts).
   If crDroid system policy denies radio props/files, read `dmesg | grep avc` on device and add system-side
   `vendor_*` rules only; do not replace the vendor sepolicy.

## 8. Open items (need the device; not verifiable host-side)

- Whether crDroid 16 product build ships the QTI telephony jars/APKs itself or relies on carried stock `/product`.
- Real IMS registration with a Russian SIM (MTS/Megafon/Beeline MCFG present; Tele2 absent).
- Whether Android 16 init tolerates the duplicate IMS service definitions in stock `init.target.rc` (stock runtime
  shows the services running; expected benign).
- Actual `lshal` state on device (HIDL radio 1.4 instances, IMS 1.5 instances).

## 9. Known SM6125 (ginkgo/trinket) custom-ROM telephony issues/fixes (web, cited)

- **SM6125 on Android 16 is proven**: official LineageOS 23.2 for Redmi Note 8/8T (ginkgo/willow, SM6125)
  XDA thread — <https://xdaforums.com/t/general-shared-rom-16-official-lineageos-23-2-for-xiaomi-redmi-note-8-8t-ginkgo-willow.4789104/>;
  LineageOS wiki ginkgo shows kernel **4.14**, previous versions incl. 23.0/23.2 (Android 16), current 24.0 —
  <https://wiki.lineageos.org/devices/ginkgo/variant1/>. Confirms the 4.14 vendor + 29 VNDK stack works on Android 16.
- **LineageOS wiki install warning (ginkgo)**: SMS/calls must work on stock, and *"some devices require that
  VoLTE/VoWiFi be utilized once on stock to provision IMS"* —
  <https://wiki.lineageos.org/devices/ginkgo/install/variant1/>.
- **ginkgo 23.2 VoIP audio bug** (open; Oct 2026): no audio in WhatsApp/Telegram/Signal real-time VoIP calls
  (VOICE_COMMUNICATION 16 kHz AEC+NS silent); workaround/tested fix `persist.vendor.audio.fluence.voicecall=false`,
  `persist.vendor.audio.fluence.voicecomm=false` in sm6125-common `vendor.prop` (branch
  `lordkaus/android_device_xiaomi_sm6125-common:fix-ginkgo-voip-audio`) —
  <https://github.com/LineageOS/issues/issues/728> (duplicate closed as completed:
  <https://github.com/LineageOS/issues/issues/727>). Not RIL/IMS — audio HAL/fluence.
- **Qualcomm GSI VoLTE force flags** (khrj/volte-fix): `persist.dbg.allow_ims_off=1`, `persist.dbg.volte_avail_ovr=1`,
  `persist.dbg.vt_avail_ovr=1`, `persist.dbg.wfc_avail_ovr=1`, `persist.sys.phh.ims.caf=true` + IMS APK —
  <https://github.com/khrj/volte-fix>. Same flags are in sm6125-common `system.prop` (23.2); cosmetic/diagnostic.
- **PDC / MCFG carrier-profile activation** (Qualcomm modem, Xiaomi guide, mechanism applies to juniper's Nicobar
  modem): `setprop sys.usb.config diag,serial_cdev,rmnet,adb` → QPST PDC → load `MCFG_SW.MBN` from `NON-HLOS` →
  activate for SUB0/SUB1 — <https://xdaforums.com/t/guide-volte-vowifi-xiaomi-phone.4573331/>.
- **LineageOS sm6125-common 23.2 telephony setup** (source of the reference flags/package list):
  <https://github.com/LineageOS/android_device_xiaomi_sm6125-common/tree/lineage-23.2> and
  <https://github.com/LineageOS/android_device_xiaomi_ginkgo/tree/lineage-23.2>; its `init.class_main.sh` is
  functionally the same qcrild selection as juniper's (juniper adds `stop ril-daemon`/`vendor.ril-daemon` fallbacks,
  `vendor.ril-daemon2/3` legacy branches and the fake-battery stub).
- **Same-class QCOM LineageOS VoLTE failure** (non-SM6125, Redmi Note 7 lavender): VoLTE/IMS/MMI failures tied to
  missing IMS APNs — <https://gitlab.com/LineageOS/issues/android/-/issues/2924>.
- **AOSP android16-release sources** (reference): `hardware/interfaces/radio`,
  `hardware/interfaces/compatibility_matrices`, `frameworks/opt/telephony`, `system/libvintf`,
  `build/core/android_soong_config_vars.mk` — <https://android.googlesource.com/platform/hardware/interfaces/+/refs/heads/android16-release/>
  (and sibling projects).

## 10. References (local)

- `E:\wsl\stock\tree\vendor\etc\vintf\manifest.xml` — stock vendor manifest (radio 1.4/ISap 1.2/config 1.1, QTI HALs).
- `E:\wsl\stock\tree\vendor\etc\init\qcrild.rc`, `E:\wsl\stock\tree\vendor\bin\init.class_main.sh`,
  `E:\wsl\stock\tree\vendor\etc\init\hw\init.qcom.rc`, `E:\wsl\stock\tree\vendor\etc\init\hw\init.target.rc`.
- `E:\wsl\stock\tree\vendor\etc\init\{imsqmidaemon,imsdatadaemon,imsrcsd,ims_rtp_daemon}.rc`,
  `E:\wsl\stock\tree\vendor\bin\init.qti.ims.sh`.
- `device_tree_extracted\props\{vendor_build.prop,system_build.prop,getprop_root.txt}`,
  `device_tree_extracted\fstab\fstab.qcom`.
- `agents_out\_r3_telephony\{NON-HLOS.bin,fatls.py,updater-script}` (modem image, FAT lister, OTA script);
  `agents_out\_r3_telephony\ginkgo\` (LOS 23.2 reference downloads + AOSP files).
- WSL: `/root/stock/{vendor,system,product,csc}.img`; `/root/r3_13/bin/{qcrild,libril-qc-hal-qmi.so}`; `/root/r3_13/rc/`.
