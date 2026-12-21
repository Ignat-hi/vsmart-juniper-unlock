# R3-44 — Candidate test boot image: k37 (ginkgo-q-oss) kernel on stock juniper boot + testkey-resigned vbmeta

Date: 2026-12-21. **Host-only: nothing was flashed, no adb, phone untouched.** No tracked file was modified
(`root/avb_unlock/*` read only). Scratch/artifacts: `agents_out/_r3_boottest/` (12 MB) and WSL `/root/k44/`
(images, verify fixtures, logs).

## 0. Deliverables

| artifact | bytes | sha256 |
|---|---|---|
| `agents_out/_r3_boottest/boot_k37test.img` | 12,378,112 | `bab3318fda882ef2b5b6a24e62c82246c877c1e71a9f4d9fec1e229cb7388c79` |
| `agents_out/_r3_boottest/vbmeta_k37test.img` | 65,536 | `a33ab031e94ca6d2d5f8e054441ff2a189accd122f252f1c0848b2da68e24830` |

- WSL copies: `/root/k44/out/boot_k37test.img`, `/root/k44/out/vbmeta_k37test.img` (same sha256; `/root/k44/verify/boot.img` is a hardlink).
- Flash runbook: `agents_out/_r3_boottest/FLASH_MANIFEST.txt` (exact TWRP `adb push`/`sha256sum`/`dd`/readback/`misc` zero/`reboot`, rollback from `/data/local/tmp` or host, expected digest, do-not list).
- Builder: `agents_out/_r3_boottest/build_boot_k37test.py` (sha256 `da0ac1e0…`), mirrors `root/avb_unlock/build_boot_vbmeta.py`.
- Evidence logs in `agents_out/_r3_boottest/`: `build_run1.log`, `build_run2.log`, `avbtool_verify_boot_only.txt`,
  `avbtool_verify_vbmeta_k37test.txt`, `openssl_sig_verify.txt`, `parse_vbmeta_k37test.txt`, `parse_vbmeta_new.txt`,
  `sections_k37test.txt`, `digest_k37test.txt`.

## 1. What the pair is — exactly what changed vs the live boot_new/vbmeta_new pair

### boot_k37test.img (12,378,112 = 0xbce000; 3022 x 4096)
Header v2, 4096 page: `kernel_size=11020897`, `kernel_addr=0x8000`, `ramdisk_size=833898`, `ramdisk_addr=0x01000000`,
`second_size=0`, `tags_addr=0x100`, `page_size=4096`, `header_version=2`, `os_version=0x1400014c`,
`header_size=1660`, `dtb_size=512494`, `dtb_addr=0x1f00000`, `recovery_dtbo_size=0`; name zero; extra_cmdline empty;
cmdline = the 322-B stock juniper cmdline unchanged.
`id = 34906ac7027031c830eb2dcc2f01335645415f68000000000000000000000000` (AOSP android-10 mkbootimg id over new kernel/ramdisk/dtb).
Header diff vs `boot_new.img`: **only** bytes 8–10 (`kernel_size`) and 576–595 (`id`).

| section | offset | len | sha256 | identity |
|---|---|---|---|---|
| header | 0 | 4096 | — | stock header, patched kernel_size + id |
| kernel | 4096 | 11,020,897 | `a06c4fff4c199c3b245fab783aedb9a9af1b427a10e10c92df3a47e6fa4ddc86` | == `/root/k37/out/arch/arm64/boot/Image.gz` (R3-37 juniper-config ginkgo-q-oss, 4.14.117-perf+) |
| ramdisk | 11,026,432 | 833,898 | `dc033f746da346e0ce97dbea3862e32c73787aa1316bcf67e0fbc4f3371eac00` | == boot_new ramdisk (wrapper `/init` 40,896 B sha `ec7b4f0e…`, `/init.real` == stock `/init` 1,887,216 B sha `89df38be…`, other 8 entries identical) |
| dtb | 11,862,016 | 512,494 | `1fd9acf560d9fcee2ec79fdd9f7c747b92d473e8a9fe65afffe61cb3d3eeacc8` | == stock DTB field (9-FDT blob, idx 7 = trinket-qrd; unchanged) |

