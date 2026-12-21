# R3-38 — Durable juniper kernel build kit (`kernel_juniper/`), verified end-to-end

**Verdict: DONE.** New tracked directory `kernel_juniper/` holds the resolved juniper defconfig, a
one-command bash build script and a README. The script was run from a **fresh** output dir
(`/root/k38/out`) against `/root/k35/src` (pinned `ginkgo-q-oss` commit): **RC=0, 306 s**, resolved
config sha256 `de316be0…` (== tracked defconfig), `Image.gz` 11,020,893 B sha256 `393854d8…`,
10 `.ko`, 14 `.dtb` (all 14 byte-identical to R3-37). The fresh `Image.gz` hash does **not** equal
R3-37's `a06c4fff…`; the difference was isolated to build-identity metadata (compile.h, per-OUT
module-signing cert, initramfs cpio mtime, GNU build-id) — not config/flags (config, System.map,
dtbs identical; Image differs in exactly 29 bytes).

Host-only, no adb/phone, no commits. Did not modify `/root/k35/src` (clean before/after),
`/root/k37`, `/root/twrp` or any other tracked file. Scratch: `agents_out/_r3_kbuildkit/`, WSL
`/root/k38/`.

---

## 1. Deliverables (tracked)

| path | notes |
|---|---|
| `kernel_juniper/arch/arm64/configs/juniper_defconfig` | 5854 lines, 4774 symbols, sha256 `de316be01fc60c277b03cbc637b9c08df636557f2b361193ba834cd3579b8f48`; byte-identical to R3-37's draft/working `.config`; LF |
| `kernel_juniper/build_kernel_juniper.sh` | bash, `set -euo pipefail`, LF, 185 lines; env-overridable `SRC` (default `/root/k35/src` if present, else clone `--depth 1 -b ginkgo-q-oss` + pinned checkout), `OUT` (default `/root/kernel_juniper/out`), `JOBS` (default `nproc`), `TARGET` (default `all`), `CLANG_BIN`/`GCC_BIN`; toolchain checks with clear errors; verifies pinned commit; `cp` defconfig → `$OUT/.config`; `olddefconfig`; `make -j$JOBS O=$OUT ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- CROSS_COMPILE=aarch64-linux-android- HOSTCFLAGS="… -fcommon" $TARGET`; EXIT trap prints exit status, elapsed, resolved config sha256, kernelrelease, size+sha256 of `Image.gz`/`Image`/`vmlinux`, `.ko`/`.dtb` counts |
| `kernel_juniper/README.md` | provenance, defconfig derivation, toolchain, usage, last verified results, reproducibility analysis, known gaps |

`bash -n` passes (Git Bash + WSL). `git status --short` shows `kernel_juniper/` as the only new
path from this task (other `r3_*` reports are from parallel agents; `agents_out/_r3_kbuildkit/`
is gitignored via `/agents_out/_*/`).

## 2. Pinned-commit typo (premise correction)

The brief and reports R3-02/R3-35/R3-37 print the `ginkgo-q-oss` head as
`82e7d59525bd160170d671ea76c5f8721208d857`. **That object does not exist.** The real upstream
branch head, verified 2026-12-21 with
`git ls-remote https://github.com/MiCode/Xiaomi_Kernel_OpenSource.git refs/heads/ginkgo-q-oss`
and matching the `/root/k35/src` clone, is **`82e7d59525bd170160d671ea76c5f8721208d857`**
(nibbles 16/17 transposed in the reports). Commit subject unchanged: "Kernel: Xiaomi kernel
changes for Redmi Note 8 and Redmi Note 8T Android Q", 2021-02-01 13:21:17 +0800. The script and
README pin the verified SHA and note the typo.

## 3. End-to-end verification run (fresh OUT)

```
OUT=/root/k38/out bash /mnt/c/Users/Ignat/Downloads/Experiment/vsmart/kernel_juniper/build_kernel_juniper.sh
```
Source `/root/k35/src @ 82e7d59525bd170160d671ea76c5f8721208d857`, `JOBS=20`, `TARGET=all`,
fresh `OUT=/root/k38/out`. Log: `agents_out/_r3_kbuildkit/run.log` (447 lines; copied from WSL).

- **exit status 0**, elapsed **306 s** (olddefconfig 7 s: 02:19:03→02:19:10Z; build 298 s:
  02:19:10→02:24:08Z), 41 warning lines + 174 dtc warnings + 2 genksyms `gsi_write_channel_scratch`
  warnings, **0 errors**.
