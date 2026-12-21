# R3-61 — Integrated juniper candidate kernel build (ginkgo-q-oss 4.14.117 + R3-53 touch port + juniper defconfig, MODULE_SIG_FORCE=n)

**Result: SUCCESS — the integrated tree builds cleanly, RC=0 (152 s), 0 errors.**
`/root/r3_61/src` = ginkgo-q-oss `82e7d59525bd170160d671ea76c5f8721208d857` + `agents_out/_r3_53/r3_53_touch_driver_port.patch`
(20 files, applied cleanly to a private copy of `/root/k35/src`), config = `kernel_juniper/arch/arm64/configs/juniper_defconfig`
with `CONFIG_MODULE_SIG_FORCE` turned off, `olddefconfig` rc=0, `make -j20 all` with the R3-35/R3-37 clang-r416183b flags →
`Image.gz` **11,030,661 B sha256 `91c14d20ddb2ccd1869de9dc6e899b71c3d27b8a0da69a223c9267cea5d17650`**,
kernelrelease **`4.14.117-perf+`**, 10 `.ko`, 14 `.dtb` (7 trinket dtbs byte-identical to R3-35/R3-37/R3-38),
all touch-port symbols/strings present in `Image`. **No source-tree fix was needed**: the integrated patch is
byte-identical to the R3-53 patch (`40692923…`); the only config delta is `MODULE_SIG_FORCE` y→not-set plus the
stale `TOUCHSCREEN_SYNAPTICS_TCM_TOUCH` line dropped by `olddefconfig`.

Host-only: no adb, no phone, no commits/pushes. Wrote only `/root/r3_61`, `agents_out/_r3_61/`, this report.
`/root/k35`, `/root/r3_53`, `/root/k44`, `/root/r3_45/46` untouched (read-only inputs). `/root/r3_61/out` (2.3 GB)
was deleted after recording evidence; `Image.gz`, config, `System.map`/`Module.symvers`, logs are kept (E: free 21 GB after).

---

## 1. Inputs and tree preparation

| item | value |
|---|---|
| base tree | `/root/k35/src` @ `82e7d59525bd170160d671ea76c5f8721208d857` (`git status --short` = 0 lines before copy) |
| my copy | `/root/r3_61/src` (`cp -a`, 1.2 GB, 18 s) |
| touch patch | `agents_out/_r3_53/r3_53_touch_driver_port.patch`, 333,662 B, sha256 `4069292364341f843871af106575cfe4a32f6d798c089f7cb4a8ed5713d2427c` (matches R3-53 report) |
| patch apply | `git apply --check` → all 20 files OK; `git apply` → OK (5 trailing-whitespace warnings in Jing source, identical to R3-53) |
| tree state after | 18 `M` + 2 `??` (`drivers/input/touchscreen/update_tpfw_notifier.c`, `include/linux/update_tpfw_notifier.h`) = the same 20 files; no other modification |
| toolchain env | `/root/r3_61/env_clang12_android.sh`, identical to R3-35/R3-37/R3-53: `PATH` = TWRP clang-r416183b + aarch64-linux-android-4.9; `ARCH=arm64 SUBARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- CROSS_COMPILE=aarch64-linux-android-`; `HOSTCFLAGS="-Wall -Wmissing-prototypes -Wstrict-prototypes -O2 -fomit-frame-pointer -std=gnu89 -fcommon"`; plus `LC_ALL=C LANG=C` |
| clang | Android clang 12.0.5 (r416183b), `Android (7284624, based on r416183b)` |

## 2. Config

- Draft: `kernel_juniper/arch/arm64/configs/juniper_defconfig`, 5854 lines, sha256 `de316be01fc60c277b03cbc637b9c08df636557f2b361193ba834cd3579b8f48`.
- **`juniper_defconfig` does contain `CONFIG_MODULE_SIG_FORCE=y`** (line 330). A working copy was made with that line
  changed to `# CONFIG_MODULE_SIG_FORCE is not set` (`/root/r3_61/juniper_defconfig`, sha256
  `7fc973a12113228f9e729b41216aef07d661cb8f657dd0b714f342854cbb7498`), then copied to `$OUT/.config`.
- `make O=/root/r3_61/out ARCH=arm64 olddefconfig` → **rc=0**, 12 s. Resolved `.config` sha256
  `0042b6655ce7c9e8b5aa6b59fdbd7f41e7a9ff2614961c26a6ae7c259ec0b83c` (unchanged by the build; 155,721 B
  `resolved.config`). `out/include/config/kernel.release` = `4.14.117-perf+`.