Image ends exactly at 12,378,112 (no zero pad, no AVB footer — same as boot_new).
Kernel decompressed: 30,843,392 B sha `758f3780…`; banner in Image: `Linux version 4.14.117-perf+ (root@DESKTOP-3S2KROU) (Android (7284624, based on r416183b) clang version 12.0.5`.
Ramdisk decompresses to 1,935,360 B cpio (`070701`), gzip -t OK.

### vbmeta_k37test.img (65,536; AVB0 1.0, alg 2 SHA256_RSA4096, auth 576, aux 3968, blob 4800, rollback 0, flags 0)
Derived from live `vbmeta_new.img`; only the HASH `boot` descriptor differs:

- `image_size` 12,750,848 → **12,378,112**
- `digest` `3db3046b…` → **`cce0aefebeff3ded11428e37375c3665cd2d053bab96fe5a4782a4356a5c8452`** = sha256(salt `dc82a720…` ‖ boot_k37test.img[0:12378112]) — recomputed directly, match True.
- auth hash `sha256(hdr‖aux)` = `de6541234f223f086e5cc323a2f6117e4190ef66aeb3c3e460a06e5c7d2890be`; RSA-4096 PKCS#1 v1.5 SHA-256 signature by `root/avb_unlock/testkey_rsa4096.pem`; pk blob 1,032 B sha `7728e30f…`.

Byte-identical to vbmeta_new: header, CHAIN recovery (ril 1, testkey pk), CHAIN vbmeta_system (ril 2, Vsmart RSA-2048 pk 520 B sha `22de3994…`), 6 PROPERTY, HASH dtbo (117,968 B, digest `791769bc…`), HASHTREE vendor (610,353,152 B, sha1 root `e9d13ac2…`), rollback_index 0, flags 0. Total diff = 575 bytes, all inside HASH boot image_size/digest + auth hash + signature. Descriptor block is 2,896 B and ends at the vendor HASHTREE (11 descriptors).

## 2. Verification evidence (all passed; logs in `_r3_boottest/`)

| # | check | tool / command | result |
|---|---|---|---|
| 1 | builder self-checks | `build_boot_k37test.py` | `ALL CHECKS PASSED` — wrapper sha, `/init.real` == stock `/init`, dtb equality, header diffs only kernel_size+id, mkbootimg_id recompute, vbmeta pk blob == testkey blob, self-verify of auth hash + RSA signature, structural diff vs vbmeta_new, rollback/flags equality |
| 2 | AVB verify HASH boot via avbtool | `avbtool_py3 verify_image --image verify/vbmeta_boot_avbtool.img --key testkey_rsa4096.pem` (2112-B vbmeta made by `avbtool add_hash_footer --do_not_append_vbmeta_image --output_vbmeta_image` from boot_k37test.img with salt `dc82a720…`, algorithm SHA256_RSA4096) | rc=0: `vbmeta: Successfully verified SHA256_RSA4096 vbmeta struct`, `boot: Successfully verified sha256 hash of boot.img for image of 12378112 bytes`; its HASH boot descriptor is identical to vbmeta_k37test's |
| 3 | AVB verify top-level vbmeta_k37test.img | `avbtool_py3 verify_image --image vbmeta_k37test.img --key testkey_rsa4096.pem --expected_chain_partition recovery:1:recovery_pk.bin --expected_chain_partition vbmeta_system:2:vbmeta_system_pk.bin` | PASS: vbmeta struct; CHAIN recovery; CHAIN vbmeta_system; `boot: Successfully verified sha256 hash of boot.img for image of 12378112 bytes`; `dtbo: Successfully verified sha256 hash of dtbo.img for image of 117968 bytes`. Then rc=1 `FileNotFoundError: 'vendor.img'` at the single HASHTREE vendor descriptor — vendor.img (610 MB) is not host-side; that descriptor is byte-identical to stock/live and covered by the signature |
| 4 | RSA signature independently | `openssl dgst -sha256 -verify testkey_pub.pem -signature sig.bin msg.bin` (msg = hdr‖aux 4,224 B, sig 512 B, pub from testkey PEM) | `Verified OK` |
| 5 | descriptor parse | `parse_vbmeta.py vbmeta_k37test.img` | `calc sha256(hdr‖aux) … MATCH`; pk blob len 1032 sha `7728e30f…`; 11 descriptors listed; diff vs parse of vbmeta_new shows only filename + auth-hash lines |
| 6 | HASH boot digest | python: sha256(salt ‖ boot_k37test.img) | `cce0aefe…` == descriptor digest (match True); plain sha256 `bab3318f…` |
| 7 | section identity | `sections_k37test.txt` (parsed from the WSL copy) | kernel == k37 Image.gz True; ramdisk sha == boot_new ramdisk; dtb sha == stock dtb; banner present; image_size calc == file len; end pad 0 |
| 8 | determinism | builder run 1 vs run 2 (two fresh output dirs) | both outputs byte-identical (same sha256 as above); runs logged `build_run1.log` / `build_run2.log` |
| 9 | independent builder cross-check | AOSP android-10 `mkbootimg` (`_keycheck/mkbootimg_android10.py`, `--os_version 10.0.0 --os_patch_level 2020-12-01 --pagesize 4096 --base 0x0 --kernel_offset 0x8000 --ramdisk_offset 0x01000000 --second_offset 0x00f00000 --tags_offset 0x100 --dtb_offset 0x01f00000 --header_version 2 --cmdline <stock 322 B>`) | output byte-identical to boot_k37test.img (id `0x34906ac7…`) |
| 10 | expected on-device chain digest | python over blobs (`digest_k37test.txt`) | candidate top blob `a575f536…` ‖ recovery_twrp blob `ebf87129…` (footer at 36,106,240, 2,112 B) ‖ vbmeta_system blob `9789ef9a…` → **`e8d935de4e228a003782712e228eee6987b4f7cf6f35e865b29e5f34aa594575`**. Calibration: same formula reproduces live `2c1202ae…` (with vbmeta_new), README live `ae9556ac…` (vbmeta_new + prev recovery ad055154), stock `9d4be4df…` |

