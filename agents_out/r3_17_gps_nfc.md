# R3-17 — Stock GNSS (location) + NFC stacks, Vsmart Joy 4 `juniper` (SM6125) → crDroid 16 / Android 16

Host-only research (no adb). Date 2026-12-21. Every stock fact below was re-verified against the current stock images
(`/root/stock/{vendor,system,product}.img`, dumped via `debugfs` into `/root/r3_17/cur/`), the text tree
`E:\wsl\stock\tree\{vendor,system}` + `ls_vendor.txt`/`ls_system.txt`, the live-phone capture
`device_tree_extracted/props/getprop_root.txt` (stock Android 10, not TWRP), `root/dump/vmlinux.elf`,
`agents_out/_r3_kernel/dtbo_split/ov0.dump.txt`, and web/AOSP-16 sources (sources listed at the end).

## 0. Bottom line

| | GNSS / location | NFC |
|---|---|---|
| HAL | **HIDL** `android.hardware.gnss@2.0` `IGnss/default` (+ `1.1/default`, `1.0/gnss_vendor`) and `vendor.qti.gnss@3.0` `ILocHidlGnss/gnss_vendor` (1.2/2.1/3.0 declared). **No 2.1, no AIDL.** | **HIDL 1.2** `android.hardware.nfc@1.2::INfc/default` only, declared solely by `/odm/etc/vintf/manifest_nfc.xml` (ODM SKU manifest). No 1.0/1.1 entries, no AIDL. |
| Stack | Qualcomm QTI Android-10 location: `android.hardware.gnss@2.0-service-qti` + `loc_launcher` family (`xtra-daemon`, `xtwifi-*`, `lowi-server`, `slim_daemon`, `mlid`, `garden_app`) + `tloc_daemon` (TEE) | **Samsung S3NRN82** controller (LSI), **not NXP PN553/PN557**. Vendor HAL `android.hardware.nfc@1.2-service.sec` + `nfc_nci_sec.so`; kernel driver `sec_nfc` built-in (`/dev/sec-nfc`); stock system app `NfcSec` + `libnfc-sec.so` = Samsung fork of NXP libnfc-nci (not needed on A16). |
| Kernel | No GNSS driver — engine is in the MPSS modem; userspace talks QMI over QRTR/GLINK (`CONFIG_QRTR=y`, `QRTR_SMD=y`, `QCOM_QMI_HELPERS=y`, `QCOM_MDT_LOADER=y`, `QSEECom=y`) | `CONFIG_SEC_NFC=y`, `SEC_NFC_PRODUCT_N5=y`, `_IF_I2C`, `_GPIO_CLK`, `_LDO_EN`; `drivers/nfc/sec_nfc.c` family (misc device `/dev/sec-nfc`, I2C 0x27). `CONFIG_NFC=y`, `CONFIG_NFC_NQ` not set. |
| Android 16 | AOSP 16 `Gnss.cpp` still falls back to HIDL `IGnss_V2_1/V2_0/V1_1/V1_0` (AIDL tried first) | AOSP 16 `NfcAdaptation.cc` still loads HIDL `INfcV1_2 → V1_1 → V1_0` (AIDL only if none) |
| FCM gate | HIDL gnss `2.0-1` allowed at **FCM ≤ 7** (target-level 7); FCM 8/202404/202504/202604 are AIDL-only (gnss AIDL 2-6 at 202504) | HIDL nfc `1.2` allowed at **FCM ≤ 7**; FCM 8/202504+ AIDL-only (nfc AIDL 1-2 at 202504, `updatable-via-apex`) |
| Verdict | Drop-in if vendor stays (or blobs+VINTF fragments carried) and device manifest is `target-level="7"` (LOS 24 ginkgo does exactly this). No AIDL shim required. | Same; plus kernel must carry `sec_nfc` (absent from every public SM6125 tree — port the Samsung driver), and the SKU gating (`ro.boot.nfc=true` → `ro.boot.product.hardware.sku=nfc` → `/odm/etc/vintf/manifest_nfc.xml`) must survive. |

R3-02 reconciliation: its `sec_nfc` row is right that no SM6125 tree has the driver, and that NFC breaks without it. It is
**not** true that no public source exists: Samsung's `drivers/nfc/sec_nfc.c` is public in many Exynos kernel repos
(same function set as stock vmlinux; §2.1, §7).

---

## 1. GNSS stack (stock, verified on current images)

### 1.1 HAL and VINTF (what is declared)

Device manifest = `/vendor/manifest.xml` (legacy, 30960 B) **and** `/vendor/etc/vintf/manifest.xml` (33153 B) **and**
`/vendor/etc/vintf/manifest/*.xml` **and** the ODM manifest. Effective GNSS entries:

| source file | entries |
|---|---|
| `/vendor/manifest.xml` L292-329, `/vendor/etc/vintf/manifest.xml` L109-115, L469-495 | `android.hardware.gnss` 1.1 `IGnss/default` + fqname `@1.0::IGnss/gnss_vendor`; `vendor.qti.gnss` 1.2, 2.1, 3.0 `ILocHidlGnss/gnss_vendor` |
| `/vendor/etc/vintf/manifest/android.hardware.gnss@2.0-service-qti.xml` (1828 B) | `android.hardware.gnss`: `@1.0::IGnss/gnss_vendor`, `@1.1::IGnss/default`, **`@2.0::IGnss/default`** |
| `/vendor/etc/vintf/manifest/vendor.qti.gnss@3.0-service.xml` (634 B) | `vendor.qti.gnss`: `@1.2::ILocHidlGnss/gnss_vendor`, `@2.1::ILocHidlGnss/gnss_vendor`, `@3.0::ILocHidlGnss/gnss_vendor`; `android.hardware.gnss`: `@1.0::IGnss/gnss_vendor` |

Stock system compatibility matrix `system/system/etc/vintf/compatibility_matrix.device.xml` requires/accepts (all
`optional="true"`): `android.hardware.gnss` 1.0-1 + 2.0 for `IGnss/default` and `IGnss/gnss_vendor`;
`vendor.qti.gnss` 1.0-2, 2.0-1, 3.0 for `ILocHidlGnss/gnss_vendor`. (`compatibility_matrix.4.xml`: gnss 1.1/2.0 default.)
**There is no `android.hardware.gnss@2.1`** and no AIDL gnss on stock.

Service binary strings confirm: `android.hardware.gnss@2.0-service-qti` registers `IGnss 2.0` and `gnss_vendor`
(loads `vendor.qti.gnss@3.0-service.so`); `vendor.qti.gnss@3.0-service.so` registers `ILocHidlGnss/gnss_vendor`;
`android.hardware.gnss@2.0-impl-qti.so` exports `HIDL_FETCH_IGnss`, `getGnssInterface`, `getExtensionGnss*`
(batching, configuration 2.0, debug 2.0, geofencing, measurement 2.0, ni, AGnssRil) — i.e. the full IGnss 2.0 surface.

### 1.2 Binaries and libraries (vendor; `/vendor/lib` 32-bit copies exist too)

