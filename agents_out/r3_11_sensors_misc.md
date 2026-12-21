# R3-11 — Sensors, lights, vibrator: stock juniper stack and Android 16 port

Device: Vsmart Joy 4 `juniper` (SM6125/trinket, QRD, stock Android 10 / API 29 / VNDK 29, kernel 4.14.117).
Target: crDroid 16 (Android 16, LineageOS 23.2 base) + 4.14 KernelSU kernel. Template: HyperRamzey A30s crDroid-16 stack.
Method: host-only static research on stock dumps + android16-release source; no phone access. All claims below backed by files listed in §8.

## TL;DR

1. **Stock sensors = QTI SSC, HIDL 1.0 + legacy multihal.** `/vendor/bin/hw/android.hardware.sensors@1.0-service` -> `android.hardware.sensors@1.0-impl.so` (AOSP `multihal`, reads `/vendor/etc/sensors/hals.conf`) -> dlopen `sensors.ssc.so` + `sensors.rp.so`, dlsym **`HMI`** (the old `sensors_module_t` entry point). Everything real (accel/gyro/mag/prox/ALS) runs inside the ADSP SSC; the kernel has NO sensor drivers for those chips (`CONFIG_SENSORS_SSC=y`, `CONFIG_QTI_VIRTUAL_SENSOR=y`, no IIO/mag/ALS drivers).
2. **Android 16 runtime still accepts HIDL sensors 1.0**: `sensorservice` `SensorDevice::connectHalService()` tries AIDL first, then `HidlSensorHalWrapper::connectHidlService()` (V2_1 -> V2_0 -> V1_0); AOSP 16 still builds `hardware/interfaces/sensors/1.0/default` service+impl. **But AOSP 16 framework uses AIDL only for light and vibrator** (`LightsService` -> `android.hardware.light.ILights`; `VibratorController`/`VibratorManagerService` -> `android.hardware.vibrator.IVibrator/IVibratorManager`): stock HIDL `light@2.0` and `vibrator@1.0` digests are dead weight on A16.
3. **LOS 23.2 sm6125-common default sensor wiring does NOT work with stock juniper blobs**: it builds `android.hardware.sensors-service.xiaomi-multihal` (AIDL), whose `HalProxy` requires sub-HALs exporting `sensorsHalGetSubHal` / `sensorsHalGetSubHal_2_1`. Juniper's stock `sensors.ssc.so`/`sensors.rp.so` export only `HMI`. Ginkgo's newer `sensors.ssc.so` (crDroid 15) does export `sensorsHalGetSubHal` (verified with readelf).
4. **Two sensor routes**: **(A)** keep stock HMI blobs, build AOSP16 `android.hardware.sensors@1.0-service` + `-impl` (static multihal) and declare HIDL `sensors@1.0::ISensors/default`; or **(B)** port the newer SM6125 QTI SSC sub-HAL stack (ginkgo/laurel vendor blobs, AIDL) and keep sm6125-common's `xiaomi-multihal`.
5. **VINTF**: stock manifest is `target-level="4"`. LOS 23.2 sm6125-common manifest is `target-level="7"`. On android16-release, FCM level 7 lists **both** AIDL `android.hardware.sensors.ISensors/default` and HIDL `android.hardware.sensors` 1.0 + 2.0-1 with **zero `optional="true"`** (in android14-release those entries were `optional="true"`), and AIDL-only light (ILights 1-2) and vibrator (IVibrator 1-2, IVibratorManager 1-2). FCM level-5 fragment is an **empty stub** (deprecated, no HAL requirements) — the A30s crDroid-16 template (manifest target-level 5) ships HIDL sensors@1.0 + AIDL vibrator and passes. With target-level 7 expect `checkvintf` to demand AIDL ISensors (and possibly HIDL 2.x) -> either go route (B), write an AIDL shim, or lower target-level.
6. **Light**: replace stock HIDL light@2.0 (`lights.trinket.so`) with `android.hardware.light-service.lineage` (AIDL, already in sm6125-common common.mk line 110). Juniper sysfs matches it: `/sys/class/backlight/panel0-backlight` (max 255) + `/sys/class/leds/{red,green,blue}` (pmi632 tri-LED). No `lcd-backlight`/`button-backlight` LED exists.
7. **Vibrator**: replace stock HIDL vibrator@1.0 (`vibrator.default.so`) with LineageOS `vendor.qti.hardware.vibrator.service` (AIDL). Its `VibratorOL`/`LedVibratorDevice` explicitly supports `qcom,qpnp-vibrator-ldo` (DT `qcom,vibrator@5700` on pmi632, `/sys/class/leds/vibrator/{state,duration,activate}`). Caveat: its rc writes `transient` to `/sys/class/leds/vibrator/trigger` but juniper kernel has `CONFIG_LEDS_TRIGGER_TRANSIENT is not set` -> enable it or drop that line.
8. **Open item**: magnetometer chip is ambiguous — both `nicobar_ak991x_0.json` (AK0991x @ I2C9 0x0c) and `nicobar_mmc5603x_0.json` (MMC5603x @ I2C9 0x30) exist and both appear in the persisted registry. Verify on device (`/sys/bus/i2c/devices/9-00*` or logcat).

## 1. Stock HAL / VINTF inventory

Stock manifest: `device_tree_extracted/configs/vendor_vintf_manifest.xml`, `<manifest version="1.0" type="device" target-level="4">` (line 6).

