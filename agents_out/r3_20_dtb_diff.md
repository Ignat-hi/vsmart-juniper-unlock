# R3-20 — Juniper (Vsmart Joy 4) DTB vs ginkgo-q-oss trinket DTS: structural diff, juniper DT values, DTS build plan, stock-DTB option

Date: 2026-12-21. Host-only (no adb / no phone). Scratch: `agents_out/_r3_dtb/`.
Brief: `agents_out/_r3_prompts/R3_20.txt`.

---

## 0. Bottom line

1. **The stock "juniper DTB" is two blobs, not one.**
   - **Base** `refs/_dtb_split/07.dtb` (336,057 B, sha256 `360c8521…`): the generic **trinket base**, root
     `model = "Qualcomm Technologies, Inc. TRINKET SoC"`, `compatible = "qcom,trinket"`,
     `qcom,msm-id = <0x18a 0x10000>` (394, 0x10000), `qcom,board-id = <0 0>`,
     `qcom,pmic-name = "pm6125 + pmi632"`, contains `__symbols__` (1,049 labels, built with `-@`).
     It is **not** the QRD tree.
   - **Overlay** `device_tree_juniper/prebuilt/dtbo.img` → one FDT of 117,904 B (dtbo table entry 0,
     id 0, rev 0): `model = "QRD"`, `compatible = "qcom,trinket-qrd", "qcom,trinket", "qcom,qrd"`,
     `qcom,msm-id = <394 0>`, `qcom,board-id = <11 0>`, **41 fragments**. This overlay carries the
     juniper/QRD hardware description (panels incl. td4320 tianma, `wt_touch@0`, abov SAR,
     `fpsensor_fp`, `sec-nfc@27`, `aw882xx_smartpa@34`, 5 cameras, `fenghua_4900mAH` battery,
     `smb1355@c`, sdhc, keys, `oeminfo` …).
   - At boot the bootloader picks base index 7 (`androidboot.dtb_idx=7`), applies dtbo entry 0
     (`androidboot.dtbo_idx=0`) via overlay fixups against the base's `__symbols__`; the live
     `/proc/device-tree` is the merged result (model "QRD", compatible `qcom,trinket-qrd,…`).
   - The brief's statement "07.dtb root compatible qcom,trinket-qrd … model QRD" is imprecise:
     those strings exist only in the overlay; 07.dtb itself is the plain base.
2. **ginkgo-q-oss has no ginkgo.dts.** MiCode/Xiaomi_Kernel_OpenSource, branch `ginkgo-q-oss`,
   HEAD `82e7d59`, kernel 4.14.117. Trinket base = `trinket.dts` → `trinket.dtsi` (3,190 lines);
   QRD overlay = `trinket-qrd-overlay.dts` → `trinket-qrd.dtsi` (393 lines, 39 fragments, 24 targets),
   built with `CONFIG_BUILD_ARM64_DT_OVERLAY=y` (`dtbo-$(CONFIG_ARCH_TRINKET)`, `…-overlay.dtbo-base := trinket.dtb`).
3. **Diff scale** (after phandle normalisation):
   - base: stock 2,279 nodes vs ginkgo 2,219 → 128 stock-only, 68 ginkgo-only, **47 changed nodes**
     (560 more differed only in phandle values, skipped).
   - overlay: 24 stock targets vs 22 ginkgo; stock-only targets `qupv3_se2_spi` (touch),
     `qupv3_se0_i2c` (SAR), one local-label fragment; ginkgo-only `qupv3_se2_i2c` (touch).
4. **Juniper hardware absent from ginkgo sources** (DTS + drivers): td4320 tianma panel + supply;
   SPI touch `wt_touch@0` with `compatible = "wt-touch,touchscreen"` (a Wingtech node carrying both
   `synaptics,*` and `novatek,*` props); abov SAR; `fpsensor_fp` (`qcom,fingerprint-gpio`, pm8008 L7P);
   `sec-nfc@27`; `aw882xx_smartpa@34`; `qcom,smb1355@c`; `fenghua_4900mAH` battery profile;
   5 cameras vs ginkgo's 3; `oeminfo`; plus base-level deltas (reserved-memory, regulators, thermal,
   fuses, SPI2 pinctrl, qusb init seq, …).
5. **Recommendation.** First bring-up = custom kernel + **stock DTB blobs** (boot.img dtb field is a
   plain concatenation of 9 FDTs = 512,494 B; dtbo is a separate stock image; mkbootimg v2 `--dtb`
   takes the blob unchanged). This decouples kernel bring-up from DT authoring. In parallel build the
   juniper DTS in the ginkgo tree in the stock architecture (`trinket-juniper` base +
   `trinket-juniper-overlay.dts`) using the values in §4. Until the source DTS is verified, keep the
   stock `prebuilt/dtb/` + `prebuilt/dtbo.img` (what the device tree already uses).
6. **Kernel-side caveat, either DT route:** stock DT names only `wt-touch,touchscreen` while ginkgo's
   `synaptics_tcm_spi` matches `synaptics,tcm-spi`; and the ginkgo tree contains no driver for
   `abov,abov_sar`, `awinic,aw882xx_smartpa`, `sec-nfc`, `qcom,fingerprint-gpio`. Those are kernel
   patches (or DT compatibles) — see §5.4. Details are owned by R3-08 (touch), R3-07 (display), R3-34
   (driver matrix).

---

## 1. Inputs, tooling, evidence

| artifact | size (B) | sha256 (first 16 hex) | note |
|---|---|---|---|
| `refs/_dtb_split/00..08.dtb` | 54743 / 33269 / 4065 / 46749 / 5306 / 4753 / 27379 / **336057** / 173 | identical to `device_tree_juniper/prebuilt/dtb/*` | split of the boot.img dtb field |
| boot.img dtb field | **512,494** | `1fd9acf560d9fcee…` | concat 00..08 in order, byte-equal (verified) |
| `root/firmware/boot.img` | 67,108,864 | — | full boot partition dump |
| `device_tree_juniper/prebuilt/dtbo.img` | 117,968 | `79b1fa6a6b89c9d9…` | 1 dtbo entry |
| overlay FDT (dtbo entry 0 payload) | 117,904 | `bd53e016758ad44d…` | FDT magic d00dfeed |
| `ginkgo-src/` | 70,110 files in git tree (`ginkgo_tree.json`) | HEAD `82e7d59` | sparse: `arch/arm64/boot/dts/qcom`, `include/dt-bindings`, `include/uapi/linux` |

**boot.img header (v2) parsed:** magic `ANDROID!`; kernel_size 11,394,799 (Image.gz); kernel_addr
0x8000; ramdisk_size 809,598; ramdisk_addr 0x1000000; second_size 0; tags_addr 0x100; page_size 4096;
header_version 2; os_version 0x1400014c (Android 10, 2020-12); header_size 1660; dtb_size 512,494;
dtb_addr 0x1f00000; dtb starts at page-aligned offset 12,210,176; recovery_dtbo_size 0.

**dtbo table (big-endian):** magic 0xd7b7ab1e; total 117,968; header_size 32; entry_size 32;
count 1; entries_offset 32; page_size 4096; version 0. Entry 0: dt_size 117,904; dt_offset 0x40;
id 0; rev 0; custom[4] = 0.

**Method / caveat.** `fdt_tool.py` (FDT parser, path/prop dump, phandle-normalised semdiff),
`overlay_report.py` (fragment targets via `__fixups__` + `__symbols__`), `compare_overlays.py`,
`dump_frags.py`; WSL scripts `split_check.sh`, `dtbo_check.sh`, `merge_check.sh`, `merge_test.sh`;
`build/` holds trinket.dtb / trinket-qrd.dtb / trinket-qrd-overlay.dtbo built from ginkgo source
with dtc 1.8.1; `split_dts/` holds decompiled `00..08.dts`, `dtbo_0.dts`, extracted `dtbo_0.dtbo`.
`fdtoverlay` (1.8.1) rejects both the stock base+overlay pair and a recompiled overlay with
`FDT_ERR_BADOVERLAY`, so the merged juniper tree could not be produced on the host; diffs are
therefore base↔base and overlay↔overlay-by-target-label. One stock fragment (`fragment@15`) has no
base target: its `target = <&cdc_pri_mi2s_gpios>` is a label defined **inside the overlay itself**
(`fragment@16` / `msm_cdc_pinctrl_pri`); it just sets `status = "ok"`.

---

## 2. How the stock DT is assembled at boot (basis for §5)

- **boot.img dtb field = DTB table.** 512,494 B = concatenation of 9 FDTs. Index 0–6 are unrelated
  Qualcomm reference boards (apq8016-sbc, apq8096-db820c, ipq8074-hk01, msm8916-mtp,
  bullhead/msm8992, angler/msm8994, msm8996-mtp). Index 7 = trinket base
  (`qcom,msm-id <394 0x10000>`, `qcom,board-id <0 0>`, i.e. the generic fallback that matches this
  board). Index 8 = 173-B blob (`qcom,rtic-id = <1>`, MP_DATA; Qualcomm metadata, not a board DT).
  ABL matches SoC/board and reports `androidboot.dtb_idx=7` in `/proc/cmdline`.
- **dtbo partition**: Android DT table with exactly 1 entry (id 0, rev 0) = trinket QRD overlay
  (`qcom,msm-id <394 0>`, `qcom,board-id <11 0>`). ABL applies entry `androidboot.dtbo_idx=0` to the
  base: `target = <&label>` phandles are resolved through `__fixups__` + the base's `__symbols__`
  (and `__local_fixups__` for local phandles).
- **Live evidence** (`agents_out/_r3_phone/juniper_proc.txt`, recovery coldboot log):
  `ro.boot.dtb_idx=7`, `ro.boot.dtbo_idx=0`, `/proc/device-tree` model "QRD", compatible
  `qcom,trinket-qrd`, `qcom,trinket`, `qcom,qrd`; `msm_drm.dsi_display0=dsi_td4320_tianma_vid_display:`;
  `androidboot.board_id=K89441BA1_BLK`, `hwversion=MP1.0`, `veritymode=enforcing`.
