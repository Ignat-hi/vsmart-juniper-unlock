# R3-106 — Stock juniper vendor kernel modules vs custom ginkgo-q-oss 4.14.117 kernel: loadability audit

Host-only audit (no phone, no adb). Inputs: 39 stock `.ko` extracted from `vendor.img`
(`agents_out/_r3_modabi/modules/`, sizes match `r3_05_proprietary-files.txt`), our kernel
`Module.symvers` builds (`_r3_55`, `_r3_61`, `_r3_79`, `_r3_100`, `_r3_103`), stock vmlinux
export table `root/dump/Module.symvers.juniper`, and the stock vendor init rc.
Parser: `agents_out/_r3_106/audit_modules.py` (pyelftools 0.33, host Python 3.13) →
`agents_out/_r3_106/audit.json`, stdout in `agents_out/_r3_106/audit_stdout.txt`.

---

## 0. Verdict (TL;DR)

1. **On the R3-103 build (`r3_79` tree + R3-55 ABI patch, copied to `agents_out/_r3_103/Module.symvers`,
   build rc=0) all 39 stock modules pass every load-time check we can do offline:**
   vermagic exact match (39/39), `module_layout` CRC `0x28758ded` match (39/39),
   **3243/3243 `__versions` entries resolved — 2784 name+CRC match in our Module.symvers,
   459 match exports of other stock modules, 0 mismatch, 0 missing**.
   With `CONFIG_MODULE_SIG_FORCE` off (R3-103 config: `# CONFIG_MODULE_SIG_FORCE is not set`)
   the stock `/vendor/lib/modules/*.ko` load as-is (kernel tainted 'E'/'O' unless the vendor cert is
   added to `CONFIG_SYSTEM_TRUSTED_KEYS`; license of every module is GPL-compatible, so GPL-only
   exports are usable).
2. **The R3-55 CRC fix is NOT in r3_61 / r3_79 / r3_100** — their `Module.symvers` are byte-identical
   (`sha256 760391ff…`). On those builds **9 of 39 modules fail with 47 CRC mismatches**
   (34 distinct symbols = the 33 critical + `msm_11ad_dev_init`):
   `qca_cld3_wlan` (28), `audio_q6` (5), `audio_wcd9xxx` (2), `audio_wcd_cpe` (2), `audio_platform` (1),
   `audio_cpe_lsm` (1), `msm_11ad_proxy` (5), `mpq-dmx-hw-plugin` (1), `wil6210` (2).
   The other 30 modules pass. R3-103 fixes all 47 (0 mismatch).
3. **Premise check — "ginkgo lacks techpack/audio, so the 33 audio modules cannot load": WRONG.**
   No stock module imports a single symbol from a built-in techpack/audio core. The audio stack
   (`apr_*`, `audio_*`, `snd_event_*`, `wcd9xxx_*`, `swr_*`, …) is **self-contained in the 33 vendor
   `.ko`s**: they export 583 symbols to each other (399 distinct module-provided symbols are consumed
   across the set, 459 versioned + 110 unversioned imports). Their kernel-side imports are 516
   distinct generic 4.14 / CAF-patched symbols (`snd_soc_*` 52 from ginkgo `sound/soc/soc-core.c`,
   `slim_*` 24 from `drivers/slimbus`, `msm_ext_disp_*`, `socinfo_*`, `service_notif_*`, iommu, regmap,
   clk, regulator, of, …) — all exported by our kernel build and CRC-matching on R3-103.
   **0 of 33 audio modules fail on R3-103; no techpack/audio port is needed for the stock modules to
   load** (they *are* the techpack/audio drivers).
4. **`qca_cld3_wlan.ko` (12,913,158 B, modinfo name `wlan`, license `Dual BSD/GPL`):** 416 versioned
   imports, **416/416 match** our R3-103 symvers (and 416/416 match the stock vmlinux table):
   cfg80211 31 (`cfg80211_*`/`__cfg80211_*`), `ieee80211_*` channel/hdrlen helpers 4, wiphy/regulatory/
   wireless 6, icnss 25, ipa 19, cnss 7, wcnss 2, cld80211 1, generic kernel 321. It needs
   **cfg80211 built-in** (ours: `CONFIG_CFG80211=y`) but **not mac80211** (`CONFIG_MAC80211` is not
   set in our config; it only uses the `ieee80211_*` helpers that live in cfg80211). So the stock
   `qca_cld3_wlan.ko` **can load on R3-103**; a qcacld-3.0 source port is NOT required for loadability.