| HAL | VINTF entry (line) | Service (vendor) | Impl / sub-HAL libraries | Running? (stock `rs.getprop`) |
|---|---|---|---|---|
| Sensors | hidl `android.hardware.sensors@1.0::ISensors/default` (269) | `/vendor/bin/hw/android.hardware.sensors@1.0-service` 11648 B; `etc/init/android.hardware.sensors@1.0-service.rc` 250 B; init name `vendor.sensors-hal-1-0` | `lib64/hw/android.hardware.sensors@1.0-impl.so` 72112 B (AOSP multihal), sub-HALs `lib64/sensors.ssc.so` 374984 B and `lib64/sensors.rp.so` 54224 B (32-bit copies in `lib/`: 279964 / 54856) | `init.svc.vendor.sensors-hal-1-0=running` |
| Light | hidl `android.hardware.light@2.0::ILight/default` (170) | `/vendor/bin/hw/android.hardware.light@2.0-service` 11648 B; rc 250 B; `vendor.light-hal-2-0` | `lib64/hw/android.hardware.light@2.0-impl.so` 29424 B + `lib64/hw/lights.trinket.so` 15696 B | `running` |
| Vibrator | hidl `android.hardware.vibrator@1.0::IVibrator/default` (329) | `/vendor/bin/hw/android.hardware.vibrator@1.0-service` 11632 B; rc 128 B; `vendor.vibrator-1-0` | `lib64/hw/android.hardware.vibrator@1.0-impl.so` 20680 B + `lib64/hw/vibrator.default.so` 15232 B (AOSP sysfs LED impl) | `running` |
| SensorsCalibrate | hidl `vendor.qti.hardware.sensorscalibrate@1.0::ISensorsCalibrate/default` (821) | `/vendor/bin/hw/vendor.qti.hardware.sensorscalibrate@1.0-service` 11512 B; rc 273 B; `sensorscal-hal-1-0` | impl 24976 B, `lib64/vendor.qti.hardware.sensorscalibrate@1.0.so` 79856 B | `running` |
| BT SAR | hidl `vendor.qti.hardware.bluetooth_sar@1.0::IBluetoothSar/default` (519) | (service inside same binary set) | `lib64/hw/vendor.qti.hardware.bluetooth_sar@1.0-impl.so` 41896 B, lib 79680 B | — |

Supporting daemons from stock `init.qcom.rc` / `init.target.rc` / `init.qcom.sensors.sh`:
- `vendor.sensors.qti` = `/vendor/bin/sensors.qti` (76400 B), class core, user system, group system — registry generator (reads `/vendor/etc/sensors/sns_reg_config` + DRI JSON, writes `/mnt/vendor/persist/sensors/registry/registry`).
- `vendor.sensors` = `/vendor/bin/sscrpcd sensorspd` (started only if `/dev/msm_dsps` or `/dev/sensors` char dev exists), `adsprpcd_sensorspd` (init.target.rc).
- `vendor-sensor-sh` = `/vendor/bin/init.qcom.sensors.sh` (oneshot late_start; chmod 664 `/persist/sensors/sensors_settings`, chown -R system.system `/persist/sensors`, start `vendor.sensors.qti`, then start `vendor.sensors` if char dev exists).
- libs: `lib64/libsensorcal.so` 66472, `libsensorndkbridge.so` 55520, `libsensorslog.so` 15112, `libsnsdiaglog.so` 53872, `libsns_registry_skel.so` 15336, `libssc_default_listener.so` 15400, `libssc.so` 1456048 (lib/: 1014832).
- Permissions xml: `etc/permissions/android.hardware.sensor.{accelerometer,compass,gyroscope,light,proximity,stepcounter,stepdetector}.xml`, `android.hardware.light.xml`, `vendor-qti-hardware-sensorscalibrate.xml`.

Stock `sensors.ssc.so` evidence (ELF NEEDED + strings): deps `libssc.so, liblog, libcutils, libsensorslog, libprotobuf-cpp-full, libutils, libsnsdiaglog, libhardware`; strings `/mnt/vendor/persist/sensors/registry/registry`, `sensors_list.txt`, `/vendor/etc/sensors/sns_reg_config`, `persist.vendor.sensors.*`, `persist.vendor.radio.{gsensor,gyro,lsensor,psensor}.*`. Exports only `HMI` (+ `sensors_hal::get_sensors_list`).
Stock `sensors.rp.so`: strings "Quic Sensor module" (API 1.3), `ProximitySensor`, `CapSensor`, `/sys/class/sensors/` (`capsense_ch0..2`), `com.abov.sensor.capsense`, `/dev/input/`; exports `HMI`.
Stock `lights.trinket.so` strings: `LCD_FILE /sys/class/leds/lcd-backlight/brightness`, `LCD_FILE2 /sys/class/backlight/panel0-backlight/brightness`, `BUTTON_FILE /sys/class/leds/button-backlight/brightness`, `PERSISTENCE_FILE /sys/class/graphics/fb0/msm_fb_persist_mode`, generic `/sys/class/leds/%s/{blink,breath,brightness,delay_on,delay_off}`, logical names backlight/buttons/battery/attention/notifications.
Stock `vibrator.default.so`: AOSP `leds` vibrator — `/sys/class/leds/vibrator/{activate,duration,state}` or `/sys/class/timed_output/vibrator/enable`.
Stock system side (`ls_system.txt`): `system/bin/sensorservice`, `system/lib64/android.frameworks.sensorservice@1.0.so`, `android.hardware.{light@2.0,sensors@1.0,sensors@2.0,vibrator@1.0..1.3}.so`, `libhidlbase/libhidltransport/libhwbinder` — HIDL runtime is present in the Android 16 system image.

