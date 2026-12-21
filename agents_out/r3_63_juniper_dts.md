# R3-63 — Juniper DTS/DTSI authoring for the ginkgo-q-oss 4.14.117 kernel tree

Status: IN PROGRESS (skeleton first; sections appended as work proceeds)

Workspace: `C:\Users\Ignat\Downloads\Experiment\vsmart`. Host-only (WSL used read-only for
`/root/k35/src`, `/root/k38/out`; no kernel builds, no phone/adb, no commits).
Scratch/deliverable dir: `agents_out/_r3_63/` (`dts/` deliverables, `work/` scratch < 50 MB).

## 0. Scope

- Stock DT = base `refs/_dtb_split/07.dtb` (generic trinket base, `qcom,msm-id <394 0x10000>`,
  `qcom,board-id <0 0>`) + overlay `refs/_dtbo_trimmed.img` (dtbo entry 0 = `dtbo_0.dtbo`,
  117,904 B, `qcom,msm-id <394 0>`, `qcom,board-id <11 0>`, 41 fragments). (R3-20 §0–§2)
- Goal: juniper DTS/DTSI source for the ginkgo tree layout (`arch/arm64/boot/dts/qcom/`) that
  reproduces the juniper hardware nodes (base delta + overlay payload), compiles with the tree's
  build system, plus a delta list vs ginkgo's trinket DTS.

## 1. Decompilation tooling & DTB/DTBO inventory

| tool | where | note |
|---|---|---|
| `dtc` 1.8.1, `fdtoverlay`, `fdtget`, `fdtdump` | WSL Debian `/usr/bin` | host-side compile/decompile |
| in-tree kernel `dtc` **1.4.4-g756ffc4f** | copied read-only from `/root/k38/out/scripts/dtc/dtc` → `agents_out/_r3_63/work/dtc-1.4.4` (source `/root/k35/src/scripts/dtc`, `version_gen.h`) | exact dtc the kernel `dtbs` build uses |
| `cpp` (Debian gcc) | WSL | kernel-style preprocess |
| `fdt_tool.py` (semdiff), `compare_overlays.py` | `agents_out/_r3_dtb/` (R3-20) | semantic DTB / overlay diffs |

Kernel-style preprocess+compile command (reproduces R3-20's `build/trinket_sym.dtb` byte-identically
with dtc 1.8.1, and compiles with in-tree dtc 1.4.4, 83 warnings, 0 errors):

```
cpp -nostdinc -I arch/arm64/boot/dts/qcom -I include -I include/uapi -I arch/arm64/include \
    -undef -D__DTS__ -x assembler-with-cpp -P trinket.dts -o out.pp
dtc -@ -I dts -O dtb -o out.dtb out.pp        # -@ : arch/arm64/Makefile:167 `export DTC_FLAGS := -@`
```

Kernel build wiring (read from `/root/k35/src`, read-only):
- `arch/arm64/Makefile:167`: `export DTC_FLAGS := -@` (all arm64 DTBs, including runtime symbols).
- `scripts/Makefile.lib:316-322`: `cmd_dtc = cpp ... ; $(DTC) -O dtb -o $@ -b 0 -i... $(DTC_FLAGS) ...`;
  `DTC = $(DTC_EXT)` if `DTC_EXT` set, else `$(objtree)/scripts/dtc/dtc` (1.4.4).
- `scripts/Makefile.dtbo`: `dtbo-y` / `<target>.dtbo-base` rules.
- `arch/arm64/boot/dts/qcom/Makefile:222-245` (trinket): `dtbo-$(CONFIG_ARCH_TRINKET) += trinket-qrd-overlay.dtbo …`
  with `-base := trinket.dtb` when `CONFIG_BUILD_ARM64_DT_OVERLAY=y`; else `dtb-$(CONFIG_ARCH_TRINKET) += trinket-qrd.dtb …`.
- **`kernel_juniper/arch/arm64/configs/juniper_defconfig:656`: `# CONFIG_BUILD_ARM64_DT_OVERLAY is not set`**
  → the current juniper build takes the **static `.dtb`** branch (`trinket-qrd.dtb` 362,547 B in
  `/root/k38/out/arch/arm64/boot/dts/qcom/`). It does **not** build `*-overlay.dtbo`.
- **In-tree dtc 1.4.4 cannot compile `/plugin/` overlays with external `&label` refs**: parser
  `dtc-parser.y:181-189` does `ERROR("Label or path %s not found")` for unresolved refs (no
  plugin fixup path in the parser); verified: compiling ginkgo's own `trinket-qrd-overlay.dts`
  with `work/dtc-1.4.4` fails at the first `&thermal_zones`. It also requires `/ { … };` before
  any top-level `&label {}` block (`devicetree: '/' nodedef | devicetree DT_REF nodedef`).
  → overlay `.dtbo` builds in this tree need a newer dtc via `DTC_EXT=dtc` (1.8.1 in WSL) and
  `CONFIG_BUILD_ARM64_DT_OVERLAY=y`; the **static merged `.dts` builds today with in-tree dtc 1.4.4**.

