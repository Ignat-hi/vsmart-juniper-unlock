# R3-34 — Juniper-specific kernel driver port matrix

Date: 2026-12-21 (UTC). Host: Windows 11 + WSL2 Debian. Read-only; no adb, no phone, no commit/push.
Scope: map every juniper-stock-only driver / DT compatible / vendor symbol to the closest public kernel
source, rate port difficulty and priority, and give Track A / Track B guidance. Neighbouring tasks not
duplicated here: R3-02 source base, R3-19 config diff, R3-20 DTB/DTBO, R3-33 module ABI.

Scratch (own dir): `agents_out/_r3_drvmatrix/`
- `vmlinux_a5.nm` (111,396 `nm -n` lines) and `vmlinux_a5.strings.txt` (205,436 `strings -n 6` lines) from
  `root/firmware/vmlinux_a5.elf`.
- `dt_compat.py` -> `dt_compat.py.tsv` (596 file/compat rows) and `dt_compat.py.tsv.all` (389 unique
  compatible strings) extracted from `agents_out/_r3_touch/00..08.dts` + `ov0.dts` (= decompiled
  `refs/_dtb_split/*.dtb` and the DTBO overlay `dtbo_split/ov0.dtb`).
- `clones/` sparse blobless clones (ginkgo, lineage_sm6125, flop_trinket, realme5, oppo_sm6125,
  log1cs nokia_sm6125, log1cs msm-4.14, realme_atoll) and `src/` fetched single files; `clone_repos.sh`.

---

## TL;DR

1. **The juniper stock kernel = CAF msm-4.14 trinket (4.14.117-perf+) + ~8 Wingtech/Vsmart out-of-tree
   driver families + standard qcom code.** Everything standard (UFS, PMIC smb5/smb1355/smb1390, USB,
   MDSS/DSI panels, sensors SSC, WLAN/audio techpack) is untouched stock CAF and needs no driver port.
2. **Public source found for 8 of the 10 vendor driver families** (exact or family match):
   Synaptics TCM (stock trinket driver, present in ginkgo/lineage: needs only the `wt-touch,touchscreen`
   of_match entry), ChipOne fingerprint (`fpsensor_*`, a20s 4.9 / realmeC15 / moto sm6225), `sec_nfc`
   (Samsung SM8250 4.14 + Motorola PRODUCT_N5 file), Wingtech TID `touch-info.c` (flop/lineage-24.0
   4.14.357 drop-in), Wingtech `wt_sys` (realme5, disabled in stock config), Wingtech `hardware_info`/
   `boardinfo` + `proinfo`/`oem_new_partition` (realme5 `hardware_info.c`, Nokia `proinfo*.c`/
   `oem_new_partition.c` with the same `CONFIG_OEM_NEW_STANDARD`), Novatek `nt36xxx` family (ginkgo
   `nt36xxx_spi_c3j`, realme5 `NT36525B`, gto `N9-NT36525B`, oppo `NT36672A_noflash`), `aw882xx`
   (v0.1.17 and v0.2.0 public flavours), ABOV `abov_sar` (Motorola, partial - disabled in stock).
3. **NOT FOUND publicly: the `vsm` family** (`vsm_class`/`vsm_device_create`, `vsm_devinfo` +
   `vsm,oem-devinfo`, VSM charge patch `vsm,jeita-ranges`/`vsm,pcb-therm-ranges` in smb5/qg). Vsmart-private.
   It is non-boot-critical: stub the sysfs class + oeminfo reader or reverse the three pieces.
4. **Touch**: `wt-touch,touchscreen` is a Wingtech-only compatible (0 GitHub code hits; no public tree
   matches it). Stock builds **two** drivers for that node: Synaptics TCM (present in ginkgo/lineage) and
   Novatek NT36672A HOSTDL (`CONFIG_TOUCHSCREEN_NT36672_HOSTDL_SPI=y`, no public exact source). Live
   sysfs shows `synaptics_tcm_touch` bound -> patching `synaptics_tcm`'s `of_match_table` to accept
   `wt-touch,touchscreen` (one line) is the minimal boot-enabling step; the Novatek port is a merge job.
5. **`abov_sar`**: stock config `# CONFIG_INPUT_ABOV is not set`, zero abov symbols/strings in
   `vmlinux_a5.elf` -> not part of the stock kernel image (the I2C client `0-0020 abov_sar` exists in
   sysfs only because the DT node instantiates it). Closest public driver is Motorola `abov_sar.c`
   (same compatible `abov,abov_sar`), property set differs (`cap,use_channel_top/bottom` vs juniper's
   `cap,use_channel`/`cap,use_channel_ch0/ch1`/`cap,scan_period`). Skip.
6. **Recommendation: Track A** (ginkgo-q-oss 4.14.117 + stock DTB/DTBO + stock vendor modules; disable
   `MODULE_SIG_FORCE`, keep `MODVERSIONS` CRCs per R3-33). Critical path = touch (`synaptics_tcm`
   of_match patch, then `touch-info.c` drop-in), panel untouched (R3-20). Stop after: touch + touch-info
   + optional `vsm` stub. `sec_nfc`/CHIPONE fingerprint/`proinfo`/`hardware_info` are hardware/factory
   features, port in a second wave; `abov_sar`, `wt_sys`, `vsm` charge = skip.

---

## 1. Stock-only inventory (what juniper has beyond a plain SM6125 tree)

Sources: `agents_out/_r3_phone/juniper_config.txt`, `agents_out/_r3_touch/00..08.dts` + `ov0.dts`,
`vmlinux_a5.nm` / `vmlinux_a5.strings.txt`, `device_tree_extracted/hardware/sysfs_input_i2c_drm.txt`,
`agents_out/_r3_modabi/modules/` (39 vendor `.ko`).

### 1.1 Vendor DT nodes (overlay `ov0.dts` unless noted)

