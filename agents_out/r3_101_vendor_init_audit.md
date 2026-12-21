# R3-101 — Stock vendor init scripts & services audit (for crDroid 16 device tree)

Status: DONE (2026-12-21). Host-only audit (phone stuck — no adb); read-only for
`device_tree_crdroid16/` (R3-85 had created `device/vsmart/juniper/rootdir/etc/init.juniper.rc` +
`rootdir/Android.bp` by the time of writing; nothing here edits it).
Scope: stock A5 vendor init (`E:\wsl\stock\tree\vendor\etc\init` top-level 82 rc + `hw/` 5 rc,
`vendor/bin/*.sh`) against Android 16 / crDroid 16 (LineageOS 23.2) with vendor v29 (VNDK 29).

Evidence base (details §5): r3_04 §3.3 table (206 stanzas), r3_06 (sepolicy), r3_50 (csc/odm),
r3_65 §4.3 (media/DRM rc), r3_93 (vsm), r3_94 (kernel); stock images re-verified via debugfs
(`/root/stock/{system,vendor}.img` in WSL Debian); A16 init sources at
`agents_out/_r3_vndk29/system_core.a16/init/`; A16 build `build.a16/core/Makefile`;
LOS 23.2 reference `agents_out/_r3_78/clones/los_sm6125-common_23.2/rootdir/etc/`
(its own `init.qcom.rc`/`init.target.rc` on A16) and `los_ginkgo_23.2/rootdir/etc/`.

## 0. TL;DR — decisions for the crDroid 16 device tree

| # | Finding | Action |
|---|---|---|
| T1 | Stock vendor rc parses under A16 init mostly unchanged: 206 service stanzas (82 top-level rc files + 5 `hw/` files), 384 `on` blocks. `&&` and `*` triggers are supported (action_parser.cpp:94-129, action.cpp:194-203) — no rewrite needed. | ship stock rc as blobs, patch 4 files (§4.2) |
| T2 | A16 init gates **property triggers in vendor rc**: `IsActionableProperty()` (action_parser.cpp:39-59,73-75) allows partner prefixes (`init.svc.vendor.`, `ro.vendor.`, `persist.vendor.`, `vendor.`, `init.svc.odm.`, `ro.odm.`, `persist.odm.`, `odm.`, `ro.boot.`) and otherwise requires `CanReadProperty(vendor_init, prop)` = `selinux_check_access(vendor_init, <prop type>, file, read)` (property_service.cpp:153-167). A rejected trigger drops the whole `on` block: `ParseTriggers() failed: unexported property trigger found: <prop>`. Stock uses 32 non-partner trigger props (529 occurrences) — §2.3. | keep; if a block is rejected it is a `dmesg` grep away; patch list §3.1 |
| T3 | `init.svc.hwcomposer-2-1` trigger (hw/init.target.rc:460-467) never matched even in stock (service is `vendor.hwcomposer-2-3`) → `ppd` never started; non-partner form. | delete blocks (ppd binary is also missing) |
| T4 | `/system/vendor` dependency (r3_04 §5.3, 38 stanzas) is **resolved by the A16 build**: `build/core/Makefile:3412-3417` creates `/system/vendor -> /vendor` compatibility symlink in the system image whenever `BOARD_USES_VENDORIMAGE` is set (`create-partition-compat-symlink`, Makefile:3284-3303). `/odm/* -> /vendor/odm/*` likewise (create_root_structure.mk:75-96). | no rc edits, no extra symlink |
| T5 | 45 stanzas (33 unique binaries) exec a path that does not exist in the stock images at all (verified on system.img/vendor.img) — legacy/factory/diag. | disable list §1.9/§4.3 |
| T6 | `exec_start wait_for_keymaster` (hw/init.target.rc:78,100) is a **system** service (`/system/etc/init/wait_for_keymaster.rc` in stock; A16 AOSP still ships it) — not a vendor service; fine if present in crDroid 16, else drop. `start vold`/`start adbd` are system services (exist in A16). | no change expected |
| T7 | `ro.*`/system setprop in vendor rc: `ro.sf.lcd_density` (init.qcom.rc:1025), `ro.boot.serialno`/`ro.serialno` (:1130-1131), `ro.telephony.call_ring.multiple` (:163), `ro.opengles.version` (:1087), `ro.radio.noril` (:1049), `rild.libpath` (:1046) — ro props are write-once (property_service.cpp:406-408); Vsmart serialno block :1118-1133 is an OEM patch that mostly no-ops. | patch list §3.3 |
| T8 | vendor_init permission surface under stock vendor CIL + A16 plat + mapping/29.0 (R3-06 Test A passes, no neverallow with `-N`): `vendor_sepolicy.cil:4670-4700,6273-6294` grant `vendor_init_29_0` set on `system_prop`, `exported_system_prop`, `config_prop`, `vendor_usb_prop`, `vendor_audio_prop`, `vendor_radio_prop`, `vendor_display_prop`, `vendor_gralloc_prop`, `vendor_gpu_prop`, `public_vendor_default_prop`, `sensors_prop`, `vendor_bluetooth_prop`, `vendor_per_mgr_prop`, `vold_prop`, `vendor_hvdcp_opti_prop`, `vendor_sys_video_prop`, `vendor_wigig_prop`, `vendor_qspm_prop`, `vendor_mpctl_prop`, `vendor_disable_spu_prop`; read on `default_prop`, `system_prop`, `config_prop`, the same vendor_* props. Source-built vendor sepolicy (R3-06 Option A) enforces neverallows — then `vendor_init.te` must carry these. | §3.5 |
| T9 | Vsmart/vsm: only sysfs `chown/chmod` in hw/init.target.rc:159-172 (tsp doubletap/ic info + oeminfo buyer_code) and the serialno block init.qcom.rc:1118-1133. No vsm service exists. R3-93 stub driver (`vsm_oeminfo.c` + stock `synaptics_tcm` vsm_sysfs) provides the nodes; ginkgo kernel UFS path is `4804000.ufshc` (stock `1d84000.ufshc`) — stub has `vsm,oeminfo-path` property. | keep chown lines; see §3.8 |
| T10 | Stock `hw/init.qcom.factory.rc` (22 stanzas: fastmmi, mmid, mmi_diag, 19× `vendor.audio_tc*`) is imported from init.qcom.rc:31. | ship empty override file (§4.2) |
| T11 | Recommended minimal set: stock blobs + 4 patched rc + 1 emptied rc (factory) + `init.juniper.rc` (already in R3-85 tree). | §4 |
| T12 | Stock system/product rc that drove vendor services (`init.vsmlogger.rc`, `perfservice.rc`, `wfdservice.rc`, `init.qcom.display.rc`, `sigma_miracast`, `product/etc/init/dpmd.rc`, `audioserver.rc` restart hook) disappear with the A16 system image; none is required (A16 AOSP audioserver.rc / drmserver.rc take over). | do not port |

---

## 1. Inventory of vendor rc files and services

### 1.1 Stock init chain and counts

- A16 system `init.rc:10` imports `/vendor/etc/init/hw/init.${ro.hardware}.rc` → `ro.hardware=qcom` → **`hw/init.qcom.rc`** (same line as stock A10 `system/init.rc`). It is imported *before* the system `on early-init` action (init.rc:15), so vendor `on early-init` blocks queue first — same order as stock.
- `hw/init.qcom.rc:28-32` imports, in order: `init.qcom.usb.rc`, `init.msm.usb.configfs.rc`, `init.target.rc`, `init.qcom.factory.rc`, `init.qcom.test.rc` (**absent** in stock `hw/` — a missing import is tolerated, do not "fix").
- After `init.rc` finishes, init parses `/vendor/etc/init/*.rc` (82 files, 84 stanzas; `hw/` is a subdir, not re-read).
- Totals: **206 service stanzas** (84 top-level + 122 `hw/`), **199 unique** names (7 duplicates: 2 `override`, 5 plain — §1.7), **384 `on` blocks** (51 top-level + 333 `hw/`), 104 `disabled`, 78 `oneshot`, 41 `interface` lines. Owners: system 84, root 33, none 22, audio 19, radio 16, wifi 10, media 8, bluetooth 3, gps 3… Classes: main 55, late_start 46, hal 43, none 28, core 25, early_hal 5, "hal animation" 3, charger 1. Phone runtime: 91 running, 11 stopped, 104 never started (r3_04 §3.1).
- Stock **system** side already coexists with generic AOSP USB rc: stock `system/etc/init/` has `init.usb.rc` etc.; A16 `init.rc:8,11` imports `/system/etc/init/hw/init.usb.rc` + `init.usb.configfs.rc` *after* the vendor rc (line 10) → vendor `on property:sys.usb.config=…` blocks queue before the AOSP generic ones; identical to stock A10 behaviour.

### 1.2 Classification legend

- **a** — HAL / core vendor service that A16 needs and that works with stock vendor blobs (keep, start as stock).
- **b** — legacy / superseded / broken: A10-only, replaced by an AOSP-built module under the R3-65 plan (target-level 7), or the binary does not exist in the stock image → disable/drop (unless a note says otherwise).
- **c** — OEM / factory / diag / telemetry / Vsmart-Wingtech bloat → disable.
- **(d)** suffix — stanza or its trigger block must be edited for crDroid 16 (see §3; summarised in §1.6).
- Columns: `rc:line` = stanza start in `vendor/etc/init/<rc>`; `user:group · class`; `flags` = D(disabled)/O(oneshot); `trigger` = the `on` block(s) that start/enable it (trimmed), `class … (auto)` = started by its class, `interface_start` = started by hwservicemanager when a client asks for the declared `interface`; `run` = phone `init.svc.*` state (`?` = absent from dump).

### 1.3 Category (a) — keep (A16-compatible core)