Stock init chowns to carry over: `/persist/sensors`, `/mnt/vendor/persist/sensors`, `/sys/class/backlight/panel0-backlight/{brightness,max_brightness}`, `/sys/class/sensors/capsense_ch0..2/{enable,poll_delay,enable_wakeup}` (0660), `/sys/class/leds/led:switch_0`, `led:torch_0` brightness; `mkdir /data/vendor/sensors`.

## 2. Blob + config inventory (vendor)

Vendor paths with sizes (from `E:/wsl/stock/ls_vendor.txt`; copies of the key text files are in `agents_out/_r3_sensors/cfg/`):

- `bin/hw/`: `android.hardware.sensors@1.0-service` 11648; `android.hardware.light@2.0-service` 11648; `android.hardware.vibrator@1.0-service` 11632; `vendor.qti.hardware.sensorscalibrate@1.0-service` 11512.
- `bin/`: `sensors.qti` 76400; `init.qcom.sensors.sh` 1956 (line 588+ in ls_vendor).
- `lib64/hw/`: `android.hardware.sensors@1.0-impl.so` 72112; `android.hardware.light@2.0-impl.so` 29424; `lights.trinket.so` 15696; `android.hardware.vibrator@1.0-impl.so` 20680; `vibrator.default.so` 15232; `vendor.qti.hardware.sensorscalibrate@1.0-impl.so` 24976; `vendor.qti.hardware.bluetooth_sar@1.0-impl.so` 41896.
- `lib64/`: `libsensorcal.so` 66472; `libsensorndkbridge.so` 55520; `libsensorslog.so` 15112; `libsnsdiaglog.so` 53872; `libsns_registry_skel.so` 15336; `libssc_default_listener.so` 15400; `libssc.so` 1456048; `sensors.rp.so` 54224; `sensors.ssc.so` 374984; `vendor.qti.hardware.sensorscalibrate@1.0.so` 79856; `vendor.qti.hardware.bluetooth_sar@1.0.so` 79680.
- `lib/` (32-bit): same set incl. `libssc.so` 1014832, `sensors.ssc.so` 279964, `sensors.rp.so` 54856, `lights.trinket.so` 28608.
- `etc/sensors/hals.conf` (29 B, exact contents, 2 lines):
  ```
  sensors.ssc.so
  sensors.rp.so
  ```
- `etc/sensors/sns_reg_config` (600 B, exact):
  ```
  version=2
  file=hw_platform=/sys/devices/soc0/hw_platform
  file=platform_subtype=/sys/devices/soc0/platform_subtype
  file=platform_subtype_id=/sys/devices/soc0/platform_subtype_id
  file=platform_version=/sys/devices/soc0/platform_version
  file=soc_id=/sys/devices/soc0/soc_id
  file=revision=/sys/devices/soc0/revision
  file=lcd_tp_info=/sys/devices/soc0/lcd_tp_info
  file=output=/mnt/vendor/persist/sensors/registry/registry
  property=persist.vendor.sensors.enable.property=/mnt/vendor/persist/sensors/registry/file1
  property=persist.vendor.sensors.enable.property1=/mnt/vendor/persist/sensors/registry/file2
  ```
- `etc/sensors/config/*.json`: **38 files** = 7 board configs (`nicobar_ak991x_0`, `nicobar_default_sensors`, `nicobar_icm4x6xx_0`, `nicobar_mmc5603x_0`, `nicobar_mn_0`, `nicobar_mn_1`, `nicobar_stk3x3x_0`) + 31 `sns_*.json` (SSC algorithm configs: amd, aont, basic_gestures, bring_to_ear, ccd(+v2/v3 walk), cm, dae, device_orient, diag_filter, distance_bound, dpc, facing, fmv, geomag_rv, gyro_cal, heart_rate, mag_cal(+legacy), multishake, pedometer, rmd, rotv, smd, tilt(+sw on/off), tilt_to_wake). All copied into `agents_out/_r3_sensors/cfg/config/`.
- `etc/init/`: `android.hardware.sensors@1.0-service.rc` 205 B, `android.hardware.light@2.0-service.rc` 250 B, `android.hardware.vibrator@1.0-service.rc` 128 B, `android.hardware.sensorscalibrate@1.0-service.rc` 273 B.

Persisted state (from `refs/backup/persist.img.gz` -> `/root/r3_11/persist_work/persist.img`):
- `/sensors/sensors_list.txt`: `pedometer, proximity, pickup, mag, psmd, rotv, mag_cal, geomag_rv, gyro_cal, gravity, ambient_light, gyro, resampler, sig_motion, game_rv, accel`.
- `/sensors/registry/registry`: entries for `icm4x6xx_0`, `ak0991x_0`, `mmc5603x_0`, `stk3x3x_0` (+ `ps.fac_cal`), `mn_0` (+ `als.fac_cal`, dated 6-Nov-2020), `default_sensors`, `sns_*`, `sns_gyro_cal_persist_s0`, `sns_mag_cal_persist_s0c0.bias`.
- Calibration props: `persist.vendor.radio.gsensor.{xbias=-0.226656, ybias=0.188502, zbias=-0.109843}`, `persist.vendor.radio.lsensor.luxcoef=1000`, `persist.vendor.radio.psensor.{ctdata=8000, fardata=8724, neardata=8904, rawdata=515}`; `persist.vendor.sensors.enable.{bypass_worker=true, mag_filter=true, rt_task=false}`.