- resolved `$OUT/.config` sha256 `de316be01fc60c277b03cbc637b9c08df636557f2b361193ba834cd3579b8f48`
  == tracked defconfig (olddefconfig idempotent); `kernelrelease` `4.14.117-perf+`;
  banner `#1 SMP PREEMPT Mon Dec 21 07:22:24 +05 2026`.
- toolchain: clang 12.0.5 (r416183b), GCC 4.9.x `aarch64-linux-android-`, host gcc 16.2.0,
  make 4.4.1; no apt installs.
- source tree `git status --short` = 0 lines after the run.

| artifact | bytes | sha256 |
|---|---|---|
| `arch/arm64/boot/Image.gz` | 11,020,893 | `393854d879a58d0eca9ad027ce741e4f3d2675fcf21cc5280afabd9a41bce86e` |
| `arch/arm64/boot/Image` | 30,843,392 | `0a283b4b8ec48d7d1aed15da512075fe640830b4d494d9079ab230c072ff7572` |
| `vmlinux` | 269,815,176 | `7d191913894254913feb131e95ee9bbfc15b9b8d73a76b064eac8167379ef30b` |

- `gzip -t` OK; `zcat Image.gz | sha256sum` == `Image` sha256.
- 10 `.ko`: rdbg, mpq-adapter, mpq-dmx-hw-plugin, msm-geni-ir, mmc_test, wil6210, msm_11ad_proxy,
  lcd, efivarfs, br_netfilter.
- 14 `.dtb`, all byte-identical to R3-37 (and R3-35 for the 7 trinket ones): trinket-dp-idp
  `06de467b…`, trinket-external-codec-idp `b06e6a81…`, trinket-idp `5ff9b4ca…`, trinket-qrd
  `427fc56b…`, trinket-rumi `b5eb3bd4…`, trinket-usbc-external-codec-idp `f65a02f9…`,
  trinket-usbc-idp `3af8e930…` (+ apq8016-sbc, apq8096-db820c, ipq8074-hk01, msm8916-mtp,
  msm8992-bullhead-rev-101, msm8994-angler-rev-101, msm8996-mtp).

## 4. Why the fresh `Image.gz` ≠ R3-37 `a06c4fff…` (investigated, accounted for)

R3-37: `Image.gz` 11,020,897 B `a06c4fff4c199c3b245fab783aedb9a9af1b427a10e10c92df3a47e6fa4ddc86`;
`Image` 30,843,392 B `758f3780…`; `vmlinux` 269,815,176 B `8ceb1f07…`.

Config/flags are identical (same resolved `.config` bytes, same toolchain/command). The
differences are build-identity inputs kbuild embeds:

1. **`include/generated/compile.h`** — `UTS_VERSION` (`#N` + date) and byte/host strings.
   R3-37 = `#2 … Mon Dec 21 06:44:58 +05 2026` (it was attempt 2 in an OUT where attempt 1 had
   already bumped `.version`); fresh OUT = `#1` + current time.
2. **Module-signing key** — `CONFIG_MODULE_SIG=y` + `CONFIG_SYSTEM_TRUSTED_KEYRING=y` generate a
   random RSA-4096 key per fresh OUT (`certs/signing_key.pem` → `signing_key.x509`, 1324 B,
   `.incbin`ed into vmlinux via `certs/system_certificates.S`, hence in `Image`). Fresh cert
   sha256 `6b764964…` vs R3-37 `6b70a5e6…`.
3. **Initramfs cpio mtime** — `usr/gen_init_cpio` stamps the 3 default entries (`dev`,
   `dev/console`, `root`) with `time(NULL)` or `date -d "$KBUILD_BUILD_TIMESTAMP" +%s`
   (`scripts/gen_initramfs_list.sh:308-315`); 512-byte archive at `__initramfs_start` in `Image`.
   R3-37 kept attempt-1's mtime `0x6B288305` (01:38:13Z); a pinned rebuild used `0x6B28849A`
   (01:44:58Z).
4. **GNU build-id** — `-Wl,--build-id` (Makefile:940-942); arch/arm64 `objcopy -R .note` does not
   strip `.note.gnu.build-id`, so a 20-byte id (hash of linked vmlinux incl. debug info / OUT path)
   is in `Image`.