So: **everything verifiable host-side passes**; the only unverified item is the unchanged HASHTREE vendor descriptor (needs the vendor partition image, absent host-side), and it is bit-identical to the live one and signed.

## 3. Expected boot behaviour and risk notes

1. **AVB / bootloader.** Top vbmeta is testkey-signed with rollback 0 / flags 0, HASH boot matches, CHAIN recovery untouched (TWRP `bb96ba68…`), CHAIN vbmeta_system untouched (stock). ABL should report green/locked and `ro.boot.vbmeta.size=9024`, `ro.boot.vbmeta.digest=e8d935de…`. Same mechanism as the already-proven boot_new/vbmeta_new pair.
2. **Kernel bring-up.** The 4.14.117-perf+ ginkgo-q-oss kernel is built from the juniper config with stock DTB (whole 9-FDT blob, idx 7) and stock cmdline/ramdisk wrapper. Display/mdss, UFS, USB should come up in-kernel; the kernel itself should show its banner on `ttyMSM0` / pstore.
3. **Stock vendor modules will NOT load (biggest risk).** k37 `.config`: `CONFIG_MODULE_SIG=y`, `CONFIG_MODULE_SIG_FORCE=y`, `CONFIG_MODULE_SIG_ALL=y`, `CONFIG_MODULE_SIG_HASH="sha512"`, `CONFIG_MODVERSIONS=y`, `CONFIG_MODULE_FORCE_LOAD` not set, `CONFIG_SYSTEM_TRUSTED_KEYRING=y`, `CONFIG_SYSTEM_TRUSTED_KEYS=""`. The build autogenerated `out/certs/signing_key.pem` + `signing_key.x509` (per-OUT random key) and that is the only key the kernel trusts; all 39 stock vendor modules have a Vsmart `sig_footer` → signature check fails with FORCE → module load is rejected regardless of CRCs.
   Independently, modversions CRCs also diverge: `module_layout` matches (`0x28758ded` both), 2,737 of 3,243 `__versions` CRC entries match k37 vs 2,765 against stock symvers (459 symbols absent from k37). Per-module: `qca_cld3_wlan.ko` 388/416 matched, 28 CRC mismatches, 0 absent; `audio_platform` 121/375 matched (1 mismatch incl. `dummy_dma_ops`, 253 absent); `audio_q6` 117/127 (5 mismatch, 5 absent); `audio_wcd9xxx` 73/80 (2 mismatch, 5 absent); `audio_wcd_cpe` 56/67; `audio_cpe_lsm` 52/53; `audio_machine_trinket` 60/76; `audio_native` 37/93; `audio_wcd9335` 112/161; `mpq-dmx-hw-plugin` 79/80; `msm_11ad_proxy` 79/84; `wil6210` 256/258; `mpq-adapter`, `rdbg` 100 %.
   Expected effect: **no Wi-Fi (`qca_cld3_wlan.ko`), no audio (`audio_*`), no AW882XX speaker amp, no 11ad**, even in the best case. Everything built into the image (display, touch stub, USB, storage, bt, etc.) is unaffected.