| path | size |
|---|---|
| `bin/hw/android.hardware.gnss@2.0-service-qti` | 11616 |
| `bin/loc_launcher` | 77560 |
| `bin/tloc_daemon` | 45712 |
| `bin/xtra-daemon` | 207488 |
| `bin/xtwifi-client` | 1204752 |
| `bin/xtwifi-inet-agent` | 105056 |
| `bin/lowi-server` | 642256 |
| `bin/slim_daemon` | 216440 |
| `bin/garden_app` | 129416 |
| `bin/mlid` | 54840 |
| `bin/qrtr-ns` (also `qrtr-cfg`, `qrtr-lookup`) | 20136 |
| `lib64/hw/android.hardware.gnss@2.0-impl-qti.so` | 322088 |
| `lib64/hw/vendor.qti.gnss@3.0-impl.so` | 447280 |
| `lib64/vendor.qti.gnss@3.0-service.so` | 15472 |
| `lib64/vendor.qti.gnss@{1.0,1.1,1.2,2.0,2.1,3.0}.so` | 1067472, 1060440, 284768, 189848, 877896, 305032 |
| `lib64/libgnss.so` / `libgnsspps.so` / `libgps.utils.so` | 255896 / 15400 / 166976 |
| `lib64/libizat_core.so` / `libizat_client_api.so` | 208288 / 172816 |
| `lib64/libloc_core.so` / `libloc_api_v02.so` / `libloc_socket.so` / `liblocation_api.so` / `liblocationservice.so` / `liblocationservice_glue.so` | 330280 / 308632 / 24736 / 106424 / 641824 / 36928 |
| `lib64/liblowi_client.so` / `liblowi_wifihal.so` | 333128 / 176560 |
| `lib64/libxtadapter.so` / `libdataitems.so` / `libgarden.so` / `libgarden_haltests_e2e.so` / `liblbs_core.so` / `libslimclient.so` / `libsynergy_loc_api.so` | 20016 / 225296 / 427344 / 511208 / 137712 / 123800 / 94032 |
| `lib64/libqmi*.so` (cci, csi, common_so, encdec, qmiservices, client_helper, client_qmux, csvt_srvc), `libqrtr.so`, `libQSEEComAPI.so`, `libminkdescriptor.so`, `libminksocket.so`, `libqti_vndfwk_detect.so` | present |

System / product side (already in stock system):
`system/priv-app/com.qualcomm.location/com.qualcomm.location.apk` (3178278) + odex, `system/priv-app/FusedLocation/FusedLocation.apk`,
`system/framework/{com.qti.location.sdk.jar 245430, izat.xt.srv.jar 15137, com.android.location.provider.jar}`,
`system/lib64/liblocationservice_jni.so` (289184), HIDL interface libs `system/lib64/android.hardware.gnss@{1.0,1.1,2.0}.so`
+ `measurement_corrections@1.0`, `visibility_control@1.0` (and `vndk-29/` copies), permissions
`system/etc/permissions/{com.qualcomm.location,com.qti.location.sdk,izat.xt.srv,privapp-permissions-com.qualcomm.location,com.android.location.provider}.xml`;
`product/lib64/vendor.qti.gnss@{1.0,1.1,1.2,2.0,2.1,3.0}.so` (1067392, 1060440, 284768, 189848, 877872, 305032).

### 1.3 Services / init rc

`/vendor/etc/init/android.hardware.gnss@2.0-service-qti.rc`:
```
service gnss_service /vendor/bin/hw/android.hardware.gnss@2.0-service-qti
    class hal
    user gps
    group system gps radio vendor_qti_diag
```
`/vendor/etc/init/tloc_daemon.rc`: `on post-fs-data mkdir /data/vendor/tloc 0700 system drmrpc`; `service vendor.tlocd /vendor/bin/tloc_daemon` (class late_start, user system, group drmrpc gps net_raw). Links `libQSEEComAPI`, `libloc_api_v02`, `libqsocket`, `libqrtr`, `libminkdescriptor` → TEE (QSEE) + modem.

`/vendor/etc/init/hw/init.qcom.rc`:
- `on boot`: `mkdir /data/vendor/location 0770 gps gps`, `/data/vendor/location/mq`, `/data/vendor/location/xtwifi`, `/dev/socket/location 0770 gps gps`, `/dev/socket/location/mq`, `/dev/socket/location/xtra` (L348-354)
- `service mlid /vendor/bin/mlid` (class late_start, user/group gps, socket `mlid stream 0666 gps gps`) (L773-777)
- `service loc_launcher /system/vendor/bin/loc_launcher` (class late_start, user gps, group gps) (L779-782) — forks/execs the izat processes and binds `/dev/socket/location/mq/location-mq-s` (verified string)

`init.target.rc` QCA1530/external GNSS hooks are commented out — everything is internal QTI (modem) GNSS.

### 1.4 Runtime data / socket dependencies (verified strings)

| item | where |
|---|---|
| `/dev/socket/location/socket_hal` | `libgnss.so` |
| `/dev/socket/location/xtra/socket_xtra` | `libgnss.so` |
| `/dev/socket/location/mq/location-mq-s` | `loc_launcher`, `liblocationservice.so` |
| `/data/vendor/location/`, `/data/vendor/location/{mq,xtwifi}` | created by `init.qcom.rc` (0770 gps:gps) |
| `/data/vendor/location/pcid.data`, `/data/vendor/location/nvparam.sqlite` | `libizat_core.so` (pcid/nvparam_mgr) |
| `/data/vendor/tloc/`, prop `persist.vendor.tloc.disable_periodic` | `tloc_daemon` |
| `/mnt/vendor/persist` (mounted from `by-name/persist`), `/vendor/firmware_mnt` (modem), `/vendor/dsp` | fstab.qcom; modem/QSEE storage, no explicit GNSS file under persist observed in strings |
| `/vendor/etc/izat.conf` | read by `loc_launcher` (process table) and izat libs |

### 1.5 Config files (`/vendor/etc/`)

