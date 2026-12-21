# R3-08 — Touch input bring-up for juniper (SM6125) under crDroid 16

Host-only research. Stock facts were re-verified against the current stock images
(`/root/stock/{vendor,system,product}.img`, mounted loop `ro,noload` in WSL; mounts are gone after
the 07:30 WSL restart) and the decompiled DT (`agents_out/_r3_touch/07.dts` = base DTB index 7,
`ov0.dts` = DTBO). Evidence lives in `agents_out/_r3_phone/`, `agents_out/_r3_drvmatrix/`,
`device_tree_extracted/`, scratch in `agents_out/_r3_touch/`.

## 0. Bottom line

- Stock touch is a **Synaptics TD4320 TCM v2.1 controller on SPI** (`spi@4a88000`, spi2.0) driven by
  the in-kernel `synaptics_tcm` driver. The DT compatible is **`wt-touch,touchscreen`** (Wingtech),
  not `synaptics,tcm-spi` — the brief's assumption is wrong. A second HW variant (Novatek NT36672A,
  panel `nt36672a_fdp_video_huaxian`) shares the same DT node and compatible; this unit is the
  Synaptics/Tianma one (`msm_drm.dsi_display0=dsi_td4320_tianma_vid_display:`).
- Stock `synaptics_tcm` is a **newer TCM release** than ginkgo-q-oss / LineageOS sm6125 have
  (zeroflash F35 + ROMBOOT host-download, dynamic-config sysfs, touch folded into the core module),
  plus Vsmart/Wingtech additions that are **not public** (wt-touch match, td4320 IC check,
  `/sys/class/vsm/tsp` sysfs, `update_tpfw` display->touch firmware-load notifier).
- Android sees `/dev/input/event3` **`synaptics_tcm_touch`** (direct touchscreen, X 0..1079,
  Y 0..2339, pressure 0..255, 10 slots); **no IDC exists anywhere** in stock; no touch service/HAL.
- Firmware: `/vendor/firmware/hdl_firmware.img` (111,979 B, sha256 `b2b3be41…`), requested by the
  driver with `request_firmware("hdl_firmware.img")` after an F35 host-download handshake. Stock
  kernel has **`/vendor/firmware/` added to firmware_class's `fw_path[]`** and
  `CONFIG_FW_LOADER_USER_HELPER_FALLBACK=y`; the (re)load is triggered from the display path via
  the Wingtech `update_tpfw_notifier` chain ("lcd_load_fw begin/end").
- crDroid 16 (kernel 4.14): ginkgo-q-oss's bundled `synaptics_tcm` is the **older** release,
  matches only `synaptics,tcm-spi`, uses `FW_IMAGE_NAME "synaptics/hdl_firmware.img"`, and its
  touch module (`CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_TOUCH`) is **not enabled** by the stock juniper
  config → it cannot be used as-is. Port the newer TCM release (public: `JingOS-team/kernel4.14`
  master; same release in TD4320 OEM trees) + `update_tpfw_notifier.{c,h}` (public Wingtech:
  realme5 / realme-trinket trees) + small Vsmart deltas; touch-info (TID) and vsm sysfs are
  optional. Details and the checklist are in §3.
- Risk flag: `agents_out/_r3_phone/dmesg_coldboot.txt` (TWRP, stock kernel) shows the stock
  driver stuck in an endless zeroflash F35 retry loop with the chip returning `0x00` on SPI at
  uptime 1338–1397 s — the "TWRP touch works" statement in the brief is not visible in this
  capture; see §4.

## 1. Stock touch stack

### 1.1 Kernel driver and config

Stock config `agents_out/_r3_phone/juniper_config.txt`:

| symbol | line | value |
|---|---|---|
| `CONFIG_INPUT_TOUCHSCREEN` / `CONFIG_TOUCHSCREEN_PROPERTIES` | 2099/2100 | y |
| `CONFIG_TOUCHSCREEN_SYNAPTICS_TCM` | 2160 | y (parent of the block below) |
| `…_TCM_SPI` / `_CORE` / `_DEVICE` / `_TESTING` / `_RECOVERY` / `_ZEROFLASH` / `_DIAGNOSTICS` | 2162–2169 | y |
| `…_TCM_I2C`, `…_TCM_REFLASH` | 2161, 2166 | not set |
| (no `…_TCM_TOUCH` symbol at all — touch is inside core) | — | — |
| `CONFIG_TOUCHSCREEN_NT36672_HOSTDL_SPI` | 2170 | y (Novatek variant) |
| `CONFIG_TOUCHSCREEN_TID_SUPPORT` / `_PROC_SUPPORT` / `_OPENSHORT_TEST` / `_LOCKDOWNINFO_SUPPORT` / `_GESTURE_SUPPORT` | 2171–2176 | y (`_OPENSHORT_TEST_STORE_RESULT` not set) |
| `CONFIG_SPI_QCOM_GENI`, `CONFIG_SPI_SPIDEV` | 2413, 2423 | y |
| `CONFIG_REGULATOR_QPNP_LCDB` | 2932 | y |
| `CONFIG_DRM_MSM`, `CONFIG_DRM_MSM_DSI_STAGING`, `CONFIG_FB_NOTIFY` | 3231, 3236, 3297 | y |
| `CONFIG_INPUT_EVDEV`, `CONFIG_INPUT_UINPUT`, `CONFIG_INPUT_LEDS`, `CONFIG_INPUT_MISC` | 2059, 2199, 2048, 2177 | y |
| `CONFIG_FW_LOADER`, `…_USER_HELPER`, `…_USER_HELPER_FALLBACK` | 1321–1325 | y |