- **Device-tree build side** (`device_tree_juniper/BoardConfig.mk`):
  `BOARD_PREBUILT_DTBIMAGE_DIR := prebuilt/dtb`, `BOARD_PREBUILT_DTBOIMAGE := prebuilt/dtbo.img`,
  `BOARD_INCLUDE_DTB_IN_BOOTIMG := true`, `BOARD_INCLUDE_RECOVERY_DTBO := true`,
  `BOARD_KERNEL_SEPARATED_DTBO := true`, `BOARD_BOOTIMG_HEADER_VERSION := 2`,
  `BOARD_DTB_OFFSET := 0x01f00000`, `BOARD_KERNEL_BASE := 0`, offsets 0x8000 / 0x1000000 / 0x100,
  pagesize 4096, cmdline `console=ttyMSM0,115200n8 androidboot.hardware=qcom … earlycon=msm_geni_serial,0x4a90000 loop.max_part=7 cgroup.memory=nokmem,nosocket buildvariant=user`
  (the `androidboot.*` args come from ABL, not the DT).

---

## 3. Deliverable 1 — Structural diff

### 3.1 Base: stock `07.dtb` vs ginkgo `trinket.dtb` (built from `trinket.dts`)

Node counts 2,279 (stock) / 2,219 (ginkgo). After phandle normalisation: 128 stock-only, 68
ginkgo-only, 47 nodes with changed properties.

**Stock-only base nodes**

| area | nodes |
|---|---|
| reserved-memory | `gpu_region@57115000`, `ipa_gsi_region@57110000`, `ips_fw_region@57100000`, `ramoops@62100000`, `wt_region@62000000` |
| pinctrl states | `abov_int_pin` / `abov_int_default`, `cam_sensor_front2_*`, `cam_sensor_front_custom1_*`, `cam_sensor_mclk3_*`, `cam_sensor_rear1_standby_*`, `cam_sensor_rear_custom1_*`, `cam_sensor_rear_standby_*`, dmic01/23 clk/data pins, `pri_i2s_sck_ws` (nested data0/data1), `qupv3_se2_spi_cs_active` / `_cs_sleep`, `qupv3_se2_spi_miso_active` / `_miso_sleep`, `spkr_1_sd_n`, `wsa_swr_clk_pin`, `wsa_swr_data_pin` |
| audio | `msm-dai-q6-hdmi_ms`, `msm-dai-q6-proxy-rx`, `msm-dai-q6-proxy-tx`, `msm-pcm-pcie` |
| imem / fuses | imem `tz_reset_reason_addr@7a4`, `wt_reset_reason_addr@fe4`; `secbootfuse@0x1B40458`; `snfuse@0x1B46134` |
| thermal | `vsm-pcb-therm-adc` (+ trips, active-config0) |
| `__symbols__` | whole node (stock compiled with `-@`) |

**Ginkgo-only base nodes**

| area | nodes |
|---|---|
| reserved-memory | `gpu_region@57515000`, `ipa_gsi_region@57510000`, `ips_fw_region@57500000`, `ramoops@61600000` (0x400000) |
| i2c@4a84000 | `fsa4480@43` |
| pinctrl | `ant-check-pin`; `cam_sensor_rear4_active/suspend`; `fpc_reset_int`, `cam_sel_on`, `cam_sel_off`, `cam_sensor_mclk3_active/suspend`; `msm_gpio_92`, `msm_gpio_93`, `msm_gpio_93_output_high`; `pri_i2s_data0`, `pri_i2s_data1` |
| thermal/pmic | `backlight_therm` (pm6125 `adc_tm@3400`, `pinctrl@c000`, `vadc@3100`, thermal-zones) |
| pmic | `qcom,pon_3`; `qcom,flashlight_0` (pmi632 `leds@d300`) |
| fuses | `snfuse@0xA4128` |
| thermal | `quiet-therm-step` cooling-maps `battery_lvl0..3`, trips `batt-trip0..3` |

**Changed base nodes (stock → ginkgo; meaningful ones; full list `base_semdiff.txt`)**

| node / prop | stock | ginkgo |
|---|---|---|
| aliases | no `spi0`; `spi2 = /soc/spi@4a88000` | `spi0 = /soc/spi@4c8c000` |
| firmware/android/vbmeta `parts` | `vbmeta,boot,recovery,system,vendor,dtbo` | `vbmeta,boot,system,vendor,dtbo,recovery` |
| reserved-memory `disp_rdump_region@5c000000` | size 0xf00000 | 0x1000000 |
| reserved-memory `pil_adsp_region@55300000` | size 0x1e00000 | 0x2200000 |
| soc `i2c@4a80000` | status "ok" | "disabled" |
| `cam_sensor_rear3_*` pins | gpio 24 | gpio 45 |
| `cam_sensor_rear_*` pins | gpio 123 | gpio 48 |
| `qupv3_se2_spi_active` | gpio7, gpio8 (output-low, function qup02) | gpio6,7,8,9 (sleep bias-pull-up vs bias-disable) |
| `qupv3_se5_spi` pins | gpio22,23,24,25 | gpio22,23,25 |
| `qupv3_se8_spi_sleep` | bias-disable / output-low | bias-pull-down |
| `mdss_mdp@5e00000` | `qcom,sde-mixer-stage-base-layer` present | absent |
| `sm6150_snd` | no `fsa4480-i2c-handle`; 54 asoc-cpu entries | 53 (adds `fsa4480-i2c-handle`) |
| `rpm-regulator-ldoa14` / `regulator-l14` | `regulator-always-on` absent | present |
| `regulator-l9` | `regulator-always-on` present | absent |
| pm6125 `adc_tm@3400` io-channels | 4 (2 ch) | 6 (3 ch, +backlight_therm) |
| pm6125 `pon_1` `qcom,s1-timer` | 0x2810 | 0x1180 |
| pm6125 `vadc@3100` pinctrl-0 | 2 states | 3 states |
| pmi632@2 `qcom,qpnp-smb5` (base) | lacks chg-term-current-ma, chg-term-src, fcc-max-ua, fv-max-uv, sw-jeita-enable, thermal-mitigation, usb-icl-ua, dc-icl-ua, sw_skin_thermal io-channel (all in overlay instead) | present in base |
| pmi632@2 `qpnp,qg` (base) | lacks hold-soc-while-full, linearize-soc, qg-iterm-ma, qg-vadc, s3-entry/exit-ibat-ua, vbatt-cutoff-mv (overlay) | in base |
| pmi632@3 `qcom,pwms@b300` `qcom,lut-patterns` | 0, 0, 0, 0xe… | 0x32, 0x32, 0x31… |
| pmi632@3 `qcom,vibrator@5700` `vib-ldo-volt-uv` | 0x2dc6c0 | 0x325aa0 |
| `qusb@1613000` | no `qcom,qusb-phy-init-seq-no-panel` | present |
| `spi@4a88000` pinctrl-0/1 | 3 states | 1 |
| thermal `quiet-therm-step` modem-trip0..3 | 0x13880 / 0x14820 / 0x157c0 / 0x16760 (80/84/88/92 °C) | 0xb3b0 / 0xbb80 / 0xc350 / 0xcb20 (46/48/50/52 °C) |

Base `/chosen/bootargs` (both): `rcupdate.rcu_expedited=1 rcu_nocbs=0-7`.
Stock base aliases: serial0, sdhc1, sdhc2, ufshc1, swr0, swr1, swr2, spi2.

**Memory map.** `/memory` reg is 0 0 0 0 in DT (bootloader fills it). reserved-memory:

| region | stock addr / size | ginkgo addr / size |
|---|---|---|
| camera_region@4ab00000 | 0x4ab00000 / 0x500000 | same |
| cdsp_regions@53500000 | 0x1e00000 | same |
| cdsp_sec_regions@5f800000 | 0x1e00000 | same |
| cont_splash_region@5c000000 | 0xf00000 | same |
| dfps_data_region@5cf00000 | 0x100000 | same |
| disp_rdump_region@5c000000 | 0xf00000 | 0x1000000 |
| gpu_region | 0x57115000 / 0x2000 | 0x57515000 / 0x2000 |
| hyp_region@45700000 | 0x600000 | same |
| ipa_gsi_region | 0x57110000 / 0x5000 | 0x57510000 / 0x5000 |
| ips_fw_region | 0x57100000 / 0x10000 | 0x57500000 / 0x10000 |
| modem_region@4b000000 | 0x7e00000 | same |
| pil_adsp_region@55300000 | 0x1e00000 | 0x2200000 |
| pil_video_region@52e00000 | 0x500000 | same |
| qseecom_region@5e400000 | 0x1400000 | same |
| ramoops | 0x62100000 / 0x100000 | 0x61600000 / 0x400000 |
| removed_region@46200000 | 0x2d00000 | same |
| sec_apps_region@45fff000 | 0x1000 | same |
| smem@46000000 | 0x200000 | same |
| wlan_msa_region@53300000 | 0x200000 | same |
| wt_region@62000000 | 0x62000000 / 0x100000 | — (absent) |
| xbl_aop_mem@45e00000 | 0x140000 | same |

### 3.2 Overlay: stock `dtbo_0` (41 fragments) vs ginkgo `trinket-qrd-overlay.dtbo` (39 fragments)

Target sets: 24 stock vs 22 ginkgo. Stock-only: `qupv3_se2_spi`, `qupv3_se0_i2c`,
`<unresolved>` (local label `cdc_pri_mi2s_gpios`). Ginkgo-only: `qupv3_se2_i2c`.
Full per-target node/prop dump: `overlay_cmp.txt`; raw dumps `stock_overlay_dump.txt`,
`ginkgo_overlay_dump.txt`.

**Stock overlay fragment map (41)**