- **Diff resolved vs draft: 19 lines / 2 hunks** (`agents_out/_r3_61/config_delta_vs_juniper_defconfig.diff`):
  1. `CONFIG_MODULE_SIG_FORCE=y` → `# CONFIG_MODULE_SIG_FORCE is not set` (requested);
  2. `# CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_TOUCH is not set` line dropped — symbol no longer exists in the Jing
     Kconfig that R3-53 installed (same as R3-53 §5).
- Key resolved values:
  `CONFIG_LOCALVERSION="-perf"`, `CONFIG_MODVERSIONS=y`, `CONFIG_MODULE_SIG=y`, `# CONFIG_MODULE_SIG_FORCE is not set`,
  `CONFIG_MODULE_SIG_ALL=y`, `CONFIG_MODULE_SIG_SHA512=y`, `CONFIG_MODULE_SIG_HASH="sha512"`,
  `CONFIG_MODULE_SIG_KEY="certs/signing_key.pem"`, `CONFIG_FW_LOADER_USER_HELPER_FALLBACK=y`,
  `CONFIG_TOUCHSCREEN_SYNAPTICS_TCM=y`, `_SPI/_CORE/_DEVICE/_TESTING/_RECOVERY/_ZEROFLASH/_DIAGNOSTICS=y`,
  `CONFIG_BACKLIGHT_KTD3136=y`.
- The config delta is **not** part of the source patch (same out-of-tree seeding convention as `kernel_juniper`/R3-53);
  it is delivered as `juniper_defconfig_modsigoff` + `config_delta_vs_juniper_defconfig.diff` under `agents_out/_r3_61/`.

## 3. Build

Script `/root/r3_61/build.sh` (kept in `agents_out/_r3_61/build.sh`):

```bash
source /root/r3_61/env_clang12_android.sh
export LC_ALL=C LANG=C
cd /root/r3_61/src
make -j20 O=/root/r3_61/out ARCH=arm64 CC="$CC" CLANG_TRIPLE="$CLANG_TRIPLE" \
     CROSS_COMPILE="$CROSS_COMPILE" HOSTCFLAGS="$HOSTCFLAGS" all > /root/r3_61/logs/build.log 2>&1
```

- **exit status 0**; start `2026-12-21T05:29:10Z` → end `2026-12-21T05:31:42Z` = **152 s** (fresh `O=`).
- Log: 423 lines (`agents_out/_r3_61/build.log`). **0 error lines** (no `error:`, no `Error N`, no `undefined reference`).
- Warnings:
  - **42** clang/script `warning:` lines = the 41 baseline R3-38 warnings + **1** in
    `drivers/input/touchscreen/synaptics_tcm/synaptics_tcm_zeroflash.c:983` (`-Wmisleading-indentation`, pre-existing
    Jing source; R3-53 saw the same kind). **No warnings** in `update_tpfw_notifier.c`, `dsi_panel.c`, `firmware_class.c`,
    `synaptics_tcm_{core,spi,touch}.c`.
  - **174** dtc `Warning (…)` lines (pre-existing trinket DTS formatting: `pm8008-regulator` reg lengths etc., same as R3-35/38).
  - **2** genksyms lines `WARNING: EXPORT symbol "gsi_write_channel_scratch" …` (cosmetic, same as every prior build).

### Artifacts (final, build in `/root/r3_61/out` before cleanup)

| artifact | bytes | sha256 |
|---|---:|---|
| `arch/arm64/boot/Image.gz` | **11,030,661** | `91c14d20ddb2ccd1869de9dc6e899b71c3d27b8a0da69a223c9267cea5d17650` |
| `arch/arm64/boot/Image` | 30,843,392 | `04583b1b01cb871e4d43c1549591aa871d9f9b681abfffffdda2652ed671b3f8` |
| `vmlinux` (deleted after checks) | 270,032,896 | `7309ec179b2f164a3d8c54369b77fbe20c136e3c280d14aee7962bac74e81d14` |
| `System.map` (kept in `/root/r3_61/keep/`) | 4,768,395 | `5e879a63794c5ca40a3b3e1bde2cb830dcaca398f6c7c0956a21a6ab8843982b` |
| `Module.symvers` (kept; copy in `_r3_61/`) | 632,137 | `760391ff9a763c18ccdfa414edfe065240ac4ec543337f6985a033a6dba2f541` |

- `gzip -t` OK; `zcat Image.gz | sha256sum` == `Image` sha256 (`04583b1b…`).
- `file Image`: *Linux kernel ARM64 boot executable Image, little-endian, 4K pages*.
- Banner: `Linux version 4.14.117-perf+ (root@DESKTOP-3S2KROU) (Android (7284624, based on r416183b) clang version 12.0.5) #1 SMP PREEMPT Mon Dec 21 10:31:26 +05 2026`.
- `module_layout` in `Module.symvers`: **`0x28758ded`** = stock (`Module.symvers.juniper`) **MATCH**.