5. **ginkgo_defconfig (k35) is unusable**: `module_layout` `0x8dccdbb0` ≠ `0x28758ded` → all 39
   rejected with `-ENOEXEC` before symbol resolution (plus 1800 CRC mismatches). Our `juniper_defconfig`
   (r3_61/79/100/103 lineage) has the stock-compatible `module_layout`.

---

## 1. Method

- **ELF parse (pyelftools)**: `.modinfo` (name, license, vermagic, depends, alias, parm, intree),
  `__versions` (`{u64 crc; char name[56];}` × 64 B entries, count = section size/64),
  undefined symbols (`.symtab`, `SHN_UNDEF`, GLOBAL/WEAK), exported symbols
  (`__ksymtab_<sym>` symbols in `__ksymtab` / `__ksymtab_gpl` sections; CRC from `SHN_ABS`
  `__crc_<sym>` symbol; 22 modules export 1118 symbols total).
- **Module.symvers**: `crc \t symbol \t origin \t export-type [\t ns]`; name lookup → CRC compare.
  Symbols absent from symvers are checked against the union of stock-module exports (name + `__crc_`
  value), i.e. resolved at load time by another stock `.ko`.
- **Vermagic**: compared with `4.14.117-perf+ SMP preempt mod_unload modversions aarch64`
  (kernel.release `4.14.117-perf+`; resolved config `CONFIG_SMP=y CONFIG_PREEMPT=y
  CONFIG_MODULE_UNLOAD=y CONFIG_MODVERSIONS=y`; the exact string is present in `_r3_100/Image.gz`).
- **Depends chains**: `depends=` modinfo names mapped to module `name`s, and independently
  `modules.dep` (39 lines) closure vs actual providers of every undefined symbol.

Builds compared (line counts): `r3_55` 11481 (k37 tree + R3-55 patch), `r3_61` = `r3_79` = `r3_100`
11485 (identical sha256 `760391ff…`), **`r3_103` 11485** (r3_79 tree + R3-55 patch, build rc=0;
diff vs r3_79: 108 CRCs changed, 0 added/removed; vs r3_55: 1 CRC differs (`syna_tcm_add_module`,
touched driver) + 4 touch symbols added), `k35` ginkgo_defconfig 11659, `k37` stock-config 11481.

---

## 2. Stock module inventory (39 `.ko`)

All 39: `vermagic = 4.14.117-perf+ SMP preempt mod_unload modversions aarch64` (**exact match 39/39**),
`module_layout` CRC in `__versions` = `0x28758ded` (identical for all 39), signature footer present
(`~Module signature appended~`, vendor key; irrelevant once `MODULE_SIG_FORCE` is off).
`depends=` is modinfo-level only: e.g. `audio_apr.ko` has `depends=` empty although it imports
`audio_notifier_*` (audio_q6_notifier) and `snd_event_*` (audio_snd_event) — those are unversioned
imports; the authoritative runtime ordering is `modules.dep` (see §5).