| file | size | key values (non-comment lines) |
|---|---|---|
| `gps.conf` | 10251 | `NTP_SERVER=time.izatcloud.net`, `XTRA_CA_PATH=/usr/lib/ssl-1.1/certs` (note: that path does not exist on Android 10), `SUPL_VER=0x10000`, `CAPABILITIES=0x17`, `LPP_PROFILE=2`, `MODEM_TYPE=1`, `DEBUG_LEVEL=3`, `NMEA_PROVIDER=0`, `AGPS_CONFIG_INJECT=1`, `PPS_DEVICENAME=/dev/pps0`, `PROXY_APP_PACKAGE_NAME=com.google.android.carrierlocation`, `DR_SYNC_ENABLED=0` |
| `izat.conf` | 7923 | `IZAT_DEBUG_LEVEL=2`, `NLP_MODE=1`, `NLP_MODE_EMERGENCY=2`, `OSNLP_PACKAGE=com.google.android.gms`, `GTP_MODE=DISABLED`, `GTP_WAA=DISABLED`, `SAP=MODEM_DEFAULT`, `FREE_WIFI_SCAN_INJECT=BASIC`, `SUPL_WIFI=BASIC`, `IZAT_FEATURE_MASK=0xf303`, `VENDOR_ENHANCED_PROCESS=0`; process table: `lowi-server` ENABLED (groups gps wifi inet oem_2901), `xtwifi-inet-agent` ENABLED (inet gps), `xtwifi-client` ENABLED (wifi inet gps system oem_2904), `slim_daemon` ENABLED (gps oem_2901 can plugdev diag sensors), `xtra-daemon` ENABLED, `engine-service` … |
| `lowi.conf` | 872 | `LOWI_LOG_LEVEL=3`, `LOWI_USE_LOWI_LP=0` |
| `xtwifi.conf` | 3517 | `XT_SERVER_ROOT_URL=https://gtp1.izatcloud.net:443/uds/v2` (+ v3), cache `SIZE_BYTE_TOTAL_CACHE=5000000`, `DEBUG_GLOBAL_LOG_LEVEL=2` |
| `flp.conf` | 1929 | `BATCH_SIZE=20`, `OUTDOOR_TRIP_BATCH_SIZE=600`, `ALLOW_NETWORK_FIXES=0` |
| `sap.conf` | 6357 | SAP (sensor-assisted positioning) sensor config |
| `apdr.conf` | 5840 | APDR (dead reckoning) config |
| `xtra_root_cert.pem` | 1265 | XTRA cert (present in `ls_vendor.txt`; text tree skipped `.pem`) |
| `cacert_location.pem` | — | in `ls_vendor.txt` |
| `sec_config` | 13850 | **QMI IPC security config** (not NFC): service-ID whitelists, e.g. GPS service 16 → groups 1000:1021:1026, QDMA 75, LOWI 56 → 1021, QMI-SLIM 55 → 1021, sensor services 256-269 |
| `permissions/android.hardware.location.gps.xml` | — | `android.hardware.location`, `.network`, `.gps` features |
| `vintf/manifest/*.xml`, `vintf/manifest.xml` | | §1.1 |

### 1.6 SELinux (vendor, stock)

`vendor_file_contexts`: `/vendor/bin/hw/android.hardware.gnss@.*-service-qti` → `hal_gnss_qti_exec`; `.../bin/hw/android.hardware.gnss@[0-9]\.[0-9]-service` → `hal_gnss_default_exec`; `/data/vendor/location(/.*)?` → `location_data_file`; `/data/vendor/tloc` → `tlocd_data_file`; `/dev/socket/location(/.*)?` → `location_socket`; `/vendor/bin/xtwifi-*` → `location_exec`. `vendor_hwservice_contexts`: `vendor.qti.gnss::ILocHidlGnss` → `hal_gnss_hwservice`. `vendor_property_contexts`: `vendor.qti.izat.` → `location_prop`. `plat_sepolicy_vers` 29.0.

### 1.7 Kernel / modem path

Stock `config.gz`: `CONFIG_QRTR=y`, `CONFIG_QRTR_SMD=y`, `CONFIG_QCOM_QMI_HELPERS=y`, `CONFIG_QCOM_MDT_LOADER=y`, `CONFIG_QCOM_SCM=y`, `CONFIG_QSEECom=y`, `CONFIG_GNSS_SIRF` not set (no `/dev/gnss*` driver), `CONFIG_SENSORS_SSC=y`. Base DTB `07.dtb` has the `glink`/`mpss` IPCRTR node. GNSS algorithms run on the modem (MPSS, mounted at `/vendor/firmware_mnt`), accessed by `libqmi_cci`/`libqrtr` over GLINK/SMD; `tloc_daemon` talks to TEE (QSEE) and the modem.

### 1.8 Live stock phone state (`getprop_root.txt`)

`init.svc.gnss_service=running`, `init.svc.loc_launcher=running`, `init.svc.mlid=running`, `init.svc.vendor.tlocd=running`,
`persist.vendor.overlay.izat.optin=rro`.

---

## 2. NFC stack (stock, verified on current images)

### 2.1 Controller and kernel driver — Samsung S3NRN82 (not NXP)

- No NXP parts are live: `CONFIG_NFC=y`, `CONFIG_NFC_NQ` is **not set**; kernel has **`CONFIG_SEC_NFC=y`, `SEC_NFC_PRODUCT_N5=y`, `SEC_NFC_IF_I2C=y`, `SEC_NFC_GPIO_CLK=y`, `SEC_NFC_LDO_EN=y`** (stock `config.gz`; R3-02 §"Other").
- DTBO overlay fragment@25 (`ov0.dump.txt` L1914-1935): `sec-nfc@27 { compatible = "sec-nfc"; reg = <0x27>;
  sec-nfc,ven-gpio = <&tlmm 0x53 0>; sec-nfc,firm-gpio = <&tlmm 0x54 0>; sec-nfc,irq-gpio = <&tlmm 0x55 0>;
  sec-nfc,clk_req-gpio = <&tlmm 0x5f 0>; sec-nfc,ldo_en = <&tlmm 0x80 0>; sec-nfc,boot_nfc-gpio = <&tlmm 0x75 0>;
  interrupts = <0x55 0>; interrupt-names = "nfc_irq"; clocks = <... 0x5c>; clock-names = "OSC_NFC";
  pinctrl-names = "nfc_active","nfc_suspend"; }`. No eSE/NXP DT node anywhere in DTB/DTBO.
- Stock `vmlinux.elf` has the driver built-in (`__initcall_sec_nfc_init6`): `sec_nfc_i2c_probe`, `__sec_nfc_probe`,
  `sec_nfc_parse_dt`, `sec_nfc_open/close/read/write/poll/ioctl/set_mode`, `sec_nfc_irq_thread_fn`,
  `sec_nfc_i2c_irq_clear`, `sec_nfc_clk_ctl_enable/disable`, `sec_nfc_clk_irq_thread`, `sec_nfc_suspend/resume`,
  `sec_nfc_fops`, `sec_nfc_pm_ops`, `sec_nfc_driver`, `sec_nfc_id_table`; strings: `sec-nfc` (misc device name →
  `/dev/sec-nfc`), all DT property names above, `S3NRN82`, `failed to allocate memory for sec_nfc_info->buf`,
  `sec_nfc is busy`, `sec_nfc is not enabled`, `The phone have nfc` / `The phone no nfc` (boot_nfc GPIO probe result).
- Public source exists: Samsung `drivers/nfc/sec_nfc.c` (+ `include/linux/nfc/sec_nfc.h`), mirrored in many Exynos
  kernel repos (e.g. `GrifoDev/SuperKernel`, `ananjaser1211/Cronos_8890`, `flar2/starlte`, `TheGalaxyProject/tgpkernel-*`,
  `devhunter1/android_kernel_samsung_s5e8535`, `FlopKernel-Series/flop_s5e8825_kernel`). The copy pulled to
  `agents_out/_r3_gpsnfc/web/SuperKernel_sec_nfc.c` (1078 lines) contains the **same 13 function names** as stock
  vmlinux (checked one by one) and the same miscdevice design, but a different DT surface:
  `sec-nfc,ven-gpio`, `firm-gpio`, `irq-gpio`, `clk_req-gpio` (gated on `sec-nfc,nfc_ap_clk`),
  `sec-nfc,ldo_control` + regulator `sec-nfc,nfc_pvdd` — **no `ldo_en`, no `boot_nfc-gpio`, no `S3NRN82` table**.
  → Port = drop in Samsung `sec_nfc.c` + patch `sec_nfc_parse_dt`/probe for juniper's props (`sec-nfc,ldo_en`,
  `sec-nfc,boot_nfc-gpio`; treat `clk_req-gpio` as present without `nfc_ap_clk`; optional product string).