## 4. Symbol and string checks (the touch port is in the Image)

`System.map`:

```
ffffff80089a666c T update_tpfw_register_client
ffffff80089a668c T update_tpfw_unregister_client
ffffff80089a66ac T update_tpfw_notifier_call_chain
ffffff800a6a76b8 B tpfw_notifier_list
ffffff80089a6b9c t syna_tcm_spi_probe
ffffff80089a7f58 t syna_tcm_probe
ffffff80089ac28c t syna_resume_work_queue
ffffff80089ac300 t syna_update_tpfw_fb_notifier_callback
ffffff80089b2e0c t zeroflash_syncbox
ffffff80089b3ae0 t zeroflash_do_f35_firmware_download
ffffff80089b4274 t zeroflash_do_romboot_firmware_download
ffffff80089b4a38 t zeroflash_sysfs_hdl_store
```

`strings -a Image` counts (all as expected from R3-53):

| string | count |
|---|---:|
| `wt-touch,touchscreen` | 1 |
| `synaptics,tcm-spi` | 1 |
| `hdl_firmware.img` | 1 |
| `synaptics/hdl_firmware.img` | **0** |
| `/vendor/firmware/` | 1 |
| `lcd_load_fw begin` / `lcd_load_fw end` / `lcd_load_fw do noting` | 1 / 1 / 1 |
| `syna_resume_work_queue start` | 1 |
| `synaptics_tcm_touch` | 1 |
| `syna_tcm_check_f35` | 1 |
| `zeroflash_do_f35_firmware_download` | 1 |
| `zeroflash_do_romboot_firmware_download` | 1 |
| `zeroflash_sysfs_hdl_store` | 1 |
| `zeroflash_download_disp_config` | 1 |
| `Failed to register update_tpfw_notif client` | 1 |
| `Prepare F35 firmware download` | 1 |

Full output: `agents_out/_r3_61/evidence.txt`.

## 5. Modules and DTBs

- **10 `.ko`** (same set as R3-37/R3-53): `rdbg`, `mpq-adapter`, `mpq-dmx-hw-plugin`, `msm-geni-ir`, `mmc_test`,
  `wil6210`, `msm_11ad_proxy`, `lcd`, `efivarfs`, `br_netfilter` (sizes/sha256 in `evidence.txt`).
- **14 `.dtb`** (7 trinket + 7 unrelated platforms, as always). Trinket sha256 are **byte-identical** to R3-35/R3-37/R3-38:
  `trinket-dp-idp 06de467b…`, `trinket-external-codec-idp b06e6a81…`, `trinket-idp 5ff9b4ca…`, `trinket-qrd 427fc56b…`,
  `trinket-rumi b5eb3bd4…`, `trinket-usbc-external-codec-idp f65a02f9…`, `trinket-usbc-idp 3af8e930…`.
- No juniper DTS in the tree (unchanged); the candidate still pairs this Image.gz with the **stock juniper DTB/DTBO**.

## 6. Integrated patch

- `/root/r3_61/r3_61_integrated.patch`: 10,243 lines, 333,662 B, 20 files, **sha256
  `4069292364341f843871af106575cfe4a32f6d798c089f7cb4a8ed5713d2427c` — byte-identical (`cmp`) to
  `agents_out/_r3_53/r3_53_touch_driver_port.patch`** (generated with `git add -N` for the two new files + `git diff HEAD`).
- Validation: `git apply --reverse --check` on the built tree OK; `git apply --cached --check` against a pristine
  `HEAD` index (`GIT_INDEX_FILE` + `git read-tree HEAD`) OK — i.e. it applies cleanly to unmodified ginkgo-q-oss `82e7d595…`.
- **No tree fix was needed** (the build succeeded with the patch and the drafted juniper config alone), so the integrated
  patch carries only the R3-53 source changes. Copy in `agents_out/_r3_61/r3_61_integrated.patch`.

## 7. ABI / signing state of this candidate

- `CONFIG_MODULE_SIG_FORCE=n` with `CONFIG_MODULE_SIG=y` kept: stock vendor modules signed by Vsmart's key will **load**
  with the one-time `module verification failed: signature and/or required key missing - tainting kernel` notice and
  taint bit 13 (`'E'`) — per R3-33 §1.2/§4.1.