## 3. Sensor hardware mapping (from DRI JSON configs)

Platform keys read by registry: `soc_id=394`, `hw_platform=QRD`, `revision=1.0`, `platform_subtype=QRD`, `lcd_tp_info=tianma`.

| Function | Config file | Chip / module | Bus | Addr | IRQ | Notes |
|---|---|---|---|---|---|---|
| accel + gyro (+ sensor_temperature, motion_detect, freefall) | `nicobar_icm4x6xx_0.json` | ICM4x6xx (InvenSense) | I2C instance 7 (`bus_type 0`, 400 kHz) | 0x68 (104) | `dri_irq_num 80`, `irq_trigger 3` | vddio rail `/pmic/client/sensor_vddio`; also `sensor_temperature` attr `lsm6dso` in default_sensors |
| proximity | `nicobar_stk3x3x_0.json` | STK3x3x (`stk3x3x_0`) | I2C instance 9 | 0x47 (71) | `dri_irq_num 91`, `irq_trigger 1` | `ps.fac_cal`: near_threshold 15000, far 14000, ctir_calibration 8000 |
| ambient light | `nicobar_mn_0.json` / `nicobar_mn_1.json` | `mn_0` | I2C instance 9 | 0x49 (73) | `dri_irq_num 130` | selected by `lcd_tp_info`: `mn_0` = `["tianma"]`, `mn_1` = `["huaxian"]`; `als.fac_cal` persisted |
| magnetometer (candidate 1) | `nicobar_ak991x_0.json` | AK0991x (`ak0991x_0`) | I2C instance 9 | 0x0c (12) | — | has fac_cal matrix |
| magnetometer (candidate 2) | `nicobar_mmc5603x_0.json` | MMC5603x (`mmc5603x_0`) | I2C instance 9 | 0x30 (48) | — | orient x=-y, y=+x, z=+z |

**Open item — mag chip**: both AK0991x and MMC5603x configs and registry entries exist; only one chip is on the board. Do not delete either config; later confirm on device via sysfs `/sys/bus/i2c/devices/9-00*` or logcat.

## 4. Kernel, DT, input devices, sysfs

Kernel config (`agents_out/_r3_phone/juniper_config.txt`):
- Sensors: `CONFIG_SENSORS_SSC=y` (line 5100), `CONFIG_QTI_VIRTUAL_SENSOR=y` (2772), `# CONFIG_QTI_QMI_SENSOR is not set` (2775). **No** accel/gyro/mag/ALS/prox chip drivers: no `CONFIG_IIO_ST_LSM6DSX`, `CONFIG_IIO_ST_ACCEL_3AXIS`, `CONFIG_IIO_ST_GYRO_3AXIS`, `CONFIG_IIO_ST_MAGN_3AXIS` (all "not set"), no bmi160/akm/tmd/ltr symbols; `CONFIG_IIO=y` but buffers/triggers off. `# CONFIG_INPUT_ABOV is not set` (2201).
- Vibrator/LED: `CONFIG_LEDS_CLASS=y`, `CONFIG_LEDS_QPNP_VIBRATOR_LDO=y` (4015), `CONFIG_LEDS_QPNP_HAPTICS=y` (3996), `CONFIG_LEDS_QPNP_FLASH_V2=y`, `CONFIG_LEDS_TRIGGERS=y`, `CONFIG_LEDS_TRIGGER_TIMER=y`; **`# CONFIG_LEDS_TRIGGER_TRANSIENT is not set`** (4032); `CONFIG_INPUT_LEDS=y`; `# CONFIG_INPUT_QTI_HAPTICS is not set`, `# CONFIG_INPUT_DRV260X_HAPTICS is not set`.
- Backlight: `CONFIG_BACKLIGHT_CLASS_DEVICE=y`, `CONFIG_BACKLIGHT_QCOM_SPMI_WLED=y` (3379).

Device tree (`refs/_dtb_split/07.dtb` decoded to `/root/r3_11/base07.dts`; DTBO `agents_out/_r3_kernel/dtbo_split/ov0.dump.txt`):
- `pmi632_vib` -> `qcom,vibrator@5700`, compatible **`qcom,qpnp-vibrator-ldo`**; sysfs `/sys/class/leds/vibrator` (symlink to `...:qcom,pmi632@3:qcom,vibrator@5700/leds/vibrator`).
- `pmi632_rgb` -> `qcom,leds@d000` compatible `qcom,tri-led`, children `red`/`green`/`blue`; `qcom,leds@d300` = flash (`led:flash_0/1`, `led:switch_0/1`, `led:torch_0/1`), `qcom,qpnp-flash-led-v2` / `torch-light0`.
- DTBO only: `abov@20` on i2c0 (`compatible "abov,abov_sar"`, IRQ GPIO 0x52) — capsense/SAR (matches `0-0020 abov_sar`).

Input devices (`device_tree_extracted/hardware/proc_bus_input_devices.txt`): input0 `qpnp_pon`, input1 `touchpanel-input` (spi2.0), input2 `gpio-keys`, input3 `synaptics_tcm_touch`, input4 `trinket-idp-snd-card Headset Jack`, input5 `Button Jack`. **No sensor is an input device** (no accel/gyro/mag input node) — all via SSC.
I2C (`sysfs_input_i2c_drm.txt`): adapters `i2c-0`, `i2c-1` (Geni-I2C); devices `0-0020 abov_sar`, `1-0008/0009/000c i2c-pmic`, `1-0027 sec-nfc`, `1-0034 aw882xx_smartpa`. (Dump only lists these bus instances, so I2C 7/9 cannot be cross-checked from it.)