| file | modinfo name | license | depends= | __versions | exports | undef | vermagic ok |
|---|---|---|---|---:|---:|---:|---|
| audio_adsp_loader.ko | adsp_loader_dlkm | GPL v2 | apr_dlkm | 26 | 0 | 25 | y |
| audio_apr.ko | apr_dlkm | GPL v2 | - | 46 | 19 | 50 | y |
| audio_aw882xx.ko | aw882xx_dlkm | GPL v2 | - | 70 | 0 | 72 | y |
| audio_bolero_cdc.ko | bolero_cdc_dlkm | GPL v2 | snd_event_dlkm | 43 | 8 | 42 | y |
| audio_cpe_lsm.ko | cpe_lsm_dlkm | GPL v2 | - | 53 | 0 | 55 | y |
| audio_hdmi.ko | hdmi_dlkm | GPL v2 | - | 23 | 0 | 22 | y |
| audio_machine_trinket.ko | machine_dlkm | GPL v2 | wcd934x_dlkm,wcd937x_dlkm,q6_dlkm,snd_event_dlkm | 76 | 0 | 91 | y |
| audio_mbhc.ko | mbhc_dlkm | GPL v2 | - | 40 | 16 | 39 | y |
| audio_native.ko | native_dlkm | GPL v2 | q6_dlkm,platform_dlkm | 93 | 0 | 92 | y |
| audio_pinctrl_wcd.ko | pinctrl_wcd_dlkm | GPL v2 | - | 22 | 0 | 21 | y |
| audio_platform.ko | platform_dlkm | GPL v2 | q6_dlkm,apr_dlkm | 375 | 12 | 374 | y |
| audio_q6.ko | q6_dlkm | GPL v2 | apr_dlkm | 127 | 335 | 129 | y |
| audio_q6_notifier.ko | q6_notifier_dlkm | GPL v2 | q6_pdr_dlkm | 22 | 4 | 21 | y |
| audio_q6_pdr.ko | q6_pdr_dlkm | GPL v2 | - | 10 | 4 | 9 | y |
| audio_rx_macro.ko | rx_macro_dlkm | GPL v2 | swr_ctrl_dlkm,bolero_cdc_dlkm | 72 | 0 | 73 | y |
| audio_snd_event.ko | snd_event_dlkm | GPL v2 | - | 9 | 6 | 8 | y |
| audio_stub.ko | stub_dlkm | GPL v2 | - | 5 | 0 | 4 | y |
| audio_swr.ko | swr_dlkm | GPL v2 | - | 37 | 27 | 36 | y |
| audio_swr_ctrl.ko | swr_ctrl_dlkm | GPL v2 | swr_dlkm | 83 | 1 | 85 | y |
| audio_tx_macro.ko | tx_macro_dlkm | GPL v2 | swr_ctrl_dlkm,bolero_cdc_dlkm | 77 | 0 | 78 | y |
| audio_usf.ko | usf_dlkm | GPL v2 | apr_dlkm,q6_dlkm | 55 | 0 | 54 | y |
| audio_va_macro.ko | va_macro_dlkm | GPL v2 | bolero_cdc_dlkm | 65 | 0 | 64 | y |
| audio_wcd9335.ko | wcd9335_dlkm | GPL v2 | wcd9xxx_dlkm,mbhc_dlkm,wcd_core_dlkm,wcd_cpe_dlkm,apr_dlkm,swr_ctrl_dlkm,snd_event_dlkm | 161 | 14 | 160 | y |
| audio_wcd934x.ko | wcd934x_dlkm | GPL v2 | swr_ctrl_dlkm,snd_event_dlkm | 151 | 31 | 194 | y |
| audio_wcd937x.ko | wcd937x_dlkm | GPL v2 | - | 66 | 12 | 96 | y |
| audio_wcd937x_slave.ko | wcd937x_slave_dlkm | GPL v2 | - | 7 | 0 | 10 | y |
| audio_wcd9xxx.ko | wcd9xxx_dlkm | GPL v2 | wcd_core_dlkm,q6_dlkm | 80 | 21 | 79 | y |
| audio_wcd_core.ko | wcd_core_dlkm | GPL v2 | - | 136 | 60 | 135 | y |
| audio_wcd_cpe.ko | wcd_cpe_dlkm | GPL v2 | wcd_core_dlkm,q6_dlkm | 67 | 5 | 66 | y |
| audio_wcd_spi.ko | wcd_spi_dlkm | GPL v2 | - | 47 | 0 | 46 | y |
| audio_wglink.ko | wglink_dlkm | GPL v2 | - | 51 | 0 | 50 | y |
| audio_wsa881x.ko | wsa881x_dlkm | GPL v2 | swr_dlkm,wcd_core_dlkm | 77 | 6 | 76 | y |
| audio_wsa_macro.ko | wsa_macro_dlkm | GPL v2 | swr_ctrl_dlkm,bolero_cdc_dlkm | 70 | 2 | 71 | y |
| mpq-adapter.ko | mpq_adapter | GPL v2 | - | 29 | 23 | 28 | y |
| mpq-dmx-hw-plugin.ko | mpq_dmx_hw_plugin | GPL v2 | mpq-adapter | 80 | 12 | 79 | y |
| msm_11ad_proxy.ko | msm_11ad_proxy | GPL v2 | - | 84 | 3 | 83 | y |
| qca_cld3_wlan.ko | wlan | Dual BSD/GPL | - | 416 | 497 | 415 | y |
| rdbg.ko | rdbg | GPL v2 | - | 34 | 0 | 33 | y |
| wil6210.ko | wil6210 | Dual BSD/GPL | msm_11ad_proxy | 258 | 0 | 257 | y |

Totals: 39 modules, 3243 `__versions` entries, 1118 exported symbols (583 audio + 497 qca +
38 others). `depends=` names all resolve to module names except `mpq-dmx-hw-plugin.ko` → `mpq-adapter`
(modinfo name is `mpq_adapter`; cosmetic — `modules.dep` lists `mpq-adapter.ko` correctly).

---

## 3. Import resolution vs Module.symvers

### 3.1 Summary per build

