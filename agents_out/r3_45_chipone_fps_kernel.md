# R3-45 — ChipOne fingerprint (fpsensor / icnf7332/7333, SPI) kernel port + compile test on ginkgo-q-oss 4.14.117

**Verdict: driver found, ported and verified by build.**
Upstream `chipone_fps_mmi` (Motorola SM6150 4.14.190, import commit `86e68fa84b8b4410a991e96c50420ffe5252a1fc`) is now in the kernel copy at
`/root/r3_45/src/drivers/input/fingerprint/chipone_fps_mmi/` behind `CONFIG_CHIPONE_FINGERPRINT` (+ `CONFIG_FINGERPRINT`), with the juniper-specific
fixes from R3-12 (charger-mode guard reconstructed from the stock binary, `vccfp` regulator claim for PM8008 LDO7, `FPSENSOR_USE_QCOM_POWER_GPIO 0`,
no `fp-gpio-power`). The driver object builds clean (`OBJ_BUILD_RC=0`, 23 s, 0 warnings from the driver) and the full arm64 kernel links
(`FULL_BUILD_RC=0`, 124 s) producing `Image.gz` 11,022,850 B / `Image` 30,843,392 B / 10 `.ko` / 14 dtbs with the stock juniper config (R3-37 resolved
config + exactly two lines: `CONFIG_FINGERPRINT=y`, `CONFIG_CHIPONE_FINGERPRINT=y`). `fpsensor_*` symbols and strings are present in the linked image.
Nothing was tested on the phone; there is no device evidence yet.

Host-only + WSL root work; no adb, no commits, no writes outside `/root/r3_45` and `agents_out/_r3_45/` + this file.
`/root/k35/src` untouched (`git status --short` empty), `/root/k37/out/.config` untouched (sha256 `de316be0…`).

---

## 1. Upstream source (task item 1)

| item | value |
|---|---|
| repo | `https://github.com/LineageOS/android_kernel_motorola_sm6150` |
| mirror (same blobs) | `https://github.com/sm6150-motorola/android_kernel_motorola_sm6150` |
| branch | `lineage-20` (default branch; **not** `master` — R3-12 said master) — head `112b525abbc08298256abedbf984e0e8c20d0338`; mirror head `6614ece8e4824e8afd19d1365210f787833600d4` |
| kernel | Linux 4.14.190 (`Makefile` VERSION 4 PATCHLEVEL 14 SUBLEVEL 190) |
| import commit | `86e68fa84b8b4410a991e96c50420ffe5252a1fc` — "drivers: input: Import chipone fps driver for haniop", Erfan Abdi, 2021-07-31, imported from `MotorolaMobilityLLC/motorola-kernel-modules` tag `MMI-RRI31.Q1-42-24-4` |
| path | `drivers/input/fingerprint/chipone_fps_mmi/` |

Fetched with `gh api repos/LineageOS/android_kernel_motorola_sm6150/contents/<path>?ref=86e68fa84b8b4410a991e96c50420ffe5252a1fc` (base64 body decoded),
plus the fingerprint `Kconfig` / `Makefile` at the same commit for reference. Every downloaded file's `git hash-object` equals the commit's git blob SHA:

| file | git blob SHA (= local `git hash-object`) | sha256 |
|---|---|---|
| `Kconfig` | `eec375211b3a9f04b1aaaec7e04f623d5e2ee3dd` | `948b853b44a394eff4c8cc60cab41d202625ce38e55e85c0e3484430c170318c` |
| `Makefile` | `ef7eec15d243881b2cb9f86ac98213f5d4fbca85` | `82e1d9a98d5dfe68c1b5baa29f805a15b8042008ac852c9492fc73916c38014c` |
| `fpsensor_spi_tee.c` | `73d7a5ff6fd839237280d38151f6624424862d35` | `8b3f19655909b93bfdf5978399c0ccae699ed6d32e6fcd74b10eda0cdb221fd4` |
| `fpsensor_spi_tee.h` | `d221490073e2181ca52b6fee84eba458512dc4e5` | `f02e3ef62754fb01f63bec6860d8aa722c3a68c11cb85438593dd942ff443b42` |
| `fpsensor_wakelock.h` | `f588b585e9f65e1d87e441d33bdfe35e731872f4` | `216fed94a5763656b7889cc7f28f24505e17384f0b482744860a14e30ac74d75` |

