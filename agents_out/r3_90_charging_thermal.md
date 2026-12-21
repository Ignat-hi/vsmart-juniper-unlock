# R3-90 — Charging / battery / thermal / health HAL stack for juniper (SM6125) under crDroid 16 (Android 16 / LOS 23.2)

Status: COMPLETE
- Date: 2026-12-21
- Agent: R3-90 (replacement for R3-16, which stalled on context overflow). Host-only, no adb, no tracked files edited, no commit/push.
- Scope: stock health/charging/thermal/power HAL inventory + versions (VINTF), binaries/libs/configs, kernel drivers (qpnp-smb5 / PMI632 / ADC / QG / tsens), why the TWRP 12.1 `health@2.0` lookup fails, Android 16 HAL requirements (FCM 202504: AIDL health/thermal/power vs HIDL), what breaks with stock vendor, porting steps, known SM6125 issues.
- Method: stock vendor listing `E:\wsl\stock\ls_vendor.txt` + extracted files `E:\wsl\stock\tree\vendor\...`; stock VINTF `device_tree_extracted/configs/vendor_vintf_manifest.xml`; DT `refs/_dtb_split/07.dtb`; TWRP 12.1 source + build tree in WSL (`/root/twrp`); scratch `/root/r3_16`, `agents_out/_r3_thermal/`; LineageOS 23.2 / android16-release sources via GitHub/Gitiles; prior reports R3-04, R3-11, R3-20, R3-30, R3-34, R3-64.
- Legend: **VERIFIED** = read in local source/listing/log; **WEB** = cited AOSP/LineageOS doc or source; **TO CONFIRM** = on-device check needed (phone not available).

## 0. TL;DR

1. **Stock vendor (Android 10, manifest `target-level="4"`) has only HIDL HALs** for our domain: `android.hardware.health@2.0::IHealth/default`, `android.hardware.power@1.0::IPower/default`, `android.hardware.thermal@1.0::IThermal/default` (plus QTI `vendor.qti.hardware.perf@2.0`, `vendor.qti.esepowermanager@1.0`, `vendor.qti.power.pasrmanager@1.0`). No AIDL HALs, no health 2.1, no thermal 2.0, no `health.storage`, no `power.stats`.
2. **Charging/thermal daemons in stock vendor:** `thermal-engine` (init `class main`, root, 4 sockets), `hvdcp_opti`, `init.qti.chg_policy.sh`, `vendor.qti.hardware.perf@2.0-service`; `charger_monitor` is only an rc name — no such binary exists. `/vendor/etc/thermal-engine.conf` is the **84-byte vendor default ("File empty by default")**: no juniper-specific tuning on stock; mitigation comes from DT/kernel (JEITA, thermal-mitigation table, trips) and baked-in QTI defaults.
3. **Kernel side is complete in the juniper DT** (`07.dtb`): `qcom,qpnp-smb5` (pmi632_charger), `qcom,qpnp-qg` (pmi632_qg, profile `qcom,fenghua_4900mAH` = "K89441_qrd_fenghua_4V4_4920mAh", 4.4 V, 3 A), `smb1355` parallel charger, `pmi632_vadc` (bat_therm LUT), `adc_tm@3500` on pmi632 / `adc_tm@3400` on pm6125, `qcom,spmi-temp-alarm`, `qcom,sm6150-tsens`, and the thermal-zones (pmi632-tz, pm6125-tz, quiet-therm modem trips 80/84/88/92 °C, vsm-pcb-therm-adc, step zones). Stock kernel: `QPNP_SMB5=y QPNP_QG=y SMB1355_SLAVE_CHARGER=y SMB1390_CHARGE_PUMP=y QTI_BCL_PMIC5=y QTI_ADC_TM=y`.
4. **TWRP's `Could not find 'android.hardware.health@2.0::IHealth/default'` is NOT a 2.0-vs-2.1 mismatch.** TWRP's recovery ramdisk does ship a 2.1 service, but recovery init only does `class_start default` (`bootable/recovery/etc/init.rc:76`) and both health rcs in the recovery ramdisk (`android.hardware.health@2.1-service.rc`, `@2.0-service.rc`) are `disabled`, have **no `class` and no `interface` line**. hwservicemanager's lazy start sets `ctl.interface_start=android.hardware.health@2.0::IHealth/default`; init `HandleControlMessage` → `FindInterface(name)` (`system/core/init/init.cpp:430`) looks up `Service::interfaces_` (filled only from `interface` lines, `service_parser.cpp:211`) → nothing → error once per second (`init.cpp:436`); `GetBatteryInfo()` then falls back to "assuming defaults" → 100 %, charging. A *running* 2.1 service would satisfy a 2.0 `getService` (hwservicemanager registers the whole `interfaceChain`, `ServiceManager.cpp:325-348`). Device tree fix already applied: `TW_USE_LEGACY_BATTERY_SERVICES := true` (reads `/sys/class/power_supply/battery/{capacity,status}` directly, `twrp.cpp:426-456`).
5. **Android 16 FCM 202504 (`hardware/interfaces/compatibility_matrices/`) is AIDL-only** for our HALs: `android.hardware.health` 3-4 `IHealth/default`, `health.storage` 1 `IStorage/default`, `android.hardware.power` 5-6 `IPower/default`, `power.stats` 2 `IPowerStats/default`, `android.hardware.thermal` 3 `IThermal/default`; zero HIDL entries. Level 7 (the crDroid sm6125-common `target-level`) requires AIDL health 1, health.storage 1, power 2-3, power.stats, and **HIDL thermal 2.0**; level 6 requires HIDL health 2.1 + HIDL thermal 2.0; level 5 is an empty stub (A30s route).
6. **LOS 23.2 framework still has HIDL fallbacks for health and thermal, none for power hints:** `HealthServiceWrapper.create()` tries AIDL then HIDL (2.x); `ThermalManagerService` tries AIDL → HIDL 2.0 → 1.1 → 1.0; `HintManagerService` waits for AIDL `android.hardware.power.IPower/default` (`ServiceManager.waitForDeclaredService`) and `PowerManagerService` has no HIDL `PowerHalService`/`IPower` client any more.
7. **Port target (copy crDroid sm6125-common):** `android.hardware.health-service.qti` (+ `_recovery`), `vendor.lineage.health-service.default`, `android.hardware.power-service.lineage-libperfmgr` + `powerhint.json`, `android.hardware.thermal-service.qti` (AIDL, fragment declares v2), vendor `thermal-engine` + its rc/conf. Trinket is in `LEGACY_UM_PLATFORMS`: thermal HAL namespace is `hardware/qcom-caf/thermal-legacy-um` with `soong_config_set qti_thermal netlink false`.

## 1. Stock VINTF / HAL inventory