- `/vendor/ueventd.rc` has only NXP leftovers (`/dev/nfc-nci`, `/dev/nq-nci`, `/dev/assd` 0660 nfc:nfc).
  The real node `/dev/sec-nfc` is labelled in `vendor_file_contexts` L568 → `nfc_device` and chowned by init rc.

### 2.2 HAL, VINTF and SKU gating

- `/vendor/bin/hw/android.hardware.nfc@1.2-service.sec` (31264 B): HIDL `android.hardware.nfc@1.2::INfc/default`,
  registers as `secnfc@1.2-service`; strings: `SEC NFC HAL Service 1.2 is starting.`, `/dev/sec-nfc`,
  `/dev/sec-nfc isn't exist`, `nfc_hal_getVendorConfig` / `nfc_hal_getVendorConfig_1_2` (returns the Samsung vendor
  config to the framework), links only `android.hardware.nfc@1.0/1.1/1.2.so` + `nfc_nci_sec.so`.
- `/vendor/lib64/nfc_nci_sec.so` (112296 B; lib/ 91984): Samsung NCI HAL for the S3NRN82. Strings: `S3NRN82`,
  `sec_s3nrn`, `POWER_DRIVER`/`TRANS_DRIVER`=`/dev/sec-nfc`, `/vendor/etc/libnfc-sec-vendor.conf`,
  `/data/vendor/nfc/libnfc-nxpConfigState.bin`, `Product value in .conf differs from actual product`,
  `nfc.fw.rfreg_ver` (rfreg update check), firmware/rfreg filenames.
- **VINTF**: declared ONLY in the ODM manifest fragment `/odm/etc/vintf/manifest_nfc.xml` (311 B, stored in
  `vendor.img` as `odm/etc/vintf/manifest_nfc.xml`, also captured in `device_tree_extracted/configs/odm_vintf_manifest_nfc.xml`):
  `android.hardware.nfc` HIDL `1.2`, `INfc/default`. The `/vendor/manifest.xml` NFC block (android.hardware.nfc 1.2 +
  `vendor.nxp.hardware.nfc` 1.1 `INqNfc/default`) is **commented out** (`<!-- bug550150 wangyouxi.wt modify 20200512
  nfc bringup -->`, L190-211); `/vendor/etc/vintf/manifest.xml` and its fragments contain no NFC.
- **Gating chain**: bootloader cmdline has `androidboot.nfc=true` → `ro.boot.nfc=true` →
  `/vendor/etc/init/init.nfc.sec.rc`: `on init && property:ro.boot.nfc=true → setprop persist.hardware.sku nfc;
  setprop ro.boot.product.hardware.sku nfc` → VINTF loader looks for `/odm/etc/vintf/manifest_<sku>.xml`
  (= `manifest_nfc.xml`, per source.android.com "Manifests" and AOSP 16 libvintf `VintfObject.cpp` L386-428) and
  SystemConfig loads `/odm/etc/permissions/sku_<sku>/*` → `sku_nfc/{android.hardware.nfc.xml, android.hardware.nfc.hce.xml,
  android.hardware.nfc.hcef.xml, android.software.nfc.beam.xml}` (present in vendor.img under `odm/etc/permissions/sku_nfc/`).
- Note `ro.boot.hardware.nfc=false` (vendor prop, `vendor_nfcHW_prop`) — a leftover, not the gate; `ro.nfc.port=I2C`.
- `/vendor/etc/init/android.hardware.nfc@1.2-service.sec.rc`:
  `service nfc_hal_service /vendor/bin/hw/android.hardware.nfc@1.2-service.sec` (class hal, user nfc, group nfc, `disabled`),
  `on property:ro.boot.nfc=true → start nfc_hal_service`.
- `/vendor/etc/init/init.nfc.sec.rc`: post-fs-data `mkdir /data/nfc`, `chown nfc nfc /dev/sec-nfc` + `chmod 0770`,
  `chown nfc nfc /data/nfc` + `chmod 0770`.

### 2.3 Files (vendor / system)

| path | size | note |
|---|---|---|
| `vendor/bin/hw/android.hardware.nfc@1.2-service.sec` | 31264 | HIDL 1.2 HAL |
| `vendor/lib64/nfc_nci_sec.so` (+ `lib/` 91984) | 112296 | NCI HAL, S3NRN82 |
| `vendor/firmware/sec_s3nrn82_firmware.bin` | 151852 | main FW (`FW_FILE_NAME`) |
| `vendor/firmware/sec_s3nrn81_firmware.bin` | 119084 | alt FW (N81) |
| `vendor/etc/sec_s3nrn82_rfreg.bin` | 3056 | RF reg (`RF_FILE_NAME`) |
| `vendor/etc/sec_s3nrn81_rfreg.bin` | 2032 | alt RF reg |
| `vendor/etc/libnfc-sec-vendor.conf` | 978 | Samsung vendor config (below) |
| `vendor/etc/libnfc-nci.conf` | 3684 | standard libnfc-nci config (`NFA_STORAGE="/data/nfc"`, `POLLING_TECH_MASK=0x6F`, `P2P_LISTEN_TECH_MASK=0x44`, `UICC_LISTEN_TECH_MASK=0x07`, `SCREEN_OFF_POWER_STATE=1`, `NFA_MAX_EE_SUPPORTED=2`, `NFA_DM_DISC_DURATION_POLL=800`, `AID_MATCHING_MODE=0x01`, `OFFHOST_AID_ROUTE_PWR_STATE=0x3B`, `LEGACY_MIFARE_READER=1`, `PRESERVE_STORAGE=0x01`) |
| `vendor/etc/init/{android.hardware.nfc@1.2-service.sec.rc, init.nfc.sec.rc}` | 186 / 337 | §2.2 |
| `vendor/odm/etc/vintf/manifest_nfc.xml` | 311 | SKU manifest |
| `vendor/odm/etc/permissions/sku_nfc/*.xml` | 4 files | feature XMLs |
| `system/app/NfcSec/NfcSec.apk` | 2536158 | Samsung NFC app (not used on A16) |
| `system/lib64/libnfc-sec.so` (+ lib 839208) | 844960 | Samsung fork of NXP libnfc-nci (`vendor/samsung/nfc/system/nfc/src/...`, `S.L.S.I DTA Static Library`, `/data/nfc/nfaStorage.bin1`, `nfaStorage2.bin1`) |
| `system/lib64/libnfc_sec_jni.so` | 635296 | Samsung JNI |
| `system/lib64/android.hardware.nfc@{1.0,1.1,1.2}.so` (+ vndk-29) | 177336/191664/136736 | HIDL iface libs |
| `system/etc/mmi/layout/layout_nfc.xml` | 236 | MMI layout |
| no `nfcee_access.xml`, no `libnfc-nxp.conf`, no `nq-nci` binary | — | NXP leftovers only (manifest comment, init.qcom.rc entries) |