| service | rc:line | binary (args) | user:group · class | flags | trigger | interface | run | note |
|---|---|---|---|---|---|---|---|---|
| `vendor.atrace-hal-1-0` | android.hardware.atrace@1.0-service.rc:9 | `/vendor/bin/hw/android.hardware.atrace@1.0-service` | system:system · early_hal | — | interface_start | android.hardware.atrace@1.0::IAtraceDevice default | running |  |
| `vendor.audio-hal-2-0` | android.hardware.audio@2.0-service.rc:1 | `/vendor/bin/hw/android.hardware.audio@2.0-service` | audioserver:audio camera drmrpc inet media mediadrm net_bt net_bt_admin net_bw_acct wakelock · hal | O | interface_start | android.hardware.audio@5.0::IDevicesFactory default ; android.hardware.audio@4.0::IDevic… | running | hw override (oem_2901, SYS_NICE) |
| `vendor.fps_hal` | android.hardware.biometrics.fingerprint@2.1-service.rc:1 | `/vendor/bin/hw/android.hardware.biometrics.fingerprint@2.1-service` | system:system input uhid · late_start | — | class late_start (auto) | — | running |  |
| `vendor.bluetooth-1-0-qti` | android.hardware.bluetooth@1.0-service-qti.rc:1 | `/vendor/bin/hw/android.hardware.bluetooth@1.0-service-qti` | bluetooth:bluetooth system wakelock oem_2901 · hal | — | class hal (auto) | — | running |  |
| `vendor.camera-provider-2-4` | android.hardware.camera.provider@2.4-service.rc:1 | `/vendor/bin/hw/android.hardware.camera.provider@2.4-service` | cameraserver:audio camera input drmrpc · hal | — | interface_start | android.hardware.camera.provider@2.4::ICameraProvider legacy/0 | running | R3-65 D4: built AIDL provider |
| `vendor.drm-widevine-hal-1-2 (d)` | android.hardware.drm@1.2-service.widevine.rc:12 | `/vendor/bin/hw/android.hardware.drm@1.2-service.widevine` | media:media mediadrm drmrpc system · hal | — | interface_start | android.hardware.drm@1.0::ICryptoFactory widevine ; android.hardware.drm@1.0::IDrmFactor… | running | patch rc §3.9 P12 |
| `gatekeeper-1-0` | android.hardware.gatekeeper@1.0-service-qti.rc:1 | `/vendor/bin/hw/android.hardware.gatekeeper@1.0-service-qti` | system:system · early_hal | — | class early_hal (auto) | — | running |  |
| `gnss_service` | android.hardware.gnss@2.0-service-qti.rc:1 | `/vendor/bin/hw/android.hardware.gnss@2.0-service-qti` | gps:system gps radio vendor_qti_diag · hal | — | class hal (auto) | — | running |  |
| `health-hal-2-0` | android.hardware.health@2.0-service.rc:1 | `/vendor/bin/hw/android.hardware.health@2.0-service` | system:system · hal | — | class hal (auto) | — | running | R3-90 (HIDL 2.0, not 2.1) |
| `keymaster-4-0` | android.hardware.keymaster@4.0-service-qti.rc:4 | `/vendor/bin/hw/android.hardware.keymaster@4.0-service-qti` | system:system drmrpc · early_hal | — | on init | — | running |  |
| `vendor.light-hal-2-0` | android.hardware.light@2.0-service.rc:1 | `/vendor/bin/hw/android.hardware.light@2.0-service` | system:system · hal | — | interface_start | android.hardware.light@2.0::ILight default | running |  |
| `vendor.media.omx` | android.hardware.media.omx@1.0-service.rc:1 | `/vendor/bin/hw/android.hardware.media.omx@1.0-service` | mediacodec:camera drmrpc mediadrm audio · main | — | class main (auto) | — | running |  |
| `vendor.memtrack-hal-1-0` | android.hardware.memtrack@1.0-service.rc:1 | `/vendor/bin/hw/android.hardware.memtrack@1.0-service` | system:system · hal | — | class hal (auto) | — | running |  |
| `neuralnetworks_hal_service` | android.hardware.neuralnetworks@1.2-service-qti.rc:6 | `/vendor/bin/hw/android.hardware.neuralnetworks@1.2-service-qti` | system:system · hal | — | class hal (auto) | — | running |  |
| `nfc_hal_service` | android.hardware.nfc@1.2-service.sec.rc:1 | `/vendor/bin/hw/android.hardware.nfc@1.2-service.sec` | nfc:nfc · hal | D | ro.boot.nfc=true | — | running | SKU gate ro.boot.nfc |
| `vendor.power-hal-1-0` | android.hardware.power@1.0-service.rc:1 | `/vendor/bin/hw/android.hardware.power@1.0-service` | system:system · hal | — | class hal (auto) | — | running |  |
| `vendor.sensors-hal-1-0` | android.hardware.sensors@1.0-service.rc:1 | `/vendor/bin/hw/android.hardware.sensors@1.0-service` | system:system wakelock uhid input · hal | — | class hal (auto) | — | running |  |
| `vendor.thermal-hal-1-0` | android.hardware.thermal@1.0-service.rc:1 | `/vendor/bin/hw/android.hardware.thermal@1.0-service` | system:system · hal | — | class hal (auto) | — | running | R3-90 |
| `vendor.usb-hal-1-0` | android.hardware.usb@1.0-service.rc:1 | `/vendor/bin/hw/android.hardware.usb@1.0-service` | system:system · hal | — | class hal (auto) | — | running |  |
| `vendor.vibrator-1-0` | android.hardware.vibrator@1.0-service.rc:1 | `/vendor/bin/hw/android.hardware.vibrator@1.0-service` | system:system · hal | — | class hal (auto) | — | running |  |
| `vendor.wifi_hal_legacy` | android.hardware.wifi@1.0-service.rc:1 | `/vendor/bin/hw/android.hardware.wifi@1.0-service` | wifi:wifi gps · hal | — | class hal (auto) | — | running |  |
| `vendor.cnd` | cnd.rc:1 | `/system/vendor/bin/cnd` | system:system wifi inet radio wakelock net_admin · main | — | class main (auto) | — | running |  |
| `vendor.dataadpl` | dataadpl.rc:8 | `/system/vendor/bin/adpl` | radio:radio oem_2901 diag usb inet · main | D | — | — | running | started by init.class_main.sh |
| `vendor.dataqti` | dataqti.rc:14 | `/system/vendor/bin/qti` | radio:radio oem_2901 diag usb inet · main | D | — | — | running | started by init.class_main.sh |
| `dpmQmiMgr` | dpmQmiMgr.rc:6 | `/system/vendor/bin/dpmQmiMgr` | system:system · main | — | class main (auto) | — | running |  |
| `hostapd` | hostapd.android.rc:14 | `/vendor/bin/hw/hostapd -dd -g /data/vendor/wifi/hostapd/global` | wifi:wifi net_raw net_admin · main | DO | interface_start | android.hardware.wifi.hostapd@1.0::IHostapd default ; android.hardware.wifi.hostapd@1.1:… | ? |  |
| `vendor.ims_rtp_daemon` | ims_rtp_daemon.rc:7 | `/vendor/bin/ims_rtp_daemon` | radio:radio vendor_qti_diag inet log · main | — | vendor.ims.DATA_DAEMON_STATUS=1 | — | running | dup stanza; hw wins |
| `vendor.imsdatadaemon` | imsdatadaemon.rc:7 | `/vendor/bin/imsdatadaemon` | radio:radio wifi inet vendor_qti_diag log · main | D | vendor.ims.QMI_DAEMON_STATUS=1 | — | running | dup stanza; hw wins |
| `vendor.imsqmidaemon` | imsqmidaemon.rc:6 | `/vendor/bin/imsqmidaemon` | radio:radio vendor_qti_diag log · main | — | class main (auto) | — | running | dup stanza; hw wins |
| `vendor.imsrcsservice` | imsrcsd.rc:5 | `/vendor/bin/imsrcsd` | radio:radio vendor_qti_diag log inet wakelock · main | — | class main (auto) | — | running | dup stanza; hw wins |
| `time_daemon` | init.time_daemon.rc:10 | `/vendor/bin/time_daemon` | system:system · main | — | post-fs-data && property:ro.crypto.state=encrypted && property:ro.crypto.type=… | — | running | dup stanza; hw wins |
| `vendor.ipacm-diag` | ipacm-diag.rc:12 | `/system/vendor/bin/ipacm-diag` | radio:radio diag oem_2901 · main | — | post-fs | — | running |  |
| `vendor.ipacm` | ipacm.rc:28 | `/system/vendor/bin/ipacm` | radio:radio inet · main | — | post-fs | — | running |  |
| `vendor.netmgrd` | netmgrd.rc:31 | `/system/vendor/bin/netmgrd` | -:- · main | — | class main (auto) | — | running |  |
| `vendor.port-bridge` | port-bridge.rc:16 | `/system/vendor/bin/port-bridge` | radio:radio system inet · main | O | sys.usb.config=diag,serial_tty,serial_tty,rmnet_smd,mass_storage,adb && proper… | — | running |  |
| `vendor.qcrild` | qcrild.rc:1 | `/vendor/bin/hw/qcrild` | radio:radio cache inet misc audio log readproc wakelock oem_2901 · main | D | — | — | running | started by init.class_main.sh |
| `vendor.qcrild2` | qcrild.rc:8 | `/vendor/bin/hw/qcrild -c 2` | radio:radio cache inet misc audio log readproc wakelock oem_2901 · main | D | — | — | running | started by init.class_main.sh |
| `vendor.qcrild3` | qcrild.rc:15 | `/vendor/bin/hw/qcrild -c 3` | radio:radio cache inet misc audio log readproc wakelock oem_2901 · main | D | — | — | ? | msim only |
| `vendor.qseecomd` | qseecomd.rc:8 | `/vendor/bin/qseecomd` | root:root · core | — | on init | — | running |  |
| `vendor.ssgtzd` | ssgtzd.rc:10 | `/vendor/bin/ssgtzd` | system:system · late_start | D | sys.boot_completed=1 | — | running |  |
| `vendor.tlocd` | tloc_daemon.rc:12 | `/vendor/bin/tloc_daemon` | system:drmrpc gps net_raw · late_start | — | class late_start (auto) | — | running |  |
| `display-color-hal-1-0` | vendor.display.color@1.0-service.rc:1 | `/vendor/bin/hw/vendor.display.color@1.0-service` | system:system · hal | — | class hal (auto) | — | running |  |
| `vendor.capabilityconfigstore` | vendor.qti.hardware.capabilityconfigstore@1.0-service.rc:5 | `/vendor/bin/hw/vendor.qti.hardware.capabilityconfigstore@1.0-service` | system:system · hal | — | class hal (auto) | — | running |  |
| `vendor.hvdcp_opti` | vendor.qti.hardware.charger_monitor@1.0-service.rc:8 | `/vendor/bin/hvdcp_opti` | system:system wakelock · main | D | persist.vendor.hvdcp_opti.start=1 | — | running |  |
| `vendor.qti-chg-policy-sh` | vendor.qti.hardware.charger_monitor@1.0-service.rc:15 | `/vendor/bin/init.qti.chg_policy.sh` | root:- · core | DO | boot (+1 more) | — | stopped |  |
| `cryptfshw-1-0` | vendor.qti.hardware.cryptfshw@1.0-service-qti.rc:1 | `/vendor/bin/hw/vendor.qti.hardware.cryptfshw@1.0-service-qti` | system:system · early_hal | — | class early_hal (auto) | — | running |  |
| `iop-hal-2-0` | vendor.qti.hardware.iop@2.0-service.rc:11 | `/vendor/bin/hw/vendor.qti.hardware.iop@2.0-service` | root:root readproc · hal | — | class hal (auto) | — | running |  |
| `perf-hal-2-0` | vendor.qti.hardware.perf@2.0-service.rc:1 | `/vendor/bin/hw/vendor.qti.hardware.perf@2.0-service` | root:root readproc oem_2907 · hal | — | class hal (auto) | — | running |  |
| `qdutils_disp-1-0` | vendor.qti.hardware.qdutils_disp@1.0-service-qti.rc:1 | `/vendor/bin/hw/vendor.qti.hardware.qdutils_disp@1.0-service-qti` | system:system drmrpc · hal | — | class hal (auto) | — | running |  |
| `qseecom-service` | vendor.qti.hardware.qseecom@1.0-service.rc:11 | `/vendor/bin/hw/vendor.qti.hardware.qseecom@1.0-service` | system:system drmrpc · hal | — | on init | — | running |  |
| `qteeconnector-hal-1-0` | vendor.qti.hardware.qteeconnector@1.0-service.rc:1 | `/vendor/bin/hw/vendor.qti.hardware.qteeconnector@1.0-service` | system:system · hal | — | class hal (auto) | — | running |  |
| `objectTracker` | vendor.qti.hardware.scve.objecttracker@1.0-service.rc:1 | `/vendor/bin/hw/vendor.qti.hardware.scve.objecttracker@1.0-service` | system:camera system · hal | — | class hal (auto) | — | running |  |
| `panorama` | vendor.qti.hardware.scve.panorama@1.0-service.rc:1 | `/vendor/bin/hw/vendor.qti.hardware.scve.panorama@1.0-service` | system:camera system · hal | — | class hal (auto) | — | running |  |
| `sensorscal-hal-1-0` | vendor.qti.hardware.sensorscalibrate@1.0-service.rc:5 | `/vendor/bin/hw/vendor.qti.hardware.sensorscalibrate@1.0-service` | system:system · hal | — | class hal (auto) | — | running |  |
| `vendor.servicetracker-1-1` | vendor.qti.hardware.servicetracker@1.1-service.rc:1 | `/vendor/bin/hw/vendor.qti.hardware.servicetracker@1.1-service` | system:system · hal | — | class hal (auto) | — | running |  |
| `soter-1-0` | vendor.qti.hardware.soter@1.0-service.rc:5 | `/vendor/bin/hw/vendor.qti.hardware.soter@1.0-service` | system:system drmrpc · hal | — | class hal (auto) | — | running |  |
| `tui_comm-1-0` | vendor.qti.hardware.tui_comm@1.0-service-qti.rc:1 | `/vendor/bin/hw/vendor.qti.hardware.tui_comm@1.0-service-qti` | system:system drmrpc · hal | — | class hal (auto) | — | running |  |
| `pasr-hal-1-0` | vendor.qti.power.pasrmanager@1.0-service.rc:1 | `/vendor/bin/hw/vendor.qti.power.pasrmanager@1.0-service` | system:system · hal | — | class hal (auto) | — | running |  |
| `vendor.rmt_storage` | vendor.qti.rmt_storage.rc:7 | `/vendor/bin/rmt_storage` | root:- · core | — | class core (auto) | — | running |  |
| `vendor.tftp_server` | vendor.qti.tftp.rc:7 | `/vendor/bin/tftp_server` | root:- · core | — | class core (auto) | — | running |  |
| `vTzService` | vendor.vin.vTzService@1.0-service.rc:1 | `/vendor/bin/hw/vendor.vin.vTzService@1.0-service` | system:system readproc · hal | — | class hal (auto) | — | running |  |
| `vndservicemanager` | vndservicemanager.rc:1 | `/vendor/bin/vndservicemanager /dev/vndbinder` | system:system readproc · core | — | class core (auto) | — | running |  |
| `qcom-c_core-sh` | hw/init.qcom.rc:552 | `/vendor/bin/init.qcom.class_core.sh` | root:- · core | O | class core (auto) | — | stopped |  |
| `qcom-c_main-sh` | hw/init.qcom.rc:557 | `/vendor/bin/init.class_main.sh` | root:root system · main | O | vold.decrypt=trigger_restart_framework | — | stopped |  |
| `vendor.qrtr-ns` | hw/init.qcom.rc:570 | `/vendor/bin/qrtr-ns -f` | vendor_qrtr:vendor_qrtr · core | — | class core (auto) | — | running |  |
| `irsc_util` | hw/init.qcom.rc:576 | `/vendor/bin/irsc_util "/vendor/etc/sec_config"` | root:- · core | O | class core (auto) | — | stopped |  |
| `vendor.sensors.qti` | hw/init.qcom.rc:614 | `/vendor/bin/sensors.qti` | system:system · core | D | script init.qcom.sensors.sh | — | running | started by init.qcom.sensors.sh |
| `wpa_supplicant` | hw/init.qcom.rc:628 | `/vendor/bin/hw/wpa_supplicant -O/data/vendor/wifi/wpa/sockets -puse_p2p_group_inter…` | -:- · main | DO | interface_start | android.hardware.wifi.supplicant@1.0::ISupplicant default ; android.hardware.wifi.suppli… | ? |  |
| `cnss-daemon` | hw/init.qcom.rc:747 | `/system/vendor/bin/cnss-daemon -n -l` | system:system inet net_admin wifi · late_start | — | class late_start (auto) | — | running |  |
| `ssgqmigd` | hw/init.qcom.rc:767 | `/vendor/bin/ssgqmigd` | radio:radio gps system · late_start | — | class late_start (auto) | — | running |  |
| `mlid` | hw/init.qcom.rc:773 | `/vendor/bin/mlid` | gps:gps · late_start | — | class late_start (auto) | — | running |  |
| `loc_launcher` | hw/init.qcom.rc:779 | `/system/vendor/bin/loc_launcher` | gps:gps · late_start | — | class late_start (auto) | — | running |  |
| `qcom-sh` | hw/init.qcom.rc:796 | `/vendor/bin/init.qcom.sh` | root:root system radio · late_start | O | class late_start (auto) | — | stopped |  |
| `vendor-sensor-sh` | hw/init.qcom.rc:802 | `/vendor/bin/init.qcom.sensors.sh` | root:- · core | O | class core (auto) | — | stopped |  |
| `qcom-post-boot` | hw/init.qcom.rc:812 | `/vendor/bin/init.qcom.post_boot.sh` | root:root system wakelock graphics · late_start | DO | mmi && property:ro.bootmode=ffbm-00 (+3 more) | — | stopped |  |
| `vendor.atfwd` | hw/init.qcom.rc:842 | `/vendor/bin/ATFWD-daemon` | system:system radio · late_start | — | class late_start (auto) | — | running |  |
| `charger` | hw/init.qcom.rc:900 | `/system/bin/charger` | system:system graphics input · charger | — | class charger (auto) | — | ? | A16 system/bin/charger |
| `vendor.msm_irqbalance` | hw/init.qcom.rc:967 | `/vendor/bin/msm_irqbalance -f /system/vendor/etc/msm_irqbalance.conf` | root:root · core | D | script init.qcom.sh | — | running | started by init.qcom.sh |
| `time_daemon` | hw/init.qcom.rc:1038 | `/vendor/bin/time_daemon` | system:system · main | — | post-fs-data && property:ro.crypto.state=encrypted && property:ro.crypto.type=… | — | running | dup stanza; hw wins |
| `vendor.power_off_alarm` | hw/init.qcom.rc:1056 | `/vendor/bin/power_off_alarm` | -:system · core | DO | — (alarm HAL / ctl.start) | — | ? |  |
| `vendor.audio-hal-2-0` | hw/init.qcom.rc:1093 | `/vendor/bin/hw/android.hardware.audio@2.0-service` | audioserver:audio camera drmrpc inet media mediadrm net_bt net_bt_admin net_bw_acct oem_2901 wakelock · hal | O | interface_start | android.hardware.audio@5.0::IDevicesFactory default ; android.hardware.audio@4.0::IDevic… | running | hw override (oem_2901, SYS_NICE) |
| `vendor.qcom-usb-sh (d)` | hw/init.qcom.usb.rc:119 | `/vendor/bin/init.qcom.usb.sh` | root:- · core | DO | ro.boot.serialno=* (+2 more) | — | stopped | USB cfgfs chain; §3.1/3.7 |
| `vendor.pd_mapper` | hw/init.target.rc:187 | `/vendor/bin/pd-mapper` | system:system · core | — | class core (auto) | — | running |  |
| `vendor.per_mgr` | hw/init.target.rc:193 | `/vendor/bin/pm-service` | system:system · core | — | class core (auto) | — | running |  |
| `vendor.per_proxy` | hw/init.target.rc:199 | `/vendor/bin/pm-proxy` | system:system · core | D | init.svc.vendor.per_mgr=running | — | running |  |
| `thermal-engine` | hw/init.target.rc:251 | `/system/vendor/bin/thermal-engine` | root:root · main | — | class main (auto) | — | running |  |
| `adsprpcd_root` | hw/init.target.rc:273 | `/vendor/bin/adsprpcd` | media:media · main | — | class main (auto) | — | running |  |
| `adsprpcd` | hw/init.target.rc:278 | `/vendor/bin/adsprpcd audiopd` | media:media · main | — | class main (auto) | — | running |  |
| `adsprpcd_sensorspd` | hw/init.target.rc:283 | `/vendor/bin/adsprpcd sensorspd` | system:system · main | — | class main (auto) | — | running |  |
| `cdsprpcd` | hw/init.target.rc:288 | `/vendor/bin/cdsprpcd` | system:system · main | — | class main (auto) | — | running |  |
| `vendor.imsqmidaemon` | hw/init.target.rc:361 | `/system/vendor/bin/imsqmidaemon` | system:radio log diag · main | — | class main (auto) | — | running | dup stanza; hw wins |
| `vendor.imsdatadaemon` | hw/init.target.rc:368 | `/system/vendor/bin/imsdatadaemon` | system:system wifi radio inet log diag · main | D | vendor.ims.QMI_DAEMON_STATUS=1 | — | running | dup stanza; hw wins |
| `vendor.imsrcsservice` | hw/init.target.rc:428 | `/system/vendor/bin/imsrcsd` | system:radio diag inet log wakelock · main | — | class main (auto) | — | running | dup stanza; hw wins |
| `vendor.cnss_diag` | hw/init.target.rc:439 | `/system/vendor/bin/cnss_diag -q -f -t HELIUM` | system:system wifi inet sdcard_rw media_rw diag · main | O | vold.decrypt=trigger_restart_framework | — | stopped |  |
| `vendor.ims_rtp_daemon` | hw/init.target.rc:445 | `/system/vendor/bin/ims_rtp_daemon` | system:radio diag inet log · main | — | vendor.ims.DATA_DAEMON_STATUS=1 | — | running | dup stanza; hw wins |