Stock device manifest `device_tree_extracted/configs/vendor_vintf_manifest.xml` opens with `<manifest version="1.0" type="device" target-level="4">` (VERIFIED). Relevant entries (all `<hal format="hidl">`, transport `hwbinder`):

| HAL | version | interface / instance | manifest lines | stock service name | evidence |
|---|---|---|---|---|---|
| android.hardware.health | 2.0 | `IHealth/default` (`@2.0::IHealth/default`) | 149-158 | `health-hal-2-0` | VERIFIED |
| android.hardware.power | 1.0 | `IPower/default` (`@1.0::IPower/default`) | 218-227 | `vendor.power-hal-1-0` | VERIFIED |
| android.hardware.thermal | 1.0 | `IThermal/default` (`@1.0::IThermal/default`) | 308-317 | `vendor.thermal-hal-1-0` | VERIFIED |
| vendor.qti.hardware.perf | 2.0 | `IPerf/default` | 630-639 | `perf-hal-2-0` | VERIFIED |
| vendor.qti.esepowermanager | 1.0 | `IEsePowerManager/default` | (manifest) | `vendor.qti.esepowermanager@1.0-service` | VERIFIED |
| vendor.qti.power.pasrmanager | 1.0 | `IPasrManager/default` | (manifest) | `vendor.qti.power.pasrmanager@1.0-service` | VERIFIED |

- No `android.hardware.health.storage`, no `android.hardware.power.stats`, no `vendor.qti.hardware.charger_monitor` entry in the stock manifest (VERIFIED by grep).
- Stock vendor compatibility matrix `device_tree_extracted/configs/vendor_vintf_compatibility_matrix.xml`: HIDL framework libs (`android.hidl.manager@1.0`, `android.hidl.allocator@1.0`, `android.hidl.memory@1.0`, `android.hidl.token@1.0`, `android.hardware.schedulerservice@1.0`, `android.hardware.sensors@1.0`, `android.hardware.wifi.keystore@1.0`), optional `sigma_miracast`, `<vendor-ndk><version>29</version>`, `<system-sdk><version>29</version>`. This is an Android 10 (FCM 4 / VNDK 29) vendor image.
- Stock **system** side (`ls_system.txt`) ships the HIDL client libs only: `lib64/android.hardware.health@1.0.so`, `android.hardware.health@2.0.so`, `health.storage@1.0.so`, `android.hardware.power@1.0..1.3.so`, `power.stats@1.0.so`, `android.hardware.thermal@1.0.so`, plus vndk-29 copies (`thermal@1.1.so`, `thermal@2.0.so` present in `vndk-29` dir only). Nothing AIDL, no `vendor.lineage.health`.

## 2. Stock binaries, libs, configs, init rc

Source: `E:\wsl\stock\ls_vendor.txt` (line numbers) and extracted `/e/wsl/stock/tree/vendor/...` (VERIFIED).

### 2.1 Binaries

| path | size | role | notes |
|---|---|---|---|
| `vendor/bin/hw/android.hardware.health@2.0-service` | 70312 | HIDL health 2.0 (QTI healthd-ext) | rc line 75 |
| `vendor/bin/hw/android.hardware.power@1.0-service` | 11632 | HIDL power 1.0 | line 83 |
| `vendor/bin/hw/android.hardware.thermal@1.0-service` | 11648 | HIDL thermal 1.0 | line 85 |
| `vendor/bin/thermal-engine` | 8558512 | QTI thermal mitigation daemon | line 189; class main, root, sockets |
| `vendor/bin/hvdcp_opti` | 234968 | QTI HVDCP/charger optimisation daemon | line 60; disabled unless `persist.vendor.hvdcp_opti.start=1` |
| `vendor/bin/init.qti.chg_policy.sh` | 890 | chowns `power_supply/*` nodes to `system.system`, sets `persist.vendor.hvdcp_opti.start 1` | line 361-ish; class core, oneshot, root |
| `vendor/bin/hw/vendor.qti.hardware.perf@2.0-service` | 25392 | QTI perf HAL 2.0 | line 100 |
| `vendor/bin/hw/vendor.qti.esepowermanager@1.0-service` | 11696 | eSE power manager | line 93 |
| `vendor/bin/hw/vendor.qti.power.pasrmanager@1.0-service` | 16432 | PASR power manager | line 110 |
| `vendor/bin/power_off_alarm` | 11552 | alarm/power-off helper | line 159 |
| (no binary) | — | `charger_monitor` | rc defines no `service` for it; `init.qcom.rc:924` has `service charger_monitor /system/bin/charger_monitor` — file absent from stock vendor/system listings (VERIFIED: no `charger_monitor` in `ls_vendor.txt`) |

### 2.2 Libraries

| path | size | role |
|---|---|---|
| `vendor/lib64/hw/android.hardware.power@1.0-impl.so` | 20752 | HIDL power 1.0 wrapper |
| `vendor/lib64/hw/power.qcom.so` | 28216 | QTI power 1.0 impl (perf hints via `vendor.qti.hardware.perf`) |
| `vendor/lib64/hw/power.default.so` | 15128 | AOSP default power 1.0 impl |
| `vendor/lib64/hw/android.hardware.thermal@1.0-impl.so` | 29064 | HIDL thermal 1.0 wrapper |
| `vendor/lib64/hw/thermal.trinket.so` | 36240 | QTI thermal 1.0 impl for trinket (reads thermal zones) |
| `vendor/lib64/libthermalclient.so` | 45144 | thermal-engine client lib |
| `vendor/lib64/libbatterylistener.so` | 42688 | battery listener |
| `vendor/lib64/libsystem_health_mon.so` | 15112 | system health monitor (seemp) |
| `vendor/lib64/libqti-perfd-client.so` / `libqti-perfd.so` / `libperfconfig.so` / `libperfgluelayer.so` / `libmemperfd.so` | 29152 / 205824 / 19952 / 24088 / 28152 | QTI perf stack (used by power.qcom.so and by lineage-libperfmgr in the port) |
| `vendor/lib64/vendor.qti.esepowermanager@1.0.so`, `vendor.qti.power.pasrmanager@1.0.so`, `vendor.qti.hardware.perf@2.0.so` | — | HIDL impl libs |

(32-bit `vendor/lib/...` copies of the same set exist: lines 1350-1390, 1445, 3090-3235 of `ls_vendor.txt`.)

### 2.3 Configs

