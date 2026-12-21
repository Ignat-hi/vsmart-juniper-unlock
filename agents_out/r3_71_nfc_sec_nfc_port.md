# R3-71 — NFC `sec_nfc` port (Vsmart Joy 4 / juniper, SM6125) into ginkgo-q-oss 4.14.117

**Result: DONE — R3-54's NFC port verified and full build confirmed rc=0, ABI gate unchanged.**
Fresh replacement for R3-54 (which died on context overflow). Host-only (no adb, no commit/push,
no phone touched). Everything is under `/root/r3_54` (WSL Debian), `agents_out/_r3_54/`,
`agents_out/_r3_71/`, and this report.

## 0. Task / premises — two corrections

- **The full build was NOT missing.** The brief said R3-54 died "just before the full vmlinux+modules build",
  but the host log `agents_out/_r3_54/build_all.log` (mtime 11:53) ends with `BUILD_RC=0 ELAPSED=140s`, and
  `/root/r3_54/out` holds `Image`/`Image.gz`, `vmlinux`, `System.map`, `Module.symvers`, 10 `.ko`, 14 `.dtb`
  (all mtimes 11:50–11:53) with `sec_nfc` symbols/strings inside. R3-54 evidently launched the full build
  and it finished before the agent died. I re-ran `build_all.sh` (incremental: `BUILD_RC=0 ELAPSED=21s`, WSL
  exit 0) and `make -q all` → rc=0 to confirm nothing is pending.