Sysfs from recovery dump (`sysfs_graphics_backlight_leds_power.txt`):
- `/sys/class/backlight/panel0-backlight` -> `...5e00000.qcom,mdss_mdp/backlight/panel0-backlight`: `actual_brightness 0`, `bl_power 0`, `brightness 2`, `max_brightness 255`, `type raw`.
- `/sys/class/leds`: `blue`, `green`, `red` (pmi632 leds@d000), `led:flash_0/1`, `led:switch_0/1`, `led:torch_0/1`, `mmc0::`, `torch-light0`, `vibrator` (pmi632 vibrator@5700). **No `lcd-backlight`, no `button-backlight`.**

## 5. Android 16 (android16-release / LOS 23.2) — what changed, what breaks

Verified against AOSP `android16-release` sources (copies in `agents_out/_r3_sensors/refs/`):

**Sensors (`frameworks/native/services/sensorservice/SensorDevice.cpp`, `HidlSensorHalWrapper.cpp`)**
- `SensorDevice::connectHalService()` connects AIDL `ISensors` wrapper first; on failure falls back to HIDL `HidlSensorHalWrapper::connectHidlService()`, which tries `V2_1`, then `V2_0`, then `V1_0` via `ISensors::getService()` -> **HIDL sensors 1.0 still works at runtime in Android 16**.
- AOSP16 still ships `hardware/interfaces/sensors/1.0/default`: `android.hardware.sensors@1.0-service` (vendor, rc `interface android.hardware.sensors@1.0::ISensors default`, class hal, user system, group `system wakelock uhid context_hub`, `capabilities BLOCK_SUSPEND`, `rlimit rtprio 10 10`, src `service.cpp` = `defaultPassthroughServiceImplementation<ISensors>(2)`); `android.hardware.sensors@1.0-impl` (`proprietary: true`, src `Sensors.cpp`, shared `libhidlbase android.hardware.sensors@1.0 libhardware ...`, **static_libs `android.hardware.sensors@1.0-convert` + `multihal`**). `hwservicemanager` still exists in A16.
- AIDL sensors multihal (`hardware/interfaces/sensors/aidl/multihal` + `hardware/xiaomi aidl/sensors/HalProxy.cpp` used by sm6125-common): reads `hals.conf`, dlopen sub-HALs, dlsym **`sensorsHalGetSubHal` / `sensorsHalGetSubHal_2_1`** — NOT `HMI`. Service `android.hardware.sensors-service.xiaomi-multihal` (AIDL v3 ISensors, rc group `system wakelock context_hub input uhid`).
- **Breaks**: (1) `sensors-service.xiaomi-multihal` cannot load juniper's HMI-only `sensors.ssc.so`/`sensors.rp.so`; (2) stock `sensors.qti`/`sensors.ssc.so` binaries are VNDK-29-era — rebuilding the 1.0 service/impl from AOSP16 source is safer than reusing the stock ELF (which may link old VNDK libs). (3) `sensors.rp.so` (Abov capsense) only speaks HMI too.

**Light (`frameworks/base/services/core/java/com/android/server/lights/LightsService.java`)**
- A16 `LightsService` uses ONLY AIDL: `ServiceManager.waitForDeclaredService(ILights.DESCRIPTOR + "/default")`, imports `android.hardware.light.ILights`. **HIDL light@2.0 is ignored** -> `android.hardware.light@2.0-service` + `lights.trinket.so` are dead weight.
- Replacement `android.hardware.light-service.lineage` (hardware/lineage/interfaces/light, vendor, vintf fragment, libs `android.hardware.light-V2-ndk`; soong config `lineagelight` / `scan_for_backlight_devices`): `Devices.cpp` scans backlight names `{backlight, panel0-backlight, panel0-backlight-ex, sprd_backlight}`, LED backlight `{lcd-backlight, lcd-backlight-ex, lcd_backlight0}`, button `{button-backlight, button-backlight1, button-backlight2}`, keyboard, RGB tuples `{red, green, blue, ...}`, `{red:status, green:status, blue:status, ""}`, notification `{charging,left,white,white:status}`. `Lights.cpp` exposes BACKLIGHT (backlight devices found), BUTTONS, KEYBOARD, and if notification LEDs: BATTERY+NOTIFICATIONS+ATTENTION (muxed). Its rc `on early-boot` chowns `/sys/class/backlight/{backlight,panel0-backlight,...}/{brightness,max_brightness}` and many `/sys/class/leds/...` incl. red/green/blue.
- Juniper fit: `panel0-backlight` -> BACKLIGHT; `red/green/blue` -> BATTERY/NOTIFICATIONS/ATTENTION (RGB); no button/keyboard LEDs (fine, just not exposed).