**Pinned-input repro:** fresh `/root/k38/out_repro` with R3-37's `certs/{signing_key.pem,x509.genkey}`
pre-seeded and `KBUILD_BUILD_VERSION=2 KBUILD_BUILD_TIMESTAMP='Mon Dec 21 06:44:58 +05 2026'
KBUILD_BUILD_USER=root KBUILD_BUILD_HOST=DESKTOP-3S2KROU`: RC=0, 254 s;
`compile.h` byte-identical, cert byte-identical, `System.map` identical (0-line diff), 14 dtbs
identical; `Image.gz` `0965350c…` (11,020,897 B). Byte diff of `Image` vs R3-37: **29 bytes** =
20-byte build-id + 3×3 hex chars of the cpio mtime (`305`→`49A`); nothing else. Repro output
(`out_repro`, 1.8 GB) was deleted after the diff for disk space; log kept as
`agents_out/_r3_kbuildkit/repro_pinned.log`.

So the kit reproduces the same code/data deterministically; R3-37's hash is history-dependent
(attempt-1 cpio mtime + `.version`=2 + `/root/k37/out` path in debug info/build-id) and is not
reachable from a clean OUT by config/flags alone. The fresh-build hash above is the kit's
canonical result.

## 5. Script checks

- `bash -n` OK (Git Bash, WSL); LF line endings verified (0 CR).
- Error/branch tests against a tiny local git repo: clone at pinned head (OK), clone with moved
  branch head → `checkout` fallback fetch-by-SHA (OK, ends at pinned), existing clone at wrong
  commit → clear error + exit 1 without mutation, missing toolchain → clear error + exit 1.
- Full build verified end-to-end (fresh OUT) — §3. Incremental RE-run in `/root/k38/out` not
  repeated to save disk; the script copies defconfig + runs olddefconfig each time.

## 6. Known gaps (documented in README §7)

- 31 stock-only symbols dropped by `olddefconfig` (no Kconfig/source in ginkgo-q-oss):
  VSM/ODM (`SYSFS_VSM_CLASS`, `VSM_OEMINFO`, `OEM_NEW_STANDARD`, `PRESS_KEY_TRIGGER_PANIC`,
  `WT_SYSTEM`, `WT_BOOTLOADER_LOG`, `WT_BOOT_REASON`, `DISABLE_TEMP_PROTECT`, `CNSS_TIMESYNC`),
  NFC (`SEC_NFC*` ×10), fingerprint (`FINGERPRINT`, `CHIPONE_FINGERPRINT`), touch
  (`TOUCHSCREEN_TID_*` ×6, `TOUCHSCREEN_NT36672_HOSTDL_SPI`, `INPUT_ABOV`), misc (`PWM_QCOM`,
  `SENSORS`). `synaptics_tcm` itself is present/enabled; its DT match is not
  `wt-touch,touchscreen`.
- No juniper DTS in tree (trinket dtbs only); stock DTB/DTBO must be used (R3-20).
- `Image.gz-dtb` not produced (appended-DTB/overlay off).
- `CONFIG_BACKLIGHT_KTD3136=y` is only a link fix (`sgm_brightness_set`), not juniper's backlight.
- Module signing/MODVERSIONS: stock keeps `MODVERSIONS=y` + `MODULE_SIG_FORCE=y` + auto per-OUT
  key; stock vendor modules (`audio_*`, `qca_cld3_wlan.ko`) are signed by Vsmart's key and will
  not load unless `MODULE_SIG_FORCE` is off/keys replaced, and CRCs must match stock
  `Module.symvers`. Point to `agents_out/r3_33_*.md` when present — **absent from `agents_out/`
  at the time of writing**.
- No `techpack/audio` / in-tree `qcacld-3.0` in ginkgo-q-oss (vendor modules only).

## 7. Files

- `kernel_juniper/README.md`, `kernel_juniper/build_kernel_juniper.sh`,
  `kernel_juniper/arch/arm64/configs/juniper_defconfig`
- `agents_out/r3_38_kernel_build_kit.md` (this report)
- `agents_out/_r3_kbuildkit/run.log` (fresh clean build, RC=0), `repro_pinned.log`
  (pinned-input repro, RC=0), `wsl_probe.txt` (trivial)
- WSL `/root/k38/`: `out/` (2.3 GB, kept), `run.log`, `repro.log`, `dtbs_k37.txt`,
  `dtbs_k38.txt`, `tinysrc/`; `out_repro/` deleted after analysis.