GTK+ transformation validation: the stock decompiled overlay body
(`agents_out/_r3_dtb/split_dts/dtbo_0.dts`, lines 1..2687) mechanically rewritten to source form
(`fragment@N { target = <&lbl>; __overlay__ { … } }` → `&lbl { … }`, `phandle` props stripped)
compiles with dtc 1.8.1 `-@` to **117,904 B, sha256 `bd53e016758ad44d24cf53a3bbbc6d076a27cded3ec24c1c7422f5c988e86179`
= byte-identical to stock `dtbo_0.dtbo`**; `compare_overlays.py` reports 0 diffs on all 24 targets
(scratch: `work/transform_overlay.py`, `work/overlay_body.dtsi`, `work/test-overlay-181.dtbo`,
`work/overlay_cmp_ours.txt`). So the stock overlay is 100% recoverable from source.

## 2. Juniper-specific node inventory (from stock DTB/DTBO)

Sources: `agents_out/_r3_dtb/split_dts/dtbo_0.dts` (overlay, fragment@N), `07.dts` (base).
Full property values: R3-20 §4 (lines 305-546). Summary table (path → compatible → key props):

| node (in stock overlay unless noted) | target | compatible / key props | ginkgo tree has? |
|---|---|---|---|
| `qcom,mdss_dsi_td4320_tianma_video` | `&mdss_mdp` frag@8 | td4320_fdp_video_tianma, 1080×2340@60, `bl_ctrl_dcs`, reset gpio90, tp-reset 87, lcm-iovdd-en 97, supply `&dsi_panel_pwr_supply_td4320`, ESD reg_read 0x1c, on-cmd 143 B | **no** (new panel) |
| `dsi_panel_pwr_supply_td4320` | `&soc` frag@7 | 3 entries vddio 1.8 V / lab 5.5 V / ibb 5.5 V | no |
| `dsi_td4320_tianma_vid_display` = `qcom,dsi-display@5` | `&soc` frag@11 | label `dsi_td4320_tianma_vid_display`, panel `<&dsi_td4320_tianma_video>`, 2 clocks | no (ginkgo @5 is nt36672a_tianma) |
| `wt_touch@0` | `&qupv3_se2_spi` frag@38 | **`wt-touch,touchscreen`**, reg 0, irq `<88 0x2008>`, spi-max 9.6 MHz, vddl/vddn `&lcdb_ldo_vreg/&lcdb_ncp_vreg`, pinctrl pmx_ts_active/suspend/release; both `synaptics,*` and `novatek,*` prop sets | bus exists (`spi@4a88000` disabled); no node; driver matches `synaptics,tcm-spi` only |
| `abov@20` | `&qupv3_se0_i2c` frag@39 | **`abov,abov_sar`**, reg 0x20, irq gpio82, cap,use_channel 0xf, scan_period 2, reg_array 3 | no node, no driver |
| `sec-nfc@27` | `&qupv3_se1_i2c` frag@25 | **`sec-nfc`**, reg 0x27, ven 83, firm 84, irq 85, clk_req 95, ldo_en 128, boot_nfc 117, clock `&clock_rpmcc 0x5c` | no node, no driver |
| `aw882xx_smartpa@34` | `&qupv3_se1_i2c` frag@25 | **`awinic,aw882xx_smartpa`**, reg 0x34, reset-gpio 86, irq-gpio 26, monitor-flag | no node, no driver |
| `fpsensor_fp` | `&soc` frag@21 | **`qcom,fingerprint-gpio`**, interrupts `<92 0>`, fp-gpio-int `<&tlmm 92 0>`, fp-gpio-reset `<&tlmm 93 0>`, vccfp-supply `<&L7P>`, pinctrl `fp_int_default` | ginkgo has `fpc1020` instead; no fingerprint-gpio driver |
| `qcom,smb1355@c` | `&qupv3_se1_i2c` frag@20 | `qcom,i2c-pmic`, reg 0xc, irq 130, periph-map 0x10 0x12 0x13 0x16, child `smb1355-charger@1000` (`qcom,parallel-mode=<1>`, disable-ctm, hw-die-temp-mitigation), revid, chgr, chgr-misc | identical node exists (same content, phandles only differ) |
| `qcom,battery-data/qcom,fenghua_4900mAH` | `&soc` frag@21 | `K89441_qrd_fenghua_4V4_4920mAh`, 4.4 V, 3000 mA fastchg, batt-id 150 kΩ, vsm,temp-force-rechage, vsm,jeita-ranges, vsm,pcb-therm-ranges | ginkgo has ascent_3450mah + mlp356477_2800mah only |
| `oeminfo` | `&soc` frag@40 | **`vsm,oem-devinfo`**, `vsm,oeminfo-path = "/dev/block/platform/soc/4804000.ufshc/by-name/oeminfo"` | no |
| `qcom,camera@0..4`, `eeprom@0/2/3/4`, `actuator@0` | `&cci` frag@19 | 5 cameras (csiphy/csid 1/1,0/0,2/2,2/2,0/0), gpio sets incl. custom1/standby, eeprom@3/@4, flash-src flash0, mount-angle 90 | ginkgo has 3 cameras + eeprom@0/@1 |
| `qcom,camera-flash@0` | `&soc` frag@18 | single pmi632 flash0/torch0/switch0 | ginkgo has 2 sources |
| `sm6150_snd` | `&sm6150_snd` frag@14 | model `trinket-idp-snd-card`, mi2s-master 5×1, ext-disp-audio-rx, micbias1/2-ext-cap, gnd-swh 0, wsa-max-devs 0, pri-mi2s-gpios, audio-routing 656 B | base node exists; ginkgo qrd overlay sets qrd model & different props |
| `wcd937x-codec` | `&bolero` frag@13 | micbias1–3 = 2400 mV (0x960), L9A/L14A/L12A supplies | node defined in base (no micbias); ginkgo overlay sets 2700 mV |
| `tasha_codec` | `&slim_aud` frag@17 | status disabled, micbias 1800 mV | base `slim_aud` disabled; node comes from overlay |
| `msm_cdc_pinctrl_pri` (`cdc_pri_mi2s_gpios`) + audio helper nodes | `&soc` frag@16 | pri-mi2s, swr pinctrls, wsa_spkr_en1, wcd9xxx-irq (gpio110), audio_ext_clk_native (gpio112), audio_ext_clk (pm6125 gpio1), dbu1 | base trinket-audio.dtsi has only bolero/sm6150_snd skeleton; overlay adds these |
| `pmi632_charger` / `pmi632_qg` / `pmi632_vadc` | frag@24/23/34 | battery-data, fcc 3 A, fv 4.4 V, USB ICL 1.8 A, thermal-mitigation 6 steps, qg-iterm 300 mA, s3-entry/exit 18/38 mA, tcss-enable, bat_therm_30k lut-index 1 | nodes in base; values differ (ginkgo: 100 mA iterm, sec-charger-config 2, 100 kΩ, etc.) |
| `sdhc_1` / `sdhc_2` | frag@26/27 | regulators/pmic l24,l11,l22,l5, cd-gpios tlmm 98 | identical |
| `usb0` extcon | frag@35 | `extcon = <&pmi632_charger>, <&eud>` | identical |
| `qusb_phy0` init seq | frag@37 | `qcom,qusb-phy-init-seq` byte 0x93 (stock) vs 0xc3 | exists in base; value differs |
| `gpio_keys` vol_up / pmi632_gpios / pm6125_gpios / pm6125_pwm / tlmm / ufs / thermal_zones | frags 0,22,28,29,30,31,32,33,36 | cooling maps +soc_cpu6/7; `fp_int_default` (gpio92), `smb_int_default` (gpio130); keys; pm6125_pwm ok; ufs status ok | base exists; mostly as ginkgo qrd |
| **base-only** (07.dtb): `wt_region@62000000` (`wt_share_mem`, 1 MB no-map), `ramoops@62100000` (`pstore`, 1 MB ecc 0x10), reserved-memory address/size moves (gpu_region@57115000, ipa_gsi@57110000, ips_fw@57100000, disp_rdump 0xf00000, pil_adsp 0x1e00000), `regulator-l9` always-on (no l14), pm6125 `pon_1 s1-timer 0x2810`, no `pon_3`, `adc_tm@3400` 2 ch (no backlight_therm), `vsm-pcb-therm-adc` zone, quiet-therm modem trips 0x13880/0x14820/0x157c0/0x16760, `qcom,sde-mixer-stage-base-layer`, pinctrl (SPI2 miso/cs pins gpio6/9, `abov_int_pin` gpio82, camera pins stock gpio numbers 123/24 + standby/custom1/front2 sets, audio `wsa_swr_*`/`spkr_1_sd_n`/`dmic*`/`pri_i2s_sck_ws`), imem `tz_reset_reason_addr@7a4` + `wt_reset_reason_addr@fe4`, `snfuse@0x1B46134`, `secbootfuse@0x1B40458`, no `snfuse@0xA4128`, aliases `spi2=/soc/spi@4a88000` (no `spi0`), `i2c@4a80000` ok | base nodes | ginkgo base lacks/differs → encoded in `trinket-juniper.dtsi` (§4) |