**Vibrator (`VibratorController.java`, `VibratorManagerService.java`)**
- A16 imports only AIDL `android.hardware.vibrator.IVibrator` and `IVibratorManager`. HIDL vibrator@1.0 is ignored -> stock `android.hardware.vibrator@1.0-service` + `vibrator.default.so` unused. AOSP16 `vibrator/aidl/default` is an example stub (`android.hardware.vibrator-service.example`), not sysfs.
- Replacement: LineageOS `vendor_qcom_opensource_vibrator` (lineage-23.2) -> module `vendor.qti.hardware.vibrator.service`, AIDL `IVibrator/default` (v2), rc `service vendor.qti.vibrator /vendor/bin/hw/vendor.qti.hardware.vibrator.service`, class hal, user system, group system input, `on late-init write /sys/class/leds/vibrator/trigger "transient"`. Default build (`use_libpalclient` false) = `VibratorOL` -> `LedVibratorDevice`: opens `/sys/class/leds/vibrator/activate`, checks `realpath(/sys/class/leds/vibrator/device/driver)` contains **`/qcom,qpnp-vibrator-ldo`**, `on()` writes `state "1"`, `duration "<ms>\n"`, `activate "1"`; `off()` writes `activate "0"`. `vibrator-vendor-product.mk` also installs `HapticsPolicy.xml`, `excluded-input-devices.xml` to vendor/etc.
- Juniper fit: DT node is `qcom,qpnp-vibrator-ldo`, `/sys/class/leds/vibrator` exists -> exact match. **Caveat**: kernel lacks `CONFIG_LEDS_TRIGGER_TRANSIENT`; either enable it (`=y`) or drop the init write (driver state/duration/activate nodes are what the HAL uses; `EXCLUDED_INPUT_DEVICES`/input FF path scans `/dev/input` for qti-haptics/awinic/drv260x and `/sys/class/qcom-haptics`, none present).

**VINTF / FCM facts (android16-release `compatibility_matrices/`)**
- `compatibility_matrix.202504.xml` (and 202404): zero HIDL HALs; AIDL light ILights v2, sensors ISensors v2-3, vibrator IVibrator/IVibratorManager v1-3.
- Level fragments: `compatibility_matrix.6.xml` = HIDL sensors 1.0 + 2.0-1; AIDL light v1; AIDL vibrator v1-2 (+Manager). `compatibility_matrix.7.xml` = **AIDL sensors ISensors + HIDL sensors 1.0 + 2.0-1**; AIDL light 1-2; AIDL vibrator 1-2 + Manager; **0 `optional="true"`** in both files. (`android14-release` level 7 had 96 optional attrs, incl. sensors optional; 15/16 made them mandatory.)
- `compatibility_matrix.5.xml` in android16-release is an **empty stub** ("Android R FCM has been deprecated..." — no HAL requirements).
- libvintf `CompatibilityMatrix::combine(deviceLevel, ...)`: the fragment with `level == deviceLevel` is added with `addAll` (required), higher levels `addAllAsOptional`; `VintfObject` takes `deviceLevel = deviceManifest->level()` (target-level).
- LOS 23.2 sm6125-common: manifest `version="2.0" type="device" target-level="7"` (`LineageOS_android_device_xiaomi_sm6125-common_lineage-23.2_manifest.xml` line 1) — has only `vendor.qti.hardware.sensorscalibrate@1.0` and `vendor.qti.hardware.bluetooth_sar@1.1` (stock has @1.0) HIDL blocks; sensors/light/vibrator entries come from the service modules' own vintf fragments. Product wiring in `common.mk`: line 110 `android.hardware.light-service.lineage`; lines 228-230 `android.frameworks.sensorservice@1.0`, `android.hardware.sensors-service.xiaomi-multihal`; line 269 `vendor.qti.hardware.vibrator.service`; `PRODUCT_SOONG_NAMESPACES += hardware/xiaomi`; deps `android_hardware_xiaomi -> hardware/xiaomi`, `android_kernel_xiaomi_sm6125 -> kernel/xiaomi/sm6125`.
- A30s crDroid-16 template (`agents_out/_r3_a30s/device_samsung_exynos7885-common/`): manifest **target-level 5**, HIDL sensors 1.0 only (no AIDL sensors entry); custom service `android.hardware.sensors@1.0-service.exynos7885` (service.cpp = `defaultPassthroughServiceImplementation<ISensors>(2)`, rc identical to AOSP) + impl `android.hardware.sensors@1.0-impl.samsung`; vibrator `android.hardware.vibrator-service.samsung` (AIDL); light not set in its mk. Proves the HIDL-1.0-sensors route on crDroid 16 works at target-level 5.

## 6. Porting plan

### A. Sensors — route B (recommended, matches LOS sm6125-common default: AIDL xiaomi-multihal + newer SSC sub-HAL)
1. Vendor blobs from a newer SM6125 device (ginkgo crDroid 15 vendor verified in `agents_out/_r3_sensors/refs/ginkgo__sensors.ssc.so`, 497032 B; laurel_sprout same family): `sensors.ssc.so` (exports `sensorsHalGetSubHal` + `android::hardware::sensors::V2_0::subhal::implementation::sensors_hw_module`, NEEDED `libsnsapi.so, libsns_fastRPC_util.so, android.hardware.sensors@2.0.so, android.hardware.sensors@2.0-ScopedWakelock.so, libssc.so, libprotobuf-cpp-full-3.9.1.so, libsnsdiaglog.so, libsensorslog.so, libhardware.so, libhidltransport.so, libhidlbase.so, libc++.so, graphics mapper libs`), plus `libssc.so`, `libsnsapi.so`, `libsns_fastRPC_util.so`, `sensors.qti` (newer, e.g. 142633 B), `libsns_registry_skel.so`, `libsnsdiaglog.so`, `libsensorslog.so`, `libssc_default_listener.so`, `libssc_default_listener` deps; ginkgo `hals.conf` = only `sensors.ssc.so` (no `sensors.rp.so`).
2. Keep sm6125-common `PRODUCT_PACKAGES += android.frameworks.sensorservice@1.0 android.hardware.sensors-service.xiaomi-multihal`, soong namespace `hardware/xiaomi`.
3. Juniper config: copy `/vendor/etc/sensors/config/*.json` (38) + `sns_reg_config` as-is; keep `hals.conf` with only `sensors.ssc.so` (the .rp sub-HAL cannot be loaded by AIDL multihal). Persist registry is generated by `sensors.qti` from configs; existing registry in persist may be reused or regenerated.
4. **Caveats / risks**: (a) Abov capsense/SAR (`sensors.rp.so`, `/sys/class/sensors/capsense_ch0..2`, `com.abov.sensor.capsense`, `vendor.qti.hardware.bluetooth_sar@1.0`) is lost unless a 2.x sub-HAL for it exists; (b) newer `sensors.ssc.so` talks to the SSC firmware delivered by juniper's stock ADSP (Android 10) — QMI/SSC protocol compatibility unverified, must test on device; (c) newer config parser/DRI schema version vs juniper JSONs (format unchanged v2 in juniper; verify `sensors.qti` logs); (d) persist registry generated by old sensors.qti: format compatibility to verify, worst case delete `/mnt/vendor/persist/sensors/registry` to regenerate.