Driver identity from both stock vmlinux ELFs (`root/dump/vmlinux.elf`, Oct 21 2020; and
`root/firmware/vmlinux_a5.elf`, Dec 8 2020 = the running build per
`device_tree_extracted/hardware/proc_version.txt`), via `agents_out/_r3_drvmatrix/vmlinux_a5.{strings.txt,nm}`:

- Newer TCM release symbols/strings: `syna_tcm_check_f35`, `syna_tcm_get_romboot_info`,
  `syna_tcm_run_bootloader_firmware`, `zeroflash_do_f35_firmware_download`,
  `zeroflash_do_romboot_firmware_download`, `zeroflash_check_uboot`,
  `zeroflash_sysfs_hdl_store`, `zeroflash_download_disp_config`, `testing_*`, `recovery_*`,
  dynamic-config attrs (`inhibit_frequency_shift`, `disable_hsync`, `rezero_on_exit_deep_sleep`,
  `charger_connected`, `no_baseline_relaxation`, `in_wakeup_gesture_mode`, `stimulus_fingers`,
  `grip_suppression_enabled`, `enable_thick_glove`, `enable_glove`), input name
  `synaptics_tcm_touch`, phys `synaptics_tcm/touch_input`.
- Vsmart/ODM-only additions (0 GitHub hits for `vsm_sysfs_init`, `IC:td4320`,
  `wt-touch,touchscreen`): `vsm_sysfs_init` ("vsm create sysfs"; attrs `doubletap_enable`,
  `get_ic_name`, `get_ic_vendor`, `get_fw_ver_ic`, `get_fw_ver_bin`; string `IC:td4320`,
  "Gesture Mode:%s"); IC check at probe (`cmdline_fts_tp= %s`, `module_name= %s`,
  `get fts,td4320_fail,this is not syna tp`, `td4320_`); power-off-charger guard
  (`offcharge mode,do not load tp probe`, `androidboot.mode=`).
- Firmware-load notifier (Wingtech, public in realme5/trinket trees, not in ginkgo):
  `update_tpfw_register_client` / `update_tpfw_unregister_client` /
  `update_tpfw_notifier_call_chain` (EXPORT_SYMBOL, `tpfw_notifier_list`, addresses near
  `0xffffff8008a0b5b8`) and the callbacks `syna_update_tpfw_fb_notifier_callback` /
  `nvt_update_tpfw_fb_notifier_callback` logging `lcd_load_fw begin` / `end` / `do noting`.
  Stock `dsi_panel.c` (dsi-staging) strings show `tp_reset_gpio` handling and per-panel branches
  `td4320` / `nt36672a`.
- Novatek variant strings: `nvt_ts_probe`, `nt36672a_`,
  `get nova,nt36672a_fail,this is not novatek tp`, `novatek,irq-gpio`, `novatek,swrst-n8-addr`,
  `novatek,spi-rd-fast-addr`, `novatek_ts_fw.bin`, `novatek_ts_mp.bin`.
- Compatible: **`wt-touch,touchscreen` occurs exactly twice** in stock vmlinux strings (the two
  drivers' match tables) and **`synaptics,tcm-spi` does not occur at all** (also no
  `synaptics,tcm`). No xref/disassembly was done (objdump rejects the phone-dumped ELF's machine
  type; IDA not run) — the chip-identity evidence is the strings above, the input device name,
  and the DTBO/panel cmdline.

### 1.2 Device tree

Base DTB (`agents_out/_r3_touch/07.dts`, `qcom,trinket-qrd`, `androidboot.dtb_idx=7`):

- `qupv3_se2_spi: spi@4a88000` ("qcom,spi-geni"), **status = "disabled"** in base (lines 6535–6553).
- pinctrl states (lines 8502–8590): `ts_int_active` = gpio88 pull-up drive 8, `ts_int_suspend` =
  gpio88 pull-down drive 2, `ts_reset_active` = gpio87 drive 8 pull-up, `ts_reset_suspend` =
  gpio87 pull-down drive 2, `ts_release` = gpio88+gpio87 pull-down drive 2.
- `pmi632_lcdb: qpnp-lcdb@ec00` → `lcdb_ldo_vreg` (lab), `lcdb_ncp_vreg` (ibb), `lcdb_bst_vreg`
  (lines 5161–5190).

DTBO `ov0` (applied on top, `androidboot.dtbo_idx=0`) — **fragment@38**, target
`<&qupv3_se2_spi>`, lines 2379–2422 of `ov0.dts`:

