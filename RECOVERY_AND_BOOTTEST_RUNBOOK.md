# RECOVERY AND BOOT-TEST RUNBOOK — Vsmart Joy 4 `juniper` (SM6125)

Host-only runbook. **The phone is currently STUCK in the failed-boot state** (no adb, no USB until the operator presses keys). Every command is bounded / has a poll deadline. Never `fastboot continue` (burns per-boot sw-fuse #1, kills keymaster 0x202/0x203 — `root/avb_unlock/README.md`); never flash from bootloader fastboot (locked, `flash.locked=1`).
Sources (facts verified against): `debug_state.md`, `agents_out/r3_44_boottest_image.md`, `agents_out/_r3_boottest/FLASH_MANIFEST.txt`, `r3_61_integrated_kernel_build.md` §8, `r3_79_combined_kernel_build.md`, `r3_23_kernel_flash_avb.md` §1.7/§3/§5.3, `root/avb_unlock/README.md` + `build_boot_vbmeta.py`, `root/tools/fastboot_live.py` / `fastboot_rawusb.py`, `r3_66_k37_boot_failure.md` + `r3_95_k37_boot_diagnosis.md` (both exist, both are `(pending)` stubs — no root-cause conclusion yet).

## 1. CURRENT STATE

- Last action (2026-12-21 ~10:25): `boot_k37test.img` (`bab3318f…`, 12,378,112 B = 3022×4096) + `vbmeta_k37test.img` (`a33ab031…`, 65,536 B) flashed from TWRP, readback matched, misc first 4096 B zeroed, `adb reboot` → 104 s adb poll + 60 s Windows PnP watch: **no adb device, no USB device at all** (no VID_18D1/05C6). Phone stuck (debug_state.md:37). Diagnosis R3-66/R3-95 is still pending — do not assume AVB or kernel was the cause.
- On-phone now: `boot` = k37test (`bab3318f…`), `vbmeta` = vbmeta_k37test (`a33ab031…`), `misc` first 4 KiB zero, **`recovery` = TWRP `ed3580d5…`** (CHAIN recovery is testkey-signed and untouched by boot/vbmeta edits → TWRP stays bootable); rollback assets on userdata `/data/local/tmp`: `boot_new.img` `8c596295…`, `vbmeta_new.img` `d4f0e03a…` (+ `boot_stock.img` `0b8dd5aa…`, `vbmeta_stock.img` `8472f3ba…`).
- Expected Windows devices when alive: **fastboot** = `USB\VID_18D1&PID_D00D\1387A80D0013` bound to WinUSB (Zadig; logs `root/tools/winusb_probe.log`, `zadig_step*.log`); **TWRP** = adb serial `1387a80d0013` (`adb devices -l` → `recovery product:twrp_juniper model:Joy_4 device:juniper`); Android = adb serial `BKG00129482`.
- Key combos: **Vol Down + Power → fastboot** (debug_state.md:37; FLASH_MANIFEST:122); **all three buttons + cable → EDL** (FLASH_MANIFEST:122-123); **Vol Up + Power → recovery attempt** (operator brief; not in the repo docs — if it does not reach TWRP, use fastboot + `reboot-recovery`, Step A1). Do NOT run `fastboot continue`, `flash:`, `flashing`, `erase`, `oem *` on the bootloader.

## 2. STEP A — get to TWRP

Host env (Git Bash): `cd /c/Users/Ignat/Downloads/Experiment/vsmart`; `MSYS_NO_PATHCONV=1`; `ADB="/c/Users/Ignat/Downloads/fffffffdf/platform-tools/adb.exe"`.
**A1. Fastboot enumerates (18d1:d00d, WinUSB).** Send raw-USB `reboot-recovery` (ABL command, table `root/abl_dec/agent_fastboot_reach_findings.md:39`: handler `0x3D590`, misc BCB write `sub_1B090`). Use **`fastboot_live.py`** — it wraps `fastboot_rawusb.py` and fixes VID/PID to `18d1:d00d` (`fastboot_rawusb.py` alone hard-codes `18d1:4ee7` = Android adb PID and will not open the fastboot device):

```bash
root/tools/rawusb_venv/Scripts/python.exe -I -X utf8 root/tools/fastboot_live.py hostcheck
root/tools/rawusb_venv/Scripts/python.exe -I -X utf8 root/tools/fastboot_live.py list
root/tools/rawusb_venv/Scripts/python.exe -I -X utf8 root/tools/fastboot_live.py \
  --timeout-ms 5000 --log agents_out/fastboot_live/recovery_cmd.log cmd reboot-recovery
```

Expect `cmd reply -> b'OKAY' b''` (rc=0). If `hostcheck` says 18d1:d00d is not on WinUSB, bind it with Zadig 2.9 (admin) first. `FAIL`/unknown reply = the key combo did not land in fastboot — retry the combo. Then poll adb with a deadline (~90 s; TWRP historically up in 16–22 s):

```bash
for i in $(seq 1 45); do out=$("$ADB" devices | tr -d '\r'); echo "$out" | grep -q 1387a80d0013 && { echo "$out"; break; }; sleep 2; done
```

**A2. TWRP appears directly** (adb `1387a80d0013` within ~90 s of a key-press boot): skip to Step B. **A3. Neither within ~90 s:** retry Vol Down + Power / Vol Up + Power, repeat A1. EDL is last resort (not covered).

## 3. STEP B — rollback in TWRP (back to the known-good live state)

All from TWRP's root adb shell (`-s 1387a80d0013 shell` is uid 0, `u:r:su:s0`).
**B0. Preflight — check the rollback assets FIRST (hashes on device):**

```bash
"$ADB" -s 1387a80d0013 shell 'getprop ro.twrp.version; sha256sum /data/local/tmp/boot_new.img /data/local/tmp/vbmeta_new.img; ls -l /data/local/tmp/boot_new.img /data/local/tmp/vbmeta_new.img'
```

Expect `3.7.1_12-1`; `8c5962951651d35fc481d9c521f4337d9d23aded2bf2e1e90d7b706d5371358d /data/local/tmp/boot_new.img` (12,750,848 B) and `d4f0e03a6421c8af460e0379df4c0a71c65d9bcb8ec2532b3ef914f9d9d19731 /data/local/tmp/vbmeta_new.img` (65,536 B). (Optional baseline of current state: boot `bab3318f…` @ 3022 blocks, vbmeta `a33ab031…` @ 16.) If `/data/local/tmp` copies are missing or differ, push the host copies and re-hash on device:

```bash
"$ADB" -s 1387a80d0013 push agents_out/_keycheck/newavb/boot_new.img /tmp/boot_new.img
"$ADB" -s 1387a80d0013 push agents_out/_keycheck/newavb/vbmeta_new.img /tmp/vbmeta_new.img
"$ADB" -s 1387a80d0013 shell 'sha256sum /tmp/boot_new.img /tmp/vbmeta_new.img'
```

**B1. Write boot, then vbmeta (data first, vbmeta last), sync, read back and hash** (use `if=/tmp/...` instead of `/data/local/tmp/...` only if you had to push):

```bash
"$ADB" -s 1387a80d0013 shell 'dd if=/data/local/tmp/boot_new.img of=/dev/block/by-name/boot bs=4096; sync; \
  dd if=/data/local/tmp/vbmeta_new.img of=/dev/block/by-name/vbmeta bs=4096; sync; \
  echo BOOT:;   dd if=/dev/block/by-name/boot   bs=4096 count=3113 2>/dev/null | sha256sum; \
  echo VBMETA:; dd if=/dev/block/by-name/vbmeta bs=4096 count=16   2>/dev/null | sha256sum'
```

Expect `BOOT: 8c5962951651d35fc481d9c521f4337d9d23aded2bf2e1e90d7b706d5371358d`, `VBMETA: d4f0e03a6421c8af460e0379df4c0a71c65d9bcb8ec2532b3ef914f9d9d19731` (12,750,848 = 3113×4096; 65,536 = 16×4096).
**B2. MANDATORY — zero the BCB (first 4096 B of misc) before leaving TWRP, then verify** (TWRP writes a BCB that would send a cold boot back to recovery — debug_state.md:54):

```bash
"$ADB" -s 1387a80d0013 shell 'dd if=/dev/zero of=/dev/block/by-name/misc bs=4096 count=1; sync; \
  od -An -tx1 -N16 /dev/block/by-name/misc; sha256sum /dev/block/by-name/misc'
```

Expect first 16 bytes all `00`; whole-misc sha256 `30e14955ebf1352266dc2ff8067e68104607e750abb9d3b36582b8af909fcb58`.
**B3. Reboot:** `"$ADB" -s 1387a80d0013 reboot`. Expect Android in ~37 s (new `boot_id`).
**B4. Verify Android + AVB after boot** (adb serial switches to `BKG00129482`):

```bash
"$ADB" -s BKG00129482 shell 'getprop ro.boot.verifiedbootstate; getprop ro.boot.flash.locked; getprop ro.boot.vbmeta.device_state; getprop ro.boot.vbmeta.size; getprop ro.boot.vbmeta.digest; getprop ro.boot.veritymode; getprop ro.boot.dtb_idx; getprop ro.boot.dtbo_idx; cat /proc/version'
```

Expect `green` / `1` / `locked` / `9024` / digest below / `enforcing` / `7` / `0` / `Linux version 4.14.117-perf+`.
**Digest depends on the recovery vbmeta blob**: `ro.boot.vbmeta.digest = sha256(top_blob_4800 ‖ recovery_vbmeta_blob_2112 ‖ vbmeta_system_blob_2112)`, recovery blob at offset 36,106,240 of the current TWRP image. Old values (`ae9556ac…`, `2c1202ae…`, `e8d935de…`, `33a0329a…`) were computed with older TWRP footers (blob `ebf87129…` = bb96ba68/ad055154) and **must not be expected**. Current TWRP `ed3580d5…` has recovery blob sha256 `387292e4adac108cd25176821c3e1426f301b174f94836919b1aad8d17bb46d7`, so for the rollback pair (vbmeta_new top blob `0ae048a6…` + stock vbmeta_system blob `9789ef9a…`): **expected digest = `31487b68ca6843ef9a295ae21ac17527f88ab6ddf3bba1d26e2290c95c452580`** (formula re-calibrated here: stock → `9d4be4df…`, bb96ba68 → `2c1202ae…`). Primary pass/fail remains the partition sha256 readback (`boot` `8c596295…` / `vbmeta` `d4f0e03a…` / `misc` `30e14955…`) + `green` + size 9024.
Wrapper proof (temp-root v4 is RAM-only, re-run `/data/local/tmp/juniper_root_v4` before `su`): `"$ADB" -s BKG00129482 shell '/data/local/tmp/juniper_root_v4 su -c "dmesg | grep juniper_boot"'` → line `juniper_boot: BLKROSET recovery=1 ok`; on the next TWRP visit re-check `recovery` sha256 is still `ed3580d5…` (`dd if=/dev/block/by-name/recovery bs=4096 count=24576 2>/dev/null | sha256sum`). Red screen / "device is corrupt" = AVB problem; black screen = kernel problem — either way back to Step A → restore again (or the stock pair `boot_stock.img` `0b8dd5aa…` + `vbmeta_stock.img` `8472f3ba…`, `root/avb_unlock/README.md` Rollback).

## 4. STEP C — build the next test pair (kernel R3-79, `Image.gz` `aaaa56b1…`)

Pick `agents_out/_r3_79/Image.gz` — 11,032,578 B, sha256 `aaaa56b165e054d65d54542ae1bdcde328bc8975d628f6f64927018222a08cb4` (combined touch R3-53 + NFC R3-71, `MODULE_SIG_FORCE` off, kernelrelease `4.14.117-perf+`, `module_layout` `0x28758ded` match; R3-79 report).
Builder = `agents_out/_r3_boottest/build_boot_k37test.py` (Python 3.13 + `cryptography`); it always writes files named `boot_k37test.img` / `vbmeta_k37test.img` into `--out-dir` — use a **fresh** out-dir so the old k37 artifacts are not overwritten:

```bash
cd /c/Users/Ignat/Downloads/Experiment/vsmart
PY="/c/Program Files/Python313/python.exe"
OUT=agents_out/_r3_boottest/out_r3_79
"$PY" -I -X utf8 agents_out/_r3_boottest/build_boot_k37test.py \
  --boot-new    agents_out/_keycheck/newavb/boot_new.img \
  --boot-stock  agents_out/_keycheck/boot_stock.img \
  --kernel      agents_out/_r3_79/Image.gz \
  --vbmeta-stock refs/backup/vbmeta.img \
  --vbmeta-new  agents_out/_keycheck/newavb/vbmeta_new.img \
  --key         root/avb_unlock/testkey_rsa4096.pem \
  --out-dir     "$OUT"
mv "$OUT/boot_k37test.img" "$OUT/boot_r3_79.img"; mv "$OUT/vbmeta_k37test.img" "$OUT/vbmeta_r3_79.img"
sha256sum "$OUT/boot_r3_79.img" "$OUT/vbmeta_r3_79.img"
```

Expect `ALL CHECKS PASSED`; from the builder's layout arithmetic `image_size=12390400` (0xbd1000 = 3025×4096: kernel at 4096 → 11,038,720; ramdisk 833,898 → 11,874,304; dtb 512,494 → 12,390,400) and vbmeta 65,536 (16 blocks). **The two sha256 values are whatever the builder prints (`wrote … sha256=…`) — compute per build, never hard-code.** R3-61 §8's `27912cbe…` / `df89432a…` (and its expected digest `33a0329a…`) belong to R3-61 `Image.gz` `91c14d20…` and **do not apply to R3-79** (kernel bytes differ; the digest also shifts with the current TWRP blob `387292e4…` — older docs used `ebf87129…`).
Builder self-checks that must pass: `/init` == wrapper (`ec7b4f0e…`), `/init.real` == stock `/init`, DTB == stock (`1fd9acf5…`), boot header diff vs `boot_new` only bytes 8–11 (`kernel_size`) + 576–607 (mkbootimg id), boot round-trip, vbmeta header identical to stock, aux diff only HASH `boot` size(8)+digest(32), auth hash `sha256(hdr‖aux)` + RSA-4096 SHA-256 signature with testkey, descriptor readback, structural diff vs `vbmeta_new.img` confined to HASH boot size/digest + auth hash + signature, rollback_index/flags equal.
Verify descriptors independently after the build (host `parse_vbmeta.py` runs with host Python; output of the known-good reference is `agents_out/_r3_boottest/parse_vbmeta_new.txt`):

```bash
"$PY" -I -X utf8 agents_out/_keycheck/parse_vbmeta.py "$OUT/vbmeta_r3_79.img"
```

**Structural checklist (must equal `vbmeta_new.img`: 11 descriptors, desc block 2896 B, 4800-B blob):** magic `AVB0`, ver 1.0, alg 2 (SHA256_RSA4096), auth 576, aux 3968, hash 32, sig 512, pk 1032 sha256 `7728e30f…`, rollback 0, flags 0, stored hash == `sha256(hdr‖aux)` MATCH; descriptors in order — CHAIN `recovery` (ril 1, pk_len 1032, pk = `7728e30f…`), CHAIN `vbmeta_system` (ril 2, pk_len 520, pk sha `22de3994…`), 6 PROPERTY, **HASH `boot`** (`image_size` == new boot file length, alg `sha256`, salt `dc82a720…`, digest == `sha256(salt ‖ boot[0:image_size])`), HASH `dtbo` (117,968 / salt `cf0a49bb…` / digest `791769bc…`), HASHTREE `vendor` (unchanged, sha1 root `e9d13ac2…`). vs `vbmeta_new.img` only the HASH boot `image_size`/`digest` + auth hash + signature may differ (k37test differed in 575 bytes).
**k37 failure note:** `r3_66_k37_boot_failure.md` and `r3_95_k37_boot_diagnosis.md` are `(pending)` stubs — no root cause established; the k37 top vbmeta was structurally valid and testkey-signed (builder + avbtool + openssl all passed), so do not assume AVB was the fault. Descriptor verification here is mandatory before flashing **any** new pair.

## 5. STEP D — flash and test

`root/tools/boottest_flash.py` does **NOT** exist (checked: no such file in `root/tools/` or `agents_out/`; R3-84 left no report or tool on disk). Use the manual TWRP steps below, substituting the new pair for `boot_k37test.img`/`vbmeta_k37test.img`; counts: boot `B = bytes/4096` (here 3025), vbmeta always 16. `FLASH_MANIFEST.txt` §"FLASH FROM TWRP" is the template (`S=1387a80d0013`).

```bash
ADB="/c/Users/Ignat/Downloads/fffffffdf/platform-tools/adb.exe"; S=1387a80d0013
"$ADB" -s $S shell 'dd if=/dev/block/by-name/boot bs=4096 count=3113 2>/dev/null | sha256sum; dd if=/dev/block/by-name/vbmeta bs=4096 count=16 2>/dev/null | sha256sum'
# preflight on top of a healthy rollback state: expect 8c596295… and d4f0e03a… (else do Step B first)
"$ADB" -s $S push agents_out/_r3_boottest/out_r3_79/boot_r3_79.img   /tmp/boot_r3_79.img
"$ADB" -s $S push agents_out/_r3_boottest/out_r3_79/vbmeta_r3_79.img /tmp/vbmeta_r3_79.img
"$ADB" -s $S shell 'sha256sum /tmp/boot_r3_79.img /tmp/vbmeta_r3_79.img'      # must equal host sha256sum
"$ADB" -s $S shell 'dd if=/tmp/boot_r3_79.img of=/dev/block/by-name/boot bs=4096; sync; \
  dd if=/tmp/vbmeta_r3_79.img of=/dev/block/by-name/vbmeta bs=4096; sync; \
  echo BOOT:;   dd if=/dev/block/by-name/boot   bs=4096 count=3025 2>/dev/null | sha256sum; \
  echo VBMETA:; dd if=/dev/block/by-name/vbmeta bs=4096 count=16   2>/dev/null | sha256sum'
"$ADB" -s $S shell 'dd if=/dev/zero of=/dev/block/by-name/misc bs=4096 count=1; sync; od -An -tx1 -N16 /dev/block/by-name/misc; sha256sum /dev/block/by-name/misc'
"$ADB" -s $S reboot
```

Before rebooting, compute host-side the expected digest for this pair: sha256(vbmeta blob 4800 B ‖ recovery blob at offset 36,106,240 of the current TWRP `ed3580d5…` = `387292e4…` ‖ `refs/backup/vbmeta_system.img`[:2112] = `9789ef9a…`); and sha256(salt `dc82a720…` ‖ `boot_r3_79.img`) must equal the HASH boot digest printed by the builder.
**Poll (bounded 180 s; k37 test used 104 s adb + 60 s PnP watch):** after `adb reboot`, every 2–3 s check `adb devices` for `BKG00129482` and Windows PnP for `VID_18D1`/`VID_05C6`; stop at deadline.
**Success criteria (all of):** adb device appears; `ro.boot.verifiedbootstate` = `green`; `ro.boot.flash.locked` = `1`; `ro.boot.vbmeta.size` = `9024`; `ro.boot.vbmeta.digest` = the value computed above (not an old constant); `ro.boot.veritymode` = `enforcing`; `uname -r` = `4.14.117-perf+`; `/proc/version` shows clang 12.0.5. Wrapper proof on any booting kernel: `dmesg | grep juniper_boot` → `juniper_boot: BLKROSET recovery=1 ok` (temp-root v4 must be re-run before `su`). On the R3-79 custom kernel additionally expect the R3-53 touch flow (`syna_tcm_*` / `hdl_firmware.img`) and `sec_nfc*`; stock vendor modules load tainted `'E'` (`MODULE_SIG_FORCE=n`) except the 33 known CRC mismatches (R3-55) — Wi-Fi/audio may still be dead.
**On failure (no adb within 180 s, red screen / corrupt, or boot loop):** go to **Step A** (fastboot → `cmd reboot-recovery`, or key combos) → **Step B** rollback → re-verify B4 → fix kernel and rebuild via Step C. Boot loop into recovery = misc BCB not zeroed → B2/B3. Never flash from fastboot (locked).

## 6. APPENDIX — hashes (re-hashed on host disk 2026-12-21 unless noted)

| artifact | bytes | sha256 | source / where verified |
|---|---:|---|---|
| `boot_new.img` | 12,750,848 | `8c5962951651d35fc481d9c521f4337d9d23aded2bf2e1e90d7b706d5371358d` | `agents_out/_keycheck/newavb/boot_new.img` (verified); debug_state:50; README Rollback |
| `vbmeta_new.img` | 65,536 | `d4f0e03a6421c8af460e0379df4c0a71c65d9bcb8ec2532b3ef914f9d9d19731` | `agents_out/_keycheck/newavb/vbmeta_new.img` (verified); debug_state:50 |
| `boot_stock.img` | 67,108,864 (image 12,726,272) | `0b8dd5aae0ae76c7ac8736cec0c6b6ad654b5cfec76b7f49887f1fc116c61ea6` | `agents_out/_keycheck/boot_stock.img` (verified); README Rollback |
| `vbmeta_stock.img` (= `refs/backup/vbmeta.img`) | 65,536 | `8472f3bad05f95ae0385fa1b4654eee67fd403fbaa50bbd5ceb1d2db110e3a01` | `refs/backup/vbmeta.img` (verified); README |
| `recovery_stock.img` | 100,663,296 | `d6c7fba911e9ddd1d710c551c937104669acffad15a1e2fc3b395d29861444ad` | `agents_out/_keycheck/recovery_stock.img` (verified); README Rollback |
| `recovery_twrp.img` **CURRENT** (TWRP 3.7.1_12-1 + MTP fix) | 100,663,296 | `ed3580d5e4b5779f0e0fe4b0e13457950f5a63fead98b587e5eff873eab4ef07` | `C:\Users\Ignat\wsl_reloc\twrp_mtpfix2_signed.img` (verified); debug_state:36; rec blob @36,106,240 = `387292e4…` |
| TWRP unsigned final (48/48 PASS) | 36,106,240 | `087fd438d23e6ec46a9c445fada57c8489e3fce82c9f3e81ea582858e02227c7` | debug_state:36 (WSL build output; not host-checked) |
| `recovery_twrp.img` previous (bb96ba68) | 100,663,296 | `bb96ba684063dfba017096c69c793fb336116cc16615cdde966b1df825ff40d7` | `agents_out/_keycheck/recovery_twrp.img` (verified); rec blob `ebf87129…` |
| `recovery_twrp.img` first (ad055154) | 100,663,296 | `ad055154b563c33419e4dce987b857106201802b3cf0e7ba3a00b83569807c4d` | `agents_out/_keycheck/recovery_twrp_prev_ad055154.img` (verified); README history |
| `boot_k37test.img` (stuck state) | 12,378,112 | `bab3318fda882ef2b5b6a24e62c82246c877c1e71a9f4d9fec1e229cb7388c79` | `agents_out/_r3_boottest/boot_k37test.img` (verified); FLASH_MANIFEST |
| `vbmeta_k37test.img` (stuck state) | 65,536 | `a33ab031e94ca6d2d5f8e054441ff2a189accd122f252f1c0848b2da68e24830` | `agents_out/_r3_boottest/vbmeta_k37test.img` (verified); FLASH_MANIFEST |
| `Image.gz` R3-61 (91c14d20) | 11,030,661 | `91c14d20ddb2ccd1869de9dc6e899b71c3d27b8a0da69a223c9267cea5d17650` | `agents_out/_r3_61/Image.gz` (verified); r3_61 §8 |
| `Image.gz` R3-79 (aaaa56b1) — **next test** | 11,032,578 | `aaaa56b165e054d65d54542ae1bdcde328bc8975d628f6f64927018222a08cb4` | `agents_out/_r3_79/Image.gz` (verified); r3_79 |
| R3-61 dry-run pair `boot_r3_61` / `vbmeta_r3_61` | 12,390,400 / 65,536 | `27912cbe…` / `df89432a…` | r3_61 §8 (R3-61 kernel only — **not** for R3-79) |
| `vbmeta_system.img` stock | 65,536 | `9a66263fb8526044aeb30e58e236fc6402afda44377d8bc298d72faa575603fd`; blob 2112 B `9789ef9a15463beb822ebffc14ee40c66a8a9520f259f8c51d3fca55ef5db1eb` | `refs/backup/vbmeta_system.img` (verified); r3_23 §1.3 |
| `misc` (first 4 KiB zeroed) | 1,048,576 | `30e14955ebf1352266dc2ff8067e68104607e750abb9d3b36582b8af909fcb58` | README Rollback; FLASH_MANIFEST step 3 |
| testkey pk blob / wrapper `/init` | 1,032 / 40,896 | `7728e30f…` / `ec7b4f0ee408ccbc4b48dd3a408fd184aea4fa60ffff683d27646d95dbb47999` | r3_23 §1; README Build |
| boot_new / k37test / stock top blobs (4800 B) | 4,800 | `0ae048a6…` / `a575f536…` / `eee25c9d…` | `_r3_boottest/parse_vbmeta_*.txt`; computed from the images |

Digest reference (formula `sha256(top_4800 ‖ rec_blob_2112 ‖ vsys_blob_2112)`, recalibrated here): stock → `9d4be4df…`; vbmeta_new + TWRP bb96ba68 → `2c1202ae…`; vbmeta_new + TWRP **ed3580d5 (current)** → `31487b68…`; k37test + TWRP ed3580d5 → `c73dea58…`; R3-79 pair + ed3580d5 → compute (Step D). R3-61 §8's `33a0329a…` used bb96ba68.
Also checked: `agents_out/r3_67_twrp_build_script_hardening.md` (TWRP build script only, not used here).
