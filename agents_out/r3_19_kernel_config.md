# R3-19 — juniper stock kernel `.config` vs Xiaomi `ginkgo-q-oss` (SM6125 trinket, Linux 4.14.117) → juniper_defconfig plan

Date: 2026-12-21 (UTC). Host-only (no adb / no phone). WSL2 Debian used only to run `make ... juniper_defconfig` (kconfig).
Related: R3-02 (source-base survey, `agents_out/r3_02_sm6125_kernel.md`), R3-20 (DTB/DTS), R3-21 (KernelSU), R3-24 (Android 16 kernel requirements).
Companion diff dump: **`agents_out/r3_19_config_diff.txt`** (normalized unified diffs, exact defconfig change list, round-trip proof, Android-16 table, LOS 23.2 delta).
Scratch (all reusable): `agents_out/_r3_kconfig/` —
`ginkgo-perf_defconfig`, `ginkgo-perf.fullconfig`, `trinket-perf.fullconfig`, `ginkgo.fullconfig`, `ginkgo_defconfig`, `trinket_defconfig`,
`linux-src/` (sparse clone of `MiCode/Xiaomi_Kernel_OpenSource` @ `ginkgo-q-oss` `82e7d59525bd170160d671ea76c5f8721208d857`, 4.14.117, all `Kconfig*` + configs + scripts),
`out-ginkgo-perf/`, `out-juniper/`, `juniper_defconfig` (tested), `juniper_defconfig.phase2.txt`, `juniper.fullconfig`, `juniper_defconfig.changes.txt`,
`ginkgo_tree_files.txt` (full tree file list, 65,523 files), `a16_table.txt`, `los23diff.txt`, `vmlinux_a5.nm`/`vmlinux_a5.strings.txt` read from `agents_out/_r3_drvmatrix/`.

---

## TL;DR