- `status = "okay"` on the SPI master; child `wt_touch@0` with `compatible =
  "wt-touch,touchscreen"`, `reg = <0>`, `spi-max-frequency = <0x927c00>` (9.6 MHz),
  `interrupt-parent = <&tlmm>`, `interrupts = <0x58 0x2008>` (GPIO 88), `vddl-supply =
  <&lcdb_ldo_vreg>`, `vddn-supply = <&lcdb_ncp_vreg>`, pinctrl-0/1/2 = the three states above.
- Synaptics props: `synaptics,bus-reg-name = "vddl"`, `synaptics,pwr-reg-name = "vddn"`,
  `synaptics,irq-gpio = <&tlmm 0x58 0x2008>`, `irq-on-state 0`, `reset-gpio = <&tlmm 0x57 0x00>`
  (GPIO 87), `reset-on-state 0`, `reset-active-ms 0x14` (20), `reset-delay-ms 0xc8` (200),
  `power-delay-ms 0xc8`, `spi-mode 3`, `byte-delay-us 0`, `block-delay-us 0`,
  `ubl-max-freq 0x4c4b40` (5 MHz), `ubl-byte-delay-us 0x14` (20), `tpio-reset-gpio <&tlmm 0x57 0>`.
  Every one of these names exists in the stock vmlinux strings (parsed by the stock driver).
- Novatek props: `novatek,irq-gpio <0x58 …>`, `novatek,reset-gpio <0x57 …>`,
  `novatek,swrst-n8-addr 0x3f0fe`, `novatek,spi-rd-fast-addr 0x3f310`.
- TID props: `touchpanel,rst-gpio <0x57 …>`, `touchpanel,irq-gpio <0x58 …>`,
  `touchpanel,codes = <0 0 0 0 0x8f 0 0 0 0 0 0 0 0 0 0>` (0x8f = KEY_WAKEUP), `status = "ok"`.

Panel mapping (same DTBO): fragment@7 `dsi_panel_pwr_supply_td4320` (vddio 1.8 V `0x1b7740`,
lab 5.5 V `0x53ec60`, ibb 5.5 V `0x53ec60`); fragment@8 `dsi_td4320_tianma_video`
(`td4320_fdp_video_tianma`, 1080×2340 (`0x438`×`0x924`), 60 Hz, `qcom,platform-reset-gpio` 0x5a =
GPIO 90, **`qcom,platform-tp-reset-gpio` 0x57 = GPIO 87**, `qcom,platform-lcm-iovdd-en-gpio` 0x61 =
GPIO 97, esd reg_read 0x10a → 0x1c, bl_ctrl_dcs); fragment@9/10 `dsi_panel_pwr_supply_nt36672a` +
`dsi_nt36672a_huaxian_video` (`nt36672a_fdp_video_huaxian`, same tp-reset GPIO 87); fragment@11
`qcom,dsi-display` with `lab-supply = <&lcdb_ldo_vreg>`, `ibb-supply = <&lcdb_ncp_vreg>` and both
panels in the dsi-display list.

**Consequence:** the touch IC's two supplies are the PMI632 LCDB lab/ibb rails, i.e. the same
±5.5 V bias rails the panel uses, and its reset line is the panel's `tp-reset` GPIO. Touch power
and panel power are coupled (see §4).

### 1.3 Firmware blobs and loading mechanism

Blobs (verified in the current vendor image listing `/root/r3_08_vendor/firmware`, sha256 computed):

| file | size | sha256 |
|---|---|---|
| `/vendor/firmware/hdl_firmware.img` | 111,979 | `b2b3be41fd3cbe3ab8c27a577d251680c4a278050b2b450e2ac3717d574598ee` |
| `/vendor/firmware/novatek_ts_fw.bin` | 118,784 | `ec82a79813148b12a78a2b965a2f2fe0ec8cc52b07e6f6febc961e0512c455e1` |
| `/vendor/firmware/novatek_ts_mp.bin` | 118,784 | `7ce1bbe976dcea37f38ab191c17f028de3899d5cee800a695d335bf79cf36ea3` |

No `romboot.img`, no `synaptics/` subdir, no other touch blob (`AbovCapSense.BIN` belongs to the
Abov variant, `CONFIG_INPUT_ABOV` is not set).

Loading path (strings in stock vmlinux + the matching JingOS newer-release source
`agents_out/_r3_touch/jing_zeroflash.c`):

1. On power-on the flashless TD4320 exposes RMI function **F$35**; the driver checks
   `PDT_END_ADDR == 0x35`, reads the F35 query (`has_host_download`), reads the F35 data
   (`error_code == REQUESTING_FIRMWARE`), then calls
   `request_firmware(&fw_entry, "hdl_firmware.img", tcm_hcd->pdev->dev.parent)`
   (`zeroflash_get_fw_image`) and downloads/parses the image (`zeroflash_parse_fw_image`,
   `zeroflash_download_app_fw`). `recovery_*`/`romboot` paths are for the recovery flow only and
   reference `romboot.img`, which is absent from /vendor.
