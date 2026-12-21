# kernel_juniper — build kit for the Vsmart Joy 4 (juniper, SM6125) arm64 kernel

Minimal, self-contained kit that turns the successful `ginkgo-q-oss` kernel build
(R3-35 / R3-37) into a repeatable one-command build of the juniper kernel image.

| file | purpose |
|---|---|
| `arch/arm64/configs/juniper_defconfig` | resolved Linux 4.14.117 `.config` for juniper (5854 lines, sha256 `de316be01fc60c277b03cbc637b9c08df636557f2b361193ba834cd3579b8f48`) |
| `build_kernel_juniper.sh` | bash build script (`set -euo pipefail`); env-overridable `SRC` / `OUT` / `JOBS` / `TARGET` |
| `README.md` | this document |

---

## 1. Provenance

- **Source tree:** `MiCode/Xiaomi_Kernel_OpenSource`, branch `ginkgo-q-oss`, commit
  **`82e7d59525bd170160d671ea76c5f8721208d857`** (2021-02-01, "Kernel: Xiaomi kernel changes
  for Redmi Note 8 and Redmi Note 8T Android Q", based on Qualcomm
  `LA.UM.8.11.r1-02400-NICOBAR.0`).
- **Hash typo in the earlier reports:** R3-02/R3-35/R3-37 and the task brief print the commit as
  `82e7d59525bd160170d671ea76c5f8721208d857` (nibbles 16/17 transposed; that object does not
  exist). Verified 2026-12-21 with
  `git ls-remote https://github.com/MiCode/Xiaomi_Kernel_OpenSource.git refs/heads/ginkgo-q-oss`
  and against the existing clone `/root/k35/src` — both give
  `82e7d59525bd170160d671ea76c5f8721208d857`. The script pins the verified SHA.
- **Kernel version:** Makefile `VERSION=4 PATCHLEVEL=14 SUBLEVEL=117` → Linux 4.14.117;
  `CONFIG_LOCALVERSION="-perf"`, `CONFIG_LOCALVERSION_AUTO` unset. The tree is a shallow clone
  not at an annotated tag, so `scripts/setlocalversion` appends `+` → kernelrelease
  **`4.14.117-perf+`**, the same string as the stock phone kernel.
- The tree is a SM6125/trinket (Redmi Note 8/8T) BSP: it has `ARCH_TRINKET`, `PINCTRL_TRINKET`,
  `synaptics_tcm`, etc., but **no juniper DTS and none of the Vsmart/Longcheer/Wingtech
  drivers** (see §7).

## 2. How `juniper_defconfig` was derived (R3-37)

1. **Stock phone config** (`config.gz` → `agents_out/_r3_phone/juniper_config.txt`):
   5868 lines, 4788 symbols, sha256 `9b724c2e5c9d54d66d2a3e7dee4dd8acaf92818b0815eeaca69c9168eafdcbc8`,
   header `# Linux/arm64 4.14.117 Kernel Configuration`, `CONFIG_LOCALVERSION="-perf"`.
2. **Seed + `olddefconfig`** against ginkgo-q-oss (`cp` to `$OUT/.config`; `make O=$OUT ARCH=arm64 olddefconfig`):
   - 0 value changes to any surviving stock symbol; 4774 symbols resolved;
   - **31 stock-only symbols silently dropped** — they have no Kconfig entry and no source in
     ginkgo-q-oss (VSM/ODM, WT, TID touch, NT36672, SEC_NFC, CHIPONE fingerprint, ABOV; full
     list in §7);
   - **17 ginkgo-Kconfig symbols added** at their defaults: `BOOT_INFO=y`, `PSTORE_LAST_KMSG=y`,
     `CONFIG_BACKLIGHT_KTD3136=n`, `TOUCHSCREEN_SYNAPTICS_TCM_TOUCH=n`, and the other Xiaomi
     C3J/FPC/GF3208 switches `=n`.
3. **The one link fix:** the first full build (`make -j20 all`) failed only at the vmlinux link
   with `undefined reference to 'sgm_brightness_set'` — ginkgo's
   `drivers/gpu/drm/msm/dsi-staging/dsi_panel.c:773` calls it unconditionally, but it is defined
   only in `drivers/leds/ktd3136_bl.c`, gated by the Xiaomi-added `CONFIG_BACKLIGHT_KTD3136`.
   Setting **`CONFIG_BACKLIGHT_KTD3136=y`** (one line) + `olddefconfig` makes the build link
   cleanly (link-compat only; the driver probes only on a matching DT node).
