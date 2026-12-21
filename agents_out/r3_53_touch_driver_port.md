# R3-53 — synaptics_tcm driver port (JingOS newer F35/ROMBOOT release) into ginkgo-q-oss 4.14.117

**Result: DONE — ported and compile-tested, RC=0.** The newer Synaptics TCM release
(`JingOS-team/kernel4.14` master @ `84a635cee601934f5eee09da5ab8e1e2be269a26`, Linux 4.14.133)
is installed into a private copy of the ginkgo-q-oss tree (`/root/r3_53/src`, base
`82e7d59525bd170160d671ea76c5f8721208d857`, Linux 4.14.117), patched with the
`wt-touch,touchscreen` compatible, `FW_IMAGE_NAME -> "hdl_firmware.img"`, `"/vendor/firmware/"`
in `fw_path[]`, and the Wingtech `update_tpfw_notifier` chain (header + source + `dsi_panel.c`
call + syna callback/resume work). A clean arm64 build of `all` with the juniper defconfig
from `kernel_juniper` exits **0** (145 s), produces `Image`/`Image.gz`, 10 `.ko`, 14 `.dtb`;
symbols and strings are verified in `vmlinux`/`Image`.

Host-only: no adb/phone, no commits, `/root/k35`, `/root/k37`, `/root/k38`, `/root/r3_45`,
`/root/r3_46` untouched. Everything written is under `/root/r3_53`,
`agents_out/_r3_53/`, and this report.

---

## 0. What was asked, and one caveat on the wording

Port the newer public `synaptics_tcm` release (not the older ginkgo one) + `wt-touch,touchscreen`
match + firmware-path handling + `update_tpfw` hooks; compile-test; deliver report + patch.
Caveat: the brief mentions "TOUCHSCREEN_SYNAPTICS_TCM, _TOUCH, _SPI etc. as needed" — the newer
release has **no `TOUCHSCREEN_SYNAPTICS_TCM_TOUCH` symbol** (touch is folded into the core
composite object, exactly as in stock). So `_TOUCH` is intentionally absent; all other stock
TCM symbols (`_SPI`, `_CORE`, `_DEVICE`, `_TESTING`, `_RECOVERY`, `_ZEROFLASH`, `_DIAGNOSTICS`)
are `=y`, `_I2C`/`_REFLASH` unset — see §5.

---

## 1. Sources, URLs, commits

| what | repo / commit | URL pattern |
|---|---|---|
| newer TCM release (pre-Vsmart base) | `JingOS-team/kernel4.14`, branch `master`, HEAD **`84a635cee601934f5eee09da5ab8e1e2be269a26`** ("JingOS V1.1.0", 2021-11-23), Linux 4.14.133 | `https://raw.githubusercontent.com/JingOS-team/kernel4.14/84a635cee601934f5eee09da5ab8e1e2be269a26/drivers/input/touchscreen/synaptics_tcm/<file>` |
| public board-data header | same commit | `.../84a635ce.../include/linux/input/synaptics_tcm.h` |
| Wingtech `update_tpfw_notifier` | `realme-kernel-opensource/realme5-kernel-source` (also `silont-project/kernel_realme_trinket` master) | `drivers/input/touchscreen/update_tpfw_notifier.c`, `include/linux/update_tpfw_notifier.h` |
| base tree | `MiCode/Xiaomi_Kernel_OpenSource` `ginkgo-q-oss` @ `82e7d59525bd170160d671ea76c5f8721208d857` (copy of `/root/k35/src`) | local `/root/r3_53/src` |
| realme Q3 Pro/X/XT TD4320 (checked, **not used**) | `realme-kernel-opensource/realme_Q_3pro_5pro_X_XT-AndroidR-kernel-source` @ `0433efe3e436e4788d086df73d7a1854600b790c` | `drivers/input/touchscreen/oppo_touchscreen/Synaptics/TD4320/*` |

