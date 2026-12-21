# R3-02 — SM6125 / trinket Linux 4.14 kernel source base for Vsmart Joy 4 (`juniper`)

Date: 2026-12-21 (UTC). Host: Windows 11 + WSL2 Debian. Read-only; no adb, no phone, no commit/push.
Scope per coordinator update: source-base availability + build feasibility + what is missing.
Config diff is R3-19, DTB/DTS diff is R3-20, KernelSU/rsuntk internals are R3-21 — pointers only here.

Scratch evidence (gitignored): `agents_out/_r3_kernel/` —
`ginkgo-perf_defconfig`, `ginkgo_q/trinket-perf_defconfig`, `dtbo_split/ov0.dtb` + `ov0.dump.txt`,
`gto_nt36xxx.c/.h` (Wingtech NT36xxx driver from samsung_gto), `audio_q6_pdr.ko` (stock vendor module sample).

---

## TL;DR

1. **The best exact-version source base is `MiCode/Xiaomi_Kernel_OpenSource`, branch `ginkgo-q-oss`, commit
   `82e7d59525bd170160d671ea76c5f8721208d857` (2021-02-01), Makefile `4.14.117`, based on Qualcomm
   `LA.UM.8.11.r1-02400-NICOBAR.0`** — the same 4.14.117 sublevel and same CAF tag family as juniper's
   stock `4.14.117-perf+` (Dec 2020). It is the only public SM6125 tree at 4.14.117 with the stock
   config's core options (`CONFIG_ARCH_TRINKET`, `CONFIG_PINCTRL_TRINKET`, `synaptics_tcm`, etc.).
2. **Two caveats make a pure `ginkgo-q-oss` build insufficient for juniper:**
   - **juniper-specific drivers are not in it**: Wingtech touch node `compatible = "wt-touch,touchscreen"`
     (both a Novatek NT36672A driver and a patched `synaptics_tcm` bind to it in stock), Wingtech
     `TID` touch-info (`CONFIG_TOUCHSCREEN_TID_*`), `sec-nfc`, `CHIPONE_FINGERPRINT`, `abov,abov_sar`,
     `awinic,aw882xx_smartpa`, `vsm,oem-devinfo`, `wt_share_mem`/`wt_sys`.
   - **`ginkgo-q-oss` has no `techpack/audio` and no in-tree `qcacld-3.0`** (WLAN). On juniper those
     are vendor modules in `/vendor/lib/modules` (37 `.ko`: 33 `audio_*.ko`, `qca_cld3_wlan.ko` 12.9 MB,
     `msm_11ad_proxy.ko`, `mpq-adapter.ko`, `mpq-dmx-hw-plugin.ko`, `rdbg.ko`), signed and CRC-versioned
     (`vermagic=4.14.117-perf+ SMP preempt mod_unload modversions aarch64`, has `__versions`;
     stock config `CONFIG_MODULE_SIG_FORCE=y`, `CONFIG_MODVERSIONS=y`).
3. **Therefore two viable tracks:**
   - **Track A (preserve stock vendor modules, closest to stock):** fork `ginkgo-q-oss @82e7d595`, build
     with stock `config.gz` as the baseline (`CONFIG_LOCALVERSION="-perf+"`, `CONFIG_MODVERSIONS=y`,
     disable `CONFIG_MODULE_SIG_FORCE`), keep stock DTB+DTBO, patch in the missing touch driver(s) +
     minor drivers, then verify the built kernel's exported CRCs against `root/dump/Module.symvers.juniper`
     so vendor `audio_*`/`qca_cld3_wlan.ko` still load. Blocks nothing on missing audio/WLAN sources.
   - **Track B (modern LTS 4.14.357, self-contained):** fork `LineageOS/android_kernel_xiaomi_sm6125`
     branch `lineage-24.0` (`e51dd574901c25905eb8a489ec3aead9e0819af8`, 4.14.357-openela, pushed
     2026-12-20; has `techpack/audio` + `drivers/staging/qcacld-3.0` + `qca-wifi-host-cmn` in-tree) or
     `tejas101k/android_kernel_xiaomi_sm6125` `kmain` (`b73a113717e631cacf362ad84f602d5cc47b03cb`).
     Vendor modules will NOT load (CRC/vermagic differ) so audio/WLAN/sensors must be built in-tree;
     the same juniper-specific drivers still have to be added, and DTB/DTBO handling must be decided
     (R3-20).
4. **Build feasibility is OK in WSL Debian**: gcc 16.2, make 4.4.1, bc/bison/flex, dtc 1.8.1, python 3.14
   installed; apt has `clang 21.1.8`, `gcc-aarch64-linux-gnu 16.2`, `binutils-aarch64-linux-gnu 2.47`;
   `/root/twrp/prebuilts` already contains Android clang **12.0.5** (`clang-r416183b`), clang **11.0.1**
   (`clang-r383902`), and `aarch64-linux-android-4.9` + `arm-linux-androideabi-4.9` GCC prebuilts.
   Public ginkgo 4.14.35x recipes (fnxln, rasvanjaya21) build with Neutron Clang + `LLVM=1 LLVM_IAS=1`,
   which needs `gcc-aarch64-linux-gnu` only as helper; stock kernel was built with clang 8.0.12.
5. **No existing custom kernel for `juniper`/Vsmart SM6125 exists publicly**; existing SM6125 custom
   kernels with KernelSU/AnyKernel3 target Redmi Note 8 (`ginkgo`)/`willow` and Realme 5 only, so they
   can be reused as recipes, not as images.

