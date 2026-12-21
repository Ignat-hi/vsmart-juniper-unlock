# R3-55 — Track A stock-module CRC/ABI repair (33 critical vmlinux symbols → 0)

Scope: host-only (no phone). Input: R3-33's 33-symbol mismatch table (`agents_out/r3_33_module_abi.md`),
stock `root/dump/Module.symvers.juniper` / `root/dump/vmlinux.elf`, CAF msm-4.14 reference tags, and the
R3-37 ginkgo tree/build (`/root/k35/src`, `/root/k37/out`, read-only). All my work is under `/root/r3_55`
and `agents_out/_r3_55/`.

---

## 0. Verdict

1. **All 33 critical CRCs are fixed.** Two independent causes, both header generations:
   - **fast-SMMU headers (23 icnss + 6 arm64 DMA, plus 74 non-critical exports)**: ginkgo carries the
     pre-03800 CAF `dma-mapping-fast.h` / `io-pgtable-fast.h` (`av8l_fast_iopte *pgtbl_pmds`,
     `is_smmu_pt_coherent`, old `av8l_fast_*_public` API). Stock is **CAF
     LA.UM.8.11.r1-03800-NICOBAR.0** (`struct io_pgtable_ops *pgtbl_ops`, new
     `av8l_fast_*_public(struct io_pgtable_ops *, iova, ...)` API).
   - **IPA enum (4 critical ipa + 45 other ipa-family exports)**: ginkgo's `include/uapi/linux/msm_ipa.h`
     `enum ipa_client_type` ends at `IPA_CLIENT_MHI_PRIME_DPL_PROD = 102`; stock adds
     `IPA_CLIENT_MHI_LOW_LAT_PROD = 104`, `IPA_CLIENT_MHI_LOW_LAT_CONS = 105`,
     `IPA_CLIENT_MHI_QDSS_CONS = 107` (gaps 103/106 reserved), `IPA_CLIENT_MAX` 103 → 108 — exact match
     to CAF 03800 `msm_ipa.h`.
2. **Minimal ABI fix = 3 headers** (`dma-mapping-fast.h`, `io-pgtable-fast.h`, `msm_ipa.h`); verified
   with a genksyms oracle on the pristine k35 tree + header-only overlay: 5/5 tested TUs go to 100 %
   stock CRC match (dmamap 0→6/6, icnss 5→28/28, ipa_api 124→157/157, ipa_wdi3 9→12/12, geni 20→37/37).
3. **Shipped patch = 9 whole files from CAF 03800** (`agents_out/_r3_55/r3_55_stock_abi_headers.patch`,
   1138 lines): the 3 ABI headers plus `include/linux/iommu.h`, `drivers/iommu/io-pgtable.h` and the
   four fast-SMMU `.c` files (`dma-mapping-fast.c`, `io-pgtable-fast.c`, `arm-smmu.c`,
   `arch/arm64/mm/dma-mapping.c`) so the tree still compiles and is runtime-consistent with the new
   headers. The `.c` changes do not affect CRCs.