## 3. Ginkgo DTS baseline

- Base: `arch/arm64/boot/dts/qcom/trinket.dts` → `trinket.dtsi` (3190 lines; includes pmi632.dtsi,
  pm6125.dtsi, trinket-qupv3.dtsi, trinket-pinctrl.dtsi, …, trinket-audio.dtsi, trinket-thermal.dtsi).
  Root `qcom,msm-id <394 0x10000>`, `qcom,msm-name "trinket"`, `qcom,pmic-name "pm6125 + pmi632"`.
- QRD static: `trinket-qrd.dts` = trinket.dtsi + trinket-qrd.dtsi (393 lines; includes
  trinket-thermal-overlay.dtsi, trinket-sde-display.dtsi, trinket-audio-overlay.dtsi,
  trinket-camera-sensor-qrd.dtsi, smb1355.dtsi, qg-batterydata-*.dtsi).
- QRD overlay: `trinket-qrd-overlay.dts` = `/plugin/` + trinket-qrd.dtsi.
- Symbol coverage (built with in-tree dtc 1.4.4 -@: 347,453 B, 83 warnings, 1028 __symbols__):
  stock overlay references **156 external labels** (`work/stock_fixups.txt`), **146 present**,
  **10 missing** (all stock-only pinctrl labels, added by `trinket-juniper.dtsi`):
  `abov_int_default`, `cam_sensor_front2_active/suspend`, `cam_sensor_front_custom1_active/suspend`,
  `cam_sensor_rear1_standby_active/suspend`, `cam_sensor_rear_custom1_active/suspend`,
  `cam_sensor_rear_standby_active`.