2. `firmware_class` in stock vmlinux has `fw_path[]` =
   `/vendor/firmware/`, `/lib/firmware/updates/4.14.117-perf+`, `/lib/firmware/updates`,
   `/lib/firmware/4.14.117-perf+`, `/lib/firmware` (strings dump lines 44606–44611). **The
   `/vendor/firmware/` entry is a Vsmart/Qualcomm patch; ginkgo-q-oss `drivers/base/firmware_class.c`
   (lines 383–388) has only the four `/lib/firmware*` paths.**
3. `CONFIG_FW_LOADER_USER_HELPER_FALLBACK=y` in stock, so when the direct lookup misses the kernel
   raises a firmware uevent and waits (firmware_class 60 s timeout) for a userspace loader writing
   `/sys/class/firmware/<name>/{loading,data}`. ueventd does that from its `firmware_directories`:
   - system `/ueventd.rc` (inside system.img, line 1): `firmware_directories /etc/firmware/
     /odm/firmware/ /vendor/firmware/ /firmware/image/`
   - vendor `/vendor/ueventd.rc` line 31: `firmware_directories /vendor/firmware_mnt/image/`
   (the vendor file is at `/vendor/ueventd.rc`, not `/vendor/etc/ueventd.rc`).
4. **Trigger:** no init script or service loads/triggers touch firmware (grep of all stock
   `etc/init` files: only the `vsm/tsp` chown block below). The stock kernel instead carries the
   Wingtech `update_tpfw_notifier` chain (see §1.1). Public source
   `realme-kernel-opensource/realme5-kernel-source`: `drivers/input/touchscreen/update_tpfw_notifier.c`
   (43 lines, ATOMIC_NOTIFIER_HEAD `tpfw_notifier_list`) and its caller in
   `drivers/gpu/drm/msm/dsi-staging/dsi_panel.c` inside `dsi_panel_power_on` after the panel
   reset (`update_tpfw_notifier_call_chain(1, NULL)`); both touch drivers register with the chain
   and log `lcd_load_fw begin/end`. Stock vmlinux strings confirm the same pieces for juniper
   (`update_tpfw_*` exported symbols, `lcd_load_fw` messages, dsi_panel `tp_reset_gpio` +
   `td4320`/`nt36672a` branches). Interpretation (not disassembled): the display driver tells the
   touch driver to (re)load TP firmware at panel power-on, i.e. when /vendor is mounted and the
   LCDB rails are on; that is why the stock kernel can use the direct `/vendor/firmware/` path.
5. The driver also exposes sysfs triggers (newer release): `/sys/bus/spi/devices/spi2.0/zeroflash/hdl`
   (`zeroflash_sysfs_hdl_store`, write 1 = reset + host download), `testing/*`, `recovery/ihex`
   (binary, write-only, ihex firmware via sysfs), and dynamic-config attributes. Nothing in stock
   userspace uses them.

### 1.4 Input devices as Android 10 sees them

`device_tree_extracted/hardware/proc_bus_input_devices.txt` and `dumpsys_input_head.txt`:

- **event3 `synaptics_tcm_touch`** — Phys `synaptics_tcm/touch_input`, Sysfs
  `/devices/platform/soc/4a88000.spi/spi_master/spi2/spi2.0/input/input3`, Bus 0000 Vendor 0000
  Product 0001 Version 0200, PROP=2 (DIRECT), EV=b, KEY=400 0 0 8000 0 0,
  ABS=660800001000003. InputReader: Device 3, Classes 0x00000015, Location
  `synaptics_tcm/touch_input`, KeyLayoutFile `/system/usr/keylayout/Generic.kl`,
  **ConfigurationFile: (empty)**, Touch Input Mapper mode direct, GestureMode multi-touch,
  DeviceType touchScreen, raw X 0..1079, Y 0..2339, Pressure 0..255, TrackingId 0..65535,
  Slot 0..9, viewport 1080×2340.
- **event1 `touchpanel-input`** — Bus 0019 (BUS_HOST), Phys empty, Sysfs
  `…/spi2.0/touchscreen/touchpanel/input1`, EV=3 (keys only), KEY=47f000f 6000000000000 0 0 0 0 0 0 8000 0 0;
  created by the Wingtech TID module (`touch-info.c`: class `touchscreen`, device `touchpanel`,
  input name `touchpanel-input`, keys from DT `touchpanel,codes`). Not a touch source.
- Other events: event0 qpnp_pon, event2 gpio-keys, event4/5 trinket-idp-snd-card jack.

Other userspace facts:

- **IDC: none.** `/system/usr/idc` holds only `AVRCP.idc`, `qwerty.idc`, `qwerty2.idc`;
  no `.idc` in /vendor or /product; dumpsys shows `ConfigurationFile:` empty for the touch device.
  Stock relies on InputReader's defaults (direct + BTN_TOUCH + ABS_MT_* + slots).
- `/vendor/etc/permissions/android.hardware.touchscreen.multitouch.jazzhand.xml` declares
  `android.hardware.touchscreen`, `.multitouch`, `.multitouch.distinct`, `.multitouch.jazzhand`,
  `faketouch` (standard AOSP file; also shipped by AOSP handheld config).