| Node (line in ov0.dts) | compatible / key props | stock driver evidence |
|---|---|---|
| `wt_touch@0` L2385-2420 (SPI `qupv3_se2_spi`) | `wt-touch,touchscreen`; `novatek,irq-gpio` 0x58, `novatek,reset-gpio` 0x57, `novatek,swrst-n8-addr` 0x3f0fe, `novatek,spi-rd-fast-addr` 0x3f310; `synaptics,bus-reg-name="vddl"`, `synaptics,pwr-reg-name="vddn"`, `synaptics,irq-gpio` 0x58, `synaptics,reset-gpio` 0x57, `synaptics,spi-mode` 3, `synaptics,ubl-max-freq` 0x4c4b40, `synaptics,ubl-byte-delay-us` 0x14, `synaptics,tpio-reset-gpio` 0x57; `touchpanel,rst-gpio`/`irq-gpio` | `CONFIG_TOUCHSCREEN_SYNAPTICS_TCM=y` (+`_SPI/_CORE/_DEVICE/_TESTING/_RECOVERY/_ZEROFLASH/_DIAGNOSTICS`), `CONFIG_TOUCHSCREEN_NT36672_HOSTDL_SPI=y`, `CONFIG_TOUCHSCREEN_TID_*`; `syna_tcm` 105 syms, `nvt_` 81 syms, `touch_info` 25 syms; string `wt-touch,touchscreen` x2; dmesg: `synaptics_tcm_spi spi2.0`, input `touchpanel-input` (Novatek) + `synaptics_tcm_touch` |
| `fpsensor_fp` L2052-2062 | `qcom,fingerprint-gpio`; `fp-gpio-int` 0x5c, `fp-gpio-reset` 0x5d, `vccfp-supply` L7P, irq 0x5c | `CONFIG_FINGERPRINT=y`, `CONFIG_CHIPONE_FINGERPRINT=y`, `# CONFIG_FPR_FPC is not set`; 26 `fpsensor_*` syms; `/dev/fpsensor` chown in init.target.rc ("add for chipone fingerprint") |
| `sec-nfc@27` L2134-2151 (I2C) | `sec-nfc`; `sec-nfc,ven/firm/irq/clk_req-gpio` 0x53/0x54/0x55/0x5f, `sec-nfc,ldo_en` 0x80, `sec-nfc,boot_nfc-gpio` 0x75, clk `OSC_NFC` | `CONFIG_SEC_NFC=y`, `SEC_NFC_PRODUCT_N5=y`, `SEC_NFC_IF_I2C=y`, `SEC_NFC_GPIO_CLK=y`, `SEC_NFC_LDO_EN=y`; 29 `sec_nfc*` syms |
| `aw882xx_smartpa@34` L2153-2161 (I2C) | `awinic,aw882xx_smartpa`; `reset-gpio` 0x56, `irq-gpio` 0x1a, `monitor-flag` 1, `monitor-timer-val` 0xbb8 | vendor module `audio_aw882xx.ko` (name `aw882xx_dlkm`, alias `i2c:aw882xx_smartpa`, string `aw882xx driver version %s`, `v0.1.17`); not built in (`AW88258` string in vmlinux is the Wingtech `smartpa get ic` table) |
| `abov@20` L2430-2446 (I2C `qupv3_se0_i2c`, label `AbovCapSense`) | `abov,abov_sar`; `abov,irq-gpio` 0x52; `cap,use_channel` 0x0f, `cap,use_channel_ch0` 0, `cap,use_channel_ch1` 1, `cap,scan_period` 2, `reg_array_len` 3, `reg_array_val` | `# CONFIG_INPUT_ABOV is not set`; zero abov symbols/strings in vmlinux (grep hits are `above`); sysfs only shows the DT-instantiated client `0-0020 abov_sar`; init.target.rc chowns `/sys/class/capsense/reg_ch0`; vendor `firmware/AbovCapSense.BIN` exists |
| `oeminfo` L2455-2460 (soc) | `vsm,oem-devinfo`, `vsm,oeminfo-path` = ufshc `.../by-name/oeminfo` | `CONFIG_VSM_OEMINFO=y`, `CONFIG_SYSFS_VSM_CLASS=y`; `vsm_devinfo_probe/sku_show/buyer_code_show/of_match`, `vsm_device_create/find/destroy`, `vsm_class_create`, `vsm_sysfs_init`, `vsm_gesture_show/store`, `vsm_tsp_attr_group`, `dev_attr_doubletap_enable/...`; `drivers/misc/vsm/vsm_class.c` in strings |
| battery node L1940-1954 | `qcom,oem-batt-profile-ver` 2; `vsm,temp-force-rechage` 0x1ae; `vsm,jeita-ranges` (38 cells); `vsm,pcb-therm-ranges` (36 cells) | `read_vsm_charge_setting_from_node`, `[VSM-Charge]` strings in smb5/qg; `[VSM-Charge][smblib_process_batt_thermal] TERMINATE_CHARGE` in dmesg |
| `07.dts` L784-791 (imem) | `qcom,msm-imem-wt_reset_reason_addr` @0xfe4, `qcom,msm-imem-tz_reset_reason_addr` @0x7a4 | no driver string in vmlinux (DT-only; unused because `CONFIG_WT_BOOT_REASON is not set`) |
| `07.dts` L1164-1180 | thermal `vsm-pcb-therm-adc` (`thermal-sensors = <pm6125_adc_tm_iio 0x54>`, user_space; phandle 0x29 = `adc_tm@3400`, `qcom,adc-tm5-iio`) | generic qcom adc-tm5 thermal zone (stock) |
| `07.dts` L15921-15922 | reserved-memory `wt_share_mem: wt_region@62000000` (0x100000) | no vmlinux symbol; `# CONFIG_WT_SYSTEM/WT_BOOTLOADER_LOG/WT_BOOT_REASON is not set`; `wt_smbchip` symbol is qcom QG `wt_sys=%d` (weighted sys), not Wingtech |

No `wt:boardinfo` / `proinfo` DT node exists in the split DTBs (raw-bytes scan of `refs/_dtb_split/00..08.dtb`
= False). The Wingtech `hardware_info`/`boardinfo`/`proinfo` code is in vmlinux without DT:
`wt:boardinfo` string is its `of_device_id` compatible, but the platform driver also matches by name.

### 1.2 Vendor code found in `vmlinux_a5.elf` with no obvious public name (new, beyond R3-02)

The `.rodata` block right after `drivers/misc/vsm/vsm_class.c` is the Wingtech OEM-info stack:

- `drivers/misc/hardware_info.c`: `hardwareinfo_set_prop` (exported), `hardwareinfo_ioctl`,
  `hardwareinfo_items`, `hardwareinfo_device`, `hardwareinfo_fops`, `hardwareinfo_init_module`,
  `boardinfo_probe/remove`, `show_boardinfo`, `boardinfo_driver`, `boardinfo_of_match` (`wt:boardinfo`),
  `dev_attr_boardinfo`; strings `BOARD_IDHARDWARE_ID`, `WCN3980`, `S3NRN82`, `smartpa get ic`,
  `AW88258`, `board_id=`.
- `oem_new_partition` + `proinfo` (config `CONFIG_OEM_NEW_STANDARD=y`): `oem_offset_get_new`,
  `emmc_partition_write_oem_version2`, `emmc_partition_read_oem_version2`, `ufs_partition_rw` (exported),
  strings `oem_repair_write_mmc`, `ufs_block_rw`, `ufs disk = null`, `align to 512Byte`;
  `proinfo_init/exit`, `proinfo_pdrv`, `proinfo_pdev`, `proinfo_root_dev`, `proinfo_sn_show`,
  `proinfo_sn_store`, `wt_proinfo_read`, `wt_proinfo_write`, `WT_PROINFO_build_type`, `hex_2_char`,
  `char_2_hex`, `Its not a imei format`.
- `vsm` block: see table above; strings also show `drivers/input/touchscreen/touch-info.c`,
  `vsm,oem-devinfo`, `vsm,oeminfo-path`, `vsm,jeita-ranges`, `vsm,pcb-therm-ranges`,
  `vsm,temp-force-rechage`, `[VSM-Charge-ERROR]`, `touch info interface is not ready`.

### 1.3 Things checked and confirmed NOT juniper-specific

- `fan53555`: 0 nm/strings (not needed; PMIC regulators are qcom RPMH/SPMI). `SMB1355_SLAVE_CHARGER=y`,
  `SMB1390_CHARGE_PUMP=y`: standard qcom.
- `CONFIG_SENSORS_SSC=y` + `qcom,msm-ssc-sensors`: standard qcom SSC; `drivers/sensors/sensors_ssc.c`
  exists in both ginkgo and lineage_sm6125.
- `qcom,msm-imem-*_reset_reason_addr`: only DT, no driver consumed unless `wt_sys` built.
- Panels (6 mdss_dsi_* nodes, active `dsi_td4320_tianma_vid_display`): generic mdss DSI driver in all
  bases; DTBO handling is R3-20 (keep stock).
- Vendor modules (`_r3_modabi/modules_analysis.json`): none of the 39 `.ko` imports any juniper
  vendor symbol (`vsm_*`, `touch_info_*`, `fpsensor_*`, `sec_nfc_*`, `nvt_*`, `syna_tcm_*`); only standard
  kernel + audio-to-audio symbols. So the vendor modules are independent of the built-in vendor drivers.

---

## 2. Public-source findings per driver

All GitHub search/clone checks done 2026-12-21 with `gh` (Ignat-hi). Code search covers default branches
only. Clone commits (resolved via `git log -1`):