## 4. Base delta (`trinket-juniper.dtsi`) vs ginkgo `trinket.dtsi`

R3-102 continuation: authored file `agents_out/_r3_102/out/trinket-juniper.dtsi` (21,067 B, sha256
`c736a572c91661512c31e064753c950df331b139bb5de86e929a94b92198693d`; mirrored at
`agents_out/_r3_63/dts/trinket-juniper.dtsi`). It is included right after `trinket.dtsi` and merges into
ginkgo nodes by label/path; it does NOT depend on the overlay.

What it does (all verified against stock base `refs/_dtb_split/07.dtb`):
- `/ { aliases }`: delete `spi0`, add `spi2 = &qupv3_se2_spi`.
- `/ { reserved-memory }`: `pil_adsp_region@55300000` 0x1e00000 (ginkgo 0x2200000); `disp_rdump_region@5c000000`
  0xf00000 (ginkgo 0x1000000); delete `ips_fw_region@57500000` / `ipa_gsi_region@57510000` /
  `gpu_region@57515000` and add them at 0x57100000 / 0x57110000 / 0x57115000 keeping the stock labels
  `pil_ipa_fw_mem`, `pil_ipa_gsi_mem`, `pil_gpu_mem`; delete `ramoops@61600000`, add
  `pstore: ramoops@62100000` (1 MiB, ecc-size 0x10, console 0x80000, record 0x40000, ftrace 0x20000,
  pmsg 0x20000); add `wt_share_mem: wt_region@62000000` (1 MiB no-map).
- `&soc`: `qcom,msm-imem@c125000` children `wt_reset_reason_addr@fe4`, `tz_reset_reason_addr@7a4`;
  `qcom,ipa_fws.memory-region = <&pil_ipa_fw_mem>`; delete `snfuse@0xA4128`, add
  `sn_fuse: snfuse@0x1B46134`, `sec_boot_fuse: secbootfuse@0x1B40458`; `qcom,msm-dai-q6` adds `proxy_rx`
  (dev-id 0x2002) + `proxy_tx` (0x2003); add `dai_hdmi_ms` (0x6002) and `pcie: qcom,msm-pcm-pcie`.
- `&spmi_bus` / PM6125: `qcom,pon_1` s1-timer 0x2810, delete `qcom,pon_3`; `&pm6125_vadc`, `&pm6125_gpios`,
  `&pm6125_adc_tm_iio`: delete `backlight_therm`, adc_tm io-channels = GPIO1, GPIO3 (2), vadc pinctrl-0 =
  camera_therm_default + emmc_therm_default.
- PMI632: `&pmi632_charger` io-channels 5 (USB_IN_V_16, USB_IN_I, CHG_TEMP, DIE_TEMP, pm6125 ADC_GPIO3_PU2)
  + io-channel-names (incl. "sw_skin_thermal"), `qcom,dc-icl-ua` deleted; `&pmi632_qg` delete `qcom,qg-vadc`
  and `qcom,vbatt-cutoff-mv`; `&pmi632_vib` ldo-volt 0x2dc6c0; `&pmi632_pwm` 20-entry lut; leds@d300 delete
  `qcom,flashlight_0`.