| frag | target | content |
|---|---|---|
| 0 | &thermal_zones | cooling-maps: pmi632-tz trip0_bat/trip1_bat (cdev `pmi632_charger`, states 0xfffffffd/0xfffffffe); pm6125-tz trip0_cpu0..7, trip1_cpu1..7 (CPU0..7); pmi632-bcl-lvl0..2; soc cooling-maps soc_cpu0..7 (0–5 state 0xfffffff9, 6/7 0xfffffffe). Ginkgo identical except soc_cpu6/7 absent. |
| 1 | &mdss_mdp | `#cooling-cells = <2>` |
| 2,3 | &mdss_mdp | `qcom,mdss_dsi_td4330_truly_cmd` / `_video` (stock adds panel-mode-switch, TE props, video↔cmd switch commands, wr-mem, ulps) |
| 4 | &mdss_mdp | `qcom,mdss_dsi_sim_video` (stock adds bl_ctrl_dcs, panel-supply-entries, platform-reset-gpio 90) |
| 5,6 | &mdss_mdp | `qcom,mdss_dsi_hx83112a_truly_video`, `qcom,mdss_dsi_nt36672_truly_video` |
| 7 | &soc | `dsi_panel_pwr_supply_td4320` |
| 8 | &mdss_mdp | **`qcom,mdss_dsi_td4320_tianma_video`** (juniper panel, §4.2) |
| 9 | &soc | `dsi_panel_pwr_supply_nt36672a` |
| 10 | &mdss_mdp | `qcom,mdss_dsi_nt36672a_huaxian_video` |
| 11 | &soc | `dsi_panel_pwr_supply`, `dsi_panel_pwr_supply_no_labibb`, `dsi_panel_pwr_supply_labibb_amoled`, `qcom,dsi-display@0..6`, `qcom,dsi-display`, `qcom,wb-display@0` |
| 12 | &mdss_mdp | `connectors = <0x12 0x13>` (wb-display, dsi-display) |
| 13 | &bolero | tx-macro@0a460000, rx-macro@0a440000, va-macro@0a4a0000, `wcd937x-codec` (micbias1–3 = 0x960 = 2400 mV; ginkgo 0xa8c = 2700 mV) |
| 14 | &sm6150_snd | audio card §4.6 |
| 15 | local label `cdc_pri_mi2s_gpios` | `status = "ok"` (benign) |
| 16 | &soc | `msm_cdc_pinctrl_pri`, `rx_swr_clk_data_pinctrl`, `tx_swr_clk_data_pinctrl`, `wsa_spkr_en1_pinctrl`, `msm_cdc_pinctrl@120`, va/rx/tx core+npl clk, `wcd9xxx-irq` (gpio 110), `tasha_rst_gpio`, `audio_ext_clk_native` (gpio 112), `audio_ext_clk` (pm6125_gpios 1), `dbu1` |
| 17 | &slim_aud | `tasha_codec` (status disabled, micbias 1800 mV, supplies dbu1) |
| 18 | &soc | `qcom,camera-flash@0` — 1 flash-source / torch-source / switch-source → pmi632 flash0/torch0/switch0 (ginkgo has 2) |
| 19 | &cci | cameras §4.7 |
| 20 | &qupv3_se1_i2c | `qcom,smb1355@c`: reg 0xc; interrupts <130>; periph-map 0x10 0x12 0x13 0x16; pinctrl smb_int_default; `qcom,revid@100`; `qcom,smb1355-charger@1000` (parallel-mode, disable-ctm, hw-die-temp-mitigation); `chgr@1000`; `chgr-misc@1600` (same as ginkgo, phandles only differ) |
| 21 | &soc | `qcom,battery-data` (batt-id-range-pct 15; `qcom,fenghua_4900mAH` …), `fpsensor_fp` |
| 22 | &tlmm | `fp_int_default` (gpio92 mux gpio, config gpio92 bias-disable) |
| 23 | &pmi632_qg | battery-data, qg-iterm-ma 300, hold-soc-while-full, linearize-soc, qg-use-s7-ocv, s3-entry-ibat-ua 18000, s3-exit-ibat-ua 38000, tcss-enable |
| 24 | &pmi632_charger | §4.8 |
| 25 | &qupv3_se1_i2c | `sec-nfc@27`, `aw882xx_smartpa@34` §4.4 |
| 26 | &sdhc_1 | vdd <&pm6125_l24> 2.95 V 570 mA; vdd-io <&pm6125_l11> 1.8 V always-on lpm-sup 325 mA; pinctrl sdc1_*_on/off; status ok |
| 27 | &sdhc_2 | vdd <&pm6125_l22> 2.95 V 800 mA; vdd-io <&pm6125_l5> 1.8–2.95 V 22 mA; pinctrl sdc2_*; cd-gpios <&tlmm 98 0>; status ok |
| 28 | &pmi632_gpios | smb_en (gpio2 func1 output-enable), pmi632_sense (gpio7,8 bias-high-impedance bias-disable), pmi632_ctm (gpio1 bias-high-impedance bias-disable) |
| 29 | &pm6125_gpios | key_vol_up_default (gpio5, input-enable, bias-pull-up, power-source 0) |
| 30 | &soc | `gpio_keys`: vol_up label volume_up, <&pm6125_gpios 5 1>, KEY_VOLUMEUP (0x73), can-disable, debounce 15, wakeup |
| 31 | &tlmm | `smb_int_default` (gpio130 func gpio, bias-pull-up, input-enable) |
| 32,33 | &ufsphy_mem, &ufshc_mem | identical to ginkgo `trinket-qrd.dtsi` |
| 34 | &pmi632_vadc | bat_therm lut-index 0; bat_therm_30k lut-index **1**; bat_therm_400k lut-index 0 (ginkgo all 0) |
| 35 | &usb0 | extcon <&pmi632_charger>, <&eud> |
| 36 | &pm6125_pwm | status ok |
| 37 | &qusb_phy0 | `qcom,qusb-phy-init-seq` (differs from ginkgo, e.g. 0x93 vs 0xc3) |
| 38 | &qupv3_se2_spi | `wt_touch@0` (stock only) §4.3 |
| 39 | &qupv3_se0_i2c | `abov@20` (stock only) §4.4 |
| 40 | &soc | `oeminfo` §4.9 |

**Ginkgo-only overlay content** (for contrast): `qupv3_se2_i2c` → `synaptics_tcm@20`; on
qupv3_se1_i2c `max98927@3a` (reset gpio 27) and `tas2562@4c` (reset 27, irq 132); `fpc1020`
(compatible `fpc,fpc1020`, irq 92, rst 93, supplies pm6125_l9, enable-on-boot); `dsi-display@0..7`
(td4330 vid/cmd, sim, hx83112a, nt36672, nt36672a_tianma, ft8719_huaxing, nt36672a_shenchao) with
active `dsi_td4330_truly_vid_display`; panels ft8719_huaxing, nt36672a_shenchao, nt36672a_tianma;
battery profiles `ascent_3450mah`, `mlp356477_2800mah`; `wsa_core_clk`, `wsa_npl_clk`;
second &sm6150_snd fragment; &qusb_phy0 fragment.

**Changed props on shared targets (stock → ginkgo)** (verbatim in `overlay_cmp.txt`):
- &bolero: `wcd937x-codec` micbias 0x960 → 0xa8c.
- &pmi632_charger: auto-recharge-vbat-mv, chg-term-current-ma, chg-term-src, fcc-max-ua, fv-max-uv,
  otg-cl-ua, usb-icl-ua, qg-iterm-ma only stock; flash-disable-soc (10) and hw-die-temp-mitigation
  only ginkgo; connector-internal-pull-kohm 30 vs 100; sec-charger-config 0 vs 2;
  thermal-mitigation <3000000 2350000 1900000 1500000 1000000 500000> vs
  <4200000 3500000 3000000 2500000 2000000 1500000 1000000 500000>.
- &pmi632_qg: qg-iterm-ma 300 vs 100; s3-entry/exit-ibat-ua, tcss-enable only stock.
- &pmi632_vadc: bat_therm_30k lut-index 1 vs 0.
- &qusb_phy0: init seq.
- &sm6150_snd: audio-routing 656 vs 608 B; model `trinket-idp-snd-card` vs `trinket-qrd-snd-card`;
  `ext-disp-audio-rx`, `msm-mi2s-master` 5 ones, `msm-micbias1/2-ext-cap`, `pri-mi2s-gpios`,
  `wsa-max-devs 0` only stock; `gnd-swh` 0 vs 1; `wsa-aux-dev-prefix` only ginkgo.
- &soc / &mdss_mdp / &cci / &thermal_zones / &tlmm: as above.

### 3.3 Per-subsystem matrix (deliverable 1 answer)