| path | size | content |
|---|---|---|
| `vendor/etc/thermal-engine.conf` | 84 | `# File empty by default.` / `# Replace contents of this file with custom configuration.` — **no juniper tuning** (VERIFIED, full file) |
| `vendor/etc/powerhint.xml` | 4399 | legacy QTI `powerhint.xml` (pre-libperfmgr format, for `power.qcom.so`) |
| `vendor/etc/perf/{commonresourceconfigs,perfboostsconfig,perfconfigstore,targetconfig,targetresourceconfigs}.xml` | 19038/9844/1344/2280/4942 | QTI perf 2.0 config |
| `vendor/etc/charger_fstab.qti` | 652 | one line: `/dev/block/bootdevice/by-name/persist /mnt/vendor/persist ext4 ... wait` (only that) |
| `vendor/etc/init/hw/init.qcom.rc` | — | `service charger /system/bin/charger` class charger seclabel `u:r:charger:s0` (line 900); `service charger_monitor /system/bin/charger_monitor` (924); `service qbcharger /charger -m 1` (929, `sys.qbcharger.enable`); `service hvdcp ...` (913); `service battery_monitor /system/bin/battery_monitor` (875); `service seemp_healthd /vendor/bin/seemp_healthd` (1051); `on charger` block (1011) |

### 2.4 Init rc (extracted, VERIFIED)

`vendor/etc/init/android.hardware.health@2.0-service.rc`:
```
service health-hal-2-0 /vendor/bin/hw/android.hardware.health@2.0-service
    class hal
    user system
    group system
    capabilities WAKE_ALARM
    file /dev/kmsg w
```
`android.hardware.power@1.0-service.rc`: `service vendor.power-hal-1-0 ... class hal / user system / group system`.
`android.hardware.thermal@1.0-service.rc`: `service vendor.thermal-hal-1-0 ... class hal / user system / group system`.
`vendor.qti.hardware.perf@2.0-service.rc`: `service perf-hal-2-0 /vendor/bin/hw/vendor.qti.hardware.perf@2.0-service` class hal, root.
`vendor.qti.hardware.charger_monitor@1.0-service.rc`: defines `vendor.hvdcp_opti` (class main, system, caps BLOCK_SUSPEND WAKE_ALARM, **disabled**) and `vendor.qti-chg-policy-sh` (class core, root, oneshot, disabled); `on boot` + `on charger` enable/start the chg policy script; `on charger` mounts `/vendor/etc/charger_fstab.qti --early`, chowns `/sys/power/wake_lock{,unlock}`; `on property:persist.vendor.hvdcp_opti.start=1` enables/starts hvdcp_opti.
`vendor/etc/init/hw/init.target.rc:251-258`:
```
service thermal-engine /system/vendor/bin/thermal-engine
   class main
   user root
   socket thermal-send-client stream 0666 system system
   socket thermal-recv-client stream 0660 system system
   socket thermal-recv-passive-client stream 0666 system system
   socket thermal-send-rule stream 0660 system system
   group root
```
(Note the `/system/vendor/bin/...` path: stock Android 10 had `/vendor` as a symlink to `/system/vendor`; on a real Android 16 vendor partition the binary is `/vendor/bin/thermal-engine`, the service still resolves at `/system/vendor/bin` only if that path exists — TO CONFIRM; the crDroid sm6125-common `init.target.rc:328` keeps the same `service thermal-engine /system/vendor/bin/thermal-engine` line.)

## 3. Kernel drivers (DT 07.dtb + dmesg)

Sources: `refs/_dtb_split/07.dtb` strings; `agents_out/r3_20_dtb_diff.md` §4.5; `agents_out/r3_63_juniper_dts.md` (rows 77-91); `agents_out/r3_19_kernel_config.md`; `agents_out/_r3_phone/dmesg_coldboot.txt`.

### 3.1 DT nodes present in juniper `07.dtb` (VERIFIED)

| node / compatible | where | key properties |
|---|---|---|
| `qcom,spmi@200 ... pmi632@2` → `qcom,qpnp-smb5` (label `pmi632_charger`) | pmi632 SPMI | `qcom,battery-data`, `qcom,sw-jeita-enable`, `qcom,sec-charger-config = <0>`, `qcom,dpdm-supply = <&qusb_phy0>`, `qcom,charger-temp-max = 800`, `qcom,smb-temp-max = 800`, `qcom,auto-recharge-soc = 98`, `qcom,auto-recharge-vbat-mv = 0x3d0900` (4.0 V), `qcom,fcc-max-ua = 0x2dc6c0` (3 000 000), `qcom,usb-icl-ua = 0x1b7740` (1 800 000), `qcom,otg-cl-ua = 0xf4240`, `qcom,fv-max-uv = 0x432380` (4.4 V), `qcom,chg-term-current-ma = 0xffffff6a` (-150 mA), `qcom,thermal-mitigation = <3000000 2350000 1900000 1500000 1000000 500000>` |
| `qcom,qpnp-qg` (`qgauge@4800` / `qg-sdam@b100`) | pmi632 | `qcom,battery-data`, `qcom,qg-iterm-ma = 300`, `qcom,hold-soc-while-full`, `qcom,linearize-soc`, `qcom,qg-use-s7-ocv`, `qcom,s3-entry-ibat-ua = 0x4650` (18 mA), `qcom,s3-exit-ibat-ua = 0x9470` (38 mA), `qcom,tcss-enable` |
| `qcom,spmi-adc5` `vadc@3100` + `qcom,adc-tm5` `adc_tm@3500` (pmi632@2) and `qcom,adc-tm5-iio` `adc_tm@3400` (pm6125@0) | pmi632 / pm6125 | `bat_therm` lut-index 0, `bat_therm_30k` lut-index 1, `bat_therm_400k` lut-index 0; pm6125 `adc_tm@3400` has 2 channels (no backlight_therm) |
| `qcom,spmi-temp-alarm` `temp-alarm@2400` | pm6125 / pmi632 | PMIC die temperature alarm (`pmi632-tz`, `pm6125-tz`) |
| `qcom,sm6150-tsens` `tsens@4410000` | soc | tsens thermal zones |
| `qcom,smb1355@c` on `qupv3_se1_i2c` (reg 0xc, irq 130) + child `smb1355-charger@1000` | i2c | `qcom,parallel-mode = <1>`, `disable-ctm`, `hw-die-temp-mitigation` — parallel charger slave |
| `qcom,battery-data` → `qcom,fenghua_4900mAH` | soc frag@21 | `battery-type = "K89441_qrd_fenghua_4V4_4920mAh"`, `qcom,max-voltage-uv = 0x432380`, `qcom,fastchg-current-ma = 0xbb8` (3000), `qcom,batt-id-kohm = 0x96` (150), `qcom,battery-therm-kohm = 0xa`, `qcom,vbatt-cutoff-mv = 0xd48`, JEITA FCC/FV ranges (`qcom,jeita-fcc-ranges`, `qcom,jeita-fv-ranges`, `qcom,jeita-soft/hard-thresholds`), `vsm,temp-force-rechage`, `vsm,jeita-ranges`, `vsm,pcb-therm-ranges`, 13 `qcom,pc-temp-*` LUTs |
| thermal-zones | soc | `pmi632-tz`, `pm6125-tz`, `pmi632-ibat`, `pmi632-vbat`, `pmi632-bcl-lvl0..2`, `rf-pa0/quiet/xo/conn/skin/camera-ftherm/emmc-ufs`, `vsm-pcb-therm-adc`, `sw_skin_thermal`; step-wise zones (cpu/gold/silver/gpu/cdsp/modem/display/camera/video/wlan/aoss0/mdm-core); `quiet-therm` modem trips `0x13880/0x14820/0x157c0/0x16760` = 80/84/88/92 °C |