- regulators `&L9A` always-on, `&L14A` delete always-on; `&mdss_mdp` stage-base-layer; `&qusb_phy0` delete
  `qcom,qusb-phy-init-seq-no-panel`; `&qupv3_se0_i2c` ok; `&qupv3_se1_i2c` delete `fsa4480@43`;
  `&qupv3_se2_spi` pinctrl-0/-1 use the split active/sleep + cs_* + miso_* states.
- `&sm6150_snd`: asoc-cpu 57 entries (proxy_rx/proxy_tx after sb_8_rx), matching 57 asoc-cpu-names
  ("msm-dai-q6-dev.8194" / ".8195"), delete `fsa4480-i2c-handle`.
- `&thermal_zones`: delete `backlight_therm`; add `vsm-pcb-therm-adc` (pm6125_adc_tm_iio ch 0x54,
  active-config0 0x1e848/0x3e8 passive); `quiet-therm-step` delete batt-trip0..3 + battery_lvl0..3,
  modem-trip0..3 = 0x13880/0x14820/0x157c0/0x16760 (hyst 0xfa0 then 0x7d0).
- `&firmware`/android/vbmeta parts = "vbmeta,boot,recovery,system,vendor,dtbo" (stock order).
- `&tlmm` layer 1: delete msm_gpio_93 (+_output_high), msm_gpio_92, ant-check-pin, cam_sensor_rear4_active/
  suspend, cam_sel_on/off; delete top-level `pri_i2s_data0/1` and nested
  `fpc_reset_int/cam_sensor_mclk3_{active,suspend}`; `qupv3_se2_spi_pins` split MISO/CS states (gpio6 /
  gpio9, labels qupv3_se2_spi_{cs,miso}_{active,sleep}); `qupv3_se5_spi_pins` restore gpio24
  (pins gpio22-25); `qupv3_se8_spi_sleep/configs` bias-disable (drop bias-pull-down + output-low);
  cam_sensor_rear_{active,suspend} pins gpio123, cam_sensor_rear3_{active,suspend} pins gpio24; add
  stock-only nodes/labels: abov_int_default (gpio82), cam_sensor_rear1_standby_* (gpio48),
  cam_sensor_rear_custom1_* (gpio124), cam_sensor_rear_standby_* (gpio126), cam_sensor_front2_* (gpio41),
  cam_sensor_front_custom1_* (gpio21), wsa_swr_clk/data_pin (gpio18/19), spkr_1_sd_n (gpio20),
  cdc_dmic01/23_{clk,data}_{active,sleep} (gpio125-128).
- `&tlmm` layer 2 (a SEPARATE source block, must stay separate): re-add `cam_sensor_mclk3_active/suspend`
  at tlmm top level (gpio44, cam_mclk, bias-disable / bias-pull-down, drive 2) and
  `pri_i2s_sck_ws/pri_i2s_data0` (gpio116, drive 2 sleep / drive 8 + bias-disable + input-enable active)
  and `pri_i2s_data1` (gpio115, drive 2 sleep / drive 8 + bias-disable + output-high active) -- ginkgo
  has data0/data1 swapped and both at tlmm top level.
- Two-block dtc pattern (why layer 2 exists): `/delete-node/` marks the node's labels deleted; inside ONE
  source block dtc prepends subnodes, so a re-add in the same block is merged BEFORE the delete marker is
  processed and the label ends up deleted again ("Reference to non-existent node or label"). A re-add in a
  LATER, separate block merges into the deleted node, un-deletes the label (livetree.c add_label sets
  deleted=0) and restores both the path and the `__symbols__` name. Verified on dtc 1.4.4 and 1.8.1.
- Note: ginkgo `trinket-pinctrl.dtsi` has a brace typo (missing `};` after `fpc_reset_low`) that nests
  `cam_sensor_mclk3_active/suspend` under `fpc_reset_int`; stock has them top-level. Fixed here.

Base-only verification (option b base): `trinket.dtsi + trinket-juniper.dtsi` (root model/compatible/
msm-id <394 0x10000>/board-id <0 0>) compiled with dtc 1.8.1 -@: 336,467 B, 131 warnings, 0 errors,
sha256 `be63b6ccfdd87f29c3f8db3041fa53977cae72e8010e0deb730f748f1b679bd8`. semdiff vs `07.dtb` (2278
nodes both): only-A 0, only-B 0, props-changed 2 nodes = 12 ginkgo base charger/battery tuning props
(qpnp-smb5: qcom,chg-term-current-ma / chg-term-src / fcc-max-ua / fv-max-uv / sw-jeita-enable /
thermal-mitigation / usb-icl-ua; qpnp,qg: qcom,hold-soc-while-full / linearize-soc / qg-iterm-ma /
s3-entry-ibat-ua / s3-exit-ibat-ua) that stock supplies through the overlay's &pmi632_charger /
&pmi632_qg fragments; values identical, so the merged result is unaffected. Base `__symbols__` matches
stock 07.dtb.