| subsystem | juniper stock (base + overlay) | ginkgo-q-oss source | verdict |
|---|---|---|---|
| **Touch** | `qupv3_se2_spi` (spi@4a88000) → `wt_touch@0`, compatible **`wt-touch,touchscreen`**, reg 0, irq <88 0x2008>, spi-max-frequency 9.6 MHz, vddl/vddn = lcdb_ldo_vreg / lcdb_ncp_vreg, pinctrl pmx_ts_active/suspend/release, both `novatek,*` and `synaptics,*` props. Pins: SPI2 gpio6 MISO, 7 clk, 8 mosi, 9 CS; INT gpio88, RST gpio87. | `qupv3_se2_i2c` → `synaptics_tcm@20` (`synaptics,tcm-i2c`), irq 88, reset 87. Drivers exist: `synaptics_tcm_spi.c` (`synaptics,tcm-spi`), `synaptics_tcm_i2c.c` (in tree). | Juniper node on SPI bus; needs `synaptics,tcm-spi` compatible (or kernel of_match addition). See R3-08. |
| **Panel** | `qcom,mdss_dsi_td4320_tianma_video` 1080×2340@60 + `dsi_panel_pwr_supply_td4320` + `dsi_td4320_tianma_vid_display` (dsi-display@5); ESD reg_read check. | No td4320. Other panels: td4330 truly cmd/video, sim, hx83112a, nt36672 truly, nt36672a tianma/shenchao, ft8719 huaxing; active display `dsi_td4330_truly_vid_display`. | Need td4320 panel + supply + display entry. See R3-07. |
| **Display core** | mdss_mdp@5e00000 (stock has `qcom,sde-mixer-stage-base-layer`, absent ginkgo), connectors 0x12 0x13; mdss_dsi0@5e94000; mdss_dsi_phy0@5e94400; wb-display@0 | same nodes | base ok; take stock props |
| **UFS** | ufshc@4804000, ufsphy_mem@4807000 — overlay frags identical | same | no diff |
| **PMIC / GPIO / regulators** | pm6125@1, pmi632@2, pmi632@3, pm6125_gpios, pmi632_gpios; L9 always-on (stock base) vs L14 always-on (ginkgo); adc_tm 2 ch vs 3 ch; pon_1 s1-timer 0x2810 vs 0x1180; pwms lut-patterns; vibrator LDO 0x2dc6c0 vs 0x325aa0 | same nodes, values differ | take stock values |
| **Charger** | pmi632 `qcom,qpnp-smb5` with stock overlay props §4.8; `qcom,smb1355@c` parallel charger on qupv3_se1_i2c; dpdm-supply qusb_phy0; usb0 extcon | smb5 fewer props in overlay (some in base); smb1355 same; sec-charger-config 2; flash-disable-soc 10; hw-die-temp-mitigation; 8-step thermal-mitigation | take stock overlay values + smb1355 nodes |
| **Fuel gauge / battery** | qpnp,qg + `qcom,fenghua_4900mAH` (battery-type `K89441_qrd_fenghua_4V4_4920mAh`) | ascent_3450mah, mlp356477_2800mah | copy fenghua profile |
| **Fingerprint** | `fpsensor_fp` compatible **`qcom,fingerprint-gpio`**, interrupts <92 0>, fp-gpio-int <&tlmm 92 0>, fp-gpio-reset <&tlmm 93 0>, vccfp-supply <&L7P> (pm8008@9 l7), pinctrl fp_int_default | `fpc1020` (`fpc,fpc1020`), irq 92, rst 93, supplies pm6125_l9, enable-on-boot; drivers fpc1020_tee.c, gf3208/, fpr_FingerprintCard/ | No `qcom,fingerprint-gpio` driver in ginkgo tree → port / adapt. |
| **Sensors** | `abov@20` compatible `abov,abov_sar` on qupv3_se0_i2c; irq gpio82 pull-up; cap,use_channel 0xf; cap,scan_period 2; reg_array_len 3 | none (no SAR, no accel/als nodes in QRD overlay) | port driver or drop |
| **I2C / SPI buses** | se0 (4a80000) enabled + abov@20 (ginkgo base disables it); se1 (4a84000) pm8008@8/@9, smb1355@c, sec-nfc@27, aw882xx@34; se2 SPI (4a88000) wt_touch@0; se2 i2c disabled | se1: pm8008, smb1355, max98927@3a, tas2562@4c; se2 i2c: synaptics_tcm@20; se0 disabled | need juniper nodes |
| **Camera** | 5 cameras: @0 (rear main, pos 0, csiphy/csid 1, mclk0=34, rst0=123, custom1=124, standby0=126, mount 90); @1 (front, pos 0x100, csiphy/csid 0, mclk1=35, rst1=46, standby1=48, mount 90); @2 (pos 1, csiphy/csid 2, mclk2=36, rst2=42, custom1=21); @3 (pos 0x100, mode 0, csiphy/csid 2, mclk3=44, rst3=41, custom1=21); @4 (pos 0x100, mode 1, csiphy/csid 0, mclk1=35, rst4=24). eeprom@0 (cell 0, pos 0: 34/123/124/126), eeprom@2 (cell 2: 36/42), eeprom@3 (cell 3, pos 0x100: 44/41/21), eeprom@4 (cell 4, pos 0x100, mode 1: 35/24); actuator@0 (cell 0) | 3 cameras: @0 (csiphy 0, mclk0=34, rst 48), @1 (csiphy 1, mclk 35, rst 46), @2 (csiphy 2, mclk 36, rst 42); eeprom@0 (22/48), eeprom@1 (36/42); actuator@0; flash 2 sources | need 5-camera DT |
| **Audio codec** | bolero + wcd937x-codec (micbias 0x960), `sm6150_snd` model `trinket-idp-snd-card`, gnd-swh 0, ext-disp-audio-rx, pri-mi2s-gpios, micbias1/2 ext-cap, wsa-max-devs 0, 54 asoc-cpu entries; `tasha_codec` disabled | trinket-audio-overlay.dtsi: micbias 0xa8c, model `trinket-qrd-snd-card`, gnd-swh 1, wsa-max-devs 1 | take stock audio overlay |
| **Smart PA / NFC** | `aw882xx_smartpa@34` (`awinic,aw882xx_smartpa`, reset gpio 86, irq 26 flags 0x2008, monitor-flag); `sec-nfc@27` (`sec-nfc`, ven 83, firm 84, irq 85, clk_req 95, ldo_en 128, boot_nfc 117, clock OSC_NFC rpmcc 0x5c), on qupv3_se1_i2c; nfc pinctrl (nfc_int gpio85, nfc_enable gpio83/84, nfc_clk_req gpio95) | max98927@3a, tas2562@4c; no sec-nfc; drivers/nfc/nq-nci.c exists | no drivers in ginkgo tree → port or ignore |
| **Buttons** | gpio_keys vol_up → pm6125_gpios 5 active low, KEY_VOLUMEUP, wakeup, debounce 15 | same (phandles only) | identical |
| **LEDs / flash** | `qcom,camera-flash@0` single source chain → pmi632 flash0/torch0/switch0 | pmi632 `leds@d300`, `qcom,flashlight_0`, 2 flash sources | stock = single flash |
| **Memory / reserved** | §3.1 table | | |
| **Bootargs** | `rcupdate.rcu_expedited=1 rcu_nocbs=0-7` | same | identical |
| **Thermal** | `vsm-pcb-therm-adc` (stock base), quiet-therm modem trips 80–92 °C (stock) vs 46–52 °C; overlay cooling maps near-identical (+soc_cpu6/7) | | take stock |
| **SD card** | sdhc_1 + sdhc_2 (cd-gpios tlmm 98) | same | identical |
| **USB** | usb0 extcon pmi632_charger + eud; qusb_phy0 init-seq differs | same | take stock seq (overlay frag 37) |
| **OEM** | `oeminfo` compatible `vsm,oem-devinfo`, path `/dev/block/platform/soc/4804000.ufshc/by-name/oeminfo` | none | add node |
| **AVB (base)** | firmware/android vbmeta `parts` order differs | | cosmetic |

---

## 4. Deliverable 2 — Juniper-specific DT properties/values to replicate

### 4.1 Identity / bootargs
- Base 07.dtb root: `model = "Qualcomm Technologies, Inc. TRINKET SoC"`, `compatible = "qcom,trinket"`,
  `qcom,msm-id = <0x18a 0x10000>`, `qcom,board-id = <0 0>`, `qcom,pmic-name = "pm6125 + pmi632"`.
- Overlay root: `model = "QRD"`, `compatible = "qcom,trinket-qrd", "qcom,trinket", "qcom,qrd"`,
  `qcom,msm-id = <394 0>`, `qcom,board-id = <11 0>`.
- `/chosen/bootargs = "rcupdate.rcu_expedited=1 rcu_nocbs=0-7"`.
- runtime selection: `msm_drm.dsi_display0=dsi_td4320_tianma_vid_display:` → overlay `dsi-display@5`.
- aliases: serial0, sdhc1, sdhc2, ufshc1, swr0, swr1, swr2, spi2 (= /soc/spi@4a88000).

### 4.2 Panel `qcom,mdss_dsi_td4320_tianma_video` (stock fragment@8, under mdss_mdp)
| property | value |
|---|---|
| qcom,mdss-dsi-panel-name | `td4320_fdp_video_tianma` |
| qcom,mdss-dsi-panel-type | `dsi_video_mode` |
| qcom,mdss-dsi-virtual-channel-id / stream | 0 / 0 |
| borders (h-left/right, v-top/bottom) | 0 |
| qcom,mdss-dsi-bpp | 0x18 (24) |
| qcom,mdss-dsi-color-order | `rgb_swap_rgb` |
| qcom,mdss-dsi-underflow-color / border-color | 0xff / 0 |
| qcom,mdss-dsi-h-sync-pulse | 0 |
| qcom,mdss-dsi-traffic-mode | `non_burst_sync_event` |
| qcom,mdss-dsi-lane-map | `lane_map_0123` |
| bools | `qcom,mdss-dsi-bllp-eof-power-mode`, `qcom,mdss-dsi-bllp-power-mode`, `qcom,mdss-dsi-tx-eot-append`, lane-0..3-state, `qcom,mdss-dsi-lp11-init` |
| qcom,mdss-dsi-dma-trigger / mdp-trigger | `trigger_sw` / `none` |
| qcom,mdss-dsi-bl-pmic-control-type | `bl_ctrl_dcs` |
| qcom,mdss-dsi-bl-min-level / -max-level | 1 / 0xff (255) |
| qcom,mdss-pan-physical-width-dimension / -height-dimension | 0x45 (69 mm) / 0x96 (150 mm) |
| qcom,platform-reset-gpio | <&tlmm 0x5a=90 0> |
| qcom,platform-tp-reset-gpio | <&tlmm 0x57=87 0> |
| qcom,platform-lcm-iovdd-en-gpio | <&tlmm 0x61=97 0> |
| qcom,mdss-dsi-reset-sequence | <1 5 0 5 1 0x14> |
| qcom,panel-supply-entries | <&dsi_panel_pwr_supply_td4320> |
| qcom,esd-check-enabled | bool |
| qcom,mdss-dsi-panel-status-check-mode | `reg_read` |
| qcom,mdss-dsi-panel-status-command | <0x6010001 0x10a> |
| qcom,mdss-dsi-panel-status-command-state | `dsi_hs_mode` |
| qcom,mdss-dsi-panel-status-value / panel-on-check-value | 0x1c / 0x1c |
| qcom,mdss-dsi-panel-status-read-length | 1 |
| qcom,mdss-dsi-t-clk-post / t-clk-pre | 0xe / 0x34 |