Kernel config (stock): `CONFIG_QPNP_QG=y`, `CONFIG_QPNP_SMB5=y`, `CONFIG_SMB1355_SLAVE_CHARGER=y`, `CONFIG_SMB1390_CHARGE_PUMP=y`, `CONFIG_QTI_BCL_PMIC5=y`, `CONFIG_QTI_ADC_TM=y` (r3_19_kernel_config.md). The stock kernel also carries a VSM charge patch logging `[VSM-Charge]` (r3_34_driver_matrix.md).

### 3.2 Runtime evidence (stock dmesg, VERIFIED)

`agents_out/_r3_phone/dmesg_coldboot.txt` (window starts ~t=1338 s, so early probe lines are not in it):
- lines 205-207 etc.: `pmi632_charger: wdog_snarl_irq_handler`, `smblib_process_thermal_readings: ... DIE_TEMP: 351, CONN_TEMP: -61, ... THERMAL_STATUS: 5`, `[VSM-Charge][smblib_process_batt_thermal] TERMINATE_CHARGE`
- line 1342: `Recover: battery_temp_lim: 410, max_current_lim: 2800000, min_current_lim: 1800000, batt_thermal_stat : 2`
- 59× `init: Control message: Could not find 'android.hardware.health@2.0::IHealth/default' for ctl.interface_start from pid: 471 (/system/bin/hwservicemanager)` (TWRP cold boot, lines 46, 182, …)

Sysfs (from `device_tree_extracted/hardware/sysfs_graphics_backlight_leds_power.txt`): `/sys/class/power_supply/{battery,main,otg,pc_port,usb}` → `...pmi632@2:qcom,qpnp-smb5/power_supply/*`; `bms` → `...:qpnp,qg/power_supply/bms`. `battery/capacity` and `battery/status` exist (used by legacy TWRP battery path and by healthd-ext `qti_healthd_board_init`).

## 4. Why TWRP 12.1 logs "Could not find android.hardware.health@2.0::IHealth/default"

All VERIFIED in TWRP 12.1 tree `/root/twrp` + built ramdisk `/root/twrp/out/target/product/juniper/recovery/root` + dmesg (`agents_out/_r3_phone/dmesg_coldboot.txt`, 59 occurrences).

1. **Client.** TWRP's battery thread (`bootable/recovery/twrp.cpp:420-476`) calls `GetBatteryInfo()` (`bootable/recovery/recovery_utils/battery_utils.cpp:25`) → `android::hardware::health::V2_0::get_health_service()` (`hardware/interfaces/health/2.0/utils/libhealthhalutils/HealthHalUtils.cpp:27-29`), which loops instances `{"default","backup"}` and calls 2.0 `IHealth::getService(instanceName)` once per second.
2. **hwservicemanager.** The lookup misses → `ServiceManager::get()` calls `tryStartService("android.hardware.health@2.0::IHealth", "default")` (`system/hwservicemanager/ServiceManager.cpp:265-285`) → `SetProperty("ctl.interface_start", "android.hardware.health@2.0::IHealth/default")` (`:246-264`).
3. **init.** Property handler `HandleControlMessage("interface_start", name=<fqname>, pid)` (`system/core/init/init.cpp:415-439`) strips the `interface_` prefix and calls `ServiceList::GetInstance().FindInterface(name)` → `service_list.h:55-63` scans services for `svc->interfaces().count(interface_name)`. `Service::interfaces_` is filled **only** by `interface <name> <instance>` lines in the service's rc (`service_parser.cpp:211`: `service_->interfaces_.insert(interface_name + "/" + instance_name)`).
4. **Recovery ramdisk state.** The built recovery ramdisk contains:
   - `/system/etc/init/android.hardware.health@2.1-service.rc`: `service health-hal-2-1 /system/bin/android.hardware.health@2.1-service` + `disabled`, `user root`, `group root`, caps WAKE_ALARM, `seclabel u:r:recovery:s0` — **no `interface` line, no `class`**.
   - `/system/etc/init/android.hardware.health@2.0-service.rc`: `service health-hal-2-0 /system/bin/android.hardware.health@2.0-service` + `disabled`, root, `seclabel u:r:recovery:s0` — **no `interface` line, no `class`**.
   - `/vendor/etc/vintf/manifest/android.hardware.health@2.1.xml`: declares only `@2.1::IHealth/default` (VINTF is not consulted by `getService`, so it does not matter for the lookup).
   - `bootable/recovery/etc/init.rc:76` runs only `class_start default`; TWRP's rcs are `disabled` and have no `class`, so neither service is ever started.
   ⇒ `FindInterface()` returns nullptr → `init.cpp:436` logs `Control message: Could not find 'android.hardware.health@2.0::IHealth/default' for ctl.interface_start from pid: 471 (/system/bin/hwservicemanager)` → repeated every second.
5. **Consequence in TWRP.** `get_health_service()` returns nullptr → `health == nullptr` → log `No health implementation is found; assuming defaults` (`battery_utils.cpp:38`) → `charge_status = UNKNOWN` is treated as charging (`:52-53`), `res != SUCCESS` → `capacity = 100` (`:78-80`). TWRP shows a fake 100 %/charging battery.
6. **2.0-vs-2.1 is not the cause.** hwservicemanager registers a service under every fqname in its `interfaceChain` (`ServiceManager.cpp:325-348`: `interfaceChain` → `addImpl` loop). A running 2.1 service's chain includes `android.hardware.health@2.0::IHealth`, so a 2.0 `getService("default")` would find it. The failure is that **no health service is started at all** and no rc declares an `interface` for lazy start. (Same class of result would happen with a 2.0 service: it is `disabled` too.)
7. **Device-tree fix already applied** (`device_tree_juniper/BoardConfig.mk:136-144`): `TW_USE_LEGACY_BATTERY_SERVICES := true` → `twrp.cpp:426-456` reads `/sys/class/power_supply/battery/capacity` and `/sys/class/power_supply/battery/status` directly (`TW_CUSTOM_BATTERY_PATH` not set); those files exist via `qpnp-smb5` (see §3.2).
8. Note for a future 2.1 lazy-start (optional): adding `interface android.hardware.health@2.1::IHealth default` + `class default` to the 2.1 rc would have made TWRP's 2.0 lookup succeed through lazy start, but the 2.1 impl in TWRP (`android.hardware.health@2.1-service`, AOSP default impl) would read sysfs itself; not needed now.