Dead leftovers in `init.qcom.rc` whose binaries are **absent** from vendor: `service nqnfcinfo /system/vendor/bin/nqnfcinfo`
(L434, oneshot) and `service esepmdaemon /system/vendor/bin/esepmdaemon` (L1006, class core, group nfc);
`vendor.qti.esepowermanager@1.0-service` + rc + `qti_esepowermanager_service` are running on stock but belong to QTI
eSE power (unused by the Samsung NFC path). No `vendor/lib64/hw/nfc*.so` — the HAL is a direct service, not an `hw/` module.

### 2.4 Config `libnfc-sec-vendor.conf` (key lines)

`NFA_POLL_BAIL_OUT_MODE=0`, `PRESENCE_CHECK_ALGORITHM=5`, `NFA_PROPRIETARY_CFG={00,81,82,80,8A,81,70,74,F4}`,
`DEFAULT_OFFHOST_ROUTE=0x03`, `OFFHOST_ROUTE_ESE={82}`, `OFFHOST_ROUTE_UICC={83}`, `DEFAULT_NFCF_ROUTE=0x03`,
`DEFAULT_SYS_CODE={FE:FF}`, `DEFAULT_ROUTE=0x03`, `OFF_HOST_SIM_PIPE_ID=0x06`, `ISO_DEP_MAX_TRANSCEIVE=261`,
`DEFAULT_ISODEP_ROUTE=0x83`, `DEFAULT_SIMSLOT=1`, `FW_CFG_CLK_SPEED=0x11`, `FW_BASE_ADDRESS=0x2000`, `WAKEUP_DELAY=20`,
`FW_DIR_PATH="/vendor/firmware"`, `FW_FILE_NAME="sec_s3nrn82_firmware.bin"`, `RF_DIR_PATH="/vendor/etc"`,
`RF_FILE_NAME="sec_s3nrn82_rfreg.bin"`, `POWER_DRIVER="/dev/sec-nfc"`, `TRANS_DRIVER="/dev/sec-nfc"`,
`TRACE_LEVEL=2`, `DATA_TRACE=2`, `SLEEP_TIMEOUT=1000`, `FW_UPDATE_MODE=0`.

### 2.5 eSE / TEE dependency

No eSE/NXP DT node, no `nfcee_access.xml`, no `libnfc-nxp.conf`. `sec_nfc` driver is self-contained (GPIO + I2C + clock
+ misc device); the HAL/lib do **not** link any TEE/QSEE library (links only `android.hardware.nfc@1.0/1.1/1.2.so`,
`libbase/liblog/libcutils/libutils/libhidl*`, `libchrome/libstatslog/libmetricslogger` on the system fork). eSE is only a
routing target in config (`OFFHOST_ROUTE_ESE={82}`, `NFA_MAX_EE_SUPPORTED=2`), so NFC works without TEE.

### 2.6 SELinux (vendor, stock)

`vendor_file_contexts`: `.../bin/hw/android.hardware.nfc@1.2-service.sec` → `hal_nfc_default_exec`; `/dev/sec-nfc` → `nfc_device`;
`/data/vendor/nfc` → `nfc_vendor_data_file`; `.../bin/nqnfcinfo` → `nqnfcinfo_exec` (dead). `vendor_hwservice_contexts`:
`android.hardware.nfc::INfc` → `hal_nfc_hwservice`, `vendor.nxp.hardware.nfc::INqNfc` (dead). `vendor_property_contexts`:
`ro.boot.hardware.nfc` → `vendor_nfcHW_prop`, `vendor.qti.nfc.` → `vendor_nfc_nq_prop`. `vendor/ueventd.rc` has no
`/dev/sec-nfc` rule (node created by `misc_register`, labelled by `vendor_file_contexts`, chowned in `init.nfc.sec.rc`).

### 2.7 Live stock state

`init.svc.nfc_hal_service=running`, `nfc.initialized=true`, `ro.boot.nfc=true`, `ro.boot.product.hardware.sku=nfc`,
`ro.nfc.port=I2C`, `init.svc.qti_esepowermanager_service=running`.

---

## 3. Android 16 (LineageOS 23.x / crDroid 16) requirements

### 3.1 Framework Compatibility Matrix levels (AOSP `android16-release`)

`hardware/interfaces/compatibility_matrices/compatibility_matrix.<level>.xml` (fetched; supported levels on Android 16
per source.android.com/docs/core/architecture/vintf/fcm: 6 = Android 12, **7 = Android 13**, 8 = Android 14,
202404 = Android 15, **202504 = Android 16**, 202604 = next):

| FCM level | `android.hardware.gnss` | `android.hardware.nfc` |
|---|---|---|
| 6 | HIDL `2.0-1` IGnss/default **and** AIDL IGnss/default | HIDL `1.2` INfc/default |
| **7** | HIDL `2.0-1` IGnss/default **and** AIDL IGnss v2 (default) | HIDL `1.2` INfc/default **and** AIDL INfc/default |
| 8 | **AIDL only**, versions 2-3 | **AIDL only**, `updatable-via-apex="true"` |
| 202504 | **AIDL only**, versions 2-6 | **AIDL only**, versions 1-2, `updatable-via-apex="true"` |
| 202604 | AIDL only, 2-6 | AIDL only, 1-2, updatable-via-apex |

Rules (same page): "Devices targeting lower FCM levels are implicitly allowed to use HALs listed in higher FCM levels,
as long as they are available in the branch." "The FCM level is equal to or newer than the Vendor API Level." A device
manifest declares its level via `target-level`; **juniper must use `target-level="7"`** (not 8/202504), exactly like
LineageOS 24 ginkgo's `common_manifest.xml` (`<manifest version="2.0" type="device" target-level="7">`, no gnss/nfc
entries there — its vendor blobs' `/vendor/etc/vintf/manifest/*.xml` fragments supply gnss, and `manifest_willow.xml`
supplies HIDL nfc 1.2 for the NFC SKU).

### 3.2 GNSS in AOSP 16 framework — HIDL 2.0/2.1 still supported

`frameworks/base/services/core/jni/gnss/Gnss.cpp` (`GnssHal::GnssHal()`, L131-169):
```
gnssHalAidl = waitForVintfService<IGnssAidl>();
if (gnssHalAidl != nullptr) { ... if (getInterfaceVersion() >= 2) return; }
gnssHal_V2_1 = IGnss_V2_1::getService();  if (...) { ... return; }
gnssHal_V2_0 = IGnss_V2_0::getService();  if (...) { ... return; }
gnssHal_V1_1 = IGnss_V1_1::getService();  if (...) { ... return; }
gnssHal      = IGnss_V1_0::getService();
```
→ AIDL is tried first; the stock HIDL `@2.0::IGnss/default` is picked up by the `IGnss_V2_0::getService()` step. No AIDL
GNSS shim needed. AIDL interfaces exist in `hardware/interfaces/gnss/aidl` (versions 1-6) for future use.