`qcom,mdss-dsi-display-timings/timing@0`:
| property | value |
|---|---|
| qcom,mdss-dsi-panel-width / -height | 0x438 (1080) / 0x924 (2340) |
| qcom,mdss-dsi-h-front-porch / -back-porch / -pulse-width / -sync-skew | 0x24 (36) / 0x18 (24) / 0x2 / 0 |
| qcom,mdss-dsi-v-front-porch / -back-porch / -pulse-width | 0x4 / 0x40 (64) / 0x4 |
| qcom,mdss-dsi-panel-framerate | 0x3c (60) |
| qcom,mdss-dsi-on-command | 143 B blob, sha256 prefix `4fb412b75003…` (copy verbatim from `split_dts/dtbo_0.dts` fragment@8) |
| qcom,mdss-dsi-on-command-state | `dsi_lp_mode` |
| qcom,mdss-dsi-off-command | `05 01 00 00 14 00 02 28 00 05 01 00 00 6e 00 02 10 00` |
| qcom,mdss-dsi-off-command-state | `dsi_hs_mode` |
| qcom,mdss-dsi-panel-phy-timings | <0x251f090a 0x60204a0 0x251f090a 0x60204a0 0x251f090a 0x60204a0 0x251f090a 0x60204a0 0x251e080a 0x60204a0> |
| qcom,display-topology | <1 0 1> |
| qcom,default-topology-index | 0 |

`dsi_panel_pwr_supply_td4320` (stock fragment@7, &soc): #address-cells 1, #size-cells 0, 3 entries:
| entry | name | min=max | enable-load | disable-load | sleeps |
|---|---|---|---|---|---|
| @0 | vddio | 0x1b7740 (1.8 V) | 0xf230 (62000) | 0x50 (80) | pre-on 2, post-on 2, pre-off 5, post-off 0 |
| @1 | lab | 0x53ec60 (5,500,000 µV) | 0x186a0 (100000) | 0x64 (100) | post-off 5 |
| @2 | ibb | 0x53ec60 (5,500,000 µV) | 0x186a0 (100000) | 0x64 (100) | pre-off 5, post-on 3 |

Stock `dsi-display@5` is labelled `dsi_td4320_tianma_vid_display` with
`qcom,display-type = "primary"`, `qcom,dsi-ctrl-num = <0>`, `qcom,dsi-phy-num = <0>`,
`qcom,dsi-panel = <&dsi_td4320_tianma_video>` and
`qcom,dsi-select-clocks = "mux_byte_clk0", "mux_pixel_clk0"` (only `dsi-display@0` carries the
6-entry list mux/src/shadow × byte/pixel; @1..@6 carry the 2-name mux list). `qcom,dsi-display`
(below) has `qcom,dsi-ctrl = <&mdss_dsi0>`, `qcom,dsi-phy = <&mdss_dsi_phy0>`, 6 clocks
(`mdss_dsi0_pll` ×6, names mux_byte_clk0, mux_pixel_clk0, src_byte_clk0, src_pixel_clk0,
shadow_byte_clk0, shadow_pixel_clk0), pinctrl panel_active = <&sde_dsi_active &sde_te_active>,
panel_suspend = <&sde_dsi_suspend &sde_te_suspend>, `vddio-supply = <&L9A>`,
`lab-supply = <&lcdb_ldo_vreg>`, `ibb-supply = <&lcdb_ncp_vreg>`,
`qcom,dsi-display-list = <@0…@6>`, and no `qcom,platform-te-gpio` (ginkgo adds one:
<&tlmm 0x59=89 0>). Pinctrl: `sde_dsi_active` gpio90 (func gpio, bias-disable, drv8),
`sde_dsi_suspend` gpio90 pull-down, `pmx_sde_te` / `sde_te_active` / `sde_te_suspend` gpio89
(function mdss_vsyncc, pull-down).

### 4.3 Touch `wt_touch@0` (stock fragment@38, on `qupv3_se2_spi`; node itself carries both vendor prop sets)
| property | value |
|---|---|
| compatible | **`wt-touch,touchscreen`** |
| reg | 0 |
| interrupt-parent | <&tlmm> |
| interrupts | <0x58=88 0x2008> |
| spi-max-frequency | 0x927c00 (9,600,000) |
| vddl-supply / vddn-supply | <&lcdb_ldo_vreg> / <&lcdb_ncp_vreg> |
| pinctrl-names | `pmx_ts_active`, `pmx_ts_suspend`, `pmx_ts_release` |
| pinctrl-0 | <&ts_int_active &ts_reset_active> |
| pinctrl-1 | <&ts_int_suspend &ts_reset_suspend> |
| pinctrl-2 | <&ts_release> |
| novatek,irq-gpio | <&tlmm 88 0x2008> |
| novatek,reset-gpio | <&tlmm 87 0> |
| novatek,swrst-n8-addr | 0x3f0fe |
| novatek,spi-rd-fast-addr | 0x3f310 |
| synaptics,bus-reg-name / synaptics,pwr-reg-name | `vddl` / `vddn` |
| synaptics,irq-gpio | <&tlmm 88 0x2008> |
| synaptics,irq-on-state | 0 |
| synaptics,reset-gpio | <&tlmm 87 0> |
| synaptics,reset-on-state | 0 |
| synaptics,reset-active-ms / reset-delay-ms / power-delay-ms | 20 (0x14) / 200 (0xc8) / 200 (0xc8) |
| synaptics,spi-mode | 3 |
| synaptics,byte-delay-us / block-delay-us | 0 / 0 |
| synaptics,ubl-max-freq | 0x4c4b40 (5,000,000) |
| synaptics,ubl-byte-delay-us | 0x14 (20) |
| synaptics,tpio-reset-gpio | <&tlmm 87 0> |
| touchpanel,rst-gpio / touchpanel,irq-gpio | <&tlmm 87 0> / <&tlmm 88 0x2008> |
| touchpanel,codes | <0 0 0 0 0x8f 0 0 0 0 0 0 0 0 0 0> |
| status | ok |

Pinctrl (stock base, tlmm): `ts_int_active`/`pmx_ts_int_active`: gpio88 pull-up drv 8;
`ts_reset_active`: gpio87 pull-up drv 8; `ts_int_suspend`: gpio88 pull-down drv 2;
`ts_reset_suspend`: gpio87 pull-down drv 2; `ts_release`: gpio88+87 pull-down, function gpio.
SPI2 pins: `qupv3_se2_spi_active` clk/mosi gpio7,8 (function qup02, drv 6, bias-disable, output-low);
`qupv3_se2_spi_cs_active` gpio9 (func qup02, output-high, drv 6); `_cs_sleep` gpio9 (func gpio,
output-high); `_miso_active` gpio6 (func qup02, drv 6); `_miso_sleep` gpio6 (func gpio);
`sleep` gpio7,8 (func gpio, output-low, drv 6).

### 4.4 Other i2c/spi peripherals (stock overlay)
- **`abov@20`** on `qupv3_se0_i2c` (i2c@4a80000, status ok in overlay; base stock also "ok"):
  label `AbovCapSense`, compatible `abov,abov_sar`, reg 0x20; `abov,irq-gpio` <&tlmm 0x52=82 0x2008>;
  `gpios` same; pinctrl-names `abov_int_default`, pinctrl-0 <&abov_int_default>; `cap,use_channel` 0xf;
  `cap,use_channel_ch0` 0, `_ch1` 1; `cap,scan_period` 2; `reg_array_len` 3;
  `reg_array_val` <0x7 0x0 0x8 0x1b 0xfb 0x1>; status ok.
  Pinctrl base: `abov_int_pin`/`abov_int_default` = gpio82 func gpio, pull-up, drive 2.
- **`sec-nfc@27`** on `qupv3_se1_i2c` (i2c@4a84000): compatible `sec-nfc`, reg 0x27;
  `sec-nfc,ven-gpio` <&tlmm 0x53=83 0>; `sec-nfc,firm-gpio` <&tlmm 0x54=84 0>;
  `sec-nfc,irq-gpio` <&tlmm 0x55=85 0>; `sec-nfc,clk_req-gpio` <&tlmm 0x5f=95 0>;
  `sec-nfc,ldo_en` <&tlmm 0x80=128 0>; `sec-nfc,boot_nfc-gpio` <&tlmm 0x75=117 0>;
  interrupts <85 0>; interrupt-names `nfc_irq`; clocks <&clock_rpmcc 0x5c> (OSC_NFC);
  pinctrl-names nfc_active/nfc_suspend → nfc_int (gpio85), nfc_enable (gpio83,84), nfc_clk_req (gpio95).
- **`aw882xx_smartpa@34`** on `qupv3_se1_i2c`: compatible `awinic,aw882xx_smartpa`, reg 0x34;
  reset-gpio <&tlmm 0x56=86 0>; irq-gpio <&tlmm 0x1a=26 0x2008>; monitor-flag 1;
  monitor-timer-val 0xbb8 (3000); status okay.
- **`qcom,smb1355@c`** on `qupv3_se1_i2c` (fragment@20): reg 0xc; interrupts <130 0>;
  interrupt-parent tlmm; `qcom,periph-map` <0x10 0x12 0x13 0x16>; pinctrl-0 <&smb_int_default>;
  children `qcom,revid@100` (reg 0x100), `qcom,smb1355-charger@1000` (reg 0x1000; `qcom,parallel-mode = <1>`;
  `qcom,disable-ctm`; `qcom,hw-die-temp-mitigation`), `chgr@1000`, `chgr-misc@1600`.
  `smb_int_default` (tlmm): gpio130 func gpio, bias-pull-up, input-enable.