## 5. Android 16 (LOS 23.2 / crDroid 16) requirements

### 5.1 Framework compatibility matrices (VERIFIED from `/root/r3_16/*.xml`, fetched from android16-release `hardware/interfaces/compatibility_matrices/`)

| FCM level | health | health.storage | power | power.stats | thermal |
|---|---|---|---|---|---|
| 5 (`compatibility_matrix.5.xml`) | empty stub (comment only: "Android R FCM has been deprecated…") | — | — | — | — |
| 6 | **HIDL 2.1** `IHealth/default` (comment: "Either the AIDL or the HIDL health HAL must exist… HIDL at least 2.1") | AIDL 1 `IStorage/default` | AIDL 1-2 `IPower/default` | AIDL `IPowerStats/default` (no `<version>` ⇒ 1) | **HIDL 2.0** `IThermal/default` |
| 7 | AIDL 1 `IHealth/default` | AIDL 1 | AIDL 2-3 | AIDL (v1) | **HIDL 2.0** |
| 8 | AIDL 1-2 | AIDL 1 | AIDL 4 | AIDL 2 | AIDL 1 |
| 202404 | AIDL 3 | AIDL 1 | AIDL 5 | AIDL 2 | AIDL 2 |
| 202504 (Android 16 launch) | **AIDL 3-4** | AIDL 1 | **AIDL 5-6** | **AIDL 2** | **AIDL 3** |

- Directory listing of android16-release `hardware/interfaces/compatibility_matrices/` (WEB, fetched): `compatibility_matrix.202404.xml`, `.202504.xml`, `.202604.xml`, `.5.xml`, `.6.xml`, `.7.xml`, `.8.xml`, `.empty.xml`, `manifest.empty.xml`. **There is no `compatibility_matrix.4.xml`** in Android 16. 202504 has 88 `<hal>` entries, **0 of them HIDL** (grep count: `format="hidl"` → 0).
- LineageOS 23.2 fork (`LineageOS/android_hardware_interfaces` lineage-23.2): `compatibility_matrix.202504.xml` is byte-identical to AOSP (`cmp` SAME); `compatibility_matrix.7.xml` differs only by added Lineage/QTI HALs — health AIDL 1, power AIDL 2-3, thermal **HIDL 2.0** unchanged. Build: `SYSTEM_MATRIX_DEPS_A16 = [5, 6, 7, 8, 202404, 202504, device]` installed to system as `framework_compatibility_matrix.*` (`compatibility_matrices/Android.bp`).
- **Selection at runtime** (VERIFIED, libvintf android16-release `VintfObject.cpp` `getCombinedFrameworkMatrix()` + `CompatibilityMatrix::combine()`): `deviceLevel = deviceManifest->level()` (= manifest `target-level`); a fragment with `level == deviceLevel` is merged with `addAll()` (**mandatory**), `level > deviceLevel` with `addAllAsOptional()` (optional), `level < deviceLevel` contributes only kernel requirements. ⇒ target-level 5 (A30s template): every fragment is > 5 ⇒ nothing mandatory. target-level 7 (crDroid sm6125-common): cm.7 is mandatory (health AIDL 1, health.storage 1, power AIDL 2-3, power.stats, HIDL thermal 2.0). target-level 8: cm.8 mandatory (… thermal AIDL 1). A device manifest still at the stock `target-level="4"` has no matching fragment (all > 4 ⇒ optional).
- Caveat found in the android16-release libvintf source read for this report: `HalManifest::checkCompatibility()` (device manifest vs framework matrix) checks **only sepolicy version range and kernel requirements**; the HAL-instance matching lives in the `checkvintf` tool paths (`checkUnusedHals()` = manifest HAL not in matrix, `checkDeprecation()`, `checkMissingHalsInMatrices()` = matrix references a HAL with no build definition). So the "missing required HAL" that matters in practice is what framework services call at runtime (§5.2), plus `checkvintf` if the build enables it. TO CONFIRM on device: `checkvintf` output with the ported manifest.

### 5.2 What the LOS 23.2 framework actually calls (VERIFIED from LineageOS/android_frameworks_base lineage-23.2 sources fetched during this task)

- **health:** `BatteryService` → `HealthServiceWrapper.create(this::update)`; `HealthServiceWrapper.create()` tries `HealthServiceWrapperAidl` (`android.hardware.health.IHealth/default`) first, then `HealthServiceWrapperHidl` (HIDL `android.hardware.health@2.x::IHealth/default`, 2.1/2.0). A device with only HIDL health 2.0 can still get battery data via the HIDL fallback (works only if that vendor service actually runs on the new system).
- **thermal:** `services/core/java/com/android/server/power/thermal/ThermalManagerService.java` tries `ThermalHalAidlWrapper` (AIDL `android.hardware.thermal.IThermal/default`) → `ThermalHal20Wrapper` (HIDL 2.0) → HIDL 1.1 → HIDL 1.0. Stock juniper thermal@1.0 could therefore be used through the legacy wrapper (1.0 API: getTemperatures only, no cooling devices/hints).
- **power:** `PowerManagerService.java` (LOS 23.2) has no HIDL `PowerHalService`/`IPower` client and no `PowerHalService.java` in the tree. The AIDL client is `services/core/java/com/android/server/power/hint/HintManagerService.java`: `mPowerHal = IPower.Stub.asInterface(ServiceManager.waitForDeclaredService(IPower.DESCRIPTOR + "/default"))` (lines 435-437) — ADPF/hint sessions only; no HIDL fallback. Without AIDL `IPower/default`, hint sessions report unsupported ("PowerHintSessions are not supported!"), no crash.
- **power.stats:** AIDL `android.hardware.power.stats.IPowerStats/default` v2 is required by FCM 8/202404/202504. The LineageOS `android_hardware_interfaces` lineage-23.2 tree has `power/stats/aidl/default/` → `android.hardware.power.stats-service.example` (vendor:true, fragment `power.stats-default.xml`: `android.hardware.power.stats` version 2 `IPowerStats/default`) (WEB fetch). It is not named in the crDroid sm6125-common `common.mk` grep (provider for that device tree: TO CONFIRM).
- **AOSP docs (WEB):** source.android.com/docs/core/perf/health — from Android 13 devices must provide the AIDL health HAL and must not provide HIDL health; source.android.com/docs/core/power/thermal-mitigation — Android 14 migrated IThermal from HIDL to AIDL; FCM 7 already removed HIDL health.

### 5.3 What crDroid sm6125-common ships (VERIFIED, `agents_out/_r3_refs/crdroid_device_xiaomi_sm6125-common/`)