4. Result = this **`juniper_defconfig`** (5854 lines, sha256 `de316be0…`), byte-identical to
   R3-37's working `/root/k37/out/.config`. Running `olddefconfig` on it is a no-op (R3-38
   verified: the resolved `$OUT/.config` keeps sha256 `de316be0…`).

The file is a *fully resolved* `.config` (not a minimal arch defconfig): the script copies it to
`$OUT/.config` and runs `olddefconfig`, exactly as R3-37 did, so the source tree is never
modified (no `juniper_defconfig` has to be dropped into `arch/arm64/configs/` of the tree).

## 3. Toolchain (pre-existing WSL2 Debian TWRP prebuilts; nothing installed)

| component | path | version |
|---|---|---|
| clang | `/root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b/bin/clang` | Android clang 12.0.5 (r416183b) |
| cross gcc / binutils | `/root/twrp/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9/bin` | GCC 4.9.x 20150123 (prerelease) |
| host gcc | `/usr/bin/gcc` | Debian gcc 16.2.0 |
| host tools | make 4.4.1, bc, flex, bison, perl, python3, openssl, git | present |
| CPU | 20 cores (`-j20` default) | |

Flags used (identical to the working R3-35/R3-37 command):

```bash
export PATH=/root/twrp/prebuilts/clang/host/linux-x86/clang-r416183b/bin:/root/twrp/prebuilts/gcc/linux-x86/aarch64/aarch64-linux-android-4.9/bin:$PATH
export ARCH=arm64 SUBARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- CROSS_COMPILE=aarch64-linux-android-
export HOSTCFLAGS="-Wall -Wmissing-prototypes -Wstrict-prototypes -O2 -fomit-frame-pointer -std=gnu89 -fcommon"
```

- `HOSTCFLAGS=… -fcommon` is required for the in-tree host `dtc` with host gcc ≥ 10
  (`dtc-parser.tab.o` / `dtc-lexer.lex.o`: multiple definition of `yylloc`).
- With `CC=clang` the kernel Makefile derives `--target=$(CLANG_TRIPLE)` and the
  `--prefix`/`--gcc-toolchain` from `which $(CROSS_COMPILE)elfedit`, and forces
  `-no-integrated-as`, so GNU `as`/`ld` from the 4.9 binutils are used.
- No apt installs, no source-tree edits: everything is built out-of-tree with `O=$OUT`.

## 4. Usage

From the host (WSL2 Debian as root):

```bash
wsl.exe -d Debian -u root -- bash /mnt/c/Users/Ignat/Downloads/Experiment/vsmart/kernel_juniper/build_kernel_juniper.sh
```

or inside WSL:

```bash
SRC=/root/k35/src OUT=/root/kernel_juniper/out JOBS=20 TARGET=all \
  bash /mnt/c/Users/Ignat/Downloads/Experiment/vsmart/kernel_juniper/build_kernel_juniper.sh
```

| env var | default | meaning |
|---|---|---|
| `SRC` | `/root/k35/src` if it exists, else `/root/kernel_juniper/src` | kernel source; if absent it is cloned (`git clone --depth 1 --single-branch -b ginkgo-q-oss https://github.com/MiCode/Xiaomi_Kernel_OpenSource.git`) and checked out at the pinned commit; an existing tree at any other commit is rejected with a clear error (never modified) |
| `OUT` | `/root/kernel_juniper/out` | build dir (`O=`); use a fresh dir for a clean build, reuse for incremental |
| `JOBS` | `nproc` | `make -j` |
| `TARGET` | `all` | make target(s), e.g. `Image.gz` or `dtbs` |
| `CLANG_BIN` / `GCC_BIN` | TWRP prebuilts (§3) | toolchain bin dirs |
| `KERNEL_REPO` / `KERNEL_BRANCH` / `PINNED_COMMIT` | MiCode ginkgo-q-oss @ `82e7d595…` | source pin overrides (for testing) |
| `KBUILD_BUILD_VERSION`, `KBUILD_BUILD_TIMESTAMP`, `KBUILD_BUILD_USER`, `KBUILD_BUILD_HOST` | unset (kbuild defaults) | standard kbuild build-identity env; passed through if exported (see §6) |

Steps performed: verify toolchain + host tools → acquire/verify `SRC` commit → `mkdir -p $OUT`
→ `cp arch/arm64/configs/juniper_defconfig $OUT/.config` → `make O=$OUT ARCH=arm64 olddefconfig`
→ `make -j$JOBS O=$OUT ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu-
CROSS_COMPILE=aarch64-linux-android- HOSTCFLAGS="… -fcommon" ${TARGET:-all}`.