| Clone (local) | Repo | Branch | Head commit | Kernel |
|---|---|---|---|---|
| `ginkgo` | MiCode/Xiaomi_Kernel_OpenSource | ginkgo-q-oss | `82e7d59525bd170160d671ea76c5f8721208d857` (2021-02-01) | 4.14.117 |
| `lineage_sm6125` | LineageOS/android_kernel_xiaomi_sm6125 | lineage-24.0 | `e51dd574901c25905eb8a489ec3aead9e0819af8` (2026-11-27) | 4.14.357-openela |
| `flop_trinket` | FlopKernel-Series/flop_trinket-mi_kernel | floppy-unity | `6fc28c03cbc30aa0c78f207eb25478bfc4bb5c7d` (2026-12-07) | 4.14.357-openela |
| `realme5` | realme-kernel-opensource/realme5-kernel-source | master | `9f3bb6686925d092e899c49ffcd520899ca86a55` (2019-11-08) | 4.14.98 |
| `oppo_sm6125` | oppo-source/android_kernel_oppo_sm6125 | oppo/sm6125_r_11.1 | `47e5e4fb39f820a2648c998959b9def509bdb8a3` | 4.14.180 |
| `log1cs_android_kernel_nokia_sm6125` | log1cs/android_kernel_nokia_sm6125 | default | `76da8d2` | 4.14 |
| `log1cs_msm-4.14` | log1cs/msm-4.14 | default | `fc91845` | 4.14 |
| `realme_atoll` | realme-kernel-opensource/realme_6pro_7pro_8pro_X2-AndroidR-kernel-source | master | `14ebd40` | — (no aw882xx source; dts only) |

### 2.1 Touch: `wt-touch,touchscreen` = Synaptics TCM + Novatek NT36672A HOSTDL

Stock evidence: `wt-touch,touchscreen` x2 strings and 2 `of_device_id` tables in vmlinux; symbols
`syna_tcm_spi_probe`, `syna_tcm_probe` (105 `syna_tcm` syms) and `nvt_ts_probe`, `nvt_parse_dt`,
`nvt_driver_init`, `nvt_read_pid`, `nvt_download_firmware_hw_crc`, `nvt_drm_notifier_callback`,
`nvt_ts_check_chip_ver_trim`, `nvt_extra_sysfs_init`, `nvt_glove_mode_switch`, `nvt_mode_switch`,
`nvt_selftest_open`, `nvt_flash_proc_init` (81 `nvt_` syms); nvt strings: `cmdline_fts_tp=`,
`get nova,nt36672a_fail,this is not novatek tp`, `it is not novatek TP !`, `nt36672a_`, `nt36672ah`,
`novatek_ts_fw.bin`, `NVTCapacitiveTouchScreen`, `novatek,irq-gpio`, `novatek,swrst-n8-addr`,
`novatek,spi-rd-fast-addr`, `novatek,mp-support-dt`, `novasec`/`novatsp`, `tid register failed`,
`update_tpfw`/`register update_tpfw_notif`, `novatek_plat_regulator_power_on` (vddp/vddn regulators).
Live sysfs: input1 `touchpanel-input` (Novatek input name), input3 `synaptics_tcm_touch`;
`dmesg_coldboot.txt` shows `synaptics_tcm_spi spi2.0` probing.