### B. Sensors — route A (keep stock HMI blobs, HIDL 1.0 service)
1. Rebuild from AOSP16 `hardware/interfaces/sensors/1.0/default`: `android.hardware.sensors@1.0-service` + `android.hardware.sensors@1.0-impl` (static multihal) — same rc/interface as stock; add both to `PRODUCT_PACKAGES` and **remove** `android.hardware.sensors-service.xiaomi-multihal` (and `android.frameworks.sensorservice@1.0` if desired) from the inherited sm6125-common mk.
2. Vendor blobs: stock `sensors.ssc.so`, `sensors.rp.so`, `libssc.so`, `libsensorslog.so`, `libsnsdiaglog.so`, `libssc_default_listener.so`, `libsns_registry_skel.so`, `sensors.qti`, `sscrpcd` (from stock), `init.qcom.sensors.sh`, `etc/sensors/*` (hals.conf with both lines, sns_reg_config, 38 JSON), libsensorcal/libsensorndkbridge, sensorscalibrate + bluetooth_sar blobs; rc chowns as in §1.
3. Manifest: declare HIDL `android.hardware.sensors@1.0::ISensors/default` (plus keep `vendor.qti.hardware.sensorscalibrate@1.0`, `vendor.qti.hardware.bluetooth_sar@1.0`). Since VINTF level 7 in A16 lists AIDL ISensors as well (no optional), either (i) set manifest `target-level="5"` like A30s (cm5 is an empty stub in android16-release -> no mandatory HAL matrix; keep kernel level requirements in mind), or (ii) keep target-level 7 and add a thin AIDL `ISensors/default` service that forwards to the HIDL 1.0 impl, or (iii) accept checkvintf complaints (LOS sets `PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS := false`, but missing AIDL HAL in FCM can still be reported at boot/OTA).
4. Verify on device: `getprop | grep sensors`, `dumpsys sensorservice` lists accel/gyro/mag/prox/light, `/mnt/vendor/persist/sensors/registry/registry` regenerated, `lshal` shows `android.hardware.sensors@1.0::ISensors/default`.

### C. Light (both routes)
- Add `PRODUCT_PACKAGES += android.hardware.light-service.lineage` (already in sm6125-common common.mk:110). Ensure its vintf fragment (`aidl android.hardware.light ILights/default`, v1-2) is merged into the device manifest and `lineagelight` `scan_for_backlight_devices` is on for backlight sysfs.
- Remove stock `android.hardware.light@2.0-service`/`impl`/`lights.trinket.so` from vendor (unused by A16 framework; keep `android.hardware.light-V2-ndk` lib in system from LOS).
- Juniper mapping: BACKLIGHT = `/sys/class/backlight/panel0-backlight/brightness` (max 255); BATTERY/NOTIFICATIONS/ATTENTION = `/sys/class/leds/{red,green,blue}`; BUTTONS/KEYBOARD not present (no button backlight LED). The service rc chowns the needed sysfs nodes on early-boot.

### D. Vibrator (both routes)
- Vendor: `git clone` LineageOS `android_vendor_qcom_opensource_vibrator` branch `lineage-23.2` (plus dep `external/expat` if required by Android.bp); build `vendor.qti.hardware.vibrator.service` (default `use_libpalclient=false` -> `VibratorOL`/`LedVibratorDevice`), install `HapticsPolicy.xml` + `excluded-input-devices.xml` per `vibrator-vendor-product.mk`.
- Kernel: `CONFIG_LEDS_TRIGGER_TRANSIENT=y` (or delete the `write /sys/class/leds/vibrator/trigger "transient"` line from rc). DT `qcom,qpnp-vibrator-ldo` + `CONFIG_LEDS_QPNP_VIBRATOR_LDO=y` already match `LedVibratorDevice`'s `/qcom,qpnp-vibrator-ldo` realpath check.
- Remove stock `android.hardware.vibrator@1.0-service`/`impl`/`vibrator.default.so` from vendor.
- VINTF: AIDL `android.hardware.vibrator.IVibrator/default` (1-2) + `IVibratorManager/default` (1-2) per service vintf xml (`aidl android.hardware.vibrator version 2 fqname IVibrator/default`).
- Verify: `dumpsys vibrator_manager`, haptic on key press, `lshal`/`service list | grep vibrator`.