## 5. Overlay payload (`trinket-juniper-overlay.dtsi`) and authored files

R3-102 continuation: the stock overlay (dtbo_0, 41 fragments, 10 external labels) is authored in three forms:
- `trinket-juniper-overlay-body.dtsi` (149,234 B, sha `fa5be7da...`) = verbatim copy of R3-63's
  `agents_out/_r3_63/work/overlay_body.dtsi` (stock fragment order, stock labels).
- `trinket-juniper-overlay.dtsi` (149,813 B, sha `3444d7f5...`) = static-merge payload (option a): same
  41 fragments but (i) labels `tx_macro`, `swr1`, `swr2`, `rx_macro` stripped on the nodes ginkgo
  trinket-audio.dtsi already labels (duplicate-label clash), (ii) fragment@15 (`&cdc_pri_mi2s_gpios
  { status = "ok"; };`) moved to just after fragment@16 (which defines the label) because outside
  `/plugin/` dtc has no forward label references.
- `trinket-juniper-overlay.dts` (203 B, sha `3c1b80dd...`) = `/plugin/` wrapper for option (b): root
  model="QRD", compatible "qcom,trinket-qrd","qcom,trinket","qcom,qrd", qcom,msm-id <394 0x0>,
  qcom,board-id <11 0>, `#include "trinket-juniper-overlay-body.dtsi"`.
- `trinket-juniper.dts` (877 B, sha `244c57c7...`) = option (a) static merged DTS: `/dts-v1/;` + includes
  trinket.dtsi, trinket-juniper.dtsi, trinket-juniper-overlay.dtsi + root model "Qualcomm Technologies,
  Inc. TRINKET SoC", compatible "qcom,trinket", qcom,msm-id <394 0x10000>, qcom,board-id <0 0>.

Build-mode decision: **option (a) static merged DTS** for the current build. `juniper_defconfig`
(`/root/r3_79/juniper_defconfig`) has `# CONFIG_BUILD_ARM64_DT_OVERLAY is not set`, so
arch/arm64/boot/dts/qcom/Makefile takes the `dtb-$(CONFIG_ARCH_TRINKET)` (else) branch, and the in-tree
dtc 1.4.4 cannot compile /plugin/ overlays that reference external labels. Option (b) stays wired in the
Makefile under the overlay branch and was proven to work: `trinket-juniper-overlay.dts` compiled with
dtc 1.8.1 -@ (built from `agents_out/_r3_dtb/dtc-src` -> `/root/r3_102/dtc-src/dtc`) gives
`/root/r3_102/build/trinket-juniper-overlay.dtbo`, 117,904 B, sha256
`bd53e016758ad44d24cf53a3bbbc6d076a27cded3ec24c1c7422f5c988e86179` = BYTE-IDENTICAL to stock dtbo_0
(`agents_out/_r3_dtb/split_dts/dtbo_0.dtbo` = refs/_dtbo_trimmed.img entry 0). For option (b) the base
dtb must be base-only (trinket.dtsi + trinket-juniper.dtsi, no overlay dtsi) and built with -@ (symbols),
with CONFIG_BUILD_ARM64_DT_OVERLAY=y and an external dtc 1.8.x; stock dtbo's fragment@15 targets an
overlay-local label (see §8).

## 6. Makefile patch & build/test plan

R3-102 continuation:
- Patch: `agents_out/_r3_102/out/qcom-Makefile-juniper.patch` (984 B, sha `10212cc0...`) -- 3 hunks
  against arch/arm64/boot/dts/qcom/Makefile: dtbo list += `trinket-juniper-overlay.dtbo`,
  `trinket-juniper-overlay.dtbo-base := trinket-juniper.dtb`, else dtb list += `trinket-juniper.dtb`.
  `patch --dry-run -p1` against the pristine /root/r3_79/src Makefile: rc=0, applies clean. No Kconfig
  change needed (guarded by the existing CONFIG_ARCH_TRINKET / CONFIG_BUILD_ARM64_DT_OVERLAY).