| build | module_layout in symvers | total `__versions` | match (name+CRC) | module-provided (other stock .ko) | mismatch | missing | modules passing |
|---|---|---:|---:|---:|---:|---:|---|
| **r3_103** (r3_79+R3-55 fix, rc=0) | 0x28758ded MATCH | 3243 | **2784** | 459 | **0** | **0** | **39/39** |
| r3_55 (k37+R3-55 fix) | 0x28758ded MATCH | 3243 | 2784 | 459 | 0 | 0 | 39/39 |
| r3_61 / r3_79 / r3_100 (identical) | 0x28758ded MATCH | 3243 | 2737 | 459 | **47** | 0 | 30/39 |
| k37 stock-config (pre-fix) | 0x28758ded MATCH | 3243 | 2737 | 459 | 47 | 0 | 30/39 |
| k35 ginkgo_defconfig | 0x8dccdbb0 **MISMATCH** | 3243 | 984 | 459 | 1800 | 0 | 0/39 |

Distinct symbols resolved by our symvers (r3_103): **957 = 938 exported by `vmlinux` (exactly the
R3-55 "938 critical" list) + 19 exported by modules our kernel also builds as `=m`**
(16 `mpq_adapter_*` from our `mpq-adapter`, 3 `msm_11ad_*` from our `msm_11ad_proxy`).
Distinct module-provided symbols: 399 (all exported by other stock modules).
No stock module imports a symbol that is missing from both our symvers and the stock-module export set
(`missing = 0` everywhere).

### 3.2 Per-module detail (r3_103, and r3_79 mismatch column)

| file | r3_103: total | match | mod-provided | mismatch | missing | r3_79 mismatch |
|---|---:|---:|---:|---:|---:|---|
| audio_adsp_loader.ko | 26 | 23 | 3 | 0 | 0 | 0 |
| audio_apr.ko | 46 | 46 | 0 | 0 | 0 | 0 |
| audio_aw882xx.ko | 70 | 70 | 0 | 0 | 0 | 0 |
| audio_bolero_cdc.ko | 43 | 40 | 3 | 0 | 0 | 0 |
| audio_cpe_lsm.ko | 53 | 53 | 0 | 0 | 0 | 1 |
| audio_hdmi.ko | 23 | 23 | 0 | 0 | 0 | 0 |
| audio_machine_trinket.ko | 76 | 60 | 16 | 0 | 0 | 0 |
| audio_mbhc.ko | 40 | 40 | 0 | 0 | 0 | 0 |
| audio_native.ko | 93 | 37 | 56 | 0 | 0 | 0 |
| audio_pinctrl_wcd.ko | 22 | 22 | 0 | 0 | 0 | 0 |
| audio_platform.ko | 375 | 122 | 253 | 0 | 0 | 1 |
| audio_q6.ko | 127 | 122 | 5 | 0 | 0 | 5 |
| audio_q6_notifier.ko | 22 | 18 | 4 | 0 | 0 | 0 |
| audio_q6_pdr.ko | 10 | 10 | 0 | 0 | 0 | 0 |
| audio_rx_macro.ko | 72 | 67 | 5 | 0 | 0 | 0 |
| audio_snd_event.ko | 9 | 9 | 0 | 0 | 0 | 0 |
| audio_stub.ko | 5 | 5 | 0 | 0 | 0 | 0 |
| audio_swr.ko | 37 | 37 | 0 | 0 | 0 | 0 |
| audio_swr_ctrl.ko | 83 | 74 | 9 | 0 | 0 | 0 |
| audio_tx_macro.ko | 77 | 71 | 6 | 0 | 0 | 0 |
| audio_usf.ko | 55 | 47 | 8 | 0 | 0 | 0 |
| audio_va_macro.ko | 65 | 61 | 4 | 0 | 0 | 0 |
| audio_wcd9335.ko | 161 | 112 | 49 | 0 | 0 | 0 |
| audio_wcd934x.ko | 151 | 147 | 4 | 0 | 0 | 0 |
| audio_wcd937x.ko | 66 | 66 | 0 | 0 | 0 | 0 |
| audio_wcd937x_slave.ko | 7 | 7 | 0 | 0 | 0 | 0 |
| audio_wcd9xxx.ko | 80 | 75 | 5 | 0 | 0 | 2 |
| audio_wcd_core.ko | 136 | 136 | 0 | 0 | 0 | 0 |
| audio_wcd_cpe.ko | 67 | 58 | 9 | 0 | 0 | 2 |
| audio_wcd_spi.ko | 47 | 47 | 0 | 0 | 0 | 0 |
| audio_wglink.ko | 51 | 51 | 0 | 0 | 0 | 0 |
| audio_wsa881x.ko | 77 | 63 | 14 | 0 | 0 | 0 |
| audio_wsa_macro.ko | 70 | 64 | 6 | 0 | 0 | 0 |
| mpq-adapter.ko | 29 | 29 | 0 | 0 | 0 | 0 |
| mpq-dmx-hw-plugin.ko | 80 | 80 | 0 | 0 | 0 | 1 |
| msm_11ad_proxy.ko | 84 | 84 | 0 | 0 | 0 | 5 |
| qca_cld3_wlan.ko | 416 | 416 | 0 | 0 | 0 | 28 |
| rdbg.ko | 34 | 34 | 0 | 0 | 0 | 0 |
| wil6210.ko | 258 | 258 | 0 | 0 | 0 | 2 |