4. **Full arm64 build rc=0** (`/root/r3_55/build.sh`, clang 12.0.5, config identical to R3-37's).
   `compare_symvers.py` gate: `module_layout` = `0x28758ded` **MATCH**; **critical 938/938 match,
   0 mismatch, 0 missing** (was 905/33/0); overall 10,665 match / 762 pre-existing non-critical
   mismatch (was 10,558/869); **107 symbols fixed, 0 newly broken**; only_in_stock 32 / only_in_new 54
   unchanged.
5. **No module rebuild is needed** — `qca_cld3_wlan.ko` and the other 8 affected stock modules load
   against the fixed kernel ABI. The ginkgo tree has no qcacld/qca-wifi source at all, so a rebuild
   would mean back-porting LineageOS 4.14.357 `drivers/staging/qcacld-3.0` (large, plus vendor-signing
   constraint `CONFIG_MODULE_SIG_FORCE=y`); not necessary and not attempted.

---

## 1. Method

- **genksyms oracle** (`/root/r3_55/tools/genksyms_dbg.sh <outdir> <src.c> <prefix>`, binary
  `/root/r3_55/tools/genksyms_bin`): takes the real compile command from `/root/k37/out/.../.<obj>.cmd`,
  strips `-c -o`, optionally prepends `-I$OVERLAY`, adds `-E -D__GENKSYMS__`, pipes the preprocessed
  source through `genksyms -d -T <symtypes> -r /dev/null`. `SRCROOT` defaults to the pristine
  `/root/k35/src`, so an oracle run changes nothing on disk. Output `<prefix>.crcs` lists
  `__crc_<sym> = 0x...;`.
- **Header-only overlay** `/root/r3_55/ov_03800/include/linux/{dma-mapping-fast.h, io-pgtable-fast.h,
  msm_ipa.h}` = CAF 03800 copies (md5 `6e277532…`, `26938af3…`, `d48aad3d…`). `-I` precedence makes
  these override the ginkgo headers for the TU under test.
- **Stock truth**: `root/dump/Module.symvers.juniper` (11,459 exports; R3-33 showed it is the exact
  stock vmlinux export table) and `root/dump/vmlinux.elf` symbol/relocation dumps.
- **CAF reference**: `https://gitlab.com/codeaurora-mirror/quic/la/kernel/msm-4.14` (mirror of
  `git.codelinaro.org/clo/la/kernel/msm-4.14`), partial clone
  (`--depth 1 --filter=blob:none`, 2.4 MB) in `/root/r3_55/refs/cafgit`, tag
  **`LA.UM.8.11.r1-03800-NICOBAR.0`** = commit `8692ef0eeff9f6864cba0c602f141010cb4f25f1`. Tags
  03300/04300/04800/05000 were also compared to rule out later revisions.

### Oracle result (pristine k35 + 3-header overlay vs stock)

| TU | exports in stock symvers | k37 match | 03800-overlay match |
|---|---|---|---|
| `drivers/iommu/dma-mapping-fast.c` | 6 | 0 | **6 / 6** |
| `drivers/soc/qcom/icnss.c` | 28 | 5 | **28 / 28** |
| `drivers/platform/msm/ipa/ipa_v3/ipa_api.c` | 157 | 124 | **157 / 157** |
| `drivers/platform/msm/ipa/ipa_v3/ipa_wdi3.c` | 12 | 9 | **12 / 12** |
| `drivers/platform/msm/qcom-geni-se.c` | 37 | 20 | **37 / 37** |

`soc/qcom/icnss.c` and `qcom-geni-se.c` are the only tested TUs that include `<asm/dma-iommu.h>`
(line 15 in both), which is the discriminator (see §2.3). Oracle files:
`agents_out/_r3_55/oracle/{dmamap,icnss,ipa_api,ipa_wdi3,geni}_{k37,ov03800}.crcs` + `summary.txt`.

---

## 2. Root cause A — fast-SMMU headers (23 icnss + 6 arm64 DMA + 74 non-critical)

### 2.1 Stock kernel is CAF 03800 fast-SMMU

Stock `vmlinux.elf` defines the new fast-SMMU API symbols (LOCAL/static in vmlinux):
`av8l_fast_iova_coherent_public`, `av8l_fast_iova_to_phys_public`, `av8l_fast_map_public`,
`av8l_fast_unmap_public` — they do **not** exist in k37 (ginkgo pre-03800) and they do exist in CAF
03800 `drivers/iommu/io-pgtable-fast.c`. The 03800 versions of all fast-SMMU files are unchanged in
CAF 04800, so the generation is pinned at 03800 (04300/05000 not applicable: 04300's `ipa_wdi3.h`
differs and does not match stock).

### 2.2 Exact header deltas ginkgo → 03800 (these flip the CRCs)

- `include/linux/dma-mapping-fast.h` (md5 `fbd4a23f` → `6e277532`): in
  `struct dma_fast_smmu_mapping`: `av8l_fast_iopte *pgtbl_pmds;` → `struct io_pgtable_ops *pgtbl_ops;`
  and the `int is_smmu_pt_coherent;` member is deleted; forward-declares `struct io_pgtable_ops`.
- `include/linux/io-pgtable-fast.h` (md5 `ed8f3ee6` → `26938af3`): `iopte_pmd_offset()` macro
  removed; replaced public API (with `#ifdef CONFIG_IOMMU_IO_PGTABLE_FAST` and `#else` stubs):
  `int av8l_fast_map_public(struct io_pgtable_ops *ops, unsigned long iova, phys_addr_t paddr,
  size_t size, int prot)`, `void av8l_fast_unmap_public(struct io_pgtable_ops *ops, unsigned long iova,
  size_t size)`, `bool av8l_fast_iova_coherent_public(struct io_pgtable_ops *ops, unsigned long iova)`,
  `phys_addr_t av8l_fast_iova_to_phys_public(struct io_pgtable_ops *ops, unsigned long iova)`;
  `av8l_fast_clear_stale_ptes(struct io_pgtable_ops *ops, u64 base, u64 start, u64 end, bool skip_sync)`.
- Supporting files (compile/runtime consistency; not CRC-bearing by themselves):
  - `include/linux/iommu.h` (`d74dd672` → `d3c61542`): `struct iommu_pgtbl_info { void *pmds; }` →
    `{ void *ops; }`.
  - `drivers/iommu/io-pgtable.h` (`fd18c66b` → `141dd936`): `struct io_pgtable_cfg` gains
    `dma_addr_t iova_base; dma_addr_t iova_end;`.
  - `drivers/iommu/dma-mapping-fast.c` (`fa2bd9dd` → `1b2f4244`), `drivers/iommu/io-pgtable-fast.c`
    (`1f0e0d9d` → `9f1213a9`), `drivers/iommu/arm-smmu.c` (`e6f31b04` → `3c9b9fb5`),
    `arch/arm64/mm/dma-mapping.c` (`63c9ec4e` → `e79c7e01`): ported to the new API
    (`info->ops = smmu_domain->pgtbl_ops;`, `.iova_base/.iova_end` initializers, `DOMAIN_ATTR_GEOMETRY`,
    `av8l_fast_map_public(mapping->pgtbl_ops, iova, ...)` etc.).

### 2.3 Why 23 icnss and 6 arm64-DMA exports are sensitive

`arch/arm64/include/asm/dma-iommu.h` includes `<linux/dma-mapping-fast.h>` and embeds
`struct dma_fast_smmu_mapping *fast;` in `struct dma_iommu_mapping`. `struct device` (arm64) reaches
`struct dma_iommu_mapping *mapping` via `dev_archdata`. genksyms expands a type **per translation
unit**: if the TU has seen the full definition (it includes `<asm/dma-iommu.h>`), every exported
prototype that mentions `struct device` expands `struct dma_iommu_mapping` → `struct
dma_fast_smmu_mapping` and its members, so the CRC changes when `pgtbl_pmds`/`is_smmu_pt_coherent`
change. If the TU never includes the header, genksyms prints `struct dma_iommu_mapping { UNKNOWN }`
and the CRC is insensitive. Confirmed by the `-D` expansion dumps:
- `icnss.c` includes `<asm/dma-iommu.h>` (line 15) → full `dma_fast_smmu_mapping` body in the export
  expansion → 23 of 28 exports change (the 5 that already matched stock do not reference `struct
  device`).
- `arch/arm64/mm/dma-mapping.c` (6 exports: `dummy_dma_ops`, `arch_setup_dma_ops`,
  `arm_iommu_create_mapping`, `arm_iommu_release_mapping`, `arm_iommu_attach_device`,
  `arm_iommu_detach_device`) → 0/6 matched k37, 6/6 with the overlay.
- `drivers/iommu/dma-mapping-fast.c` / `iommu.c` / `core.c` show `{ UNKNOWN }` — which is why other
  exports taking `struct device` were not affected.
- Other TUs that include `<asm/dma-iommu.h>` and export `struct device`-taking functions become
  fixed as a side effect (all were among the 869 non-critical k37 mismatches): `qcom-geni-se.c` (17),
  `pci-msm.c` (8), `dwc3-msm.c` (1), `msm_vidc_res_parse.c` (1), `qce50.c` (1),
  `compat_qcedev.c` (1), `ipa_api.c` teth_bridge exports (3, see also §3).

---

## 3. Root cause B — `include/uapi/linux/msm_ipa.h` `enum ipa_client_type` (4 critical ipa)

- Ginkgo enum ends: `… IPA_CLIENT_MHI_PRIME_DPL_PROD = 102, };` with
  `#define IPA_CLIENT_MAX (IPA_CLIENT_MHI_PRIME_DPL_PROD + 1)` (= 103).
- Stock adds `IPA_CLIENT_MHI_LOW_LAT_PROD = 104`, `IPA_CLIENT_MHI_LOW_LAT_CONS = 105`,
  `IPA_CLIENT_MHI_QDSS_CONS = 107` and `IPA_CLIENT_MAX (IPA_CLIENT_MHI_QDSS_CONS + 1)` (= 108).
  Confirmed from stock `vmlinux.elf`: the `ipa_clients_strings` array resolved through `.rela.dyn`
  has 108 entries 0..107 with placeholder names at 103 and 106 (consistent with the `RESERVERD`
  comments in CAF 03800's header).
- genksyms writes enum member names **and numeric values** into the CRC stream (`enum ipa_client_type
  { IPA_CLIENT_HSIC1_PROD = 0 , … }`), so every exported prototype/struct that reaches
  `enum ipa_client_type` flips: `ipa_sys_connect_params`, `ipa_wdi_perf_profile`,
  `ipa_wdi_reg_intf_in_params` (`alt_dst_pipe`), `ipa_flt_rule` / `ipa_rt_rule` add-rule paths,
  `ipa_wigig_*`, **teth_bridge** (exported from `ipa_api.c`), etc.
- CAF 03800 `msm_ipa.h` md5 `d48aad3d` matches stock exactly (also adds `IPA_IOCTL_PDN_CONFIG`,
  `enum ipa_peripheral_event`, `enum ipa_pdn_config_event`, `struct ipa_ioc_pdn_config`, macro
  extensions — harmless additions). **CAF 04800 `msm_ipa.h` must NOT be used**: it adds
  `IPA_CLIENT_MHI_QDSS_PROD = 106`, `WLAN2_CONS1 = 109`, `RTK_ETHERNET 110/111` and does not match
  stock. `ipa.h` and `ipa_wdi3.h` in ginkgo already match stock (CAF 03300/03800 are identical);
  CAF 04300's `ipa_wdi3.h` differs (`is_tx1_used`) and matches neither.

---

## 4. Patch

`agents_out/_r3_55/r3_55_stock_abi_headers.patch` (1138 lines, `patch -p1` in the kernel root; also
copied to `/root/r3_55/patches/r3_55_stock_abi_headers.patch`). It replaces 9 files with the CAF
03800 copies; per-file diffs are in `/root/r3_55/patches/*.diff`.

| file | ginkgo md5 | CAF 03800 md5 |
|---|---|---|
| `include/linux/dma-mapping-fast.h` | `fbd4a23f` | `6e277532` |
| `include/linux/io-pgtable-fast.h` | `ed8f3ee6` | `26938af3` |
| `include/linux/iommu.h` | `d74dd672` | `d3c61542` |
| `include/uapi/linux/msm_ipa.h` | `273f49c5` | `d48aad3d` |
| `drivers/iommu/dma-mapping-fast.c` | `fa2bd9dd` | `1b2f4244` |
| `drivers/iommu/io-pgtable-fast.c` | `1f0e0d9d` | `9f1213a9` |
| `drivers/iommu/io-pgtable.h` | `fd18c66b` | `141dd936` |
| `drivers/iommu/arm-smmu.c` | `e6f31b04` | `3c9b9fb5` |
| `arch/arm64/mm/dma-mapping.c` | `63c9ec4e` | `e79c7e01` |

Only the 3 headers in §2.2/§3 are ABI-relevant (proven by the header-only oracle). The other 6 files
are in the bundle because the ginkgo code does not compile against the new headers: build #3 failed
with `drivers/iommu/arm-smmu.c:3503:9: error: no member named 'pmds' in 'struct iommu_pgtbl_info'`
until `arm-smmu.c` was ported; the `.c` ports also keep the kernel runtime-consistent with the
03800 struct layouts. The `arch/arm64/mm/dma-mapping.c` hunk also drops a `kref_get` in the
already-initialised path (a 03800 functional fix, no CRC effect).

---

## 5. Build and gate evidence

Build (`/root/r3_55/build.sh`; env `/root/k37/env_clang12_android.sh`, clang-r416183b = clang 12.0.5,
`ARCH=arm64`, `CLANG_TRIPLE=aarch64-linux-gnu-`, `CROSS_COMPILE=aarch64-linux-android-`):

```
make O=/root/r3_55/out ARCH=arm64 olddefconfig      # diff vs /root/k37/out/.config: 0 lines
make O=/root/r3_55/out ARCH=arm64 -j20 HOSTCFLAGS="$HOSTCFLAGS" CC=clang
```

Two ginkgo-build quirks that must be worked around on the make command line:
- `CC=clang` — ginkgo `Makefile:398` does `CC = $(PYTHON) $(srctree)/scripts/gcc-wrapper.py …`,
  a Python-2 script that fails under Python 3.
- `HOSTCFLAGS="$HOSTCFLAGS"` — top `Makefile:366` resets `HOSTCFLAGS`, dropping the `-fcommon` from
  the env; without it `scripts/dtc` fails with `multiple definition of 'yylloc'`.

Result: `BUILD_RC=0` (log `/root/r3_55/logs/build.log`, `olddefconfig` log + `config.diff` alongside),
vmlinux 269,879,632 bytes, `Module.symvers` 11,481 lines. Only warning in the log:
`EXPORT symbol "gsi_write_channel_scratch" [vmlinux] version generation failed` — pre-existing in
R3-37's build. CRC values are produced by the kernel's own genksyms on preprocessed source, so the
clang 12.0.5 vs stock clang 8.0.12 difference does not affect them (all 33 stock CRCs reproduce
exactly).

`compare_symvers.py` (`agents_out/_r3_modabi/compare_symvers.py`, run on
`agents_out/_r3_55/Module.symvers.r3_55`, which is byte-identical to `/root/r3_55/evidence/Module.symvers.r3_55`,
sha256 `27d53e0bc7fde8c1d0d62f73e3de0c71d1bb6ebb664c563ca07161455b0655a7`):

| gate | R3-37 baseline (k37) | R3-55 (fixed) |
|---|---|---|
| common symbols | 11427 | 11427 |
| match | 10558 | **10665** |
| mismatch | 869 | **762** |
| module_layout (0x28758ded) | MATCH | **MATCH** |
| critical (938 imported by stock modules) | 905 match / 33 mismatch / 0 missing | **938 / 0 / 0** |
| only_in_stock / only_in_new | 32 / 54 | 32 / 54 |

Fixed symbols: **107** = 46 ipa + 23 icnss + 17 geni (`qcom-geni-se.c`) + 8 msm pcie + 6 arm64 DMA +
3 `teth_bridge` (`ipa_api.c`) + 4 single (`qce_open`, `compat_qcedev_ioctl`,
`msm_dwc3_reset_ep_after_lpm`, `msm_vidc_load_u32_table`); 0 newly broken
(`agents_out/_r3_55/fixed_107.txt`, `compare_k37_gate.txt`, `compare_r3_55_gate.txt`,
`compare_r3_55_all.txt`).

### The 33 critical symbols before/after (`table_33.tsv`)

| symbol | stock CRC | k37 CRC | r3_55 CRC | status |
|---|---|---|---|---|
| `__icnss_register_driver` | 0x36201738 | 0x9b3a598b | 0x36201738 | MATCH |
| `arch_setup_dma_ops` | 0x21166b57 | 0xfae4f2d7 | 0x21166b57 | MATCH |
| `arm_iommu_attach_device` | 0x70c52aa5 | 0xadd8e787 | 0x70c52aa5 | MATCH |
| `arm_iommu_create_mapping` | 0x3068dc09 | 0xa78df21b | 0x3068dc09 | MATCH |
| `arm_iommu_detach_device` | 0x8c6f3689 | 0xf0937522 | 0x8c6f3689 | MATCH |
| `arm_iommu_release_mapping` | 0x500218aa | 0x52d95f84 | 0x500218aa | MATCH |
| `dummy_dma_ops` | 0xaa11e1fe | 0xecb34f7b | 0xaa11e1fe | MATCH |
| `icnss_athdiag_read` | 0x68c0238d | 0xccb88e0d | 0x68c0238d | MATCH |
| `icnss_athdiag_write` | 0x85c4c674 | 0x50f26f75 | 0x85c4c674 | MATCH |
| `icnss_ce_free_irq` | 0x4ee3551b | 0x3aea3ead | 0x4ee3551b | MATCH |
| `icnss_ce_request_irq` | 0xd6e5aefd | 0xb00de47f | 0xd6e5aefd | MATCH |
| `icnss_disable_irq` | 0xdb779fae | 0x36410708 | 0xdb779fae | MATCH |
| `icnss_enable_irq` | 0xeaccbad8 | 0x4050a4b4 | 0xeaccbad8 | MATCH |
| `icnss_get_ce_id` | 0x2a3f53b5 | 0x9edac161 | 0x2a3f53b5 | MATCH |
| `icnss_get_irq` | 0x5765ef2c | 0x06c4d5da | 0x5765ef2c | MATCH |
| `icnss_get_soc_info` | 0x4e2aef83 | 0xafef4d07 | 0x4e2aef83 | MATCH |
| `icnss_idle_restart` | 0xa977b042 | 0x24a00c44 | 0xa977b042 | MATCH |
| `icnss_idle_shutdown` | 0x61e846f3 | 0xbc8eeef5 | 0x61e846f3 | MATCH |
| `icnss_is_qmi_disable` | 0x4a21d75a | 0xe4466ed2 | 0x4a21d75a | MATCH |
| `icnss_power_off` | 0x0c755224 | 0x5cec9eb1 | 0x0c755224 | MATCH |
| `icnss_power_on` | 0x90dafd36 | 0x9d65163f | 0x90dafd36 | MATCH |
| `icnss_set_fw_log_mode` | 0x0293e1f6 | 0xbdd4664c | 0x0293e1f6 | MATCH |
| `icnss_smmu_get_mapping` | 0x26dad569 | 0xe8c8cd91 | 0x26dad569 | MATCH |
| `icnss_smmu_map` | 0x67ba6812 | 0xeadec4a0 | 0x67ba6812 | MATCH |
| `icnss_socinfo_get_serial_number` | 0xd4c9e6a2 | 0x254eb753 | 0xd4c9e6a2 | MATCH |
| `icnss_trigger_recovery` | 0xcccd161e | 0x8873f4eb | 0xcccd161e | MATCH |
| `icnss_unregister_driver` | 0xc7231908 | 0xec2ca711 | 0xc7231908 | MATCH |
| `icnss_wlan_disable` | 0x1ccfe1aa | 0xfdd9ea63 | 0x1ccfe1aa | MATCH |
| `icnss_wlan_enable` | 0x4b6fcd7a | 0xe9427528 | 0x4b6fcd7a | MATCH |
| `ipa_setup_sys_pipe` | 0x9d7ddcb2 | 0x74e5c6ce | 0x9d7ddcb2 | MATCH |
| `ipa_wdi_conn_pipes` | 0xdb9a964a | 0x1bc55cd1 | 0xdb9a964a | MATCH |
| `ipa_wdi_reg_intf` | 0xc638ec54 | 0xabc21b75 | 0xc638ec54 | MATCH |
| `ipa_wdi_set_perf_profile` | 0x03cc9e66 | 0xe10dc738 | 0x03cc9e66 | MATCH |

### qca_cld3_wlan.ko and the other 8 stock modules

The 9 stock modules that imported the 33 symbols (`qca_cld3_wlan.ko`, `audio_q6.ko`,
`audio_platform.ko`, `audio_wcd9xxx.ko`, `audio_wcd_cpe.ko`, `audio_cpe_lsm.ko`,
`msm_11ad_proxy.ko`, `wil6210.ko`, `mpq-dmx-hw-plugin.ko`) now see stock CRCs for **every** symbol
they import (938/938) and for `module_layout`, so **the wlan module does not need a rebuild**.
Rebuild feasibility, for the record: the ginkgo tree has no `qcacld`/`qca-wifi`/techpack source
(`find` empty); only LineageOS lineage-24.0 (4.14.357) has `drivers/staging/qcacld-3.0` (per R3-33),
which is a large backport over ~3 years of kernel API drift and would still need the vendor signing
key because the stock kernel enforces `CONFIG_MODULE_SIG_FORCE=y` (R3-33 §0.1) — no gain over the
fixed ABI, not attempted.

---

## 6. Residual mismatches and known gaps

- **762 remaining mismatches** are all pre-existing (not introduced by the patch: 0 newly broken)
  and none is imported by any stock module (critical 938/938 match). Distribution: drm 400, mmc 102,
  phy 51, sdhci 34, sdio 29, led 25, genphy 20, power 17, device 17, of 14, mdiobus 13, etc. — the
  full list is `agents_out/_r3_55/compare_r3_55_all.txt`. They are out of scope for Track A
  (nothing in the stock vendor modules needs them); out-of-tree modules built **against this tree**
  get consistent CRCs from its own generated `Module.symvers`.
- `only_in_stock: 32` (stock exports absent from the ginkgo build, none critical) and
  `only_in_new: 54` unchanged.
- **32-bit `arch/arm` not updated**: `arch/arm/mm/dma-mapping.c` and
  `arch/arm/include/asm/dma-iommu.h` also reference the fast-SMMU structures, but `CONFIG_ARM` is
  not set in the juniper config; the build is arm64-only. A 32-bit build would need the 03800
  `arch/arm` counterparts too.
- The bundle is a whole-file 03800 sync of the fast-SMMU subsystem; it pins the kernel ABI to stock
  (proven by CRCs) and compiles cleanly, but it is not a byte-level diff against the stock vendor
  .c sources (stock built from `/home/vsmart/qb10_8815/workspace/JUNIPER_OPEN/android/kernel/msm-4.14`),
  so runtime equivalence of the fast-SMMU implementation rests on the CAF tag identity, not on a
  stock source leak.
- `/root/r3_55/out` (2.3 GB) was removed after archiving `Module.symvers.r3_55`, `config.r3_55` and
  `SHA256SUMS` under `/root/r3_55/evidence/`; `/root/r3_55/src` (patched tree, 976 MB), `patches/`,
  `work/` (genksyms artifacts), `tools/` and `refs/` are kept for reproduction.

---

## 7. Evidence index (`agents_out/_r3_55/`)

| file | content |
|---|---|
| `r3_55_stock_abi_headers.patch` | 9-file patch against ginkgo 4.14.117 (1138 lines) |
| `table_33.tsv` | stock / k37 / r3_55 CRCs for the 33 critical symbols |
| `compare_k37_gate.txt` | baseline gate output (905/33/0) |
| `compare_r3_55_gate.txt` | fixed gate output (938/0/0, module_layout MATCH) |
| `compare_r3_55_all.txt` | full 762 remaining mismatches |
| `fixed_107.txt` | all 107 symbols fixed by the patch (stock vs k37 CRC) |
| `build_and_gate_summary.txt` | build command, rc, sizes, gate block |
| `caf_03800_files_md5.txt` | CAF tag/commit, file list, before/after md5 |
| `Module.symvers.r3_55` | final build export table (`compare_symvers.py` input) |
| `SHA256SUMS.r3_55` | sha256 of Module.symvers + config |
| `oracle/*.crcs`, `oracle/summary.txt` | genksyms oracle outputs (k37 vs 03800 header overlay) |

Reproduce: apply the patch to the ginkgo tree, run `/root/r3_55/build.sh`, then
`python -I -X utf8 agents_out/_r3_modabi/compare_symvers.py agents_out/_r3_55/Module.symvers.r3_55`
(expect `critical … match=938 mismatch=0 missing=0`).
