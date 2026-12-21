# R3-35 — Kernel build smoke test: Xiaomi ginkgo-q-oss (SM6125 trinket, Linux 4.14.117) in WSL2

**Result: SUCCESS.** The `ginkgo-q-oss` tree (`82e7d595…`, 4.14.117) builds **completely and reproducibly** in WSL2 with the prebuilt Android Clang 12.0.5 (`clang-r416183b`) + `aarch64-linux-android-4.9` binutils, once `HOSTCFLAGS` adds `-fcommon` for the host-side `dtc` (one-line host gcc-16 / gcc>=10 compatibility fix). Clean `defconfig + make -j20 all` = **158 s** (5 s + 153 s), 0 errors, producing `Image.gz`, `Image`, `vmlinux`, 15 `.ko`, 14 `.dtb` (7 trinket). Kernel release string is `4.14.117-perf+`, identical to the phone's stock kernel.

Host-only run: no adb / no phone access, no subagents, no commits/pushes, `/root/twrp` untouched.

---

## 1. Source acquisition

- WSL network OK (`curl -sI https://github.com` → `HTTP/2 200`).
- Command (in WSL, ext4):
  ```
  cd /root/k35 && git clone --depth 1 --single-branch -b ginkgo-q-oss \
      https://github.com/MiCode/Xiaomi_Kernel_OpenSource.git src
  ```
- Time: **59.6 s** (`real 0m59.629s`), exit 0. Log: `agents_out/_r3_kbuild/clone.log`.
- Commit verified: `82e7d59525bd160170d671ea76c5f8721208d857` on branch `ginkgo-q-oss`
  ("Kernel: Xiaomi kernel changes for Redmi Note 8 and Redmi Note 8T Android Q", 2021-02-01). Matches the brief exactly. Source tree stayed clean (`git status --short` = 0 lines).
- Disk: `/root/k35/src` = **1.2 GB**; `/root/k35/out` (build) = **2.4 GB**; `/root/k35` total ≈ 3.6 GB. `/` free before 886 GB, after ~882 GB.

## 2. Build expectations found in the tree

- `Makefile`: `VERSION=4 PATCHLEVEL=14 SUBLEVEL=117 EXTRAVERSION=` (Linux 4.14.117).
- `README` is the stock kernel README (no Xiaomi build doc). Build glue: `AndroidKernel.mk`, `build.config.*` (goldfish/cuttlefish only).
- Defconfigs in `arch/arm64/configs/vendor/`: `ginkgo_defconfig` (792 lines), `ginkgo-perf_defconfig` (709), `trinket_defconfig` (779), `trinket-perf_defconfig` (690), plus atoll/sm8150/sdmmagpie/etc. `AndroidKernel.mk` prepends `vendor/` when missing. `ginkgo_defconfig` sets `CONFIG_LOCALVERSION="-perf"`, `CONFIG_ARCH_QCOM=y`, `CONFIG_ARCH_TRINKET=y`, `CONFIG_CC_STACKPROTECTOR_STRONG=y`, `CONFIG_MODULES=y`, gzip image (`CONFIG_BUILD_ARM64_KERNEL_COMPRESSION_GZIP=y`), **not** appended-DTB (`CONFIG_BUILD_ARM64_APPENDED_DTB_IMAGE` unset) and **not** DT-overlay (`CONFIG_BUILD_ARM64_DT_OVERLAY` unset).
- `arch/arm64/boot/dts/qcom/Makefile`: trinket DTS targets (`trinket-{rumi,idp,qrd,external-codec-idp,usbc-external-codec-idp,usbc-idp,dp-idp}.dtb`). There is **no ginkgo/juniper `.dts`** in this tree — only `ginkgo-touchpad.dtsi` (included by `trinket-idp-overlay.dts`). Juniper device tree must be added later.
- Clang handling (`Makefile` lines 490-505): when `CC=clang`, the tree computes `--target=$(CLANG_TRIPLE)`, `--prefix/--gcc-toolchain` from `which $(CROSS_COMPILE)elfedit`, and forces `-no-integrated-as` (so GNU `as`/`ld` from the 4.9 binutils are used, not `ld.lld`).

## 3. Toolchain actually used (approach (a) — worked first try after the host-dtc fix)

Pre-existing in WSL (nothing installed via apt; no apt operations were run at all):

