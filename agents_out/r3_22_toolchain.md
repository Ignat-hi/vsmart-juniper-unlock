# R3-22 — WSL2 kernel-build toolchain audit & plan (Linux 4.14 arm64, SM6125 / juniper)

Date: 2026-12-21 (UTC). Host-only; no adb/phone, no subagents, no commit/push, no installs, no edits to tracked files.
Scratch: `agents_out/_r3_toolchain/` (reused dead-run artifacts: `Makefile`, `arch_arm64_Makefile`, `AndroidKernel.mk`,
`scripts_*`, `build.config.goldfish.arm64`, `README` from `MiCode/Xiaomi_Kernel_OpenSource@ginkgo-q-oss`; `flop_*`,
`other_builds/*` from other ginkgo kernels; the `opt_*.td` clang Options.td dumps were not needed).
Sibling context: `agents_out/r3_02_sm6125_kernel.md` (source base = ginkgo-q-oss `4.14.117`, commit `82e7d59525bd170160d671ea76c5f8721208d857`);
a concurrent task R3-35 (build smoke test, `/root/k35`) was **not** touched — its logs were only read as corroborating evidence.

---

## TL;DR

1. **WSL state**: Debian **forky/sid**, kernel `6.18.58.1-microsoft-standard-WSL2`, WSL **3.0.5.0**, `/etc/wsl.conf` has
   `systemd=true`, `.wslconfig` has only `bestEffortDnsParsing=true` (no RAM/CPU caps). 20 cores, **15 GiB RAM**
   (`MemTotal 16244580 kB` = WSL default 50 % of the host's 32 GB), **4 GiB swap**; ext4 `/` 1007 G with **886 G free**
   (`/root/twrp` 47 G, `/root/k35` 1.2 G); `/mnt/c` 9p with **37 G free (97 % used)**, `/mnt/e` 9p **17 G free (97 % used)**.
   Network is direct (no proxy in env/apt): github.com 200, raw.githubusercontent 301, android.googlesource 200,
   api.github 200, deb.debian.org 200, all < 0.7 s.
2. **Installed**: `gcc 16.2.0`, `binutils 2.47.50` (ld/as), `make 4.4.1`, `bc 1.07.1`, `bison 3.8.2`, `flex 2.6.4`, `cpio 2.15`,
   `lz4 1.10.0`, `python3 3.14.11` (`/usr/bin/python` → python3 via `python-is-python3`), `dtc 1.8.1`, `zip 3.0`, `unzip 6.0`,
   `rsync 3.5.2`, `git 2.53.0`, `repo` (`/usr/local/bin/repo`), `ccache 4.14.3`, `openssl 3.6.5`, `libssl-dev 3.6.5-2`,
   `libelf-dev 0.197-2`, `libncurses-dev`. **Missing**: `clang`, `lld`, `aarch64-linux-gnu-gcc`, `binutils-aarch64-linux-gnu`,
   `gcc-arm-linux-gnueabi`, `zstd`, `pkg-config`, `xxd`, `pahole`/`dwarves`, `java`.
3. **Zero-install path already on disk**: TWRP 12.1's `prebuilts` in WSL contain **`clang-r416183b` = Android clang 12.0.5**
   (+ `ld.lld 12.0.5`, `llvm-ar/nm/objcopy/objdump/strip/as/dis/link/readelf/size`), `clang-r383902` = 11.0.1,
   `clang-r416183b1` = 12.0.7, and the AOSP GCC 4.9 binutils **`aarch64-linux-android-4.9`** + `arm-linux-androideabi-4.9`.
   A concurrent R3-35 smoke test built `ginkgo-q-oss` `vendor/ginkgo_defconfig` target `all` with exactly this toolchain:
   **exit 0, 144 s on -j20**, producing `Image` 34,841,088 B, `Image.gz` 12,249,231 B, `vmlinux` 275,520,704 B,
   `System.map` 5,767,876 B.
4. **Recommendation**: for the Track A base (`ginkgo-q-oss` 4.14.117) build with the **already-present `clang-r416183b`
   (12.0.5) + `aarch64-linux-android-4.9` binutils** — zero downloads, zero apt installs, proven. Fallback: `clang-r383902`
   (11.0.1) / `clang-r416183b1` (12.0.7).
   **Clang 24**: Neutron Clang `24.0.0git` demonstrably builds 4.4/4.14 kernels that carry matching patches (Eureka R24U
   4.4.302 boots with Neutron Clang 24 in vendor-flag style, no `LLVM=1`; modern ginkgo 4.14.35x trees use Neutron with
   `LLVM=1 LLVM_IAS=1`). It is **not** a drop-in for the unpatched 2021 `ginkgo-q-oss` 4.14.117 tree: use it only for
   Track B (4.14.35x maintained trees) if/when chosen, never first for the stock-ABI build.
5. **No apt installs were run** (R3-35 was building in `/root/k35`). The only apt line ever likely needed (Neutron/Track B
   or a clean host) is `apt-get install -y zstd gcc-aarch64-linux-gnu binutils-aarch64-linux-gnu` (22 packages, would
   remove unused `gcc-multilib`/`g++-multilib`). Nothing else is missing for Track A.
6. **All kernel work must live on ext4** (e.g. `/root/kbuild/src`, `/root/kbuild/out`), never on `/mnt/c` or `/mnt/e` (9p, slow, 97 % full).

---

## 1. WSL2 environment audit (measured 2026-12-21 ~06:00–06:15 UTC)

### 1.1 Platform

| Item | Value |
|---|---|
| Distro | `Debian GNU/Linux forky/sid` (VERSION_CODENAME=forky), WSL2 (`wsl -l -v`: Debian Running 2) |
| WSL version | 3.0.5.0 (kernel 6.18.58.1-1, WSLg 1.0.79, Windows 10.0.26200.10075) |
| Kernel | `6.18.58.1-microsoft-standard-WSL2 x86_64` |
| CPU | 20 (`nproc`) |
| RAM / swap | `MemTotal 16244580 kB` (~15.0 GiB), `MemAvailable ~15.4 GB`, `SwapTotal 4.0 GiB` (44 KiB used) |
| Disk `/` | `/dev/sdd` ext4, 1007 G total, 70 G used, **886 G avail**, 8 % |
| Disk `/mnt/c` | 9p, 954 G total, 918 G used, **37 G avail**, 97 % |
| Disk `/mnt/e` | 9p, 448 G total, 431 G used, **17 G avail**, 97 % |
| `/etc/wsl.conf` | `[boot]\nsystemd=true` |
| `.wslconfig` | `[experimental]\nbestEffortDnsParsing=true` (no memory/processor caps → default 50 % host RAM = 16 GB, swap 25 % = 4 GB) |
| APT sources | `https://deb.debian.org/debian`, `https://security.debian.org/debian-security`; no apt proxy configured |
| Proxy env | none in WSL (`env | grep -i proxy` empty) |

### 1.2 Network reachability (from WSL, direct `curl -I -m 12`)

| URL | HTTP | time | remote |
|---|---|---|---|
| https://github.com | 200 | 0.65 s | 140.82.113.3 |
| https://raw.githubusercontent.com | 301 | 0.29 s | 185.199.111.133 |
| https://android.googlesource.com | 200 | 0.37 s | 142.251.127.82 |
| https://api.github.com | 200 | 0.51 s | 140.82.114.6 |
| https://deb.debian.org | 200 | 0.39 s | 151.101.130.132 |

### 1.3 Tools present vs absent (PATH + dpkg)

| Tool | Status / version |
|---|---|
| clang, clang-18..22, lld, ld.lld, llvm-* | **not installed** (`apt-cache policy`: clang `1:21.1.8-74`, clang-21 `1:21.1.8-16`, clang-22 `1:22.1.8-4+b1`, lld `1:21.1.8-74`) |
| gcc / g++ | `gcc (Debian 16.2.0-8) 16.2.0` |
| ld / as (binutils) | `GNU ld (GNU Binutils for Debian) 2.47.50.20261212`, `binutils 2.47.50.20261212-1`; **no `ld.gold`**; `/usr/lib/bfd-plugins/liblto_plugin.so` present |
| aarch64-linux-gnu-gcc / binutils-aarch64-linux-gnu | **not installed** (candidates `4:16.2.0-1`, `2.47.50.20261212-1`) |
| gcc-arm-linux-gnueabi / binutils-arm-linux-gnueabi | **not installed** (candidates `4:16.2.0-2`, `2.47.50.20261212-1`) |
| make | `GNU Make 4.4.1` |
| bc | `1.07.1-4` |
| bison | `2:3.8.2+dfsg-1+b3` |
| flex | `2.6.4-8.2+b5` (`libfl-dev` not installed, candidate `2.6.4-8.2+b5`) |
| libssl-dev / openssl | **installed** `libssl-dev 3.6.5-2`, `OpenSSL 3.6.5` |
| libelf-dev | **installed** `0.197-2` |
| libncurses-dev | **installed** `6.6+20260608-2` |
| cpio | `2.15+dfsg-3` |
| lz4 | `1.10.0-10` |
| python3 | `Python 3.14.11` (main, Dec 8 2026) at `/usr/bin/python3` → `python3.14`; `python-is-python3` installed (`/usr/bin/python` → `python3`); no python2 |
| dtc | `Version: DTC 1.8.1` (`device-tree-compiler 1.8.1-2`) |
| zip / unzip | `Zip 3.0` / `6.0-32` |
| rsync | `3.5.2+ds1-2` |
| git | `2.53.0` |
| repo | `/usr/local/bin/repo` |
| java | **not installed** (`openjdk-21-jdk-headless` candidate `21.0.13.1+2-1`; only needed for ROM/userspace, R3-26) |
| ccache | `4.14.3-1+b1` (`/root/ccache` 5.9 M, left from TWRP build) |
| pkg-config | **not installed** (candidate `2.5.1-4`) |
| xxd | **not installed** (candidate `2:9.2.0858-1+b1`) |
| zstd | **not installed** (candidate `1.6.0+dfsg-0.4`); `tar 1.35` already has `--zstd` |
| pahole / dwarves | **not installed** (candidate `1.32-1`; not needed for 4.14) |
| gcc-13 / 14 / 15 | not installed (candidates `13.5.0-4`, `14.4.0-4`, `15.3.0-5`; no gcc-12) |

### 1.4 Toolchains already on disk inside WSL (TWRP 12.1 tree, `/root/twrp/prebuilts`)

| Path | Version (measured by executing `bin/clang --version`) | Size | Notes |
|---|---|---|---|
| `/root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b` | `Android (7284624, based on r416183b) clang version 12.0.5`; `LLD 12.0.5` | 1.4 G | full set: clang, clang++, ld.lld, llvm-ar/as/nm/objcopy/objdump/strip/dis/link/readelf/size; `ldd` clean on Debian forky |
| `/root/twrp/prebuilts/clang/host/linux-x86/clang-r383902` | `Android (6443078 based on r383902) clang version 11.0.1`; `LLD 11.0.1` | 1.1 G | same tool set |
| `/root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b1` | `Android (7485623, based on r416183b1) clang version 12.0.7`; `LLD 12.0.7` | 1.4 G | same tool set |
| `/root/twrp/prebuilts/clang/host/linux-x86/clang-3289846` | RenderScript clang 3.x | small | **broken** on modern glibc (`libncurses.so.5` missing); ignore |
| `/root/twrp/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9` | `real-aarch64-linux-android-gcc (GCC) 4.9.x 20150123 (prerelease)` | 74 M | binutils incl. `aarch64-linux-android-elfedit`, as, ld, objcopy, strip … (has `aarch64-linux-androidkernel-*` aliases too) |
| `/root/twrp/prebuilts/gcc/linux-x86/arm/arm-linux-androideabi-4.9` | GCC 4.9 | 115 M | 32-bit helper (not required by this tree; no `CROSS_COMPILE_ARM32` refs in `arch/arm64/Makefile`) |
| Total `prebuilts/clang` / `prebuilts/gcc` | | 4.1 G / 531 M | already inside the 47 G `/root/twrp` tree |

---

## 2. What ginkgo-q-oss 4.14.117 expects to build

Evidence: cached `Makefile` (64,504 B = upstream ginkgo-q-oss top Makefile, `VERSION=4 PATCHLEVEL=14 SUBLEVEL=117`),
`arch_arm64_Makefile`, `AndroidKernel.mk`, `scripts_gcc-wrapper.py`, `scripts_ld-version.sh`, `scripts_clang-version.sh`,
`build.config.goldfish.arm64`, plus raw GitHub reads of `scripts/Makefile.lib`, `scripts/dtc/Makefile`,
`arch/arm64/configs/vendor/ginkgo_defconfig`.

1. **No device build recipe in-tree.** `README` is the stock kernel README. Integration is AOSP-style:
   `AndroidKernel.mk` (lines 62-88, 180-192: `KERNEL_LLVM_SUPPORT=true` → `REAL_CC=$(KERNEL_LLVM_BIN) CLANG_TRIPLE=aarch64-linux-gnu-`,
   `CROSS_COMPILE=$(TARGET_KERNEL_CROSS_COMPILE_PREFIX)`, `make … Image`, `modules`); `build.config.goldfish.arm64`
   only says `CROSS_COMPILE=aarch64-linux-android-` (cuttlefish/goldfish AOSP configs, not ginkgo).
2. **Clang flags in the top Makefile (lines 490-508)**: when `cc-name == clang` and `CROSS_COMPILE` set:
   - `CLANG_TRIPLE ?= $(CROSS_COMPILE)`; `CLANG_FLAGS := --target=$(notdir …)`;
   - `scripts/clang-android.sh` check: **errors out** if clang reports `__ANDROID__` while the target was not overridden →
     with Android prebuilt clang you must pass `CLANG_TRIPLE=aarch64-linux-gnu-`;
   - `GCC_TOOLCHAIN_DIR := $(dir $(shell which $(CROSS_COMPILE)elfedit))` → `CROSS_COMPILE` must resolve to a GNU binutils
     dir that contains `…-elfedit` on `PATH` (the Android 4.9 prebuilt has it; Debian's aarch64-linux-gnu-gcc would also);
   - adds `--prefix=$(GCC_TOOLCHAIN_DIR) --gcc-toolchain=$(GCC_TOOLCHAIN) -no-integrated-as` → **GNU as/ld are used**, not the
     integrated assembler and not lld. `LLVM=1` / `LLVM_IAS=1` do not exist in 4.14 kbuild.
3. **Only version gate is LTO**: `Makefile:1204-1210` — `CONFIG_LTO_CLANG` requires clang ≥ 5.0 and GNU gold ≥ 1.12.
   `vendor/ginkgo_defconfig` sets none of `LTO_CLANG`/`CFI_CLANG` (only `KALLSYMS_ALL=y`, `MODVERSIONS=y`, `MODULE_SIG(_FORCE)=y`,
   `DEBUG_INFO=y`, `ARCH_TRINKET=y`), so **no gold/LTO dependency**.
4. **Historical Xiaomi/CAF build**: stock juniper kernel was built with **clang 8.0.12** (`/proc/version`, per R3-02); the
   Android-10/11 era AOSP prebuilts (clang r353983c → r383902) and the AOSP `aarch64-linux-android-4.9` GCC binutils are the
   period-correct toolchain for a 2021 CAF 4.14.117 tree. Not a hard requirement — `clang-r416183b` (12.0.5) was just proven on it.
5. **Python 2 wrapper trap**: `Makefile:393,398` — `PYTHON = python`; `CC = $(PYTHON) $(srctree)/scripts/gcc-wrapper.py $(REAL_CC)`.
   `scripts/gcc-wrapper.py` is Python 2 (`print >> sys.stderr`, lines 54/79/86-89). Under Python 3.14 it is a **syntax error**.
   A build only works because `CC=clang` is passed on the `make` command line (overrides the default). Never let the default
   `CC` stand (i.e. always pass `CC=clang`; a pure-GCC build must pass `CC=$(CROSS_COMPILE)gcc` explicitly).
6. **DTC**: in-tree `scripts/dtc` (dtc 1.4.4-era) is built by default, **but `DTC_EXT` is supported**:
   `scripts/Makefile.lib:310-313` (`DTC = $(DTC_EXT)` when set) and `scripts/dtc/Makefile` (`ifeq ($(DTC_EXT),)` → don't build
   in-tree dtc). `arch/arm64/Makefile:167` exports `DTC_FLAGS := -@` (overlays). System `dtc 1.8.1` can be used via
   `DTC_EXT=/usr/sbin/dtc` — and this also avoids the in-tree dtc compile (which is what breaks under host GCC 16, see §4.4).
7. **Defconfigs in branch**: `arch/arm64/configs/vendor/ginkgo_defconfig` (19,920 B), `vendor/ginkgo-perf_defconfig`
   (17,790 B); no `trinket-*` defconfigs in `ginkgo-q-oss` (they exist in other trees). `ginkgo_defconfig` line 5 has a
   harmless `LOCALVERSION_AUTO` reassign warning.

### 2.1 Does Clang 24 work for 4.14? (Eureka / Neutron comparison)

- **Eureka "R24U"** (`HyperRamzey/Eureka-Kernel-R24U`, branch `rom-crdroid16`; README fetched): **Linux 4.4.302-p6** on
  Exynos7885, built with **Neutron Clang 24.0.0git** (clang + ld.lld + llvm-*), "vendor flag style":
  `CC=clang HOSTCC=clang HOSTCXX=clang++ LD=ld.lld AR=llvm-ar NM=llvm-nm STRIP=llvm-strip OBJDUMP=llvm-objdump LLVM_DIS=llvm-dis`,
  `CROSS_COMPILE=aarch64-linux-gnu-`, `CROSS_COMPILE_ARM32=arm-linux-gnueabi-`, **no `LLVM=1`**. README explicitly records:
  *"No LLVM=1 — the lld-native ThinLTO link path hangs this SoC; vendor flag style (ld.lld + gold-plugin LTO) boots"*, and
  it is device-verified (boots on SM-A307FN). Its host requirements: ~50 GB disk, ~32 GB RAM, apt packages `git bc bison flex
  build-essential cpio zstd gcc-aarch64-linux-gnu binutils-aarch64-linux-gnu gcc-arm-linux-gnueabi binutils-arm-linux-gnueabi
  device-tree-compiler`.
- **SM6125 ginkgo 4.14.35x recipes** (R3-02 §4): `fnxln/kernel_xiaomi_ginkgo_ksu` (4.14.356) and
  `rasvanjaya21/kernel-ksu-next-ginkgo` (4.14.357) build with **Neutron Clang + `LLVM=1 LLVM_IAS=1
  CROSS_COMPILE=aarch64-linux-gnu- DTC_EXT=/usr/sbin/dtc`**; those trees are maintained forks (tejas101k /
  LineageOS sm6125) carrying the newer-clang fixes.
- **Conclusion**: clang 24 (LLVM 24 git) is capable of compiling 4.4/4.14-era kernels, but only trees that carry the
  matching patches/flags. Newer clang (≥ 14/16) makes things hard-errors (e.g. `-Wimplicit-function-declaration` became an
  error in clang 16; older `-mno-…`/asm syntax; `stpcpy` libcall from clang 12+; `-Wformat`/enum-conversion churn). For the
  **unpatched 2021 `ginkgo-q-oss` 4.14.117** the period-correct **clang 12.0.5 (r416183b) / 11.0.1 (r383902)** in
  `/root/twrp/prebuilts` is the right, low-risk choice, with clang 24 / Neutron reserved for a Track B (4.14.35x) base.
  Latent clang-12 note: `lib/string.c` in ginkgo-q-oss has **no `stpcpy`**; the R3-35 build did not hit it, but if a future
  config causes `undefined reference to 'stpcpy'` at link, add `stpcpy` to `lib/string.c` (the known clang-12 fix).

---

## 3. Prebuilt toolchain options (exact URLs, HTTP status, sizes)

### 3.1 Already on disk in WSL — **recommended, zero download**

| Option | Version | Path | Footprint | Evidence |
|---|---|---|---|---|
| AOSP clang r416183b | 12.0.5 (+ lld 12.0.5) | `/root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b/bin` | 1.4 G | `clang --version`, `ld.lld --version`; used by R3-35 (build exit 0) |
| AOSP clang r383902 | 11.0.1 (+ lld 11.0.1) | `…/clang-r383902/bin` | 1.1 G | same |
| AOSP clang r416183b1 | 12.0.7 (+ lld 12.0.7) | `…/clang-r416183b1/bin` | 1.4 G | same |
| AOSP GCC 4.9 (aarch64) | `4.9.x 20150123 (prerelease)` | `/root/twrp/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9/bin` | 74 M | `aarch64-linux-android-gcc --version`, `elfedit` present |
| AOSP GCC 4.9 (arm32) | 4.9 | `/root/twrp/prebuilts/gcc/linux-x86/arm/arm-linux-androideabi-4.9/bin` | 115 M | optional |

### 3.2 Android AOSP prebuilts (`android.googlesource.com/platform/prebuilts/clang/host/linux-x86`)

Branch facts (verified via `git ls-remote` + gitiles `?format=JSON` + `AndroidVersion.txt`):
- `refs/heads/main` (HEAD `70a12c4fe88940ab2b0e6d763492dffa2f07e15a`, 2025-03-28): trees `clang-r522817`, `clang-r530567`,
  `clang-r536225`, `clang-r547379` (`clang-3289846`, `clang-stable`, `llvm-binutils-stable`).
- Tags contain the older compilers: `android-11.0.0_r48` → `clang-r383902` (11.0.1), `clang-r383902b1`, `clang-r353983c1`…
  `android-12.0.0_r34` → `clang-r416183b` (12.0.5), `clang-r416183b1`;
  `android-13.0.0_r83` → `clang-r450784d` (14.0.6);
  `android-14.0.0_r75` → `clang-r487747c`, `clang-r498229b`, `clang-r510928`;
  `android-15.0.0_r36` → `clang-r522817` (18.0.1), `clang-r530567`, `clang-r536225`;
  `android-16.0.0_r4` → `clang-r547379` (20.0.0), `clang-r563880`, `clang-r574158`.
- README mapping on main: r547379 = Android 16, r522817 = Android 15, r487747c = Android 14, r450784d = Android 13,
  r416183b1 = Android 12, r383902b1/b = Android 11, r353983c1/c = Android 10.

| Archive URL (verified) | HTTP | Size |
|---|---|---|
| `https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/refs/tags/android-12.0.0_r34/clang-r416183b.tar.gz` | 200 (`application/x-gzip`) | streamed, **no Content-Length**; equivalent extracted on disk = 1.4 G |
| `https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/refs/tags/android-11.0.0_r48/clang-r383902.tar.gz` | 200 | streamed; extracted ≈ 1.1 G |
| `https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/refs/heads/main/clang-r547379.tar.gz` | 200 | streamed; extracted not measured (same family, ≥ 1.4 G) |
| GCC 4.9 (on disk already; mirrors): `https://github.com/LineageOS/android_prebuilts_gcc_linux-x86_aarch64_aarch64-linux-android-4.9` (branch `lineage-19.1`), `…/arm_arm-linux-androideabi-4.9`; or AOSP `+archive/refs/tags/android-12.0.0_r34/aarch64/aarch64-linux-android-4.9.tar.gz` | — | 74 M / 115 M extracted |

### 3.3 Neutron-Toolchains (clang-build-catalogue)

- `latest.txt` → tag **`06092026`**; release 2026-09-06; `06092026-info.txt`: **clang-ver `24.0.0git`**,
  llvm-commit `f42c87ba2c70219b1f4ad1f031a5b6a1ea6603fb`, host-glibc `2.43`, info `[size] 128M`,
  shasum `531083928c8e37f6b31e324dbfd0b5a8323f989b1c57ff2c1368b889b5b1bd30`.
- Asset: **`neutron-clang-06092026.tar.zst`**, **77,768,187 bytes** (74.2 MiB), URL
  `https://github.com/Neutron-Toolchains/clang-build-catalogue/releases/download/06092026/neutron-clang-06092026.tar.zst`
  (HEAD 200, Content-Length 77768187).
- Earlier releases (same 24.0.0git; e.g. `30072026`, `30062026`, `17062026`, `09062026`) are in the same catalogue repo.
- Contents: clang + ld.lld + llvm-* **and binutils** (so `CROSS_COMPILE=aarch64-linux-gnu-` works without a separate GCC).
- Installer: antman (`https://raw.githubusercontent.com/Neutron-Toolchains/antman/main/antman`). Dependencies checked:
  **`zstd`, `wget`, `tar`**; downloads the `.tar.zst`, verifies sha256, extracts with `tar -I zstd -xf neutron-clang-<tag>.tar.zst`
  into the current directory (top-level `bin/`, `lib/`), removes the archive. `zstd` is **not installed** in WSL
  (candidate 1.6.0).
- Exact commands (plan; not run):
  ```bash
  apt-get install -y zstd
  mkdir -p /root/tc/neutron-clang && cd /root/tc/neutron-clang
  curl -L -o neutron-clang-06092026.tar.zst \
    https://github.com/Neutron-Toolchains/clang-build-catalogue/releases/download/06092026/neutron-clang-06092026.tar.zst
  echo "531083928c8e37f6b31e324dbfd0b5a8323f989b1c57ff2c1368b889b5b1bd30  neutron-clang-06092026.tar.zst" | sha256sum -c -
  tar -I zstd -xf neutron-clang-06092026.tar.zst && rm neutron-clang-06092026.tar.zst
  export PATH=/root/tc/neutron-clang/bin:$PATH
  ```
  (Or `bash <(curl -s https://raw.githubusercontent.com/Neutron-Toolchains/antman/main/antman) -S`. Extracted footprint not
  measured; catalogue says 128M, archive is 74 MiB — expect several hundred MB to ~2 GB with binutils/lib.)
- Proven users: Eureka R24U (4.4.302, boots), ginkgo 4.14.35x kernels (with LLVM=1).

### 3.4 Proton / EvaFang

- `kdrag0n/proton-clang`: last push **2021-05-22**, releases tag `20210522` (no asset files), clone-only
  (`git clone --depth=1 https://github.com/kdrag0n/proton-clang`), GitHub API `.size` = 13,643,503 KB (≈ 13.6 GB repo
  history/objects). 2021 build ⇒ clang 13-era. Stale; not recommended.
- **`EvaFang/Proton` does not exist**: `https://github.com/EvaFang/Proton`, `EvaFang/proton-clang`, `evaFang/Proton`,
  `evaFang/proton-clang` all **404**; GitHub user search shows `evaFang` with no public repos. (Dead end — skip.)

### 3.5 Arm GNU Toolchain (developer.arm.com)

Actual filename triplet is `aarch64-none-linux-gnu` (the `aarch64-linux-gnu` spelling is 404); URLs 302 to
`armkeil.blob.core.windows.net`. Latest found: **15.2.rel1** (15.3.rel1, 16.1.rel1 → 404).

| URL | HTTP | Content-Length |
|---|---|---|
| `https://developer.arm.com/-/media/Files/downloads/gnu/15.2.rel1/binrel/arm-gnu-toolchain-15.2.rel1-x86_64-aarch64-none-linux-gnu.tar.xz` | 302→200 | **159,241,804 B** (≈ 151.9 MiB) |
| `https://developer.arm.com/-/media/Files/downloads/gnu/15.2.rel1/binrel/arm-gnu-toolchain-15.2.rel1-x86_64-aarch64-none-elf.tar.xz` | 200 | **95,935,004 B** (≈ 91.5 MiB) |
| `…/14.3.rel1/binrel/arm-gnu-toolchain-14.3.rel1-x86_64-aarch64-none-linux-gnu.tar.xz` | 302→200 | **152,338,936 B** (≈ 145.3 MiB) |
| `…/14.3.rel1/binrel/arm-gnu-toolchain-14.3.rel1-x86_64-aarch64-none-elf.tar.xz` | 200 | **100,540,716 B** (≈ 95.9 MiB) |

Prefix is `aarch64-none-linux-gnu-` (not `aarch64-linux-gnu-`). Not needed: WSL already has the 4.9 Android binutils on disk
and apt has `gcc-aarch64-linux-gnu` for a `aarch64-linux-gnu-` prefix.

### 3.6 Linaro

- `https://releases.linaro.org/components/toolchain/binaries/latest-7/aarch64-linux-gnu/gcc-linaro-7.5.0-2019.12-x86_64_aarch64-linux-gnu.tar.xz`
  → **301 to `https://www.linaro.org/contact/`** (removed); directory index contains no `tar.xz`. **Not available** — do not plan on it.

---

## 4. Installed vs needed, apt command, recommended setup, smoke test, WSL gotchas

### 4.1 Installed vs needed (for ginkgo-q-oss 4.14.117 with existing TWRP prebuilts)

| Need | Status right now | Needed for Track A? |
|---|---|---|
| clang (AOSP 12.0.5 r416183b) + ld.lld/llvm-* | present in `/root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b/bin` | yes — PATH only |
| `aarch64-linux-android-` binutils/GCC 4.9 (elfedit, as, ld, objcopy…) | present in `/root/twrp/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9/bin` | yes — PATH only |
| gcc (host), make, bc, bison, flex, cpio, lz4, python3, perl, awk | installed (gcc 16.2.0, make 4.4.1, …) | yes — present |
| libssl-dev, libelf-dev, libncurses-dev | installed (3.6.5-2, 0.197-2, 6.6) | yes — present |
| dtc 1.8.1 | installed | optional (`DTC_EXT=/usr/sbin/dtc`) |
| zip, unzip, rsync, git, ccache | installed | packaging/optional |
| `zstd` | **missing** (cand 1.6.0+dfsg-0.4) | only for Neutron `.tar.zst` |
| `gcc-aarch64-linux-gnu` + `binutils-aarch64-linux-gnu` | **missing** (cand 4:16.2.0-1 / 2.47.50) | only for Neutron / Track B |
| `gcc-arm-linux-gnueabi` + `binutils-arm-linux-gnueabi` | **missing** (cand 4:16.2.0-2) | optional (CROSS_COMPILE_ARM32; not used by this tree) |
| pkg-config, xxd, pahole, java | **missing** | **not needed** for 4.14 kernel (java is ROM/userspace, R3-26) |

**Exact apt command (only if going Neutron/Track B or clean host; NOT run — R3-35 was building):**
```bash
apt-get update && apt-get install -y zstd gcc-aarch64-linux-gnu binutils-aarch64-linux-gnu
# optional 32-bit helper:
# apt-get install -y gcc-arm-linux-gnueabi binutils-arm-linux-gnueabi
```
Dry-run facts: the first line is 22 new packages; apt simulation says it would **remove `gcc-multilib` and `g++-multilib`**
(unused for kernel work; typical cross-gcc conflict on this forky snapshot) — no other removals. Nothing else is missing for Track A.

### 4.2 Recommended toolchain + exact env (Track A, ginkgo-q-oss 4.14.117)

```bash
export PATH=/root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b/bin:/root/twrp/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9/bin:$PATH
export ARCH=arm64
export CC=clang
export CLANG_TRIPLE=aarch64-linux-gnu-          # MUST NOT be aarch64-linux-android- (clang-android.sh check)
export CROSS_COMPILE=aarch64-linux-android-    # resolves aarch64-linux-android-elfedit for GCC_TOOLCHAIN_DIR
# host tools:
export HOSTCFLAGS="-Wall -Wmissing-prototypes -Wstrict-prototypes -O2 -fomit-frame-pointer -std=gnu89 -fcommon"
# optional: CC="ccache clang"  (ccache 4.14.3 present; /root/ccache exists)
```
No downloads, no apt installs, no extraction needed. This is exactly the R3-35 environment (plus `HOSTCC=gcc`).

### 4.3 Minimal smoke-test plan (ext4 `/root`, not `/mnt/c`)

```bash
# 1) source on ext4 (fork of ginkgo-q-oss @ 82e7d59525bd170160d671ea76c5f8721208d857)
git clone --branch ginkgo-q-oss --depth=1 https://github.com/MiCode/Xiaomi_Kernel_OpenSource.git /root/kbuild/src
cd /root/kbuild/src
# 2) configure (defconfig is under vendor/)
make O=/root/kbuild/out ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- CROSS_COMPILE=aarch64-linux-android- \
     vendor/ginkgo_defconfig
#    (or vendor/ginkgo-perf_defconfig; harmless warning: LOCALVERSION_AUTO reassign)
# 3) build (Image + vmlinux + dtbs; ~2.5 min on -j20)
time make -j20 O=/root/kbuild/out ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- CROSS_COMPILE=aarch64-linux-android- \
     HOSTCFLAGS="-Wall -Wmissing-prototypes -Wstrict-prototypes -O2 -fomit-frame-pointer -std=gnu89 -fcommon" all
# 3b) variant avoiding the in-tree dtc build entirely (and using dtc 1.8.1 for overlays):
#     ... DTC_EXT=/usr/sbin/dtc all
# 4) artefacts & sanity
ls -l out/arch/arm64/boot/Image out/arch/arm64/boot/Image.gz out/vmlinux out/System.map
file out/vmlinux; strings out/vmlinux | grep -m1 'Linux version'
```
Expected (from the concurrent R3-35 run on the same source + toolchain): `BUILD_EXIT=0`, **144 s** wall with `-j20`;
`out/arch/arm64/boot/Image` 34,841,088 B; `Image.gz` 12,249,231 B; `out/vmlinux` 275,520,704 B ELF64 aarch64;
`out/System.map` 5,767,876 B; 42 warnings, 0 errors; `WARNING: EXPORT symbol "gsi_write_channel_scratch" version
generation failed` (benign, also on stock-style builds). Keep `out/` outside git; device DTB/DTBO stay stock
per R3-02; only `Image`/`Image.gz` needed.
Neutron/Track B variant (if chosen later): same make line with `LLVM=1 LLVM_IAS=1 CROSS_COMPILE=aarch64-linux-gnu-
DTC_EXT=/usr/sbin/dtc` (fnxln recipe) or Eureka vendor-flag style (`CC=clang LD=ld.lld AR=llvm-ar NM=llvm-nm
STRIP=llvm-strip OBJDUMP=llvm-objdump`, no `LLVM=1`, `HOSTCC=clang HOSTCXX=clang++`) — needs the §4.1 apt line + Neutron.

### 4.4 WSL gotchas (each observed or derived from the tree/tool output)

1. **9p is slow and nearly full**: `/mnt/c` 37 G free (97 %), `/mnt/e` 17 G free (97 %), both 9p. Source, `out/`, toolchains
   go on ext4 (`/` has 886 G free; `/root/twrp` already 47 G).
2. **Host GCC 16 + `-fno-common` default breaks in-tree dtc**: first R3-35 attempt died at 28 s with
   `scripts/dtc/dtc-parser.tab.o:(.bss+0x10): multiple definition of 'yylloc'` / `ld returned 1 exit status` /
   `make[2]: *** scripts/dtc/dtc Error 1`. Fixes (either): add `-fcommon` to `HOSTCFLAGS` (as in §4.2), or
   `DTC_EXT=/usr/sbin/dtc` (skips in-tree dtc, uses dtc 1.8.1 from the distro).
3. **Python 2 `gcc-wrapper.py`**: default `CC = python scripts/gcc-wrapper.py $(REAL_CC)` (`Makefile:398`); the script is
   Python 2 (`print >> sys.stderr`). With Python 3.14 it fails if ever invoked → always pass `CC=clang` on the `make`
   command line (or `CC=$(CROSS_COMPILE)gcc` for a GCC build). `python` itself exists (`python-is-python3`), so no
   `python: not found`.
4. **OpenSSL 3.6.5 vs 4.14 scripts**: `scripts/extract-cert.c` and `sign-file.c` compile with many
   `-Wdeprecated-declarations` warnings (`ERR_get_error_line`, `ENGINE_load_builtin_engines`, `ENGINE_by_id`, `ENGINE_init`,
   `ENGINE_ctrl_cmd_string`); **not errors**, build exits 0. (No `-Werror` on HOSTCFLAGS. Do not add one.)
5. **Python 3.14**: no other build-path script needs Python 2 — kconfig, dtc, genksyms, modpost, kallsyms, sign-file,
   extract-cert are C; `scripts/ld-version.sh` is awk (works with host `GNU ld 2.47.50` → 247500000).
6. **`-fuse-ld=lld` / `LLVM=1` not applicable to 4.14 kbuild**: the tree's clang path forces `-no-integrated-as` and
   `--gcc-toolchain`/`--prefix` from `CROSS_COMPILE`; GNU as/ld (from `aarch64-linux-android-4.9`) are used. Do not pass
   `LLVM=1`/`LLVM_IAS=1` with the stock tree — only maintained Track B trees have those fixes.
7. **CLANG_TRIPLE**: must be `aarch64-linux-gnu-`; with `aarch64-linux-android-…` the Makefile's `clang-android.sh`
   check aborts the build.
8. **CROSS_COMPILE must expose `$(CROSS_COMPILE)elfedit`** (`Makefile:497`); the Android GCC 4.9 prebuilt's
   `aarch64-linux-android-elfedit` is there (it is missing in some upstream tarballs — Proton/Floppy scripts `touch` it).
9. **clang 12 latent `stpcpy`**: `lib/string.c` in ginkgo-q-oss has no `stpcpy`; if a config change triggers clang-12's
   `sprintf`→`stpcpy` optimisation, link fails with `undefined reference to 'stpcpy'`; fix = add `stpcpy` to `lib/string.c`.
10. **Memory/parallelism**: 15 GiB RAM + 4 GiB swap, 20 cores; `-j20` full kernel build peaked fine in R3-35 (144 s). If
    larger jobs (LTO, DEBUG_INFO + modules) need more, raise `[wsl2] memory=24GB processors=20 swap=8GB` in
    `C:\Users\Ignat\.wslconfig` (host has 32 GB). Disk is not a constraint (886 G free).
11. **Do not build on `/mnt/c`** (and never git-commit toolchains/out); invalidate stale `out/` with a clean build if
    switching compilers (`rm -rf out`).
12. **Concurrency**: while R3-35 ran, apt installs were avoided; the apt line in §4.1 removes `gcc-multilib`/`g++-multilib`
    (not used by builds) — run it only when no other agent is compiling, or wait for R3-35 to finish.

---

## 5. Evidence commands (reproducible)

```text
# WSL state (read-only)
wsl.exe -d Debian -u root -- bash -s   # cat /etc/os-release; uname -a; nproc; head -5 /proc/meminfo; free -h;
                                       # df -hT / /mnt/c /mnt/e; command -v <tool>; dpkg -l; apt-cache policy <pkg>;
                                       # curl -sS -o /dev/null -m 12 -w "http=%{http_code} t=%{time_total}s\n" -I <url>
# on-disk toolchains
/root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b/bin/clang --version        # Android clang 12.0.5
/root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b/bin/ld.lld --version       # LLD 12.0.5
/root/twrp/prebuilts/clang/host/linux-x86/clang-r383902/bin/clang --version         # Android clang 11.0.1
/root/twrp/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9/bin/aarch64-linux-android-gcc --version
du -sh /root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b                    # 1.4G
# AOSP prebuilts
git ls-remote --heads https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86   # main, master + tags
curl -s "https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+/refs/heads/main/?format=JSON"
curl -s "https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+/refs/heads/main/clang-r547379/AndroidVersion.txt?format=TEXT" | base64 -d
curl -sI -o /dev/null -w "%{http_code}\n" "https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/refs/tags/android-12.0.0_r34/clang-r416183b.tar.gz"
# Neutron
gh api repos/Neutron-Toolchains/clang-build-catalogue/releases/latest
curl -sL https://raw.githubusercontent.com/Neutron-Toolchains/clang-build-catalogue/main/06092026-info.txt
curl -sIL "https://github.com/Neutron-Toolchains/clang-build-catalogue/releases/download/06092026/neutron-clang-06092026.tar.zst" | grep -i content-length
# Proton / EvaFang / Linaro / Arm GNU
gh api repos/kdrag0n/proton-clang --jq '.pushed_at,.size'
curl -sI https://github.com/EvaFang/Proton | head -1        # 404
curl -sI "https://releases.linaro.org/components/toolchain/binaries/latest-7/aarch64-linux-gnu/gcc-linaro-7.5.0-2019.12-x86_64_aarch64-linux-gnu.tar.xz" | grep -i location   # -> linaro.org/contact/
curl -sIL -A "Mozilla/5.0" "https://developer.arm.com/-/media/Files/downloads/gnu/15.2.rel1/binrel/arm-gnu-toolchain-15.2.rel1-x86_64-aarch64-none-linux-gnu.tar.xz" | grep -i content-length
# ginkgo-q-oss expectations
curl -sL https://raw.githubusercontent.com/MiCode/Xiaomi_Kernel_OpenSource/ginkgo-q-oss/scripts/Makefile.lib | grep -n DTC
curl -sL https://raw.githubusercontent.com/MiCode/Xiaomi_Kernel_OpenSource/ginkgo-q-oss/scripts/dtc/Makefile | head -8
# Eureka R24U (Neutron Clang 24, 4.4.302, no LLVM=1)
curl -sL https://raw.githubusercontent.com/HyperRamzey/Eureka-Kernel-R24U/rom-crdroid16/README.md
# R3-35 corroboration (read-only logs)
head -5 /root/k35/logs/build_attempt2.log; tail -3 /root/k35/logs/build_attempt2.log; ls -l /root/k35/out/arch/arm64/boot
```

## 6. Scratch artifacts from the dead run (reused vs ignored)

- Reused: `_r3_toolchain/Makefile` (ginkgo-q-oss 4.14.117, `CLANG_FLAGS` lines 490-508, `PYTHON`/`gcc-wrapper` lines 393-398,
  LTO gate lines 1204-1210), `arch_arm64_Makefile` (clang `-mno-implicit-float`, `DTC_FLAGS := -@`), `AndroidKernel.mk`,
  `scripts_gcc-wrapper.py` (py2 print), `scripts_ld-version.sh`, `scripts_clang-android.sh`, `README`,
  `build.config.goldfish.arm64`.
- Context only (other ginkgo kernels' build recipes): `flop_build.sh`/`flop_ckbuild.sh`/`flop_tc.sh` (FloppyKernel:
  AOSP/Neutron/Proton/rm69/greenforce/ZyC/Rv + LineageOS GCC 4.9 clones), `other_builds/{arrow,kyv,lightning,pe}_*.sh`.
- Ignored: `opt_22.td`, `opt_23.td`, `opt_main.td`, `opt_release_20.x.td`, `opt_release_21.x.td` (clang `Options.td` tables;
  not needed for this audit).

*Known gaps*: Neutron extracted footprint not measured (no download per task rules); AOSP clang archive sizes not exposed by
the server (chunked); clang 24 / -21 / -22 not compile-tested against ginkgo-q-oss 4.14.117 (plan-only).