All 14 JingOS files were fetched individually from the pinned commit (no repo clone; ~460 KB
total) and sha256-verified; list saved in `agents_out/_r3_53/jing_sources_sha256.txt`:

```
caa069ab064c121ee8e05b5821f1a98b47c7856bdd2ac55e690009078de51e81  Kconfig
5e7f43aca265c3201c017ef40add2845c790cd544726e36d23d973b4952580c4  Makefile
39e1a33722e890c60fce3c8b3b0a2e632ba76954c6cf09a2f8dff713b559680f  synaptics_tcm_core.c
0fb6b7b2f904c0f8eebe3eca3510a5424e01b0014fa255bd04053d9a1946be76  synaptics_tcm_core.h
e932c3cd3ba65be78295bb3d569845c05ebe0201940900e126a7b794f05d9d79  synaptics_tcm_device.c
853dd8098669105d5085f8ee8634b5a9c737afded535f8dda1074f76d0f85cec  synaptics_tcm_diagnostics.c
7df6b38720906ff0b04e2a9308b66de3fa68588058640a959ade818d6ae89865  synaptics_tcm_i2c.c
b48e7dd24f5b73bbef35be1294c9a5a33d2d6805fc32fbee93e67023a1f2f621  synaptics_tcm_recovery.c
4068d94cd99b1cd482a28d21466e795f3ac4baecca64fdedb4de5dfe89cc4731  synaptics_tcm_reflash.c
f243a7f58764ae75f4d0aaf1bdbed4d2cdfaf23118732a6b5aa84c778b801234  synaptics_tcm_spi.c
ca9598f2a02faeb966946c0299d337a211cfbab5af79c6c0afa4de1c8efee8b9  synaptics_tcm_testing.c
c9da372548f5024dbf982e774f7980694e88673f3f9309c2a60ec2cb66b0b3c3  synaptics_tcm_testing.h
f1214774367114e46b7467a2ddc826e06026606735afa8ae125d8193c1cef4e6  synaptics_tcm_touch.c
005c33cde68b91e2cc9200e5ea6669207cf3167f5a18d77b9e2b3fdd50ce1827  synaptics_tcm_zeroflash.c
735dfe28a71de60d395592f3c3cf2332386a3b51f3b19f1374b3b81d6d6d4aa2  include/linux/input/synaptics_tcm.h
```

Why not the realme Q3 Pro `Synaptics/TD4320` dir: it is a **different, older branch** (core.c
79,801 B vs Jing 100,150 B; zeroflash 23,495 B vs 36,822 B), has no F35/ROMBOOT split
(FW name `"tp/synaptics/FW_TD4320_NF_TRULY.img"`, `tp_judge_ic_match("td4320_nf")`) and no
wt-touch/tpfw hooks. It cannot substitute for the Jing release.

Stock behaviour was cross-checked against the phone's `vmlinux_a5.elf` strings/nm and by
disassembling (aarch64-linux-android-objdump):
`syna_update_tpfw_fb_notifier_callback` @ `0xffffff80089f73c0` and `syna_resume_work_queue` @
`0xffffff80089f7940` (details §2/§4).

---

## 2. Comparison: ginkgo old release vs JingOS newer release

| file | old (ginkgo) lines | new (Jing) lines | diff +/- lines |
|---|---:|---:|---:|
| Kconfig | 128 | 102 | 30 |
| Makefile | 16 | 16 | 10 |
| synaptics_tcm_core.c | 3708 | 4251 | 1537 |
| synaptics_tcm_core.h | 678 | 735 | 155 |
| synaptics_tcm_spi.c | 670 | 701 | 81 |
| synaptics_tcm_zeroflash.c | 1012 | 1485 | 637 |
| synaptics_tcm_recovery.c | 898 | 1327 | 491 |
| synaptics_tcm_touch.c | 1272 | 1292 | 350 |
| synaptics_tcm_device.c | 707 | 721 | 48 |
| synaptics_tcm_diagnostics.c | 564 | 573 | 53 |
| synaptics_tcm_i2c.c | 504 | 522 | 90 |
| synaptics_tcm_reflash.c | 2186 | 2601 | 865 |
| synaptics_tcm_testing.c | 1938 | 1648 | 1398 |
| synaptics_tcm_testing.h | 85 | 405 | 390 |
| **total** | **14,366** | **16,379** | |