### 3.3 NFC in AOSP 16 (Mainline module `packages/modules/Nfc`, APEX `com.android.nfcservices`)

`libnfc-nci/src/adaptation/NfcAdaptation.cc` `InitializeHalDeviceContext()` (L862-887):
```
if (!use_aidl) mHal = mHal_1_1 = mHal_1_2 = INfcV1_2::getService();
if (!use_aidl && mHal_1_2 == nullptr) { mHal_1_1 = INfcV1_1::getService(); if (nullptr) mHal = INfc::getService(); }
if (mHal == nullptr) { binder = AServiceManager_waitForService("android.hardware.nfc.INfc/default");
                       mAidlHal = INfcAidl::fromBinder(binder); ... }
```
`libnfc-nci/src/Android.bp` `static_libs`: `android.hardware.nfc@1.0`, `@1.1`, `@1.2`, `android.hardware.nfc-V2-ndk`.
→ stock HIDL 1.2 HAL works with A16's NFC stack as-is; AIDL is the fallback when no HIDL service exists.

Config lookup in A16 (`libnfc-nci/src/adaptation/nfc_config.cc` L38-71): search dirs `/product/etc/`, `/odm/etc/`,
`/vendor/etc/`, `/system_ext/etc/`, `/etc/`, `/apex/com.android.nfcservices/etc/`; order:
1. `persist.nfc_cfg.config_file_name`; 2. `libnfc-nci-<ro.boot.product.hardware.sku>.conf`; 3. `libnfc-nci.conf`.
On juniper SKU=`nfc` → looks for `libnfc-nci-nfc.conf` (absent), then finds stock `/vendor/etc/libnfc-nci.conf`. OK.
The vendor config subset (NFA_PROPRIETARY_CFG, OFFHOST_ROUTE_*, DEFAULT_ROUTE, DEFAULT_ISODEP_ROUTE, pipe IDs,
ISO_DEP_MAX_TRANSCEIVE, PRESENCE_CHECK_ALGORITHM, NFA_POLL_BAIL_OUT_MODE, …) is fetched from the HIDL 1.2 HAL via
`getConfig()` (`NfcAdaptation.cc` L418-510) — i.e. from `libnfc-sec-vendor.conf` inside `nfc_nci_sec.so`.
A16 also uses `/data/vendor/nfc/libnfc-nci-update.conf` if present.

### 3.4 SKU mechanisms in A16 (must keep working)

- Manifest: VINTF loads `/odm/etc/vintf/manifest_<ro.boot.product.hardware.sku>.xml` first (A16 `system/libvintf/VintfObject.cpp`
  L386-428; source.android.com/docs/core/architecture/vintf/objects) → `manifest_nfc.xml`.
- Permissions: `SystemConfig.java` (android16-release L106-112, L707-733): `ro.boot.product.hardware.sku` → `/odm/etc/permissions/sku_<sku>`;
  `ro.boot.product.vendor.sku` → `/vendor/etc/permissions/sku_<sku>`; `ro.boot.hardware.sku` → `/product/etc/permissions/sku_<sku>`.
- `/odm` on stock: `vendor.img` contains `odm/…`; live phone shows `/odm/etc/vintf/manifest_nfc.xml` but `proc_mounts.txt`
  and `fstab.qcom` have **no `/odm` mount and no odm partition** (no `/odm` in `lpdump.txt`) — stock resolves `/odm`
  into vendor.img by a mechanism not captured (ramdisk init). AOSP 16 libvintf/SystemConfig use literal `/odm/...`
  paths. **If the new ROM does not provide `/odm`, the SKU manifest + permissions are not found** (see §5 R4).

---

## 4. Porting steps for crDroid 16 (Android 16) + 4.14 KernelSU kernel

### 4.0 Choose the vendor strategy first

- **Track A — keep stock `vendor.img` (recommended for first bring-up):** all HALs, firmware, configs, init rc,
  vendor sepolicy (VNDK 29), VINTF fragments and `odm/` content stay byte-identical. Only the system/product side is
  rebuilt. Nothing in §1–2 has to be recreated; risks are only framework-side (VINTF target-level, com.qualcomm.location
  compatibility, SELinux version of system policy vs vendor 29.0 policy).