| area | module / setting | source |
|---|---|---|
| health | `PRODUCT_PACKAGES += android.hardware.health-service.qti android.hardware.health-service.qti_recovery`; `soong_config_set lineage_health charging_control_supports_bypass false` | `common.mk:89-94` |
| Lineage health | `vendor.lineage.health-service.default` (AIDL v2 IChargingControl/IFastCharge) | `common.mk:111-113` |
| power | `android.hardware.power-service.lineage-libperfmgr`, `libqti-perfd-client`, copy `configs/powerhint.json` → `/vendor/etc/powerhint.json`, `soong_config_set power_libperfmgr mode_extension_lib //$(LOCAL_PATH):libperfmgr-ext-xiaomi` | `common.mk:184-202` |
| thermal | `android.hardware.thermal-service.qti` (AIDL, from `hardware/qcom-caf/thermal-legacy-um` for trinket; `soong_config_set qti_thermal netlink false`) | `common.mk:255`; `qcomcaf_board.mk:27-33,49-51,441-446` |
| manifest | `manifest.xml`: `<manifest version="2.0" type="device" target-level="7">`; health/thermal/power come from module VINTF fragments | `manifest.xml:1` |
| VINTF extras | `DEVICE_MATRIX_FILE += hardware/qcom-caf/common/compatibility_matrix.xml`; `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE := hardware/qcom-caf/common/vendor_framework_compatibility_matrix.xml hardware/xiaomi/vintf/xiaomi_framework_compatibility_matrix.xml vendor/lineage/config/device_framework_matrix.xml`; `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS := false` | `BoardConfigCommon.mk:38-43`; `common.mk:102` |
| rootdir | `service thermal-engine /system/vendor/bin/thermal-engine` class main root, 4 sockets; `mkdir /data/vendor/thermal{,/config}` | `rootdir/etc/init.target.rc:212-215,328-334` |
| sepolicy (vendor) | `hal_health_default.te`, `hal_power_default.te` (`allow hal_power_default input_device:chr_file rw_file_perms` — dt2w), `thermal-engine.te` | `sepolicy/vendor/` |
| blobs | `vendor/bin/thermal-engine`, `vendor/lib{,64}/libthermalclient.so`, `vendor/bin/hvdcp_opti`, `vendor/etc/charger_fstab.qti`, `vendor/etc/init/vendor.qti.hardware.charger_monitor@1.0-service.rc`, `vendor/lib64/libsystem_health_mon.so` | `proprietary-files.txt:92-95,624,684-686` |

The healthd-ext AIDL module (`vendor/qcom/opensource/healthd-ext` lineage-23.2) builds `android.hardware.health-service.qti` (vendor, `relative_install_path: hw`, fragment `android.hardware.health-service.qti.xml` = `android.hardware.health` **version 4**, `IHealth/default`; rc `service vendor.health-default /vendor/bin/hw/android.hardware.health-service.qti` class hal, user/group system + `vendor.charger … --charger` class charger) and `android.hardware.health-service.qti_recovery` (recovery, overrides `charger.recovery`). Its `main.cpp` `qti_healthd_board_init()` retries `/sys/class/power_supply/battery/capacity` up to 100 × 100 ms, ignores `ucsi-source-psy-soc:qcom,pmic_glink:qcom,ucsi1/2`.

## 6. What breaks with stock vendor (stock Android 10 vendor image + Android 16 system)

1. **No AIDL HALs at all** in the domain: `android.hardware.health.IHealth/default` (v3/v4), `android.hardware.health.storage.IStorage/default`, `android.hardware.power.IPower/default` (v5/v6), `android.hardware.power.stats.IPowerStats/default` (v2), `android.hardware.thermal.IThermal/default` (v3) are missing. FCM 202504 expects all of them.
2. **health:** LOS 23.2 falls back to HIDL `android.hardware.health@2.x` — stock `android.hardware.health@2.0-service` (class hal) matches if it runs. Battery level/status can work through the HIDL path; **no `health.storage`** (battery-history storage) and no AIDL health features. Stock health 2.0 is the QTI healthd-ext (`libhealthd.msm`-style impl); its runtime on an A16 system depends on the general VNDK-29 / vendor-blob ABI issue (out of scope here; stock vendor is A10/VNDK 29).
3. **thermal:** `ThermalManagerService` has no AIDL thermal → HIDL 2.0 absent → HIDL 1.1 absent → HIDL 1.0 present (`vendor.thermal-hal-1-0` + `thermal.trinket.so`). Result: deprecated HIDL 1.0 path only — temperature reading works at best, no cooling devices, no AIDL severity/cooling APIs; framework thermal status/throttling integration degraded. `thermal-engine` (class main) still runs from vendor and applies its compiled-in/default mitigation, but `/vendor/etc/thermal-engine.conf` is empty on stock (no juniper tuning), and `/system/vendor/bin/thermal-engine` path must exist (TO CONFIRM).
4. **power:** no HIDL power client remains in `PowerManagerService`; `HintManagerService` waits forever for AIDL `IPower/default` → ADPF/power-hint sessions unsupported, no QTI perf boosts from framework. `perf-hal-2-0` (vendor.qti.hardware.perf 2.0) runs but nobody in A16 framework drives the HIDL 1.0 power HAL.
5. **power.stats:** missing → framework power-stats feature absent.
6. **VINTF:** stock vendor manifest keeps `target-level="4"`; there is no `compatibility_matrix.4.xml` in Android 16, so every installed fragment is above the device level and merged as *optional* (`CompatibilityMatrix::combine`) — the manifest check does not force anything, which is exactly why "passes VINTF" does not mean the HALs exist. Raising `target-level` to 7/8/202504 without adding the AIDL HALs makes the matrix mandatory entries unmet (cm.7: HIDL thermal 2.0, AIDL health 1, power 2-3; cm.8/202404/202504 as in §5.1).
7. **Offline charging (`charger`):** stock `on charger` blocks live in vendor rc (`vendor.qti.hardware.charger_monitor@1.0-service.rc`, `init.qcom.rc:900,1011`); A16 system's `charger` is the AIDL health service binary (`charger` overridden by `android.hardware.health-service.qti` in the port). Mixing stock vendor `charger_fstab.qti`/`vendor.qti-chg-policy-sh` with A16 charger is untested (TO CONFIRM).

## 7. Porting steps for juniper (SM6125)

Follow crDroid sm6125-common (same SoC); reuse the A30s template only for board glue. Steps:

1. **Device manifest / target-level.** Either (a) target-level 5 like `refs/device_samsung_a30s` (cm.5 is a stub ⇒ no mandatory HALs; keeps VINTF quiet, relies on framework fallbacks for anything not ported), or (b) target-level 7 like crDroid sm6125-common with the AIDL HALs below. Do not leave `target-level="4"` with an A16 system and claim support without checking `checkvintf`. Set `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS := false` (sm6125-common `common.mk:102`).
2. **Health (AIDL v4).** Add `PRODUCT_PACKAGES += android.hardware.health-service.qti android.hardware.health-service.qti_recovery` (`vendor/qcom/opensource/healthd-ext`); `soong_config_set lineage_health charging_control_supports_bypass false`; add `vendor.lineage.health-service.default` + its sepolicy (`hal_health_default.te`). Healthd-ext reads `/sys/class/power_supply/battery/capacity` (exists via qpnp-smb5, §3.2). Offline charging uses the same binary's `--charger` mode (`vendor.charger`).
3. **Power (AIDL v6).** Add `android.hardware.power-service.lineage-libperfmgr`, `libqti-perfd-client`, namespace `hardware/lineage/interfaces/power-libperfmgr`, `hardware/google/interfaces`, `hardware/google/pixel`, `hardware/qcom-caf/common/libqti-perfd-client`; copy `configs/powerhint.json` (from sm6125-common, Xiaomi-tuned node paths; review paths exist on juniper — cpufreq `/sys/devices/system/cpu/cpu{0,4}/cpufreq/...`, devfreq `soc:qcom,cpu-cpu-ddr-bw`, etc.: TO CONFIRM) to `/vendor/etc/powerhint.json`; `soong_config_set power_libperfmgr mode_extension_lib //$(LOCAL_PATH):libperfmgr-ext-xiaomi`; sepolicy `hal_power_default.te` (dt2w `input_device` rw). Alternative: QTI `android.hardware.power-service-qti` (v6 fragment, `power.xml`/`power_rc` in `/root/r3_16/refs`) — needs QTI power impl blobs; the sm6125-common choice is lineage-libperfmgr.
4. **Thermal (AIDL v2).** Add `android.hardware.thermal-service.qti` from `hardware/qcom-caf/thermal-legacy-um` (selected automatically for trinket via `LEGACY_UM_PLATFORMS`; `soong_config_set qti_thermal netlink false`). It reads `/sys/class/thermal/thermal_zone%d/{temp,policy,trip_point_*}` and (when netlink enabled) uevents; no netlink on trinket. Fragment declares `android.hardware.thermal` **version 2** (not the v3 that FCM 202504 lists) — at target-level 7 the mandatory entry is HIDL 2.0 anyway; at target-level 8 the AIDL 1 entry is satisfied by v2; with 202504 the v3 range is not met on paper (TO CONFIRM with `checkvintf` whether anything complains, cf. §5.1 caveat).
5. **Keep the QTI thermal-engine as the actual mitigation engine.** It is stock vendor (`vendor/bin/thermal-engine` 8.5 MB, `libthermalclient.so`); keep `service thermal-engine` rc block (sm6125-common `init.target.rc:328-334`, `/system/vendor/bin/thermal-engine` path), sockets, `thermal-engine.te`, `mkdir /data/vendor/thermal{,/config}`. **Write a real juniper `thermal-engine.conf`** (A30s/ginkgo confs or QTI reference configs) or accept empty default; test skin/modem trip behaviour (§8).
6. **power.stats:** make sure something provides AIDL `android.hardware.power.stats` v2 `IPowerStats/default` at target-level ≥ 8/202504 (Lineage `power/stats/aidl/default` → `android.hardware.power.stats-service.example`, or a QTI one). TO CONFIRM which module the crDroid sm6125 build pulls in.
7. **Charger blobs:** keep `vendor/bin/hvdcp_opti`, `vendor/etc/charger_fstab.qti`, `vendor.qti.hardware.charger_monitor@1.0-service.rc`, `init.qti.chg_policy.sh` (sm6125-common keeps them) — they are harmless; `hvdcp_opti` only starts on `persist.vendor.hvdcp_opti.start=1`, set by the chg policy script (runs `on boot`).
8. **Kernel:** nothing to add for charging/thermal — `07.dtb` already has qpnp-smb5/qg/vadc/adc-tm/tsens/smb1355 and the stock 4.14 config has the drivers built in (`QPNP_SMB5/QPNP_QG/SMB1355_SLAVE_CHARGER/QTI_BCL_PMIC5/QTI_ADC_TM=y`). Verify after port: `/sys/class/power_supply/{battery,bms,main,usb,pc_port}` present, `/sys/class/thermal/thermal_zone*` names (`pmi632-tz`, `vsm-pcb-therm-adc`, …), `dmesg | grep -i smblib`.
9. **Sepolicy:** vendor `hal_health_default.te`, `hal_power_default.te`, `thermal-engine.te` from sm6125-common; check AVC for `vendor.thermal-hal`, `hal_health_default` on `sysfs_power`/`sysfs_thermal`.
10. **Verification (TO CONFIRM on device):** `adb shell service list | grep -E 'health|thermal|power'` (AIDL: `android.hardware.health.IHealth/default` etc.), `checkvintf`, `dumpsys battery`, `dumpsys thermalservice`, `cat /sys/class/power_supply/battery/{capacity,status,current_now,temp}`, offline charge (power off → plug), and after boot: no `Could not find` spam in recovery (legacy flag covers TWRP).

## 8. Known SM6125 issues (web, cited)

- **Thermal config on SM6125 LOS 22.2 (laurel_sprout):** LineageOS SM6125 Telegram channel post `https://t.me/s/lineageos_sm6125/15` (WEB fetched) — official 22.2 builds fixed thermal configuration: the modem was being cut off at ~46 °C instead of 70 °C+ as Xiaomi designed (modem thermal trip / mitigation config inherited from stock), i.e. SM6125 ports tend to carry wrong/missing thermal-engine or thermal-zone trips. Same channel mentions 23.2 topics (incl. camera/Aperture temperature warning reports on SM6125 — TO CONFIRM, not re-fetched).
- **Upstream SM6125 thermistors:** LKML patch series adding SM6125 thermistors to mainline DT (seen in prior research; URL TO CONFIRM) — confirms the PM6125/PMI632 ADC channel layout used here (`bat_therm`, `bat_therm_30k`, `bat_therm_400k`).
- **QTI AIDL thermal HAL for legacy UM platforms:** `LineageOS/android_hardware_qcom_thermal` lineage-23.2 `android.hardware.thermal-service.qti.xml` = `android.hardware.thermal` version 2 `IThermal/default` (WEB, raw fetched) — used through `hardware/qcom-caf/thermal-legacy-um` on trinket with netlink disabled (qcomcaf_board.mk).
- **thermal-engine needs its config:** stock juniper `thermal-engine.conf` is empty (VERIFIED §2.3); SM6125 ports (ginkgo/laurel) ship a filled `thermal-engine.conf` from vendor blobs — for juniper, extract from a juniper stock firmware (not present in our extracted vendor tree: only the 84-byte default) or adapt ginkgo's (TO CONFIRM: juniper stock `/system/vendor/etc/thermal-engine.conf` may exist on the system partition image — only `vendor/` was listed for `ls_vendor.txt`).
- **Perf/thermal sepolicy:** LineageOS gerrit 460795 (`review.lineageos.org/c/LineageOS/android_hardware_sony/+/460795`, WEB search snippet): `thermal-engine` registering perf HAL needs `vendor_hal_perf_hwservice` find permission — relevant if juniper's vendor `thermal-engine` talks to `vendor.qti.hardware.perf@2.0` (`perf-hal-2-0` exists on stock; sm6125-common has `thermal-engine.te`).
- AOSP docs: `https://source.android.com/docs/core/perf/health` (Android 13+: AIDL health mandatory, HIDL not allowed); `https://source.android.com/docs/core/power/thermal-mitigation` (Android 14: IThermal HIDL→AIDL); FCM dir `https://android.googlesource.com/platform/hardware/interfaces/+/refs/heads/android16-release/compatibility_matrices/`; libvintf `system/libvintf` android16-release (`VintfObject.cpp`, `CompatibilityMatrix.cpp`, `HalManifest.cpp`, `check_vintf.cpp`).