- **`/root/r3_54/src` is base + NFC only — it does NOT include the R3-53 touch port** (R3-61's tree does).
  `git status` is exactly `M drivers/nfc/Kconfig`, `M drivers/nfc/Makefile`, `?? drivers/nfc/sec_nfc.c`,
  `?? include/linux/nfc/`; `synaptics_tcm_core.c` etc. are pristine ginkgo files. The NFC patch is disjoint
  from the touch patch and `git apply --check` on `/root/r3_61/src` succeeds, so it layers cleanly onto the
  R3-61 integrated candidate (see §5).
- Also note: the config used here is the R3-37 juniper draft (`MODULE_SIG_FORCE=y`), not R3-61's
  `modsigoff` variant (`# CONFIG_MODULE_SIG_FORCE is not set`). Relevant only for integration (§5); the
  NFC driver itself is unaffected.

## 1. State found in `/root/r3_54` (WSL Debian root)

- Tree `/root/r3_54/src` @ base `82e7d59525bd170160d671ea76c5f8721208d857` (ginkgo-q-oss, 4.14.117).
- `drivers/nfc/sec_nfc.c` (34,034 B, 1221 lines, sha256 `370e84e8869a82021f695b15567c87f1f53fe0d8044c4b68a214ae0747d3e120`)
  — ported from public Moto SM6225 driver `ref/moto6225_sec_nfc.c` (sha256 `9585f471…`, 31,898 B,
  LineageOS `android_kernel_motorola_sm6225` @ lineage-24.0) with `work/make_port.py`
  (10,267 B, sha256 `4ccbf6f9…`; same file in `agents_out/_r3_54/`): QCOM `wakeup_source` API,
  `is_charging_mode` + `early_param("androidboot.mode")`, defensive `clk_get` checks, stock juniper
  `sec_nfc_suspend` (blocks only in BOOTLOADER mode), `"nfc_ldo"` label, and the ODM board-presence gate in
  `sec_nfc_init` (`sec-nfc,boot_nfc-gpio`, "The phone have nfc" / "The phone no nfc", `sec-nfc,ldo_en`).
- `include/linux/nfc/sec_nfc.h` (3,496 B, 149 lines, sha256 `9fd4e8c922e2f86ef78c5904caf6f47eaca2a7d5ff7367e0950497f17bfac3bc`)
  — include guard + `extern bool is_charging_mode`; `SEC_NFC_DRIVER_NAME "sec-nfc"`.
- `drivers/nfc/Kconfig` +67 lines (`SEC_NFC`, product/interface choice, `SEC_NFC_GPIO_CLK`,
  `SEC_NFC_DEDICATED_CLK`, `SEC_NFC_LDO_EN`, `SEC_NFC_PMIC_LDO`, `SEC_ESE_COLDRESET`);
  `drivers/nfc/Makefile` +2 (`obj-$(CONFIG_SEC_NFC) += sec_nfc.o`).
- `work/sec_nfc.c/.h` are byte-identical to the src copies; `ref/` holds the raw Moto sources.
- Logs: `/root/r3_54/logs/sec_nfc_obj.log` (6,830 B) — only host-tool warnings (OpenSSL 3
  deprecations in `extract-cert.c`/`sign-file.c`, one `modpost.c` warning); **zero lines mention
  `sec_nfc.c`**, i.e. the driver compiled with zero warnings.

## 2. Build

- `build_all.sh`: `source env_clang12_android.sh; cd src; make -j20 O=/root/r3_54/out ARCH=arm64 CC=clang
  CLANG_TRIPLE=aarch64-linux-gnu- CROSS_COMPILE=aarch64-linux-android- HOSTCFLAGS="$HOSTCFLAGS" all`
  — clang-r416183b (`/root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b/bin`) + GCC 4.9 binutils,
  identical toolchain/env to R3-61.
- **Original build log** (`agents_out/_r3_54/build_all.log` = `_r3_71/build_all.log`, 45,690 B, 304 lines):
  0 `error:` lines, 25 clang `warning:` lines, 8 `warning generated`, 174 dtc warnings, 2 genksyms WARNING
  lines (`gsi_write_channel_scratch` — same as R3-61), last line **`BUILD_RC=0 ELAPSED=140s`**.
  The log holds diagnostics + `BUILD_RC` (no `CC`/`LD` lines) — same capture style as R3-61's `build.log`.
- **R3-71 re-run** (`_r3_71/build_all_rerun.log`): `BUILD_RC=0 ELAPSED=21s`, WSL exit 0, only the
  `gsi_write_channel_scratch` export warning; `make -q all` → rc=0 (fully up to date, no pending steps).
- Banner in Image: `Linux version 4.14.117-perf+ (root@DESKTOP-3S2KROU) (Android (7284624, based on
  r416183b) clang version 12.0.5 …) #1 SMP PREEMPT Mon Dec 21 11:52:53 +05 2026`; kernelrelease `4.14.117-perf+`.

## 3. Verification

**Artifacts** (`/root/r3_54/out`, copies in `agents_out/_r3_71/` where noted):

| file | size | sha256 |
|---|---:|---|
| `arch/arm64/boot/Image.gz` (copied) | **11,021,283** B | **`a5709378b63481d1e5fb5b59722cbf777ea5fab8e20f5a0b73735f614505aedc`** |
| `arch/arm64/boot/Image` (WSL) | 30,843,392 B | `10eef0150263bdf3d3ea4f1b8b540168638b2007a4a63556f8e32d4b92e9b79b` (= `zcat Image.gz`) |
| `vmlinux` (WSL) | 269,886,808 B | `618ca59ecc9c55c6194e07c44c2fc32b2200cccf591b4614f1b39e863d3aa8ce` |
| `System.map` (copied) | 4,767,559 B (111,023 lines) | `20e6bfd9f2975368e8233641057ce9d5d31f4b3ab9943bc945364229c12179d3` |
| `Module.symvers` (copied) | 631,888 B (11,481 lines) | `e9717a854774a44e6ad9859583c9657ebe9b0b8b10afef55a455a28fb617be15` |

`gzip -t Image.gz` OK; `zcat Image.gz | sha256sum` = Image sha256.

**sec_nfc in the Image**:
- 29 `sec_nfc*` symbols in `System.map` (same count via `nm vmlinux`): `sec_nfc_i2c_probe`,
  `sec_nfc_i2c_remove`, `sec_nfc_i2c_irq_clear`, `sec_nfc_probe`, `sec_nfc_remove`, `__sec_nfc_remove`,
  `sec_nfc_irq_thread_fn`, `sec_nfc_clk_irq_thread`, `sec_nfc_clk_ctl_enable/disable`,
  `sec_nfc_read/write/poll/ioctl/open/close/set_mode/suspend/resume`, `sec_nfc_fops`, `sec_nfc_pm_ops`,
  `sec_nfc_driver`, `sec_nfc_id_table`, `sec_nfc_init/exit`, `__initcall_sec_nfc_init6` (+ 3 `__key`s);
  plus `is_charging_mode`, `is_poweroff_charging_mode`, `__setup_is_poweroff_charging_mode`.
  (`sec_nfc_parse_dt` is static/inlined into `__sec_nfc_probe`; its name is in Image strings.)
- Strings in Image: `sec-nfc`, `sec-nfc,ven-gpio`, `sec-nfc,firm-gpio`, `sec-nfc,irq-gpio`,
  `sec-nfc,clk_req-gpio`, `sec-nfc,ldo_en`, `sec-nfc,boot_nfc-gpio`, `boot_nfc`, `nfc_ldo`, `OSC_NFC`,
  `nfc_wake_lock`, `androidboot.mode`, `The phone have nfc`, `The phone no nfc`,
  `%s: failed to get OSC_NFC clock (%ld)`, `failed to allocate memory for sec_nfc_info->buf`,
  `sec_nfc is busy`, `sec_nfc is not enabled`, `%s NFC mode is : %d`, `sec_nfc_open/close/set_mode/parse_dt`.
  These match the stock DTBO node `sec-nfc@27` properties (R3-17 §2.1).
- Minor: the stock `S3NRN82` string is absent (comment-only in this port); non-blocking.

**DTBs — 14** (7 trinket + 7 unrelated): all 14 sha256 are **byte-identical to R3-61/R3-37/R3-35**
(`trinket-dp-idp 06de467b…`, `trinket-external-codec-idp b06e6a81…`, `trinket-idp 5ff9b4ca…`,
`trinket-qrd 427fc56b…`, `trinket-rumi b5eb3bd4…`, `trinket-usbc-external-codec-idp f65a02f9…`,
`trinket-usbc-idp 3af8e930…`; full list in `evidence.txt`). No juniper DTS in tree (as before).

**Modules — 10 `.ko`** (same set and byte-identical sizes as R3-61): `rdbg`, `mpq-adapter`,
`mpq-dmx-hw-plugin`, `msm-geni-ir`, `mmc_test`, `wil6210`, `msm_11ad_proxy`, `lcd`, `efivarfs`,
`br_netfilter`; all `vermagic=4.14.117-perf+ SMP preempt mod_unload modversions aarch64`. sha256 differ
from R3-61's despite identical sizes because both builds have `CONFIG_DEBUG_INFO=y`, and `.debug_str`
embeds the build path (`/root/r3_54/src` vs `/root/r3_61/src`). No `.ko` in `out/` carries
`~Module signature appended~` (0/10; signing happens at `modules_install`, as in R3-61).

**ABI gate** (`agents_out/_r3_modabi/compare_symvers.py` on `out/Module.symvers`;
full output `agents_out/_r3_71/symvers_gate.txt`; script rc=1 expected while the 33 CRCs remain):
- `module_layout`: stock `0x28758ded` → new **`0x28758ded` MATCH**.
- critical (938 symbols imported by stock modules): **match=905 mismatch=33 missing=0**;
  the 33-symbol list and their stock→new CRCs are **identical** (`diff`) to R3-61/`symvers_gate.txt`
  (icnss / ipa / arm_iommu / DMA clusters — the known 33, owned by R3-55).
- totals: stock 11459, new 11481, common 11427, match 10558, mismatch 869, only_in_stock 32, only_in_new 54.
  vs R3-61 (11485 / 11430 / 10560 / 870 / 29 / 55): the delta is exactly the R3-53 touch port —
  R3-61-only exports `tpfw_notifier_list`, `update_tpfw_notifier_call_chain`,
  `update_tpfw_register_client`, `update_tpfw_unregister_client`, and one CRC change
  `syna_tcm_add_module`; no R3-54-only exported symbols.

**Config**: `juniper_defconfig.orig` sha256 `de316be0…` (== R3-61 draft), `juniper_sec_nfc.config`
sha256 `8ca83e56…` = draft + 12-line fragment appended (`CONFIG_SEC_NFC=y`, `SEC_NFC_PRODUCT_N5=y`,
`SEC_NFC_IF_I2C=y`, `SEC_NFC_GPIO_CLK=y`, `SEC_NFC_LDO_EN=y`; N3/UART/I2C_GPIO/DEDICATED_CLK/PMIC_LDO unset),
matching the stock `config.gz` symbols (R3-17 §2.1). `olddefconfig` resolved `out/.config`
(sha256 `4a130fe8…`, 5865 lines) only relocated the block next to NFC options and added
`# CONFIG_SEC_ESE_COLDRESET is not set`.

## 4. Exported artifacts — `agents_out/_r3_71/`

- `nfc_sec_nfc_port.patch` — **41,450 B, 1,467 lines, 4 files, sha256
  `69d89386f3704c05d45c8a1ddf031821d42943972c7a01406453509f8c1029f8`**
  (`drivers/nfc/Kconfig`, `drivers/nfc/Makefile`, new `drivers/nfc/sec_nfc.c` 1221 lines, new
  `include/linux/nfc/sec_nfc.h` 149 lines). Generated via a temporary index (`git add -N` + `git diff HEAD`;
  repo index untouched). Validations: reverse-apply check in `/root/r3_54/src` OK; `git apply --cached --check`
  against pristine `HEAD` index OK; `git apply --check` in `/root/r3_61/src` (base + R3-53 touch port) OK.
  Also at `/root/r3_54/nfc_sec_nfc_port.patch`.
- `juniper_sec_nfc.config` (full input defconfig, `8ca83e56…`), `juniper_defconfig.orig` (draft, `de316be0…`),
  `juniper_sec_nfc_fragment.diff` (unified diff vs draft) and `juniper_sec_nfc_fragment.config`
  (the added config lines, 11 lines, for `scripts/kconfig/merge_config.sh`).
- `build_all.sh`, `env_clang12_android.sh` (clang-r416183b flags).
- `Image.gz` (`a5709378…`), `Module.symvers` (`e9717a85…`), `System.map` (`20e6bfd9…`),
  `build_all.log` (original full build), `build_all_rerun.log`, `sec_nfc_obj.log`, `make_port.py`,
  `symvers_gate.txt`, `evidence.txt`, `sha256sums.txt`.
- WSL kept: `/root/r3_54/{src, out (2.3 GB), logs, work, ref, patch, configs, scripts}`;
  no duplicate out/ dirs were created on host; host scratch `_r3_54/` untouched.

## 5. Notes for integration (not done here)

- To fold NFC into the R3-61 candidate: apply `nfc_sec_nfc_port.patch` to the R3-61 tree (verified it
  applies cleanly) and append `juniper_sec_nfc_fragment.config` to its `modsigoff` defconfig
  (`# CONFIG_MODULE_SIG_FORCE is not set`). The R3-54 build itself used the unmodified draft
  (`CONFIG_MODULE_SIG_FORCE=y`), so its Image.gz/modules are not the intended flash candidate for stock
  module loading (R3-61 §7); it is the NFC verification build. The NFC-specific file set is identical either way.
- This build keeps the base ginkgo `synaptics_tcm` driver (not R3-53's port), so the R3-61 candidate's Image
  will differ in both touch and NFC; the NFC symbols/strings above are the acceptance checklist.
- No juniper DTS in-tree; pair with the stock juniper DTB/DTBO (the `sec-nfc@27` node + properties are in
  the stock DTBO, R3-17).
- No commits, no push, no adb, phone untouched.

## 6. Reproduction (WSL Debian root)

```bash
# tree: cp -a /root/k35/src /root/r3_54/src   (@ 82e7d5952); then
cd /root/r3_54/src && git apply /root/r3_54/nfc_sec_nfc_port.patch
# config: cp /root/r3_54/juniper_sec_nfc.config /root/r3_54/out/.config
#         (make O=/root/r3_54/out ARCH=arm64 olddefconfig)
bash /root/r3_54/build_all.sh        # BUILD_RC=0, ~140 s full / ~21 s no-op
python -I -X utf8 agents_out/_r3_modabi/compare_symvers.py /root/r3_54/out/Module.symvers
```