- i2c@4a84000 base children: `qcom,pm8008@8`, `qcom,pm8008@9` (ginkgo adds `fsa4480@43`).

### 4.5 Battery, charger, QG (overlay fragments 20/21/23/24/34)
- **Battery profile** `qcom,fenghua_4900mAH` (inside `qcom,battery-data`, fragment@21;
  `qcom,batt-id-range-pct = <15>`): `battery-type = "K89441_qrd_fenghua_4V4_4920mAh"`;
  `qcom,max-voltage-uv = 0x432380` (4,400,000); `qcom,fg-cc-cv-threshold-uv = 0x42fc70`;
  `qcom,fastchg-current-ma = 0xbb8` (3000); `qcom,batt-id-kohm = 0x96` (150);
  `qcom,battery-beta = 0xd70`; `qcom,battery-therm-kohm = 0xa` (10);
  `qcom,qg-batt-profile-ver = 0x64`; `qcom,oem-batt-profile-ver = 2`;
  `qcom,vbatt-cutoff-mv = 0xd48` (3400); `qcom,auto-recharge-soc = 0x62` (98);
  `qcom,auto-recharge-vbat-mv = 0xfa0` (4000);
  `qcom,chg-term-current-ma = 0xffffff06` (-250);
  `qcom,jeita-fcc-ranges = <0 0x95 0xbe6e0 0x96 0x1ad 0x1b7740 0x1ae 0x1f4 0x124f80>`;
  `qcom,jeita-fv-ranges = <0 0x95 0x432380 0x96 0x1ad 0x432380 0x1ae 0x1f4 0x3e8fa0>`;
  `qcom,step-chg-ranges = <0x36ee80 0x40d990 0x2dc6c0 …>`; `qcom,jeita-hysteresis = <0x14 0 0 0x1e 0x1e>`;
  `qcom,jeita-fcc-lcd-off = <0xaae60 0x13d620 0x7a120>`;
  `qcom,jeita-soft-thresholds = <0x2bc5 0x1363>`; `qcom,jeita-hard-thresholds = <0x366e 0xd20>`;
  `vsm,temp-force-rechage = 0x1ae`; `vsm,jeita-ranges` (144 B); `vsm,pcb-therm-ranges` (192 B);
  plus the 13 `qcom,pc-temp-*` / `qcom,fcc*-temp-lut` arrays (copy verbatim from
  `split_dts/dtbo_0.dts` fragment@21).
- **`pmi632_charger`** (fragment@24): battery-data, `suspend-input-on-debug-batt`, `sw-jeita-enable`,
  `sec-charger-config = <0>`, `dpdm-supply = <&qusb_phy0>`, `charger-temp-max = 800`,
  `smb-temp-max = 800`, `auto-recharge-soc = 98`, `auto-recharge-vbat-mv = 0x3d0900` (4,000,000),
  `fcc-max-ua = 0x2dc6c0` (3,000,000), `usb-icl-ua = 0x1b7740` (1,800,000),
  `otg-cl-ua = 0xf4240` (1,000,000), `qg-iterm-ma = 300`, `fv-max-uv = 0x432380` (4,400,000),
  `chg-term-src = <1>`, `chg-term-current-ma = 0xffffff6a` (-150),
  `connector-internal-pull-kohm = 0x1e` (30), `float-option = <1>`,
  `thermal-mitigation = <0x2dc6c0 0x23dbb0 0x1cfde0 0x16e360 0xf4240 0x7a120>`
  (3000000, 2350000, 1900000, 1500000, 1000000, 500000).
- **`pmi632_qg`** (fragment@23): `qcom,battery-data`, `qcom,qg-iterm-ma = 300`,
  `qcom,hold-soc-while-full`, `qcom,linearize-soc`, `qcom,qg-use-s7-ocv`,
  `qcom,s3-entry-ibat-ua = 0x4650` (18000), `qcom,s3-exit-ibat-ua = 0x9470` (38000), `qcom,tcss-enable`.
- **`pmi632_vadc`** (fragment@34): `bat_therm` lut-index 0; `bat_therm_30k` lut-index 1;
  `bat_therm_400k` lut-index 0.

### 4.6 Audio (overlay fragments 13/14/16/17)
- `wcd937x-codec`: `qcom,cdc-micbias1/2/3-mv = 0x960` (2400 mV); supplies cdc-vdd-buck /
  cdc-vdd-ldo-rxtx / cdc-vddpx-1 with voltages 0x1b7740, currents 0x9eb10 / 0x61a8 / 0x2710;
  `qcom,rx-slave`, `qcom,tx-slave`, `qcom,wcd-rst-gpio-node`.
- `sm6150_snd`: `qcom,model = "trinket-idp-snd-card"`; `qcom,msm-mi2s-master = <1 1 1 1 1>`;
  `qcom,ext-disp-audio-rx = <1>`; `qcom,msm-micbias1-ext-cap`; `qcom,msm-micbias2-ext-cap`;
  `qcom,msm-mbhc-hphl-swh = <1>`; `qcom,msm-mbhc-gnd-swh = <0>`;
  `asoc-codec-names = "msm-stub-codec.1", "bolero_codec", "msm-ext-disp-audio-codec-rx"`;
  `qcom,wsa-max-devs = <0>`; `qcom,pri-mi2s-gpios = <&msm_cdc_pinctrl_pri>`;
  `qcom,codec-max-aux-devs = <1>`; `qcom,codec-aux-devs = <&wcd937x_codec>`;
  `qcom,audio-routing` 656 B (copy verbatim from `split_dts/dtbo_0.dts` fragment@14);
  `qcom,msm_audio_ssr_devs`.
- `&soc` audio helpers: `msm_cdc_pinctrl_pri` (label `cdc_pri_mi2s_gpios`), `rx_swr_clk_data_pinctrl`,
  `tx_swr_clk_data_pinctrl`, `wsa_spkr_en1_pinctrl`, `msm_cdc_pinctrl@120`, `va_core_clk`,
  `rx_core_clk`, `rx_npl_clk`, `tx_core_clk`, `tx_npl_clk`, `wcd9xxx-irq` (gpio 110),
  `tasha_rst_gpio`, `audio_ext_clk_native` (gpio 112), `audio_ext_clk` (pm6125_gpios 1), `dbu1`.
- `&slim_aud/tasha_codec`: status disabled, micbias 0x708 (1800 mV), supplies dbu1.
- base difference: stock `sm6150_snd` lacks `fsa4480-i2c-handle`, has 54 asoc-cpu entries vs 53.

### 4.7 Cameras (overlay fragment@19, under `&cci`)
| node | cell / pos / mode | csiphy / csid | gpios (tlmm) | notes |
|---|---|---|---|---|
| `qcom,camera@0` | pos 0 | 1 / 1 | mclk0=34, reset0=123, custom1=124, standby0=126 | eeprom-src eeprom@0, actuator-src actuator@0, flash-src flash0, mount-angle 90 |
| `qcom,camera@1` | pos 0x100 (front) | 0 / 0 | mclk1=35, reset1=46, standby1=48 | mount-angle 90 |
| `qcom,camera@2` | pos 1, mode 0 | 2 / 2 | mclk2=36, reset2=42, custom1=21 | eeprom-src eeprom@2 |
| `qcom,camera@3` | pos 0x100, mode 0 | 2 / 2 | mclk3=44, reset3=41, custom1=21 | eeprom-src eeprom@3 |
| `qcom,camera@4` | pos 0x100, mode 1 | 0 / 0 | mclk1=35, reset4=24 | eeprom-src eeprom@4 |
| `qcom,eeprom@0` | cell 0, pos 0 | — | 34 / 123 / 124 / 126 | |
| `qcom,eeprom@2` | cell 2 | — | 36 / 42 | |
| `qcom,eeprom@3` | cell 3, pos 0x100 | — | 44 / 41 / 21 | |
| `qcom,eeprom@4` | cell 4, pos 0x100, mode 1 | — | 35 / 24 | |
| `qcom,actuator@0` | cell 0 | — | — | |

Base pinctrl names used by these: `cam_sensor_mclk0/1/2/3_*`, `cam_sensor_rear_*` (gpio123 reset),
`cam_sensor_rear_custom1_*`, `cam_sensor_rear_standby_*`, `cam_sensor_rear1_standby_*`,
`cam_sensor_front_*`, `cam_sensor_front_custom1_*`, `cam_sensor_front2_*`, `cam_sensor_rear2_*`,
`cam_sensor_rear3_*` (gpio24 custom1), `cam_sensor_rear4_*`. Ginkgo pin numbers differ (rear gpio48,
rear3 gpio45) — keep stock.

### 4.8 Buttons, SD, USB, PMIC GPIOs (overlay fragments 26–31, 35–37)
- `gpio_keys` (`&soc`): pinctrl-0 <&key_vol_up_default>; child `vol_up` label `volume_up`,
  `gpios = <&pm6125_gpios 5 1>`, `linux,input-type = <1>`, `linux,code = <0x73>` (KEY_VOLUMEUP),
  `can-disable`, `debounce-interval = <15>`, `gpio-key,wakeup`.
- `pm6125_gpios/key_vol_up_default`: pins gpio5, normal, input-enable, bias-pull-up, power-source 0.
- `pmi632_gpios`: `smb_en` (gpio2 func1 output-enable), `pmi632_sense` (gpio7,8 bias-high-impedance
  bias-disable), `pmi632_ctm` (gpio1 bias-high-impedance bias-disable).
- `sdhc_1`: vdd <&pm6125_l24> 2.95 V (0x2d0370), 570 mA (0x8b290); vdd-io <&pm6125_l11> 1.8 V,
  always-on, lpm-sup, 325 mA (0x4f588); pinctrl sdc1_*_on/off; status ok.