**Synaptics TCM**: present verbatim in `ginkgo` (`drivers/input/touchscreen/synaptics_tcm/`, 13 files,
same file set as juniper's config symbols). `synaptics_tcm_i2c.c:468` `{ .compatible = "synaptics,tcm-i2c" }`,
`synaptics_tcm_spi.c:632` `{ .compatible = "synaptics,tcm-spi" }`. Also in lineage_sm6125, realme5,
oppo_sm6125. Juniper stock vmlinux does **not** contain `synaptics,tcm-spi` (per R3-02), so the stock
driver is a Wingtech-patched copy matching `wt-touch,touchscreen`. Patch = add
`{ .compatible = "wt-touch,touchscreen" }` to the SPI `of_match_table` (the DT node already carries all
standard `synaptics,*` properties: bus-reg-name vddl, pwr-reg-name vddn, irq-gpio, reset-gpio, spi-mode 3,
byte-delay-us 0, block-delay-us 0, ubl-max-freq 0x4c4b40, ubl-byte-delay-us 0x14, tpio-reset-gpio).
Caveat: juniper's stock synaptics_tcm is likely also patched for `touch_info` (TID) and `vsm` sysfs; check
`git diff` once a candidate is built.

**Novatek `CONFIG_TOUCHSCREEN_NT36672_HOSTDL_SPI`**: no public exact source.
0 hits for `TOUCHSCREEN_NT36672_HOSTDL_SPI`, `wt-touch,touchscreen`, `update_tpfw_fb_notifier_callback`.
Closest public family:
- `ginkgo`/`lineage_sm6125`/`flop_trinket`: `drivers/input/touchscreen/nt36xxx_spi_c3j/` (11 files;
  Kconfig `TOUCHSCREEN_NT36xxx_HOSTDL_SPI_C3J`; compat `novatek,NVT-ts-spi`; `novatek,swrst-n8-addr`,
  `novatek,spi-rd-fast-addr`; 9 NT36672 references in ginkgo copy; no tid/vsm/update_tpfw/vddp).
- `realme5`: `drivers/input/touchscreen/NT36525B/` (Kconfig `TOUCHSCREEN_NT36525B`; compat
  `novatek,NVT-ts-spi`; `nvt_ts_probe`, `nvt_parse_dt`, `update_tpfw`; has touch-info integration in
  nt36xxx.c; no nt36672/vddp).
- Wingtech `N9-NT36525B/nt36xxx.c` in `mehanik6/kernel_samsung_gto` (local `_r3_kernel/gto_nt36xxx.c`;
  header `#define DTS_OF_NAME "focalteck9,fts9"`, `cmdline_fts_tp`, `not novatek tp`, vddp/vddn regulators,
  `get nova`, `tid register`; lacks update_tpfw/nt36672/`novatek_ts_fw.bin`).
- `oppo_sm6125`: `drivers/input/touchscreen/oppo_touchscreen/Novatek/NT36672A_noflash/nvt_drivers_nt36672a_noflash.c`
  (5566 lines, Kconfig `TOUCHPANEL_NOVA_NT36672A_NOFLASH`, compat `oppo,tp_noflash`, OPPO framework).
- `log1cs_android_kernel_nokia_sm6125`: `drivers/input/touchscreen/nt36xxx_spi/` (compat
  `novatek,NVT-ts-spi`); `log1cs_msm-4.14`: `drivers/input/touchscreen/nova_0flash_mmi/`.
Juniper's driver = Wingtech ODM patch of Novatek nt36xxx 4.14: `wt-touch,touchscreen` compatible,
`nt36672a`/`nt36672ah` chip ids, `novatek_ts_fw.bin` fw name, `NVTCapacitiveTouchScreen` input name,
vsm class registration (fails cleanly if vsm missing), TID touch-info (`tid register failed`),
`update_tpfw` fb notifier, open-short/MP test, vddp/vddn `novatek_plat_regulator_power_on`.
Port = merge gto/realme5 nt36xxx (Wingtech glue: cmdline_fts_tp, vddp/vddn, tid) + ginkgo c3j NT36672
tables/regs + pill from oppo `NT36672A_noflash` + re-add `update_tpfw` fb notifier and `wt-touch,touchscreen`.

**Port difficulty**: Synaptics path = trivial (1-line of_match); Novatek = needs 4.14 adaptation / merge
(days). **Priority**: Synaptics path critical for boot (panel + touch is the input device); Novatek
critical only if a juniper variant ships the Novatek panel/IC (the DTBO has nt36672a_huaxian panel too).

### 2.2 Wingtech TID `touch-info` (`CONFIG_TOUCHSCREEN_TID_*`)

Stock: 25 `touch_info_*`/`tid_*` syms (`touch_info_dev_register`, `devm_touch_info_dev_allocate`,
`devm_touch_info_dev_register`, `touch_info_dev_unregister`, `of_touch_info_dev_parse`,
`tid_gesture_is_enabled`, `touch_info_dev_init`, exported ksymtabs); config symbols
`CONFIG_TOUCHSCREEN_TID_SUPPORT`, `_PROC_SUPPORT`, `_OPENSHORT_TEST`, `_LOCKDOWNINFO_SUPPORT`,
`_GESTURE_SUPPORT` (all y; `_OPENSHORT_TEST_STORE_RESULT` not set).
Public: **exact drop-in** in `flop_trinket` and `lineage_sm6125`:
`drivers/input/touchscreen/touch-info.c` (78,426 B, identical size in both) + `include/linux/input/touch-info.h`
(12,909 B) + Kconfig symbols + Makefile `obj-$(CONFIG_TOUCHSCREEN_TID_SUPPORT) += touch-info.o`.
Also `realme5` `drivers/input/touchscreen/touch-info.c` (69,546 B, older), `LineageOS/android_kernel_samsung_sdm429`,
`AOSiP-Devices/kernel_xiaomi_laurel_sprout`, etc. Not in ginkgo.
Symbols match all 7 listed juniper symbols. **Difficulty**: trivial drop-in (already 4.14 trinket).
**Priority**: secondary (proc/sysfs touch info + gesture APIs used by the stock ROM's `tid` daemon; boot
fine without it, but the Novatek/synaptics drivers may reference `touch_info_*` — check call sites;
if undefined symbols appear, either drop the TID calls or add the file).

### 2.3 `sec_nfc` (Samsung NFC I2C, `CONFIG_SEC_NFC`, PRODUCT_N5)

Stock: 29 syms `sec_nfc_i2c_probe`, `sec_nfc_i2c_irq_clear`, `sec_nfc_irq_thread_fn`,
`sec_nfc_clk_ctl_enable/disable`, `sec_nfc_clk_irq_thread`, `sec_nfc_probe`, `__sec_nfc_remove`,
`sec_nfc_read/write/poll/ioctl/open/close/set_mode/suspend/resume`; strings `sec-nfc`,
`sec-nfc,ven-gpio`, `sec-nfc,firm-gpio`, `sec-nfc,irq-gpio`, `sec-nfc,ldo_en`, `sec-nfc,clk_req-gpio`,
`sec-nfc,boot_nfc-gpio`, `boot_nfc`, `nfc_ldo`, `nfc_ven`, `nfc_firm`, `sec_nfc_parse_dt`,
`sec_nfc is not enabled/busy`, `GPIO request is failed to boot nfc`, `The phone no nfc`,
`The phone have nfc`, `failed to allocate memory for sec_nfc_info->buf`, `sec_nfc_open/close/set_mode/read/write/poll/ioctl`.
Public (2 closest):
- `GrifoDev/SuperKernel` @TW80-Super, `drivers/nfc/sec_nfc.c` (26,514 B; local `src/samsung_sm8250_sec_nfc.c`):
  matches `sec_nfc_parse_dt`, `sec-nfc,ven-gpio`, `firm-gpio`, `irq-gpio`, `clk_req-gpio`,
  `sec_nfc_i2c_probe`, `sec_nfc_clk_ctl_enable`, `sec_nfc_clk_irq_thread`, `sec_nfc_irq_thread_fn`,
  `sec_nfc_set_mode`, `sec_nfc_poll`, "is busy", `nfc_ven`, `nfc_firm`, `failed to allocate memory for
  sec_nfc_info->buf`; no `ldo_en`/`boot_nfc`; single-file 4.14-era SM8250.
- `MotorolaMobilityLLC/motorola-kernel-modules` @android-14-release-u4ui34.8-28-1,
  `drivers/nfc/sec_nfc/sec_nfc.c` (32,444 B; local `src/moto_sec_nfc.c`): has
  `#elif defined(CONFIG_SEC_NFC_PRODUCT_N5)`, `pdata->pvdd_en = of_get_named_gpio(np, "sec-nfc,ldo_en", 0)`,
  `gpio_request(pdata->pvdd_en, "ldo_en")` -> the PRODUCT_N5 + ldo_en variant juniper uses.
- Kconfig `SEC_NFC_PRODUCT_N5`/`SEC_NFC_IF_I2C`/`SEC_NFC_GPIO_CLK`/`SEC_NFC_LDO_EN` exist in old Samsung
  trees (e.g. `jcadduono/android_kernel_samsung_universal7420` drivers/nfc/Kconfig).
Missing from both: juniper ODM additions `sec-nfc,boot_nfc-gpio` / `boot_nfc` /
"The phone no nfc"/"The phone have nfc" (small `of_get_named_gpio` + log patch, ~20 lines).
**Difficulty**: needs 4.14 API adaptation + small patch (merge Moto N5/ldo_en bits into Samsung 4.14
file, or take Moto file and backport its 5.x-isms). **Priority**: hardware feature (NFC); NOT boot-critical.
Second wave.

### 2.4 ChipOne fingerprint (`CONFIG_CHIPONE_FINGERPRINT`, `qcom,fingerprint-gpio`)

Stock: 26 `fpsensor_*` syms (`fpsensor_probe/remove/suspend/resume/fb_notifier_callback/read/write/poll/
ioctl/compat_ioctl/open/release/irq/disable_irq/hw_reset/request_named_gpio/fops/init/exit/of_match/
dev_setup/ttw_wl/fp_get_boot_mode`, `g_fpsensor`, `g_cmd_sn`); strings `[fpCoreDriver][SN=%d] `,
"Not support read opertion in TEE version" (typo), `fpsensor_get_gpio_dts_info`, `fp-gpio-int`,
`fp-gpio-reset`, `qcom,fingerprint-gpio`, ioctls `FPSENSOR_IOC_ENABLE_POWER/DISABLE_POWER/ENABLE_REPORT_BLANKON/
GET_FP_STATUS/ENABLE_SPI_CLK/DISABLE_SPI_CLK`, `fpsensor doesn't support this command(0x%x)`,
`/dev/fpsensor` (init.target.rc `#add for chipone fingerprint`).
Public: **exact family** —
- `GalaxyA20s/android_kernel_samsung_a20s` @main (4.9.227): `drivers/input/fingerprint/chipone/fpsensor_spi_tee.c`
  (22,649 B) + `.h` (2,970 B); `drivers/input/Kconfig` has `config FINGERPRINT_FPC` ... `config
  CHIPONE_FINGERPRINT`; `drivers/input/fingerprint/Makefile`: `obj-$(CONFIG_CHIPONE_FINGERPRINT) += chipone/`;
  local `src/a20s_*`. Matches all juniper `fpsensor_*` function names, compatible `qcom,fingerprint-gpio`,
  props `fp-gpio-int`, `fp-gpio-reset`, ioctl names, header macro `printk("[fpCoreDriver][SN=%d] " fmt, g_cmd_sn, ##args)`.
- `realmeC15_AndroidQ-kernel-source` @master (4.19.95): `drivers/input/oppo_fp_drivers/chipone/fpsensor_spi_tee.c`
  (24,508 B) + `.h`; `LineageOS/android_kernel_motorola_sm6225` @lineage-24.0:
  `drivers/input/misc/chipone_fps_mmi/fpsensor_spi_tee.c` (29,130 B) + `.h`.
**Difficulty**: trivial/low (4.9 -> 4.14 API adaptation minimal; file is self-contained char misc device
+ GPIO + SPI). **Priority**: hardware feature (fingerprint); NOT boot-critical. Second wave.

### 2.5 `aw882xx` smart PA (`awinic,aw882xx_smartpa`; vendor module `audio_aw882xx.ko`)

Stock: module `audio_aw882xx.ko` (desc "ASoC AW882XX Smart PA Driver", name `aw882xx_dlkm`, alias
`i2c:aw882xx_smartpa`, 70 imports all standard kernel + `snd_soc_*`), version string `v0.1.17`,
strings `aw_cali_attr_init`, `aw_cali_misc_init`, `aw_cali_get_f0/get_re`, `aw_cali_status_read`,
`aw_cali_range_read`, `cali_f0`, `f0_show`, `re_show`, `start_cali_re`, `aw-cali-mode`,
`aw882xx_file_unlocked_ioctl`, `aw882xx_cali_operation`, `aw882xx_monitor_timer_func`,
`monitor-flag`, `monitor-timer-val`, `reset-gpio`, `irq-gpio`,
`/mnt/vendor/persist/audio/aw_cali.bin`. DT node: reset-gpio, irq-gpio, monitor-flag, monitor-timer-val=0xbb8.
Public:
- **v0.1.17 single-file** (matches version + monitor-timer-val): `LineageOS/android_kernel_motorola_sm6225`
  @lineage-24.0 `techpack/audio/asoc/codecs/awinic/aw882xx.c` (3,548 lines; local `src/aw882xx_moto_sm6225.c`);
  same v0.1.17 in sm8250/sm7325/sm7250/moto dubai/sm6115/OnePlusOSS sm7250. Has `monitor-timer-val`,
  `aw882xx_monitor_timer_func`, `aw882xx_smartpa`; it lacks the split `awinic_cali.c`/
  `awinic_monitor.c` and `aw-cali-mode` (strings 0 vs module 2).
- **v0.2.0 split-file** (matches file layout/cali split): `realme-kernel-opensource/realmeX2pro-X3-AndroidR-kernel-source`
  @master `audio-kernel/4.0/asoc/codecs/aw882xx/{aw882xx.c,awinic_cali.c,awinic_monitor.c,...}` (local
  `src/aw882xx_realmeX2pro/`); v0.2.0 also in `classified/android_kernel_oneplus_sm8150`. Has
  `aw_cali_attr_init`, `aw_cali_misc_init`, `f0_show`, `re_show`, `aw-cali-mode`, but not
  `monitor-timer-val`/`aw882xx_monitor_timer_func`.
- Stock module = hybrid: v0.1.17 version + split cali/monitor layout + `aw-cali-mode` + timer monitor.
  No exact public snapshot found; either flavour builds and binds the same DT node. `audio_aw882xx.ko`
  depends "" (its `snd_soc_*` symbols come from the built-in audio techpack).
**Difficulty**: Track A keep stock `.ko` (zero work; module ABI per R3-33). Track B build from public
source inside techpack/audio (low-medium: Kbuild is present, the realmeX2pro Kbuild already has
`CONFIG_ARCH_TRINKET` branch). **Priority**: audio (smart PA); NOT boot-critical. Track A: keep module.

### 2.6 `abov_sar` (`abov,abov_sar`) — disabled in stock

Stock: `# CONFIG_INPUT_ABOV is not set`; vmlinux has no abov symbols/strings (0 after excluding
`above`); `/sys/bus/i2c/devices/0-0020 abov_sar` exists from DT; init.target.rc chowns
`/sys/class/capsense/reg_ch0` (harmless if absent); vendor `firmware/AbovCapSense.BIN` exists.
Public: `omnirom/android_kernel_motorola_msm8996` @android-8.1 `drivers/input/misc/abov_sar.c` (39,493 B)
+ `.h`; `#define DRIVER_NAME "abov_sar"`, `{ .compatible = "abov," DRIVER_NAME }` (= `abov,abov_sar`),
`capsense` class (12 refs, `CLASS_ATTR(reset/enable/reg)`), parses `reg_array_len`/`reg_array_val`,
`cap,use_channel_top`, `cap,use_channel_bottom`. Missing vs juniper DT: `cap,use_channel`,
`cap,use_channel_ch0/ch1`, `cap,scan_period` (and `abov_sar_probe` vs juniper symbol names; 0 code-search
hits for `cap,use_channel_ch0` in driver files, 0 for `abov_sar scan_period`).
**Difficulty**: needs adaptation (capability map + channel/period parsing from DT), but **not built in
stock** -> zero priority. **Priority**: none/cosmetic (skip).

### 2.7 `vsm` family (vsm_class / vsm_devinfo / VSM charge) — NOT FOUND

Stock: `CONFIG_SYSFS_VSM_CLASS=y`, `CONFIG_VSM_OEMINFO=y`, `CONFIG_OEM_NEW_STANDARD=y`; symbols
`vsm_device_create/find/destroy` (exported), `vsm_class_create`, `vsm_sysfs_init/remove`,
`vsm_gesture_show/store`, `vsm_tsp_attr_group`, `dev_attr_doubletap_enable/get_fw_ver_ic/get_fw_ver_bin/get_ic_name`
(sysfs `/sys/class/vsm/tsp/*`), `vsm_devinfo_probe/sku_show/buyer_code_show/store/of_match/init` +
`vsm,oem-devinfo`/`vsm,oeminfo-path` (oeminfo UFS partition) and the charger patch
`read_vsm_charge_setting_from_node` reading `vsm,temp-force-rechage`/`vsm,jeita-ranges`/
`vsm,pcb-therm-ranges` inside the qcom smb5/qg driver, strings `[VSM-Charge]`, `[VSM-Charge-ERROR]`,
`[VSM-Charge][smblib_process_batt_thermal] TERMINATE_CHARGE`; source paths in strings
`drivers/misc/vsm/vsm_class.c`, `drivers/input/touchscreen/touch-info.c`.
GitHub: 0 hits for `vsm_device_create`, `vsm_class_create`, `vsm_devinfo_probe`,
`read_vsm_charge_setting_from_node`, `vsm,jeita-ranges`, `VSM-Charge`, `vsm,oem-devinfo` (searches run
before the outage; all empty). Vsmart-private.
Workaround if needed:
- `vsm_class`: write a minimal `drivers/misc/vsm/vsm_class.c` replacement exposing
  `/sys/class/vsm/` device create/find/destroy (exported API) + the tsp attributes any ROM init reads
  (init.target.rc chowns `/sys/class/vsm/tsp/*`; missing attributes are harmless). The touch drivers call
  `vsm_device_create` only if they include the vsm headers — check after port; stub if needed.
- `vsm_devinfo`: read `/dev/block/by-name/oeminfo` and expose `sku`/`buyer_code` in sysfs via
  `compatible = "vsm,oem-devinfo"` + `vsm,oeminfo-path`; format of oeminfo partition can be dumped from
  the phone (R3-20/other tasks) or reverse the strings (`vsm_devinfo_sku_show`, `buyer_code`).
- VSM charge: drop the DT props (default qcom batt thermal profile applies; charging works), or reverse
  `read_vsm_charge_setting_from_node` (the two range tables are in the DT: 38 + 36 cells, 6-cell tuples).
**Difficulty**: must reverse-engineer or write minimal replacements. **Priority**: cosmetic/non-blocking
(sysfs and charge thermal tuning); boot works without it. `vsm_charge` = thermal profile (safe default
without it); `vsm_devinfo` = factory info display; `vsm/tsp` = gesture/doubletap sysfs.

### 2.8 Wingtech `hardware_info`/`boardinfo`/`proinfo`/`oem_new_partition` (CONFIG_OEM_NEW_STANDARD)

Stock: see section 1.2; config `CONFIG_OEM_NEW_STANDARD=y`; no DT node in split DTBs; UFS variant
(`ufs_partition_rw`) and `proinfo_sn_show/store`, `proinfo_pdrv`/`proinfo_pdev`/`proinfo_root_dev`.
Public:
- `realme5` `drivers/misc/hardware_info.c` (391 lines) + `include/linux/hardware_info.h` (106 lines):
  `boardinfo_of_match = { .compatible = "wt:boardinfo" }`, `boardinfo_probe/remove`, `show_boardinfo`,
  `hardwareinfo_set_prop` (10), `hardwareinfo_ioctl`, `hardwareinfo_items`; Makefile
  `obj-$(CONFIG_ODM_WT_EDIT) += hardware_info.o`. Also in OnePlusOSS sm7225/sm6350, realme C11/C12/C15,
  AOSPA laurel_sprout (all lack proinfo).
- `HMD-OSS-Archive/android_kernel_nokia_4.2` `drivers/misc/`: `oem_new_partition.c` (131 lines: exact
  `oem_offset_get_new`, `emmc_partition_write_oem_version2`, `emmc_partition_read_oem_version2`,
  `oem_repair_write_mmc`, `SIZE_4K`), `oem_new_partition.h`, `proinfo_new.c` (1040 lines: `wt_proinfo_read/write`,
  `WT_PROINFO_build_type`, `hex_2_char`, `proinfo_*` attributes), `proinfo.c` (651 lines); Makefile line 69
  `obj-$(CONFIG_OEM_NEW_STANDARD) += proinfo_new.o oem_new_partition.o`; Kconfig `config OEM_NEW_STANDARD`.
  Same files in ASKSAP/android_kernel_nokia_kona, trautamaki sdm439, etc. Nokia is eMMC; the UFS variant
  (`ufs_partition_rw`, `ufs_block_rw`, "ufs disk = null") exists in `Eddie07/android_kernel_tb128fu`
  `drivers/wingtech/partition_rw.c` (and Roynas Lenovo tb128fu).
- `proinfo_sn_show/store` + `proinfo_pdrv` platform driver variant: 0 code-search hits outside Nokia
  (`proinfo_sn` hits are in Nokia `proinfo.c`/`oem_new_partition.h` — same names); act on that.
**Difficulty**: needs 4.14 adaptation/merge (piece together realme5 hardware_info.c + Nokia
proinfo_new.c/oem_new_partition.c + UFS partition_rw). **Priority**: low (factory/SN/IMEI-writing
interfaces + `hw_info`/`board_id` sysfs; boot does not need it; `boardinfo` string `wt:boardinfo` appears
in DT only via no node, so it probes by platform name).

### 2.9 `wt_sys` / `wt_share_mem` / `wt_boot_reason` (realme5, disabled)

Stock: config all "is not set"; no symbols; only DT (`wt_region@62000000`, `wt_share_mem`, imem
`wt_reset_reason_addr@fe4`).
Public: `realme5` `drivers/wt_sys/` (`wt_system_main.c`, `wt_bootloader_log/wt_bootloader_log_save.c`
compatible `wt_share_mem`, `wt_boot_reason/wt_boot_reason.c`, `wt_reset_reason_addr`) + Kconfig
(`WT_SYSTEM`, `WT_BOOTLOADER_LOG`, `WT_BOOT_REASON`); realme5i (not cloned; same vendor family).
**Difficulty**: trivial drop-in if desired (4.14.98). **Priority**: none in stock (disabled). Skip.

### 2.10 Standard qcom pieces (no port needed)

`qcom,qpnp-smb5`, `smb1355` slave, `smb1390` charge pump, `qcom,qg` battery (`wt_smbchip` = QG weighted
sys string), `qcom,msm-ssc-sensors` (`drivers/sensors/sensors_ssc.c`), UFS (`ufshcd`), RPMh/SPMI
regulators, TLMM pinctrl, USB, MDSS/DSI + 6 panel DT nodes (DTBO, keep stock), WLAN/audio (vendor
modules, R3-33). `fan53555` = 0. All exist in ginkgo-q-oss / lineage-24.0 at the same 4.14 API level.

---

## 3. Port matrix (master table)

Legend: **Stock** = built-in (`=y`) or vendor module (`.ko`) in the stock firmware. **Difficulty**:
`drop-in` = copy file(s)+Kconfig+Makefile, compiles on 4.14 as-is; `adapt` = needs 4.14 API / glue merge
or small patches; `reverse` = must reverse-engineer or write from downstream. **Priority**:
`boot` = needed for display/touch boot on juniper; `hw` = hardware feature (NFC/fingerprint/audio/sensors);
`cosmetic` = sysfs / factory info / charge tuning.

| # | Driver / feature | DT compatible (or config) | Function | Stock | Closest public source (repo @branch: path) | Difficulty | Priority |
|---|---|---|---|---|---|---|---|
| 1 | Synaptics TCM touch (`syna_tcm_*`) | `wt-touch,touchscreen` (+ `synaptics,*` props); `CONFIG_TOUCHSCREEN_SYNAPTICS_TCM*` | touch/pen input on SPI2 | built-in | ginkgo @ginkgo-q-oss: `drivers/input/touchscreen/synaptics_tcm/` (of_match `synaptics,tcm-spi` at synaptics_tcm_spi.c:632); also lineage_sm6125, realme5, oppo_sm6125 | drop-in (add 1 line `{ .compatible = "wt-touch,touchscreen" }`; check stock Wingtech extras: touch_info/vsm calls) | **boot** |
| 2 | Novatek NT36672A HOSTDL SPI (`nvt_*`) | `wt-touch,touchscreen` (+ `novatek,swrst-n8-addr` 0x3f0fe, `novatek,spi-rd-fast-addr` 0x3f310); `CONFIG_TOUCHSCREEN_NT36672_HOSTDL_SPI` | second touch IC / same node | built-in | no exact; family: ginkgo: `drivers/input/touchscreen/nt36xxx_spi_c3j/`; realme5: `drivers/input/touchscreen/NT36525B/`; mehanik6/kernel_samsung_gto: `N9-NT36525B/nt36xxx.c` (`_r3_kernel/gto_nt36xxx.c`); oppo_sm6125: `.../Novatek/NT36672A_noflash/nvt_drivers_nt36672a_noflash.c`; log1cs nokia: `nt36xxx_spi/` | adapt (merge Wingtech glue + NT36672 tables + vsm/tid hooks) | **boot** only if Novatek IC variant; else hw |
| 3 | Wingtech TID touch-info (`touch_info_*`, `tid_*`) | `CONFIG_TOUCHSCREEN_TID_SUPPORT/_PROC_SUPPORT/_OPENSHORT_TEST/_LOCKDOWNINFO_SUPPORT/_GESTURE_SUPPORT` | proc/sysfs touch info, gesture gate, openshort hook | built-in | flop_trinket @floppy-unity and lineage_sm6125 @lineage-24.0: `drivers/input/touchscreen/touch-info.c` (78,426 B) + `include/linux/input/touch-info.h`; older: realme5 same path (69,546 B) | drop-in | hw (touch-adjacent; add with #1/#2) |
| 4 | ChipOne fingerprint (`fpsensor_*`) | `qcom,fingerprint-gpio` (+ `fp-gpio-int`, `fp-gpio-reset`, `vccfp-supply` L7P); `CONFIG_FINGERPRINT=y` + `CONFIG_CHIPONE_FINGERPRINT=y` | fingerprint TEE SPI driver, `/dev/fpsensor` | built-in | GalaxyA20s/android_kernel_samsung_a20s @main: `drivers/input/fingerprint/chipone/fpsensor_spi_tee.c/.h` (+ `config CHIPONE_FINGERPRINT`); realmeC15_AndroidQ-kernel-source @master: `drivers/input/oppo_fp_drivers/chipone/fpsensor_spi_tee.c`; LineageOS/android_kernel_motorola_sm6225 @lineage-24.0: `drivers/input/misc/chipone_fps_mmi/fpsensor_spi_tee.c` | adapt (trivial 4.9->4.14) | hw |
| 5 | Samsung NFC (`sec_nfc_*`) | `sec-nfc` (+ `sec-nfc,ven/firm/irq/clk_req-gpio`, `sec-nfc,ldo_en`, `sec-nfc,boot_nfc-gpio`); `CONFIG_SEC_NFC=y`, `SEC_NFC_PRODUCT_N5=y`, `SEC_NFC_IF_I2C`, `SEC_NFC_GPIO_CLK`, `SEC_NFC_LDO_EN` | NFC I2C transport + clock/irq handling, misc device `sec_nfc` | built-in | GrifoDev/SuperKernel @TW80-Super: `drivers/nfc/sec_nfc.c` (4.14-era); MotorolaMobilityLLC/motorola-kernel-modules @android-14-release-u4ui34.8-28-1: `drivers/nfc/sec_nfc/sec_nfc.c` (PRODUCT_N5 + `sec-nfc,ldo_en`) | adapt (merge: Samsung 4.14 base + Moto N5/ldo_en + add `boot_nfc-gpio`/`boot_nfc` ~20 lines) | hw |
| 6 | Awinic AW882xx smart PA | `awinic,aw882xx_smartpa` (+ reset-gpio, irq-gpio, monitor-flag, monitor-timer-val); vendor module `audio_aw882xx.ko` | speaker smart amp (I2C + ASoC codec), calibration sysfs | **module** (`audio_aw882xx.ko`, v0.1.17) | v0.1.17: LineageOS/android_kernel_motorola_sm6225 @lineage-24.0: `techpack/audio/asoc/codecs/awinic/aw882xx.c`; v0.2.0 split: realme-kernel-opensource/realmeX2pro-X3-AndroidR-kernel-source @master: `audio-kernel/4.0/asoc/codecs/aw882xx/` | Track A: none (keep .ko). Track B: adapt (parse src, build in techpack) | hw (audio) |
| 7 | ABOV SAR (`abov_sar`) | `abov,abov_sar` (+ `abov,irq-gpio`, `cap,use_channel`, `cap,use_channel_ch0/ch1`, `cap,scan_period`, `reg_array_len/val`); `# CONFIG_INPUT_ABOV is not set` | capacitive SAR/proximity | **not built** | omnirom/android_kernel_motorola_msm8996 @android-8.1: `drivers/input/misc/abov_sar.c/.h` (compatible `abov,abov_sar`, class `capsense`; props `cap,use_channel_top/bottom` differ) | adapt (property parser mismatch); not needed | none (cosmetic) |
| 8 | VSM class (`vsm_class`, `vsm_device_*`, `vsm_tsp_*`) | `CONFIG_SYSFS_VSM_CLASS=y`; `/sys/class/vsm/...` | Vsmart sysfs class + touch sysfs attrs (doubletap, fw ver) | built-in | **NOT FOUND** (Vsmart-private; 0 hits) | reverse / minimal stub | cosmetic |
| 9 | VSM OEM info (`vsm_devinfo`) | `vsm,oem-devinfo` + `vsm,oeminfo-path`; `CONFIG_VSM_OEMINFO=y` | read oeminfo UFS partition -> sku/buyer_code sysfs | built-in | **NOT FOUND** | reverse / write minimal reader | cosmetic |
| 10 | VSM charge patch (`read_vsm_charge_setting_from_node`) | `vsm,temp-force-rechage`, `vsm,jeita-ranges`, `vsm,pcb-therm-ranges`, `qcom,oem-batt-profile-ver` | JEITA/thermal charging limits in smb5/qg | built-in patch | **NOT FOUND** | reverse or drop DT props (defaults) | cosmetic (charging works with qcom defaults) |
| 11 | Wingtech `hardware_info`/`boardinfo` | `wt:boardinfo` (no DT node in split DTBs) | `hardwareinfo_set_prop`, boardinfo/smartpa/board_id sysfs, factory info | built-in | realme5 @master: `drivers/misc/hardware_info.c` + `include/linux/hardware_info.h` (also realme C11/C15, OnePlusOSS sm7225, laurel_sprout) | adapt | cosmetic/hw-factory |
| 12 | Wingtech `proinfo` + `oem_new_partition` | `CONFIG_OEM_NEW_STANDARD=y` | `wt_proinfo_read/write`, `proinfo_sn_show/store`, `oem_offset_get_new`, `emmc_partition_*_oem_version2`, `ufs_partition_rw` | built-in | HMD-OSS-Archive/android_kernel_nokia_4.2: `drivers/misc/{proinfo_new.c,proinfo.c,oem_new_partition.c,oem_new_partition.h}` + Kconfig `OEM_NEW_STANDARD` + Makefile L69; UFS part: Eddie07/android_kernel_tb128fu: `drivers/wingtech/partition_rw.c` | adapt (merge + UFS) | cosmetic/hw-factory |
| 13 | Wingtech `wt_sys` / `wt_share_mem` / `wt_boot_reason` | `wt_share_mem`, `wt_region@62000000`, `qcom,msm-imem-wt_reset_reason_addr`; all 3 CONFIGs "not set" | bootloader logs / reset reason / share mem | **not built** | realme5 @master: `drivers/wt_sys/` (`wt_system_main.c`, `wt_bootloader_log/`, `wt_boot_reason/`) | drop-in if wanted | none |
| 14 | Standard qcom platform: smb5/smb1355/smb1390/qg, SSC sensors, UFS, USB, MDSS+panels, RPMh/SPMI, TLMM | many (`qcom,*`) | platform | built-in | present in ginkgo / lineage_sm6125 (same 4.14) | none | boot (already there) |

Notes to the table:
- Row 2 and row 1 bind the same DT node (`wt-touch,touchscreen`); stock registers two drivers for it,
  only one binds at runtime. Live sysfs shows Synaptics TCM bound. If the target device's panel/touch
  variant is the Novatek one, row 2 is boot-critical too; if it is TD4320+Synaptics (active cmdline
  `dsi_td4320_tianma_vid_display`), row 1 alone suffices. R3-20 can settle which panel/IC pairs exist.
- Row 3: `touch-info.c` exports `touch_info_*`; the juniper touch drivers (`nvt_*`, `syna_tcm`) may call
  `touch_info_dev_register` etc. If the ported Synaptics TCM from ginkgo lacks those calls, adding
  `touch-info.c` is harmless (dead code, own /proc and sysfs nodes) — add it for user-space compatibility.
- `vsm` (`vsm_class`) symbols are called by the stock Novatek/synaptics drivers (`novasec`/`novatsp`
  strings are the vsm class names; "Failed to create sec class" messages). If the ported touch driver
  keeps those calls, `vsm_device_create/find/destroy` must exist (exported) -> minimal stub required
  (create class `vsm`, device nodes `tsp`, attrs). Otherwise drop the calls in the ported touch driver.

---

## 4. Recommendation

### Track A (recommended): ginkgo-q-oss 4.14.117 + stock DTB/DTBO + stock vendor modules

Base: `MiCode/Xiaomi_Kernel_OpenSource` `ginkgo-q-oss` @`82e7d595` (same 4.14.117 sublevel, same CAF
tag family, has `synaptics_tcm`; R3-02). Stock `config.gz` as baseline (R3-19), `MODVERSIONS=y`,
`CONFIG_MODULE_SIG_FORCE` off (R3-33 checks CRCs against `Module.symvers.juniper`). Keep stock
`dtbo.img` (R3-20).

Critical path (in order; stop as soon as the device boots to UI):
1. **Base boots**: ginkgo-q-oss + stock config (no driver changes). Verify display (DTBO panel), UFS root
   mount, PMIC/regulators, USB, storage. All standard CAF — nothing to port.
2. **Touch (boot-critical)**: patch `synaptics_tcm_spi.c` of_match += `wt-touch,touchscreen`
   (and check the SPI driver's pinctrl/props expectations vs the DT node: irq/reset gpio, vddl/vddn
   regulators, spi-mode 3). If the driver probes but the panel/IC pair is Novatek, go to step 2b.
   2b. **Novatek port (only if needed for the shipped touch IC)**: merge `gto_nt36xxx.c` (Wingtech glue:
   `cmdline_fts_tp`, `novatek_plat_regulator_power_on`, tid) + ginkgo `nt36xxx_spi_c3j` NT36672 tables +
   realme5/oppo pieces (`update_tpfw` fb notifier, `nt36672a`/`nt36672ah` id, `novatek_ts_fw.bin`,
   `NVTCapacitiveTouchScreen`), compatible `wt-touch,touchscreen`. Add Kconfig symbol
   `TOUCHSCREEN_NT36672_HOSTDL_SPI` so the stock config line stays valid.
3. **touch-info.c**: copy `drivers/input/touchscreen/touch-info.c` + `include/linux/input/touch-info.h`
   + Kconfig symbols from `lineage_sm6125`/`flop_trinket` (drop-in); wire into Makefile. Needed if the
   ported touch driver calls `touch_info_*`; otherwise optional.
4. **vsm stub** (only if something fails to compile/link or user-space init complains): minimal
   `vsm_class.c` with `vsm_device_create/find/destroy`, `vsm_class_create`, empty attr group. Do not
   chase vsm_devinfo/VSM charge for boot.
5. **Second wave (hardware features, not boot)**: CHIPONE `fpsensor_spi_tee.c` from a20s (produces
   `/dev/fpsensor`); `sec_nfc` merged file; `hardware_info.c`/`proinfo`/`oem_new_partition` only if
   factory/diag tooling is required; `wt_sys` if bootloader logs wanted.
6. **Do not port** for Track A: `audio_aw882xx` (keep stock `.ko`; R3-33 ABI), techpack audio, qcacld
   (stock modules), `abov_sar` (not built in stock), `fan53555` (absent), panel driver (stock DTBO).
   Where to stop: touch (Synaptics path) + touch-info is the minimal set; everything else is optional.

### Track B (full source port, only if lineage-24.0 4.14.357 base is chosen)

Base: `LineageOS/android_kernel_xiaomi_sm6125` `lineage-24.0` @`e51dd574` (4.14.357-openela; has
in-tree `techpack/audio`, `qcacld-3.0`, `synaptics_tcm/` and `touch-info.c` — all verified in the
local clone; see R3-02 for the base catalogue). Vendor modules will NOT load (vermagic 4.14.357 vs
4.14.117, CRC symbol table changes; R3-33) -> audio/WLAN/sensors must be built in-tree from the
lineage tree.
Critical path (order):
1. Base + stock config converted (R3-19); DTB/DTBO decision (R3-20).
2. Touch: `synaptics_tcm` of_match `wt-touch,touchscreen` (+ stock extras: touch_info/vsm hooks) or
   Novatek port (row 2).
3. touch-info.c is already in lineage_sm6125 (verify Kconfig symbols enabled).
4. Panel (stock DTBO), UFS, PMIC, USB, storage: standard 4.14.357 (verify regressions; R3-20/R3-33).
5. Audio: in-tree `techpack/audio` (lineage trinket machine) + `audio_aw882xx` from realmeX2pro v0.2.0
   (or sm6225 v0.1.17); DT node already present; `aw882xx_dlkm` no longer needed.
6. WLAN: in-tree `qcacld-3.0` + `qca-wifi-host-cmn` (lineage); `qca_cld3_wlan.ko` rebuilt.
7. Second wave same as Track A rows 4, 5, 11, 12 (chipone, sec_nfc, hardware_info, proinfo).
Where to stop: touch + audio + WLAN are the must-verify; vsm/abov/wt_sys can stay unported.

### Comparison summary

| | Track A (ginkgo-q-oss) | Track B (lineage-24.0) |
|---|---|---|
| Kernel | 4.14.117 (matches stock sublevel) | 4.14.357 (newer security) |
| Vendor modules | stock `.ko` kept (CRC/vermagic match via MODVERSIONS + SIG_FORCE off) | cannot load; rebuild audio/WLAN in-tree |
| Driver work | touch of_match + touch-info + optional stub | same drivers + techpack/machine + qcacld bring-up |
| Boot risk | low (same config/ABI as stock) | medium (new base, in-tree audio/WLAN) |
| Missing vsm | stub needed if touch keeps vsm calls | same |

---

## 5. Evidence commands (reproducible)

```bash
# 1. vmlinux symbols/strings (WSL, from workspace root)
wsl.exe -d Debian -u root -- bash -s <<'EOF'
cd .../vsmart
nm -n root/firmware/vmlinux_a5.elf > agents_out/_r3_drvmatrix/vmlinux_a5.nm
strings -n 6 root/firmware/vmlinux_a5.elf > agents_out/_r3_drvmatrix/vmlinux_a5.strings.txt
EOF
grep -c 'nvt_' vmlinux_a5.nm            # 81
grep -c 'syna_tcm' vmlinux_a5.nm        # 105
grep -c 'touch_info' vmlinux_a5.nm      # 25
grep -c 'sec_nfc' vmlinux_a5.nm         # 29
grep -c 'fpsensor' vmlinux_a5.nm        # 26
grep -i 'vsm_' vmlinux_a5.nm | wc -l    # 22
grep -ci abov vmlinux_a5.nm             # 3 -> all ida_get_new_above (no abov driver)
grep -i 'aw882\|awinic' vmlinux_a5.strings.txt   # 1 -> AW88258 (hardware_info smartpa ic table)
grep -i 'wt_share\|wt_sys\|wt_boot' vmlinux_a5.strings.txt  # 2 -> QG vehicle wt_sys=%d only

# 2. DT compatibles
python -I -X utf8 agents_out/_r3_drvmatrix/dt_compat.py agents_out/_r3_touch/0*.dts agents_out/_r3_touch/ov0.dts
# -> dt_compat.py.tsv (596 rows), dt_compat.py.tsv.all (389 unique)
# non-qcom vendor entries: abov,abov_sar | awinic,aw882xx_smartpa | sec-nfc | vsm,oem-devinfo |
#                         wt-touch,touchscreen | wt_share_mem | (hdmi/snps/etc. standard)

# 3. Stock config
grep -E 'TOUCHSCREEN|SEC_NFC|FINGERPRINT|CHIPONE|INPUT_ABOV|WT_SYSTEM|WT_BOOT|VSM|OEM_NEW|TID_' \
     agents_out/_r3_phone/juniper_config.txt

# 4. GitHub searches (examples actually run; gh CLI)
gh search code 'AW882XX_VERSION "v0.1.17"' --limit 10 --json repository,path
gh search code 'wt-touch,touchscreen' --limit 10          # []
gh search code 'TOUCHSCREEN_NT36672_HOSTDL_SPI'           # []
gh search code 'wt:boardinfo' --limit 10 --json repository,path
gh search code 'wt_proinfo_read' --limit 10 --json repository,path
gh search code 'oem_repair_write_mmc' --limit 10 --json repository,path
gh search code 'ufs_partition_rw' --limit 10 --json repository,path
gh search code 'cap,use_channel_ch0' --limit 15           # DTS only (no driver)
gh search code 'proinfo_sn_show' ; 'proinfo_sn' ; 'proinfo_pdrv'   # Nokia proinfo*.c only
# fetch single files:
gh api repos/<r>/contents/<path>?ref=<branch> --jq .content | base64 -d > src/...
```

Local sources of truth copied into `agents_out/_r3_drvmatrix/src/`: `a20s_fpsensor_spi_tee.c/.h`,
`a20s_Kconfig_fp`, `a20s_Makefile_fp`, `realmeC15_fpsensor_spi_tee.c/.h`, `moto_sm6225_fpsensor_spi_tee.c/.h`,
`samsung_sm8250_sec_nfc.c`, `moto_sec_nfc.c`, `moto_abov_sar.c/.h`, `realme5_nt36xxx.c/.h`,
`realme5_nt_Kconfig`, `realme5_touch-info.c`, `aw882xx_realmeX2pro/` (9 files),
`aw882xx_moto_sm6225.c`, `nokia_proinfo/{proinfo.c,proinfo_new.c,oem_new_partition.c,oem_new_partition.h,Makefile,Kconfig}`,
`hi_*.c` (hardware_info.c from OnePlusOSS sm7225, realme C11/C15, laurel_sprout).

---

## 6. Open items / caveats

- **Kernel 4.14.357 API drift** for the fetched files: `fpsensor_spi_tee.c` (a20s 4.9) and `sec_nfc.c`
  (SM8250 4.14 + moto) were read for symbol/property match, NOT compiled. Expect small fixes (e.g.
  `get_user_pages`, `timer_setup`, `of_find_i2c_device_by_node` signatures, `kbuf` APIs, `misc_register`
  usage unchanged).
- `aw882xx` stock module is a hybrid version not present verbatim in any indexed repo; do not assume
  byte-for-byte equality of the public v0.1.17/v0.2.0 with stock. Track A avoids the question.
- `vsm` is the only true NOT FOUND family; strings show three separate pieces (`vsm_class.c`,
  `vsm_devinfo`, smb5/qg charge patch). Reverse cost is small only for the class stub; the charge patch
  is optional (DT `vsm,jeita-ranges` can be ignored).
- `abov_sar`: no driver in stock image; do not spend time on it unless the SAR input is required
  (then port Motorola `abov_sar.c` + add `cap,use_channel`/`cap,scan_period` parsing).
- `proinfo_sn_show/store` exact variant not found; Nokia `proinfo*` + realme5 `hardware_info.c` cover
  the same functionality (Wingtech ODM family) and the `CONFIG_OEM_NEW_STANDARD` symbol name matches.
- R3-33 (module ABI) is authoritative for whether stock vendor modules load on the rebuilt kernel;
  this report only records that no vendor module imports any of the vendor built-in symbols.