4. **Touch is very likely dead.** Juniper's DTBO overlay (`ov0.dts`, fragment 38) declares `wt_touch@0` with `compatible = "wt-touch,touchscreen"` (Novatek/Synaptics GPIO props). The ginkgo tree only carries Synaptics TCM (`synaptics_tcm_spi.c` matches only `"synaptics,tcm-spi"`); no driver in ginkgo matches `wt-touch,touchscreen` (the juniper WT driver is not in that repo), and k37 has `CONFIG_TOUCHSCREEN_SYNAPTICS_TCM=y/_SPI=y/_CORE=y`, `CONFIG_TOUCHSCREEN_SYNAPTICS_TCM_TOUCH` **not set** (ginkgo folds touch into core). DTBO is unchanged, so nothing binds the panel touch node.
5. **Other juniper-specific hardware not in ginkgo.** Overlay nodes such as `sec-nfc@27`, `fpsensor_fp`, `aw882xx_smartpa@34`, `abov@20` have no matching in-tree drivers; backlight config is `CONFIG_BACKLIGHT_KTD3136=y` (Xiaomi KTD3136) while the panel nodes are TD4330-truly / TD4320-tianma / NT36672A-huaxian — panel/backlight behaviour is unproven.
6. **Likely outcomes.** Best case: kernel + Android 10 userspace boot to UI with degraded peripherals (no touch, no Wi-Fi, no audio). Worst case: early init hangs/panic (black screen or boot loop) from a missing driver — AVB still green because boot/vbmeta match. If Android does not come up: TWRP via the hardware key combo (TWRP's CHAIN recovery is unaffected by boot/vbmeta HASH edits), then restore `boot_new.img` + `vbmeta_new.img` from `/data/local/tmp` (sha `8c596295…` / `d4f0e03a…`) and expect digest `2c1202ae…`. Never `fastboot continue`; never flash from bootloader fastboot.
7. **Not verified here:** on-device boot (by design, host-only), vendor HASHTREE descriptor (vendor.img not host-side), and the real Android userspace behaviour with missing modules.

## 4. Files (`agents_out/_r3_boottest/`, 12 MB total)

`boot_k37test.img`, `vbmeta_k37test.img` (the pair) · `FLASH_MANIFEST.txt` · `build_boot_k37test.py` ·
`build_run1.log`, `build_run2.log` · `avbtool_verify_boot_only.txt`, `avbtool_verify_vbmeta_k37test.txt`,
`openssl_sig_verify.txt` · `parse_vbmeta_k37test.txt`, `parse_vbmeta_new.txt` · `sections_k37test.txt` ·
`digest_k37test.txt`.
WSL `/root/k44/`: `out/{boot_k37test.img,vbmeta_k37test.img}`, `build_boot_k37test.py`, `tools/{avbtool_py3,parse_vbmeta.py,testkey_rsa4096.pem}`,
`logs/*`, `verify/*` (boot.img hardlink, dtbo.img, pk blobs, vbmeta_boot_avbtool.img, msg/sig/testkey_pub), `digest/*`.
Scratch `_run1/_run2/_work` and `Image_k37.gz` copies were removed after verification.