- ueventd: system `/ueventd.rc` has `dirname /dev/input` (14), `/dev/uinput 0660 uhid uhid` (48),
  `/dev/input/* 0660 root input` (52), `/sys/devices/virtual/input/input* enable|poll_delay 0660
  root input` (65–66). Vendor `/vendor/ueventd.rc` has `/dev/spidev2.0 0660 system audio` (228),
  `/dev/spidev0.0` (175), fts/aoi and `secure_touch` rules — no touch sysfs rules.
- `/vendor/etc/init/hw/init.target.rc`, inside **`on boot`** (lines 158–165): `chown system system
  /sys/class/vsm/tsp/{doubletap_enable,get_ic_name,get_ic_vendor,get_fw_ver_ic,get_fw_ver_bin,fts_test}`
  plus `chmod 0660 doubletap_enable` only. (`fts_test` has no matching string in vmlinux — stale
  line, harmless.) No touch service anywhere.
- Vendor sepolicy (`/vendor/etc/selinux/vendor_sepolicy.cil`, `vendor_file_contexts`):
  types `sysfs_touch`, `sysfs_touch_aoi`, **`vsm_tsp_sysfs`**; genfscon `sysfs
  /devices/virtual/input/ftm4_touch` → `sysfs_touch`, `/devices/virtual/fts/touch_aoi` →
  `sysfs_touch_aoi`, `/android_touch` → `sysfs_touch`; file_contexts
  `/sys/devices/virtual/vsm/tsp(/.*)` → `vsm_tsp_sysfs` (line 369) and
  `/vendor/firmware(/.*)?` → `vendor_firmware_file` (line 280); allows
  `system_app_29_0 vsm_tsp_sysfs` (dir search, file rw) and `system_server_29_0 vsm_tsp_sysfs`
  (file write/open). `plat_sepolicy.cil` has no sysfs touch genfscon (39 generic `touch` hits).
  Stock has no touch HAL entry in `/vendor/manifest.xml` (grep: no match).

## 2. Driver source availability (GitHub code search, 2026-12-21)

| tree | TCM driver | TID touch-info | other |
|---|---|---|---|
| `MiCode/Xiaomi_Kernel_OpenSource` @ `82e7d595` (ginkgo-q-oss, 4.14.117) | **older** release: `synaptics_tcm_core.c` 3708 / `spi.c` 670 / `zeroflash.c` 1012 lines; match `synaptics,tcm-spi`; `FW_IMAGE_NAME "synaptics/hdl_firmware.img"`; single `REPORT_HDL` syncbox (`zeroflash_download_firmware_work`), no F35/ROMBOOT split, no `hdl` sysfs, no dynamic-config attrs, no romboot; touch is a separate module `CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_TOUCH` | no | no `update_tpfw`, no nt36672 hostdl |
| `LineageOS/android_kernel_xiaomi_sm6125` branch `lineage-24.0` (4.14.357-openela) | same older release files (670/1012) | yes: `drivers/input/touchscreen/touch-info.c` 3324 lines + `include/linux/input/touch-info.h`; Kconfig `TOUCHSCREEN_TID_*` | no nt36672 hostdl, no update_tpfw |
| `JingOS-team/kernel4.14` master | **newer** release = stock's pre-Vsmart base: `core.c` 4251, `spi.c` 701, `zeroflash.c` 1485, `recovery.c` 1327, `touch.c` 1292; `zeroflash_do_f35_firmware_download`, `zeroflash_do_romboot_firmware_download`, `zeroflash_sysfs_hdl_store`, `zeroflash_download_disp_config`, `hdl_firmware.img`; Makefile `synaptics_tcm_core_module-objs := synaptics_tcm_core.o synaptics_tcm_touch.o` (touch folded into core), Kconfig has **no** `_TOUCH` symbol — matches stock config shape; match `synaptics,tcm-spi` | no | no vsm/tpfw/td4320 strings |
| `realme-kernel-opensource/realme5-kernel-source` (Wingtech, SM6125, 4.14.98) | older release | `touch-info.c` 2930 lines | `update_tpfw_notifier.c` (43 lines) + `include/linux/update_tpfw_notifier.h`, called from dsi-staging `dsi_panel.c` (in `dsi_panel_power_on`, after panel reset) |
| other TD4320 trees (`realme_Q_3pro_5pro_X_XT-AndroidR-kernel-source` oppo_touchscreen/Synaptics/TD4320, realme_mt6785, Teracube-4.19, etc.) | newer release with TD4320 board data | — | — |

Zero GitHub code hits for `wt-touch,touchscreen`, `vsm_sysfs_init`, `TOUCHSCREEN_NT36672_HOSTDL_SPI`.
`update_tpfw_register_client` is public Wingtech code (458 hits, incl. `silont-project/kernel_realme_trinket`:
`include/linux/update_tpfw_notifier.h` + `drivers/input/touchscreen/update_tpfw_notifier.c`).