| component | path | version |
|---|---|---|
| clang | `/root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b/bin/clang` | Android clang 12.0.5 (r416183b) |
| cross gcc/binutils | `/root/twrp/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9/bin` | GCC 4.9.x 20150123 (prerelease) |
| host gcc | `/usr/bin/gcc` | Debian gcc 16.2.0 |
| host tools | make 4.4.1, bc, flex, bison, python3 3.14.11, perl, dtc, openssl headers | present |

(Alternative prebuilts also seen: `clang-r383902` = clang 11.0.1, `clang-r416183b1` = 12.0.7; `clang-3289846` fails to start — missing `libncurses.so.5`. Approaches (b) `LLVM=1 + ld.lld` and (c) `gcc-aarch64-linux-gnu` were not needed because (a) succeeded.)

### Exact environment (`/root/k35/env_clang12_android.sh`)

```bash
export PATH=/root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b/bin:/root/twrp/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9/bin:$PATH
export ARCH=arm64 SUBARCH=arm64
export CC=clang
export CLANG_TRIPLE=aarch64-linux-gnu-
export CROSS_COMPILE=aarch64-linux-android-
export HOSTCFLAGS="-Wall -Wmissing-prototypes -Wstrict-prototypes -O2 -fomit-frame-pointer -std=gnu89 -fcommon"
```

### Exact commands (final, clean, verified)

```bash
source /root/k35/env_clang12_android.sh
cd /root/k35/src
make O=/root/k35/out ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- \
     CROSS_COMPILE=aarch64-linux-android- HOSTCFLAGS="$HOSTCFLAGS" vendor/ginkgo_defconfig
make -j20 O=/root/k35/out ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- \
     CROSS_COMPILE=aarch64-linux-android- HOSTCFLAGS="$HOSTCFLAGS" all
```

(`-j$(nproc)` = 20.) Wrapper script saved as `agents_out/_r3_kbuild/run_clean.sh` and in WSL `/root/k35/run_clean.sh`.

## 4. Attempts and timings (all UTC)

| # | what | start → end | time | exit | outcome |
|---|---|---|---|---|---|
| 1 | defconfig + `make -j20 all` with default HOSTCFLAGS | 01:04:24 → 01:04:52 | 28 s | 2 | **FAIL** — host `dtc` link error (below) |
| 2 | + `HOSTCFLAGS="… -fcommon"` | 01:06:22 → 01:08:46 | 144 s | 0 | **SUCCESS** (full `all`) |
| 3 | clean re-run: `rm -rf out`, defconfig, `make -j20 all` | 01:16:55 → 01:19:33 | 158 s (5 s defconfig + 153 s build) | 0 | **SUCCESS**, reproducible |

### The one blocker and its fix (attempt 1)

```
/usr/bin/x86_64-linux-gnu-ld.bfd: scripts/dtc/dtc-parser.tab.o:(.bss+0x10): multiple definition of `yylloc';
  scripts/dtc/dtc-lexer.lex.o:(.bss+0x0): first defined here