- `sdhc_2`: vdd <&pm6125_l22> 2.95 V, 800 mA (0xc3500); vdd-io <&pm6125_l5> 1.8–2.95 V, 22 mA
  (0x55f0); pinctrl sdc2_*; `cd-gpios = <&tlmm 98 0>`; status ok.
- `usb0`: `extcon = <&pmi632_charger>, <&eud>`.
- `qusb_phy0`: `qcom,qusb-phy-init-seq` (88 B, stock differs from ginkgo in byte 0x93 vs 0xc3 — copy
  from fragment@37).
- `pm6125_pwm`: `status = "ok"`.
- Base-level stock items to reproduce in the juniper base: `qcom,pon_1` `qcom,s1-timer = 0x2810`;
  `rpm-regulator-ldoa9` `regulator-always-on`; `regulator-l14` without always-on; pm6125 `adc_tm@3400`
  with 2 channels; pm6125 `vadc@3100` pinctrl-0 with 2 states; `qcom,sde-mixer-stage-base-layer` on
  mdss_mdp; thermal `vsm-pcb-therm-adc`; `quiet-therm-step` trips at 80–92 °C; imem
  `tz_reset_reason_addr@7a4`, `wt_reset_reason_addr@fe4`; `secbootfuse@0x1B40458`;
  `snfuse@0x1B46134`; reserved-memory table §3.1; aliases incl. spi2.

### 4.9 OEM info (overlay fragment@40, &soc)
`oeminfo`: compatible `vsm,oem-devinfo`, `vsm,oeminfo-path = "/dev/block/platform/soc/4804000.ufshc/by-name/oeminfo"`,
status ok.

---

## 5. Deliverable 3 — Plan to build the juniper DTB from source (ginkgo-q-oss tree)

### 5.1 Strategy: mirror the stock architecture (base + overlay)
The stock device uses a **base DT** (in boot.img, board-id <0 0>) + **overlay** (dtbo partition,
board-id <11 0>, applied by ABL). The ginkgo Makefile already builds in exactly this mode
(`CONFIG_BUILD_ARM64_DT_OVERLAY=y`, `dtbo-$(CONFIG_ARCH_TRINKET) += …-overlay.dtbo`,
`…-overlay.dtbo-base := trinket.dtb`). So the juniper port should add a juniper base + a juniper
overlay, keeping the stock split and the stock matching values (base `qcom,msm-id <394 0x10000>`,
board-id <0 0>; overlay `qcom,msm-id <394 0>`, `qcom,board-id <11 0>`).

### 5.2 New files under `arch/arm64/boot/dts/qcom/`
1. **`dsi-panel-td4320-tianma-fhd-video.dtsi`** — the panel node `qcom,mdss_dsi_td4320_tianma_video`
   + `qcom,mdss-dsi-display-timings/timing@0` from §4.2 (verbatim from stock `fragment@8`), plus the
   `dsi_panel_pwr_supply_td4320` node (§4.2, from `fragment@7`). Include `#include <dt-bindings/…>` as
   the other `dsi-panel-*.dtsi` do.
2. **`trinket-juniper.dtsi`** — the **base-level deltas** (included inside the base DTS, where labels
   resolve directly, not as a /plugin/):
   - reserved-memory: `ramoops@62100000` (0x100000), `wt_region@62000000` (0x100000); moves of
     gpu_region/ipa_gsi_region/ips_fw_region to 0x57115000/0x57110000/0x57100000 (or delete+add);
     `disp_rdump_region` size 0xf00000; `pil_adsp_region` 0x1e00000. (Ginkgo `trinket.dtsi` has the
     575x/616x/0x1000000/0x2200000 variants — the juniper base must override them; simplest is
     `#include "trinket.dtsi"` then re-declare the nodes by label/name, or a small patch of
     trinket.dtsi guarded by a new config.)
   - pmic/regulators/thermal: `regulator-l9` always-on, drop always-on from `regulator-l14`;
     pm6125 `adc_tm@3400` 2 channels; `pon_1 qcom,s1-timer = <0x2810>`; `vadc@3100` pinctrl 2 states;
     `mdss_mdp` `qcom,sde-mixer-stage-base-layer`; thermal `vsm-pcb-therm-adc`; `quiet-therm-step`
     trips 0x13880/0x14820/0x157c0/0x16760; pm6125 pwms lut-patterns; vibrator 0x2dc6c0;
     `qcom,pon_3` off; `snfuse@0x1B46134`, `secbootfuse@0x1B40458`, no `snfuse@0xA4128`.
   - pinctrl: SPI2 pins (`qupv3_se2_spi_active` gpio7,8; `_cs_active/_cs_sleep` gpio9;
     `_miso_active/_miso_sleep` gpio6; `_sleep` gpio7,8), `abov_int_pin`/`abov_int_default` gpio82,
     `ts_int_active`/`ts_reset_active`/`ts_int_suspend`/`ts_reset_suspend`/`ts_release`,
     `sde_dsi_active/suspend` (gpio90), `pmx_sde_te` (gpio89), camera pin set with stock numbers
     (rear reset gpio123, rear3 gpio24, custom1/standby pins), audio pins (`pri_i2s_sck_ws`,
     dmic01/23, `wsa_swr_clk_pin/data_pin`, `spkr_1_sd_n`).
   - imem nodes (`tz_reset_reason_addr@7a4`, `wt_reset_reason_addr@fe4`), `qusb@1613000` without
     `qcom,qusb-phy-init-seq-no-panel` (or leave to overlay), `i2c@4a80000` status ok,
     aliases `spi2 = &qupv3_se2_spi`, `__symbols__` (automatic with `-@` when built as dtbo-base).
   - Leave out ginkgo-only base nodes that juniper does not have: `fsa4480@43`, `backlight_therm`,
     `qcom,pon_3`, `qcom,flashlight_0`, `snfuse@0xA4128`.
3. **`trinket-juniper-overlay.dts`** — `/dts-v1/; /plugin/;` + includes
   `<dt-bindings/clock/qcom,gcc-trinket.h>` and **`trinket-juniper.dtsi`** (the overlay content, see 4);
   root: `model = "QRD"`, `compatible = "qcom,trinket-qrd", "qcom,trinket", "qcom,qrd"`,
   `qcom,msm-id = <394 0x0>`, `qcom,board-id = <11 0>`. This mirrors `trinket-qrd-overlay.dts`.
4. **`trinket-juniper-overlay.dtsi`** (or keep the content inside `trinket-juniper-overlay.dts`) —
   the **overlay payload** from §4: fragments for
   - `&thermal_zones` (stock overlay fragment@0),
   - `&mdss_mdp` (panels, `#cooling-cells`, connectors; `dsi-display` panel nodes),
   - `&soc` (supplies, dsi-display@0..6 + `qcom,dsi-display` + `qcom,wb-display@0`, audio helpers,
     `qcom,camera-flash@0`, `qcom,battery-data` fenghua, `fpsensor_fp`, `gpio_keys`, `oeminfo`),
   - `&bolero`, `&sm6150_snd`, `&slim_aud`, `&cci`, `&qupv3_se1_i2c` (smb1355, sec-nfc, aw882xx),
     `&qupv3_se2_spi` (wt_touch), `&qupv3_se0_i2c` (abov), `&pmi632_qg`, `&pmi632_charger`,
     `&pmi632_vadc`, `&pmi632_gpios`, `&pm6125_gpios`, `&sdhc_1`, `&sdhc_2`, `&usb0`, `&pm6125_pwm`,
     `&qusb_phy0`, `&tlmm` (fp_int_default, smb_int_default), `&ufsphy_mem`, `&ufshc_mem`.
   Every target label above exists in the stock base `__symbols__` and in ginkgo `trinket.dtsi`
   labels (verify with `overlay_report.py` after building).
5. **`trinket-juniper.dts`** — base DTS: `/dts-v1/;` `#include "trinket.dtsi"` +
   `#include "trinket-juniper.dtsi"`; root `model = "Qualcomm Technologies, Inc. TRINKET SoC"`,
   `compatible = "qcom,trinket"`, `qcom,msm-id = <0x18a 0x10000>`, `qcom,board-id = <0 0>`
   (exactly the stock 07.dtb root, so a rebuilt base is a drop-in at dtb index 7). Optional second
   variant `trinket-juniper-qrd.dts` = trinket.dtsi + juniper dtsi + all overlay content statically
   merged with labels (single-DTB, non-overlay boot path), only if you want to drop the dtbo.

### 5.3 Makefile changes (`arch/arm64/boot/dts/qcom/Makefile`)
Inside the existing `ifeq ($(CONFIG_BUILD_ARM64_DT_OVERLAY),y)` block for trinket (lines ~222–236):
```
	dtbo-$(CONFIG_ARCH_TRINKET) += \
		trinket-rumi-overlay.dtbo \
		trinket-idp-overlay.dtbo \
		trinket-qrd-overlay.dtbo \
		trinket-juniper-overlay.dtbo \
		…
trinket-juniper-overlay.dtbo-base := trinket-juniper.dtb
```
and in the `else` branch add `trinket-juniper.dtb` to `dtb-$(CONFIG_ARCH_TRINKET)`.
Notes: `dtbo-base := trinket-juniper.dtb` makes the build compile the base with `-@` (symbols) and
the overlay against it, same as the stock flow. `CONFIG_BUILD_ARM64_DT_OVERLAY=y` and
`CONFIG_ARCH_TRINKET=y` must be set in the kernel config (ginkgo defconfig has them; R3-19 owns the
config diff). The existing ginkgo `trinket-qrd-overlay.dtbo` stays untouched.

### 5.4 Kernel-side follow-ups required by the stock/DT compatibles (not DT work; for R3-08/R3-34)
- Touch: `synaptics_tcm_spi.c` binds `"synaptics,tcm-spi"`; stock node is `"wt-touch,touchscreen"`.
  Either add `"wt-touch,touchscreen"` to the `of_match_table` (smallest patch, keeps stock DT) or
  rename the DT compatible. The driver parses all `synaptics,*` props already present in `wt_touch@0`.
