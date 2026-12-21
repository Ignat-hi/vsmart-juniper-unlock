# R3-37 — Empirical juniper-config kernel build trial on ginkgo-q-oss 4.14.117

**Verdict: stock juniper `.config` does NOT build unmodified, but it is one config line away from a full clean build.**
`olddefconfig` succeeds (exit 0) and silently drops **31** stock symbols (all Vsmart/Longcheer/Wingtech additions with **no Kconfig and no source** in ginkgo-q-oss) while adding **17** Xiaomi-Kconfig defaults; it changes **0** values of surviving stock symbols. The subsequent `make -j20 all` compiles everything and fails at the **vmlinux link** (137 s) with exactly **one** undefined reference: `sgm_brightness_set` (called unconditionally by ginkgo's `drivers/gpu/drm/msm/dsi-staging/dsi_panel.c:773`, defined only in `drivers/leds/ktd3136_bl.c`, which is gated by the Xiaomi-added `CONFIG_BACKLIGHT_KTD3136`, default n, unknown to the stock config). Adding **`CONFIG_BACKLIGHT_KTD3136=y`** (the sole delta) + `olddefconfig` makes `make -j20 all` exit **0** in 61 s more (198 s total from a clean `O=`); complete `Image.gz` 11,020,897 B / `Image` 30,843,392 B / `vmlinux` / 10 `.ko` / 14 `.dtb` are produced, with `Linux version 4.14.117-perf+` and trinket dtbs byte-identical to the R3-35 ginkgo build.

Host-only, no adb/phone, no tracked repo edits, no commits. Source `/root/k35/src` (HEAD `82e7d59525bd160170d671ea76c5f8721208d857`) used strictly read-only (`git status --short` = 0 lines, untouched); build in `/root/k37/out`; all WSL work under `/root/k37`.

---

## 1. Environment (identical to R3-35)

`/root/k37/env_clang12_android.sh`:

```bash
export PATH=/root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b/bin:/root/twrp/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9/bin:$PATH
export ARCH=arm64 SUBARCH=arm64
export CC=clang
export CLANG_TRIPLE=aarch64-linux-gnu-
export CROSS_COMPILE=aarch64-linux-android-
export HOSTCFLAGS="-Wall -Wmissing-prototypes -Wstrict-prototypes -O2 -fomit-frame-pointer -std=gnu89 -fcommon"
```

- clang: Android clang 12.0.5 (r416183b); binutils/GCC 4.9 `aarch64-linux-android-`; host gcc 16.2.0 (needs `-fcommon` in `HOSTCFLAGS` for the in-tree dtc `yylloc`, as in R3-35); make 4.4.1; 20 cores.
- Input config: `agents_out/_r3_phone/juniper_config.txt` (5868 lines, sha256 `9b724c2e5c9d54d66d2a3e7dee4dd8acaf92818b0815eeaca69c9168eafdcbc8`, banner `# Linux/arm64 4.14.117 Kernel Configuration`). The file has **CRLF** line endings (transport artifact). Control run: `olddefconfig` on the raw CRLF copy vs an LF-normalized copy gives **byte-identical** `.config` (`diff` = 0 lines) — CRLF is inert (kconfig strips `\r`), so `juniper_config.lf` was used for the diff artifact.
- `CONFIG_LOCALVERSION="-perf"` (as in `ginkgo_defconfig`); the `+` in the phone's `4.14.117-perf+` comes from `scripts/setlocalversion` on the non-git/patched build.

## 2. Config resolution: `listnewconfig` → `olddefconfig`

Commands (from `/root/k35/src`, `O=/root/k37/out`, `ARCH=arm64`; NOT `vendor/ginkgo_defconfig`, the `.config` was seeded from the stock juniper file):

```bash
cp /root/k37/juniper_config.orig /root/k37/out/.config
make O=/root/k37/out ARCH=arm64 listnewconfig     # exit 0
make O=/root/k37/out ARCH=arm64 olddefconfig      # exit 0, no diagnostics
```

### 2.1 `listnewconfig` (before olddefconfig) — ginkgo-Kconfig symbols the stock config never saw

17 unique symbols (log: `_r3_jbuild/listnewconfig_crlf.log`, 34 lines incl. host-gcc `-Wdangling-pointer` warnings from building `scripts/kconfig`):

`ANT_CHECK, BACKLIGHT_KTD3136, BOOT_INFO, DISABLE_DOWNLOAD, FINGERPRINT_FPC1020, FINGERPRINT_GF3208, FM_INSIDE_LAN, KERNEL_CUSTOM_FACTORY, PSTORE_LAST_KMSG, SIMTRAY_STATUS, THERMAL_SWITCH, TOUCHSCREEN_FTS_C3J, TOUCHSCREEN_NT36xxx_HOSTDL_SPI_C3J, TOUCHSCREEN_NT36xxx_HOSTDL_SPI_C3X, TOUCHSCREEN_SYNAPTICS_TCM_TOUCH, TOUCHSCREEN_XIAOMI_C3J, TOUCHSCREEN_XIAOMI_C3X`

After `olddefconfig` these resolve to: `BOOT_INFO=y`, `PSTORE_LAST_KMSG=y`, **all others n** (incl. `BACKLIGHT_KTD3136=n` — the one that breaks the link, see §3).

### 2.2 `olddefconfig` result

- Input 4788 config symbols (1748 `CONFIG_*=…` + 3040 `# … is not set`); output 5854 lines / 4774 symbols; **0 value changes** to any surviving stock symbol.
- **31 stock symbols silently dropped** (absent from output) — every one confirmed to have **no Kconfig definition anywhere** in the ginkgo tree (`grep -rE '^[ \t]*(menu)?config <SYM>[ \t]*$' --include=Kconfig*` → `NONE` for all 31).
- **17 defaults added** from ginkgo's Kconfig (the listnewconfig set above).
- Raw unified diff stock(LF) → final config: **185 lines, 35 `-` / 21 `+`** → `agents_out/r3_37_juniper_olddefconfig.diff` (this diff is against the working build config, i.e. includes the one manual `+CONFIG_BACKLIGHT_KTD3136=y`; the pure olddefconfig output is the same minus that line, saved as `_r3_jbuild/olddefconfig_v1.config`).

### 2.3 The 31 dropped stock symbols (juniper-only, no Kconfig/source in ginkgo — port candidates)

| group | symbol | stock value |
|---|---|---|
| Vsmart/Longcheer/ODM framework | `SYSFS_VSM_CLASS` | y |
| | `VSM_OEMINFO` | y |
| | `OEM_NEW_STANDARD` | y |
| | `PRESS_KEY_TRIGGER_PANIC` | y |
| | `WT_SYSTEM` | n |
| | `WT_BOOTLOADER_LOG` | n |
| | `WT_BOOT_REASON` | n |
| | `DISABLE_TEMP_PROTECT` | n |
| | `CNSS_TIMESYNC` | n |
| NFC (Samsung SEC NFC) | `SEC_NFC` | y |
| | `SEC_NFC_PRODUCT_N5` | y |
| | `SEC_NFC_IF_I2C` | y |
| | `SEC_NFC_GPIO_CLK` | y |
| | `SEC_NFC_LDO_EN` | y |
| | `SEC_NFC_PRODUCT_N3`, `SEC_NFC_IF_UART`, `SEC_NFC_IF_I2C_GPIO`, `SEC_NFC_DEDICATED_CLK`, `SEC_NFC_PMIC_LDO` | n |
| Fingerprint | `FINGERPRINT` | y |
| | `CHIPONE_FINGERPRINT` | y |
| Touch (Vsmart "TID" / Novatek hostdl) | `TOUCHSCREEN_TID_SUPPORT` | y |
| | `TOUCHSCREEN_TID_PROC_SUPPORT` | y |
| | `TOUCHSCREEN_TID_OPENSHORT_TEST` | y |
| | `TOUCHSCREEN_TID_LOCKDOWNINFO_SUPPORT` | y |
| | `TOUCHSCREEN_TID_GESTURE_SUPPORT` | y |
| | `TOUCHSCREEN_TID_OPENSHORT_TEST_STORE_RESULT` | n |
| | `TOUCHSCREEN_NT36672_HOSTDL_SPI` | y |
| | `INPUT_ABOV` | n |
| Misc | `PWM_QCOM` | n |
| | `SENSORS` | n |

Source-presence check in `/root/k35/src` (all `NONE` for the driver code): `vsm_oeminfo`, `SYSFS_VSM_CLASS`, `OEM_NEW_STANDARD`, `bootloader_log`, `wt_system`, `sec_nfc`, `TID_SUPPORT`, `press_key_trigger`, `cnss_timesync`, `disable_temp_protect`, `pwm_qcom`, `abov_ts`; `boot_reason` hits only rtlwifi/staging headers + `Documentation/sysctl/kernel.txt`; `abov` only substrings in `mm/`; `chipone` only a DT binding doc (`chipone_icn8318.txt`) and `drivers/input/touchscreen/chipone_icn8318.c` (unrelated capacitive touchscreen, I2C, mainline); `nt36672` only hits ginkgo's own Novatek `nt36xxx_spi_c3j` driver and a DSI panel dtsi (`dsi-panel-nt36672-truly-fhd-video.dtsi`) — not the `HOSTDL_SPI` driver. ginkgo has no `drivers/nfc/sec_nfc`, no `drivers/sensors` other than `sensors_ssc.c` (`CONFIG_SENSORS_SSC=y`, kept and present in stock too), no `drivers/pwm/*qcom*`.

## 3. Build trials

Build command (both attempts):

```bash
source /root/k37/env_clang12_android.sh
cd /root/k35/src
make -j20 O=/root/k37/out ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- \
     CROSS_COMPILE=aarch64-linux-android- HOSTCFLAGS="$HOSTCFLAGS" all
```

| # | config | start → end (UTC) | wall | exit | outcome |
|---|---|---|---|---|---|
| 1 | stock + `olddefconfig` (v1) | 01:37:41 → 01:39:58 | 137 s | 2 | **FAIL at vmlinux link** — 1 undefined reference |
| 2 | v1 + `CONFIG_BACKLIGHT_KTD3136=y` (+`olddefconfig`) | 01:44:21 → 01:45:22 | 61 s (incremental) | 0 | **SUCCESS** — full `all` |

Exact failure in attempt 1 (`_r3_jbuild/build1.log` lines 416-420; the rest of the tree compiled clean: 41 clang/OpenSSL warnings, no `error:` lines):

```
WARNING: EXPORT symbol "gsi_write_channel_scratch" [vmlinux] version generation failed, symbol will not be versioned.
drivers/gpu/drm/msm/dsi-staging/dsi_panel.o: In function `dsi_panel_update_backlight_externel':
/root/k35/src/drivers/gpu/drm/msm/dsi-staging/dsi_panel.c:773: undefined reference to `sgm_brightness_set'
make[1]: *** [/root/k35/src/Makefile:1105: vmlinux] Error 1
make: *** [Makefile:146: sub-make] Error 2
```

Root cause (config mismatch in ginkgo's own code, not missing source):

- `drivers/gpu/drm/msm/dsi-staging/dsi_panel.c:757` declares `extern int sgm_brightness_set(uint16_t brightness);` and `dsi_panel_update_backlight_externel()` (line 758) calls it at line 773, unconditionally called from `dsi_panel_set_backlight()` (line 802) — no `#ifdef` guard.
- The symbol is defined + `EXPORT_SYMBOL_GPL` in `drivers/leds/ktd3136_bl.c:285/294`, built only via `drivers/leds/Makefile:20` `obj-$(CONFIG_BACKLIGHT_KTD3136) += ktd3136_bl.o`.
- `drivers/leds/Kconfig:107`: `config BACKLIGHT_KTD3136 / tristate "Backlight driver for TI LM3697" / depends on BACKLIGHT_CLASS_DEVICE && I2C` — default n, a Xiaomi-added symbol (`ginkgo_defconfig` sets it `=y`, which is why R3-35's ginkgo build linked).
- Stock juniper config predates the symbol (its backlight stack is `BACKLIGHT_QCOM_SPMI_WLED=y` + Vsmart's own panel driver) → `olddefconfig` → n → missing symbol at link.

Minimal fix applied (no source edits, exactly **1 line** diff, verified via `diff olddefconfig_v1.config out/.config`):

```bash
./scripts/config --file /root/k37/out/.config -e BACKLIGHT_KTD3136
make O=/root/k37/out ARCH=arm64 olddefconfig   # -> CONFIG_BACKLIGHT_KTD3136=y
```

Build 2 log (`_r3_jbuild/build2.log`): `RC=0 ELAPSED=61s`; only benign warnings (host kconfig `-Wdangling-pointer`, `gsi_write_channel_scratch` genksyms). Total from a clean `O=` tree = 137 s + 61 s = **198 s** (vs 153 s for clean `ginkgo_defconfig` in R3-35).

Profile caveat: KTD3136 is Xiaomi's (Redmi Note 8) backlight IC driver. Enabling it is the minimal *build-compat* fix (link-only; the driver probes only on a matching DT node). On real juniper hardware the panel/backlight is Vsmart's; the DT/backlight path needs deciding later (either add the juniper backlight node/driver or stub `sgm_brightness_set`).

## 4. Artifacts of the successful build (`/root/k37/out`, attempt 2)

| artifact | bytes | sha256 |
|---|---|---|
| `arch/arm64/boot/Image.gz` | 11,020,897 | `a06c4fff4c199c3b245fab783aedb9a9af1b427a10e10c92df3a47e6fa4ddc86` |
| `arch/arm64/boot/Image` | 30,843,392 | `758f3780cd38cfab93af37fb8c9a68651aa14fa62194491cc847543f3a2bfceb` |
| `vmlinux` | 269,815,176 | `8ceb1f07cae6e3a8a91876e7914c762e848d7eddd893f2f183ed5e74df4dfe99` |
| `System.map` | 4,766,639 | — |

- `gzip -t` OK; `zcat Image.gz | sha256sum` == `Image` sha256; `file Image`: *Linux kernel ARM64 boot executable Image, little-endian, 4K pages*; `vmlinux`: ELF 64-bit LSB pie, ARM aarch64, debug_info, not stripped.
- Banner: `Linux version 4.14.117-perf+ (root@DESKTOP-3S2KROU) (Android (7284624, based on r416183b) clang version 12.0.5 …) #2 SMP PREEMPT Mon Dec 21 06:44:58 +05 2026` → matches the phone's `4.14.117-perf+`.
- **10 modules** (`.ko`): `rdbg, mpq-adapter, mpq-dmx-hw-plugin, msm-geni-ir, mmc_test, wil6210, msm_11ad_proxy, lcd, efivarfs, br_netfilter`. (ginkgo build had 15: the 6 debug test modules `lkdtm/locktorture/rcutorture/torture/atomic64_test/test_user_copy` are =m in ginkgo, n in stock; `efivarfs` is =m in stock, =y in ginkgo.)
- **14 dtbs**, 7 trinket — identical sha256 to R3-35: `trinket-dp-idp 06de467b…`, `trinket-external-codec-idp b06e6a81…`, `trinket-idp 5ff9b4ca…`, `trinket-qrd 427fc56b…`, `trinket-rumi b5eb3bd4…`, `trinket-usbc-external-codec-idp f65a02f9…`, `trinket-usbc-idp 3af8e930…`.
- Size delta vs ginkgo build: Image.gz 12,249,237 → 11,020,897 B (**−10.0 %**) — stock is the perf-flavoured config (debug/fault-injection off).

## 5. Resolved juniper config vs ginkgo build `.config` (symbol level)

Final working config: 4774 symbols; `/root/k35/out/.config` (ginkgo): 4852; common 4756; **only-resolved 18**, **only-ginkgo 96**, **changed 103** (detail in `_r3_jbuild/vs_ginkgo_v2.json`; the stock→olddefconfig side is above). See R3-19 for the full diff analysis; summary only here:

- **Only-resolved (18)**: `EXT4_FS_ENCRYPTION=y, EXT4_FS_ICE_ENCRYPTION=y, VIDEOMODE_HELPERS=y`, the 13 `TOUCHSCREEN_SYNAPTICS_TCM_*` sub-options (visible only because the parent is y; `I2C/REFLASH/TOUCH` are n), `NFC_DIGITAL/HCI/NCI/PN533_I2C/PN533_USB` (all n).
- **Changed (103)**: overwhelmingly ginkgo's debug-flavoured defaults vs stock perf config (ginkgo = y/m, stock = n: `DEBUG_KMEMLEAK, DEBUG_OBJECTS, DEBUG_SPINLOCK, DEBUG_PREEMPT, DEBUG_PAGEALLOC, DEBUG_LIST, DEBUG_ATOMIC_SLEEP, FTRACE/FUNCTION_TRACER, LOCKUP_DETECTOR, SOFTLOCKUP_DETECTOR, DETECT_HUNG_TASK, PAGE_POISONING, SLUB_DEBUG_ON, LKDTM/TORTURE/TEST_USER_COPY, FAULT_INJECTION, EDAC, CORESIGHT, DYNAMIC_DEBUG, RELAY, MSM_GLADIATOR_*, PANIC_ON_*, …`). Non-debug deltas: `CC_OPTIMIZE_FOR_SIZE` (ginkgo y / stock n, stock `FOR_PERFORMANCE=y`), `LOG_BUF_SHIFT` 21→17, `NFC` (ginkgo n / stock y), `EXT4_ENCRYPTION` (n/y), `TOUCHSCREEN_SYNAPTICS_TCM` (n/y), `SUSPEND_SKIP_SYNC` (n/y), `DEBUG_ALIGN_RODATA` (n/y), `EFIVAR_FS` (y/m), `FB_ARMCLCD + FB_CFB_* + FB_MODE_HELPERS` (n/y), `PAGE_POISONING`, `HARDENED_USERCOPY_PAGESPAN`, `SCHED_STACK_END_CHECK`, `BUG_ON_DATA_CORRUPTION`, `WQ_WATCHDOG`, `PANIC_ON_*`, plus the 17 Xiaomi-new symbols (§2.1).
- **Only-ginkgo (96)**: debug/test knobs (`DEBUG_OBJECTS_*`, `JOYSTICK_*` all n, `XZ_DEC_X86/ARM/POWERPC/SPARC/IA64`, `EDAC_*`, `FAIL_*`, `FAULT_INJECTION_*`, `FUNCTION_GRAPH_TRACER`, `BOOTPARAM_*`, `DEBUG_SPINLOCK_*`, `SERIAL_EARLYCON`, …).

### Notable non-issue discovered: Synaptics TCM is NOT missing

`CONFIG_TOUCHSCREEN_SYNAPTICS_TCM=y` (stock) **exists in ginkgo** — `drivers/input/touchscreen/synaptics_tcm/` (13 files: `synaptics_tcm_core.c/spi.c/i2c.c/device.c/testing.c/reflash.c/recovery.c/zeroflash.c/diagnostics.c/...`, same sub-option names as stock). It survived `olddefconfig` and **is compiled into the Image** (System.map has `syna_tcm_spi_probe`, `syna_tcm_bus_init`, `syna_tcm_spi_read`, …; strings `synaptics_tcm_spi`). So R3-35's remark that ginkgo "lacks synaptics TCM SPI touch" is wrong for the TCM driver itself. One difference to assess: ginkgo adds `TOUCHSCREEN_SYNAPTICS_TCM_TOUCH` (new symbol, default n → off after olddefconfig; stock config has no such option — Vsmart's driver presumably folded touch reporting into core or named it differently). What is genuinely absent are the Vsmart `TOUCHSCREEN_TID_*` options and `TOUCHSCREEN_NT36672_HOSTDL_SPI` (table §2.3).

## 6. "What is missing" — port candidates (juniper-only options, no source in ginkgo)

From §2.3, in priority order for a juniper port:

1. **Vsmart/NFC stack** — `SEC_NFC` + sub-options (Samsung NFC I2C driver; stock `NFC=y`, `SEC_NFC_PRODUCT_N5`, `SEC_NFC_IF_I2C`, `SEC_NFC_GPIO_CLK`, `SEC_NFC_LDO_EN` = y). No `sec_nfc` source in ginkgo (ginkgo's `drivers/nfc` only has nq-nci / nxp / pn5xx / st / microread / etc.).
2. **Fingerprint** — `FINGERPRINT`, `CHIPONE_FINGERPRINT` (ginkgo has only `FINGERPRINT_FPC1020`, `FINGERPRINT_GF3208`). No chipone fingerprint source.
3. **Touch** — `TOUCHSCREEN_TID_SUPPORT` + `_PROC/_OPENSHORT_TEST/_LOCKDOWNINFO/_GESTURE` and `TOUCHSCREEN_NT36672_HOSTDL_SPI`; `INPUT_ABOV` (n). (Synaptics TCM itself is present, §5.)
4. **Vsmart/Longcheer/ODM extras** — `SYSFS_VSM_CLASS`, `VSM_OEMINFO`, `OEM_NEW_STANDARD`, `PRESS_KEY_TRIGGER_PANIC` (all y), `WT_SYSTEM`, `WT_BOOTLOADER_LOG`, `WT_BOOT_REASON`, `DISABLE_TEMP_PROTECT`, `CNSS_TIMESYNC` (all n).
5. **Misc** — `PWM_QCOM` (n), `SENSORS` (n).

All 31 are absent from ginkgo Kconfig, so `olddefconfig` drops them silently (no warning at all) — a defconfig brings them back only once the corresponding Kconfig entries/sources are ported.

## 7. Reproduction

```bash
# WSL Debian root
mkdir -p /root/k37/out
cp /root/k37/juniper_config.orig /root/k37/out/.config          # stock juniper_config.txt
source /root/k37/env_clang12_android.sh
cd /root/k35/src                                                # 82e7d595..., read-only
make O=/root/k37/out ARCH=arm64 listnewconfig                   # optional: 17 ginkgo-new symbols
make O=/root/k37/out ARCH=arm64 olddefconfig                    # drops 31, adds 17 defaults
./scripts/config --file /root/k37/out/.config -e BACKLIGHT_KTD3136
make O=/root/k37/out ARCH=arm64 olddefconfig                    # the 1-line fix
make -j20 O=/root/k37/out ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- \
     CROSS_COMPILE=aarch64-linux-android- HOSTCFLAGS="$HOSTCFLAGS" all   # RC=0, ~198 s clean
```

## 8. Files

- `agents_out/r3_37_juniper_defconfig_build.md` — this report.
- `agents_out/r3_37_juniper_olddefconfig.diff` — unified diff stock juniper `.config` (CRLF→LF) vs working build `.config` (includes the single `+CONFIG_BACKLIGHT_KTD3136=y` line; 185 lines).
- `agents_out/r3_37_juniper_defconfig_draft.txt` — the working 5854-line config that built RC=0 (sha256 `de316be01fc60c277b03cbc637b9c08df636557f2b361193ba834cd3579b8f48`).
- `agents_out/_r3_jbuild/` — `build1.log` (fail), `build2.log` (RC=0), `listnewconfig_crlf.log`, `olddefconfig_crlf.log`, `olddefconfig_v2.log`, `olddefconfig_v1.config` (pure olddefconfig output before the KTD3136 fix), `analysis.json` (dropped/added/changed stock→olddefconfig), `vs_ginkgo.json` / `vs_ginkgo_v2.json`, `juniper_config.lf`, `env_clang12_android.sh`.
- WSL: `/root/k37/` (same files + `out/` build tree 2.3 GB, `logs/`, `out_lf/` CRLF control, `analyze.py`, `diff_vs_ginkgo.py`). `/root/k35/src` untouched (0 changes), `/root/k35/out` untouched.