collect2: error: ld returned 1 exit status
make[3]: *** [scripts/Makefile.host:111: scripts/dtc/dtc] Error 1
```
Cause: host gcc 16 (≥10) defaults to `-fno-common`, breaking the old in-tree `dtc` lexer/parser pair. Fix: append `-fcommon` to `HOSTCFLAGS` on the make command line (compiler switch only, no source edits, no `-Wno-…`). The tree's own scripts/kconfig, sign-file, modpost then compile (OpenSSL-3 deprecation warnings only).

## 5. Artifacts (clean attempt 3; `out/` = `/root/k35/out`, identical layout for attempt 2)

| artifact | size (bytes) | sha256 |
|---|---|---|
| `arch/arm64/boot/Image.gz` | 12,249,237 | `c0cf65012dfbd4385bb01e03d38b0805341f682765151fed4bc95ae265c7877e` |
| `arch/arm64/boot/Image` | 34,841,088 | `939925352c3b34b5f770240eec843c334a9f82eaab79673f5d71bef3e398eafb` |
| `vmlinux` | 275,520,704 | `8706c02140683f2663b4b53b5ac46794eda2611a623617c1186c07286333daa0` |
| `System.map` | 5,767,876 | — |
| `Module.symvers` | 642,196 (11,659 lines) | — |

- `Image.gz`: gzip valid; decompresses byte-identically to `Image`; `Image` magic at 0x38 = `41 52 4d 64` ("ARMd"), `file`: *Linux kernel ARM64 boot executable Image, little-endian, 4K pages*.
- `vmlinux`: ELF64 AArch64 (Type DYN / PIE), with debug_info, not stripped.
- Version banner: `Linux version 4.14.117-perf+ (root@DESKTOP-3S2KROU) (Android (7284624, based on r416183b) clang version 12.0.5 …) #1 SMP PREEMPT Mon Dec 21 06:19:14 +05 2026` → localversion `-perf+`, **matches stock phone kernel string 4.14.117-perf+**.
- 15 modules (`find out -name '*.ko'`): `rdbg.ko`, `mpq-adapter.ko`, `mpq-dmx-hw-plugin.ko`, `msm-geni-ir.ko`, `lkdtm.ko`, `mmc_test.ko`, `wil6210.ko`, `msm_11ad_proxy.ko`, `lcd.ko`, `locktorture.ko`, `rcutorture.ko`, `torture.ko`, `atomic64_test.ko`, `test_user_copy.ko`, `br_netfilter.ko`.
- 14 dtbs built; the 7 **trinket** dtbs (sha256 identical in attempt 2 and 3):
  - `trinket-dp-idp.dtb` 381,873 — `06de467b…`
  - `trinket-external-codec-idp.dtb` 393,239 — `b06e6a81…`
  - `trinket-idp.dtb` 381,755 — `5ff9b4ca…`
  - `trinket-qrd.dtb` 362,547 — `427fc56b…`
  - `trinket-rumi.dtb` 249,321 — `b5eb3bd4…`
  - `trinket-usbc-external-codec-idp.dtb` 381,779 — `f65a02f9…`
  - `trinket-usbc-idp.dtb` 392,016 — `3af8e930…`
  (plus apq8016-sbc, apq8096-db820c, ipq8074-hk01, msm8916-mtp, msm8992-bullhead-rev-101, msm8994-angler-rev-101, msm8996-mtp from other ARCH configs). Full list in `_r3_kbuild/artifacts_attempt3_clean.txt`.

Attempt 2 vs 3: dtb hashes identical; `Image`/`Image.gz`/`vmlinux` hashes differ only due to the embedded build timestamp (Image size identical 34,841,088; Image.gz 12,249,231 vs 12,249,237).

### Warnings (non-fatal)

- 44 compiler warnings (clang): 13 `-Wmisleading-indentation` (drivers/soc/qcom/dcc_v2.c, drivers/usb/phy/phy-msm-qusb.c, etc.), ~16 OpenSSL-3 deprecation warnings from host `scripts/extract-cert.c`/`sign-file.c`, a few `-Wvoid-pointer-to-enum-cast` (IPA/media), 2 `-Wpointer-compare`, 1 `-Wbool-operation`, 1 `-Wdiscarded-qualifiers`.
- 174 dtc `Warning (...)` lines on trinket dtbs (pre-existing DTS formatting: `pm8008-regulator` reg lengths, `avoid_default_addr_size` in `tx-macro/rx-macro/va-macro`).
- 2× `WARNING: EXPORT symbol "gsi_write_channel_scratch" [vmlinux] version generation failed, symbol will not be versioned.` (genksyms quirk, cosmetic).
- Defconfig warning: `arch/arm64/configs/vendor/ginkgo_defconfig:5:warning: override: reassigning to symbol LOCALVERSION_AUTO` (defconfig contains both set and unset lines; resolved config = `CONFIG_LOCALVERSION="-perf"`, `# CONFIG_LOCALVERSION_AUTO is not set`).

## 6. How close is the ginkgo config to the stock juniper config?

Compared resolved `out/.config` (ginkgo_defconfig) vs `agents_out/_r3_phone/juniper_config.txt` (stock, 4.14.117-perf+, from phone) with `scripts/diffconfig`:

- ginkgo symbols 4852 (1846 `CONFIG_*=…`, 3006 `# CONFIG_… is not set`); stock juniper symbols 4788.
- Common symbols 4740; **identical values 4645 of 4900 union symbols (94.8 %)**.
- 95 value differences — almost all debug/perf knobs: ginkgo_defconfig is a **debug-flavoured** config (DEBUG_KMEMLEAK, DEBUG_OBJECTS, DEBUG_SPINLOCK, DEBUG_PREEMPT, DEBUG_PAGEALLOC, DEBUG_LIST, FTRACE/FUNCTION_TRACER, LOCKUP_DETECTOR, PAGE_POISONING, SLUB_DEBUG_ON, LKDTM=m, TORTURE=m, TEST_USER_COPY=m, etc. = y/m in ginkgo, n in stock); also `CC_OPTIMIZE_FOR_SIZE y→n`, `LOG_BUF_SHIFT 21→17` (stock), `TOUCHSCREEN_SYNAPTICS_TCM n→y`, `NFC n→y`, `EXT4_ENCRYPTION n→y`.
- 48 symbols present only in stock juniper: Vsmart/Longcheer & juniper hardware: `FINGERPRINT y`, `CHIPONE_FINGERPRINT y`, `SEC_NFC*`, `NFC_DIGITAL/HCI/NCI`, `SYSFS_VSM_CLASS y`, `VSM_OEMINFO y`, `OEM_NEW_STANDARD y`, `WT_BOOTLOADER_LOG/WT_BOOT_REASON/WT_SYSTEM`, `TOUCHSCREEN_SYNAPTICS_TCM_{CORE,DEVICE,SPI,DIAGNOSTICS,RECOVERY,TESTING,ZEROFLASH}`, `TOUCHSCREEN_TID_*`, `TOUCHSCREEN_NT36672_HOSTDL_SPI`, `PRESS_KEY_TRIGGER_PANIC y`, `EXT4_FS_ENCRYPTION/ICE_ENCRYPTION y`, misc.
- 112 symbols only in ginkgo: debug/testing toggles (JOYSTICK_* all-n, EDAC*, FAIL_*, XZ_DEC_X86/ARM/PowerPC/SPARC/IA64, FINGERPRINT_FPC1020, FINGERPRINT_GF3208, TOUCHSCREEN_FTS_C3J, TOUCHSCREEN_NT36xxx_HOSTDL_SPI_C3J/C3X, BACKLIGHT_KTD3136, ANT_CHECK, BOOT_INFO, PSTORE_LAST_KMSG, etc.).

So the ginkgo defconfig covers the SM6125/trinket platform well but lacks the juniper-specific drivers (synaptics TCM SPI touch, NFC/SEC_NFC, fingerprint/VSM) and needs the debug-heavy options turned off; `ginkgo-perf_defconfig` is the perf-flavoured sibling (not built here). Full diff: `agents_out/_r3_kbuild/diffconfig_after.txt`.

## 7. Conclusions and recommended next step

- **Buildable:** yes — clean, from-scratch build in 158 s on 20 cores, 0 errors, with the *existing* TWRP prebuilts (no apt installs, no source modifications). Only requirement: `HOSTCFLAGS` must include `-fcommon` for host gcc 16 (dtc yylloc). Clang 12.0.5 + GNU binutils 4.9 is "newer clang than the Android-Q era" but produces a valid arm64 Image with only benign warnings; kernel string `4.14.117-perf+` matches stock.
- **Nothing in the build breaks the tree itself**; the remaining work for juniper is device-specific: add juniper DTS + its defconfig deltas (synaptics_tcm SPI, NFC/SEC_NFC, VSM/OEMINFO, fingerprint, touch TID), and combine with vendor blobs (techpack/audio, qcacld absent from this tree per R3-02).
- **Recommended next build command** (from `/root/k35/src`, reusable as-is):
  ```bash
  source /root/k35/env_clang12_android.sh
  make -j20 O=/root/k35/out ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- \
       CROSS_COMPILE=aarch64-linux-android- \
       HOSTCFLAGS="-Wall -Wmissing-prototypes -Wstrict-prototypes -O2 -fomit-frame-pointer -std=gnu89 -fcommon" \
       all
  ```
  Outputs: `out/arch/arm64/boot/Image.gz`, `out/arch/arm64/boot/Image`, `out/arch/arm64/boot/dts/qcom/trinket-*.dtb`, `out/vmlinux`, `out/**/*.ko`.
- Residual note: the build does not produce `Image.gz-dtb` (appended-DTB config off), so a `boot.img` later needs `Image.gz` + the matching dtb (juniper dts) assembled separately.

## 8. Files / logs

- Windows logs: `agents_out/_r3_kbuild/` — `clone.log`, `defconfig.log`, `build_attempt1.log`, `build_attempt2.log`, `build_attempt3_clean.log`, `diffconfig_after.txt`, `artifacts_attempt2.txt`, `artifacts_attempt3_clean.txt`, `ginkgo_defconfig_resolved.config`, `env_clang12_android.sh`, `run_clean.sh`.
- WSL: `/root/k35/src` (source), `/root/k35/out` (artifacts), `/root/k35/logs/` (same logs), `/root/k35/env_clang12_android.sh`, `/root/k35/run_clean.sh`. `/root/twrp` untouched.