Audio subtotal (33 modules): 2342 versioned imports = **1883 match** + **459 module-provided**,
0 mismatch, 0 missing. Non-audio (6 modules): 901 versioned imports, all match.
Module-provided CRCs were checked against the provider's `__crc_<sym>`: **0 bad CRCs**.

### 3.3 The 9 modules that fail without R3-55 (r3_61/r3_79/r3_100)

| module | mismatches | symbols |
|---|---:|---|
| qca_cld3_wlan.ko | 28 | 23 `icnss_*` + 4 `ipa_*` + `dummy_dma_ops` |
| audio_q6.ko | 5 | `arm_iommu_{attach,detach,create_mapping,release_mapping}_device` + `dummy_dma_ops` |
| audio_wcd9xxx.ko | 2 | `arch_setup_dma_ops`, `dummy_dma_ops` |
| audio_wcd_cpe.ko | 2 | `arch_setup_dma_ops`, `dummy_dma_ops` |
| audio_platform.ko | 1 | `dummy_dma_ops` |
| audio_cpe_lsm.ko | 1 | `dummy_dma_ops` |
| msm_11ad_proxy.ko | 5 | `arm_iommu_*` ×4, `arch_setup_dma_ops` |
| mpq-dmx-hw-plugin.ko | 1 | `dummy_dma_ops` |
| wil6210.ko | 2 | `dummy_dma_ops`, `msm_11ad_dev_init` (exported by our in-tree `msm_11ad_proxy` module; r3_79 CRC `0xf2a19fde` vs stock/wil6210 expected `0x7708dfda`, fixed to `0x7708dfda` in r3_103) |

47 mismatching entries, 34 distinct symbols (33 from `_r3_55/table_33.tsv` + `msm_11ad_dev_init`).
R3-103: all 47 fixed (0 mismatch). On r3_79 30/39 modules (incl. 28/33 audio) would load; on R3-103
39/39.

---

## 4. The 33 pre-fix "critical" symbols → which modules import them

(23 icnss + 4 ipa + 6 arm64 DMA; list `agents_out/_r3_55/table_33.tsv`; all fixed in r3_55 & r3_103.)

| symbol group | importers |
|---|---|
| 23 `icnss_*` (`__icnss_register_driver`, `icnss_{athdiag_read,athdiag_write,ce_free_irq,ce_request_irq,disable_irq,enable_irq,get_ce_id,get_irq,get_soc_info,idle_restart,idle_shutdown,is_qmi_disable,power_off,power_on,set_fw_log_mode,smmu_get_mapping,smmu_map,socinfo_get_serial_number,trigger_recovery,unregister_driver,wlan_disable,wlan_enable}`) | **qca_cld3_wlan.ko only** |
| 4 `ipa_*` (`ipa_setup_sys_pipe`, `ipa_wdi_conn_pipes`, `ipa_wdi_reg_intf`, `ipa_wdi_set_perf_profile`) | **qca_cld3_wlan.ko only** |
| `arm_iommu_attach_device`, `arm_iommu_detach_device`, `arm_iommu_create_mapping`, `arm_iommu_release_mapping` | audio_q6.ko, msm_11ad_proxy.ko |
| `arch_setup_dma_ops` | audio_wcd9xxx.ko, audio_wcd_cpe.ko, msm_11ad_proxy.ko |
| `dummy_dma_ops` | audio_cpe_lsm.ko, audio_platform.ko, audio_q6.ko, audio_wcd9xxx.ko, audio_wcd_cpe.ko, mpq-dmx-hw-plugin.ko, qca_cld3_wlan.ko, wil6210.ko |