At exit (success or failure, via an `EXIT` trap) the script prints: exit status, elapsed time,
`SRC @ commit`, resolved `.config` sha256, `kernelrelease`, size + sha256 of
`$OUT/arch/arm64/boot/Image.gz`, `$OUT/arch/arm64/boot/Image`, `$OUT/vmlinux`, and the counts
of `.ko` / `.dtb` files.

## 5. Last verified results (R3-38, 2026-12-21)

Fresh `OUT=/root/k38/out`, `SRC=/root/k35/src @ 82e7d59525bd170160d671ea76c5f8721208d857`
(clean, unmodified before and after), `JOBS=20`, `TARGET=all`:

- **exit status 0**, elapsed **306 s** (olddefconfig 7 s + build 298 s; R3-37 measured 198 s on a
  quieter host), 41 compiler/script warning lines + 174 dtc warnings + 2 genksyms
  `gsi_write_channel_scratch` warnings, **0 errors**.
- resolved `$OUT/.config` sha256 `de316be01fc60c277b03cbc637b9c08df636557f2b361193ba834cd3579b8f48`
  (identical to the tracked defconfig), `kernelrelease` **`4.14.117-perf+`**,
  banner: `Linux version 4.14.117-perf+ (root@DESKTOP-3S2KROU) (Android (7284624, based on
  r416183b) clang version 12.0.5 …) #1 SMP PREEMPT Mon Dec 21 07:22:24 +05 2026`.

| artifact | bytes | sha256 |
|---|---|---|
| `arch/arm64/boot/Image.gz` | 11,020,893 | `393854d879a58d0eca9ad027ce741e4f3d2675fcf21cc5280afabd9a41bce86e` |
| `arch/arm64/boot/Image` | 30,843,392 | `0a283b4b8ec48d7d1aed15da512075fe640830b4d494d9079ab230c072ff7572` |
| `vmlinux` | 269,815,176 | `7d191913894254913feb131e95ee9bbfc15b9b8d73a76b064eac8167379ef30b` |

- `gzip -t` OK; `zcat Image.gz | sha256sum` == `Image` sha256.
- **10 `.ko`:** `rdbg`, `mpq-adapter`, `mpq-dmx-hw-plugin`, `msm-geni-ir`, `mmc_test`,
  `wil6210`, `msm_11ad_proxy`, `lcd`, `efivarfs`, `br_netfilter`.
- **14 `.dtb`** (7 trinket + 7 unrelated platforms enabled by the stock config), all 14
  byte-identical to R3-37 and R3-35. Trinket set:
  `trinket-dp-idp 06de467b…`, `trinket-external-codec-idp b06e6a81…`, `trinket-idp 5ff9b4ca…`,
  `trinket-qrd 427fc56b…`, `trinket-rumi b5eb3bd4…`,
  `trinket-usbc-external-codec-idp f65a02f9…`, `trinket-usbc-idp 3af8e930…`.
- Run log: `agents_out/_r3_kbuildkit/run.log` (full script + make output).

Script validation: `bash -n build_kernel_juniper.sh` OK (Git Bash and WSL); clone path, pinned
checkout fallback, wrong-commit rejection and missing-toolchain error exercised against a tiny
local git repo.

## 6. Reproducibility — why the fresh hash differs from R3-37's `a06c4fff…`

R3-37's build (incremental second link in `/root/k37/out`) produced:
`Image.gz` 11,020,897 B `a06c4fff4c199c3b245fab783aedb9a9af1b427a10e10c92df3a47e6fa4ddc86`,
`Image` 30,843,392 B `758f3780cd38cfab93af37fb8c9a68651aa14fa62194491cc847543f3a2bfceb`,
`vmlinux` 269,815,176 B `8ceb1f07cae6e3a8a91876e7914c762e848d7eddd893f2f183ed5e74df4dfe99`.

Config and flags are identical (`$OUT/.config` sha256 `de316be0…`; same toolchain/command), but
a fresh `OUT` necessarily differs in three **build-identity** inputs that kbuild bakes into
`vmlinux`/`Image`:

1. **`include/generated/compile.h`** — `UTS_VERSION` carries the build number and timestamp
   (`#N SMP PREEMPT <date>`), plus `LINUX_COMPILE_BY/HOST`. R3-37 shows `#2 … Mon Dec 21
   06:44:58 +05 2026` because attempt 1 had already bumped `$OUT/.version` and attempt 2 linked
   in an existing OUT. A fresh OUT gives `#1` + current time. Pinnable with
   `KBUILD_BUILD_VERSION` and `KBUILD_BUILD_TIMESTAMP`.