Delta of stock vs the newer public release:
- Wingtech-common, public: touch-info.c (TID, `touchpanel,*` DT parse, gesture keys,
  `ctp_openshort_test`, lockdown_info, resets), `update_tpfw_notifier` chain + the
  `lcd_load_fw` callback in the touch drivers + `dsi_panel.c` caller, `offcharge`/`cmdline_fts_tp`
  checks, panel-maker firmware-name schemes.
- Vsmart-only, **not public**: compatible `wt-touch,touchscreen`, TD4320 IC check
  (`IC:td4320`), `vsm_sysfs_init` (`/sys/class/vsm/tsp/*`), TD4320 branch of the dsi_panel
  trigger, `get_fw_ver_bin`.
- `CONFIG_TOUCHSCREEN_NT36672_HOSTDL_SPI` (Novatek variant driver) has no public source.

## 3. What crDroid 16 (Android 16 / LOS 23.2, 4.14 kernel) needs

### 3.1 Kernel driver

Do **not** use the bundled ginkgo/LineageOS `synaptics_tcm` as-is: with the stock juniper config
the r3_37 working build leaves `# CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_TOUCH is not set`
(`agents_out/r3_37_juniper_defconfig_draft.txt` line 2159) → no touch input device; and its
zeroflash/FW-path/protocol generation is older than stock's.