- `module_layout` CRC `0x28758ded` = stock **MATCH**; `agents_out/_r3_modabi/compare_symvers.py` on this build's
  `Module.symvers` (`symvers_gate.txt`): **match=10560, mismatch=870, only_in_stock=29, only_in_new=55;
  critical (938 imported by stock modules): match=905 mismatch=33 missing=0** — exactly the same 33 symbols as R3-33/k37
  (icnss/ipa/DMA clusters). R3-55 owns CRC repair; nothing regressed here (the touch patch adds only a few new exports).
- Touch is compiled in and matches `wt-touch,touchscreen`; firmware path `/vendor/firmware/` is in `fw_path[]`;
  the stock `/vendor/firmware/hdl_firmware.img` and `update_tpfw` panel-power-on trigger are wired as in R3-53.

## 8. Next step — assemble the boot image (R3-44 builder / FLASH_MANIFEST)

The R3-44 builder `agents_out/_r3_boottest/build_boot_k37test.py` (host Python 3.13 + `cryptography` 50.0.1) was
**dry-run-validated** with `agents_out/_r3_61/Image.gz` (output to a temp dir, then copied to `/root/r3_61/boottest_dryrun/`;
nothing was written to `_r3_boottest/`, nothing flashed): **builder rc=0, `ALL CHECKS PASSED`**.