- Fingerprint: no driver for `qcom,fingerprint-gpio` in the ginkgo tree (`fpc1020_tee.c`, `gf3208/`,
  `fpr_FingerprintCard/` exist instead). Port a gpio-fingerprint driver or adapt fpc1020 to the
  stock GPIO set (irq 92, reset 93, vccfp = pm8008 L7P).
- `abov,abov_sar` (SAR), `awinic,aw882xx_smartpa` (smart PA), `sec-nfc`: no driver files in the
  ginkgo tree (filename search of all 70,110 files) → port or leave disabled.
- Audio: stock `sm6150_snd` model `trinket-idp-snd-card`, micbias 2400 mV, gnd-swh 0; the ginkgo
  machine driver (`sm6150-snd-card` / `trinket-qrd-snd-card`) is the same QCOM asoc machine driver —
  verify it accepts the stock `qcom,model` string (it reads DT, not a hard-coded model).
- Camera: 5 cameras vs 3 — the QCOM camera driver reads all camera nodes from DT; confirm the
  ginkgo `msm` camera driver version supports `qcom,gpio-custom1` / `qcom,gpio-standby` and the
  `qcom,csiphy-sd-index` mapping.

### 5.5 Build & packaging of the source-built DT (when adopted)
- `make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- ginkgo_defconfig` (or the ported juniper config),
  then `make … dtbs` (or explicit `arch/arm64/boot/dts/qcom/trinket-juniper.dtb` /
  `trinket-juniper-overlay.dtbo`). Requires dtc ≥ 1.5 (`-@` support) in the kernel's `scripts/dtc`
  (ginkgo tree ships its own dtc).
- dtbo.img: 1 entry, id 0, rev 0, same Android dt_table_header layout (big-endian fields as in §1)
  with the built `trinket-juniper-overlay.dtbo` as the single payload.
- boot.img dtb field: table with the rebuilt `trinket-juniper.dtb` at index 7 (the stock 9-entry
  layout minus junk entries is fine as long as the selected base is the juniper base); the stock
  table `prebuilt/dtb/00..08` minus entry 07 replaced, or a 1-entry table with dtb_idx forced to 0.
  The bootloader's dtb_idx choice must land on the juniper base — verify `ro.boot.dtb_idx` after
  flashing, or keep the 9-entry shape so index 7 still matches.
- dtbo_idx=0 remains valid because the overlay declares the same `msm-id <394 0>` / `board-id <11 0>`.

---

## 6. Deliverable 4 — Alternative: keep the stock DTB binary

### 6.1 How boot.img dtb + dtbo work on this trinket (Android 10, header v2)
- boot.img v2 puts the kernel (Image.gz), ramdisk, and an opaque `dtb` blob (here 512,494 B) into
  page-aligned segments after the 1660-byte header. The blob is the **DTB table** described in §2
  (9 concatenated FDTs, index 7 = trinket base; index 8 = rtic/MP_DATA). The bootloader (ABL) picks
  the base by msm-id/board-id and exposes `androidboot.dtb_idx=7`.
- The **dtbo partition** is a separate Android DT-table image (1 entry: trinket-qrd overlay). ABL
  picks entry `androidboot.dtbo_idx=0` (fixed by board-id matching) and merges it into the selected
  base at boot using the overlay's `__fixups__`/`__local_fixups__` and the base's `__symbols__`.
- Kernel and DT are independent: the kernel never contains the DTB (it is passed a pointer to the
  merged FDT by the bootloader in x0/ATAGS-equivalent). So a custom kernel is not tied to a DT the
  kernel was built with.

### 6.2 Can a custom kernel be booted with the stock DTB appended?
**Yes.** The stock blobs can be reused verbatim with a custom `Image.gz`:
- Reproduce the exact dtb blob: `cat device_tree_juniper/prebuilt/dtb/00.dtb … 08.dtb > dtb`
  (512,494 B, sha256 `1fd9acf5…`, verified byte-identical to the stock boot.img dtb field).
- With the Android build: `device_tree_juniper/BoardConfig.mk` already sets
  `BOARD_PREBUILT_DTBIMAGE_DIR := prebuilt/dtb` + `BOARD_INCLUDE_DTB_IN_BOOTIMG := true` +
  `BOARD_KERNEL_SEPARATED_DTBO := true` + `BOARD_PREBUILT_DTBOIMAGE := prebuilt/dtbo.img` +
  header_version 2 + `BOARD_DTB_OFFSET := 0x01f00000`. Building boot with a custom kernel and those
  prebuilts reproduces the stock layout (dtb at page 12,210,176; dtb_addr 0x1f00000).
- Or plain `mkbootimg` (header v2): `mkbootimg --kernel Image.gz --ramdisk <ramdisk> --cmdline "<BoardConfig cmdline>" --base 0 --kernel_offset 0x8000 --ramdisk_offset 0x1000000 --tags_offset 0x100 --pagesize 4096 --dtb <concat blob> --header_version 2 -o boot.img`.
  `--dtb` takes the whole blob as-is; mkbootimg does not parse the FDTs.
- Flash boot.img to boot; the stock `dtbo.img` stays in the dtbo partition; ABL applies it as before.
- Constraints: (a) the device is locked/verity enforcing — unlocking the bootloader and disabling
  vbmeta verification (`fastboot --disable-verity --disable-verification flash vbmeta <empty vbmeta>`)
  is required; that is the unlock design owned by another task, not DT work. (b) The kernel must
  bind the stock DT compatibles — §5.4.

### 6.3 Pros / cons
**Pros of stock DTB + stock dtbo**
- Zero DT porting risk: the exact hardware description the stock 4.14.117 kernel runs with (panel,
  touch, battery profile, thermal trips, regulators, reserved-memory, memory map, PMIC settings,
  dtb_idx/dtbo_idx semantics).
- Immediate bring-up: first custom kernel boot needs no DTS at all; iterate kernel only.
- Both blobs already verified in the device tree (`prebuilt/dtb/00..08.dtb`, `prebuilt/dtbo.img`);
  nothing to regenerate.
- Avoids the host-side merge-validation problem (fdtoverlay fails on these blobs; only the
  bootloader's merger was ever exercised on the stock pair).
- Keeps the known-good 9-entry dtb table and dtbo_idx=0 selection by ABL.

**Cons**
- DT is a binary blob: any DT change (new nodes for new drivers, panel timing fixes, enabling
  `fsa4480`, sensor additions, debug tweaks) needs decompile → edit → recompile; a recompiled base
  must keep `-@` symbols or the overlay's `__fixups__` break; validation of the merged result is
  only possible on-device (fdtoverlay fails here).
- The overlay's source is not available (only the decompiled `dtbo_0.dts`); rebuilding `dtbo.img`
  means re-authoring the overlay anyway.
- Binding gaps must be solved kernel-side (touch `wt-touch,touchscreen`, fingerprint gpio, aw882xx,
  abov, sec-nfc) — the DT is frozen but the kernel has to be patched regardless.
- Maintenance: a community ROM wants DT in-tree; custom kernels that expect ginkgo-only nodes
  (`fsa4480`, `backlight_therm`, `qcom,pon_3`, `qcom,flashlight_0`, `qcom,qusb-phy-init-seq-no-panel`,
  `sde-mixer-stage-base-layer` is the reverse case) will see missing/extra nodes. Missing nodes only
  disable optional features; the reverse case (stock-only props the ginkgo driver ignores) is
  harmless.
- Can't fix a DT bug in the kernel release (e.g. panel ESD values, battery LUTs) without unpacking.

### 6.4 Recommendation
1. **Ship/experiment first with stock DTB blobs + stock dtbo** (hybrid packaging: custom kernel
   Image.gz + `prebuilt/dtb` concat + `prebuilt/dtbo.img`, header v2 as in BoardConfig). This is the
   shortest path to first boot; it is also what the device tree already encodes.
2. **In parallel author the source DTS (§5)**: `trinket-juniper.dts` + `trinket-juniper-overlay.dts`
   from the §4 values. Adopt it only after a boot-and-compare cycle (merged DT semantic diff vs
   stock: node/prop-level equality check using `fdt_tool.py semdiff`), because the stock overlay is
   the ground truth and rebuilding the merge on host is not possible with fdtoverlay 1.8.1.
3. If no DT change is ever needed, staying on the prebuilt stock dtb+dtbo is acceptable long-term;
   the source DTS becomes necessary the moment a new node/property must be added (e.g. fsa4480,
   a new touch driver binding, a sensor).

---

## 7. Artifact index (scratch `agents_out/_r3_dtb/`)
| file | content |
|---|---|
| `juniper.dts` | decompiled 07.dtb (16,991 lines; re-decompile verified identical) |
| `split_dts/00..08.dts`, `dtbo_0.dts`, `dtbo_0.dtbo` | decompiled components / extracted overlay |
| `base_semdiff.txt`, `base_diff.txt` | base node-level diff (semantic, phandle-normalised) |
| `overlay_cmp.txt` | overlay target-by-target diff |
| `stock_overlay_dump.txt`, `stock_soc_frags_filtered.txt`, `stock_td4320.txt`, `stock_rest.txt`, `ginkgo_frags.txt`, `ginkgo_overlay_dump.txt` | filtered dumps |
| `build/trinket.dtb`, `build/trinket-qrd.dtb`, `build/trinket-qrd-overlay.dtbo`, `build/trinket_from_src.dts` | ginkgo trinket DTs built from source (dtc 1.8.1) |
| `ginkgo-src/`, `ginkgo_tree.json` | sparse clone @82e7d59 and full git tree listing |
| `fdt_tool.py`, `overlay_report.py`, `compare_overlays.py`, `dump_frags.py` | analysis tools |
| `split_check.sh`, `dtbo_check.sh`, `merge_check.sh`, `merge_test.sh` | WSL verification scripts |