Recommended: drop the newer TCM release (`JingOS-team/kernel4.14` master: `synaptics_tcm/`
`core.c`, `core.h`, `spi.c`, `zeroflash.c`, `recovery.c`, `touch.c`, `testing.c`, `device.c`,
`diagnostics.c`, `reflash.c`, `Kconfig`, `Makefile`) into `drivers/input/touchscreen/` of the
crDroid 4.14 tree (Track A ginkgo-q-oss or Track B LineageOS sm6125; compile-check against the
chosen tree's 4.14.x), then patch:

1. **DT match** — add `{ .compatible = "wt-touch,touchscreen" }` to
   `syna_tcm_of_match_table` in `synaptics_tcm_spi.c` (keep `synaptics,tcm-spi`). Without this
   nothing binds to the stock DTBO node.
2. **IC identity** — Jing's `syna_tcm_sensor_detection()` reads the identify report and, on
   `-ENXIO` over SPI, runs `syna_tcm_check_f35()`; there is no `td4320` name check. Verify on HW
   that the TD4320 identify passes (TCM v2.1); if not, relax the check (the Vsmart `td4320_` string
   check is not in public source and cannot be copied verbatim).
3. **Firmware name** — Jing has `FW_IMAGE_NAME "synaptics/hdl_firmware.img"`; stock file is
   `/vendor/firmware/hdl_firmware.img`. Either patch `FW_IMAGE_NAME` to `"hdl_firmware.img"`, or
   place the blob at `/vendor/firmware/synaptics/hdl_firmware.img`.
4. **Firmware lookup/timing** — add `"/vendor/firmware/"` to `fw_path[]` in
   `drivers/base/firmware_class.c` (as stock does) and/or keep
   `CONFIG_FW_LOADER_USER_HELPER_FALLBACK=y`; critically, load must happen after /vendor is
   mounted and the LCDB rails are on (see §1.3 item 4 and §4).
5. **Load trigger** — port the Wingtech `update_tpfw_notifier.{c,h}` and the call in
   `drivers/gpu/drm/msm/dsi-staging/dsi_panel.c` (panel power-on after reset) plus the syna
   `update_tpfw` callback (`lcd_load_fw`), so the firmware (re)download is driven by the display
   path as in stock; the simpler fallback is to defer `zeroflash_init`'s download out of probe
   (workqueue/delay until userspace and /vendor are up) and use the zeroflash `hdl` sysfs to
   retrigger.
6. **Optional, not needed for touch**: TID `touch-info.c` (only if you want the
   `touchpanel-input` gesture keys, `/proc/touchscreen/*` openshort/lockdown, gesture sysfs;
   source in LineageOS sm6125 lineage-24.0 + Kconfig TID symbols + Makefile + header); Vsmart
   `vsm_sysfs_init` (`/sys/class/vsm/tsp/*`, backed by juniper-only `SYSFS_VSM_CLASS` — no source
   anywhere; re-implement from strings if the Vsmart settings app matters, otherwise drop the
   `vsm/tsp` chown lines); Novatek variant (`NT36672_HOSTDL_SPI`, no public source — only needed
   for a huaxian-panel unit).

### 3.2 Kernel config

Keep the stock juniper symbols of §1.1 unchanged — they match Jing's Kconfig option names
(`CONFIG_TOUCHSCREEN_SYNAPTICS_TCM=y`, `_SPI/_CORE/_DEVICE/_TESTING/_RECOVERY/_ZEROFLASH/_DIAGNOSTICS=y`,
`_I2C/_REFLASH` off, no `_TOUCH` symbol). They survived the ginkgo build
(`agents_out/r3_37_juniper_defconfig_draft.txt` lines 2155–2165). Also keep
`CONFIG_SPI_QCOM_GENI=y`, `CONFIG_REGULATOR_QPNP_LCDB=y`, `CONFIG_FB_NOTIFY=y`,
`CONFIG_DRM_MSM=y`, `CONFIG_DRM_MSM_DSI_STAGING=y`, `CONFIG_INPUT_EVDEV=y`,
`CONFIG_FW_LOADER_USER_HELPER_FALLBACK=y`. TID symbols only if touch-info is ported.

### 3.3 Device tree

The stock base DTB (index 7, `qcom,trinket-qrd`) and the stock DTBO (index 0) already describe
the touch node and panels. If the crDroid kernel build compiles its own `trinket-qrd` DTB from
source, port the stock juniper deltas into it (or reuse the stock 07.dtb): `qupv3_se2_spi` node
+ pinctrl gpio87/88 states + the DTBO fragment@38 child `wt_touch@0` and the panel fragments
7–11. Otherwise the ginkgo trinket-qrd DTS has no touch node and no juniper panels.

### 3.4 Userspace (IDC / overlay / permissions / sepolicy)

- **IDC**: none needed (stock has none; defaults work). Do not invent one unless a unit misbehaves.
  If TID is ported, `touchpanel-input` (EV_KEY only, KEY_WAKEUP 0x8f) reappears as a key-only
  device — optional IDC if you want it ignored.
- **Overlay**: nothing touch-specific. Keep the touchscreen feature XML (stock vendor copy
  `android.hardware.touchscreen.multitouch.jazzhand.xml`; AOSP handheld config also ships it).
- **ueventd**: crDroid 16 `system/core` rootdir `ueventd.rc` (checked at
  `crdroidandroid/android_system_core` `16.0`, scratch copies `crdroid16_root_ueventd.rc`) has the
  same `firmware_directories /etc/firmware/ /odm/firmware/ /vendor/firmware/ /firmware/image/`
  and `/dev/input/* 0660 root input` rules as stock. Android 16 ueventd still implements the
  firmware uevent handler (`init/firmware_handler.cpp`: sysfs `loading`/`data`, 60 s fallback
  timeout; `init/ueventd_parser.cpp`: `firmware_directories`). If the vendor image is rebuilt,
  keep the stock `/vendor/ueventd.rc` or an equivalent vendor rule.
- **sepolicy**: nothing is required for basic touch (input nodes are `root input 0660`;
  InputReader runs in system_server). If `vsm_sysfs` is ported: define/label the type
  (`/sys/devices/virtual/vsm/tsp` → e.g. `vsm_tsp_sysfs`) and allow system_server/system_app
  write, as stock vendor policy does. `/vendor/firmware(/.*)?` should stay `vendor_firmware_file`
  (stock vendor file_contexts line 280); AOSP/crDroid 16 system policy has `sysfs_firmware`
  (private/file.te, private/genfs_contexts) for the sysfs fallback.
- **init rc**: nothing to add; if vsm sysfs is not ported, drop the 7 `vsm/tsp` chown lines from
  the stock init.target.rc block (harmless errors otherwise).

## 4. Risks and observations

1. **Shared LCDB rails + shared tp-reset GPIO.** Touch `vddl`/`vddn` are PMI632 LCDB `lab`/`ibb`
   (±5.5 V, same rails as the panel's bias) and touch reset is the panel's
   `qcom,platform-tp-reset-gpio` (GPIO 87). If the display driver powers the rails down (blank /
   ESD recovery / suspend) the TD4320 loses power and cold-boots into F35 host-download mode:
   touch only works again if the driver re-downloads `hdl_firmware.img`. Any crDroid display
   (dsi-staging) bring-up that changes panel power sequencing or the tp-reset handling directly
   breaks touch. Stock solves this with the `update_tpfw` notifier fired from `dsi_panel_power_on`
   ("lcd_load_fw").
2. **TWRP dmesg shows the failure mode** (`agents_out/_r3_phone/dmesg_coldboot.txt`, stock kernel
   booted into TWRP; 8160 lines, uptime 1338.8–1397.3 s, ring buffer overwritten so early probe
   lines are gone): 6599 lines are `synaptics_tcm_spi spi2.0`, repeating ~730 times every
   ~40–80 ms: `syna_tcm_enable_irq Interrupt enabled` → `zeroflash_do_f35_firmware_download …
   Interrupt is disabled` → `syna_tcm_read_message … Incorrect header marker (0x00)` ×2 →
   `[synaptics_tcm_openshort]testing_syncbox` → `zeroflash_syncbox … zeroflash_do_f35_firmware_download`
   → `Prepare F35 firmware download` → `zeroflash_check_uboot (line 301) Failed to find F$35` →
   `zeroflash_do_f35_firmware_download (line 956) Failed to find valid uboot`. The chip returns
   0x00 on every SPI read (unpowered / held in reset / not responding), so the driver never
   reaches `request_firmware` (no request_firmware messages at all in the capture). The error
   path pulses reset and re-enables IRQ, the IRQ calls syncbox again → unbounded busy loop.
   This does not show TWRP touch working during that window (the brief's "TWRP touch works with
   stock kernel" may refer to an earlier moment, e.g. while the panel was on; not re-testable
   host-only). Takeaway for crDroid: (a) ensure rails/reset timing before `check_f35`; (b) bound
   the F35 retries instead of the endless reset/IRQ loop; (c) the same loop will occur whenever
   the chip is unpowered at probe.
3. **Firmware lookup at probe time on 4.14.** A synchronous `request_firmware()` during the SPI
   probe (kernel initcall, before /init, /vendor not mounted) cannot use `/vendor/firmware` even
   if `fw_path[]` contains it: direct lookup misses, the user-helper fallback cannot be serviced
   because ueventd is not running yet (60 s timeout stall at best; with fallback off, immediate
   failure). Options: replicate stock (fw_path += `/vendor/firmware/` + tpfw notifier-triggered
   load at panel power-on, as §3.1 items 4–5); put `hdl_firmware.img` into the ramdisk
   `/lib/firmware/`; or defer the first download to a delayed work after userspace is up.
4. **`synaptics/hdl_firmware.img` vs `hdl_firmware.img`**: the public newer driver's FW name has a
   subdir; the stock blob does not. Through the ueventd fallback the name is resolved relative to
   `firmware_directories` (= /vendor/firmware/), so the path must match the chosen name exactly.
5. **userhelper/sysfs fallback is still present in Android 16** (verified `firmware_handler.cpp`,
   `ueventd_parser.cpp` on `crdroidandroid/android_system_core` `16.0`), with firmware_directories
   from ueventd.rc; but it needs ueventd alive, the directory listed, the file labeled
   `vendor_firmware_file`, and ueventd policy allowance (`sysfs_firmware` exists in crDroid 16
   system sepolicy). The direct `fw_path` route is the more robust one on 4.14.
6. **Novatek SKU**: if a unit with the huaxian NT36672A panel shows up, `NT36672_HOSTDL_SPI` has
   no public source (0 hits); it would have to be ported from the stock vmlinux/ODM trees. All
   facts here (cmdline `dsi_td4320_tianma_vid_display`, `IC:td4320`) are for the Synaptics/Tianma
   unit.
7. **Old-driver attempt** (ginkgo synaptics_tcm + `CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_TOUCH=y` +
   patched match/FW name): possible but weak — old zeroflash has a different report/syncbox
   layout (`REPORT_HDL` only, no F35/ROMBOOT split, no `check_f35` new flow), so the TD4320
   host-download handshake may not interoperate; only try if porting the newer release fails to
   compile.

## 5. Sources and artifacts

- Stock evidence: `agents_out/_r3_phone/juniper_config.txt`, `dmesg_coldboot.txt`,
  `recovery_coldboot.log`, `juniper_proc.txt`; `device_tree_extracted/hardware/{proc_bus_input_devices.txt,
  dumpsys_input_head.txt,proc_version.txt}`; `refs/backup/proc_cmdline.txt`;
  `root/dump/vmlinux.elf`, `root/firmware/vmlinux_a5.elf`,
  `agents_out/_r3_drvmatrix/vmlinux_a5.{strings.txt,nm}`; WSL `/root/stock/{vendor,system,product}.img`.
- Decompiled DT: `agents_out/_r3_touch/07.dts` (base DTB 7), `ov0.dts` (DTBO; fragment@38 touch,
  fragments 7–11 panels); `agents_out/_r3_kernel/dtbo_split/ov0.dump.txt` (r3_02).
- Scratch sources in `agents_out/_r3_touch/`: `ginkgo_synaptics_tcm_{core.c,spi.c,zeroflash.c,Kconfig,Makefile}`
  (MiCode ginkgo-q-oss @82e7d595); `lin_{spi.c,zeroflash.c,touch_info.c,ts_Kconfig,ts_Makefile}`
  (LineageOS sm6125 lineage-24.0); `jing_{core.c,core.h,spi.c,zeroflash.c,recovery.c,touch.c,Kconfig,Makefile}`
  (JingOS-team/kernel4.14 master); `r5_{spi.c,zeroflash.c,touch_info.c,update_tpfw_notifier.c,update_tpfw_notifier.h,dsi_panel.c}`
  (realme5 kernel source); `crdroid16_{firmware_handler.cpp,ueventd_parser.cpp,root_ueventd.rc}`
  (crdroidandroid/android_system_core 16.0).
- Sibling context: `agents_out/r3_02_sm6125_kernel.md` (kernel trees),
  `agents_out/r3_37_juniper_defconfig_build.md` + `r3_37_juniper_defconfig_draft.txt` (working
  juniper defconfig on ginkgo, config lines quoted above), `r3_19_config_diff.txt`,
  `r3_01_a30s_stack.md` (template vendor-blob model: stock `/vendor` files become blob/overlay
  inputs — keep `hdl_firmware.img`, `/vendor/ueventd.rc`).
- Note: WSL `/root/stock/*.img` were mounted `ro,noload` at `/root/r3_08_{vendor,system,product}`
  for re-verification; the WSL restart unmounted them. No files were changed outside
  `agents_out/_r3_touch/` and this report.