### E. What breaks if nothing is done
- Light: A16 `LightsService` finds no AIDL `ILights/default` -> screen backlight control broken (display dark/always max; depends on kernel/display init) and LED not controlled.
- Vibrator: no AIDL `IVibrator/default` -> no vibration; `VibratorManagerService` fails init.
- Sensors: `xiaomi-multihal` cannot dlopen HMI sub-HALs -> no sensors at all (`dumpsys sensorservice` empty); `sensors.qti` registry may still run.
- `vendor.qti.hardware.bluetooth_sar@1.0` declared in stock manifest vs @1.1 declared by LOS sm6125-common: only relevant if BT SAR is used; keep stock @1.0 blobs and declare @1.0, or drop if unused.

## 7. Web evidence, known SM6125 status, crDroid branch state

- Android docs `sensors-multihal` ("Port from Sensors Multi-HAL 1.0"): sub-HALs must export `sensorsHalGetSubHal_2_1`/`sensorsHalGetSubHal`; `sensors-aidl-hal`: AIDL sensors HAL "available in Android 13 and higher for new and upgraded devices".
- XDA: Redmi Note 8 (ginkgo) LineageOS 23.2 thread — "Device Bugs: None found"; laurel_sprout LOS 23.2 (Android 16 QPR2, kernel 4.14 non-GKI): users report it works (minor extra-dim fingerprint quirk, unlock vibration works). -> SM6125 + 4.14 + LOS 23.2 with the newer SSC AIDL stack is a proven combination on sibling devices.
- crDroid GitHub: no 16.0 branches for sm6125-common / ginkgo / laurel_sprout / mi439 (max 15.0/14.0); LineageOS has `lineage-23.2` for sm6125-common, ginkgo, laurel_sprout. Base the port on LineageOS sm6125-common lineage-23.2 + crDroid 16 common tree.
- A30s crDroid-16 template evidence: `agents_out/_r3_a30s/device_samsung_exynos7885-common/sensors/{Android.bp,service.cpp,android.hardware.sensors@1.0-service.exynos7885.rc}`, `manifest.xml` (target-level 5, line 98 HIDL sensors 1.0), `exynos7885-common.mk` lines 249-252 (`android.hardware.sensors@1.0-service.exynos7885`, `android.hardware.sensors@1.0-impl.samsung`), 288-290 (`android.hardware.vibrator-service.samsung`).

## 8. Evidence index (workspace-relative)

- Stock VINTF manifest: `device_tree_extracted/configs/vendor_vintf_manifest.xml` (line 6 target-level 4; 170 light@2.0; 269 sensors@1.0; 329 vibrator@1.0; 519 bluetooth_sar@1.0; 821 sensorscalibrate@1.0).
- Stock vendor listing: `E:/wsl/stock/ls_vendor.txt` (lines 555-594 = configs/hals.conf/sns_reg_config; 588+ init script); `E:/wsl/stock/ls_system.txt` (HIDL libs present in system).
- Stock text copies: `agents_out/_r3_sensors/cfg/{hals.conf,sns_reg_config,config/*.json}`, `agents_out/_r3_sensors/init.qcom.sensors.sh`.
- Kernel config: `agents_out/_r3_phone/juniper_config.txt` (SSC 5100, QTI_VIRTUAL_SENSOR 2772, QMI_SENSOR 2775, ABOV 2201, LEDS_QPNP_VIBRATOR_LDO 4015, LEDS_TRIGGER_TRANSIENT 4032, SPMI_WLED 3379).
- Input/sysfs dumps: `device_tree_extracted/hardware/{proc_bus_input_devices.txt,sysfs_input_i2c_drm.txt,sysfs_graphics_backlight_leds_power.txt}`.
- DT: `refs/_dtb_split/07.dtb` (decoded WSL `/root/r3_11/base07.dts`), `agents_out/_r3_kernel/dtbo_split/ov0.dump.txt` (abov@20).
- Persist: `refs/backup/persist.img.gz` (WSL `/root/r3_11/persist_work/persist.img`), props `refs/backup/getprop.txt`.
- Android 16 source copies: `agents_out/_r3_sensors/refs/` — `aosp16__SensorDevice.cpp`, `aosp16__HidlSensorHalWrapper.cpp`, `aosp16__10_default_Android.bp`, `aosp16__LightsService.java`, `aosp16__VibratorController.java`, `aosp16__VibratorManagerService.java`, `aosp16__CompatibilityMatrix.cpp`, `aosp16__VintfObject.cpp`, `aosp16__HalManifest.cpp`, `aosp16__MatrixHal.cpp`, `cm7_android16.xml`, `cm6_android16.xml`, `cm5_android16.xml` (empty stub), `cm7_android15-release.xml`, `cm7_android14-release.xml`, `cm6_android14.xml`, `cm8_android14.xml`, `qtivib__aidl_*`, `lineage_iface__light__*`, `hwxiaomi__aidl__sensors__*`, `ginkgo__sensors.ssc.so`.
- LOS 23.2 sm6125-common: `agents_out/_r3_rom/raw/LineageOS_android_device_xiaomi_sm6125-common_lineage-23.2_{manifest.xml,common.mk,lineage.dependencies}` (manifest line 1 target-level 7; common.mk 110/228-230/269).
- A30s crDroid-16 template: `agents_out/_r3_a30s/device_samsung_exynos7885-common/` and `refs/device_samsung_a30s/proprietary-files.txt` (lines 53-55 sensors.so rename, stock sensors.exynos7904.so).
- Binaries inspected in WSL `/root/r3_11/vx/` (sensors.ssc.so, sensors.rp.so, lights.trinket.so, vibrator.default.so, *-impl.so, sensors.qti) with `readelf -d/--dyn-syms` + `strings`.