The files are identical to R3-12's `_r3_fp/src/mot6150_*` copies (same blobs). Saved under `agents_out/_r3_45/upstream/chipone_fps_mmi/`,
provenance in `agents_out/_r3_45/upstream/SOURCE.txt`, checksums in `agents_out/_r3_45/logs/sha256.txt`.

Upstream driver shape (unchanged except where noted below): platform driver, `of_match_table = { .compatible = "qcom,fingerprint-gpio" }`,
char device `/dev/fpsensor`, FPSENSOR_IOC_MAGIC `0xf0` ioctl ABI, `fpsensor_ttw_wl` wakeup source (`FPSENSOR_WAKEUP_SOURCE` = `wakeup_source_add/remove`,
Motorola `fpsensor_wakelock.h` is the 4.14.117 `wakeup_source_prepare`+`add`/`remove`+`drop` sequence), wakeup source on interrupt (`pm_wakeup_ws_event`),
`FPSENSOR_USE_QCOM_POWER_GPIO 0`, `FP_NOTIFY 1`, `FP_NOTIFY_TYPE FPSENSOR_FB_DRM` (`msm_drm_register_client`), version string
`fpsensor_spi_tee_qcomm_v1.23.1`, driver-log prefix `[fpCoreDriver][SN=%d] `.

## 2. Kernel base and environment

- Base: `/root/k35/src` = ginkgo-q-oss 4.14.117, HEAD `82e7d59525bd160170d671ea76c5f8721208d857`; copied read-only → `/root/r3_45/src` (`cp -a`), build `O=/root/r3_45/out`.
- Toolchain env `/root/r3_45/env_clang12_android.sh` (identical to R3-37):

```bash
export PATH=/root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b/bin:/root/twrp/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9/bin:$PATH
export ARCH=arm64 SUBARCH=arm64
export CC=clang
export CLANG_TRIPLE=aarch64-linux-gnu-
export CROSS_COMPILE=aarch64-linux-android-
export HOSTCFLAGS="-Wall -Wmissing-prototypes -Wstrict-prototypes -O2 -fomit-frame-pointer -std=gnu89 -fcommon"
```

- clang 12.0.5 (Android r416183b), aarch64-linux-android-4.9 binutils, host gcc 16 with `-fcommon`.
- Config seed `/root/r3_45/juniper_defconfig.draft` = R3-37's working draft `/root/k37/out/.config` (5854 lines, sha256 `de316be01fc60c277b03cbc637b9c08df636557f2b361193ba834cd3579b8f48`; stock juniper config + `CONFIG_BACKLIGHT_KTD3136=y`).

## 3. Port (task item 2)

All paths below are relative to `drivers/input/fingerprint/` in `/root/r3_45/src`. Full diff vs the ginkgo base: `agents_out/_r3_45/logs/chipone_fps_kernel.patch`
(1065 lines, new files mode 100644, `git apply --check` passes on pristine `/root/k35/src`). Upstream→ported diff: `agents_out/_r3_45/logs/driver_adaptations.patch`
(68 changed lines in `.c`/`.h`, plus Kconfig/Makefile renames).

### 3.1 Kconfig / Makefile

- `Kconfig` (ginkgo base had only `menu "Fingerprint Drivers"` + `FINGERPRINT_FPC1020` + `FINGERPRINT_GF3208`, no `INPUT_FINGERPRINT` symbol):
  added `config FINGERPRINT` (bool, default n) and `source "drivers/input/fingerprint/chipone_fps_mmi/Kconfig"` inside the menu; trailing whitespace of one help line dropped.