2. **Module signing key** — `CONFIG_MODULE_SIG=y` + `CONFIG_SYSTEM_TRUSTED_KEYRING=y` make the
   build generate a fresh RSA-4096 key pair per OUT (`certs/signing_key.pem` →
   `certs/signing_key.x509`, 1324 B); `certs/system_certificates.S` `.incbin`s that certificate
   into vmlinux (so it is inside `Image`). The fresh build's cert sha256 is `6b764964…`;
   R3-37's is `6b70a5e6…`. Reusing the same `certs/{signing_key.pem,x509.genkey}` in a fresh
   OUT keeps it identical.
3. **Built-in initramfs cpio** — `usr/gen_init_cpio` stamps the 3 default entries (`dev`,
   `dev/console`, `root`) with `mtime = time(NULL)`, or
   `date -d "$KBUILD_BUILD_TIMESTAMP" +%s` when `KBUILD_BUILD_TIMESTAMP` is set
   (`scripts/gen_initramfs_list.sh:308-315`). This 512-byte archive sits at `__initramfs_start`
   in `Image`. R3-37 kept the mtime from its *failed attempt 1* (`0x6B288305` =
   2026-12-21T01:38:13Z), while the pinned rebuild used the pinned timestamp's epoch
   (`0x6B28849A` = 01:44:58Z) — the two R3-37 values differ by 405 s by construction.
4. **GNU build-id note** — the kernel links with `-Wl,--build-id` (Makefile:940-942) and
   arch/arm64 `objcopy -R .note` does not strip `.note.gnu.build-id`; the 20-byte id is in
   `Image` and hashes the linked vmlinux including debug info (so it also changes with the
   `OUT` path string).

**Repro check (R3-38):** a fresh `/root/k38/out_repro` built with R3-37's
`certs/{signing_key.pem,x509.genkey}` pre-seeded and
`KBUILD_BUILD_VERSION=2 KBUILD_BUILD_TIMESTAMP='Mon Dec 21 06:44:58 +05 2026'
KBUILD_BUILD_USER=root KBUILD_BUILD_HOST=DESKTOP-3S2KROU` finished RC=0 (254 s) with
`compile.h` **byte-identical**, signing certificate **byte-identical**, `System.map`
**identical** (0-line diff), all 14 dtbs identical; its `Image.gz` was
`0965350c62d8c6db27dd38a146d00cfb22e1174bad204d183f4325c53b21f1a3` (same size 11,020,897 B).
Byte-level diff of the two `Image` files: **29 bytes** — the 20-byte build-id plus 3×3 hex
chars of the cpio mtime (`305` → `49A`). Nothing else differed. (`out_repro` and its vmlinux
+296 B of debug path strings were deleted after the diff to save disk; hashes are in
`agents_out/_r3_kbuildkit/repro_pinned.log`.)

**Conclusion:** same config + same flags + same toolchain reproduce the same code/data
(identical `System.map`, identical dtbs, identical `Image` except build-identity metadata).
R3-37's `a06c4fff…` is not a clean-build invariant — it encodes attempt-1's initramfs mtime,
`.version`=2 and the `/root/k37/out` path (debug info → build-id). Expect a fresh build to
differ from it in exactly those bytes.

## 7. Known gaps