- **Track B — rebuild vendor from blobs (ginkgo style):** re-list all files from §1.2–1.5, §2.3 in
  `proprietary-files.txt`; install `/vendor/etc/vintf/manifest/{android.hardware.gnss@2.0-service-qti.xml,
  vendor.qti.gnss@3.0-service.xml}`; install `odm/` files via `TARGET_COPY_OUT_ODM` (manifest_nfc.xml, permissions/sku_nfc/*)
  and the `init.nfc.sec.rc`/`android.hardware.nfc@1.2-service.sec.rc`; carry stock vendor sepolicy (precompiled
  `vendor_sepolicy.cil`/`plat_sepolicy_vers 29.0` + vendor_file/hwservice/property_contexts) or port the rules to
  the new vendor policy; `PRODUCT_SHIPPING_API_LEVEL := 29`; kernel built from our tree (below).

### 4.1 Device tree (crDroid/Lineage 23) — required pieces

- Device manifest: `target-level="7"`; keep/add the GNSS HIDL fqnames and HIDL nfc 1.2 (`@1.2::INfc/default`) — either
  by copying stock fragments (Track B) or inheriting them from stock vendor (Track A; no manifest work needed except
  target-level).
- NFC SKU: keep `ro.boot.nfc=true` path (bootloader cmdline already sets `androidboot.nfc=true`; unchanged).
  If `/odm` is not mapped: copy `manifest_nfc.xml` → `/vendor/etc/vintf/manifest/manifest_nfc.xml` (plus ensure
  `libvintf` sees the SKU property; it is set by stock `init.nfc.sec.rc` at `on init`) and `sku_nfc/*.xml` →
  `/vendor/etc/permissions/` unconditionally, or ship a real ODM partition (`TARGET_COPY_OUT_ODM` + fstab `odm`
  entry) — mirror ginkgo's `ODM_MANIFEST_SKUS`/`sku_willow` pattern.
- Permissions (system side, from stock system): `com.qualcomm.location`, `FusedLocation`, `com.qti.location.sdk.jar`,
  `izat.xt.srv.jar`, `liblocationservice_jni.so`, their permission XMLs, `android.hardware.location.gps.xml`
  (→ `/vendor/etc/permissions/`), and the overlay entries for `config_networkLocationProviderPackageName` /
  `config_fusedLocationProviderPackageName` = `com.qualcomm.location` (or drop QC location like LineageOS ginkgo did
  per issue #3196 and rely on AOSP network/fused providers — GNSS HAL still works).
- Copy to `/vendor/etc/`: `gps.conf`, `izat.conf`, `lowi.conf`, `xtwifi.conf`, `flp.conf`, `sap.conf`, `apdr.conf`,
  `xtra_root_cert.pem`, `cacert_location.pem`, `sec_config` (QMI IPC security whitelist, needed by `loc_launcher`
  children), plus NFC `libnfc-nci.conf`, `libnfc-sec-vendor.conf`, `sec_s3nrn82_rfreg.bin`, `sec_s3nrn81_rfreg.bin`
  and `/vendor/firmware/sec_s3nrn8{1,2}_firmware.bin`. Do **not** add a `libnfc-nci-nfc.conf` (A16 would prefer it).
- Do **not** include the Samsung system-side NFC stack (`NfcSec.apk`, `libnfc-sec.so`, `libnfc_sec_jni.so`); use AOSP 16
  `NfcNci` from `packages/modules/Nfc` (APEX). Keep `NfcNci` enabled: `PRODUCT_PACKAGES += NfcNci` / apex handled by
  the module; the stock `sku_nfc` feature XMLs stay as-is.
- NFC `nqnfcinfo` / `esepmdaemon` services in stock `init.qcom.rc` point to binaries that do not exist in stock
  vendor — harmless; `vendor.qti.esepowermanager@1.0-service` is unrelated (QTI eSE) and can stay.
- Kernel defconfig: keep `CONFIG_QRTR=y`, `CONFIG_QRTR_SMD=y`, `CONFIG_QCOM_QMI_HELPERS=y`, `CONFIG_QCOM_MDT_LOADER=y`,
  `CONFIG_QCOM_SCM=y`, `QSEECom=y`, `CONFIG_SENSORS_SSC=y`; GNSS needs no new driver. Verify modem firmware
  partition mounted at `/vendor/firmware_mnt` (stock fstab) and ADSP/dsp at `/vendor/dsp`.
- Kernel NFC: add `drivers/nfc/sec_nfc.c` (+ `include/linux/nfc/sec_nfc.h`) from the Samsung Exynos tree; Kconfig
  `SEC_NFC`, `SEC_NFC_PRODUCT_N5`, `SEC_NFC_IF_I2C`, `SEC_NFC_GPIO_CLK`, `SEC_NFC_LDO_EN`; patch DT parsing for
  juniper DTBO (`ven-gpio` 0x53, `firm-gpio` 0x54, `irq-gpio` 0x55, `clk_req-gpio` 0x5f, `ldo_en` 0x80, `boot_nfc-gpio` 0x75,
  `OSC_NFC` clock, `nfc_irq`, pinctrl `nfc_active/suspend`); the `sec-nfc@27` node is in the **DTBO** overlay
  (fragment@25) — keep stock DTBO or the juniper overlays; verify driver binds (kernel log "The phone have nfc").
  No exported-symbol/CRC dependency on other modules (driver is built-in in stock; `Module.symvers.juniper` has no
  sec_nfc exports).
- SELinux: with stock vendor sepolicy nothing to add; with rebuilt vendor, port `hal_nfc_default_exec`, `hal_gnss_qti_exec`,
  `nfc_device` (/dev/sec-nfc), `location_socket`, `location_data_file`, `tlocd_data_file`, `hal_nfc_hwservice`,
  `hal_gnss_hwservice`, `location_prop`, `vendor_nfcHW_prop`, and init/servicemanager rules for `nfc_hal_service`,
  `gnss_service`, `loc_launcher`, `vendor.tlocd`.

### 4.2 Verification checklist (host-side before flashing; on-device after, by others)

1. `vintf` manifest check: `checkvintf` / `lshal` shows `android.hardware.gnss@2.0::IGnss/default`,
   `vendor.qti.gnss@3.0::ILocHidlGnss/gnss_vendor`, `android.hardware.nfc@1.2::INfc/default`.
2. `getprop ro.boot.product.hardware.sku` = `nfc`, `init.svc.nfc_hal_service` = running, `/dev/sec-nfc` present 0770 nfc:nfc.
3. `init.svc.gnss_service`, `loc_launcher`, `mlid`, `vendor.tlocd` running; `/dev/socket/location/*` exist.
4. GNSS: `GPSTest`/`gpslocation` fix; `dumpsys location` shows provider; NFC: `NfcNci` reads tag / `nfclog`.
5. No avc denials for `hal_nfc_default`, `hal_gnss_qti`, `location`, `tlocd`.

---

## 5. Risks

- **R1 — `sec_nfc` missing in the KernelSU kernel** → NFC dead (no NXP fallback: `CONFIG_NFC_NQ` unset, no nq-nci DT
  node). Port effort is moderate (public Samsung driver + DT parse patch), but stock DT properties (`ldo_en`,
  `boot_nfc-gpio`) differ from public code — must test that probe gets past `boot_nfc` and `/dev/sec-nfc` appears.
- **R2 — device manifest target-level** must be ≤ 7; a 202504/202604 (Android 16 launch) matrix forces AIDL gnss/nfc.
  Using `target-level="7"` is the LOS 24 ginkgo-proven route; keep it.
- **R3 — mainline NFC module updates**: A16 NFC (APEX `com.android.nfcservices`) is updatable; a future module update
  could drop HIDL 1.2 support. Current android16-release still supports it; pin/verify on updates.
- **R4 — `/odm` resolution**: stock has ODM files in vendor.img and no odm partition; AOSP 16 reads `/odm/...` literally.
  Without `/odm` mapping (symlink or real partition), `manifest_nfc.xml` + `sku_nfc` permissions are ignored → NFC not
  exposed. Mitigate by placing the fragment/permissions on a path that exists, or keep a `/odm` link.
- **R5 — `init.nfc.sec.rc` sets `ro.boot.product.hardware.sku` from vendor init at `on init`**: verification needed on
  A16 (SELinux `bootloader_prop` write from init rc). Stock did it; if A16 blocks it, set `androidboot.product.hardware.sku=nfc`
  via bootconfig/cmdline or sed the property earlier. `ro.boot.hardware.nfc=false` is a red herring.
- **R6 — QC location blobs vs A16 framework**: `com.qualcomm.location`/`izat.xt.srv.jar` are Android-10 system jars
  linked against framework internals; ginkgo kept QC location through LOS 18/22 but issue #3196 notes it blocks
  alternative network providers. Budget for either (a) porting overlays + privapp permissions, or (b) dropping QC
  location and using AOSP fused provider (GNSS alone still works).
- **R7 — missing `gps.conf`/configs in build** is a real, recurring ginkgo failure mode (XDA 2026: gps.conf missing
  in LOS 23.0 nightly; 2020 guide: push gps.conf). Ensure §4.1 copy list is in the device tree, not only in blobs.
- **R8 — `gps.conf` `XTRA_CA_PATH=/usr/lib/ssl-1.1/certs`** is a dead path; XTRA cert lives at `/vendor/etc/xtra_root_cert.pem`.
  Harmless (XTRA download may fail → slower cold fix without network).
- **R9 — vendor sepolicy/VNDK**: Track B must ship VNDK 29 vendor policy (plat_sepolicy_vers 29.0) or the old vendor
  rc/property contexts break; `hal_gnss_qti_exec` etc. labels are stock-vendor specific.
- **R10 — KernelSU/4.14 track**: `sec_nfc` is built-in stock, so only in-tree builds (Track A/B kernel) keep it — a
  GKI-style or ginkgo-only kernel loses NFC. GNSS unaffected by kernel choice as long as QRTR/QMI/modem stack and stock
  DT (glink/mpss IPCRTR) are kept.

---

## 6. Known SM6125 (ginkgo/willow, trinket) issues from the web

- **ginkgo/willow is the SM6125 reference for LOS 23.x/24 (Android 16)**: `LineageOS/android_device_xiaomi_ginkgo` +
  `sm6125-common` (read: common `manifest.xml` `target-level="7"`; `device.mk`: `ODM_MANIFEST_SKUS += willow`,
  `ODM_MANIFEST_WILLOW_FILES := manifest_willow.xml`, `PRODUCT_PACKAGES += android.hardware.nfc@1.2-service`,
  copies `nfc/libnfc-nci.conf` + `libnfc-nxp.conf`; `common_proprietary-files.txt` L273-324: gnss `@2.1-service-qti`,
  `vendor.qti.gnss@4.0`, `gps.conf/izat.conf/lowi.conf` …). Note: ginkgo's vendor base is **Android 11** (XDA LOS 22.2
  thread: "Installation guide says A11, latest you can get"), i.e. gnss 2.1 + vendor.qti.gnss 4.0 — juniper stock is
  Android 10 (gnss 2.0, vendor.qti.gnss 3.0), one step older but covered by FCM 7 (`gnss 2.0-1`).
- **GPS working in HAL but dropping in apps on LOS 23.0 (Android 16) ginkgo** — XDA thread 4780311 (Feb 2026): GPSTest
  locks 16+ satellites in 3 s, Maps/WhatsApp lose fix; reporter found **`gps.conf` completely missing** from
  `/vendor/etc` and pushed a standard QCOM one (no fix for the app drop reported). Anecdotal; the missing-config part
  matches the 2020 Reddit r/MicroG guide "How to fix GPS on Redmi Note 8 (ginkgo) on LineageOS" (push `gps.conf`).
- **QC location dependency on ginkgo**: LineageOS issue #3196 "ginkgo: Drop QC location support" — ginkgo shipped
  `com.qualcomm.location` as the only network/fused provider (`config_networkLocationProviderPackageName` etc.),
  blocking UnifiedNlp. Juniper stock has the same model (`com.qualcomm.location` priv-app).
- **NFC on SM6125**: ginkgo (Redmi Note 8) has no NFC; willow (Note 8T) uses **NXP** (nq-nci + `android.hardware.nfc@1.2-service`
  + `libnfc-nxp.conf`, `sku_willow`). No public SM6125 device uses Samsung S3NRN82 → no ready-made juniper-like NFC
  device tree; the ginkgo willow NFC plumbing (SKU manifest + sku perms + HIDL 1.2) is the template, the controller
  stack is not.
- **S3NRN82 is a Samsung LSI NFC controller** (CVE-2023-36482 lists S3NRN4V/S3NSN4V/S3NSEN4/SEN82AB/S3NRN82; nfcgate
  compatibility table: Galaxy S8+ = Samsung S3NRN82; pr0misc/Samsung_S3NRN82_Research: tested on Galaxy S10 Exynos
  S3NRN82). Public Samsung kernel `drivers/nfc/sec_nfc.c` sources exist (see §2.1); no SM6125/trinket integration found.

---

## 7. Sources

Stock (all under `C:/Users/Ignat/Downloads/Experiment/vsmart/` unless noted):
- `device_tree_extracted/props/getprop_root.txt`, `partitions/{proc_mounts.txt,proc_cmdline.txt,lpdump.txt}`, `fstab/fstab.qcom`,
  `configs/{vintf_ls.txt,odm_vintf_manifest_nfc.xml,vendor_vintf_manifest.xml,vendor_vintf_compatibility_matrix.xml,vendor_ueventd.rc}`.
- `agents_out/_r3_phone/{juniper_config.txt, …}` (kernel config.gz greps); `root/dump/vmlinux.elf` (symtab/strings);
  `agents_out/_r3_kernel/dtbo_split/ov0.dump.txt` L1914-1935; `agents_out/r3_02_sm6125_kernel.md` (sec_nfc mention).
- WSL `/root/stock/*.img` (current) → dumped `/root/r3_17/cur/*`; text tree `E:\wsl\stock\tree\{vendor,system}` +
  `ls_vendor.txt` / `ls_system.txt` / `ls_product.txt` (sizes in §1–2).
- Scratch web copies `agents_out/_r3_gpsnfc/web/`: `Gnss.cpp`, `NfcAdaptation.cc`, `Android.bp`, `nfc_config.cc`,
  `VintfObject.cpp`, `constants-private.h`, `init.rc`, `SuperKernel_sec_nfc.c`.

AOSP 16 (`refs/heads/android16-release`):
- `platform/frameworks/base/services/core/jni/gnss/Gnss.cpp` (L131-169)
- `platform/packages/modules/Nfc/libnfc-nci/src/adaptation/{NfcAdaptation.cc (L849-905), nfc_config.cc (L38-71)}`, `.../src/Android.bp` (L35-40)
- `platform/hardware/interfaces/compatibility_matrices/compatibility_matrix.{6,7,8,202504,202604}.xml`
- `platform/system/libvintf/{VintfObject.cpp (L386-428), constants-private.h}`
- `platform/frameworks/base/services/core/java/com/android/server/SystemConfig.java` (L106-112, L707-733)
- `platform/system/core/rootdir/init.rc`; `platform/system/sepolicy/private/property_contexts` (L1040-1053)

Web:
- source.android.com/docs/core/architecture/vintf/fcm (FCM lifecycle: supported levels on Android 16; "Devices targeting
  lower FCM levels are implicitly allowed to use HALs listed in higher FCM levels…")
- source.android.com/docs/core/architecture/vintf/objects (ODM manifest order: SKU → `/odm/etc/vintf/manifest_SKU.xml`)
- xdaforums.com/t/...4780311 (LOS 23.0 ginkgo GPS-in-apps drops, missing gps.conf); xdaforums.com/t/...4743145 (LOS 22.2
  ginkgo, A11 firmware base); gitlab.com/LineageOS/issues/android/-/issues/3196 (ginkgo QC location); reddit r/MicroG
  lfd9wr (ginkgo gps.conf guide, snippet only — reddit fetch blocked 403).
- github.com/LineageOS/android_device_xiaomi_ginkgo + `android_device_xiaomi_sm6125-common` (snapshots in
  `/root/r3_17/web/ginkgo/`).
- github.com/GrifoDev/SuperKernel `drivers/nfc/sec_nfc.c` (and ananjaser1211/Cronos_8890, flar2/starlte,
  TheGalaxyProject/tgpkernel-*, FlopKernel-Series/flop_s5e8825_kernel, devhunter1/android_kernel_samsung_s5e8535);
  github.com/pr0misc/Samsung_S3NRN82_Research; github.com/nfcgate/nfcgate `doc/Compatibility.md`; CVE-2023-36482.