---

## 1. Source-base catalogue (all repos checked via `git ls-remote` / raw GitHub on 2026-12-21)

| Repo | Branch | Head commit | Makefile | Notes |
|---|---|---|---|---|
| `MiCode/Xiaomi_Kernel_OpenSource` | `ginkgo-q-oss` | `82e7d59525bd170160d671ea76c5f8721208d857` (2021-02-01) | **4.14.117** | Redmi Note 8/8T (ginkgo/willow), SM6125. Commit: "based on QualComm release TAG:LA.UM.8.11.r1-02400-NICOBAR.0; config ginkgo-perf_defconfig and willow-perf_defconfig" |
| `MiCode/Xiaomi_Kernel_OpenSource` | `ginkgo-p-oss`, `willow-p-oss` | `ed1d7fc3…`, `419d7f74…` | 4.14.98 | Android 9 lineage of the same tree |
| `trinket-common/android_kernel_motorola_sm6125` | `lineage-18.1` | `2161b77ad167d5168cd6958ea1aa7a4608210f27` (pushed 2021-07) | 4.14.117 | Motorola SM6125 (doha/sofia/sofiar dts, `sofiar_defconfig`, `trinket-perf_defconfig`). Same CAF era; LineageOS 18.1 |
| `LineageOS/android_kernel_xiaomi_sm6125` | `lineage-24.0` | `e51dd574901c25905eb8a489ec3aead9e0819af8` (pushed 2026-12-20) | 4.14.357-openela | Modern unified Xiaomi trinket tree. **Has `techpack/audio`, `drivers/staging/qcacld-3.0`, `qca-wifi-host-cmn`, `fw-api` in-tree**; `arch/arm64/boot/dts/xiaomi/` (ginkgo, laurel_sprout, ginkgo-trinket-overlay.dts, qcom-base symlink); configs `vendor/trinket-perf_defconfig` + `vendor/xiaomi-trinket.config` + `vendor/ginkgo.config` |
| `tejas101k/android_kernel_xiaomi_sm6125` | `kmain` | `b73a113717e631cacf362ad84f602d5cc47b03cb` | 4.14.357-openela | Same layout; used by rasvanjaya21 KSU-Next CI (pinned `44758a72…` in workflow) |
| `Evolution-X-Devices/kernel_xiaomi_sm6125` | `bka` | `9eacaaff21e8201961bcb784289136401d6ab60f` | 4.14.356-openela-rc1 | Base of `fnxln/kernel_xiaomi_ginkgo_ksu` |
| `FlopKernel-Series/flop_trinket-mi_kernel` | `floppy-unity` | — | 4.14.357-openela | Custom ginkgo/willow/laurel_sprout kernel; touchscreen Kconfig carries `TOUCHSCREEN_TID_SUPPORT` + `synaptics_tcm` + Xiaomi `C3J` drivers (proof those TID/touch-info symbols are in Xiaomi's BSP line) |
| `kutemeikito/android_kernel_xiaomi_ginkgo` | `sixteen` | — | 4.14.361-openela-rc1 | Custom ginkgo kernel |
| `log1cs/android_kernel_nokia_sm6125` | `lineage-22.2` | `76da8d2bf805cb90298781f2c0277f70837194d4` | 4.14.356-openela-rc1 | Nokia SM6125 (CAP / Nokia 5.3) |
| `log1cs/msm-4.14` | `trinket/lineage-24.0` | `fc91845cd3ee321e0ed3a39a52318754dbe3101d` | 4.14.357-openela | Unified Nokia/Motorola SM6125 tree (`mot-trinket.config`) |
| `oppo-source/android_kernel_oppo_sm6125` | `oppo/sm6125_r_11.1` | `47e5e4fb39f820a2648c998959b9def509bdb8a3` | 4.14.180 | OPPO/Realme A5/A9 2020 (SM6125), Android 11. `drivers/input/touchscreen/oppo_touchscreen/{Novatek/NT36672A_noflash, NT36525B_noflash, Himax, Goodix, ilitek}`, `synaptics_tcm`. No `wt_sys` |
| `realme-kernel-opensource/realme5-kernel-source` | `master` | `9f3bb6686925d092e899c49ffcd520899ca86a55` (2019-11) | 4.14.98 | **Wingtech ODM tree** (`ODM_WT_EDIT` markers). `drivers/wt_sys/{wt_system_main.c, wt_bootloader_log/wt_bootloader_log_save.c (compatible "wt_share_mem"), wt_boot_reason/}`; `drivers/input/touchscreen/touch-info.c` (wingtech copyright); `drivers/input/touchscreen/NT36525B/nt36xxx.c`; `synaptics_tcm` |
| `realme-kernel-opensource/realme5i-kernel-source` | `master` | `97912b2a27204a9151aa00660d90075449bc2861` (2020-04) | 4.14.98 | Same Wingtech ODM layout as realme5 |

`ginkgo-q-oss` structure facts (checked via GitHub contents API):
- `arch/arm64/configs/vendor/`: `ginkgo-perf_defconfig`, `ginkgo_defconfig`, `trinket-perf_defconfig`,
  `trinket_defconfig`, `willow-perf_defconfig`, `willow_defconfig` (+ sm8150/atoll/etc.).
- `arch/arm64/boot/dts/qcom/`: `trinket.dts`, `trinket.dtsi`, `trinket-qrd.dts`, `trinket-qrd.dtsi`,
  `trinket-qrd-overlay.dts`, `trinket-sde-display.dtsi`, `trinket-camera*.dtsi`, `ginkgo-touchpad.dtsi`,
  `trinket-*` (84 trinket entries), no `juniper`/`vsmart`/`wt` anything.
- `drivers/input/touchscreen/`: `synaptics_tcm/`, `synaptics_dsx/`, `goodix`, `nt36xxx_spi_c3j/` (Xiaomi
  C3J), etc. — **no `NT36672_HOSTDL_SPI`, no `TID_*` options** (Kconfig lines 1302–1310 only source
  `synaptics_tcm/Kconfig`; `ginkgo-perf_defconfig`/`trinket-perf_defconfig` add `CONFIG_TOUCHSCREEN_*_C3J`).
- Top-level: **no `techpack/`**, `drivers/staging/` contains only `wlan-ng` (no `qcacld-3.0`, no
  `qca-wifi-host-cmn`, no `fw-api`). `drivers/nfc/` has `nq-nci.c` (NXP), no `sec_nfc`.
  `drivers/input/fingerprint/` has only `fpc1020_tee.o` (no chipone).
- `ginkgo-q-oss`'s `trinket-qrd.dtsi`: `fpc,fpc1020` (line 38), `synaptics,tcm-i2c` (line 87),
  `qcom,nq-nci` (line 111) — different from juniper's DTBO (see §3).

Defconfig options not present in juniper stock config (raw set-diff of `trinket-perf_defconfig` vs
`config.gz`; full diff → R3-19): 9 Xiaomi-only options: `CONFIG_ANT_CHECK`, `CONFIG_BACKLIGHT_KTD3136`,
`CONFIG_BOOT_INFO`, `CONFIG_FINGERPRINT_FPC1020`, `CONFIG_FINGERPRINT_GF3208`, `CONFIG_NFC_NQ`,
`CONFIG_TOUCHSCREEN_FTS_C3J`, `CONFIG_TOUCHSCREEN_NT36xxx_HOSTDL_SPI_C3J`, `CONFIG_TOUCHSCREEN_XIAOMI_C3J`.
(`ginkgo-perf_defconfig`: same idea, 650 set options vs 1748 in the full stock `config.gz`.)

---

## 2. Juniper stock kernel facts that pin the source choice

From `config.gz` (5868 lines, gzip sha `7119636e…`, `Linux/arm64 4.14.117 Kernel Configuration`):
- `CONFIG_ARCH_TRINKET=y`, `CONFIG_PINCTRL_TRINKET=y`, `CONFIG_LOCALVERSION="-perf"`,
  `CONFIG_LOCALVERSION_AUTO` not set (uname shows `4.14.117-perf+`; the `+` is scm-version "dirty
  tree" suffix — to reproduce vermagic set `CONFIG_LOCALVERSION="-perf+"` or keep `+` from setlocalversion).
- `CONFIG_MODVERSIONS=y`, `CONFIG_MODULE_SIG=y`, `CONFIG_MODULE_SIG_FORCE=y`, `CONFIG_MODULE_SIG_ALL=y`,
  `CONFIG_MODULE_SIG_SHA512=y`; `CONFIG_DEBUG_INFO=y`, `CONFIG_KALLSYMS=y`, `CONFIG_KALLSYMS_ALL=y`.
- Only 10 options are `=m` (wil6210, msm_rdbg, ir_msm_geni, dvb_mpq, lcd_class_device, mmc_test,
  efivar_fs, bridge_netfilter, msm_11ad) — the kernel itself is ~monolithic; audio/WLAN come from
  `/vendor/lib/modules`.
- Touch: `CONFIG_TOUCHSCREEN_SYNAPTICS_TCM=y` (+`_SPI`, `_CORE`, `_DEVICE`, `_TESTING`, `_RECOVERY`,
  `_ZEROFLASH`, `_DIAGNOSTICS`), `CONFIG_TOUCHSCREEN_NT36672_HOSTDL_SPI=y`,
  `CONFIG_TOUCHSCREEN_TID_SUPPORT/PROC_SUPPORT/OPENSHORT_TEST/LOCKDOWNINFO_SUPPORT/GESTURE_SUPPORT=y`,
  `CONFIG_TOUCHSCREEN_PROPERTIES=y`.
- Other: `CONFIG_SEC_NFC=y` (+`_PRODUCT_N5`, `_IF_I2C`, `_GPIO_CLK`, `_LDO_EN`),
  `CONFIG_FINGERPRINT=y`, `CONFIG_CHIPONE_FINGERPRINT=y`, `CONFIG_SENSORS_SSC=y`,
  `CONFIG_DRM_MSM=y`, `CONFIG_DRM_MSM_DSI_STAGING=y`, `CONFIG_QCOM_KGSL=y`, `CONFIG_ION=y`,
  `CONFIG_SCSI_UFS_QCOM=y`, `CONFIG_SCSI_UFS_QCOM_ICE=y`, `CONFIG_EXT4_FS_ICE_ENCRYPTION=y`,
  `CONFIG_F2FS_FS_ENCRYPTION=y`, `CONFIG_QSEECOM=y`.
- No `CONFIG_WT_*`, no `CONFIG_QCA_CLD_WLAN` in the kernel config (both are vendor-side / modules).

Vendor module ABI evidence (downloaded `vendor/lib/modules/audio_q6_pdr.ko` from
`THE-Neutron/vsmart_juniper_dump`, branch `juniper_open-user-10-QKQ1.200603.001-V441A_OPN_U_A3_201022-release-keys`,
11,966 B):
```
vermagic=4.14.117-perf+ SMP preempt mod_unload modversions aarch64
has __versions: True   (MODVERSIONS CRC table present)
```
Module list in that repo's `vendor/lib/modules/` (37 entries): `audio_adsp_loader, audio_apr,
audio_aw882xx, audio_bolero_cdc, audio_cpe_lsm, audio_hdmi, audio_machine_trinket, audio_mbhc,
audio_native, audio_pinctrl_wcd, audio_platform, audio_q6, audio_q6_notifier, audio_q6_pdr,
audio_rx_macro, audio_snd_event, audio_stub, audio_swr, audio_swr_ctrl, audio_tx_macro, audio_usf,
audio_va_macro, audio_wcd9335, audio_wcd934x, audio_wcd937x, audio_wcd937x_slave, audio_wcd9xxx,
audio_wcd_core, audio_wcd_cpe, audio_wcd_spi, audio_wglink, audio_wsa881x, audio_wsa_macro`
(+ `modules.alias`, `modules.dep`, `mpq-adapter.ko`, `mpq-dmx-hw-plugin.ko`, `msm_11ad_proxy.ko`,
`qca_cld3_wlan.ko` 12,913,158 B, `rdbg.ko`).
`device_tree_extracted/fstab/init_hw/init.target.rc` loads them: line 31 `modprobe -a -d
/vendor/lib/modules audio_wglink audio_q6_pdr … audio_machine_trinket …`; line 37 `modprobe … audio_aw882xx`;
line 168 `insmod /vendor/lib/modules/qca_cld3_wlan.ko`. (`init.qcom.rc:56` loads `msm_11ad_proxy`.)

→ Consequence: a custom kernel that wants the stock vendor modules to load must match
(1) vermagic `4.14.117-perf+ SMP preempt mod_unload modversions aarch64` (i.e. 4.14.117 +
LOCALVERSION + SMP/PREEMPT + MODVERSIONS=y), (2) the CRC of every imported symbol against the
module's `__versions` (same source/config ⇒ genksyms CRCs should match; `root/dump/Module.symvers.juniper`
has 11,459 stock CRCs to diff against), and (3) must drop `CONFIG_MODULE_SIG_FORCE` (we cannot sign
with Vsmart's key). If MODVERSIONS is turned off instead, vermagic itself no longer matches and no
vendor `.ko` loads at all.

---

## 3. What is missing from every public SM6125 tree (juniper-specific gap)

Derived from stock DTBO (`device_tree_juniper/prebuilt/dtbo.img` = `refs/_dtbo_trimmed.img`,
dt_table v0, 1 overlay of 117,904 B → `agents_out/_r3_kernel/dtbo_split/ov0.dump.txt`), stock
`vmlinux_a5.elf` symbols/strings, and `config.gz`:

| # | Juniper feature | Stock evidence | In `ginkgo-q-oss`? | Public source of a close driver |
|---|---|---|---|---|
| 1 | Touch node `wt-touch,touchscreen` | ov0.dump.txt L2125–2168 (`wt_touch@0`, `compatible = "wt-touch,touchscreen"`, mixed synaptics+novatek props); string `wt-touch,touchscreen` ×2 in `vmlinux_a5.elf`; **no** `synaptics,tcm-spi` string in vmlinux | No | **Synaptics side:** `synaptics_tcm/` exists in ginkgo-q-oss (matches only `synaptics,tcm-spi`) → patch its `of_match_table` to also match `wt-touch,touchscreen`; the DT node already carries the standard `synaptics,*` properties (`bus-reg-name`, `pwr-reg-name`, `irq-gpio`, `reset-gpio`, `spi-mode`, `byte-delay-us`, `block-delay-us`, `ubl-max-freq`, `ubl-byte-delay-us`, `tpio-reset-gpio`). |
| 2 | Novatek NT36672A SPI touch (`CONFIG_TOUCHSCREEN_NT36672_HOSTDL_SPI=y`) | vmlinux: `nvt_ts_probe`, `nvt_parse_dt`, `nt36672a`, `nt36672ah`, `get nova,nt36672a_fail,this is not novatek tp`, `cmdline_fts_tp=`, `module_name=`, `NT36672A_memory_map` | No (symbol name has 0 GitHub code-search hits) | Wingtech ODM driver family: `realme5-kernel-source/drivers/input/touchscreen/NT36525B/nt36xxx.c` and `mehanik6/kernel_samsung_gto/drivers/input/touchscreen/N9-NT36525B/nt36xxx.c` — same probe logic (`cmdline_fts_tp=`, `module_name=`, `get nova,nt36525b_fail,this is not novatek tp`, `novatek,swrst-n8-addr`, `novatek,spi-rd-fast-addr`, compatible via `DTS_OF_NAME` macro). Porting = change `nt36525b_`→`nt36672a_`, set compatible `wt-touch,touchscreen`, add Kconfig symbol. (Speculation: exact juniper source may have extra NT36672A firmware tables; the realme5 `NVT_firmware_*.h` files show the layout.) |
| 3 | Wingtech touch-info `TID` (`CONFIG_TOUCHSCREEN_TID_*`, `touch_info_dev_*`, `tid_*` symbols) | config.gz; vmlinux: `touch_info_dev_register`, `devm_touch_info_dev_allocate`, `tid_gesture_is_enabled`, `of_touch_info_dev_parse` | No | `drivers/input/touchscreen/touch-info.c` (Copyright 2018 `smcdef@wingtech.com`) in `realme5`/`realme5i`; same file + Kconfig in `FlopKernel-Series/flop_trinket-mi_kernel` and Xiaomi `laurel_sprout` trees |
| 4 | `wt_sys` / `wt_share_mem` (`wt_region@62000000`) | stock DTB `07.dtb` contains `wt_share_mem`, `wt_region@62000000`, `wt_reset_reason_addr@fe4`; vmlinux has `wt_smbchip` | No | `realme5`/`realme5i` `drivers/wt_sys/{wt_system_main.c, wt_bootloader_log/wt_bootloader_log_save.c (compatible "wt_share_mem"), wt_boot_reason/wt_boot_reason.c}` + Kconfig (`WT_SYSTEM`, `WT_BOOTLOADER_LOG`, `WT_BOOT_REASON`) |
| 5 | Samsung NFC `sec-nfc` (`CONFIG_SEC_NFC*`) | ov0.dump.txt L1919 `compatible = "sec-nfc"`; config.gz `SEC_NFC_PRODUCT_N5`; vmlinux `sec_nfc_probe/read/write/ioctl/...` | No (ginkgo has `nq-nci` NXP) | **Not verified publicly** (samsung ODM trees have `sec_nfc`; no SM6125 source found) — likely optional for boot; NFC breaks if omitted |
| 6 | ChipOne fingerprint (`CONFIG_CHIPONE_FINGERPRINT=y`, `qcom,fingerprint-gpio`) | config.gz; ov0.dump.txt L1848–1858 | No (only fpc1020/gf3208) | **Not verified publicly** |
| 7 | AW882xx smart PA (`awinic,aw882xx_smartpa`, `audio_aw882xx.ko`) | ov0.dump.txt L1936–1944; vendor module `audio_aw882xx.ko` | No | LineageOS `techpack/audio/asoc/codecs/` grep found no `aw88*` — **not verified**; needs awinic out-of-tree driver (or keep stock module in Track A) |
| 8 | ABOV SAR (`abov,abov_sar` @0x20) | ov0.dump.txt L2169+ | No (ginkgo `drivers/input/misc/Makefile` grep empty) | **Not verified publicly** (OPPO/Realme trees usually carry `abov_sar`) |
| 9 | `vsm,oem-devinfo` (Vsmart OEM info) | ov0.dump.txt L2190; vmlinux `vsm_devinfo_init`, `oem_devinfo_attributes` | No | Vsmart-specific, not public; probably non-essential for boot (speculation) |
| 10 | Audio techpack + WLAN | vendor modules only | **No** (`techpack/` absent; staging has only `wlan-ng`) | `LineageOS/android_kernel_xiaomi_sm6125` `lineage-24.0` has `techpack/audio/{asoc,dsp,ipc,soc,config}` (wcd937x, trinket machine via `sdm660-common.o` + `CONFIG_ARCH_TRINKET`) and `drivers/staging/{qcacld-3.0,qca-wifi-host-cmn,fw-api}` |

Panels (pointer only → R3-20): stock DTBO has `qcom,mdss_dsi_td4330_truly_cmd`, `td4330_truly_video`,
`hx83112a_truly_video`, `nt36672_truly_video`, `td4320_tianma_video`, `nt36672a_huaxian_video`,
`sim_video`; active per SUMMARY.md cmdline is `dsi_td4320_tianma_vid_display`. `ginkgo-q-oss`'s
`trinket-qrd.dtsi` references only `dsi_td4330_truly_cmd/video`. Because the panel config lives in the
DTBO (generic mdss DSI driver parses it), **keeping the stock DTB + stock `dtbo.img` is the low-risk
path** for any kernel base; rebuilding DTB/DTBO from source is a separate decision (R3-20).

Stock `vmlinux_a5.elf` symbol spot-checks used above (one-off Python ELF symtab scan, evidence command
shape: parse `.symtab`/`.strtab`, regex over names):
- `wt-touch,touchscreen` found at ELF offsets 29,643,080 and 29,647,376 (two match tables).
- `syna_tcm_spi_probe`, `syna_tcm_probe`, `syna_tcm_module_init`, `nvt_ts_probe`, `nvt_parse_dt`,
  `nvt_driver_init`, `touch_info_dev_register`, `sec_nfc_probe`, `vsm_devinfo_init` present;
  `wt_touch`/`wt_share`/`wingtech` byte-strings absent; `wt_smbchip` only symbol with `wt_`.

---

## 4. Existing custom SM6125 kernels / KernelSU recipes (short pointers; internals → R3-21)

| What | Where | Kernel | Notes |
|---|---|---|---|
| `fnxln/kernel_xiaomi_ginkgo_ksu` | branch `ginkgo-susfs`, head `b24524091972aa0da481976b7228e626d936db29` | 4.14.356 (base `Evolution-X-Devices/kernel_xiaomi_sm6125@bka`) | **KernelSU-Next `v3.1.0-legacy-susfs`** submodule + manual hooks + SUSFS v2.1.0; builds `Image.gz`, `trinket.dtb`, `ginkgo-trinket-overlay.dtbo`; Neutron Clang `LLVM=1 LLVM_IAS=1 CROSS_COMPILE=aarch64-linux-gnu- DTC_EXT=/usr/sbin/dtc`; notes external dtc ≥1.7.2 needed for `&label` overlay syntax |
| `rasvanjaya21/kernel-ksu-next-ginkgo` | `master` | 4.14.357 (`tejas101k/android_kernel_xiaomi_sm6125` `kmain`) | GitHub Actions builder for **KernelSU-Next `legacy` (manual hooks)** and **SukiSU-Nova (builtin)**; `kernel/setup.sh` from `KernelSU-Next/KernelSU-Next/legacy`; `scripts/apply_ksu_hooks.py` patches `fs/exec.c`, `fs/namespace.c` (`path_umount` backport), `fs/open.c`, `fs/read_write.c`, `fs/stat.c`, `fs/devpts/inode.c`, `security/selinux/hooks.c`, `drivers/input/input.c`; enables `CONFIG_KSU`, `CONFIG_KSU_MANUAL_HOOK`, `CONFIG_OVERLAY_FS`, disables LTO/SCS; AnyKernel3 zip (`Image.gz`) |
| `HyperRamzey/Eureka-Kernel-R24U` | `rom-crdroid16`, head `f3423eae368b91f601dc08b1caf2d99f0530823f` | **NOT SM6125**: Samsung Exynos7885 `4.4.302-p6` | Cited only as the rsuntk legacy recipe: README names **rsuntk/KernelSU RKSU v3.2.2-10-legacy / KSU v32473**, manual hooks, `path_umount` backport, Neutron Clang 24, `CC=clang LD=ld.lld` vendor style; its `KernelSU` submodule pins `HyperRamzey/KernelSU@8bd432ce6f81fb44eb394e064d05ec69b92af1d3` (branch `derp/susfs-4.4`) |
| KernelSU-Next refs | `KernelSU-Next/KernelSU-Next` | — | `legacy` branch `e5f5ec998de88b9fc43c62cff8f7ae12d3f4800a`; tags `v3.0.1-legacy` `1fe50d16`, `v3.1.0-legacy` `1ce19e53`, `v3.2.0-legacy` `9b08e888`, `v3.4.0-legacy` `8af3d4fec33be32fa5d3f8dae4f380fac45bf2cd`; Kconfig `KSU_MANUAL_HOOK` (auto default y if !KPROBES), `KSU_SYSCALL_TABLE_HOOK` requires ≥4.17 → on 4.14 use `KSU_MANUAL_HOOK` |
| rsuntk/KernelSU | `master` `078583bef7ff723796f81fa46b073b5f33322fa4` | — | "Snapshot of Backslashxx's KernelSU - v3.3.1+", `kernel/Kconfig` has `KSU_HACK_ARM64_BRANCH_LINK`, `KSU_TAMPER_SYSCALL_TABLE`, manual hooks kept; no git tags/releases via API on 2026-12-21 (release page referenced by Eureka README) → R3-21 |

No public repo found with device codename `juniper`/Vsmart SM6125 kernel (GitHub repo search "juniper
sm6125 kernel", "vsmart juniper", "vsmart joy 4 kernel" → 0 relevant hits; only `THE-Neutron/vsmart_juniper_dump`
[A3 dump, no kernel source] and `log1cs/android_kernel_vsmart_msm8953` [Vsmart SDM632/SDM660, not juniper]).

---

## 5. Build feasibility in this workspace (WSL2 Debian)

Measured (`wsl.exe -d Debian -u root -- bash -lc '...'`):
- Host tools: `gcc (Debian 16.2.0-8) 16.2.0`, `GNU Make 4.4.1`, `python3 3.14.11`, `dtc 1.8.1`,
  `bc`, `bison`, `flex`, `git 2.53.0`; **no clang, no aarch64 cross-gcc on PATH**.
- `apt-cache policy`: `clang 1:21.1.8-74`, `gcc-aarch64-linux-gnu 4:16.2.0-1`,
  `binutils-aarch64-linux-gnu 2.47.50…` available from Debian forky (not installed).
- TWRP prebuilts already in WSL (`/root/twrp/prebuilts/`):
  - `clang/host/linux-x86/clang-r416183b/bin/clang` → **Android clang 12.0.5** (`Android (7284624, based on r416183b)`), AndroidVersion.txt `12.0.5`;
  - `clang/host/linux-x86/clang-r383902/bin/clang` → **Android clang 11.0.1** (`6443078 based on r383902`);
  - also `clang-r416183b1`, `clang-stable`, `clang-3289846`;
  - `gcc/linux-x86/aarch64/aarch64-linux-android-4.9/bin/aarch64-linux-android-gcc` → `4.9.x 20150123 (prerelease)`; `gcc/linux-x86/arm/arm-linux-androideabi-4.9` present.
- Stock juniper kernel was built with clang 8.0.12 (per `device_tree_extracted/SUMMARY.md`
  `/proc/version`), so the closest available compilers are clang-r383902 (11.0.1) / clang-r416183b
  (12.0.5) already on disk; public ginkgo recipes instead use Neutron Clang (15–24) with
  `LLVM=1 LLVM_IAS=1` + `aarch64-linux-gnu-` binutils (needs `apt-get install gcc-aarch64-linux-gnu
  binutils-aarch64-linux-gnu`, and for modern trees `DTC_EXT=/usr/sbin/dtc` because dtc 1.8.1 handles
  the overlay syntax that kernel's bundled dtc 1.4.4 cannot — per fnxln README).
- 4.14.117 vs clang 11/12: both are usable for CAF 4.14 in general (speculation: small
  `-Wno-*`/`CLANG_TRIPLE` tweaks may be needed; stock was clang 8.0.12, Android's clang 9/10/11
  prebuilts — `clang-r383902` is the Android 10-era compiler — are the closest match to a Dec-2020
  Android 10 build). The kernel tree's own `AndroidKernel.mk`/`build.config.*` encodes the expected
  `CROSS_COMPILE`/`CLANG_TRIPLE` layout.

---

## 6. Concrete recommendation & step list

### Track A — stock-ABI-preserving 4.14.117 base (recommended first build)
Base: fork `https://github.com/MiCode/Xiaomi_Kernel_OpenSource` at `ginkgo-q-oss` /
`82e7d59525bd170160d671ea76c5f8721208d857` into our own repo (do not commit vendor blobs).
1. Clone (in WSL, e.g. `~/_r3_work/`), branch `juniper-track-a`.
2. **Defconfig:** do NOT use `trinket-perf_defconfig` wholesale. Use `config.gz` (full stock config)
   as the `.config` seed: `make ARCH=arm64 ginkgo_defconfig`-style is not needed — copy `config.gz` →
   `.config`, run `make ARCH=arm64 olddefconfig` after adding the missing Kconfig symbols; strip nothing
   that stock needs (`CONFIG_MODULE_SIG_FORCE=n`, keep `CONFIG_MODVERSIONS=y`,
   `CONFIG_LOCALVERSION="-perf+"`, `CONFIG_DEBUG_INFO=y` optional off for size, `CONFIG_KALLSYMS_ALL=y`
   keep). (Config detail → R3-19.)
3. **DTB/DTBO:** keep stock `device_tree_juniper/prebuilt/dtb/*.dtb` + `prebuilt/dtbo.img` (reuse
   `verify_twrp_image.py` checks). Build only `Image.gz` from source.
4. **Touch bring-up (essential):**
   - patch `drivers/input/touchscreen/synaptics_tcm/synaptics_tcm_spi.c` `syna_tcm_of_match_table` to add
     `.compatible = "wt-touch,touchscreen"` (and verify `synaptics,spi-mode`, `synaptics,byte-delay-us`,
     `synaptics,block-delay-us`, `synaptics,ubl-*` are parsed by ginkgo-q-oss's driver — its DT binding
     is the standard `synaptics,tcm-spi` one);
   - port Wingtech Novatek driver from `realme5-kernel-source/drivers/input/touchscreen/NT36525B/`
     (nt36xxx.c/.h, `nt36xxx_fw_update.c`, `nt36xxx_ext_proc.c`, `nt36xxx_mp_ctrlram.c`, mem-map +
     firmware headers), change cmdline prefix to `nt36672a_`, compatible to `wt-touch,touchscreen`,
     add Kconfig `TOUCHSCREEN_NT36672_HOSTDL_SPI`; keep the stock panel/uapi touch-info hookup
     (`touch-info.c` from realme5 + `CONFIG_TOUCHSCREEN_TID_*`).
5. **Optional for full stock parity:** `drivers/wt_sys` from realme5 (for `wt_share_mem`, boot reason),
   `touch-info.c`, `abov_sar`/`sec_nfc`/`chipone`/`aw882xx`/`vsm-devinfo` if public sources are found
   (not found for 5–9 in §3; without them NFC/fingerprint/speaker/SAR/OEM-info degrade; boot itself
   should not depend on them).
6. **ABI gate before flashing:** build `vmlinux`, extract `__kcrctab`/CRC list (or compare the generated
   `Module.symvers`) against `root/dump/Module.symvers.juniper` (11,459 lines). Expect near-total match
   if the Wingtech patches didn't change exported structs/headers; any mismatch on symbols imported by
   `audio_*`/`qca_cld3_wlan.ko` breaks those modules. This check is the go/no-go for Track A.
7. **Toolchain:** `clang-r383902` (11.0.1, Android 10-era, in `/root/twrp/prebuilts`) first;
   fallback `clang-r416183b` (12.0.5) or install `gcc-aarch64-linux-gnu` + Neutron Clang; `CC=clang
   CLANG_TRIPLE=aarch64-linux-gnu- CROSS_COMPILE=aarch64-linux-android-` (or `aarch64-linux-gnu-` with
   the AOSP binutils in `/root/twrp/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9/bin`).
8. **KernelSU:** rsuntk/KernelSU (`master` snapshot, manual hook/LSM path, verified 3.0–7.2 per
   INTERNAL.md) or KernelSU-Next `legacy`/`v3.4.0-legacy` with `CONFIG_KSU=y`, `CONFIG_KSU_MANUAL_HOOK=y`
   (config/manager pairing → R3-21).

### Track B — modern 4.14.357-openela base (better security/maintenance, more bring-up)
Base: fork `LineageOS/android_kernel_xiaomi_sm6125` `lineage-24.0` (`e51dd574901c25905eb8a489ec3aead9e0819af8`)
or `tejas101k/android_kernel_xiaomi_sm6125` `kmain` (`b73a113717e631cacf362ad84f602d5cc47b03cb`).
- Pros: in-tree `techpack/audio` (wcd937x, trinket machine) + `drivers/staging/qcacld-3.0` →
  audio and WLAN build from source, no dependency on stock vendor modules; actively maintained
  (Dec 2026); proven KernelSU-Next legacy/SUSFS recipes (`fnxln`, `rasvanjaya21`) and AnyKernel3
  packaging (`Image.gz` + `Image.gz-dtb`/dtbo per fnxln output listing).
- Cons: vendor modules won't load (different CRCs), so every module needed at runtime must be built
  in-tree or as self-built signed/unsigned modules (disable SIG_FORCE); juniper DT bindings vs
  ginkgo DT: keep stock DTB/DTBO and verify drivers still bind (R3-20); same missing juniper drivers
  as §3 (touch `wt-touch,touchscreen` compatible + novatek port + touch-info; sec-nfc etc.).
- Build recipe (from fnxln README / rasvanjaya21 workflow): Neutron Clang or clang-r416183b,
  `make O=out ARCH=arm64 LLVM=1 LLVM_IAS=1 CROSS_COMPILE=aarch64-linux-gnu- CROSS_COMPILE_ARM32=arm-linux-gnueabi- DTC_EXT=/usr/sbin/dtc`,
  defconfig `vendor/trinket-perf_defconfig vendor/xiaomi-trinket.config` (+ `vendor/ginkgo.config` only
  for ginkgo, not juniper), `scripts/config --enable CONFIG_KSU --enable CONFIG_KSU_MANUAL_HOOK ...`.

### Key risks
- Track A CRC/vermagic mismatch on vendor `qca_cld3_wlan.ko`/`audio_*.ko` (mitigated by the
  `Module.symvers.juniper` diff step; note stock was clang 8.0.12 — CRCs come from genksyms, not the
  compiler, so compiler choice should not affect them, but struct changes in Wingtech patches do).
- Missing sources for `sec_nfc`, `chipone` fingerprint, `abov_sar`, `aw882xx`, `vsm,oem-devinfo` —
  non-boot-critical but regression in NFC/fingerprint/speaker/SAR; Track A keeps them working via
  stock vendor modules / built-in stock kernel paths untouched.
- Touch driver port is the main bring-up risk: if neither the patched `synaptics_tcm` nor the ported
  Novatek driver probes `wt-touch,touchscreen` correctly, the phone boots without touch (test via
  recovery/TWRP first, then boot).
- Rebuilding DTB/DTBO from ginkgo dts will not match juniper panels/touch/camera — keep stock DTB/DTBO.
- GitHub API rate limit was exhausted at 00:00 UTC (shared across agents); raw.githubusercontent.com
  and `git ls-remote` still work.

---

## 7. Pointers for neighbouring tasks (not investigated here)
- **R3-19 (config diff):** saved copies `agents_out/_r3_kernel/ginkgo-perf_defconfig` and
  `agents_out/_r3_kernel/ginkgo_q/trinket-perf_defconfig` vs `config.gz`; 9 Xiaomi-only options listed
  in §1; `CONFIG_LOCALVERSION` / `CONFIG_MODULE_SIG*` / `CONFIG_MODVERSIONS` values in §2.
- **R3-20 (DTB/DTS diff):** `agents_out/_r3_kernel/dtbo_split/ov0.dump.txt` (full decompiled juniper
  overlay: fragments 0–40, panels, touch, camera, NFC, fpsensor, aw882xx, abov, `vsm,oem-devinfo`);
  stock base dtb = `refs/_dtb_split/07.dtb` (`qcom,trinket-qrd`); `ginkgo-q-oss` dts at
  `arch/arm64/boot/dts/qcom/trinket-qrd*.dts*` + `ginkgo-touchpad.dtsi`.
- **R3-21 (KernelSU):** refs from §4: `fnxln/kernel_xiaomi_ginkgo_ksu@ginkgo-susfs` +
  `rasvanjaya21/kernel-ksu-next-ginkgo@master` (`scripts/apply_ksu_hooks.py`, workflow flags),
  `KernelSU-Next` `legacy` branch / tags `v3.1.0-legacy`…`v3.4.0-legacy`, `rsuntk/KernelSU@master`
  (`078583bef7ff…`), Eureka `rom-crdroid16` README recipe.

## 8. Evidence commands (reproducible)
```
git ls-remote --heads https://github.com/MiCode/Xiaomi_Kernel_OpenSource.git | grep -E 'ginkgo|willow'
curl -sL https://raw.githubusercontent.com/MiCode/Xiaomi_Kernel_OpenSource/ginkgo-q-oss/Makefile | head -5
gh api repos/MiCode/Xiaomi_Kernel_OpenSource/branches/ginkgo-q-oss   # sha 82e7d595…, msg LA.UM.8.11.r1-02400-NICOBAR.0
gh api 'repos/MiCode/Xiaomi_Kernel_OpenSource/contents/arch/arm64/configs/vendor?ref=ginkgo-q-oss'
gh api 'repos/MiCode/Xiaomi_Kernel_OpenSource/contents/arch/arm64/boot/dts/qcom?ref=ginkgo-q-oss'
gh api 'repos/LineageOS/android_kernel_xiaomi_sm6125/contents/techpack?ref=lineage-24.0'          # audio, data, stub
gh api 'repos/LineageOS/android_kernel_xiaomi_sm6125/contents/drivers/staging?ref=lineage-24.0'   # qcacld-3.0, qca-wifi-host-cmn, fw-api
gh api 'repos/THE-Neutron/vsmart_juniper_dump/contents/vendor/lib/modules'                        # 37 entries
curl -sL https://raw.githubusercontent.com/THE-Neutron/vsmart_juniper_dump/<branch>/vendor/lib/modules/audio_q6_pdr.ko  # vermagic string
strings/ELF symtab scan of vmlinux_a5.elf (Python): 'wt-touch,touchscreen' x2, syna_tcm_*, nvt_ts_probe, touch_info_dev_register, vsm_devinfo_init
wsl -d Debian -u root -- bash -lc '/root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b/bin/clang --version'  # 12.0.5
wsl -d Debian -u root -- bash -lc '/root/twrp/prebuilts/clang/host/linux-x86/clang-r383902/bin/clang --version'    # 11.0.1
wsl -d Debian -u root -- bash -lc 'dtc --version; apt-cache policy clang gcc-aarch64-linux-gnu'
```