- **31 dropped stock-only symbols** (no Kconfig/source in ginkgo-q-oss; port candidates):
  - Vsmart/Longcheer/ODM: `SYSFS_VSM_CLASS`, `VSM_OEMINFO`, `OEM_NEW_STANDARD`,
    `PRESS_KEY_TRIGGER_PANIC` (stock y); `WT_SYSTEM`, `WT_BOOTLOADER_LOG`, `WT_BOOT_REASON`,
    `DISABLE_TEMP_PROTECT`, `CNSS_TIMESYNC` (stock n).
  - NFC: `SEC_NFC`, `SEC_NFC_PRODUCT_N5`, `SEC_NFC_IF_I2C`, `SEC_NFC_GPIO_CLK`, `SEC_NFC_LDO_EN`
    (y); `SEC_NFC_PRODUCT_N3`, `SEC_NFC_IF_UART`, `SEC_NFC_IF_I2C_GPIO`, `SEC_NFC_DEDICATED_CLK`,
    `SEC_NFC_PMIC_LDO` (n).
  - Fingerprint: `FINGERPRINT`, `CHIPONE_FINGERPRINT` (y).
  - Touch: `TOUCHSCREEN_TID_SUPPORT`, `TOUCHSCREEN_TID_PROC_SUPPORT`,
    `TOUCHSCREEN_TID_OPENSHORT_TEST`, `TOUCHSCREEN_TID_LOCKDOWNINFO_SUPPORT`,
    `TOUCHSCREEN_TID_GESTURE_SUPPORT`, `TOUCHSCREEN_NT36672_HOSTDL_SPI` (y);
    `TOUCHSCREEN_TID_OPENSHORT_TEST_STORE_RESULT`, `INPUT_ABOV` (n).
  - Misc: `PWM_QCOM`, `SENSORS` (n).
  - Consequence: NFC, ChipOne fingerprint, Vsmart OEM info, Wingtech `wt_sys` and the
    Novatek/TID touch paths are **not** in this kernel. `synaptics_tcm` *is* present and enabled
    (`CONFIG_TOUCHSCREEN_SYNAPTICS_TCM=y`; ginkgo's new `TOUCHSCREEN_SYNAPTICS_TCM_TOUCH` is n),
    but its DT match is `synaptics,tcm-*`, not juniper's `wt-touch,touchscreen` (R3-02).
- **No juniper DTS in the tree** — only the 7 trinket dtbs (plus 7 other platforms); no
  `juniper`/`vsmart`/`wt-touch` node. Stock DTB/DTBO are not produced here; the stock
  devicetree must be used until a juniper DTS is written (R3-20).
- **`Image.gz-dtb` not produced** — `CONFIG_BUILD_ARM64_APPENDED_DTB_IMAGE` and
  `CONFIG_BUILD_ARM64_DT_OVERLAY` are unset; a boot.img needs `Image.gz` + DTB/DTBO assembled
  separately.
- **Backlight** — `CONFIG_BACKLIGHT_KTD3136=y` (Xiaomi `ktd3136_bl.c`) is enabled purely so
  `sgm_brightness_set` resolves; it is not juniper's panel/backlight stack. The DT/backlight
  path must be decided (`CONFIG_BACKLIGHT_QCOM_SPMI_WLED` is the stock one).
- **Modules / signing / MODVERSIONS** — the stock config keeps `CONFIG_MODVERSIONS=y`,
  `CONFIG_MODULE_SIG=y`, `CONFIG_MODULE_SIG_FORCE=y`, `CONFIG_MODULE_SIG_ALL=y`,
  `CONFIG_MODULE_SIG_SHA512=y`, so vermagic is `4.14.117-perf+ SMP preempt mod_unload
  modversions aarch64` (matches stock vendor modules). But with `MODULE_SIG_FORCE=y` only
  modules signed by a key in the built-in keyring load: this kernel's keyring holds the
  per-OUT auto-generated cert (and no `SYSTEM_TRUSTED_KEYS`), not Vsmart's key, so stock
  `/vendor/lib/modules` (`audio_*.ko`, `qca_cld3_wlan.ko`) will not load unless
  `CONFIG_MODULE_SIG_FORCE` is turned off / the stock keyring is reproduced, and exported
  symbol CRCs in `Module.symvers` must match stock `Module.symvers` for those modules to load.
  Module-ABI/signing analysis: see `agents_out/r3_33_*.md` when present (not present in
  `agents_out/` at the time of writing, 2026-12-21).
- **Vendor-only components** — ginkgo-q-oss has no `techpack/audio` and no in-tree `qcacld-3.0`
  WLAN; audio/WLAN stay vendor modules (R3-02).
- The 7 non-trinket dtbs (`apq8016-sbc`, `apq8096-db820c`, `ipq8074-hk01`, `msm8916-mtp`,
  `msm8992-bullhead-rev-101`, `msm8994-angler-rev-101`, `msm8996-mtp`) are built because the
  stock config enables other `ARCH_*` platforms; harmless.

## 8. Files / evidence

- This kit: `kernel_juniper/{README.md, build_kernel_juniper.sh, arch/arm64/configs/juniper_defconfig}`.
- R3-38 run log: `agents_out/_r3_kbuildkit/run.log`; pinned-input repro log:
  `agents_out/_r3_kbuildkit/repro_pinned.log`; report: `agents_out/r3_38_kernel_build_kit.md`.
- Prior reports: `agents_out/r3_35_kernel_build_smoke.md`,
  `agents_out/r3_37_juniper_defconfig_build.md`,
  `agents_out/r3_37_juniper_olddefconfig.diff`,
  `agents_out/r3_37_juniper_defconfig_draft.txt`, `agents_out/r3_02_sm6125_kernel.md`.
- Read-only inputs used: `/root/k35/src` (pinned clone), `/root/twrp/prebuilts` (toolchain).
  R3-38 scratch: WSL `/root/k38/` (`out/` kept, `out_repro/` removed after diffing) — not
  part of the repo.