- `Makefile`: `+obj-$(CONFIG_CHIPONE_FINGERPRINT) += chipone_fps_mmi/`.
- `chipone_fps_mmi/Kconfig` (new): `config CHIPONE_FINGERPRINT`, `tristate "Fingerprint chip ChipOne TEE driver"`, `depends on FINGERPRINT`, default n
  (upstream names were `FINGERPRINT_CHIPONE_FPS_MMI` / `depends on INPUT_FINGERPRINT`; renamed to the stock juniper config's symbol names so the stock
  `CONFIG_CHIPONE_FINGERPRINT=y` survives `olddefconfig` — stock also has `CONFIG_FINGERPRINT=y`, so both symbols exist and the diff is exactly 2 lines).
- `chipone_fps_mmi/Makefile` (new): `obj-$(CONFIG_CHIPONE_FINGERPRINT) += fpsensor_spi_tee.o`.
- `chipone_fps_mmi/fpsensor_wakelock.h`: unchanged (upstream).

### 3.2 Driver changes (`fpsensor_spi_tee.c`, `fpsensor_spi_tee.h`)

Only what the juniper stock binary/DTS require plus one error-path fix; everything else is byte-identical to upstream:

1. **Charger-mode guard (reconstructed from stock juniper `vmlinux.elf`).** Stock `fpsensor_probe` (`0xffffff8008a1b350`) first does
   `strstr(saved_command_line, "androidboot.mode=")` → `strncpy(mode, ptr+17, 7)` → compare `"charger"`, logs `"%s: Off charger mode!\n"` (inlined
   `fp_get_boot_mode`) then `"%s: off charge mode,do not load fp probe\n"` and returns `-1`, before `kzalloc`. The LineageOS 4.14.190 source lacks this.
   Added `fp_get_boot_mode()` and the probe prologue with the same strings; `saved_command_line` is not exported to modules, so `#ifdef MODULE` → `return 0`
   (juniper builds `=y`, like stock).