- kbuild check (O=/root/r3_102/out, .config = /root/r3_79/juniper_defconfig, r3_79 clang-r416183b env):
  `make O=... ARCH=arm64 CC=$CC CLANG_TRIPLE=$CLANG_TRIPLE CROSS_COMPILE=$CROSS_COMPILE
  HOSTCFLAGS=$HOSTCFLAGS olddefconfig` rc=0; `make -j20 ... dtbs` rc=0 (log
  /root/r3_102/build/make_dtbs.log, 322 lines, 0 ERROR, 204 Warning lines across all dtbs = pre-existing
  style warnings). Result: /root/r3_102/out/arch/arm64/boot/dts/qcom/trinket-juniper.dtb, 351,510 B,
  sha256 `1c69fb77f9afaf1f78fbeacf9953a98823d4bd2de84890f7bdcccd3115b74fb3`; the 7 other trinket-*.dtb also
  built. HOSTCFLAGS=... MUST be passed on the make command line as R3-79 did: the top Makefile overrides
  the env HOSTCFLAGS, and without -fcommon (gcc 10+) the host scripts/dtc link fails with "multiple
  definition of `yylloc'". kbuild cmd_dtc in this tree does NOT pass -@: the kbuild dtb has no
  `/__symbols__` node (semdiff vs ref_merged_f15: only-A = /__symbols__, 0 changed props). Fine for
  option (a); option (b) needs -@.
- Manual kernel cpp+dtc flow (same cpp flags as scripts/Makefile.lib dtc_cpp_flags, plus -@):
  cpp -> /root/r3_102/build/trinket-juniper.pp; dtc 1.4.4 (in-tree binary) -@ -> trinket-juniper-144.dtb,
  437,201 B, sha `17f4f20a...` (110 warnings, 0 errors); dtc 1.8.1 -@ -> trinket-juniper-181.dtb, 420,075 B,
  sha `862efeca...` (164 warnings, 0 errors).
- Hygiene note: /root/r3_102/src is a `cp -al` hardlink copy of /root/r3_79/src; the Makefile edit went
  through the shared inode. Fixed: r3_102 Makefile now has its own inode, /root/r3_79/src Makefile was
  restored to pristine (`git status --short arch/arm64/boot/dts/qcom/` clean; patch dry-run on it rc=0).

## 7. Delta list vs ginkgo DTS (summary for the device-tree/port teams)

R3-102 continuation: full diff = `trinket-juniper.dts` (trinket.dtsi + 21 KB delta + 150 KB overlay
payload). Delta categories vs ginkgo trinket.dtsi (all matched against stock 07.dtb + dtbo_0):
- board/memory: reserved-memory moves + sizes (IPA FW/GSI/GPU at 0x5710x000, ramoops@62100000,
  wt_region@62000000, pil_adsp 0x1e00000, disp_rdump 0xf00000); aliases spi2/spi0; vbmeta parts order.
- fuses/soc: snfuse@0x1B46134 + secbootfuse@0x1B40458 (ginkgo snfuse@0xA4128 removed); imem
  wt/tz_reset_reason_addr; ipa_fws memory-region.
- audio: dai proxy rx/tx (dev-id 0x2002/0x2003) + dai_hdmi_ms + pcie pcm; sm6150_snd 57 asoc-cpu entries
  + names, fsa4480-i2c-handle removed; overlay: bolero, sm6150_snd, cdc_pri_mi2s_gpios (status ok), slim_aud;
  WSA SWR, spkr, DMIC01/23 pinctrl nodes (commented out in ginkgo).
- pmic: pon_1 timer 0x2810, pon_3 removed; backlight_therm removed (vadc/gpios/adc_tm/thermal); pmi632
  charger io-channels 5 + names, dc-icl-ua removed; qg qg-vadc/vbatt-cutoff-mv removed; vib/pwm values;
  flashlight_0 removed; L9A/L14A regulator flags; overlay: qpnp-smb5/qg/charger, pmi632_vadc,
  pmi632_gpios/pm6125_gpios, pmi632_vadc, pm6125_pwm.
- display/usb/storage: mdss_mdp stage-base-layer; qusb_phy0 init-seq prop removed; overlay: mdss_mdp
  (7 fragments), ufsphy_mem, ufshc_mem, sdhc_1, sdhc_2, usb0, qusb_phy0.
- i2c/spi: se0_i2c ok, se1 fsa4480@43 removed, se2_spi split CS/MISO pinctrl; tlmm: qupv3_se5_spi gpio24
  restored, qupv3_se8_spi_sleep bias-disable; overlay: qupv3_se0_i2c, qupv3_se1_i2c (x2), qupv3_se2_spi.
- pinctrl/camera: cam_sensor_mclk3_* moved to tlmm top level (ginkgo brace typo), pri_i2s_data0/1 nested
  under pri_i2s_sck_ws and swapped (data0=gpio116 input-enable, data1=gpio115 output-high),
  cam_sensor_rear pins gpio123, rear3 gpio24; 10 stock-only labels added (abov_int_default,
  cam_sensor_{front2,front_custom1,rear1_standby,rear_custom1,rear_standby}_{active,suspend}); deleted
  ginkgo-only msm_gpio_93(+_output_high), msm_gpio_92, ant-check-pin, cam_sensor_rear4_*, cam_sel_on/off;
  overlay: tlmm (x2), cci, soc (x6: touch/i2c and misc board nodes).
- thermal: vsm-pcb-therm-adc added; quiet-therm-step batt trips/cooling-maps removed, modem trip temps;
  overlay: thermal_zones.
- overlay payload: 41 fragments: thermal_zones 1, mdss_mdp 7, soc 6, bolero, sm6150_snd,
  cdc_pri_mi2s_gpios, slim_aud, cci, qupv3_se1_i2c 2, tlmm 2, pmi632_qg, pmi632_charger, sdhc_1, sdhc_2,
  pmi632_gpios, pm6125_gpios, ufsphy_mem, ufshc_mem, pmi632_vadc, usb0, pm6125_pwm, qusb_phy0,
  qupv3_se2_spi, qupv3_se0_i2c.

## 8. Open questions / TODO

R3-102 continuation:
- Reference merge tooling: stock dtbo_0 cannot be applied by stock fdtoverlay (libfdt 1.8.1). Two bugs
  were patched in the local build `/root/r3_102/dtc-src` (from agents_out/_r3_dtb/dtc-src): (1)
  fdt_nodename_eq_ @-suffix shadowing in subnode lookup (`qcom,dsi-display@0` matches `qcom,dsi-display`
  in the __local_fixups__ walk) -> two-pass exact-name-first in libfdt/fdt_ro.c; (2) fragment@15 targets
  an overlay-local label (cdc_pri_mi2s_gpios defined by fragment@16) -> overlay_merge returns NOTFOUND ->
  skip that fragment (no-op) in libfdt/fdt_overlay.c. With those, `/root/r3_102/ref_merged.dtb` (420,113 B,
  sha `eb67de7c...`) = 07.dtb + dtbo_0.
- semdiff method: `agents_out/_r3_102/scripts/semdiff2.py` (fixed string-like detector; fdt_tool.py's
  `_is_string_like` treats printable-byte u32 arrays like `thermal-sensors` as strings and defeated its
  phandle-renumbering skip -> 567 false "changed" nodes). semdiff2 on the final builds:
  - vs ref_merged.dtb: only-A 0, only-B 0, props-changed 1 node = `/soc/msm_cdc_pinctrl_pri` status="ok"
    (our build has it, ref_merged lacks it) — ref artifact: the node is created by overlay fragment@16
    and fragment@15 (skipped in fdtoverlay) sets status="ok"; stock base 07.dtb has no such node; Linux
    treats absent status as okay too, so it is semantically neutral.
  - vs ref_merged_f15.dtb (ref_merged round-tripped through dtc with fragment@15's status="ok" inserted;
    sha `e3d27841...`; differs from ref_merged only by that prop): only-A 0, only-B 0, props-changed 0
    nodes, phandle-only prop diffs skipped 1161. Same for both dtc 1.4.4 and 1.8.1 builds.
  - vs ref_merged_f15.dtb for the kbuild `make dtbs` dtb: only-A = /__symbols__ (kbuild builds without
    -@), 0 changed props.
  - base-only build vs 07.dtb: 0/0 nodes, 2 changed nodes (12 battery-profile props supplied by the
    overlay fragments, see §4).
  => No semantic differences remain. Remaining "diffs" are only: phandle numbering (1161 props), the
  `/__symbols__` node absent in the kbuild dtb, and the status="ok" ref artifact.
- Not verified on device: phone stuck (no adb). Boot/flash open point: the static merged dtb keeps the
  stock base root ids (qcom,msm-id <394 0x10000>, qcom,board-id <0 0>), and the stock dtbo partition still
  holds dtbo_0 (msm-id <394 0>, board-id <11 0>). If ABL re-selects and re-applies stock dtbo_0 on top of
  our already-merged dtb, fragments would be applied twice. Need a boot-flow check (ABL overlay selection)
  and one of: blank/absent dtbo, option (b) base-only dtb + dtbo (stock dtbo byte-identical), or a base
  root id that does not match dtbo_0. Not tested on hardware.
- Warnings: dtc 1.4.4 -@ 110, dtc 1.8.1 -@ 164, all pre-existing style warnings (reg_format,
  avoid_default_addr_size, unit_address_vs_reg, ...); 0 errors everywhere. scripts left in
  agents_out/_r3_102/scripts/ (apply_and_build.sh, semdiff2.py, make_dtbs_test.sh, export_and_clean.sh,
  restore_r3_79_makefile.sh, ...).