## 9. Evidence index

| claim | source |
|---|---|
| stock manifest target-level 4, health 2.0 (149-158), power 1.0 (218-227), thermal 1.0 (308-317), perf 2.0 (630-639) | `device_tree_extracted/configs/vendor_vintf_manifest.xml` |
| stock vendor compat matrix (vendor-ndk 29, system-sdk 29) | `device_tree_extracted/configs/vendor_vintf_compatibility_matrix.xml` |
| stock vendor binaries/libs/configs + sizes | `E:\wsl\stock\ls_vendor.txt` lines 60, 75, 83, 85, 189, 297, 360, 367, 369, 408, 414, 511, 603, 761-800, 832, 1047-1048, 1125-1126, 1197, 1238, 1296 |
| stock init rcs | `/e/wsl/stock/tree/vendor/etc/init/{android.hardware.health@2.0-service,android.hardware.power@1.0-service,android.hardware.thermal@1.0-service,vendor.qti.hardware.charger_monitor@1.0-service,vendor.qti.hardware.perf@2.0-service}.rc`, `.../hw/init.target.rc:251-258`, `hw/init.qcom.rc:875-1051` |
| thermal-engine.conf empty (84 B), charger_fstab.qti, chg_policy.sh, powerhint.xml | `/e/wsl/stock/tree/vendor/etc/...`, `/e/wsl/stock/tree/vendor/bin/init.qti.chg_policy.sh` |
| stock system HIDL libs | `E:\wsl\stock\ls_system.txt` (health/power/thermal `@*.so`, vndk-29) |
| DT nodes/values | `refs/_dtb_split/07.dtb`; `agents_out/r3_20_dtb_diff.md:445-489`; `agents_out/r3_63_juniper_dts.md:77-91` |
| kernel config flags, VSM charge patch | `agents_out/r3_19_kernel_config.md`, `agents_out/r3_34_driver_matrix.md` |
| dmesg pmi632/smblib/VSM-Charge lines + 59× ctl.interface_start | `agents_out/_r3_phone/dmesg_coldboot.txt:46,182,…,205-207,1342` |
| power_supply sysfs layout | `device_tree_extracted/hardware/sysfs_graphics_backlight_leds_power.txt` |
| TWRP lookup chain | `/root/twrp/{bootable/recovery/recovery_utils/battery_utils.cpp:25-88, bootable/recovery/twrp.cpp:420-476, bootable/recovery/etc/init.rc:76, hardware/interfaces/health/2.0/utils/libhealthhalutils/HealthHalUtils.cpp:27-29, system/hwservicemanager/ServiceManager.cpp:246-285,325-348, system/core/init/init.cpp:415-439, system/core/init/service_list.h:55-63, system/core/init/service_parser.cpp:211}` |
| TWRP recovery ramdisk health rcs / fragment | `/root/twrp/out/target/product/juniper/recovery/root/system/etc/init/android.hardware.health@{2.1,2.0}-service.rc`, `.../vendor/etc/vintf/manifest/android.hardware.health@2.1.xml` |
| BoardConfig legacy battery flag + comment | `device_tree_juniper/BoardConfig.mk:136-144` |
| FCM levels 5/6/7/8/202404/202504/202604 | `/root/r3_16/cm.{5,6,7,8}.xml`, `/root/r3_16/compatibility_matrix.{202404,202504,202604}.xml`; `hardware/interfaces/compatibility_matrices/` android16-release listing (WEB) |
| Lineage matrices + build list | `/root/r3_16/refs/lineage_compatibility_matrix.{7,202504}.xml`, `los_hi_cm_Android.bp`; raw GitHub curl `LineageOS/android_hardware_interfaces` lineage-23.2 |
| libvintf selection / check semantics | android16-release `system/libvintf`: `VintfObject.cpp` `getCombinedFrameworkMatrix()`, `CompatibilityMatrix::combine()` (`CompatMatrix.cpp:335-387`), `HalManifest::checkCompatibility()` (`HalManifest.cpp:453-501`), `check_vintf.cpp:411-441` |
| LOS 23.2 framework clients | `LineageOS/android_frameworks_base` lineage-23.2: `HealthServiceWrapper`, `ThermalManagerService`, `HintManagerService.java:57,201,435-437` |
| thermal AIDL service (qcom) | `/root/r3_16/refs/thermal_{Android.bp,rc,xml}`; `agents_out/_r3_thermal/qthermal_service.cpp`, `qthermal_thermal*.cpp`; raw `LineageOS/android_hardware_qcom_thermal` lineage-23.2 |
| power-libperfmgr fragment v6, power qti fragment/rc | `/root/r3_16/refs/power.xml`, `power_rc`; `agents_out/_r3_thermal/lineageif_power-libperfmgr_*` |
| healthd-ext AIDL module | `/root/r3_16/refs/healthext_Android.bp`; `agents_out/_r3_thermal/healthdext_aidl_*`, `healthdext_aidl_main.cpp` |
| crDroid sm6125-common packaging | `agents_out/_r3_refs/crdroid_device_xiaomi_sm6125-common/{common.mk:89-94,111-113,184-202,255; manifest.xml:1; BoardConfigCommon.mk:38-43; rootdir/etc/init.target.rc:212-215,328-334; sepolicy/vendor/*; proprietary-files.txt; configs/powerhint.json}` |
| qcom-caf thermal selection for trinket | `/root/r3_16/refs/qcomcaf_board.mk:20-33,49-51,441-446`, `qcomcaf_defs.mk:1-16` |
| A30s template (target-level 5) | `agents_out/r3_11_sensors_misc.md:100-169`, `agents_out/r3_64_twrp_fbe_decrypt.md` |
| web issues | `https://t.me/s/lineageos_sm6125/15`; `https://source.android.com/docs/core/perf/health`; `https://source.android.com/docs/core/power/thermal-mitigation`; `https://review.lineageos.org/c/LineageOS/android_hardware_sony/+/460795` |