Distinct symbols: 23 + 4 + 6 = 33. In r3_103 every module's CRC for all 938 critical symbols matches
(0 mismatching entries; verified independently of R3-55's gate).

---

## 5. Audio subsystem analysis (techpack/audio question)

- **Does ginkgo have `techpack/audio`?** No (`/root/r3_103/src/techpack` absent; `sound/soc/qcom` only
  mainline `lpass-*`, `apq8016_sbc`; no qcacld). Does that block the stock modules? **No.**
- **Inter-module structure**: the 33 audio modules export 583 symbols; 399 distinct symbols are
  imported from other stock audio modules by versioned `__versions` entries (459 entries) and 110 more
  are imported **without** `__versions` entries (12 modules, list below). All of those are exported by
  other stock audio modules, e.g. `audio_apr` imports `audio_notifier_*` ← `audio_q6_notifier`,
  `snd_event_*` ← `audio_snd_event`; `audio_q6` likewise; `audio_wcd934x` imports 44 `wcd9xxx_*`/
  `wcd_mbhc_*`/`wcd_resmgr_*`/`wcd_clsh_*`/`wcdcal_get_fw_cal` symbols ← `audio_wcd_core`,
  `audio_wcd9xxx`, `audio_mbhc`; `audio_wcd937x` imports 31 `swr_*`/`msm_cdc_*`/`wcd_*` symbols;
  `audio_machine_trinket` imports 16 `tasha_*`/`wsa*`/`bolero_*`/`msm_cdc_pinctrl_*`; `audio_aw882xx`
  imports 3 `aw_send_afe_*` ← `audio_q6`; etc. The kernel loader allows unversioned imports
  (`pr_warn_once "no symbol version for %s"` then proceed); they still need the provider module loaded
  first, which `modules.dep` guarantees (§6).
- **Kernel-side imports of the 33 audio modules**: 516 distinct symbols, all present in our
  `r3_103` symvers with matching CRC. Families: `snd_soc_*` 52 (from ginkgo `sound/soc/soc-core.c` +
  ginkgo CAF patches: `snd_soc_register_codec/component/platform`, `snd_soc_dapm_*`, CAF additions
  like `snd_soc_dai_set_channel_map`, `snd_soc_card_change_online_state`, `snd_soc_info_multi_ext`,
  `soc_find_component_locked`), `snd_pcm_*` 12, `snd_ctl_*` 6, other `snd_*` 7, `slim_*` 24
  (`drivers/slimbus`), `msm_ext_disp_register/select_audio_codec` 2
  (`drivers/platform/msm/msm_ext_display.c`), `socinfo_get_{id,version}` 2,
  `subsys_notif_*` 2, `service_notif_*` 2, `of_*` 29, `devm_*` 18, `dma_*` 15, `input_*` 13,
  `pm_*` 11, `regmap_*` 9, `platform_*` 9, `regulator_*` 7, `clk_*` 7, `spi_*` 5, `pinctrl_*` 4,
  `i2c_*` 4, debugfs 6, `__*` 33, other 226. Our config: `CONFIG_SND_SOC=y`,
  `CONFIG_SND_SOC_COMPRESS=y`, `CONFIG_SLIMBUS=y`, `CONFIG_SLIMBUS_MSM_NGD=y`, `CONFIG_RPMSG*`,
  `CONFIG_ICNSS=y`, `CONFIG_QCOM_GLINK*`, `CONFIG_QCOM_QMI_HELPERS=y`, `CONFIG_QCOM_SMD_RPM=y`.
  None of these symbols is missing (0 missing, 0 mismatch on r3_103; pre-fix r3_79 only the 5 audio
  modules listed in §3.3 failed on DMA/icnss CRCs).
- **Answer:** on the R3-103 kernel **0 of 33 audio modules fail to load**; a techpack/audio port is
  NOT needed to load the stock modules — the 33 `.ko`s contain the whole audio stack. (This only
  addresses loadability; binding to juniper DT/firmware/ADSP is a runtime concern, see §8.)

---

## 6. Vermagic, depends chains, loading path

- **Vermagic**: all 39 `.ko`: `4.14.117-perf+ SMP preempt mod_unload modversions aarch64`.
  Our kernel: `kernel.release = 4.14.117-perf+` (`_r3_103/kernel.release`), `CONFIG_SMP=y`,
  `CONFIG_PREEMPT=y`, `CONFIG_MODULE_UNLOAD=y`, `CONFIG_MODVERSIONS=y`; the string
  `4.14.117-perf+ SMP preempt mod_unload modversions aarch64` is present verbatim in
  `_r3_100/Image.gz`. `same_magic()` with `__versions` skips only the release token anyway.
  **Exact match 39/39.**
- **Signature**: `_r3_103/resolved.config`: `CONFIG_MODULES=y`, `CONFIG_MODULE_UNLOAD=y`,
  `CONFIG_MODULE_FORCE_LOAD is not set`, `CONFIG_MODVERSIONS=y`, `CONFIG_MODULE_SIG=y`,
  `CONFIG_MODULE_SIG_ALL=y`, `CONFIG_MODULE_SIG_SHA512=y`, **`# CONFIG_MODULE_SIG_FORCE is not set`**.
  So unsigned/vendor-signed modules load (taint 'E'; modules without `intree=Y` — all audio + qca —
  also taint 'O'). All licenses are GPL-compatible (`GPL v2`, `Dual BSD/GPL`) for the 69 GPL-only
  vmlinux symbols qca_cld3_wlan imports and the GPL-only audio-intermodule symbols.
- **`modules.dep`**: 39 lines, `modules.dep` lists both direct and transitive deps. Verified: for
  every module, the set of stock modules exporting any symbol it imports (versioned or not) is a
  subset of its `modules.dep` dep list ∪ itself — **0 violations**; every referenced file exists.
  `modules.dep` references `/vendor/lib/modules/<file>.ko`, matching the device path.
- **Stock load path** (`E:/wsl/stock/tree/vendor/etc/init/hw/init.target.rc`):
  line 31 `exec u:r:vendor_modprobe:s0 -- /vendor/bin/modprobe -a -d /vendor/lib/modules audio_wglink audio_q6_pdr … audio_cpe_lsm audio_wcd_cpe` (28 audio modules, deps resolved via `modules.dep`);
  line 37 `modprobe -a -d /vendor/lib/modules audio_aw882xx`;
  line 168 `insmod /vendor/lib/modules/qca_cld3_wlan.ko` (no deps);
  `init.qcom.rc:56` `modprobe -a -d /vendor/lib/modules msm_11ad_proxy`;
  `vendor.qti.hardware.wigig.supptunnel@1.0-service.rc` `modprobe -d /vendor/lib/modules wil6210 …`.
  There is **no `modules.load`**; loading is via vendor init rc + `modules.dep`.
- `depends=` modinfo caveat: `audio_apr.ko` (and 11 others) have `depends=` that omit modules whose
  symbols they import *without* `__versions` entries; `modules.dep` covers them, and `modprobe` uses
  `modules.dep`, not modinfo, so this is harmless.

---

## 7. `qca_cld3_wlan.ko` detail

- modinfo: `name=wlan`, `license=Dual BSD/GPL`, `description=WLAN HOST DEVICE DRIVER`,
  `author=Qualcomm Atheros, Inc.`, `depends=`, no `intree=`, vermagic exact match.
- 416 versioned imports, 416/416 CRC-match in r3_103 (and 416/416 in stock `Module.symvers.juniper`):
  - `cfg80211_*`/`__cfg80211_*` 31 + `ieee80211_{get_channel,channel_to_frequency,frequency_to_channel,hdrlen}` 4
    + `wiphy_*` 4 + `regulatory_set_wiphy_regd`, `wireless_send_event` = 41 WLAN-stack symbols —
    supplied by in-kernel **cfg80211** (`CONFIG_CFG80211=y`; `CONFIG_CFG80211_INTERNAL_REGDB=y`,
    `CONFIG_CFG80211_CERTIFICATION_ONUS=y`). **No mac80211 dependency** (`CONFIG_MAC80211` not set;
    `ieee80211_*` helpers used are the ones cfg80211 exports).
  - `icnss_*` 25, `ipa_*` 19, `cnss_*` 7, `wcnss_*` 2, `cld80211_*` 1 — supplied by built-in
    `CONFIG_ICNSS=y`, IPA v3 (`drivers/platform/msm/ipa`), cnss, `CONFIG_WCNSS_MEM_PRE_ALLOC=y`.
  - 321 generic kernel symbols (net, skb, workqueue, crypto, pci, debugfs, …).
- 497 exports are the driver's internal QDF/HDD/WMA/HTT symbols (used by no other stock module).
- Verdict: **stock qca_cld3_wlan.ko loads on the R3-103 kernel as-is**; a qcacld-3.0 source port
  (LineageOS 4.14.357) is **not required** for loading. Runtime still needs the vendor firmware
  (`/vendor/firmware/wlan/qca_cld*`), `icnss` bring-up and the juniper WLAN DT node (both present in
  our config/stock DT lineage).

---

## 8. Verdict table

| module group | loadable on R3-103 custom kernel now (MODULE_SIG_FORCE off)? | what it needs if not |
|---|---|---|
| 33 `audio_*.ko` | **YES — 33/33** (all 2342 versioned imports resolved: 1883 kernel matches + 459 from other audio modules; 0 mismatch, 0 missing; vermagic/layout OK) | nothing for loading. No techpack/audio port needed. (On r3_79/r3_100 without R3-55: 5/33 fail — audio_q6, audio_wcd9xxx, audio_wcd_cpe, audio_platform, audio_cpe_lsm; r3_103 fixes them.) |
| `qca_cld3_wlan.ko` | **YES** (416/416 match: cfg80211 41, icnss/ipa/cnss/wcnss 54, generic 321) | nothing for loading; cfg80211 is built-in `=y`. (On r3_79/r3_100: fails with 28 icnss/ipa/dma CRC mismatches.) |
| `wil6210.ko`, `msm_11ad_proxy.ko`, `mpq-adapter.ko`, `mpq-dmx-hw-plugin.ko` | **YES — 4/4 on r3_103** (901 non-audio imports all match; wil6210+mpq-dmx match r3_103's exports from our `=m` `msm_11ad_proxy`/`mpq-adapter`) | caveat: our kernel also builds `msm_11ad_proxy`/`mpq-adapter`/`mpq-dmx-hw-plugin`/`lcd`/`msm-geni-ir` as `=m` — don't load both a stock and an in-tree module exporting the same names (duplicate-symbol `-EEXIST`); pick one set (stock vendor ones work). |
| `rdbg.ko` | **YES** (34/34 match) | — |
| all 39 | **YES on R3-103** (39/39) | On r3_61/r3_79/r3_100: 9/39 fail (47 CRC mismatches, §3.3) → must ship the R3-55 header patch (= R3-103). On ginkgo_defconfig (k35): 0/39 (`module_layout` 0x8dccdbb0 ≠ 0x28758ded). On LineageOS 4.14.357: 0/39 (module_layout differs). |

**Bottom line for crDroid:** keep the stock vendor modules (`/vendor/lib/modules`) and the stock
juniper-defconfig-derived kernel (R3-103 lineage, `CONFIG_MODULE_SIG_FORCE=n`, `CONFIG_MODVERSIONS=y`,
`CONFIG_CFG80211=y`, `CONFIG_SND_SOC=y`, `CONFIG_SLIMBUS=y`, `CONFIG_ICNSS=y`). With the R3-55 ABI
patch all 39 stock `.ko` load; no in-tree audio/WLAN driver port is needed for loadability. An
in-tree techpack/audio + qcacld port (from LineageOS) would only be needed if one abandons the stock
vendor modules.

## 9. Caveats (not loadability)

- Loading ≠ working: audio needs ADSP/QMI/firmware + `audio_machine_trinket` DT bindings; WLAN needs
  `icnss` firmware + vendor firmware files + DT; verified only offline (no phone/adb).
- Taint: vendor-signed modules → `TAINT_UNSIGNED_MODULE` ('E') unless the stock vendor certificate is
  added to `CONFIG_SYSTEM_TRUSTED_KEYS`/`CONFIG_MODULE_SIG_ALL` (r3_33 §5.1); OOT taint ('O') for all
  audio + qca (no `intree=Y`).
- 12 audio modules carry 110 undefined symbols without `__versions` entries (audio_apr 5,
  audio_aw882xx 3, audio_cpe_lsm 3, audio_machine_trinket 16, audio_q6 3, audio_rx_macro 2,
  audio_swr_ctrl 3, audio_tx_macro 2, audio_wcd934x 44, audio_wcd937x 31, audio_wcd937x_slave 4,
  audio_wsa_macro 2); all are exported by other stock audio modules listed in `modules.dep`; loader
  prints a one-time `no symbol version for <sym>` warning and proceeds.
- Kernel's own modules built as `=m` (`msm_11ad_proxy`, `mpq-adapter`, `mpq-dmx-hw-plugin`,
  `msm-geni-ir`, `lcd/backlight`) duplicate stock-vendor module names/symbols; ensure only one set is
  loaded.

## 10. Reproduction

```
python agents_out/_r3_106/audit_modules.py            # writes agents_out/_r3_106/audit.json + stdout tables
```
`agents_out/_r3_103/Module.symvers`, `resolved.config`, `kernel.release` were copied from WSL
`/root/r3_103/out` (R3-103 build rc=0, 2026-12-21 14:53Z).