Key behavioural deltas of the newer release (this is what stock's pre-Vsmart base was):

- **Kconfig/Makefile**: `TOUCHSCREEN_SYNAPTICS_TCM_TOUCH` is gone; touch is folded into core
  (`synaptics_tcm_core_module-objs := synaptics_tcm_core.o synaptics_tcm_touch.o`);
  `touch.c` has no `module_init`/`syna_tcm_add_module` any more (core calls
  `touch_init`/`touch_reinit`/`touch_resume` directly).
- **zeroflash**: F35 vs ROMBOOT split — `REPORT_HDL_F35` / `REPORT_HDL_ROMBOOT`,
  `zeroflash_do_f35_firmware_download`, `zeroflash_do_romboot_firmware_download`,
  `zeroflash_check_uboot`, `zeroflash_download_disp_config`, open-short config,
  `zeroflash_sysfs_hdl_store` (`zeroflash/hdl` sysfs trigger), `DOWNLOAD_RETRY_COUNT 10`
  bounded retries with reset pulses. Old release had only `REPORT_HDL = 0xfe` and an
  unbounded `do { request_firmware ... msleep(100) } while` loop.
- **core**: F35 detection in `syna_tcm_sensor_detection()` (`read_message` fails with `-ENXIO`
  over SPI -> `syna_tcm_check_f35()` reads `PDT_END_ADDR`, expects `RMI_UBL_FN_NUMBER` 0x35,
  retries 10x with reset pulses); helper workqueue tasks (`RUN_APPLICATION_FIRMWARE`,
  `SEND_REINIT_NOTIFICATION`, `TOUCH_REINIT`, `SEND_ROMBOOT_HDL`); `syna_tcm_driver_removing`;
  dynamic-config sysfs set: `no_doze, disable_noise_mitigation, inhibit_frequency_shift,
  requested_frequency, disable_hsync, rezero_on_exit_deep_sleep, charger_connected,
  no_baseline_relaxation, in_wakeup_gesture_mode, stimulus_fingers, grip_suppression_enabled,
  enable_thick_glove, enable_glove`.
- **input header** `include/linux/input/synaptics_tcm.h`: adds `int tpio_reset_gpio;` to
  `struct syna_tcm_board_data` (required by Jing's spi.c/i2c.c) — the old ginkgo header lacks
  it, so the header is replaced too (diff = 26 lines, copyright + this field).
- Unchanged vs old: input name `synaptics_tcm_touch`, phys `synaptics_tcm/touch_input`,
  `FW_IMAGE_NAME "synaptics/hdl_firmware.img"`, match table only `"synaptics,tcm-spi"` —
  the last two are patched in §4.

---

## 3. Stock-only items vs the public Jing release, and what the port did

| stock item (from R3-08 + stock vmlinux_a5) | public in Jing/realme5? | action in this port |
|---|---|---|
| compatible `wt-touch,touchscreen` (DTBO fragment@38) | no | **added** to `syna_tcm_of_match_table` (kept `synaptics,tcm-spi`) |
| firmware blob `hdl_firmware.img` (stock path `/vendor/firmware/hdl_firmware.img`) | no (Jing: `synaptics/hdl_firmware.img`) | **patched** `FW_IMAGE_NAME` -> `"hdl_firmware.img"` |
| `fw_path[]` contains `/vendor/firmware/` | no (ginkgo: only `/lib/firmware*`) | **patched** `drivers/base/firmware_class.c` (entry right after `fw_path_para`) |
| `update_tpfw_notifier.{c,h}` chain + `dsi_panel` trigger | yes (Wingtech, realme5/trinket) | **ported** (new header + source, obj-y, `dsi_panel_power_on` call, syna callback) |
| syna callback `syna_update_tpfw_fb_notifier_callback` + `syna_resume_work_queue` ("lcd_load_fw begin/end/do noting") | no (Vsmart/Wingtech cherry-pick) | **reimplemented** from stock disassembly (§4) |
| td4320 IC check (`cmdline_fts_tp=`, `IC:td4320`, `get fts,td4320_fail,this is not syna tp`, `td4320_`) | **no** | not ported (non-public; Jing identifies via app/romboot/F35 — verify on HW) |
| `vsm_sysfs_init` `/sys/class/vsm/tsp/*` (`doubletap_enable`, `get_ic_name`, `get_ic_vendor`, `get_fw_ver_ic`, `get_fw_ver_bin`, "Gesture Mode:%s") | **no** | not ported (optional; drop the stock init.target.rc chown block or reimplement from strings) |
| TID `touch-info.c` (`touchpanel-input`, `/proc/touchscreen/*`, gesture, `tid_gesture_set_capability`) | yes (LineageOS sm6125, realme5) | not ported (optional; `CONFIG_TOUCHSCREEN_TID_*` absent from ginkgo) |
| offcharge guard (`offcharge mode,do not load tp probe`, `androidboot.mode=`) | **no** | not ported |
| Novatek `TOUCHSCREEN_NT36672_HOSTDL_SPI` | **no** | out of scope (other SKU) |

---

## 4. File-by-file changes

Total: **20 files, +4212 / -2057** (`git diff --stat` of `/root/r3_53/src` vs HEAD).

| file | change |
|---|---|
| `drivers/input/touchscreen/synaptics_tcm/{Kconfig,Makefile,synaptics_tcm_*.c,*.h}` (14 files) | replaced with Jing `84a635c...` release (old 13 source files + 1 header overwritten name-for-name; `synaptics_tcm_testing.h` 85 -> 405 lines) |
| `drivers/input/touchscreen/synaptics_tcm/synaptics_tcm_spi.c` | match table: added `{ .compatible = "wt-touch,touchscreen" },` alongside `synaptics,tcm-spi` |
| `drivers/input/touchscreen/synaptics_tcm/synaptics_tcm_zeroflash.c` | `#define FW_IMAGE_NAME "synaptics/hdl_firmware.img"` -> `#define FW_IMAGE_NAME "hdl_firmware.img"` (Jing line 45) |
| `drivers/input/touchscreen/synaptics_tcm/synaptics_tcm_core.h` | include `<linux/notifier.h>` unconditionally + `#include <linux/update_tpfw_notifier.h>`; in `struct syna_tcm_hcd` after `fb_notifier`: `struct notifier_block update_tpfw_notif; struct work_struct resume_work;` |
| `drivers/input/touchscreen/synaptics_tcm/synaptics_tcm_core.c` | + `#include <linux/update_tpfw_notifier.h>`; + `syna_resume_work_queue()` (logs `syna_resume_work_queue start/end`, calls `syna_tcm_resume()` if `in_suspend`, early-outs on `syna_tcm_driver_removing`); + `syna_update_tpfw_fb_notifier_callback()` (value==1: `lcd_load_fw begin` -> `schedule_work(&tcm_hcd->resume_work)` -> `lcd_load_fw end`; else `lcd_load_fw do noting`); probe: `INIT_WORK` + `update_tpfw_register_client` after the fb notifier block (logs `Failed to register update_tpfw_notif client` on error); probe error path (`err_create_run_kthread`): unregister + `cancel_work_sync`; `syna_tcm_remove`: unregister + `cancel_work_sync` right after `syna_tcm_driver_removing = 1` |
| `include/linux/input/synaptics_tcm.h` | replaced with Jing version (adds `tpio_reset_gpio`) |
| `include/linux/update_tpfw_notifier.h` (**new**, 28 lines) | Wingtech API: `tpfw_notifier_list`, `update_tpfw_register_client`, `update_tpfw_unregister_client`, `update_tpfw_notifier_call_chain` (cleaned: include guard, no trailing garbage) |
| `drivers/input/touchscreen/update_tpfw_notifier.c` (**new**, 41 lines) | `ATOMIC_NOTIFIER_HEAD(tpfw_notifier_list); EXPORT_SYMBOL_GPL(...)`; register/unregister `EXPORT_SYMBOL`; call_chain `EXPORT_SYMBOL_GPL` — from realme5/trinket source |
| `drivers/input/touchscreen/Makefile` | `obj-y += update_tpfw_notifier.o` |
| `drivers/base/firmware_class.c` | `fw_path[]`: added `"/vendor/firmware/",` after `fw_path_para` (stock order) |
| `drivers/gpu/drm/msm/dsi-staging/dsi_panel.c` | `#include <linux/update_tpfw_notifier.h>`; in `dsi_panel_power_on()` after `dsi_panel_reset()` succeeds: `update_tpfw_notifier_call_chain(1, NULL);` |

### 4.1 Stock semantics recovered from `vmlinux_a5.elf` (why the callback looks like this)

Disassembly of stock `syna_update_tpfw_fb_notifier_callback` (`0xffffff80089f73c0`):

```asm
cmp  x1, #1                    ; value == 1 ?
b.ne -> "lcd_load_fw do noting" (dev_info)
... dev_info("lcd_load_fw begin")
ldr  x8, [syna_data]           ; global tcm_hcd pointer (stock symbol `syna_data`)
add  x2, x8, #0x208            ; &tcm_hcd->resume_work
ldr  x1, [system_wq]
mov  w0, #8                    ; WORK_CPU_UNBOUND (NR_CPUS=8)
bl   queue_work_on
... dev_info("lcd_load_fw end")
ret  (0)
```

and stock `syna_resume_work_queue` (`0xffffff80089f7940`) is an instrumented copy of
`syna_tcm_resume()`: logs `syna_resume_work_queue start`, takes a mutex, skips everything if
`!tcm_hcd->in_suspend`, else `in_hdl_mode` -> `enable_irq(true)` + `syna_tcm_wait_hdl()` then
`touch_resume` + module resume, otherwise sleep(false)/rezero or `reset_n_reinit`, clears
`in_suspend`, logs `syna_resume_work_queue end`. The port keeps the same log strings
(`LOGI` produces `"%s info: <msg>"` with `__func__`, matching stock's format strings) and
calls `syna_tcm_resume()` instead of duplicating it.

Rationale: the TD4320 touch rails are the panel's PMI632 LCDB lab/ibb and reset is the
panel's `tp-reset` GPIO; `dsi_panel_power_on` is the earliest point after rails+reset are up,
so the chain fires there (as realme5 does) and the syna work performs the resume/HDL wait
instead of relying only on the fb blank notifier.

---

## 5. Config

- Seed: `kernel_juniper/arch/arm64/configs/juniper_defconfig` (sha256
  `de316be01fc60c277b03cbc637b9c08df636557f2b361193ba834cd3579b8f48`) copied to
  `/root/r3_53/out/.config`.
- `make O=/root/r3_53/out ARCH=arm64 olddefconfig` -> **rc=0**. Diff vs the draft: **only**
  `# CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_TOUCH is not set` is dropped (symbol no longer exists
  in Jing's Kconfig) — resolved config now has the same shape as stock's juniper config.
  Resolved copy: `/root/r3_53/logs/resolved_juniper_defconfig.config` (sha256
  `9f9b4b0b5db71c4a9c1a38c0706f3209ee9a461ceedb1bea14c0a6c4a662ce91`).
- TCM symbols in resolved `.config`:

```
CONFIG_TOUCHSCREEN_SYNAPTICS_TCM=y
# CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_I2C is not set
CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_SPI=y
CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_CORE=y
CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_DEVICE=y
CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_TESTING=y
# CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_REFLASH is not set
CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_RECOVERY=y
CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_ZEROFLASH=y
CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_DIAGNOSTICS=y
```
plus `CONFIG_I2C=y`, `CONFIG_DRM_MSM_DSI_STAGING=y`, `CONFIG_FB_NOTIFY=y`,
`CONFIG_FW_LOADER_USER_HELPER=y`, `CONFIG_FW_LOADER_USER_HELPER_FALLBACK=y`,
`CONFIG_BACKLIGHT_KTD3136=y` (carried from R3-37 link fix).
No defconfig file was added to the source tree (same out-of-tree seeding as `kernel_juniper`).

---

## 6. Build evidence

Environment (`/root/r3_53/env_clang12_android.sh`, identical to R3-35/R3-37):

```bash
export PATH=/root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b/bin:/root/twrp/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9/bin:$PATH
export ARCH=arm64 SUBARCH=arm64
export CC=clang
export CLANG_TRIPLE=aarch64-linux-gnu-
export CROSS_COMPILE=aarch64-linux-android-
export HOSTCFLAGS="-Wall -Wmissing-prototypes -Wstrict-prototypes -O2 -fomit-frame-pointer -std=gnu89 -fcommon"
```

Commands (run in WSL Debian as root):

```bash
source /root/r3_53/env_clang12_android.sh
cd /root/r3_53/src
cp /mnt/c/Users/Ignat/Downloads/Experiment/vsmart/kernel_juniper/arch/arm64/configs/juniper_defconfig /root/r3_53/out/.config
make O=/root/r3_53/out ARCH=arm64 olddefconfig
make -j20 O=/root/r3_53/out ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- \
     CROSS_COMPILE=aarch64-linux-android- HOSTCFLAGS="$HOSTCFLAGS" all
```

| build | what | wall | rc | outcome |
|---|---|---|---|---|
| 1 (`logs/build1.log`) | full clean build after port | 145 s | **0** | success, no errors; 42 warnings (41 pre-existing baseline from R3-37 + 2 in `synaptics_tcm_zeroflash.c:980/983` pre-existing Jing `-Wmisleading-indentation`) |
| 2 (`logs/build2.log`) | incremental after lifetime-safety fix (`update_tpfw_unregister_client` + `cancel_work_sync` at top of `syna_tcm_remove`, early-out in work) | 40 s | **0** | success; log has 0 `warning:` lines (only the two benign `gsi_write_channel_scratch` genksyms lines) |

Artifacts (final, build 2; `/root/r3_53/out`):

| artifact | size (B) | sha256 |
|---|---|---|
| `arch/arm64/boot/Image.gz` | 11,031,630 | `e30c30a232f32f439c8543f1fe59bb5822bc4c2df67f3d9d120bbe37bfdff147` |
| `arch/arm64/boot/Image` | 30,843,392 | `9525a1c68f8a06e529f2bfb856cabfb1e41a7be891f5dace5eb91c574f644afd` |
| `vmlinux` (deleted after checks) | 270,032,304 | `a3617417b0fd9795f537ef2babefe96a9c6d18fecb7cdce5c6a63f7dad4fbf53` |
| `System.map` | 4,767,688 | `341789907a698b69198a03813aa061fdaaf52a53379011ea70e500de563e79f8` |

- `Image`: *Linux kernel ARM64 boot executable Image, little-endian, 4K pages*; banner
  `Linux version 4.14.117-perf+ ... clang version 12.0.5 ... #2 SMP PREEMPT ...`; `gzip -t OK`,
  `zcat Image.gz | sha256sum` == `Image` sha256.
- **10 modules**: `rdbg.ko, mpq-adapter.ko, mpq-dmx-hw-plugin.ko, msm-geni-ir.ko,
  mmc_test.ko, wil6210.ko, msm_11ad_proxy.ko, lcd.ko, efivarfs.ko, br_netfilter.ko`
  (same set as R3-37).
- **14 dtbs**.
- Touch objects built-in: `synaptics_tcm_{core,touch,spi,zeroflash,recovery,testing,device,diagnostics}.o`
  (+ `synaptics_tcm_core_module.o` composite), `update_tpfw_notifier.o`,
  `firmware_class.o`, `dsi-staging/dsi_panel.o`.

Symbol evidence (`System.map`, final):

```
ffffff80089a06d4 T update_tpfw_register_client
ffffff80089a06f4 T update_tpfw_unregister_client
ffffff80089a0714 T update_tpfw_notifier_call_chain
ffffff80089a0c04 t syna_tcm_spi_probe
ffffff80089a1fc0 t syna_tcm_probe
ffffff80089a62f4 t syna_resume_work_queue
ffffff80089a6368 t syna_update_tpfw_fb_notifier_callback
ffffff80089abe74 t zeroflash_syncbox
ffffff80089acb48 t zeroflash_do_f35_firmware_download
ffffff80089ad2dc t zeroflash_do_romboot_firmware_download
ffffff80089adaa0 t zeroflash_sysfs_hdl_store
ffffff800a6a76b8 B tpfw_notifier_list
```

String evidence (`strings -a vmlinux`, final; `syna_tcm_check_f35` is inlined into
`syna_tcm_sensor_detection` so it has no own System.map entry but is in strings):

| string | count |
|---|---:|
| `wt-touch,touchscreen` | 1 |
| `synaptics,tcm-spi` | 1 |
| `hdl_firmware.img` | 1 |
| `synaptics/hdl_firmware.img` | **0** |
| `/vendor/firmware/` | 1 |
| `lcd_load_fw begin` / `lcd_load_fw end` / `lcd_load_fw do noting` | 1 / 1 / 1 |
| `syna_resume_work_queue start` | 1 |
| `synaptics_tcm_touch` | 4 |
| `syna_tcm_check_f35` | 2 |
| `zeroflash_do_f35_firmware_download` | 4 |
| `zeroflash_do_romboot_firmware_download` | 3 |
| `zeroflash_sysfs_hdl_store` | 3 |
| `zeroflash_download_disp_config` | 3 |
| `Failed to register update_tpfw_notif client` | 1 |

Object checks: `strings synaptics_tcm_spi.o` -> both `synaptics,tcm-spi` and
`wt-touch,touchscreen`; `objdump -dr dsi_panel.o` -> `R_AARCH64_CALL26
update_tpfw_notifier_call_chain`. Full output: `agents_out/_r3_53/verify_evidence_final.txt`.

Patch: `agents_out/_r3_53/r3_53_touch_driver_port.patch` — 333,662 B, sha256
`4069292364341f843871af106575cfe4a32f6d798c089f7cb4a8ed5713d2427c`, 20 files,
+4212/-2057. Validated twice: `git apply --check --reverse` on the built tree OK, and
`git apply --cached --check` against the pristine HEAD index (fresh `GIT_INDEX_FILE`,
`git read-tree HEAD`) **OK** — i.e. it applies cleanly to unmodified ginkgo-q-oss
`82e7d595...`.

---

## 7. Integration checklist / remaining TODOs

1. **Apply the patch** to the kernel tree you ship (`git apply
   agents_out/_r3_53/r3_53_touch_driver_port.patch` from repo root) or reuse
   `/root/r3_53/src`. No commit was made anywhere.
2. **Defconfig**: keep `kernel_juniper` defconfig unchanged; `olddefconfig` drops the stale
   `TOUCHSCREEN_SYNAPTICS_TCM_TOUCH` line by itself. Required symbols are listed in §5.
3. **DT (R3-46)**: the touch node must keep `compatible = "wt-touch,touchscreen"` and the
   `synaptics,*` properties from the stock DTBO fragment@38 — verified all names Jing's
   `parse_dt()` reads exist there (`bus-reg-name`, `pwr-reg-name`, `irq-gpio`, `irq-on-state`,
   `power-gpio`(opt), `power-on-state`(opt), `power-delay-ms`, `reset-gpio`, `reset-on-state`,
   `reset-active-ms`, `reset-delay-ms`, `tpio-reset-gpio`, `byte-delay-us`, `block-delay-us`,
   `spi-mode`, `ubl-max-freq`, `ubl-byte-delay-us`) plus `vddl-supply`/`vddn-supply`
   (PMI632 LCDB lab/ibb).
4. **Vendor blobs**: keep `/vendor/firmware/hdl_firmware.img` (111,979 B, sha256
   `b2b3be41…`). Both lookup paths now work: direct `fw_path[]` contains `/vendor/firmware/`
   and `CONFIG_FW_LOADER_USER_HELPER_FALLBACK=y` remains set with ueventd
   `firmware_directories` including `/vendor/firmware/`.
5. **HW bring-up checks** (untested on phone by design): dmesg should show
   `Found F$35`, `Prepare F35 firmware download`, `Start of firmware download`,
   `End of firmware download`, then `synaptics_tcm_touch` input device. The zeroflash module
   is initialized from `syna_tcm_module_work` 30 s after probe (`schedule_delayed_work(...,
   30*HZ)`), i.e. after `/vendor` is mounted; `syna_tcm_check_f35()` retries 10x with reset
   pulses and fails with `-ENODEV` if the chip returns 0x00 (the TWRP dmesg failure mode,
   R3-08 §4.2 — rails/reset must be up).
6. **Not ported** (non-public Vsmart/Wingtech additions or optional): td4320 IC identity
   check, `/sys/class/vsm/tsp/*` sysfs, TID `touch-info.c`/gesture/openshort, offcharge guard,
   Novatek NT36672 host-download driver. If a real unit turns out to identify as something
   other than TD4320 or the vsm sysfs is needed by the Vsmart settings app, those would have
   to be reimplemented from stock strings/disassembly (R3-08 §1.1/§3.1).
7. **Panel/touch coupling**: the tpfw trigger lives in `dsi_panel_power_on()` (dsi-staging).
   If the display power path is changed later, keep the call after `dsi_panel_reset()` or
   touch will not reload firmware after panel off/on. Stock's work only acts when
   `tcm_hcd->in_suspend` is true (same as our `syna_resume_work_queue`); the fb notifier path
   (`syna_tcm_fb_notifier_cb`) still handles suspend/resume independently.
8. **Possible follow-up**: if HW shows the first panel power-on needs an explicit HDL while
   `in_suspend == 0`, extend `syna_resume_work_queue` to call `syna_tcm_check_hdl(...)`/
   re-init when `in_hdl_mode` — not done because stock doesn't do it.

---

## 8. Files / artifacts

- Report: `agents_out/r3_53_touch_driver_port.md` (this file).
- Patch: `agents_out/_r3_53/r3_53_touch_driver_port.patch` (sha256 `40692923…`).
- Evidence: `agents_out/_r3_53/verify_evidence_final.txt`, `jing_sources_sha256.txt`,
  `build1_full.log`, `build2_incremental.log`, `olddefconfig.log`, scripts
  `apply_port.py`, `apply_port_fix1.py`.
- WSL: `/root/r3_53/src` (patched tree, git status = 20 changed files, no commits),
  `/root/r3_53/out` (build outputs; `vmlinux` deleted after checks), `/root/r3_53/logs/`,
  `/root/r3_53/jing_src/` (14 + 1 Jing files at the pinned commit),
  `/root/r3_53/oppo_td4320/` (rejected comparator), `/root/r3_53/env_clang12_android.sh`,
  `/root/r3_53/r3_53_touch_driver_port.patch`.
- Read-only references: `/root/k35/src` (untouched), `agents_out/r3_08_touch.md`,
  `r3_35_kernel_build_smoke.md`, `r3_37_juniper_defconfig_build.md`,
  `agents_out/_r3_drvmatrix/vmlinux_a5.{nm,strings.txt}`,
  `root/firmware/vmlinux_a5.elf`.