### 1.4 Category (b) — legacy / superseded / missing binary

| service | rc:line | binary (args) | user:group · class | flags | trigger | interface | run | note |
|---|---|---|---|---|---|---|---|---|
| `vendor.cas-hal-1-1` | android.hardware.cas@1.1-service.rc:1 | `/vendor/bin/hw/android.hardware.cas@1.1-service` | media:mediadrm drmrpc · hal | — | class hal (auto) | — | running | R3-65 D3: built cas@1.2 |
| `vendor.configstore-hal` | android.hardware.configstore@1.1-service.rc:1 | `/vendor/bin/hw/android.hardware.configstore@1.1-service` | system:system · hal animation | — | class hal animation (auto) | — | running | deprecated on A16 |
| `vendor.contexthub-hal-1-0` | android.hardware.contexthub@1.0-service.rc:1 | `/vendor/bin/hw/android.hardware.contexthub@1.0-service` | system:system · hal | — | class hal (auto) | — | ? | disabled; AIDL contexthub A16 |
| `vendor.drm-hal-1-0` | android.hardware.drm@1.0-service.rc:1 | `/vendor/bin/hw/android.hardware.drm@1.0-service` | media:mediadrm drmrpc · hal | — | interface_start | android.hardware.drm@1.0::ICryptoFactory default ; android.hardware.drm@1.0::IDrmFactory… | running | R3-65 D3: AIDL clearkey built |
| `wfdhdcphalservice` | android.hardware.drm@1.1-service.wfdhdcp.rc:6 | `/vendor/bin/wfdhdcphalservice` | system:- · main | — | class main (auto) | — | running | cast/WFD legacy |
| `vendor.drm-clearkey-hal-1-2` | android.hardware.drm@1.2-service.clearkey.rc:1 | `/vendor/bin/hw/android.hardware.drm@1.2-service.clearkey` | media:media mediadrm · hal | — | interface_start | android.hardware.drm@1.0::ICryptoFactory clearkey ; android.hardware.drm@1.0::IDrmFactor… | running | R3-65 D3: AIDL clearkey built |
| `vendor.move_data_sh` | android.hardware.drm@1.2-service.widevine.rc:5 | `/system/bin/move_widevine_data.sh` | media:media mediadrm system · late_start | DO | init.svc.mediadrm=running | — | ? | MISSING binary → disable |
| `vendor.hwcomposer-2-3 (d)` | android.hardware.graphics.composer@2.3-service.rc:1 | `/vendor/bin/hw/android.hardware.graphics.composer@2.3-service` | system:graphics drmrpc · hal animation | — | class hal animation (auto) | — | running | R3-65 D5: built 2.4 |
| `wifidisplayhalservice` | com.qualcomm.qti.wifidisplayhal@1.0-service.rc:6 | `/vendor/bin/wifidisplayhalservice` | system:inet input audio media uhid · main | — | class main (auto) | — | running | cast/WFD legacy |
| `vendor.fm` | init.qti.fm.rc:1 | `/vendor/bin/init.qti.fm.sh` | system:system · late_start | DO | — | — | ? | FM optional |
| `qdcmss` | qdcmss.rc:1 | `/vendor/bin/qdcmss` | system:system graphics · late_start | D | vendor.display.qdcm_socket_service=1 | — | ? | legacy QDCM |
| `qti_esepowermanager_service` | vendor.qti.esepowermanager@1.0-service.rc:1 | `/vendor/bin/hw/vendor.qti.esepowermanager@1.0-service` | system:nfc system · hal | — | class hal (auto) | — | running |  |
| `alarm-hal-1-0` | vendor.qti.hardware.alarm@1.0-service.rc:5 | `/vendor/bin/hw/vendor.qti.hardware.alarm@1.0-service` | system:system · hal | DO | interface_start | vendor.qti.hardware.alarm@1.0::IAlarm default | ? | AIDL alarm on A16 |
| `vendor.qti.hardware.display.allocator` | vendor.qti.hardware.display.allocator-service.rc:1 | `/vendor/bin/hw/vendor.qti.hardware.display.allocator-service` | system:graphics drmrpc · hal animation | — | class hal animation (auto) | — | running | R3-65 D5: built allocator |
| `fstman` | vendor.qti.hardware.fstman@1.0-service.rc:29 | `/vendor/bin/fstman -B -ddd -c /data/vendor/wifi/fstman.ini -a 1` | wifi:wifi · main | DO | — | — | ? | WiFi FST optional |
| `fstman_wlan0` | vendor.qti.hardware.fstman@1.0-service.rc:38 | `/vendor/bin/fstman -B -ddd -c /data/vendor/wifi/fstman.ini -a 0 @android:vendor_wpa…` | wifi:wifi · main | DO | interface_start | vendor.qti.hardware.fstman@1.0::IFstManager default | ? | WiFi FST optional |
| `vendor.wifilearner` | vendor.qti.hardware.wifi.wifilearner@1.0-service.rc:7 | `/system/vendor/bin/wifilearner` | wifi:wifi · main | DO | interface_start | vendor.qti.hardware.wifi.wifilearner@1.0::IWifiStats wifiStats | ? |  |
| `wigighalsvc` | vendor.qti.hardware.wigig.supptunnel@1.0-service.rc:7 | `/vendor/bin/wigighalsvc` | wifi:wifi · hal | D | interface_start | vendor.qti.hardware.wigig.supptunnel@1.0::ISuppTunnelProvider default | ? | no wigig hw |
| `wigig_p2p_supplicant` | vendor.qti.hardware.wigig.supptunnel@1.0-service.rc:15 | `/vendor/bin/hw/wpa_supplicant -O/data/vendor/wifi/wigig_sockets -dd -g@android:wigi…` | -:- · main | DO | interface_start | android.hardware.wifi.supplicant@1.0::ISupplicant wigigp2p ; android.hardware.wifi.suppl… | ? | no wigig hw |
| `wfdvndservice` | wfdvndservice.rc:7 | `/vendor/bin/wfdvndservice` | system:inet · main | — | class main (auto) | — | running | cast/WFD legacy |
| `vendor.bt-dun` | hw/init.qcom.rc:581 | `/system/bin/dun-server /dev/smd7 /dev/rfcomm0` | bluetooth:bluetooth net_bt_admin inet · late_start | DO | vendor.bluetooth.dun.status=running | — | ? |  |
| `qmiproxy` | hw/init.qcom.rc:602 | `/system/bin/qmiproxy` | radio:radio diag · main | D | — | — | ? | MISSING binary → disable |
| `vendor.sensors` | hw/init.qcom.rc:608 | `/vendor/bin/sscrpcd sensorspd` | system:system wakelock · early_hal | — | class early_hal (auto) | — | ? | sscrpcd MISSING |
| `vendor.wigig_supplicant` | hw/init.qcom.rc:642 | `/vendor/bin/hw/wpa_supplicant -iwigig0 -Dnl80211 -c/data/vendor/wifi/wigig_supplica…` | -:- · main | DO | — | — | ? | no wigig hw |
| `vendor.move_wifi_data` | hw/init.qcom.rc:658 | `/system/bin/move_wifi_data.sh` | wifi:wifi · main | DO | — | — | ? | script absent in A16 system |
| `wigignpt` | hw/init.qcom.rc:665 | `/vendor/bin/wigignpt` | system:wifi · hal | D | persist.vendor.wigig.npt.enable=1 | vendor.qti.hardware.wigig.netperftuner@1.0::INetPerfTuner default | ? | no wigig hw |
| `vendor.sensingdaemon` | hw/init.qcom.rc:677 | `/vendor/bin/sensingdaemon` | system:wifi · hal | D | — | — | ? | MISSING binary → disable |
| `dhcpcd_wlan0` | hw/init.qcom.rc:684 | `/system/bin/dhcpcd -ABKLG` | -:- · late_start | DO | — | — | ? | dhcpcd absent; A16 netd DHCP |
| `dhcpcd_bond0` | hw/init.qcom.rc:689 | `/system/bin/dhcpcd -ABKLG` | -:- · late_start | DO | — | — | ? | dhcpcd absent; A16 netd DHCP |
| `dhcpcd_p2p` | hw/init.qcom.rc:694 | `/system/bin/dhcpcd -ABKLG` | -:- · late_start | DO | — | — | ? | dhcpcd absent; A16 netd DHCP |
| `dhcpcd_wigig0` | hw/init.qcom.rc:699 | `/system/bin/dhcpcd -ABKLG` | -:- · late_start | DO | — | — | ? | dhcpcd absent; A16 netd DHCP |
| `iprenew_wlan0` | hw/init.qcom.rc:704 | `/system/bin/dhcpcd -n` | -:- · late_start | DO | — | — | ? | dhcpcd absent; A16 netd DHCP |
| `iprenew_bond0` | hw/init.qcom.rc:709 | `/system/bin/dhcpcd -n` | -:- · late_start | DO | — | — | ? | dhcpcd absent; A16 netd DHCP |
| `iprenew_p2p` | hw/init.qcom.rc:714 | `/system/bin/dhcpcd -n` | -:- · late_start | DO | — | — | ? | dhcpcd absent; A16 netd DHCP |
| `iprenew_wigig0` | hw/init.qcom.rc:719 | `/system/bin/dhcpcd -n` | -:- · late_start | DO | — | — | ? | dhcpcd absent; A16 netd DHCP |
| `dhcpcd_bt-pan` | hw/init.qcom.rc:757 | `/system/bin/dhcpcd -BKLG` | -:- · late_start | DO | — | — | ? | dhcpcd absent; A16 netd DHCP |
| `iprenew_bt-pan` | hw/init.qcom.rc:762 | `/system/bin/dhcpcd -n` | -:- · late_start | DO | — | — | ? | dhcpcd absent; A16 netd DHCP |
| `wifi-sdio-on` | hw/init.qcom.rc:819 | `/vendor/bin/init.qcom.sdio.sh` | -:wifi inet · late_start | DO | — | — | ? |  |
| `wifi-crda` | hw/init.qcom.rc:825 | `/vendor/bin/init.crda.sh` | root:- · late_start | DO | — | — | ? |  |
| `qvop-daemon` | hw/init.qcom.rc:837 | `/vendor/bin/qvop-daemon` | system:system drmrpc · late_start | — | class late_start (auto) | — | ? | MISSING binary → disable |
| `hostapd_fst` | hw/init.qcom.rc:847 | `/vendor/bin/hw/hostapd -dd -g /data/vendor/wifi/hostapd/global` | wifi:wifi · main | DO | — | — | ? | WiFi FST optional |
| `ims_regmanager` | hw/init.qcom.rc:863 | `/system/vendor/bin/exe-ims-regmanagerprocessnative` | -:net_bt_admin inet radio wifi · late_start | D | persist.ims.regmanager.mode=1 | — | ? | MISSING binary → disable |
| `battery_monitor` | hw/init.qcom.rc:875 | `/system/bin/battery_monitor` | system:system · - | D | — | — | ? | MISSING binary → disable |
| `vendor.ril-daemon2` | hw/init.qcom.rc:880 | `/vendor/bin/hw/rild -c 2` | radio:radio cache inet misc audio sdcard_r sdcard_rw diag oem_2901 log · main | D | — | — | ? | MISSING binary → disable |
| `vendor.ril-daemon3` | hw/init.qcom.rc:887 | `/vendor/bin/hw/rild -c 3` | radio:radio cache inet misc audio sdcard_r sdcard_rw diag oem_2901 log · main | D | — | — | ? | MISSING binary → disable |
| `hvdcp` | hw/init.qcom.rc:913 | `/system/bin/hvdcp` | root:- · core | D | persist.usb.hvdcp.detect=true | — | ? | MISSING binary → disable |
| `charger_monitor` | hw/init.qcom.rc:924 | `/system/bin/charger_monitor` | root:root · - | D | — | — | ? | MISSING binary → disable |
| `qbcharger` | hw/init.qcom.rc:929 | `/charger -m 1` | -:- · - | DO | sys.qbcharger.enable=true | — | ? | /charger A16 path unverified |
| `vm_bms` | hw/init.qcom.rc:962 | `/vendor/bin/vm_bms` | root:root · - | D | — | — | ? | MISSING binary → disable |
| `vendor.msm_irqbal_lb` | hw/init.qcom.rc:973 | `/vendor/bin/msm_irqbalance -f /system/vendor/etc/msm_irqbalance_little_big.conf` | root:root · core | D | — | — | ? |  |
| `vendor.msm_irqbl_sdm630` | hw/init.qcom.rc:979 | `/vendor/bin/msm_irqbalance -f /system/vendor/etc/msm_irqbalance_sdm630.conf` | root:root · core | D | — | — | ? |  |
| `qseeproxydaemon` | hw/init.qcom.rc:1001 | `/system/vendor/bin/qseeproxydaemon` | system:system · late_start | — | class late_start (auto) | — | ? | MISSING binary → disable |
| `esepmdaemon` | hw/init.qcom.rc:1006 | `/system/vendor/bin/esepmdaemon` | system:nfc · core | — | class core (auto) | — | ? | MISSING binary → disable |
| `poweroffhandler` | hw/init.qcom.rc:1017 | `/system/vendor/bin/poweroffhandler` | media:graphics audio · core | DO | — | — | ? | MISSING binary → disable |
| `vendor.move_time_data` | hw/init.qcom.rc:1062 | `/system/bin/move_time_data.sh` | system:system · main | DO | post-fs-data | — | ? | script absent in A16 system |
| `chre` | hw/init.qcom.rc:1069 | `/vendor/bin/chre` | system:system · late_start | — | class late_start (auto) | — | ? | MISSING binary → disable |
| `vendor.contexthub-hal-1-0` | hw/init.qcom.rc:1110 | `/vendor/bin/hw/android.hardware.contexthub@1.0-service` | system:system · hal | D | interface_start | android.hardware.contexthub@1.0::IContexthub default | ? | disabled; AIDL contexthub A16 |
| `sec_nvm` | hw/init.target.rc:81 | `/vendor/bin/sec_nvm` | system:system · core | — | class core (auto) | — | ? | MISSING binary → disable |
| `spdaemon` | hw/init.target.rc:237 | `/vendor/bin/spdaemon` | system:system · core | — | class core (auto) | — | ? | MISSING binary → disable |
| `ppd (d)` | hw/init.target.rc:453 | `/vendor/bin/mm-pp-dpps` | system:system graphics · late_start | D | init.svc.hwcomposer-2-1=running | — | ? | MISSING + wrong trigger |
| `qfp-daemon` | hw/init.target.rc:487 | `/vendor/bin/qfp-daemon` | system:system drmrpc diag input · late_start | — | class late_start (auto) | — | ? | MISSING binary → disable |
| `energy-awareness` | hw/init.target.rc:492 | `/system/vendor/bin/energy-awareness` | system:system · main | O | class main (auto) | — | ? | MISSING binary → disable |
| `smcinvoked` | hw/init.target.rc:498 | `/system/bin/smcinvoked` | system:system · main | — | class main (auto) | — | ? | MISSING binary → disable |