Resulting expected artifacts (deterministic — RSA PKCS#1 v1.5 is deterministic, so a re-run gives the same hashes):

| file | bytes | sha256 |
|---|---:|---|
| `boot_r3_61.img` (builder writes it as `boot_k37test.img` in `--out-dir`) | **12,390,400** (0xbd1000 = 3025 × 4096) | `27912cbe18327bf4929909bd4d35a76478a9646d7d20a7bc7c2e55975013b887` |
| `vbmeta_r3_61.img` (builder writes it as `vbmeta_k37test.img`) | 65,536 (16 × 4096) | `df89432a2f54e55cfdb34c9be416b8209138bfe944cfefce4935925215ebbfea` |

- Header: only `kernel_size=11030661` (offset 8) and the mkbootimg id (`1e2464d7d750c22908200c82b8fc501bc06ed43e000000000000000000000000`)
  differ from `boot_new`; ramdisk (`dc033f74…`, 833,898 B wrapper), DTB blob (`1fd9acf5…`, 512,494 B), 322-B cmdline,
  addresses, page size, os_version stay stock/unchanged.
- HASH `"boot"`: image_size `12390400`, digest `93fa1b3ab1cc113190ce162479fcfa9fc4308af350895f094d1357ba872b7402`
  (salt `dc82a720…`), auth hash + testkey RSA-4096 signature recomputed by the builder (verified by it).
- New top vbmeta blob (4800 B) sha256 `76c4d0527a2e3505c43fca83b722c8613445a5c1845cf44bd17933b903e3b31c`.
- **Expected `ro.boot.vbmeta.digest` = `33a0329aef2621463cfb027eb166ebf439867412fbfaa44dc698480b8a561344`**
  (`ro.boot.vbmeta.size` = 9024). Formula verified to reproduce R3-44's k37test `e8d935de…`, live `2c1202ae…`, stock `bc7e0237…`:
  `sha256(top_blob_4800 || recovery_vbmeta_blob_2112 || vbmeta_system_blob_2112)`, with recovery blob `ebf87129…`
  (current TWRP `bb96ba68…`, footer at offset 36,106,240) and vbmeta_system blob `9789ef9a…`.

Exact commands (Git Bash, from workspace root):

```bash
cd /c/Users/Ignat/Downloads/Experiment/vsmart
PY="/c/Program Files/Python313/python.exe"
mkdir -p agents_out/_r3_61/boottest_out
"$PY" -I -X utf8 agents_out/_r3_boottest/build_boot_k37test.py \
  --boot-new    agents_out/_keycheck/newavb/boot_new.img \
  --boot-stock  agents_out/_keycheck/boot_stock.img \
  --kernel      agents_out/_r3_61/Image.gz \
  --vbmeta-stock refs/backup/vbmeta.img \
  --vbmeta-new  agents_out/_keycheck/newavb/vbmeta_new.img \
  --key         root/avb_unlock/testkey_rsa4096.pem \
  --out-dir     agents_out/_r3_61/boottest_out
# builder writes boot_k37test.img / vbmeta_k37test.img -> rename to r3_61 names and verify:
mv agents_out/_r3_61/boottest_out/boot_k37test.img   agents_out/_r3_61/boottest_out/boot_r3_61.img
mv agents_out/_r3_61/boottest_out/vbmeta_k37test.img agents_out/_r3_61/boottest_out/vbmeta_r3_61.img
sha256sum agents_out/_r3_61/boottest_out/boot_r3_61.img agents_out/_r3_61/boottest_out/vbmeta_r3_61.img
# expect 27912cbe18327bf4929909bd4d35a76478a9646d7d20a7bc7c2e55975013b887  (12390400 B)
#        df89432a2f54e55cfdb34c9be416b8209138bfe944cfefce4935925215ebbfea  (65536 B)
```

Then produce a new flash manifest by copying `agents_out/_r3_boottest/FLASH_MANIFEST.txt` and substituting for the
`boot_k37test.img` / `vbmeta_k37test.img` pair:

| manifest field | old (k37test) | new (r3_61 candidate) |
|---|---|---|
| boot file / blocks / sha256 | `boot_k37test.img`, 12378112, `bab3318f…` | `boot_r3_61.img`, **12390400** (3025), **`27912cbe…`** |
| vbmeta file / blocks / sha256 | `vbmeta_k37test.img`, 65536, `a33ab031…` | `vbmeta_r3_61.img`, 65536 (16), **`df89432a…`** |
| kernel_size / kernel sha256 | 11020897, `a06c4fff…` | **11030661**, **`91c14d20…`** |
| expected `ro.boot.vbmeta.digest` | `e8d935de…` | **`33a0329aef2621463cfb027eb166ebf439867412fbfaa44dc698480b8a561344`** |

Everything else in `FLASH_MANIFEST.txt` stays valid: push → `sha256sum` on device → `dd` boot then vbmeta (`bs=4096`,
readback counts 3025 / 16) → zero first 4096 B of `misc` → `reboot`; do not touch dtbo/recovery/vbmeta_system; rollback
pair unchanged (`boot_new.img` `8c596295…` 12,750,848 B, `vbmeta_new.img` `d4f0e03a…`; on-device expect `2c1202ae…`).
After boot: `uname -r` → `4.14.117-perf+`; dmesg should show the synaptics F35/`hdl_firmware.img` flow and
`synaptics_tcm_touch` input device (R3-53 §7); with MODULE_SIG_FORCE=n stock modules load tainted `'E'`; expect Wi-Fi/audio
still dead until the 33 CRCs are fixed (R3-55). Flashing is an operator action — it was **not** performed here.

## 9. Files

- `agents_out/_r3_61/r3_61_integrated.patch` — 20-file touch-port patch (== R3-53 patch, sha256 `40692923…`).
- `agents_out/_r3_61/Image.gz` — 11,030,661 B, sha256 `91c14d20…` (copied because < 12 MB).
- `agents_out/_r3_61/juniper_defconfig_modsigoff` — draft with `# CONFIG_MODULE_SIG_FORCE is not set` (sha256 `7fc973a1…`);
  `juniper_defconfig.orig.txt` (draft, `de316be0…`); `config_delta_vs_juniper_defconfig.diff`; `resolved.config` (`0042b665…`).
- `agents_out/_r3_61/evidence.txt`, `build.log`, `olddefconfig.log`, `symvers_gate.txt`, `sha256sums.txt`,
  `build.sh`, `env_clang12_android.sh`, `Module.symvers`, `boot_dryrun.log`, `boot_dryrun_expected.txt`.
- WSL: `/root/r3_61/{src (patched tree, git status 20 files), Image.gz, r3_61_integrated.patch, juniper_defconfig(.orig),
  build.sh, env_clang12_android.sh, logs/{build.log,build.rc,build.start,build.end,olddefconfig.log,evidence.txt,
  config_delta_vs_juniper_defconfig.diff,sha256sums.txt}, keep/{System.map,Module.symvers,resolved.config,kernel.release},
  boottest_dryrun/{boot_r3_61.img,vbmeta_r3_61.img,build.log}}`. `/root/r3_61/out` deleted after evidence.

## 10. Reproduction (WSL Debian root)

```bash
# tree
cp -a /root/k35/src /root/r3_61/src            # @ 82e7d59525bd170160d671ea76c5f8721208d857
cd /root/r3_61/src && git apply /root/r3_61/r3_53_touch_driver_port.patch
# config (one line off vs the kernel_juniper draft)
cp /root/r3_61/juniper_defconfig /root/r3_61/out/.config
source /root/r3_61/env_clang12_android.sh && export LC_ALL=C LANG=C
make O=/root/r3_61/out ARCH=arm64 olddefconfig
make -j20 O=/root/r3_61/out ARCH=arm64 CC=clang CLANG_TRIPLE=aarch64-linux-gnu- \
     CROSS_COMPILE=aarch64-linux-android- HOSTCFLAGS="$HOSTCFLAGS" all    # rc=0, ~152 s
```