1. **The juniper stock `.config` is essentially `ginkgo-q-oss`'s `trinket-perf_defconfig` + small deltas.** Normalized: juniper 4788 symbols (1748 enabled) vs ginkgo-perf full config 4738 symbols (1701 enabled) → 4722 common, **only 24 value diffs**, 39 symbols juniper has that ginkgo-perf lacks (22 exist in ginkgo Kconfig, 17 are unknown to it), 13 ginkgo-perf-on/juniper-off. Against `trinket-perf_defconfig` the delta is even smaller (8 value diffs + 31 absent).
2. **31 stock-juniper symbols do not exist anywhere in the ginkgo-q-oss Kconfig tree** (17 set `=y` in stock juniper, 14 disabled in stock). The 17 enabled ones are the juniper-specific drivers that must be ported or dropped: Novatek NT36672A SPI touch (`TOUCHSCREEN_NT36672_HOSTDL_SPI`), Wingtech touch-info `TID_*` (5), ChipOne fingerprint (`FINGERPRINT`+`CHIPONE_FINGERPRINT`), Vsmart `SYSFS_VSM_CLASS`/`OEM_NEW_STANDARD`/`VSM_OEMINFO`, Samsung `SEC_NFC*` (5), `PRESS_KEY_TRIGGER_PANIC`. All are confirmed live in the stock `vmlinux` (symbols/strings + two stock source paths).
3. **Recommended `juniper_defconfig` (phase 1, verified): start from `ginkgo-perf_defconfig`, apply exactly 50 line changes** (21 enables incl. MEMORY_HOTPLUG / EXT4 FBE+ICE / synaptics_tcm / NFC / PAGE_OWNER / IOMMU_DEBUG / CORESIGHT; 13 ginkgo-only disables incl. Xiaomi C3J touch, KTD3136, FPC1020/GF3208, THERMAL_SWITCH/BOOT_INFO; LOG_BUF_SHIFT 21→17). Expanded with the real ginkgo-q-oss Kconfig it reproduces the stock juniper `.config` **exactly: 4757/4757 common symbols equal, 0 diffs** (the remaining 31 are the undefined symbols above). The 17 juniper-only symbols go into a separate **phase 2 block** added once drivers are ported.
4. **Android 16 / LOS 23 gaps** (checked against `LineageOS/android_kernel_xiaomi_sm6125` branch `lineage-23.2` `trinket-perf_defconfig`, 4.14.357-openela): what ginkgo-q-oss already has and can simply enable — `PSI` (psi.c IS in the ginkgo tree), `BPF_JIT`, `NET_ACT_BPF`, `VETH`, `USERFAULTFD`, `CRYPTO_LZ4`; **not in ginkgo-q-oss Kconfig at all (need backport from the 4.14.357 tree or Track-B base)**: `ANDROID_BINDERFS`, `FS_VERITY(+BUILTIN_SIGNATURES)`, `FS_ENCRYPTION_INLINE_CRYPT`, `BLK_INLINE_ENCRYPTION(+FALLBACK)`, `SCSI_UFS_CRYPTO(_QTI)`, `BPF_JIT_ALWAYS_ON`, `IKHEADERS`, `EROFS_FS`, `EXFAT_FS`, `QCA_CLD_WLAN`. Already OK in stock: `ANDROID_BINDER_IPC`, `BPF_SYSCALL`, `CGROUP_BPF`, `CGROUPS/MEMCG/CPUSETS`, `SECCOMP(_FILTER)`, `QUOTA(_NETLINK_INTERFACE)`, `OVERLAY_FS`, `FUSE_FS`, `FS_ENCRYPTION`+`F2FS_FS_ENCRYPTION`, `DM_VERITY(+FEC)`, `DM_DEFAULT_KEY`, `SELINUX`, `EXT4_ENCRYPTION` (needs re-enable — ginkgo-perf has it off).
5. **Two non-config changes are mandatory for a custom kernel regardless of defconfig:** `CONFIG_MODULE_SIG_FORCE=n` (cannot sign with Vsmart's key; keep `MODULE_SIG=y`/`MODVERSIONS=y`), and keep the **`4.14.117-perf+` vermagic** — `LOCALVERSION="-perf"` + `LOCALVERSION_AUTO` off is already identical, `setlocalversion` appends `+` automatically when building from a git tree not at an exact tag (do not set the `LOCALVERSION` env var, do not build from a tarball export).

---

## 0. Method / inputs

- **J** = `agents_out/_r3_phone/juniper_config.txt` — stock juniper kernel `/proc/config.gz` expanded (`Linux/arm64 4.14.117 Kernel Configuration`), 4788 symbols (1748 `=y/m`, 3040 `# is not set`).
- **GP** = `agents_out/_r3_kconfig/ginkgo-perf.fullconfig` = `out-ginkgo-perf/.config` produced by running `make O=out-ginkgo-perf ARCH=arm64 ginkgo-perf_defconfig` against the sparse `ginkgo-q-oss` @`82e7d595` tree (4738 symbols, 1701 enabled). Same for `trinket-perf.fullconfig` (TP), `ginkgo.fullconfig` (non-perf debug variant).
- **Kconfig symbol universe** = all `config X` / `menuconfig X` lines from every `Kconfig*` file in that tree (18,181 symbols scanned by `agents_out/_r3_kconfig/analyze.py`).
- **Normalization** (`agents_out/_r3_kconfig/make_diff_file.py` → `r3_19_config_diff.txt`): each symbol becomes `CONFIG_X=<value>` or `# CONFIG_X is not set`; sorted; `difflib` unified diff. A symbol absent from a `.config` means its Kconfig dependency is unmet ⇒ disabled; normalized to "is not set".
- **Round-trip check**: candidate `juniper_defconfig` → `make O=out-juniper ARCH=arm64 juniper_defconfig` (WSL Debian, kconfig only) → `juniper.fullconfig` compared to J.
- Note: a few low-value debug options (e.g. `CONFIG_MSM_CAMERA_DEBUG`, `CMA_DEBUGFS`, `SLUB_DEBUG`, hotplug/CoreSight) appear in juniper because the *stock* config is a `ginkgo_defconfig`-style debug/eng config merged into the QRD base; they are included below for **exact parity** — you can drop the "debug-only" group if you prefer a slimmer release config (marked ✱ in the tables).

---

## 1. Normalized diff

### 1.1 Counts

| comparison | common | equal | value differ | A ON, B unset/absent | B ON, A unset |
|---|---|---|---|---|---|
| **J vs GP (ginkgo-perf)** | 4722 | 4698 | **24** | 60 (= 21 "y vs n" + 39 absent from GP) | 13 |
| **J vs TP (trinket-perf)** | 4734 | 4726 | **8** | 38 (= 7 + 31) | 9 |
| J vs ginkgo (non-perf debug) | 4740 | 4645 | 95 | 27 | 54 |
| **J vs U (expanded juniper_defconfig), skipping 31 undefined symbols** | **4757** | **4757** | **0** | 0 | 0 |
| J symbols unknown to ginkgo-q-oss Kconfig | 31 total: **17 enabled**, 14 disabled |

`trinket-perf.fullconfig` is closer to juniper than `ginkgo-perf.fullconfig` because ginkgo adds 13 Xiaomi/Redmi-only options. Practical impact is small — the recommended delta below is against **ginkgo-perf** (the named ginkgo defconfig, per the brief); boot from `trinket-perf_defconfig` + the same merge gives the same result.

### 1.2 Category-by-category conformance (juniper stock vs ginkgo-perf)

| area | verdict | detail |
|---|---|---|
| **Touch** | **DIFFERS (driver missing)** | juniper `TOUCHSCREEN_SYNAPTICS_TCM=y` + `_SPI/_CORE/_DEVICE/_TESTING/_RECOVERY/_ZEROFLASH/_DIAGNOSTICS=y` (no `_TOUCH`, no `_I2C`, no `_REFLASH`) — ginkgo-perf has all off. `TOUCHSCREEN_PROPERTIES=y` in both (identical). juniper-only undefined: `TOUCHSCREEN_NT36672_HOSTDL_SPI=y`, `TOUCHSCREEN_TID_{SUPPORT,PROC_SUPPORT,OPENSHORT_TEST,LOCKDOWNINFO_SUPPORT,GESTURE_SUPPORT}=y`. ginkgo-only (disable): `TOUCHSCREEN_XIAOMI_C3J`, `TOUCHSCREEN_NT36xxx_HOSTDL_SPI_C3J`, `TOUCHSCREEN_FTS_C3J`. **synaptics_tcm source is in ginkgo-q-oss** (`drivers/input/touchscreen/synaptics_tcm/{synaptics_tcm_core,spi,i2c,device,testing,recovery,reflash,touch,zeroflash,diagnostics}.c`). |
| **Panel / msm_drm** | **identical** (no Kconfig panel symbols) | `DRM_MSM=y`, `DRM_MSM_DSI_STAGING=y`, `DRM_MSM_REGISTER_LOGGING=y`, `QCOM_MDSS_PLL=y`, `DRM_SDE_RSC=y`, `BACKLIGHT_QCOM_SPMI_WLED=y` in both. `td4320_tianma` / `td4330` / `hx83112a` / `nt36672a` panels are DTBO data parsed by the generic mdss-dsi-staging driver, **not** Kconfig — keep stock DTB/DTBO (R3-20). Only `BACKLIGHT_KTD3136=y` differs (ginkgo-only, disable). |
| **PMIC / charger** | **identical** | `QPNP_QG=y`, `QPNP_SMB5=y`, `SMB1355_SLAVE_CHARGER=y`, `SMB1390_CHARGE_PUMP=y`, `QPNP_MISC=y`, `SPMI=y`, `SPMI_MSM_PMIC_ARB=y`, `MFD_I2C_PMIC=y`, `MFD_SPMI_PMIC=y`, `QTI_BCL_PMIC5=y`, `QTI_ADC_TM=y` all equal. (Note: ginkgo-perf has SMB1355/SMB1390; trinket-perf does not — another reason ginkgo-perf is the better base.) |
| **UFS** | **identical** | `SCSI_UFSHCD=y`, `SCSI_UFSHCD_PLATFORM=y`, `SCSI_UFS_QCOM=y`, `SCSI_UFS_QCOM_ICE=y`. `SCSI_UFS_CRYPTO/_QTI` are **not** in ginkgo-q-oss Kconfig (absent in stock too; stock uses ICE via `QCOM_ICE`/`SCSI_UFS_QCOM_ICE`). `MMC_SDHCI_MSM_ICE=y` same. |
| **Sensors** | **identical** | `SENSORS_SSC=y`, `IIO=y`, `QCOM_SPMI_ADC5=y` same. `INPUT_ABOV` is `# is not set` in stock and the symbol doesn't exist in ginkgo-q-oss (nothing to port — stock kernel did not enable it either). |
| **Fingerprint** | **DIFFERS (driver missing)** | juniper: `FINGERPRINT=y`, `CHIPONE_FINGERPRINT=y`, plus `SYSFS_VSM_CLASS=y`, `OEM_NEW_STANDARD=y` — **none defined in ginkgo-q-oss**. ginkgo-perf: `FINGERPRINT_FPC1020=y`, `FINGERPRINT_GF3208=y` (disable). Stock vmlinux: `fpsensor_*`, `[fpCoreDriver]`, DT `qcom,fingerprint-gpio`. |
| **Camera** | **identical except debug** | `MSM_CAMERA=y`, `MSMB_CAMERA=y`, `MSM_CAMERA_SENSOR`, CSID/CSI/ISPIF/CPP/CCI/EEPROM/JPEG/FD/VIDC all identical. Only `MSM_CAMERA_DEBUG=y`, `MSMB_CAMERA_DEBUG=y` differ (juniper on). |
| **Audio codec** | **identical (and not in ginkgo source)** | juniper `.config` has only generic `SND`, `SND_SOC=y`, `SND_SOC_COMPRESS`, `SND_SOC_I2C_AND_SPI`, `SND_SOC_HDMI_CODEC`, `SLIMBUS_MSM_NGD=y`, `MSM_ADSPRPC=y` — **identical in ginkgo-perf**. WCD937x/BOLERO/AW882xx are the vendor `audio_*.ko` modules (built from QCOM `techpack/audio` + awinic out-of-tree); ginkgo-q-oss has **no `techpack/` dir** (0 files). Track A keeps stock vendor modules; Track B (LOS 4.14.357) has `techpack/audio` in-tree. |
| **WLAN qcacld** | **identical (and not in ginkgo source)** | `WLAN=y`, `WIL6210=m`, `CNSS_GENL=y`, `CNSS_UTILS=y`, `ICNSS=y`, `ICNSS_QMI=y`, `IPA3=y`, `IPA_WDI_UNIFIED_API=y`, `RMNET_IPA3=y`, `RNDIS_IPA=y`, `WCNSS_MEM_PRE_ALLOC=y` — **identical**. No `CONFIG_QCA_CLD_WLAN` symbol in stock (module `qca_cld3_wlan.ko` built out-of-tree from vendor qcacld-3.0); ginkgo-q-oss has **no qcacld-3.0 / qca-wifi-host-cmn / fw-api** (only 1 false hit: `iwlwifi/mvm/fw-api.h`). |
| **NFC** | **DIFFERS (driver missing)** | juniper `NFC=y` + `SEC_NFC*` (5, undefined in tree); ginkgo-perf has `NFC` off, `NFC_NQ` off; trinket-perf has `NFC_NQ=y` (NXP NQx, `drivers/nfc/nq-nci.c`). `NFC_NQ` does not depend on `NFC` (only `I2C`). |
| **I2C / SPI** | **identical** | `I2C_CHARDEV=y`, `I2C_QCOM_GENI=y`, `SPI=y`, `SPI_QCOM_GENI=y`, `SPI_SPIDEV=y`, `QCOM_GENI_SE=y`, `SPMI=y`, `SPMI_SIMULATOR=y` same. |
| **System type / clocks** | **identical** | `ARCH_TRINKET=y`, `PINCTRL_TRINKET=y`, `SM_GCC_TRINKET`, `SM_GPUCC_TRINKET`, `SM_VIDEOCC_TRINKET`, `SM_DISPCC_TRINKET`, `SM_DEBUGCC_TRINKET`, `CLOCK_CPU_OSM`, `QCOM_CLK_SMD_RPM` all same. |
| **Verity / AVB / keys** | **identical** | `DM_VERITY=y`, `DM_VERITY_FEC=y`, `DM_VERITY_AVB` off, `DM_ANDROID_VERITY` off (deps unmet), `DM_DEFAULT_KEY=y` (needs `PFK=y` ✓), `SYSTEM_TRUSTED_KEYRING=y`, `SYSTEM_TRUSTED_KEYS=""`, `KEYS=y`, `ENCRYPTED_KEYS` off, `SECURITY_SELINUX=y`, `DEFAULT_SECURITY_SELINUX=y`, `SECURITY_SELINUX_DEVELOP=y` — all equal. |
| **Module sig / vermagic / version** | **identical** | `LOCALVERSION="-perf"`, `LOCALVERSION_AUTO` off, `MODVERSIONS=y`, `MODULE_SIG=y`, `MODULE_SIG_FORCE=y`, `MODULE_SIG_ALL=y`, `MODULE_SIG_SHA512=y`, `MODULE_SIG_KEY="certs/signing_key.pem"` — equal. `MODULE_SIG_FORCE` must be set **n** for custom builds (see §4.4). |
| **Kernel compression** | **identical** | `CONFIG_KERNEL_GZIP/LZ4/...` **do not exist on arm64 4.14** (`HAVE_KERNEL_*` not selected by arm64; the symbols live in `init/Kconfig` gated by `depends on HAVE_KERNEL_*`). Compression is a build target: `arch/arm64/Makefile:149 KBUILD_IMAGE := Image.gz`, rule `Image.%: Image` (gz/lz4), `Image.gz-dtb`. Initramfs: `RD_GZIP=y`, `RD_LZ4` off in both. |
| **Vendor hooks** | **n/a** | no `ANDROID_VENDOR_HOOKS` / `VENDOR_HOOK` Kconfig symbol exists in this 4.14 tree (only `NET_VENDOR_*` NIC menus). `ANDROID_BINDER_IPC=y`, `ANDROID_BINDER_DEVICES="binder,hwbinder,vndbinder"`, `ANDROID_LOW_MEMORY_KILLER=y` same. |
| **Misc equal-value quirks** | — | `=m` lists are identical (10 symbols: BRIDGE_NETFILTER, WIL6210, MSM_RDBG, IR_MSM_GENI, DVB_MPQ, DVB_MPQ_DEMUX, LCD_CLASS_DEVICE, MMC_TEST, MSM_11AD, EFIVAR_FS); `SDCARD_FS=y`, `SECURITY_SMACK=y`, `HARDENED_USERCOPY=y`, `FORTIFY_SOURCE=y`, `RANDOMIZE_BASE=y` same. |

### 1.3 The exact delta J vs GP (from `r3_19_config_diff.txt` §2)

**[A] value differs on a common symbol — 24**

| symbol | juniper | ginkgo-perf | note |
|---|---|---|---|
| `CONFIG_MEMORY_HOTPLUG` ✱ | y | n | master for hotplug block |
| `CONFIG_CMA_DEBUGFS` ✱ | y | n | |
| `CONFIG_PAGE_OWNER` ✱ | y | n | selects PAGE_EXTENSION, STACKDEPOT, STACKTRACE |
| `CONFIG_PAGE_EXTENSION` ✱ | y | n | (auto via PAGE_OWNER) |
| `CONFIG_SLUB_DEBUG` ✱ | y | n | makes SLABINFO default y |
| `CONFIG_IOMMU_DEBUG` ✱ | y | n | master for `IOMMU_TESTS`/`IOMMU_DEBUG_TRACKING` |
| `CONFIG_QCOM_MEM_OFFLINE` | y | n | needed with MEMORY_HOTPLUG |
| `CONFIG_SUSPEND_SKIP_SYNC` | y | n | |
| `CONFIG_EXT4_ENCRYPTION` | y | n | stock FBE on ext4 + ICE |
| `CONFIG_TOUCHSCREEN_SYNAPTICS_TCM` | y | n | essential touch driver |
| `CONFIG_NFC` | y | n | core NFC (stock uses SEC_NFC) |
| `CONFIG_MSM_CAMERA_DEBUG` ✱ | y | n | |
| `CONFIG_MSMB_CAMERA_DEBUG` ✱ | y | n | |
| `CONFIG_ARM64_PTDUMP_CORE` ✱ | y | n | selected by IOMMU_TESTS |
| `CONFIG_CORESIGHT_CTI` ✱ | y | n | |
| `CONFIG_CORESIGHT_DUMMY` ✱ | y | n | |
| `CONFIG_CORESIGHT_EVENT` ✱ | y | n | |
| `CONFIG_CORESIGHT_HWEVENT` ✱ | y | n | depends CORESIGHT_STM=y ✓ |
| `CONFIG_CORESIGHT_REMOTE_ETM` ✱ | y | n | depends QCOM_QMI_HELPERS=y ✓ |
| `CONFIG_CORESIGHT_TPDA` ✱ | y | n | |
| `CONFIG_CORESIGHT_TPDM` ✱ | y | n | |
| `CONFIG_LOG_BUF_SHIFT` | 17 | 21 | int |
| `CONFIG_CPU_FREQ_STAT` | n | y | disable |
| `CONFIG_TASK_DELAY_ACCT` | n | y | disable |

**[B1] juniper ON, missing from GP because deps unmet — 22 (all in ginkgo-q-oss Kconfig)**

`HOTPLUG_SIZE_BITS=29` (int, default 30, depends MEMORY_HOTPLUG) · `ARCH_MEMORY_PROBE` (def_bool y, auto) · `MEMORY_HOTPLUG_DEFAULT_ONLINE=y` · `MEMORY_HOTPLUG_MOVABLE_NODE=y` (depends QCOM_MEM_OFFLINE) · `MEMORY_HOTPLUG_SPARSE` (def_bool y, auto) · `MEMORY_HOTREMOVE=y` (deps MIGRATION=y, ARCH_ENABLE_MEMORY_HOTREMOVE=y ✓) · `EXT4_FS_ENCRYPTION=y` (depends EXT4_ENCRYPTION) · `EXT4_FS_ICE_ENCRYPTION=y` (depends EXT4_FS_ENCRYPTION && PFK=y ✓) · `SLABINFO` (default y via SLUB_DEBUG, auto) · `IOMMU_DEBUG_TRACKING=y` · `IOMMU_TESTS=y` (already in ginkgo-perf_defconfig line 549; only becomes active once IOMMU_DEBUG=y) · `TOUCHSCREEN_SYNAPTICS_TCM_{SPI,CORE,DEVICE,TESTING,RECOVERY,ZEROFLASH,DIAGNOSTICS}=y` · `STACKDEPOT` (selected by PAGE_OWNER) · `STACK_HASH_ORDER_SHIFT=20` (default 20) · `OVERRIDE_MEMORY_LIMIT=y` (depends QCOM_MEM_OFFLINE) · `CORESIGHT_REMOTE_ETM_DEFAULT_ENABLE=0` (default 0, line already in defconfig).

**[B2] juniper ON, NOT defined anywhere in ginkgo-q-oss Kconfig — 17** → see §2.

**[C] ginkgo-perf ON, juniper unset — 13 (disable in juniper_defconfig)**

`THERMAL_SWITCH` (arch/arm64/Kconfig, Xiaomi "thermal config switch"), `BOOT_INFO` (arch/arm64/Kconfig, Xiaomi boot info, default y), `CPU_FREQ_STAT`, `TASK_DELAY_ACCT`, `FINGERPRINT_FPC1020`, `FINGERPRINT_GF3208`, `ANT_CHECK` (drivers/misc, QTI ant check), `SIMTRAY_STATUS` (drivers/misc, Xiaomi SIM tray), `TOUCHSCREEN_FTS_C3J`, `TOUCHSCREEN_NT36xxx_HOSTDL_SPI_C3J`, `TOUCHSCREEN_XIAOMI_C3J`, `BACKLIGHT_KTD3136`, `PSTORE_LAST_KMSG` (**default y in ginkgo Kconfig → must be explicitly `# ... is not set`**; the stock juniper tree did not even have this symbol).

**[D] juniper explicitly `# is not set`, absent from GP because deps unmet — 27** (all consistent with turning the [A] masters on; no action needed — the round-trip proves the defaults come out `n`):
`CMA_ALLOW_WRITE_DEBUGFS`, `CNSS_TIMESYNC`, `CORESIGHT_TPDM_DEFAULT_ENABLE`, `DEBUG_DMA_BUF_REF`, `DISABLE_TEMP_PROTECT`, `INPUT_ABOV`, `NFC_DIGITAL`, `NFC_NCI`, `NFC_HCI`, `NFC_PN533_I2C`, `NFC_PN533_USB`, `PAGE_OWNER_ENABLE_DEFAULT`, `PWM_QCOM`, `SEC_NFC_{DEDICATED_CLK,IF_I2C_GPIO,IF_UART,PMIC_LDO,PRODUCT_N3}`, `SENSORS`, `SLUB_DEBUG_ON`, `SLUB_DEBUG_PANIC_ON`, `TOUCHSCREEN_SYNAPTICS_TCM_I2C`, `TOUCHSCREEN_SYNAPTICS_TCM_REFLASH`, `TOUCHSCREEN_TID_OPENSHORT_TEST_STORE_RESULT`, `WT_BOOTLOADER_LOG`, `WT_BOOT_REASON`, `WT_SYSTEM`.

---

## 2. Juniper-specific drivers that must exist in kernel SOURCE (not in ginkgo-q-oss)

The 17 enabled symbols of [B2], with stock evidence (symbols/strings from `root/dump/vmlinux.elf` via `_r3_drvmatrix/vmlinux_a5.nm` / `.strings.txt`; stock build root = `/home/vsmart/qb10_8815/workspace/JUNIPER_OPEN/android/kernel/msm-4.14/`):

| # | CONFIG_ symbols (stock =y) | Feature | Stock kernel evidence | In ginkgo-q-oss? | Port / keep |
|---|---|---|---|---|---|
| 1 | `TOUCHSCREEN_NT36672_HOSTDL_SPI` | Novatek NT36672A SPI touch (2nd touch source / same `wt-touch,touchscreen` node) | `nvt_driver_init`, `nvt_ts_probe`, `nvt_parse_dt`, `NT36672A_memory_map`, `NT36672A_hw_info`, strings `nt36672a`, `rNT36672A_` | **No** (only Xiaomi `nt36xxx_spi_c3j/` for ginkgo) | Port from Wingtech ODM tree (realme5 `drivers/input/touchscreen/NT36525B/` family; see R3-02 §3 #2) |
| 2 | `TOUCHSCREEN_TID_SUPPORT`, `_PROC_SUPPORT`, `_OPENSHORT_TEST`, `_LOCKDOWNINFO_SUPPORT`, `_GESTURE_SUPPORT` | Wingtech touch-info / TID proc+sysfs (`touch_info_dev_*`) | `touch_info_dev_{register,allocate,free,unregister,init,parse}`; **stock source path string: `drivers/input/touchscreen/touch-info.c`** | **No** | Port `touch-info.c` (realme5 / flop_trinket tree) |
| 3 | `FINGERPRINT`, `CHIPONE_FINGERPRINT` | ChipOne fingerprint (char device `fpsensor` / `fpCoreDriver`) | `fpsensor_{init,probe,ioctl,open,release,irq,...}`, `[fpCoreDriver][SN=%d] ...`, `__initcall_fpsensor_init7`; DT `qcom,fingerprint-gpio` | **No** (only `fpc1020_tee.c`, `gf3208/`) | Port ChipOne fpcore driver (source not yet found publicly — R3-02 §3 #6); stock userspace `fpsensor_fingerprint` HAL expects its ioctl ABI (`FPSENSOR_IOC_*`) |
| 4 | `SYSFS_VSM_CLASS`, `OEM_NEW_STANDARD` | Vsmart/VSM sysfs class + "FingerprintCard fingerprint driver" menu | `vsm_class_create`, `vsm_device_create/find/destroy`, `vsm_sysfs_init`; **stock source path: `drivers/misc/vsm/vsm_class.c`** | **No** | Port `drivers/misc/vsm/` (Vsmart-specific; small char/class driver) |
| 5 | `VSM_OEMINFO` | `vsm,oem-devinfo` — reads OEM info partition (`/dev/block/platform/soc/1d84000.ufshc/by-name/oeminfo`, DT `vsm,oeminfo-path`), sysfs sku/buyer_code | `vsm_devinfo_{probe,parse_dt,init,sku_show,sku_store,buyer_code_show,buyer_code_store}`, `oem_devinfo_attr_group`, `vsm,oem-devinfo` | **No** | Port (Vsmart-specific; optional for boot; userspace `oem_version` readers lose data without it) |
| 6 | `SEC_NFC`, `SEC_NFC_PRODUCT_N5`, `SEC_NFC_IF_I2C`, `SEC_NFC_GPIO_CLK`, `SEC_NFC_LDO_EN` | Samsung `sec-nfc` I2C NFC (DT `compatible="sec-nfc"`, props `sec-nfc,ven-gpio/firm-gpio/irq-gpio/ldo_en/clk_req-gpio`) | `sec_nfc_{probe,read,write,ioctl,open,close,poll,parse_dt}`, `sec_nfc_i2c_probe` | **No** (ginkgo has NXP `nq-nci.c`) | Port Samsung `sec_nfc` driver (no public SM6125 source found yet — R3-02 §3 #5); otherwise NFC dead |
| 7 | `PRESS_KEY_TRIGGER_PANIC` | Power/volume-key panic trigger char device | `trigger_panic_{init,handler,connect,disconnect,filter,toggle_support}`, `__initcall_trigger_panic_init6` | **No** | Port (small misc/char driver; optional for boot, part of ODM debug) |

Also verified absent from ginkgo source: `techpack/` (0 files), `qcacld-3.0`/`qca-wifi-host-cmn`/`fw-api` (0), `drivers/nfc/sec_nfc*`, `drivers/input/fingerprint/chipone*`, `drivers/misc/vsm*`, `drivers/input/touchscreen/nt36672*`, `touch-info.c`.

**14 [B2] symbols disabled in stock** (no port needed): `CNSS_TIMESYNC`, `DISABLE_TEMP_PROTECT`, `INPUT_ABOV`, `PWM_QCOM`, `SEC_NFC_{DEDICATED_CLK,IF_I2C_GPIO,IF_UART,PMIC_LDO,PRODUCT_N3}`, `SENSORS`, `TOUCHSCREEN_TID_OPENSHORT_TEST_STORE_RESULT`, `WT_BOOTLOADER_LOG`, `WT_BOOT_REASON`, `WT_SYSTEM`. (Stock `WT_*` / `INPUT_ABOV` were also off: no wingtech `wt_sys` or abov sar kernel driver needed.)

Consequence for bring-up: in **phase 1** (no ports yet) the kernel loses: Novatek touch + TID touch-info, ChipOne fingerprint, SEC NFC, VSM oem-info/sysfs, panic-trigger. Essential `synaptics_tcm` **is** available in-tree (just needs enabling + `wt-touch,touchscreen` of_match patch per R3-02/R3-20 — no Novatek port required if the panel's touch controller is the Synaptics one; the DT node binds both drivers in stock).

---

## 3. Android 16 / LOS 23 config state and gaps

Reference: `LineageOS/android_kernel_xiaomi_sm6125` branch **`lineage-23.2`** (head `77d2912bc00e…`; 4.14.357-openela; snapshot `agents_out/_r3_a16kern/lineage-23.2__{trinket-perf_defconfig,xiaomi-trinket.config,ginkgo.config}`). Full table in `r3_19_config_diff.txt` §7 and `_r3_kconfig/a16_table.txt`. (General Android-16 requirement research is R3-24; this is the *config state* check.)

### 3.1 Already satisfied by both juniper stock and ginkgo-perf (no change)
`ANDROID_BINDER_IPC=y`, `ANDROID_BINDER_DEVICES="binder,hwbinder,vndbinder"`, `ANDROID=y`, `BPF_SYSCALL=y`, `CGROUP_BPF=y`, `NET_CLS_BPF=y`, `NETFILTER_XT_MATCH_BPF=y`, `CGROUPS=y`, `MEMCG=y`, `MEMCG_SWAP=y`, `BLK_CGROUP=y`, `CGROUP_SCHED=y`, `FAIR_GROUP_SCHED=y`, `RT_GROUP_SCHED=y`, `CGROUP_FREEZER=y`, `CGROUP_CPUACCT=y`, `CPUSETS=y`, `SCHED_AUTOGROUP=y`, `NAMESPACES=y`, `NET_NS=y`, `SECCOMP=y`, `SECCOMP_FILTER=y`, `QUOTA=y`, `QUOTA_NETLINK_INTERFACE=y`, `QFMT_V2=y`, `OVERLAY_FS=y`, `FUSE_FS=y`, `TMPFS=y`, `TMPFS_XATTR=y`, `TMPFS_POSIX_ACL=y`, `FS_ENCRYPTION=y` (via `F2FS_FS_ENCRYPTION=y`), `F2FS_FS_ENCRYPTION=y`, `DM_VERITY=y`, `DM_VERITY_FEC=y`, `DM_DEFAULT_KEY=y`, `PFK=y`, `SCSI_UFS_QCOM_ICE=y`, `CRYPTO_DEV_QCOM_ICE=y`, `CRYPTO_QCOM_ICE`-path, `SECURITY_SELINUX=y`, `DEFAULT_SECURITY_SELINUX=y`, `SECURITY_SELINUX_DEVELOP=y`, `SECURITY_SELINUX_AVC_STATS=y`, `SECURITY_NETWORK=y`, `SECURITY_PERF_EVENTS_RESTRICT=y`, `HARDENED_USERCOPY=y`, `FORTIFY_SOURCE=y`, `RANDOMIZE_BASE=y`, `STRICT_KERNEL_RWX=y`, `IKCONFIG(_PROC)=y`, `ZRAM=y`, `ZRAM_DEDUP=y`, `ZSMALLOC=y`, `BLK_DEV_LOOP=y`, `BLK_DEV_INITRD=y`, `RD_GZIP=y`, `DEVTMPFS`-less fine (Android uses devtmpfs? `DEVTMPFS` unset in all three; init mounts it or not — same as stock/LOS), `FHANDLE` off in all three, `IPV6=y`, `NETLINK_DIAG` off in all three, `INET_DIAG=y`, `XFRM_USER=y`, `TUN=y`, `BRIDGE=y`, `NET_SCHED=y`, `IP_NF_IPTABLES=y`, `IP_NF_MANGLE=y`, `IP6_NF_IPTABLES=y`, `NETFILTER_XTABLES=y`.

### 3.2 Gaps that exist in ginkgo-q-oss Kconfig and can simply be enabled in juniper_defconfig (optional LOS-23 alignment)

| symbol | juniper/GP now | LOS 23.2 | why |
|---|---|---|---|
| `CONFIG_PSI=y` | off | **y** | pressure stall info (`kernel/sched/psi.c` + `include/linux/psi.h` **are present** in ginkgo-q-oss; CAF backport) — lmkd/Android 11+ uses /proc/pressure |
| `CONFIG_BPF_JIT=y` | off | **y** | eBPF JIT (`HAVE_EBPF_JIT=y` already) |
| `CONFIG_NET_ACT_BPF=y` | off | **y** | tc-bpf (netd) |
| `CONFIG_VETH=y` | off | **y** | tethering / netd |
| `CONFIG_USERFAULTFD=y` | off | **y** | used by some ART/GC configs |
| `CONFIG_CRYPTO_LZ4=y` | off | **y** | lz4 crypto (zram/f2fs); `ZRAM` currently only selects `CRYPTO_LZO` |
| `CONFIG_EXT4_ENCRYPTION` + `_FS_` + `_FS_ICE_` | off | (n/a — LOS uses F2FS/FBE) | **needed anyway for stock juniper parity** (see §1.3) |
| `CONFIG_IKCONFIG_PROC`, `IKCONFIG` | on | y | ok |
| `CONFIG_JOYSTICK_XPAD*`, HID gamepads, `SECURITY_NETWORK`, `SCHED_STACK_END_CHECK`, `BUG_ON_DATA_CORRUPTION`, `MODULE_SIG_SHA256` | mixed | y | not Android-16 requirements — LOS extras, skip unless needed |
| `CONFIG_STATIC_USERMODEHELPER=y` + `..._PATH=""` | off | y | LOS hardening; optional |
| `CONFIG_DEFAULT_MMAP_MIN_ADDR=32768` | 4096 | 32768 | LOS hardening; optional |

### 3.3 Android 16 / LOS 23 items **not in ginkgo-q-oss at all** (need backport from the 4.14.357 tree, or use Track-B base)

| symbol | juniper/GP | LOS 23.2 | comment |
|---|---|---|---|
| `ANDROID_BINDERFS` | absent | **y** | `drivers/android/binderfs.c` not in ginkgo-q-oss; binderfs is how Android 11+ init mounts `/dev/binderfs` — without it the device still boots on legacy `/dev/binder` (CAF binder), but LOS 23 init/user space prefer binderfs; backport from LOS 4.14.357 |
| `FS_VERITY`, `FS_VERITY_BUILTIN_SIGNATURES` | absent | **y** | fs/verity not in ginkgo-q-oss |
| `FS_ENCRYPTION_INLINE_CRYPT` | absent | **y** | inline-crypt fscrypt (ICE) — stock uses `EXT4_FS_ICE_ENCRYPTION`/`F2FS_FS_ENCRYPTION` + `PFK` path instead |
| `BLK_INLINE_ENCRYPTION`, `_FALLBACK` | absent | **y** | newer blk-crypto stack |
| `SCSI_UFS_CRYPTO`, `SCSI_UFS_CRYPTO_QTI` | absent | **y** | newer UFS crypto API (stock uses `SCSI_UFS_QCOM_ICE`/`CRYPTO_DEV_QCOM_ICE`) |
| `BPF_JIT_ALWAYS_ON` | absent | **y** | backport; `BPF_JIT` exists |
| `IKHEADERS` | absent | **y** | only for `/sys/kernel/kheaders.tar.xz`; not required |
| `EROFS_FS`, `EXFAT_FS`, `QCA_CLD_WLAN`, `WIREGUARD`, `KFENCE`, `SHADOW_CALL_STACK`, `INIT_STACK_ALL_ZERO`, `INIT_ON_ALLOC_DEFAULT_ON`, `LTO_CLANG`, `HID_*` new, `NFC_MAX32560`, `QTI_CRYPTO_*`, `MMC_CQ_HCI_CRYPTO*`, `GKI_HACKS_TO_FIX`, `DRM_CLIENT_BOOTSPLASH`, `INCREMENTAL_FS` | absent | y (LOS 23.2 defconfig) | 4.14.357-openela / GKI-era additions — not present in ginkgo-q-oss; none is boot-critical for a 4.14.117 Android-16 port; `QCA_CLD_WLAN` only matters if built in-tree (Track B) |
| `MEMFD_CREATE`, `PIDFD` | n/a | — | not Kconfig options on 4.14 (`memfd_create(2)` is unconditional; pidfd is 5.1+) |
| `USER_NS`, `PID_NS`, `UTS_NS`, `IPC_NS` | off / absent | off (`# CONFIG_PID_NS is not set`; `NAMESPACES=y` only) | same in LOS 23.2 — no gap |
| `LIRC`, `RC_DEVICES`, `IR_SPI` | off | on (via `xiaomi-trinket.config`, Xiaomi ginkgo IR) | juniper stock has no IR — leave off |

**Minimal Android-16 delta on top of the stock-parity `juniper_defconfig` (ginkgo-q-oss base):**
`CONFIG_PSI=y`, `CONFIG_BPF_JIT=y`, `CONFIG_NET_ACT_BPF=y`, `CONFIG_VETH=y`, `CONFIG_USERFAULTFD=y`, `CONFIG_CRYPTO_LZ4=y` (all defined in ginkgo-q-oss), plus optionally `CONFIG_STATIC_USERMODEHELPER=y` / `CONFIG_STATIC_USERMODEHELPER_PATH=""`; binderfs/fs-verity/inline-crypt need code backports (better taken from `LineageOS/android_kernel_xiaomi_sm6125@lineage-23.2/24.0` if going Track B).

---

## 4. Recommended `juniper_defconfig` plan

### 4.1 Base
`arch/arm64/configs/vendor/ginkgo-perf_defconfig` from `MiCode/Xiaomi_Kernel_OpenSource` `ginkgo-q-oss` @`82e7d59525bd170160d671ea76c5f8721208d857` (the release/perf defconfig; do **not** use the non-perf `ginkgo_defconfig`, it is a debug config with 95 diffs).

### 4.2 Exact change list (50 line changes) — also saved verbatim in `r3_19_config_diff.txt` §4 and `_r3_kconfig/juniper_defconfig.changes.txt`

**Enable — touch (8 lines)**
```
CONFIG_TOUCHSCREEN_SYNAPTICS_TCM=y
CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_SPI=y          # choice vs _I2C; depends SPI_MASTER=y
CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_CORE=y
CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_DEVICE=y
CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_TESTING=y
CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_RECOVERY=y
CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_ZEROFLASH=y
CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_DIAGNOSTICS=y   # _TOUCH and _REFLASH stay OFF (stock)
```
**Enable — memory hotplug / offline (7 lines; order: MEMORY_HOTPLUG first, then the rest)**
```
CONFIG_MEMORY_HOTPLUG=y                  # was "#CONFIG_MEMORY_HOTPLUG=y"
CONFIG_MEMORY_HOTPLUG_DEFAULT_ONLINE=y
CONFIG_MEMORY_HOTPLUG_MOVABLE_NODE=y     # depends QCOM_MEM_OFFLINE
CONFIG_MEMORY_HOTREMOVE=y                # deps MIGRATION=y, ARCH_ENABLE_MEMORY_HOTREMOVE=y (already y)
CONFIG_HOTPLUG_SIZE_BITS=29              # int, default 30 (was "#CONFIG_HOTPLUG_SIZE_BITS=29")
CONFIG_QCOM_MEM_OFFLINE=y
CONFIG_OVERRIDE_MEMORY_LIMIT=y           # depends QCOM_MEM_OFFLINE
# automatic (no defconfig line needed): ARCH_MEMORY_PROBE=y, MEMORY_HOTPLUG_SPARSE=y
```
**Enable — ext4 FBE/ICE (3 lines; order EXT4_ENCRYPTION → FS_ENCRYPTION → ICE; PFK=y already)**
```
CONFIG_EXT4_ENCRYPTION=y
CONFIG_EXT4_FS_ENCRYPTION=y
CONFIG_EXT4_FS_ICE_ENCRYPTION=y
```
**Enable — NFC core (1 line)**
```
CONFIG_NFC=y            # NFC_NQ stays off; SEC_NFC* = phase 2
```
**Enable — debug/perf parity (18 lines)**
```
CONFIG_CMA_DEBUGFS=y
CONFIG_SLUB_DEBUG=y                      # => SLABINFO auto y
CONFIG_PAGE_OWNER=y                      # => PAGE_EXTENSION, STACKDEPOT, STACK_HASH_ORDER_SHIFT=20 auto
CONFIG_PAGE_EXTENSION=y                  # explicit (already selected)
CONFIG_IOMMU_DEBUG=y                     # required before the next two become visible
CONFIG_IOMMU_DEBUG_TRACKING=y
CONFIG_IOMMU_TESTS=y                     # ALREADY in ginkgo-perf_defconfig; activates + selects ARM64_PTDUMP_CORE
CONFIG_ARM64_PTDUMP_CORE=y               # selected by IOMMU_TESTS (harmless explicit)
CONFIG_MSM_CAMERA_DEBUG=y
CONFIG_MSMB_CAMERA_DEBUG=y
CONFIG_CORESIGHT_CTI=y
CONFIG_CORESIGHT_TPDA=y
CONFIG_CORESIGHT_TPDM=y
CONFIG_CORESIGHT_HWEVENT=y               # depends CORESIGHT_STM=y (already y)
CONFIG_CORESIGHT_DUMMY=y
CONFIG_CORESIGHT_REMOTE_ETM=y            # depends QCOM_QMI_HELPERS=y (already y)
CONFIG_CORESIGHT_EVENT=y
CONFIG_SUSPEND_SKIP_SYNC=y               # depends SUSPEND=y, EXPERT=y (both already y)
CONFIG_LOG_BUF_SHIFT=17                  # was 21
```
**Disable ginkgo/Redmi-only (13 lines)**
```
# CONFIG_THERMAL_SWITCH is not set       # Xiaomi arch/arm64 option (was =y)
# CONFIG_BOOT_INFO is not set            # Xiaomi arch/arm64 option, default y — must be explicit
# CONFIG_CPU_FREQ_STAT is not set
# CONFIG_TASK_DELAY_ACCT is not set
# CONFIG_FINGERPRINT_FPC1020 is not set
# CONFIG_FINGERPRINT_GF3208 is not set
# CONFIG_ANT_CHECK is not set
# CONFIG_SIMTRAY_STATUS is not set
# CONFIG_TOUCHSCREEN_FTS_C3J is not set
# CONFIG_TOUCHSCREEN_NT36xxx_HOSTDL_SPI_C3J is not set
# CONFIG_TOUCHSCREEN_XIAOMI_C3J is not set
# CONFIG_BACKLIGHT_KTD3136 is not set
# CONFIG_PSTORE_LAST_KMSG is not set     # default y in ginkgo Kconfig, absent in stock juniper -> must be explicit
```
(The ready-to-use file is `agents_out/_r3_kconfig/juniper_defconfig`; diff against ginkgo-perf_defconfig is in `r3_19_config_diff.txt` §4. `CONFIG_LOCALVERSION_AUTO=y` followed by `# CONFIG_LOCALVERSION_AUTO is not set` in the base file is pre-existing; the later line wins and gives the stock value (off) — verified.)

### 4.3 Phase 2 — add when drivers are ported (17 symbols, `juniper_defconfig.phase2.txt`)
```
CONFIG_FINGERPRINT=y
CONFIG_CHIPONE_FINGERPRINT=y
CONFIG_SYSFS_VSM_CLASS=y
CONFIG_OEM_NEW_STANDARD=y
CONFIG_PRESS_KEY_TRIGGER_PANIC=y
CONFIG_VSM_OEMINFO=y
CONFIG_TOUCHSCREEN_NT36672_HOSTDL_SPI=y
CONFIG_TOUCHSCREEN_TID_SUPPORT=y
CONFIG_TOUCHSCREEN_TID_PROC_SUPPORT=y
CONFIG_TOUCHSCREEN_TID_OPENSHORT_TEST=y
CONFIG_TOUCHSCREEN_TID_LOCKDOWNINFO_SUPPORT=y
CONFIG_TOUCHSCREEN_TID_GESTURE_SUPPORT=y
CONFIG_SEC_NFC=y
CONFIG_SEC_NFC_PRODUCT_N5=y
CONFIG_SEC_NFC_IF_I2C=y
CONFIG_SEC_NFC_GPIO_CLK=y
CONFIG_SEC_NFC_LDO_EN=y
```
Adding them before the corresponding Kconfig entries exist is harmless (kconfig ignores unknown symbols), but they will only survive `olddefconfig` once the drivers/Kconfig are in the tree.

### 4.4 Mandatory build-time overrides (not part of the ginkgo↔juniper diff)
- `CONFIG_MODULE_SIG_FORCE=n` (default `scripts/config --disable MODULE_SIG_FORCE` after defconfig). Stock has `=y`; with it, any module not signed by Vsmart's key (incl. stock `audio_*.ko`/`qca_cld3_wlan.ko` and any KernelSU/out-of-tree module) is refused. Keep `MODULE_SIG=y`, `MODULE_SIG_ALL=y`, `MODULE_SIG_SHA512=y`, `MODVERSIONS=y`.
- Keep `CONFIG_LOCALVERSION="-perf"` and `LOCALVERSION_AUTO` off; build from the git checkout so `scripts/setlocalversion` yields `+` (`4.14.117-perf+`, matching stock vermagic); do **not** set the `LOCALVERSION` env var and do not build from a tarball (no `.git` ⇒ no `+`).
- Stock uses `CONFIG_LMKD`-less `ANDROID_LOW_MEMORY_KILLER=y` (same as ginkgo) — no change.

### 4.5 Order / dependencies summary
`MEMORY_HOTPLUG` → (`MEMORY_HOTPLUG_DEFAULT_ONLINE`, `MEMORY_HOTPLUG_MOVABLE_NODE` [+`QCOM_MEM_OFFLINE`], `MEMORY_HOTREMOVE`, `HOTPLUG_SIZE_BITS`, auto `ARCH_MEMORY_PROBE`/`MEMORY_HOTPLUG_SPARSE`); `QCOM_MEM_OFFLINE` → `OVERRIDE_MEMORY_LIMIT`; `EXT4_ENCRYPTION` → `EXT4_FS_ENCRYPTION` → `EXT4_FS_ICE_ENCRYPTION` (needs `PFK`); `SLUB_DEBUG` → auto `SLABINFO`; `IOMMU_DEBUG` → `IOMMU_DEBUG_TRACKING` + `IOMMU_TESTS` (→ auto `ARM64_PTDUMP_CORE`); `PAGE_OWNER` → auto `PAGE_EXTENSION`/`STACKDEPOT`/`STACK_HASH_ORDER_SHIFT=20`; `CORESIGHT` (already y) → CTI/TPDA/TPDM/HWEVENT/DUMMY/REMOTE_ETM/EVENT (+ `REMOTE_ETM_DEFAULT_ENABLE=0`); `TOUCHSCREEN_SYNAPTICS_TCM` → `_SPI` (choice) → `_CORE` → `_DEVICE/_TESTING/_RECOVERY/_ZEROFLASH/_DIAGNOSTICS`; `NFC` enables the core only (sub-stacks stay default n); `SUSPEND_SKIP_SYNC` needs `EXPERT` (already y).

---

## 5. Verification evidence (reproducible)

1. **Round-trip kconfig proof** (run in WSL Debian, sparse ginkgo-q-oss tree):
   `make O=…/_r3_kconfig/out-juniper ARCH=arm64 juniper_defconfig` (exit 0, only the expected `override: reassigning to symbol LOCALVERSION_AUTO` warning from line 5) → `out-juniper/.config` copied to `juniper.fullconfig`.
   `python -I -X utf8 agents_out/_r3_kconfig/verify_juniper.py`:
   ```
   undefined-in-tree juniper symbols skipped: 31
   differences after skipping: 0
   ```
   i.e. over all 4757 symbols that exist both in stock juniper and in ginkgo-q-oss Kconfig, the expanded `juniper_defconfig` equals the stock juniper `.config` exactly (4757/4757).
2. **Diff generation**: `python -I -X utf8 agents_out/_r3_kconfig/analyze.py; diffdetail.py ginkgo-perf.full; make_diff_file.py` → `agents_out/r3_19_config_diff.txt` (1049 lines: §1 counts, §2 normalized unified diff GP→J, §3 TP→J, §4 change list, §5 phase 2 + 31 undefined, §6 round-trip result, §7 Android-16 table, §8 LOS 23.2 delta).
3. **Symbol counts**: J 4788 (1748 on) · GP 4738 (1701 on) · TP 4750 (1719 on) · U 4774 (1731 on) · Kconfig-defined symbols in tree 18181.
4. **Stock driver evidence**: `grep` over `agents_out/_r3_drvmatrix/vmlinux_a5.nm` / `.strings.txt` (stock `vmlinux`): `nvt_*`/`NT36672A_*`, `touch_info_dev_*`, `fpsensor_*`/`[fpCoreDriver]`, `vsm_class_*`/`vsm_sysfs_init`, `vsm_devinfo_*`/`vsm,oem-devinfo`, `sec_nfc_*`/`sec-nfc`, `trigger_panic_*`; source paths `drivers/input/touchscreen/touch-info.c`, `drivers/misc/vsm/vsm_class.c`; build root `/home/vsmart/qb10_8815/workspace/JUNIPER_OPEN/android/kernel/msm-4.14/`.
5. **LOS 23.2 snapshot provenance**: `git ls-remote --heads https://github.com/LineageOS/android_kernel_xiaomi_sm6125.git` → `refs/heads/lineage-23.2 77d2912bc00e…` (also lineage-24.0 `e51dd574…`), matching the files in `_r3_a16kern/`.

---

## 6. Risks / open items

- **Touch is the critical path:** `synaptics_tcm` in-tree needs the `wt-touch,touchscreen` compatible patch (R3-02 §6 step 4; R3-20) and the DT node carries both synaptics+novatek props — if the unit's panel is bound to Novatek in stock, phase 1 has no touch until the NT36672A driver is ported.
- **17 undefined symbols**: perfect config parity is only achievable after porting those drivers/Kconfig entries; the round-trip proof covers the other 4757 symbols only.
- **Track A ABI gate** (from R3-02): after enabling these options, compare `Module.symvers` against `root/dump/Module.symvers.juniper` — configs that add exported symbols (e.g. EXT4_FS_ICE_ENCRYPTION, synaptics_tcm) could shift CRCs only if headers/structs change; these options add code but no header changes to existing exported APIs, so CRCs should stay stable (verify).
- **Do not enable** the Android-16 hardening options not in ginkgo-q-oss without backports; `ANDROID_BINDERFS`/`FS_VERITY`/`BLK_INLINE_ENCRYPTION`/`SCSI_UFS_CRYPTO` will only exist if the tree is Track B (`lineage-24.0`/`tejas101k kmain`) or those patches are cherry-picked.
- `MODULE_SIG_FORCE` must be turned off in the build script; otherwise stock vendor modules (and any KernelSU module) fail to load — the defconfig diff keeps it `=y` for fidelity, so make the override explicit in the build (`scripts/config --disable MODULE_SIG_FORCE`).
- The `✱`-marked debug options in §1.3 are stock-parity only; dropping them (SLUB_DEBUG, PAGE_OWNER, IOMMU_DEBUG/TESTS/TRACKING, CORESIGHT_*, CMA_DEBUGFS, camera debug, memory hotplug block) yields a smaller/faster release kernel at the cost of deviating from stock. Keep the **non-✱** ones (EXT4 encryption chain, synaptics_tcm, NFC, QCOM_MEM_OFFLINE, SUSPEND_SKIP_SYNC, LOG_BUF_SHIFT=17) for function parity.