### 1.5 Category (c) — OEM / factory / diag / Vsmart

| service | rc:line | binary (args) | user:group · class | flags | trigger | interface | run | note |
|---|---|---|---|---|---|---|---|---|
| `vendor.qdmastatsd` | init.qdmastats.rc:28 | `/system/vendor/bin/qdmastatsd` | system:readproc system net_bw_stats radio vendor_rfs_shared sdcard_rw media_rw sdcard_r · late_start | — | class late_start (auto) | — | ? | MISSING binary → disable |
| `vendor-factory-hal-1-0` | vendor.qti.hardware.factory@1.0-service.rc:5 | `/vendor/bin/hw/vendor.qti.hardware.factory@1.0-service` | system:system · hal | DO | interface_start | vendor.qti.hardware.factory@1.1::IFactory default | ? |  |
| `fastmmi` | hw/init.qcom.factory.rc:30 | `/system/bin/mmi` | root:root · - | D | mmi && property:ro.bootmode=ffbm-00 (+1 more) | — | ? |  |
| `vendor.mmid` | hw/init.qcom.factory.rc:35 | `/vendor/bin/mmid` | root:root · - | D | — | — | ? |  |
| `mmi_diag` | hw/init.qcom.factory.rc:40 | `/system/bin/mmi_diag` | root:root oem_2901 · main | D | mmi && property:ro.bootmode=ffbm-00 (+1 more) | — | ? |  |
| `vendor.audio_tc53` | hw/init.qcom.factory.rc:138 | `/vendor/bin/mm-audio-ftm -tc 53` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc51` | hw/init.qcom.factory.rc:145 | `/vendor/bin/mm-audio-ftm -tc 51` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc56` | hw/init.qcom.factory.rc:151 | `/vendor/bin/mm-audio-ftm -tc 56` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc222` | hw/init.qcom.factory.rc:157 | `/vendor/bin/mm-audio-ftm -tc 222` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc228` | hw/init.qcom.factory.rc:163 | `/vendor/bin/mm-audio-ftm -tc 228` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc229` | hw/init.qcom.factory.rc:169 | `/vendor/bin/mm-audio-ftm -tc 229` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc230` | hw/init.qcom.factory.rc:175 | `/vendor/bin/mm-audio-ftm -tc 230` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc225` | hw/init.qcom.factory.rc:181 | `/vendor/bin/mm-audio-ftm -tc 225` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc246` | hw/init.qcom.factory.rc:187 | `/vendor/bin/mm-audio-ftm -tc 246` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc247` | hw/init.qcom.factory.rc:193 | `/vendor/bin/mm-audio-ftm -tc 247` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc250` | hw/init.qcom.factory.rc:199 | `/vendor/bin/mm-audio-ftm -tc 250` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc251` | hw/init.qcom.factory.rc:205 | `/vendor/bin/mm-audio-ftm -tc 251` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc252` | hw/init.qcom.factory.rc:211 | `/vendor/bin/mm-audio-ftm -tc 252` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc253` | hw/init.qcom.factory.rc:217 | `/vendor/bin/mm-audio-ftm -tc 253` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc11` | hw/init.qcom.factory.rc:223 | `/vendor/bin/mm-audio-ftm -tc 11 -file /data/vendor/audio/ftm_headset_mic_record.wav` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc101` | hw/init.qcom.factory.rc:229 | `/vendor/bin/mm-audio-ftm -tc 101 -file /data/vendor/audio/ftm_mic1_record.wav` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc102` | hw/init.qcom.factory.rc:235 | `/vendor/bin/mm-audio-ftm -tc 102 -file /data/vendor/audio/ftm_mic2_record.wav` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc103` | hw/init.qcom.factory.rc:241 | `/vendor/bin/mm-audio-ftm -tc 103 -file /data/vendor/audio/ftm_mic3_record.wav` | audio:audio · - | DO | — | — | ? |  |
| `vendor.audio_tc104` | hw/init.qcom.factory.rc:247 | `/vendor/bin/mm-audio-ftm -tc 104 -file /data/vendor/audio/ftm_mic4_record.wav` | audio:audio · - | DO | — | — | ? |  |
| `nqnfcinfo` | hw/init.qcom.rc:434 | `/system/vendor/bin/nqnfcinfo` | system:nfc · late_start | O | class late_start (auto) | — | ? | MISSING binary → disable |
| `iop` | hw/init.qcom.rc:440 | `/system/vendor/bin/iop` | root:root · main | D | — | — | ? | MISSING binary → disable |
| `qcomsysd` | hw/init.qcom.rc:447 | `/system/vendor/bin/qcom-system-daemon` | root:root diag oem_2901 · main | D | persist.vendor.qcomsysd.enabled=1 | — | ? | MISSING binary → disable |
| `vendor.ssr_setup` | hw/init.qcom.rc:459 | `/system/vendor/bin/ssr_setup` | -:- · - | DO | persist.vendor.ssr.restart_level=* | — | ? |  |
| `vendor.ss_ramdump` | hw/init.qcom.rc:463 | `/system/vendor/bin/subsystem_ramdump` | system:system · main | D | persist.vendor.ssr.enable_ramdumps=1 | — | ? |  |
| `vendor.bt_logger` | hw/init.qcom.rc:588 | `/system/bin/bt_logger` | bluetooth:bluetooth net_bt_admin sdcard_rw sdcard_r media_rw · late_start | DO | vendor.bluetooth.startbtlogger=true | — | ? |  |
| `ftmd` | hw/init.qcom.rc:595 | `/system/bin/logwrapper /system/bin/ftmdaemon` | root:bluetooth net_bt_admin misc diag net_bt · late_start | DO | ro.bluetooth.ftm_enabled=true | — | ? |  |
| `ptt_socket_app` | hw/init.qcom.rc:724 | `/system/vendor/bin/ptt_socket_app -d` | wifi:wifi system inet net_admin · main | O | class main (auto) | — | ? | MISSING binary → disable |
| `ptt_ffbm` | hw/init.qcom.rc:731 | `/system/vendor/bin/ptt_socket_app -f -d` | root:root · - | DO | — | — | ? | MISSING binary → disable |
| `wifi_ftmd` | hw/init.qcom.rc:737 | `/system/vendor/bin/wifi_ftmd` | system:system inet net_admin · - | DO | — | — | ? | MISSING binary → disable |
| `drmdiag` | hw/init.qcom.rc:784 | `/system/vendor/bin/drmdiagapp` | root:- · late_start | DO | drmdiag.load=1 | — | ? | MISSING binary → disable |
| `crashdata-sh` | hw/init.qcom.rc:807 | `/vendor/bin/init.qcom.crashdata.sh` | root:- · late_start | O | class late_start (auto) | — | stopped |  |
| `vendor.wigig_hostapd` | hw/init.qcom.rc:855 | `/vendor/bin/hw/hostapd -dd -j wigighostapd /data/vendor/wifi/hostapd/wigig_hostapd.…` | wifi:wifi inet keystore · late_start | DO | — | — | ? | no wigig hw |
| `profiler_daemon` | hw/init.qcom.rc:894 | `/system/bin/profiler_daemon` | root:root · late_start | D | — | — | ? | MISSING binary → disable |
| `vendor.ssr_diag` | hw/init.qcom.rc:907 | `/system/vendor/bin/ssr_diag` | system:system · late_start | D | — | — | ? |  |
| `diag_mdlog_start` | hw/init.qcom.rc:939 | `/system/vendor/bin/diag_mdlog` | shell:system oem_2901 sdcard_rw sdcard_r media_rw · late_start | DO | — | — | ? |  |
| `diag_mdlog_stop` | hw/init.qcom.rc:946 | `/system/vendor/bin/diag_mdlog -k` | shell:system oem_2901 sdcard_rw sdcard_r media_rw · late_start | DO | — | — | ? |  |
| `qlogd` | hw/init.qcom.rc:953 | `/system/xbin/qlogd` | -:- · main | D | persist.sys.qlogd=1 | — | ? | MISSING binary → disable |
| `vendor.LKCore-dbg` | hw/init.qcom.rc:986 | `/vendor/bin/LKCore` | root:root system log diag net_raw · late_start | DO | — | — | ? | MISSING binary → disable |
| `vendor.LKCore-rel` | hw/init.qcom.rc:994 | `/vendor/bin/LKCore` | system:system log diag · late_start | DO | — | — | ? | MISSING binary → disable |
| `logdumpd` | hw/init.qcom.rc:1028 | `/system/bin/logcat -b all -v threadtime -D -w /dev/block/bootdevice/by-name/logdump` | -:- · core | D | ro.logdumpd.enabled=1 | — | ? |  |
| `seemp_healthd` | hw/init.qcom.rc:1051 | `/vendor/bin/seemp_healthd` | system:system · late_start | — | class late_start (auto) | — | ? | MISSING binary → disable |
| `bugreport` | hw/init.qcom.rc:1079 | `/system/bin/dumpstate -d -p -B -z -o /data/user_de/0/com.android.shell/files/bugrep…` | -:- · main | DO | — | — | ? |  |
| `wt_tee_check` | hw/init.target.rc:507 | `/vendor/bin/wt_tee_check --tee_set` | root:root · core | DO | boot | — | stopped |  |

### 1.6 (d) services whose stanza / trigger needs a patch

| service | rc:line | (d) change | §|
|---|---|---|---|
| `vendor.hwcomposer-2-3` | android.hardware.graphics.composer@2.3-service.rc:1 | rebuilt as composer 2.4 per R3-65 D5, or keep 2.3 but the init.target.rc:460-467 trigger must name `init.svc.vendor.hwcomposer-2-3` (not `…-2-1`) | 3.2 |
| `ppd` | hw/init.target.rc:453 | binary `/vendor/bin/mm-pp-dpps` absent → disable; its 3 trigger blocks (460-467) reference a non-existent service | 3.2/3.4 |
| `vendor.drm-widevine-hal-1-2` | android.hardware.drm@1.2-service.widevine.rc:12 | rc lines 1-10: `on property:init.svc.mediadrm=running` (non-partner prop) + `start vendor.move_data_sh` (`/system/bin/move_widevine_data.sh` absent) → replace block by `on post-fs-data: mkdir /data/vendor/mediadrm 0770 media mediadrm`; drop the `vendor.move_data_sh` stanza (R3-65 §4.3 C) | 3.1/3.2 |
| `vendor.qcom-usb-sh` | hw/init.qcom.usb.rc:119 | started from the Vsmart serialno block init.qcom.rc:1125 (`ro.boot.serialno=*`) and from usb rc:47-48/108; the USB configfs trigger family uses non-partner `sys.usb.config*` props (exported_* types in A10) — verify `ParseTriggers` on device; optional: replace stock USB rc with AOSP generic (LOS 23.2 dropped `init.qcom.usb.rc` entirely) | 3.2/3.7 |
| `nfc_hal_service` | android.hardware.nfc@1.2-service.sec.rc:1 | no change: `on property:ro.boot.nfc=true` (partner prefix) starts it; init.nfc.sec.rc:15-17 sets `persist.hardware.sku`/`ro.boot.product.hardware.sku` (exported_default_prop; allowed by R3-50) | — |
| `time_daemon` | hw/init.qcom.rc:1038 (wins over init.time_daemon.rc:10) | optional: delete duplicate `on post-fs-data && property:ro.crypto.state=encrypted && property:ro.crypto.type=file` block (init.time_daemon.rc:7-8) — `time_daemon` is class main anyway; trigger props are exported_vold_prop | 2.3 |
| `vendor.ril-daemon2/3` | hw/init.qcom.rc:880,887 | `/vendor/bin/hw/rild` absent → disable (qcrild is the live RIL) | 3.4 |
| `vendor.msm_irqbalance` | hw/init.qcom.rc:967 | `/system/vendor/etc/msm_irqbalance.conf` resolves via the build's `/system/vendor` symlink — no edit | 3.6 |

### 1.7 Duplicates and `override`

- `override` (2): `hw/init.qcom.rc:1093-1108` `vendor.audio-hal-2-0` (adds group `oem_2901`, `capabilities SYS_NICE`?, ioprio rt 4, writepid, oneshot, 3 `interface` lines; **effective stanza = hw one** — parsed first) replaces `android.hardware.audio@2.0-service.rc:1`; `hw/init.qcom.rc:1110-1116` `vendor.contexthub-hal-1-0` (adds interface + disabled) replaces `android.hardware.contexthub@1.0-service.rc:1`.
- Plain duplicates (5, hw wins, vendor/etc stanza discarded): `time_daemon` (init.time_daemon.rc:10 vs hw/init.qcom.rc:1038 — user differs: system vs system), `vendor.ims_rtp_daemon` (ims_rtp_daemon.rc:7 radio vs hw/init.target.rc:445 system), `vendor.imsdatadaemon` (imsdatadaemon.rc:7 vs target.rc:368), `vendor.imsqmidaemon` (imsqmidaemon.rc:6 vs target.rc:361), `vendor.imsrcsservice` (imsrcsd.rc:5 vs target.rc:428).
- Consequence: the discarded stanzas are dead weight; the `on` blocks of their files still parse (that is how `init.time_daemon.rc:7` and the IMS `on property` blocks remain).

### 1.8 Stock system/product rc that drove vendor services (drop — new system image has its own)

| stock file (system/product) | what it did | A16 replacement |
|---|---|---|
| `system/etc/init/init.vsmlogger.rc` | Vsmart logger: vsmloggerd, vsmtcpdump, catch_tcplog, `vendor.cnss_diag`, vsmlog, catch_aplog, vsmkmsg, mdlog…; props `persist.sys.vsmlogger.*`, `persist.sys.tcpdump.*`, `persist.sys.qxdm_log.*`, `persist.sys.ril_log.*` | drop (OEM) |
| `system/etc/init/perfservice.rc` | `vendor.perfservice` `/system/bin/perfservice` | drop (not in A16) |
| `system/etc/init/wfdservice.rc` | disabled oneshot, props `vendor.wfdservice` | drop |
| `system/etc/init/init.qcom.display.rc` | `qti-display` oneshot | drop |
| `system/etc/init/com.qualcomm.qti.sigma_miracast@1.0-service.rc` | `sigmahal`, `on sys.sigma` | drop |
| `system/etc/init/audioserver.rc` | `onrestart restart vendor.audio-hal-2-0` | A16 AOSP audioserver.rc (does not restart the vendor HAL — A16 audio hal is restarted via `/vendor/bin/hw` standard rc; no action) |
| `product/etc/init/dpmd.rc` | `dpmd` `/system/product/bin/dpmd` (running on phone) | drop |

### 1.9 Missing binaries — 45 stanzas / 33 unique first-token paths (verified on stock images)

Method: first token of each stanza's command, `/system/vendor/X`→vendor.img `X`, `/vendor/X`→vendor.img `X`, `/system/X`→system.img `system/X`; compared against `ls_vendor.txt`/`ls_system.txt` and re-checked with `debugfs -R "stat <path>"` on `/root/stock/{vendor,system}.img` (WSL). Result: 161 stanzas OK, 45 stanzas missing (all listed below; `:NNN` = line in `hw/init.qcom.rc` unless noted).

| missing binary (stock path) | stanza(s) |
|---|---|
| `/system/bin/dhcpcd` (10 stanzas) | `dhcpcd_wlan0` :684, `dhcpcd_bond0` :689, `dhcpcd_p2p` :694, `dhcpcd_wigig0` :699, `iprenew_wlan0` :704, `iprenew_bond0` :709, `iprenew_p2p` :714, `iprenew_wigig0` :719, `dhcpcd_bt-pan` :757, `iprenew_bt-pan` :762 |
| `/system/bin/battery_monitor` | `battery_monitor` :875 |
| `/system/bin/charger_monitor` | `charger_monitor` :924 |
| `/system/bin/hvdcp` | `hvdcp` :913 |
| `/system/bin/move_widevine_data.sh` | `vendor.move_data_sh` (android.hardware.drm@1.2-service.widevine.rc:5) |
| `/system/bin/profiler_daemon` | `profiler_daemon` :894 |
| `/system/bin/qmiproxy` | `qmiproxy` :602 |
| `/system/bin/smcinvoked` | `smcinvoked` hw/init.target.rc:498 |
| `/system/xbin/qlogd` | `qlogd` :953 |
| `/system/vendor/bin/drmdiagapp` | `drmdiag` :784 |
| `/system/vendor/bin/energy-awareness` | `energy-awareness` hw/init.target.rc:492 |
| `/system/vendor/bin/esepmdaemon` | `esepmdaemon` :1006 |
| `/system/vendor/bin/exe-ims-regmanagerprocessnative` | `ims_regmanager` :863 |
| `/system/vendor/bin/iop` | `iop` :440 (distinct from `iop-hal-2-0`, which exists) |
| `/system/vendor/bin/nqnfcinfo` | `nqnfcinfo` :434 |
| `/system/vendor/bin/poweroffhandler` | `poweroffhandler` :1017 |
| `/system/vendor/bin/ptt_socket_app` | `ptt_socket_app` :724, `ptt_ffbm` :731 |
| `/system/vendor/bin/qcom-system-daemon` | `qcomsysd` :447 |
| `/system/vendor/bin/qdmastatsd` | `vendor.qdmastatsd` (init.qdmastats.rc:28) |
| `/system/vendor/bin/qseeproxydaemon` | `qseeproxydaemon` :1001 |
| `/system/vendor/bin/wifi_ftmd` | `wifi_ftmd` :737 |
| `/vendor/bin/LKCore` | `vendor.LKCore-dbg` :986, `vendor.LKCore-rel` :994 |
| `/vendor/bin/chre` | `chre` :1069 |
| `/vendor/bin/hw/rild` | `vendor.ril-daemon2` :880, `vendor.ril-daemon3` :887 |
| `/vendor/bin/mm-pp-dpps` | `ppd` hw/init.target.rc:453 |
| `/vendor/bin/qfp-daemon` | `qfp-daemon` hw/init.target.rc:487 |
| `/vendor/bin/qvop-daemon` | `qvop-daemon` :837 |
| `/vendor/bin/sec_nvm` | `sec_nvm` hw/init.target.rc:81 |
| `/vendor/bin/seemp_healthd` | `seemp_healthd` :1051 |
| `/vendor/bin/sensingdaemon` | `vendor.sensingdaemon` :677 |
| `/vendor/bin/spdaemon` | `spdaemon` hw/init.target.rc:237 |
| `/vendor/bin/sscrpcd` | `vendor.sensors` :608 |
| `/vendor/bin/vm_bms` | `vm_bms` :962 |

Extra: `ftmd` (:595) runs `/system/bin/logwrapper /system/bin/ftmdaemon` — logwrapper exists, **ftmdaemon is missing** (debugfs verified). `qbcharger` (:929) runs `/charger -m 1`: `/charger` exists in stock system.img root but is not a standard A16 path (LOS 23.2 keeps the stanza — verify/symlink on device). `vendor.move_wifi_data` (`/system/bin/move_wifi_data.sh`) and `vendor.move_time_data` (`/system/bin/move_time_data.sh`) exist in **stock** system.img but not in the A16 system image → treat as missing on crDroid 16.

### 1.10 `/system/vendor` and `/odm` path dependencies — resolved

- Stock vendor rc references `/system/vendor/bin/...` or `/system/vendor/etc/...` in **38 stanzas** (16 of them running on the phone: cnss-daemon, dpmQmiMgr, loc_launcher, thermal-engine, vendor.cnd, vendor.dataadpl/dataqti, vendor.ims*, vendor.ipacm(-diag), vendor.msm_irqbalance, vendor.netmgrd, vendor.port-bridge).
- A16 `build/core/Makefile:3412-3417`: `ifdef BOARD_USES_VENDORIMAGE → create-partition-compat-symlink $(TARGET_OUT)/vendor /vendor vendor.img` (`ln -sfn /vendor system/vendor`, Makefile:3289-3303) → **the symlink is baked into the system image** on any build with a vendor partition (juniper: dynamic partitions, vendor image). No rc edits and no init symlink needed. Same for `/odm/*` (`create_root_structure.mk:75-96`). (Answers r3_04 §5.3 open question.)
- `/dev/block/bootdevice/by-name/logdump` (logdumpd :1028) needs `symlink /dev/block/platform/soc/${ro.boot.bootdevice} /dev/block/bootdevice` — provided by hw/init.target.rc:49 (keep).

---

## 2. Properties and triggers

### 2.1 A16 init rules that apply to stock vendor rc (source: `_r3_vndk29/system_core.a16/init/`)

1. **Vendor rc is parsed in subcontext `u:r:vendor_init:s0`** (`subcontext.cpp:358-360`: `/vendor`, `/odm` → `kVendorContext`); every command of an `on` block from vendor rc runs in vendor_init (`action.cpp:159-161`).
2. **Property trigger gate** (`action_parser.cpp:39-59,61-81,94-129`): when `ro.actionable_compatible_property.enabled=true` (A16 default; set in system build.prop — `build_soong.a16/scripts/gen_build_prop.py:303`), a trigger `property:<name>=<value>` in a vendor rc is accepted only if `<name>` starts with a partner prefix (`init.svc.vendor.`, `ro.vendor.`, `persist.vendor.`, `vendor.`, `init.svc.odm.`, `ro.odm.`, `persist.odm.`, `odm.`, `ro.boot.`) **or** `CanReadProperty("u:r:vendor_init:s0", name)` passes = `selinux_check_access(vendor_init, <property type from A16 property_info_area>, "file", "read")` (`property_service.cpp:153-167`). On failure the section is rejected (`ParseSection` → error at action_parser.cpp:157-160) and its commands never run.
3. **Trigger syntax**: `on <event> && property:a=b && property:c=d` allowed; only `&&` joins; event names `[A-Za-z0-9_-]+`; `*` value matches any non-empty value (`action.cpp:194-203`). No change vs stock.
4. **`on` blocks from vendor rc are queued at import time** (init.rc line 10, before system `on early-init`).
5. **`setprop`**: `ro.*` is write-once (`property_service.cpp:406-408` "Read-only property was already set"); `ctl.*` is refused (`builtins.cpp:708-710`); `setprop` permission is the normal SELinux property_service check (vendor_init set rules, §0 T8).
6. **`ro.product.property_source_order`**: only `odm, product, system_ext, system, vendor` accepted (`property_service.cpp:880-905`); stock `csc,...` sources are discarded (r3_50).
7. **Builtins used by stock vendor rc that still exist in A16** (`builtins.cpp`): `chmod`, `chown`, `copy`, `enable`, `exec`, `exec_start`, `insmod`, `load_system_props` (deprecated no-op, logs INFO — builtins.cpp:1078-1081), `mkdir`, `mount_all <fstab> --early|--late` (builtins.cpp:610-660), `restart`, `restorecon_recursive`, `setprop`, `setrlimit`, `start`, `stop`, `symlink`, `wait`, `wait_for_prop`, `write`.
8. **Missing `import`** is tolerated (hw/init.qcom.rc:32 → `init.qcom.test.rc` absent).

### 2.2 Trigger statistics (all 384 `on` lines of the vendor rc)

| metric | count |
|---|---|
| `on` blocks (top-level + hw/) | 51 + 333 = 384 |
| blocks with `&&` | 233 |
| wildcard `value=*` property triggers | 21 |
| distinct partner-prefixed prop names / occurrences | 40 / 72 |
| distinct **non-partner** prop names / occurrences | **32 / 529** |
| event triggers | early-init 3, init 6, early-fs 1, fs 1, post-fs 5, late-fs 1, early-boot 2, post-fs-data 12, boot 10, charger 4, late-init 1, `set_serialnumber` 2, `factory-fs` 2, `mmi` 2, `ffbm` 1 |

(Vendor-specific events `factory-fs`, `mmi`, `ffbm`, `set_serialnumber` are fired by `trigger` inside stock factory rc / scripts; legal names, no A16 issue.)

### 2.3 Non-partner property triggers (the `CanReadProperty` watch list) — 32 props, 529 occurrences

"type (stock A10 property_contexts)" = plat+vendor property type in stock; A16 `property_info_area` types may differ. "known-good" = the same trigger appears in **LOS 23.2's own vendor rc** (`los_sm6125-common_23.2/rootdir/etc/init.qcom.rc|init.target.rc`) which runs on A16 → passes the gate. "watch" = not proven; stock vendor policy's `vendor_init_29_0` read rules (`default_prop_29_0` 4670, `system_prop_29_0` 4675, `config_prop_29_0` 4699) + 29.0 mapping probably cover it — confirm on first boot (`dmesg | grep -E "ParseTriggers|unexported"`).

| trigger prop | sites (file:line) | A10 type | A16 expectation |
|---|---|---|---|
| `sys.usb.config` | 225× in hw/init.qcom.usb.rc + hw/init.msm.usb.configfs.rc (+ factory rc:95,98,101) | system_radio_prop / exported_system_radio_prop | watch (compat exported type; huge blast radius if rejected → USB configfs blocks lost) |
| `sys.usb.configfs` | 220× usb rc | exported_system_radio_prop | watch |
| `sys.usb.ffs.ready` | 35× usb rc | exported_ffs_prop | watch |
| `sys.boot_completed` | ssgtzd.rc:6, init.qcom.rc:831 | exported3_system_prop | **known-good** (LOS) |
| `vold.decrypt` | init.qcom.rc:563, init.target.rc:436 | exported_vold_prop | **known-good** (LOS) — critical: starts `qcom-c_main-sh` (RIL) and `vendor.cnss_diag` |
| `sys.shutdown.requested` | init.qcom.rc:753, init.target.rc:208 | exported_system_prop | **known-good** (LOS) |
| `persist.sys.ssr.enable_debug` | init.qcom.rc:481 | system_prop (prefix) | **known-good** (LOS) |
| `persist.sys.mba_boot_timeout` / `persist.sys.modem_auth_timeout` / `persist.sys.pil_proxy_timeout` | init.qcom.rc:484 / 487 / 490 | system_prop | **known-good** (LOS) |
| `persist.sys.qlogd` | init.qcom.rc:957,959 | system_prop | **known-good** (LOS) |
| `sys.qbcharger.enable` | init.qcom.rc:933,936 | system_prop (prefix `sys.`) | **known-good** (LOS) |
| `sys.sysctl.tcp_adv_win_scale` | init.qcom.rc:625 | system_prop | watch (same family) |
| `persist.sys.gamemode` | init.target.rc:516,525 | system_prop | watch (governor writes; sysfs paths cpu7/kgsl exist on trinket) |
| `persist.sys.phone.serialno` | init.qcom.rc:1127 | system_prop | watch (never set on phone → block never fires) |
| `persist.debug.trace` | init.qcom.rc:527 | persist_debug_prop | watch |
| `ro.crypto.state`, `ro.crypto.type` | init.time_daemon.rc:7 | exported_vold_prop | watch (compat exported; stock A10 vendor already read it) |
| `ro.baseband`, `ro.board.platform` | init-qcril-data.rc:1, netmgrd.rc:38 | exported2_default_prop / exported_default_prop | watch (init-qcril-data block never matches: platform=trinket) |
| `ro.bootmode` | hw/init.qcom.factory.rc:56,59,70,82,94,97,100 | exported2_default_prop | watch (factory file → dropped) |
| `init.svc.mediadrm` | android.hardware.drm@1.2-service.widevine.rc:1 | exported2_default_prop | watch — patch (§3.1) |
| `init.svc.hwcomposer-2-1` | init.target.rc:460,463,466 | untyped (default_prop) | **broken name anyway** (service is `vendor.hwcomposer-2-3`) — patch (§3.1) |
| `init.svc.wpa_supplicant` | init.qcom.rc:531 | untyped | watch (block only does `stop dhcpcd`, which is missing anyway) |
| `persist.env.fastdorm.enabled` | init.qcom.rc:567 | untyped | watch (sets persist.radio.data_no_toggle) |
| `persist.ims.regmanager.mode` | init.qcom.rc:868 | untyped | watch |
| `persist.usb.hvdcp.detect` | init.qcom.rc:918,921 | untyped | watch |
| `ro.bluetooth.ftm_enabled` | init.qcom.rc:540 | untyped | watch (starts `ftmd`, binary missing) |
| `ro.data.large_tcp_window_size` | init.qcom.rc:622,871 | untyped | watch |
| `ro.factory_mode` | hw/init.qcom.usb.rc:112,115 | untyped | watch |
| `ro.logdumpd.enabled` | init.qcom.rc:1035 | untyped | watch |
| `drmdiag.load` | init.qcom.rc:790,793 | untyped | watch (binary missing) |

### 2.4 `&&` and wildcard triggers (both supported — no rewrites)

- `&&` blocks (233) e.g. `on post-fs-data && property:ro.crypto.state=encrypted && property:ro.crypto.type=file` (init.time_daemon.rc:7), `on init && property:ro.boot.nfc=true` (init.nfc.sec.rc:15), `on boot && property:ro.boot.usbconfigfs=true` (init.qcom.usb.rc:128), `on property:sys.usb.config=adb && property:sys.usb.configfs=1`. Parser accepts any number of `property:` tokens joined by `&&` with one optional event trigger.
- Wildcards (21) e.g. `vendor.display.lcd_density=*` (init.qcom.rc:1024), `vendor.media.target.version=*` (:549), `vendor.rild.libpath=*` (:1045), `ro.boot.serialno=*` (:1119), `persist.vendor.usb.config=*` (usb rc:125), `sys.shutdown.requested=*`. A16 matches `*` only for non-empty values (`action.cpp:198-201`) — e.g. `ro.boot.serialno` is always non-empty.
- Neither construct is a reason to patch anything.

### 2.5 `setprop` in vendor rc — non-USB properties (USB `sys.usb.*` writes are ~180 more, all `sys.usb.state/config/configfs`)

| prop | site | kind / stock type | A16 risk |
|---|---|---|---|
| `wifi.interface wlan0` | init.qcom.rc:161 | system, wifi_interface_prop? | low (vendor_init set via system_prop/29.0 compat) |
| `ro.telephony.call_ring.multiple false` | init.qcom.rc:163 | ro | **write-once**: likely already set by A16 system → error line only |
| `net.tcp.2g_init_rwnd 10` | init.qcom.rc:171 | system | low |
| `vold.post_fs_data_done 1` | init.qcom.rc:370 | system; vold sets it in A16 `post-fs-data` | benign duplicate |
| `vendor.sys.media.target.version ${vendor.media.target.version}` | init.qcom.rc:550 | vendor (partner) | OK |
| `persist.radio.data_no_toggle 1` | init.qcom.rc:568 | radio_prop? (prefix `persist.radio`→radio_prop in A10) | watch (vendor_init set on radio_prop not in the 29.0 set) |
| `persist.sys.usb.config mass_storage` | init.qcom.rc:1012 (`on charger`) | system_prop | OK (`system_prop_29_0` set, 4674) |
| `ro.sf.lcd_density ${vendor.display.lcd_density}` | init.qcom.rc:1025 | ro | **write-once** — set `ro.sf.lcd_density=480` in device `system.prop` instead (§3.3) |
| `rild.libpath ${vendor.rild.libpath}` | init.qcom.rc:1046 | ro? | watch; qcrild does not use it |
| `ro.radio.noril ${ro.vendor.radio.noril}` | init.qcom.rc:1049 | ro | write-once; fires only when `ro.vendor.radio.noril=*` set |
| `ro.opengles.version ${vendor.opengles.version}` | init.qcom.rc:1087 | ro | **write-once** — A16 system sets its own; harmless fail |
| `ro.vendor.gpu.available_frequencies ${vendor.gpu.available_frequencies}` | init.qcom.rc:1091 | ro.vendor | OK (partner prefix) |
| `persist.vendor.phone.test ${ro.serialno}` | init.qcom.rc:1120 | vendor | OK |
| `vendor.usb.controller ${sys.usb.controller}` | init.qcom.rc:1124, init.target.rc:212 | vendor | OK |
| `persist.vendor.phone.serialno ${persist.sys.phone.serialno}` | init.qcom.rc:1128 | vendor | OK |
| `ro.boot.serialno`, `ro.serialno` | init.qcom.rc:1130-1131 | ro (bootloader/init already set `ro.boot.serialno`; system sets `ro.serialno`) | **write-once → fail** (§3.3) |
| `dalvik.vm.heapgrowthlimit 512m/256m/128m/96m` | init.target.rc:216-224 | dalvik_prop | **known-good** (LOS 23.2 keeps same blocks at init.target.rc:317-327) |
| `persist.hardware.sku nfc`, `ro.boot.product.hardware.sku nfc` | init.nfc.sec.rc:16-17 | exported props | OK per R3-50 (`vendor_init` set allowed) |
| `ro.telephony.iwlan_operation_mode "legacy"` | init-qcril-data.rc:2 | ro | block never fires (platform≠msmnile) |
| `sys.usb.config`, `sys.usb.state`, `sys.usb.configfs`, `sys.mtp.device_type`, `persist.sys.usb.config` | usb rc / factory rc | exported types | watch; standard vendor USB writes in A10, same compat types in A16 |

### 2.6 `on` event triggers used by stock vendor rc

`early-init` (init.qcom.rc:34, init.target.rc:30,36), `init` (:58, target:39), `early-fs` (target:55 `start vold`), `fs` (target:58 `mount_all /vendor/etc/fstab.qcom --early`, restorecon /mnt/vendor/persist), `post-fs` (target:65, ipacm/ipacm-diag `on post-fs`), `late-fs` (target:76 `wait_for_prop hwservicemanager.ready true`, `exec_start wait_for_keymaster`, `mount_all /vendor/etc/fstab.qcom --late`), `early-boot` (init.qcom.rc:74, target:73), `post-fs-data` (12 blocks), `boot` (10), `charger` (4), `late-init` (1). All exist in A16 (fs_mgr `mount_all --early/--late` still supported, builtins.cpp:610-660). Only `fs` uses `restorecon_recursive /mnt/vendor/persist` (target:62) — valid and needed for persist labels.

### 2.7 Boot props the vendor rc depends on

| prop | set by | used at |
|---|---|---|
| `ro.hardware=qcom` | bootloader/cmdline (`androidboot.hardware`) | init.rc:10 import name |
| `ro.boot.bootdevice` | bootloader | init.target.rc:48-49 (`/dev/block/platform/soc/${ro.boot.bootdevice}` symlink), init.recovery.qcom.rc |
| `ro.boot.nfc=true` | bootloader (`androidboot.nfc`) → stock init.nfc.sec.rc:15, nfc rc:7 | NFC SKU gate (r3_50) |
| `ro.boot.serialno` | bootloader/init | init.qcom.rc:1119 block (Vsmart serialno sync) |
| `ro.boot.usbconfigfs` | bootloader | init.qcom.usb.rc:128 |
| `ro.boot.buyercode=RUS` | bootloader; read by stock init via `/sys/class/vsm/oeminfo/buyer_code`; kernel cmdline `androidboot.buyercode` | R3-50/R3-93 (not used by crDroid — device.mk bakes RUS props) |
| `ro.crypto.state=encrypted`, `ro.crypto.type=file` | A16 init/vold (FBE) | init.time_daemon.rc:7 (duplicate block) |
| `ro.vendor.*` (display density, gpu freqs, media target, radio.noril, ims status) | vendor scripts / HALs | partner triggers |
| `ro.actionable_compatible_property.enabled=true` | A16 system build.prop | gates §2.1(2) |
| `ro.vndk.version=29` | stock vendor/default.prop | VNDK namespace selection; A16 must keep VNDK 29 support (R3-04 §5.5) |
| `ro.product.property_source_order` | A16 init reads; stock value `csc,odm,vendor,product,product_services,system` | **invalid on A16** (`product_services`/`csc` rejected → falls back to default order `product,odm,vendor,system_ext,system`, property_service.cpp:889-905) — do not carry stock value |

---

## 3. Key risks for the A16 mixed build → concrete patches (file:line)

### 3.1 Property-trigger rejects (`IsActionableProperty` / `CanReadProperty`)

Nothing in stock vendor rc has invalid syntax; the only parse-time risk is the §2.3 gate. If a trigger prop is denied, that `on` block is silently lost (dmesg: `ParseTriggers() failed: unexported property trigger found: <prop>`) — the service in it never starts. Known-affected / worth patching:

- `hw/init.target.rc:460-467` — `on property:init.svc.hwcomposer-2-1=stopped|running|restarting` → wrong name (`vendor.hwcomposer-2-3` is the service, see `android.hardware.graphics.composer@2.3-service.rc:1`) **and** non-partner. Patch: `init.svc.vendor.hwcomposer-2-3` (LOS 23.2 uses the partner form `init.svc.vendor.hwcomposer-2-4`); or delete the 3 blocks together with the `ppd` stanza (binary missing).
- `vendor/etc/init/android.hardware.drm@1.2-service.widevine.rc:1-10` — `on property:init.svc.mediadrm=running` (non-partner) → `mkdir /data/vendor/mediadrm 0770 media mediadrm` + `start vendor.move_data_sh` (binary `/system/bin/move_widevine_data.sh` absent). Patch: move the `mkdir` to `on post-fs-data`, delete the `start` line and the `vendor.move_data_sh` stanza (R3-65 §4.3 C). Keep the `vendor.drm-widevine-hal-1-2` stanza (12-24) untouched.
- `hw/init.qcom.rc:531-532` — `on property:init.svc.wpa_supplicant=stopped` → `stop dhcpcd` (untyped prop, binary missing): delete block.
- `hw/init.qcom.usb.rc` + `hw/init.msm.usb.configfs.rc` — 225+220+35 triggers on `sys.usb.config|configfs|ffs.ready` (exported_system_radio_prop/exported_ffs_prop in A10). If A16 denies them, USB configfs blocks are lost (USB/adb/mtp dead). Mitigation if that happens: keep only `android.hardware.usb@1.0-service.rc` (`vendor.usb-hal-1-0`) and rely on A16's own `/system/etc/init/hw/init.usb.configfs.rc` (generic, same property names, runs in init context) as LOS 23.2 does (LOS dropped `init.qcom.usb.rc`). Check first-boot dmesg.
- `hw/init.qcom.rc:1127-1133` — `on property:persist.sys.phone.serialno=*` → three `setprop ro.*`; block never fires on the phone (prop unset) → delete 1127-1132 (optional).
- `hw/init.target.rc:516-532` — `persist.sys.gamemode` → sysfs writes (cpu0/cpu7 cpufreq, kgsl). Keep; `cpu7` exists on SM6125; if prop denied the block is lost (game mode only, not boot-critical).
- `ro.crypto.*` block (init.time_daemon.rc:7): duplicate of class-main `time_daemon`, delete block optional.

### 3.2 Never-firing / wrong triggers, undefined targets, ordering

- `start rmt_storage` (init.target.rc:104) — undefined name (service is `vendor.rmt_storage`, auto-started by class core). `do_start` logs `service rmt_storage not found` (builtins.cpp:731-734); harmless; same in LOS 23.2.
- `start rfs_access` (init.target.rc:105) — no such service anywhere in A16 vendor/system → log line only. Same in LOS 23.2.
- `start wcnss-service` (init.qcom.rc:565) — no `wcnss-service` service defined in vendor rc or stock system rc (it came from a stock system rc that crDroid 16 will not have) → log line only; WiFi uses `vendor.wifi_hal_legacy` + `cnss-daemon`.
- `exec_start wait_for_keymaster` (init.target.rc:78 and 100) — system service defined in `/system/etc/init/wait_for_keymaster.rc` (stock system has it; A16 AOSP keymaster still ships it). Verify its presence in the crDroid 16 system image; if absent, delete both lines.
- `on boot → start wt_tee_check` (init.target.rc:504-505) + `seclabel u:r:tee:s0` (513) — Wingtech TEE set; binary exists; domain `tee` is a platform domain in AOSP and stock policy refers `tee_29_0` via mapping. If the `seclabel` is rejected the service fails to start (only a log). Recommend drop the `on boot` line (and the disabled stanza) — factory check only.
- `insmod .../qca_cld3_wlan.ko` (init.target.rc:168) — path under `/vendor/lib/modules/`; must exist in the vendor module set (`prebuilts/kernel` TODO in R3-85 README); verify module list (R3-106).
- Ordering: vendor `on early-init` (modprobe audio_aw882xx etc., init.target.rc:30-37; `mount debugfs`, symlinks init.qcom.rc:34-56) runs before system early-init — unchanged from stock. Generic AOSP USB rc is imported after vendor rc — vendor `sys.usb.config` blocks queue first; identical to stock A10 coexistence.
- `early-fs → start vold` (init.target.rc:55-56): `vold` is a system service (A16 vold.rc) — fine.

### 3.3 `ro.*` / system-property `setprop` that fails on A16 (write-once)

| file:line | line | effect on A16 | patch |
|---|---|---|---|
| hw/init.qcom.rc:1025 | `setprop ro.sf.lcd_density ${vendor.display.lcd_density}` | A16 system sets `ro.sf.lcd_density` (or leaves it unset → this sets it late, after SurfaceFlinger read?). Stock runs it from `on property:vendor.display.lcd_density=*` fired by init.qcom.early_boot.sh at early-boot. | put `ro.sf.lcd_density=480` in device `vendor.prop`/`system.prop` (R3-85) and keep the line (it fails harmlessly) |
| hw/init.qcom.rc:1130-1131 | `setprop ro.boot.serialno …`, `setprop ro.serialno …` | `ro.boot.serialno` already set by bootloader; `ro.serialno` by init → "Read-only property was already set" | delete Vsmart serialno sync block 1127-1132 |
| hw/init.qcom.rc:163 | `ro.telephony.call_ring.multiple false` | likely set by telephony/product props → write-once fail | move to device `system.prop` if needed |
| hw/init.qcom.rc:1087 | `ro.opengles.version ${vendor.opengles.version}` | system sets its own `ro.opengles.version` in A16 → fail | ignore |
| hw/init.qcom.rc:1046,1049 | `rild.libpath`, `ro.radio.noril` | ro; fires only if vendor prop set by class_main | ignore / qcrild path does not use `rild.libpath` |
| hw/init.qcom.rc:1120,1124,1128 | `persist.vendor.phone.test`, `vendor.usb.controller`, `persist.vendor.phone.serialno` | vendor props → OK | keep or drop with block |
| hw/init.qcom.rc:1013 | `load_system_props` | deprecated no-op in A16 (logs INFO) | harmless |
| hw/init.qcom.rc:1091 | `ro.vendor.gpu.available_frequencies` | vendor prefix → OK | keep |

### 3.4 Missing binaries → exec failures (disable list)

Every stanza of §1.9 (45 stanzas / 33 binaries). If left in place, init logs `Could not start service …: No such file or directory` (or the fork/exec fails at class start) — no boot hang, but noisy and misleading `init.svc.*=stopped`.

**Non-disabled missing-binary stanzas (14) — these auto-start and fail at boot unless `disabled` is added or the stanza is removed**:
`vendor.qdmastatsd` (init.qdmastats.rc:28, late_start), `nqnfcinfo` (:434, late_start, oneshot), `vendor.sensors` (:608, early_hal, sscrpcd), `ptt_socket_app` (:724, main, oneshot), `qvop-daemon` (:837, late_start), `qseeproxydaemon` (:1001, late_start), `esepmdaemon` (:1006, core), `seemp_healthd` (:1051, late_start), `chre` (:1069, late_start), `sec_nvm` (init.target.rc:81, core), `spdaemon` (init.target.rc:237, core), `qfp-daemon` (init.target.rc:487, late_start), `energy-awareness` (init.target.rc:492, main, oneshot), `smcinvoked` (init.target.rc:498, main).

The other 31 missing-binary stanzas are `disabled` (never start) — harmless if left, but delete them to keep the rc honest. Also: `ftmd` (:595) is `disabled` and runs `/system/bin/logwrapper /system/bin/ftmdaemon` (ftmdaemon missing); `qbcharger` (:929) is `disabled` and uses `/charger -m 1` (exists in stock system root; A16 path unverified).

### 3.5 vendor_init neverallow / SELinux (R3-06)

- Prebuilt stock vendor policy + A16 plat + mapping/29.0 compiles on-device with `-N` (R3-06 Test A, 1,048,746 B) → **neverallows are not enforced on the device-built policy** (Option B, prebuilt vendor). With Option A (vendor sepolicy rebuilt from source), `vendor_init.te` must grant at least what the try to do below; the stock allow list is `vendor_sepolicy.cil:4670-4700,6273-6294` (`vendor_init_29_0` set: system_prop, exported_system_prop, config_prop, vendor_usb_prop, vendor_audio_prop, vendor_radio_prop, vendor_display_prop, vendor_gralloc_prop, vendor_gpu_prop, public_vendor_default_prop, sensors_prop, vendor_bluetooth_prop, vendor_per_mgr_prop, vold_prop_29_0, vendor_hvdcp_opti_prop, vendor_sys_video_prop_29_0, vendor_wigig_prop, vendor_qspm_prop, vendor_mpctl_prop, vendor_disable_spu_prop; read: default_prop_29_0, system_prop_29_0, config_prop_29_0 + same vendor props).
- Domain names referenced by stock rc `exec`/`seclabel`: `u:r:vendor_modprobe:s0` (init.qcom.rc:56, init.target.rc:31,37), `u:r:qti_init_shell:s0` (init.qcom.rc early-boot `init.qti.can.sh`), `u:r:tee:s0` (init.target.rc:513), `u:r:logdumpd:s0` (init.qcom.rc:1031). `vendor_modprobe`, `qti_init_shell`, `logdumpd` are vendor-declared types in stock vendor CIL (r3_06 list) → OK with prebuilt vendor policy; LOS 23.2 renamed qti_init_shell → `vendor_qti_init_shell` for its source-built policy (Option A delta). `tee` must exist in A16 plat (platform domain) — if not, drop the wt_tee_check line.
- `chown/chmod` in vendor rc on sysfs/device nodes need vendor_init `setattr`/`write` on those types in the compiled policy (stock grants them; unchanged by prebuilt vendor policy). If Option A rebuild: carry the stock vendor `genfscon`/file_contexts and allow rules or these lines get denials.

### 3.6 Paths, permissions, labels

- `/system/vendor` → resolved by the A16 build (§1.10). `/odm/*` → resolved (create_root_structure.mk:75-96). `/mnt/vendor/persist` → mounted by `mount_all /vendor/etc/fstab.qcom` (stock fstab kept; r3-04 §5.2), chown/chmod/restorecon lines (init.target.rc:60-63) ok.
- `/dev/block/bootdevice` → hw/init.target.rc:49 symlink from `ro.boot.bootdevice` (1d84000.ufshc stock; ginkgo kernel DT is `4804000.ufshc` — **the symlink is by name so both fine**; only the vsm stub's default path matters, §3.8).
- chown targets that exist only with the right kernel: `/dev/fpsensor` (init.target.rc:52-53, init.fpsensor.rc:2-3), `/dev/hardwareinfo` (:70-71), `/sys/class/capsense/reg_ch0` (:95-96), `/sys/class/vsm/...` (:159-172), `/sys/devices/soc/soc:qcom,msm_smartpa`? (smartpa lines inside `on boot`), `/dev/ipa` (:74). Missing nodes are just init log lines (chown/chmod/write failures do not abort). Keep.
- No `chcon`/`restorecon` on `/data/vendor/*` from vendor rc — the mkdir/chown lines in init.qcom.rc `on post-fs-data` (268-432) are label-safe (file_contexts from stock vendor policy).

### 3.7 Duplicate action blocks / ordering notes

- `hw/init.qcom.rc` is imported at init.rc:10, so its `on post-fs-data` (268-432) mkdir/chown/copy block runs before system `post-fs-data` blocks? (Queue order: vendor blocks are appended at parse position line 10 → vendor `on <event>` blocks appear before the system `on <event>` blocks whose headers are after line 10.) Same as stock A10; nothing to change.
- A16 `init.usb.rc`/`init.usb.configfs.rc` (generic) define actions on the same `sys.usb.config=… && sys.usb.configfs=1` triggers after the vendor ones → vendor runs first, AOSP generic second (in A16 the generic files write `/config/usb_gadget/g1/...` as init; in stock A10 same coexistence). If USB misbehaves, first suspect this double-handling; LOS 23.2's solution = don't ship stock USB rc at all.

### 3.8 Vsmart / vsm specifics (R3-93)

- `hw/init.target.rc:159-165` chown/chmod `/sys/class/vsm/tsp/{doubletap_enable,get_ic_name,get_ic_vendor,get_fw_ver_ic,get_fw_ver_bin,fts_test}` (0660 doubletap) — provided by stock synaptics_tcm `vsm_sysfs_init()` (`CONFIG_SYSFS_VSM_CLASS`); R3-93 stub provides only `vsm/oeminfo/{buyer_code,sku}` — the ginkgo touch driver must keep the vsm tsp attrs (R3-53 touch) or these chowns fail (log only; `fts_test` does not exist even in stock kernel).
- `hw/init.target.rc:171-172` chown 0664 `/sys/class/vsm/oeminfo/buyer_code` — **needs R3-93 `vsm_oeminfo.c`**; ginkgo UFS node is `soc/4804000.ufshc/by-name/oeminfo`, stock juniper `1d84000.ufshc`; stub default path is stock's → set DT prop `vsm,oeminfo-path` (R3-93 §1.1). Stock init reads buyer code (`ro.boot.buyercode=RUS` also in cmdline); crDroid does not need it (device.mk bakes RUS props) but the chown is harmless.
- `hw/init.qcom.rc:1118-1125` Vsmart patch (`#add by NhatND3 for serialno sync nv2497`): `on property:ro.boot.serialno=*` → setprop + write iSerial/serialnumber + start `vendor.qcom-usb-sh`. Keep 1119-1125 (works: `ro.boot.serialno` non-empty, partner prefix); lines 1127-1132 (`persist.sys.phone.serialno` block with ro writes) → delete.
- `vendor/bin/init.qcom.early_boot.sh` sets `vendor.display.lcd_density 480`, `vendor.opengles.version`, `vendor.media.target.version`, `vendor.chre.enabled 0`, `ro.vendor.alarm_boot`, `vendor.gpu.available_frequencies`, `ro.hw.nav_keys`…: stock script runs from init.qcom.rc `on early-boot exec`; keep (script is a vendor blob, Vsmart-edited density 480 incl. `init.qcom.post_boot.sh:708` Vsmart custom).
- No vsm service in vendor rc; `system/framework/services.jar` + VinSupportTool.apk readers are platform side (gone in crDroid; optional nodes absent → harmless per R3-93).

### 3.9 Patch summary table (the vendored copy = files to override in the device tree, §4.2/4.4)

| # | stock file | stock line(s) | change | why |
|---|---|---|---|---|
| P1 | hw/init.target.rc | 460-467 | delete the three `init.svc.hwcomposer-2-1` blocks (or rewrite to `init.svc.vendor.hwcomposer-2-3`) | wrong name + non-partner trigger; ppd binary missing |
| P2 | hw/init.target.rc | 504-513 | delete `on boot start wt_tee_check` + stanza (or at least line 513 `seclabel u:r:tee:s0`) | Wingtech TEE check; domain risk; non-essential |
| P3 | hw/init.target.rc | 78, 100 | keep if crDroid 16 has system `wait_for_keymaster` service, else delete | 3.2 |
| P4 | hw/init.target.rc | 159-172 | keep (R3-93 stub + tsp attrs) | vsm sysfs; failure = log only |
| P5 | hw/init.target.rc | 215-224 | keep (LOS 23.2 keeps) | dalvik.vm.heapgrowthlimit |
| P6 | hw/init.qcom.rc | 531-532 | delete `on property:init.svc.wpa_supplicant=stopped → stop dhcpcd` | non-partner prop + missing binary |
| P7 | hw/init.qcom.rc | 1118-1125 | keep (`ro.boot.serialno` block) | partner prefix; starts `vendor.qcom-usb-sh` |
| P8 | hw/init.qcom.rc | 1127-1132 | delete `persist.sys.phone.serialno` block (ro.* write-once) | 3.3 |
| P9 | hw/init.qcom.rc | 1024-1025 | keep, but pre-set `ro.sf.lcd_density=480` in device props | write-once |
| P10 | hw/init.qcom.rc | 595-600 (`ftmd`), 602-606 (`qmiproxy`), 625? etc. | disable stanzas of §1.9 | missing binaries |
| P11 | hw/init.qcom.factory.rc | whole file (22 stanzas) | replace with an **empty rc** (keeps import at init.qcom.rc:31 valid) | factory/FTM only; `ro.bootmode`, `ro.factory_mode`, `vendor.sys.boot_mode` triggers |
| P12 | android.hardware.drm@1.2-service.widevine.rc | 1-10 | replace lines 1-3 by `on post-fs-data` mkdir (keep media mediadrm 0770); delete `vendor.move_data_sh` service (5-10) | `init.svc.mediadrm` non-partner; missing binary |
| P13 | init.time_daemon.rc | 7-8 | delete duplicate `on post-fs-data && ro.crypto.*` block | hw/init.qcom.rc:1038 wins |
| P14 | init-qcril-data.rc | 1-2 | delete (dead on trinket: `ro.board.platform=msmnile`) | non-partner trigger, never matches |
| P15 | (optional) hw/init.qcom.usb.rc + hw/init.msm.usb.configfs.rc | all | keep unless boot dmesg shows trigger rejects; fallback: remove both (A16 generic USB rc takes over) + drop `vendor.qcom-usb-sh` start | §3.1/3.7 |
| P16 | init.qcom.rc:220-260 area / `on boot` chown lines | — | keep (stock sysfs chowns) | — |

---

## 4. Recommended minimal vendor init set for crDroid 16 + overlay approach

### 4.1 Keep as stock blobs (no edit) — in `device/vsmart/juniper/proprietary-files.txt` (lines 33-117, as of audit)

- All 82 top-level `vendor/etc/init/*.rc` except the 3 patched ones (widevine rc, init.time_daemon.rc, init-qcril-data.rc) — the 3 can stay in proprietary-files.txt as `-vendor/etc/init/<file>` + device prebuilt (or be kept unmodified if you accept the harmless blocks; minimal-effort variant: keep time_daemon/qcril-data as-is, only widevine rc must change).
- `hw/init.qcom.rc`, `hw/init.target.rc`, `hw/init.qcom.usb.rc`, `hw/init.msm.usb.configfs.rc` (patched copies for the first two, see P1-P10), `hw/init.qcom.factory.rc` → empty override (P11).
- `vendor/bin/*.sh` scripts: keep all (init.qcom.early_boot.sh, init.qcom.post_boot.sh, init.class_main.sh, init.qcom.sh, init.qcom.sensors.sh, init.qcom.usb.sh, init.qcom.class_core.sh, init.qti.chg_policy.sh, init.qcom.crashdata.sh, init.qti.fm.sh, init.qti.ims.sh, init.qcom.sdio.sh, init.crda.sh, init.mdm.sh, init.qcom.coex.sh, init.qcom.efs.sync.sh, qca6234-service.sh). Several reference `/system/bin/*` tools that no longer exist (e.g. `move_wifi_data.sh`, `init.qcom.sdio.sh` helpers) — they only run when their service is triggered; missing-binary stanzas disabled per §4.3.
- Properties: stock `vendor/build.prop`, `vendor/default.prop` as blobs (keep `ro.vndk.version=29`); **do not** carry stock `ro.product.property_source_order` (`csc,odm,vendor,product,product_services,system` — invalid on A16, falls back to default order; r3_50).

### 4.2 Patch in the device tree (4 rc files + 1 empty) — files to ship under `device/vsmart/juniper/rootdir/etc/`

| device-tree file | from stock | changes |
|---|---|---|
| `rootdir/etc/init.qcom.rc` → `/vendor/etc/init/hw/init.qcom.rc` | hw/init.qcom.rc | P6, P8, P10 (disable missing-binary stanzas), optional P9 pre-set |
| `rootdir/etc/init.target.rc` → `.../hw/init.target.rc` | hw/init.target.rc | P1, P2, P3, P10 |
| `rootdir/etc/init.qcom.factory.rc` → `.../hw/init.qcom.factory.rc` | hw/init.qcom.factory.rc | **empty** (comment-only) file |
| `rootdir/etc/android.hardware.drm@1.2-service.widevine.rc` → `/vendor/etc/init/` | same name | P12 |
| (optional) `rootdir/etc/init.time_daemon.rc`, `init-qcril-data.rc` | | P13, P14 |

Existing files (as seen in R3-85 tree): `rootdir/Android.bp` installs `fstab.qcom` (vendor:true) and `init.juniper.rc` (`sub_dir: "init"`, vendor:true); `rootdir/etc/init.juniper.rc` (17 lines) sets `persist.hardware.sku nfc` on `ro.boot.product.hardware.sku=nfc` (duplicate of init.nfc.sec.rc:16 — harmless). Add one `prebuilt_etc` per patched rc, e.g.:

```bp
prebuilt_etc {
    name: "init.target.rc",
    src: "etc/init.target.rc",
    sub_dir: "init/hw",
    vendor: true,
}
```

and add the module names to `PRODUCT_PACKAGES` in `device.mk` next to `init.juniper.rc`.

### 4.3 Disable / drop list (in the vendored copies, or leave and ignore — logs only)

- **Factory file**: entire `hw/init.qcom.factory.rc` (22 stanzas: fastmmi, vendor.mmid, mmi_diag, 19× vendor.audio_tc*).
- **Every stanza from §1.9** (33 binaries / 45 stanzas). Minimum must-disable = the non-disabled ones that auto-start: `vendor.sensors` (sscrpcd, :608), `chre` (:1069), `qfp-daemon` (target:487), `energy-awareness` (target:492), `smcinvoked` (target:498), `qvop-daemon` (:837), `seemp_healthd` (:1051), `qdmastatsd` (init.qdmastats.rc:28), `nqnfcinfo` (:434), `ptt_socket_app` (:724), `esepmdaemon` (:1006), `qseeproxydaemon` (:1001), `spdaemon` (target:237), `sec_nvm` (target:81), `ftmd` (:595 — `ftmdaemon` missing). Add `disabled` or delete stanza.
- **Legacy/wrong (category b)** not missing-binary: `vendor.ril-daemon2/3`, `vendor.move_data_sh`, `vendor.move_time_data`, `vendor.move_wifi_data`, `vendor.hwcomposer-2-3` (if built composer 2.4 is shipped per R3-65 D5), `vendor.qt.hardware.display.allocator` (idem), `vendor.drm-hal-1-0` / `vendor.drm-clearkey-hal-1-2` / `vendor.cas-hal-1-1` / `vendor.configstore-hal` / `alarm-hal-1-0` / `qti_esepowermanager_service` / `qdcmss` / `wfd*` / `wigig*` / `fstman*` / `hostapd_fst` / `vendor.fm` / `vendor.qti.hardware.factory` — harmless to keep (disabled or unused) except where a built module takes the same HAL name/instance (composer, allocator, clearkey, cas, camera per R3-65) — then the stock stanza must be removed or the built one wins/conflicts.
- **Vsmart/diag (category c)** beyond to factory: `diag_mdlog_start/stop`, `qlogd`, `vendor.LKCore-*`, `vendor.bt_logger`, `drmdiag`, `vendor.ssr_diag`, `vendor.ss_ramdump`, `vendor.ssr_setup` (LOS keeps ssr_*), `crashdata-sh`, `logdumpd`, `profiler_daemon`, `bugreport`, `wt_tee_check`, `vendor.qdmastatsd`, `nqnfcinfo`, `qcomsysd`, `iop`, `vendor.ssgtzd`? (a).
- **Never touch / never disable** (boot-critical): `vendor.qseecomd`, `qseecom-service`, `keymaster-4-0`, `gatekeeper-1-0`, `vndservicemanager`, `vendor.qrtr-ns`, `irsc_util`, `vendor.rmt_storage`, `vendor.tftp_server`, `vendor.pd_mapper`, `vendor.per_mgr`/`per_proxy`, `vendor.hvdcp_opti`, `vendor.qti-chg-policy-sh`, `thermal-engine`, `vendor.thermal-hal-1-0`, `health-hal-2-0`, `charger` (charger mode), `vendor.audio-hal-2-0`, `vendor.media.omx`, `vendor.qcrild*` chain (`qcom-c_main-sh` chain), `vendor.dataqti/dataadpl`, `vendor.netmgrd`, `vendor.port-bridge`, `vendor.ipacm(-diag)`, `dpmQmiMgr`, `vendor.cnd`, `cnss-daemon`, `vendor.wifi_hal_legacy`, `wpa_supplicant`, `hostapd`, `vendor.bluetooth-1-0-qti`, `gnss_service`, `vendor.tlocd`, `loc_launcher`, `mlid`, `ssgqmigd`, `vendor.sensors-hal-1-0`, `vendor.sensors.qti`, `vendor.fps_hal`, `nfc_hal_service`, `vendor.light-hal-2-0`, `vendor.vibrator-1-0`, `vendor.power-hal-1-0`, `vendor.usb-hal-1-0`, `android.hardware.usb`, `display-color-hal-1-0`, `qdutils_disp-1-0`, `vendor.qrtr-ns`, `vTzService`, `soter-1-0`, `tui_comm-1-0`, `qteeconnector-hal-1-0`, `cryptfshw-1-0`, `adsprpcd*`, `cdsprpcd`, `vendor.atfwd`.

### 4.4 Device-tree mechanics

1. In `device/vsmart/juniper/proprietary-files.txt` replace each patched rc hash line by its negation, e.g. `-vendor/etc/init/hw/init.target.rc`, `-vendor/etc/init/hw/init.qcom.rc`, `-vendor/etc/init/hw/init.qcom.factory.rc`, `-vendor/etc/init/android.hardware.drm@1.2-service.widevine.rc` (extract-utils `-` prefix = do not extract; the format is the LineageOS tools/extract-utils format per the file header).
2. Ship the patched copies under `device/vsmart/juniper/rootdir/etc/` and add `prebuilt_etc { … sub_dir: "init/hw", vendor: true }` (hw) or `sub_dir: "init"` (top-level) in `rootdir/Android.bp`; add module names to `PRODUCT_PACKAGES`.
3. Alternative if you prefer not to ship patched rc: keep stock blob and put **additive** rc in `rootdir/etc/init.juniper.rc`, e.g. `on property:ro.boot.product.hardware.sku=nfc → setprop persist.hardware.sku nfc` (already there), plus a new vendor-prefixed service/trigger; but you **cannot** remove stock stanzas additively — hence the 4 overrides.
4. `hw/init.qcom.rc:32` import of `init.qcom.test.rc` stays missing (tolerated) — do not create it.
5. Contents of `init.juniper.rc` (R3-85): fine as is; optionally add `on post-fs-data: mkdir /data/vendor/mediadrm 0770 media mediadrm` here instead of patching widevine rc (P12 reduced to deleting lines 1-10 there).

### 4.5 Verification checklist on first boot (dmesg, vendor_init context)

`dmesg | grep -E "ParseTriggers|unexported property trigger|Read-only property|Could not start service|service .* not found|command .* not found"` — every line tells which patch from §3 was needed; `getprop | grep -E "init.svc.(vendor.|qcom-c|vendor.sensors|vendor.data|vendor.qcril)"`; `logcat -b all | grep -iE "vintf|hwservicemanager|servicemanager"`.

---

## 5. Evidence index

- Stock rc: `E:\wsl\stock\tree\vendor\etc\init\*.rc` (82), `hw\{init.qcom.rc, init.target.rc, init.qcom.usb.rc, init.msm.usb.configfs.rc, init.qcom.factory.rc}`; line refs throughout are from these files.
- Stock listings: `E:\wsl\stock\ls_vendor.txt` (3499), `ls_system.txt` (3624), `ls_product.txt` (1070, `size path`); re-verified with `debugfs -R "stat <p>" /root/stock/{system,vendor}.img` (WSL Debian) on 2026-12-21.
- Service table: `agents_out/r3_04_stock_inventory.md` §3.1-3.3 (206 rows; this report regenerates it with cat/trigger columns from the same files).
- A16 init: `agents_out/_r3_vndk29/system_core.a16/init/{action_parser.cpp (39-59,61-81,94-129,133-167), action.cpp (159-161,194-203), property_service.cpp (153-167,406-408,875-909), subcontext.cpp (358-360), builtins.cpp (610-660,708-710,731-734,1078-1081)}; rootdir/init.rc:7-15; rootdir/create_root_structure.mk:47-52,75-96; rootdir/init.usb.configfs.rc.
- A16 build: `agents_out/_r3_vndk29/build.a16/core/Makefile:3284-3303,3412-3417` (compat symlinks); `build.a16/core/board_config.mk:673-694` (BOARD_USES_VENDORIMAGE); `build_soong.a16/scripts/gen_build_prop.py:303` (actionable_compatible_property).
- Sepolicy: `agents_out/r3_06_sepolicy.md` §0-§4; `agents_out/_r3_sepolicy/stock_selinux/vendor_etc_selinux/selinux/vendor_sepolicy.cil:4670-4700,6273-6294`; `system_etc_selinux/selinux/plat_property_contexts`, `vendor_etc_selinux/selinux/vendor_property_contexts` (A10 types §2.3).
- LOS 23.2 A16 reference: `agents_out/_r3_78/clones/los_sm6125-common_23.2/rootdir/etc/init.qcom.rc` (796 lines; `vold.decrypt` 445-447, `sys.boot_completed` 405/548, `init.svc.vendor.charger` 730, `vendor.opengles.version` 771, `vendor.gpu.available_frequencies` 775), `init.target.rc` (396 lines; `init.svc.vendor.per_mgr` 305, `sys.shutdown.requested` 308, `vendor.display.lcd_density` 317-327, `init.svc.vendor.hwcomposer-2-4` 350-356), `rootdir/Android.bp` (prebuilt_etc init/hw), `common.mk:217-262`; `los_ginkgo_23.2/rootdir/etc/{init.device.rc,init.fingerprint.rc}`.
- Related reports: r3_50 (NFC SKU props, property_source_order, /odm), r3_65 §4.3 (widevine rc, B8 rc deltas), r3_93 (§1 vsm ABI, `vsm,oeminfo-path`, 4804000.ufshc), r3_94 (kernel), r3_85 (device tree state: `rootdir/Android.bp`, `rootdir/etc/init.juniper.rc`, `device.mk` PRODUCT_PACKAGES).
- Device-tree state read (not modified): `device_tree_crdroid16/device/vsmart/juniper/{rootdir/Android.bp, rootdir/etc/init.juniper.rc, device.mk:20-40, proprietary-files.txt:33-117}`.
- Trigger statistics: inline Python scan of all 87 rc files (384 `on` lines, 233 `&&`, 21 wildcards, 40 partner props / 72 occ., 32 non-partner / 529 occ.); missing-binary check: inline Python against `ls_*.txt` + debugfs.