2. **`vccfp` supply (PM8008 LDO7).** `vccfp-supply` is the only consumer of `pm8008_l7` (`qcom,pm8008-l7@4400`, 3.0 V, no always-on/boot-on) in the stock
   DTBO. On this base `regulator_init_complete()` sets `has_full_constraints` on DT boots and `regulator_late_cleanup()` (late_initcall_sync) disables enabled
   unclaimed regulators that support `REGULATOR_CHANGE_STATUS` (ginkgo's `qcom_pm8008-regulator.c` does), so the driver claims the rail:
   `devm_regulator_get_optional(&pdev->dev, "vccfp")` after the driver-data init; `-EPROBE_DEFER` → `goto release_drv_data` (probe returns `-EPROBE_DEFER`,
   retried once PM8008 is up); any other error (incl. `-ENODEV` when the property is absent) is logged and non-fatal; success → `regulator_enable()` (failure
   logged, non-fatal). `fpsensor_remove()` → `regulator_disable()` before `kfree`. Added `struct regulator *vcc;` to `fpsensor_data_t`
   (header now includes `<linux/regulator/consumer.h>`; `.c` also includes `<linux/init.h>`, `<linux/string.h>`, `<linux/regulator/consumer.h>`).
3. **Error-path fix:** `release_drv_data:` sets `g_fpsensor = NULL;` before `kfree(fpsensor_dev)` (required for the `-EPROBE_DEFER` retry; upstream left a
   dangling `g_fpsensor`).

Deliberately **not** changed from upstream:
- `FPSENSOR_USE_QCOM_POWER_GPIO 0` — `fp-gpio-power` is compiled out (verified: string absent from vmlinux); `fp-gpio-int` (GPIO92) and `fp-gpio-reset` (GPIO93) are the two named GPIOs requested by `fpsensor_dev_setup()`; no Fairphone `fp-gpio-power` variant.
- `FP_NOTIFY_TYPE FPSENSOR_FB_DRM` (`msm_drm_register_client` / `msm_drm_unregister_client`, `MSM_DRM_EARLY_EVENT_BLANK`, `MSM_DRM_BLANK_UNBLANK/POWERDOWN`,
  `include/linux/msm_drm_notify.h`; implemented/exported in ginkgo `drivers/gpu/drm/msm/msm_atomic.c`). Note: stock juniper **binary** used `fb_register_client`
  (FB_OLD). Ginkgo's DRM driver emits only the MSM DRM notifier chain and ginkgo's own `fpc1020_tee` / `synaptics_tcm` / `gf_spi` use
  `msm_drm_register_client`, so the Motorola default FB_DRM is the correct adaptation for this base. If on-device blank/unblank events never arrive, the
  switch is one line (`FP_NOTIFY_TYPE` → `FPSENSOR_FB_OLD`), but that path is not expected to work with ginkgo DRM.
- `FPSENSOR_WAKEUP_TYPE FPSENSOR_WAKEUP_SOURCE`, `FP_NOTIFY 1`, version string, ioctl ABI, debug level `INFO_LOG`, `#ifdef CONFIG_COMPAT` compat ioctl.

### 3.3 Device tree

No DTS/DTBO edits were needed: the juniper DTBO node `fpsensor_fp` (from R3-12) already carries `compatible = "qcom,fingerprint-gpio"`,
`fp-gpio-int` (92), `fp-gpio-reset` (93) and `vccfp-supply` (→ `pm8008_l7`), which is exactly what the driver's `of_match_table` /
`fpsensor_request_named_gpio()` / `devm_regulator_get_optional("vccfp")` consume. No DT binding document was added (compile-irrelevant; not required by the build).

## 4. Build evidence (task item 3)

### 4.1 Config resolution (rc 0)

```bash
cp /root/r3_45/juniper_defconfig.draft /root/r3_45/out/.config
cd /root/r3_45/src && ./scripts/config --file /root/r3_45/out/.config -e FINGERPRINT -e CHIPONE_FINGERPRINT
make -C /root/r3_45/src O=/root/r3_45/out ARCH=arm64 olddefconfig
```

Result (`agents_out/_r3_45/logs/juniper_defconfig.resolved`, sha256 `44bc6506285657e4b3e38ba0dbd4fe701d56eb94d5c97df28e0086c7f9fe7cef`; diff
`agents_out/_r3_45/logs/juniper_defconfig.diff` = exactly two added lines, nothing else changed):

```
 # Fingerprint Drivers
 #
+CONFIG_FINGERPRINT=y
 # CONFIG_FINGERPRINT_FPC1020 is not set
+CONFIG_CHIPONE_FINGERPRINT=y
 # CONFIG_FINGERPRINT_GF3208 is not set
```

### 4.2 Driver object

```bash
. /root/r3_45/env_clang12_android.sh
cd /root/r3_45/src && make -j20 O=/root/r3_45/out ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- \
  CROSS_COMPILE=aarch64-linux-android- HOSTCFLAGS="$HOSTCFLAGS" drivers/input/fingerprint/chipone_fps_mmi/fpsensor_spi_tee.o
```

- `OBJ_BUILD_RC=0`, elapsed 23 s (2026-12-21 04:21:57Z–04:22:20Z), log `agents_out/_r3_45/logs/build_obj.log`.
- `out/drivers/input/fingerprint/chipone_fps_mmi/fpsensor_spi_tee.o` = 363,312 B; **0** warnings/notes mentioning `chipone` or `fpsensor`.
- Undefined symbols in the object (all provided in-tree, proven by the full link below): `saved_command_line` (built-in only), `msm_drm_register_client` /
  `msm_drm_unregister_client`, `devm_regulator_get_optional`, `regulator_enable`, `regulator_disable`, `devm_gpio_request` / `devm_gpio_free`,
  `wakeup_source_add` / `wakeup_source_remove`, `pm_wakeup_ws_event`, `__pm_relax`, `gpio_to_desc`, etc.

### 4.3 Full kernel link + image

```bash
cd /root/r3_45/src && make -j20 O=/root/r3_45/out ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- \
  CROSS_COMPILE=aarch64-linux-android- HOSTCFLAGS="$HOSTCFLAGS" all
```

- `FULL_BUILD_RC=0`, elapsed 124 s (04:22:52Z–04:24:56Z), log `agents_out/_r3_45/logs/build_all.log`.
- 25 `warning:` lines in the log, **none** from `chipone_fps_mmi` / `fpsensor` — all pre-existing classes seen in R3-37/R3-35 (host kconfig/dtC/OpenSSL
  deprecations, `scripts/mod/modpost.c` discarded-qualifiers, `gsi_write_channel_scratch` genksyms failure, clang `-Wmisleading-indentation` in
  `phy-msm-qusb.c` etc.). No `error:` lines, no undefined references.
- Outputs: 10 `.ko`, 14 dtbs (7 trinket), `arch/arm64/boot/Image`, `arch/arm64/boot/Image.gz`, `System.map`.

| artifact | size (B) | sha256 |
|---|---|---|
| `arch/arm64/boot/Image.gz` | 11,022,850 | `e30ef19c9631078878aa3d82cff4f3ea5503dff9672789d962a13925c9979aac` |
| `arch/arm64/boot/Image` | 30,843,392 | `04cd76e1aa086713ec30bd938d5825fe0c64ed6f66878a026dd27e1244cd2c5a` |
| `System.map` | 4,767,511 | `5963afc211981fd950629bd636b2e3104cb5875a197bfa110aa2fcdad0c39a5c` |
| `vmlinux` (hashed, then **deleted** to free disk) | 269,997,320 | `826f2a3844ef8d08757a892bbad4b7dc3d2083ab5fb400b363b3be920a3393ff` |

`gzip -t` OK; `zcat Image.gz | sha256sum` == `Image` sha256. Banner:
`Linux version 4.14.117-perf+ (root@DESKTOP-3S2KROU) (Android (7284624, based on r416183b) clang version 12.0.5 (https://android.googlesource.com/toolchain/llvm-project c935d99d7cf2016289302412d708641d52d2f7ee)) #1 SMP PREEMPT Mon Dec 21 09:24:41 +05 2026`.
Deltas vs R3-37 build (same config + 2 lines): `Image.gz` +1,953 B, `System.map` +872 B, `vmlinux` +182,144 B — consistent with one built-in driver.

### 4.4 Link-content checks

`System.map` (`agents_out/_r3_45/logs/System.map.fpsensor.txt`):
`fpsensor_probe`, `fpsensor_remove`, `fpsensor_suspend`, `fpsensor_resume`, `fpsensor_fb_notifier_callback`, `fpsensor_read`, `fpsensor_write`,
`fpsensor_poll`, `fpsensor_ioctl`, `fpsensor_compat_ioctl`, `fpsensor_open`, `fpsensor_release`, `fpsensor_irq`, `fpsensor_request_named_gpio`,
`fpsensor_init` (`device_initcall`), `fpsensor_exit`, `fpsensor_driver`, `fpsensor_of_match`, `g_cmd_sn`, `g_ttw_wl`, `g_fpsensor`
(`fp_get_boot_mode`, `fpsensor_dev_setup`, `fpsensor_disable_irq`, `fpsensor_hw_reset` are inlined by clang 12; `fpsensor_fops` is `r` rodata in the object;
`D fpsensor` at `0xffffff8009c1c498` is ginkgo's own `init/main.c` `int fpsensor = 1` Xiaomi selector, unrelated).

String counts in the linked image: `qcom,fingerprint-gpio` 1, `fp-gpio-int` 1, `fp-gpio-reset` 1, `fp-gpio-power` **0**, `vccfp` 4,
`androidboot.mode=` 1, `Off charger mode` 1, `off charge mode,do not load fp probe` 1, `fpsensor_spi_tee_qcomm_v1.23.1` 1, `fp_get_boot_mode` 2,
`fpsensor_ttw_wl` 1.

## 5. What remains unresolved / next steps

1. **On-device probe** (not done; host-only task): assemble a boot image from this `Image.gz` + the stock juniper DTBO (the `fpsensor_fp` node lives in the
   DTBO; no ginkgo DTS change) and check `dmesg` for `[fpCoreDriver] fpsensor_probe … finished, driver version: fpsensor_spi_tee_qcomm_v1.23.1`,
   absence of `off charge mode,do not load fp probe`, `/dev/fpsensor` + `/sys/class/fpsensor` existence, successful `fp-gpio-int`/`fp-gpio-reset` requests,
   and no endless `vccfp supply not ready, defer probe` (probe-order dependency on PM8008 `qcom,pm8008-l7@4400` / `qcom-i2c-pmic` on `qupv3_se1_i2c`; the
   `-EPROBE_DEFER` retry path is in place, and `release_drv_data` now clears `g_fpsensor`).
2. **Blank/unblank events**: this port uses `FP_NOTIFY_TYPE FPSENSOR_FB_DRM` (`msm_drm_register_client`), not stock's `fb_register_client`; ginkgo's DRM
   only emits the MSM DRM notifier chain, so this is the expected-working choice, but it is unverified on the device. If screen-off TTW does not work, check
   `fpsensor_fb_notifier_callback` receipt of `MSM_DRM_EARLY_EVENT_BLANK`/`MSM_DRM_BLANK_UNBLANK` before touching the driver.
3. **`vccfp` rail**: the probe now claims and enables PM8008 LDO7 (the stock driver had no regulator code, and this base's `regulator_late_cleanup()`
   would disable the enabled unclaimed rail on DT boot). Verify on device that the rail stays enabled while the driver is bound and that `regulator_disable()` in
   `fpsensor_remove()` is harmless.
4. **Userspace side (per R3-12 §9–§11, not in this task)**: ChipOne TEE HAL / CA (`libfpsensor`/`fpsensor` TEE client), init rc, sepolicy label for the
   `/dev/fpsensor` char node (dynamic major / class `fpsensor`), VINTF + biometric HAL (AIDL on crDroid 16), and the fingerprint TA in the vendor image.
5. **Not compile-tested**: `CONFIG_CHIPONE_FINGERPRINT=m` (the `#ifdef MODULE` branch in `fp_get_boot_mode()`; juniper uses `=y`), and no DT binding doc was added.
6. Kernel source state: `/root/r3_45/src` holds the port as uncommitted changes (Kconfig/Makefile modified, `chipone_fps_mmi/` new, 100644). Apply
   `agents_out/_r3_45/logs/chipone_fps_kernel.patch` onto the kernel tree to reproduce (cleanly applies to `/root/k35/src` HEAD `82e7d595…`).

## 6. Artifacts

Host, `C:\Users\Ignat\Downloads\Experiment\vsmart\agents_out\_r3_45\` (gitignored):
- `upstream/chipone_fps_mmi/{Kconfig,Makefile,fpsensor_spi_tee.c,fpsensor_spi_tee.h,fpsensor_wakelock.h}`, `upstream/fingerprint_Kconfig_upstream`,
  `upstream/fingerprint_Makefile_upstream`, `upstream/SOURCE.txt`
- `ported/chipone_fps_mmi/*`, `ported/fingerprint_Kconfig`, `ported/fingerprint_Makefile` (bit-identical to the in-tree files in `/root/r3_45/src`)
- `logs/chipone_fps_kernel.patch` (full port diff vs ginkgo base), `logs/driver_adaptations.patch` (upstream→ported), `logs/build_obj.log`,
  `logs/build_all.log`, `logs/evidence.txt`, `logs/juniper_defconfig.resolved`, `logs/juniper_defconfig.diff`, `logs/System.map.fpsensor.txt`, `logs/sha256.txt`

WSL, `/root/r3_45/`: `src/` (1.2 GB copy with the port), `out/` (919 MB after trimming `vmlinux` 270 MB + link intermediates `vmlinux.o`/`.tmp_vmlinux1/2`);
`juniper_defconfig.draft`, `.draft.orig`, `.resolved`, `env_clang12_android.sh`, `logs/`.
