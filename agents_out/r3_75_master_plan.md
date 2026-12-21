# R3-75 (R3-105) — Master plan: Vsmart Joy 4 `juniper` (SM6125) crDroid 16 / Android 16 bring-up

Status: SKELETON (being filled incrementally). Date 2026-12-21. Synthesised from completed round-3
reports in `agents_out/` + `debug_state.md` + `README.md` + `RECOVERY_AND_BOOTTEST_RUNBOOK.md`.
Host-only; no phone, no commit.

## 1. Decisions locked

State at 2026-12-21 ~15:40. "Done" = artifact built and verified offline. Nothing has booted Android 16 yet; the phone is stuck in the failed k37-test boot (see §3 step 0).

**1.1 Kernel base and toolchain** (r3_02, r3_19, r3_22, r3_35, r3_37, r3_38)
- Base: `MiCode/Xiaomi_Kernel_OpenSource` branch `ginkgo-q-oss`, commit `82e7d59525bd170160d671ea76c5f8721208d857` (2021-02-01, Linux 4.14.117-perf+, CAF LA.UM.8.11.r1-02400-NICOBAR.0, SM6125/trinket).
- Toolchain: clang-r416183b (12.0.5) + aarch64-linux-android-4.9 binutils, HOSTCFLAGS `-fcommon`; env/build cmd in r3_38/r3_103.
- Track A (active): stock 4.14.117 vendor `.ko` (39 modules in `/vendor/lib/modules`) load against the custom kernel with `CONFIG_MODULE_SIG_FORCE=n`. Track B (fallback, not started): LineageOS 4.14.357-openela in-tree audio/WLAN (r3_81, r3_88) only if Track A ABI fails.

**1.2 Kernel patch stack and images** (r3_53, r3_55, r3_61, r3_71, r3_79, r3_103, r3_106)
- Touch: R3-53 synaptics_tcm newer TCM release port + `update_tpfw_notifier` (20 files). NFC: R3-71 sec_nfc port from Moto SM6225 (4 files).
- ABI/CRC repair: R3-55 CAF 03800 headers (`dma-mapping-fast.h`, `io-pgtable-fast.h`, `msm_ipa.h` + 6 files) → 33 critical CRC mismatches fixed → 938/938 critical symbols match. `MODULE_SIG_FORCE` off: R3-61.
- **Latest good image = R3-103 combined v2** (`r3_103_combined_v2_kernel.md`, artifacts `agents_out/_r3_103/`): R3-79 (24 files) + R3-55 (9 files) = 33 files; build rc=0 (184 s); `Image.gz` 11,035,191 B sha256 `94e9d8dfaed9b9f8d6729048a55bae77c44c25ced33db33d8e068e6ee21f69da`; `Module.symvers` sha256 `28a32f75…`; critical 938/938 match, 0 mismatch; `resolved.config` byte-identical to R3-79; 14/14 dtbs identical; `module_layout` MATCH.
- R3-106 audit on R3-103 symvers: all 39 stock `.ko` pass offline load checks (vermagic 39/39, `module_layout 0x28758ded` 39/39, 3243/3243 `__versions` resolved, 0 mismatch, 0 missing). On R3-79/R3-61 (no R3-55 patch) 9/39 modules fail with 47 CRC mismatches → **R3-79 `aaaa56b1…` is superseded; do not ship**.
- Extras built on the same base, not yet folded into R3-103: R3-45 ChipOne fps driver (`fpsensor_*`; Image.gz 11,022,850 B; build verified), R3-93 vsm_oeminfo stub (`b09366d3…`, 11,036,469 B, ABI 905/33/0), R3-100 BakaSU KernelSU v1.0.0 (`979e7bca…`, 11,097,179 B, 269 `ksu_*`), R3-86 aw882xx + Wingtech hw-info (IN PROGRESS).
- Caveat: in-tree `juniper_defconfig` still has `MODULE_SIG_FORCE=y` (r3_37); use the R3-79/R3-103 `modsigoff` config/tree (r3_61).

**1.3 TWRP** (r3_30, r3_32, r3_36, r3_64, r3_67, runbook)
- TWRP 3.7.1_12-1, device tree `device_tree_juniper/` (54/54 verifier PASS); signed image sha256 `ed3580d5e4b5779f0e0fe4b0e13457950f5a63fead98b587e5eff873eab4ef07` (copy `C:\Users\Ignat\wsl_reloc\twrp_mtpfix2_signed.img`); carries MTP fix (`mFd.reset()` before `open`, r3_36), splash-hang fix (libion + libion.recovery + 2 VINTF manifests; ledger 03:39–04:13), relink-guard in `wsl_twrp_build_debian.sh` (r3_67), `TW_USE_LEGACY_BATTERY_SERVICES`, `twrp.flags` altdevice.
- FBE decrypt works on cold boot (r3_64). CLI: one command at a time (race, r3_30/r3_32). Unsigned base 36,106,240 B sha256 `087fd438…`; re-sign via avbtool `add_hash_footer` (testkey, rollback_index 1).

**1.4 AVB and flashing** (r3_23, r3_44, r3_69, runbook)
- Stock top `vbmeta` is signed with the AOSP testkey; ABL `ValidateVbmetaPublicKey` trusts the testkey blob independent of lock state (r3_23, r3_69). No bootloader unlock needed.
- Any custom `boot` needs a fresh `vbmeta` with the HASH boot descriptor updated (dtbo/vendor descriptors unchanged), re-signed with the testkey: `agents_out/_r3_boottest/build_boot_k37test.py` (r3_44, runbook step C). Keep rollback index 0 for boot; TWRP `recovery` has its own footer (rollback_index 1) + CHAIN from top vbmeta.
- Do not flash B8 (A11) partitions: B8 ABL still trusts the testkey, RX overflow unfixed, rollback bump present (r3_69).

**1.5 Vendor blob base — OPEN** (r3_39, r3_65, r3_81, r3_97)
- Phone base of record = stock A5 (`V441E_RUS_U_A5_201208`, vendor `V441A_OPN_U_A5_201208`, VNDK 29, HIDL). B8 OTA = Android 11 `V441A_OPN_U_B8_210521` (SDK 30, kernel 4.14.190, system_ext, no csc, VNDK 30).
- R3-39: B8 vendor as the offline port base, A5 stays on the phone, do not flash B8. R3-65 D1–D8: prefer B8 vendor for media/DRM/camera/display (DRM 1.3 + Codec2 needed for target-level 7). R3-06/R3-50/R3-107 assume stock A5 vendor (VNDK 29, CIL Test A pass, prebuilt vendor sepolicy).
- Blocker: B8 vendor `.ko` vermagic is 4.14.190 → CRC-incompatible with the 4.14.117 kernel (r3_97 scratch `agents_out/_r3_97/b8_vs_kernels.txt`; almost every audio module has CRC-bad `module_layout`). B8 vendor would need a 4.14.190 kernel (stock B8 kernel under testkey vbmeta, or source — none exists). Owner: R3-97 (in flight). Default until then: A5 vendor.

**1.6 Sepolicy** (r3_06): stock A10 vendor CIL compiles on A16 secilc with `mapping/29.0` (Test A PASS); stock A10 product sepolicy FAILS on A16 → use crDroid A16 product/system_ext. Recommended `TARGET_USES_PREBUILT_VENDOR_SEPOLICY := true` while vendor is stock (Option B, adopted by R3-107). Option A = rebuild vendor policy from source (LOS legacy-um) if enforcement fails.

**1.7 CSC / ODM** (r3_50): drop the `csc` partition from fstab/board; keep the ODM directory inside `/vendor` (NFC files and `/odm/etc/vintf/manifest_nfc.xml` are load-bearing).

**1.8 Camera** (r3_80, r3_65): rank 1 = LineageOS 23.2 AIDL wrapper `camera.provider-service_32.lineage` + `camera.qcom` 32-bit shim + stock `camera.trinket.so` (crDroid 16 lacks the wrapper, it is in 17.0 → cherry-pick/vendor; shim already in `device_tree_crdroid16/`). Rank 2 = stock HIDL 2.4 provider (A16 still accepts HIDL 2.4–2.7). B8 camera only if the B8 base wins.

**1.9 Storage** (r3_77): crDroid 16 sync + build needs 300–400 GB free on C: (now ~42 GB; E: ~15–20 GB). Blocker before sync; do not grow the WSL VHDX on E:.

**1.10 Target definition** (r3_26, r3_88, r3_96, r3_107): manifest `crdroidandroid/android` branch `16.0` (head 682ead12, LineageOS 23.2, AOSP android-16.0.0_r4), product `crdroid_juniper` + `lineage_juniper` alias. Device tree `device_tree_crdroid16/` (R3-107, 89/89 PASS): single tree, `TARGET_ARCH_VARIANT := armv8-a`, `TARGET_CPU_VARIANT := cortex-a73`, CSC drop, Option-B sepolicy, `proprietary-files.txt` = R3-96 fixed list (3329 entries, sha256 `493eeea6…`), vendor `vendor/vsmart/juniper` generated by extract-files/setup-makefiles (r3_96: 3329/3329 sources verified, 0 errors, ≈702 MiB, 8 `MAKE_COPY_RULE_ONLY` fixes). Ref trees: LineageOS `lineage-23.2` `sm6125-common` + `ginkgo` (r3_88); no official crDroid 16 SM6125 trees (r3_28: greenfield device).

## 2. Workstream matrix

| Workstream | Status | Reports | Next action |
|---|---|---|---|
| Kernel base 4.14.117 ginkgo-q-oss + toolchain | done | r3_02, r3_22, r3_35, r3_37 | none |
| Touch (synaptics_tcm, wt-touch) | patch done, in R3-103 | r3_53, r3_08, r3_79 | boot-test on device |
| NFC (sec_nfc) | patch done, in R3-103 | r3_71, r3_17 | boot-test on device |
| Stock module ABI / CRC repair | 938/938 critical; 39/39 `.ko` load | r3_55, r3_33, r3_106 | confirm via dmesg after boot |
| MODULE_SIG_FORCE off | done | r3_61 | keep modsigoff config in tree |
| Combined kernel v2 | built (`94e9d8df…`) | r3_103 | package boot pair (runbook step C), flash |
| k37test boot failure | phone stuck; static diag only | r3_44, r3_66/r3_95 (stub), r3_92 | recover phone; retest with R3-103 image |
| pstore/ramoops postmortem | IN PROGRESS | r3_104 (skeleton) | fill when phone reachable |
| aw882xx + Wingtech hw-info | IN PROGRESS | r3_86 | finish port on R3-103 tree |
| vsm_oeminfo stub | built (`b09366d3…`) | r3_93 | fold into final Image |
| KernelSU BakaSU | built (`979e7bca…`) | r3_100, r3_21 | fold into final Image (optional) |
| ChipOne fingerprint driver | build verified | r3_45, r3_12 | fold into final Image; HIDL 2.1 service |
| Juniper DTS (kernel) | §0–3 done, §4–8 TODO | r3_63, r3_102 (in flight) | finish DTS vs stock trinket + DTBO semdiff |
| Device tree v2 | done, 89/89 PASS | r3_107 (supersedes r3_85, r3_57) | validate against real blobs, build |
| Vendor blob extraction | validated; makefile fix | r3_96, r3_05 | run extract-files.py on stock vendor.img |
| Sepolicy model | plan (Test A pass; product must be crDroid) | r3_06 | Option B now; check neverallow after first boot |
| CSC drop / ODM keep | decided, in R3-107 | r3_50 | none |
| Camera | plan | r3_80, r3_65 | cherry-pick AIDL wrapper; shim in tree |
| Media / DRM | plan | r3_15, r3_65 | depends on A5-vs-B8 (§4.1) |
| Audio modules/userspace | no techpack port needed | r3_106, r3_86 | test on device |
| Wi-Fi / BT (WCN3990) | analysis; MAC draft | r3_14, r3_70 (draft) | finish MAC plan; Wi-Fi must go AIDL |
| Telephony / RIL (HIDL 1.4 DSDS) | analysis done | r3_13 | integrate vendor RIL |
| VoLTE / IMS | IN PROGRESS | r3_89 | finish plan |
| Sensors / lights / vibrator | analysis done | r3_11 | HIDL 1.0 SSC; light/vibrator AIDL |
| GNSS / NFC userspace | analysis done | r3_17 | keep /odm manifest_nfc.xml |
| USB configfs gadget | analysis done | r3_18 | keep stock USB HAL 1.0 |
| Charging / thermal / health | IN PROGRESS | r3_90 | finish inventory |
| VNDK-29 on A16 | IN PROGRESS | r3_91 | top risk: VNDK-29 snapshot on /system |
| product/system_ext audit | IN PROGRESS | r3_98 | sync with R3-06 |
| Vendor init audit | IN PROGRESS | r3_101 | audit stock init rc vs A16 |
| crDroid 16 sync/build prep | done; blocked on disk | r3_26, r3_41, r3_77 | free 350–400 GB on C: then sync |
| Storage | audited; blocker | r3_77 | host cleanup |
| Ref trees | done (LOS 23.2 sm6125-common + ginkgo) | r3_88, r3_81 | single inline tree (R3-107) |
| GSI fallback path | IN PROGRESS | r3_87, r3_29 | optional |
| B8 OTA facts / ABL | done | r3_39, r3_69 | do not flash B8 |
| A5 vs B8 pairing | IN PROGRESS | r3_97 | resolve §4.1 |
| ABL crash oracle | static feasibility done | r3_92 | experiment once phone boots |
| TWRP 3.7.1_12-1 | done (`ed3580d5…`) | r3_30, r3_32, r3_36, r3_64, r3_67 | use for flash/backup |
| AVB testkey bypass | done | r3_23, r3_44, r3_69, runbook | reuse build_boot_k37test.py |
| Auto-reroot | prototype | r3_76, r3_82 | optional post-boot root |
| Community / SM6125 landscape | done | r3_28, r3_81 | none |
| Host build kit | done | r3_38 | env reference |

## 3. Critical path to first Android 16 boot

Gating items in order: **phone recovery → kernel USB up on juniper → device tree + blobs → disk → sync/build → flash → smoke test**. Steps 2 and 3 can run while the phone is being recovered.

**Step 0 — Recover the phone from the stuck failed-boot state.** (runbook `RECOVERY_AND_BOOTTEST_RUNBOOK.md`, r3_99; ledger ~10:20–10:26)
- Manual key combo: Vol Down + Power → fastboot, then `fastboot_live.py cmd reboot-recovery` (or `reboot`) per runbook Step A; if TWRP comes up, rollback Step B: dd `/data/local/tmp/boot_new.img` (`8c596295…`) + `vbmeta_new.img` (`d4f0e03a…`), zero misc first 4096 B, reboot → stock Android with temp root v4.
- Success check: `adb devices` shows `juniper` (TWRP or Android); TWRP must report the known signed hash `ed3580d5…`.

**Step 1 — Kernel USB up on juniper (gating for everything else on-device).**
1. Package a pair from the **R3-103** image: `agents_out/_r3_103/Image.gz` (`94e9d8df…`, 11,035,191 B) + `boot_new` ramdisk + stock 9-FDT DTB blob (cmdline/dtb/ramdisk identical to `boot_new` — see `agents_out/_r3_95/verify_avb.log`) with `agents_out/_r3_boottest/build_boot_k37test.py`; confirm HASH boot descriptor matches file length and testkey signature valid (same verifier output as `_r3_95/verify_avb.log`).
2. Flash from TWRP with dd bs=4096 to `boot` + `vbmeta` (readback sha match), zero misc first 4096 B, `adb reboot`; poll adb 104 s + PnP 60 s (runbook Step D). Record result in `debug_state.md` and close r3_95/r3_66.
3. If no USB: do not conclude the base is bad — the k37 test ran the R3-37 image with `MODULE_SIG_FORCE=y` and without the R3-53 touch driver (r3_44 §3–4). Then: (a) confirm R3-103 config has `# CONFIG_MODULE_SIG_FORCE is not set`; (b) pull pstore/ramoops (r3_104) or use the ABL BLLG crash oracle (r3_92: `oem get_bk_log` checksum gate); (c) only then fall back (stock kernel + R3-53 only, or Track B 4.14.357).
- The stock 4.14.117 vendor modules cannot load on R3-79/R3-61 without R3-55 → always test R3-103 (or later).

**Step 2 — Device tree + vendor blobs (offline, parallel with Step 1).**
- `device_tree_crdroid16/` exists (R3-107, 89/89); finish kernel DTS (r3_102/r3_63 §4–8) and DTB blob; default vendor = stock A5 `vendor.img` (R3-96 fixed list, 3329 blobs, extract-files.py + setup-makefiles.py with `--mount`). If R3-97 switches to B8 vendor, R3-107/R3-06 assumptions must be revisited and a 4.14.190 kernel path found first.

**Step 3 — Disk.** Free 300–400 GB on C: (r3_77); keep the crDroid tree and `out/` on C: only (E: ~15–20 GB, WSL VHDX there).

**Step 4 — Sync.** `repo init -u https://github.com/crdroidandroid/android -b 16.0` (head 682ead12) + local manifest for `device/vsmart/juniper`, `vendor/vsmart/juniper`, prebuilt kernel; JDK 21 in-tree (r3_26). Sync must not start before Step 3.

**Step 5 — Build.** `source build/envsetup.sh && breakfast crdroid_juniper && m bacon -j8` (r3_26). First loop = compile errors (expect sepolicy/product/system_ext and camera wrapper gaps per r3_06, r3_80, r3_98).

**Step 6 — Flash.** Backup boot/vbmeta/recovery and lock state first (r3_32, runbook). Flash super (system/product/system_ext/vendor[/odm]) from TWRP (dd, one command at a time) or fastbootd. Per r3_23: `vbmeta_system` is stock Vsmart RSA-2048, so for a ROM swap re-sign `vbmeta_system` with the testkey (rollback_index >= 1606780800, flags 0; `vbmeta_system_testkey.img` `23b1ade7…`) and swap the CHAIN `vbmeta_system` public key in top vbmeta to the testkey blob (`vbmeta_testkeychain.img` `167bfdca…`); do NOT use `--flags 3`. Verify all descriptors (HASH boot/dtbo, HASHTREE vendor, chains) before reboot.

**Step 7 — First boot + smoke test.** `juniper_smoketest.sh` (repo root, 1046 lines, read-only adb probes) + logcat/dmesg; check display, touch, USB/adb, audio, Wi-Fi/BT, RIL, sensors, camera, charging. Keep rollback assets on `/data/local/tmp` and in `C:\Users\Ignat\wsl_reloc\`.

## 4. Contradictions / open questions across reports

1. **A5 vs B8 vendor base.** r3_39 ("B8 vendor base for the port; A5 stays phone base; never flash B8") and r3_65 D1–D8 ("B8 vendor for media/DRM/camera/display; DRM 1.3 + Codec2 needed for target-level 7") vs r3_06/r3_50/r3_107 (all assume stock A5 vendor, VNDK 29). Hard fact: B8 `.ko` vermagic is 4.14.190, CRC-bad against R3-103 (`_r3_97/b8_vs_kernels.txt`), so B8 vendor implies a 4.14.190 kernel. r3_81 frames the same split as Stack A (A5 vendor + ginkgo 4.14.117) vs Stack B (B8 vendor + 4.14.357). Owner: r3_97 (in flight).
2. **Kernel version.** r3_02/r3_33/r3_55/r3_79/r3_103: 4.14.117 (Track A, testable now). r3_14/r3_81/r3_88: 4.14.357 (`LineageOS 4.14.357-openela` tree, Track B). 4.14.190 exists only as the B8 binary/OTA, no source. Decision: stay 4.14.117 unless Track A ABI fails on device.
3. **Stock vendor prebuilt vs vendor from source.** r3_06 Option A (rebuild vendor policy with LOS legacy-um) vs Option B (stock vendor prebuilt + `TARGET_USES_PREBUILT_VENDOR_SEPOLICY`); r3_05/r3_04 flag VNDK-29 `/system` libs and `/system/vendor` symlink as top risks; r3_91 in flight. Current default: Option B.
4. **Camera HIDL 2.4 vs AIDL.** r3_80 rank 1 = AIDL wrapper from LineageOS 23.2 (not in crDroid 16, must cherry-pick/vendor), rank 2 = stock HIDL 2.4 (still supported by A16). r3_65 D4 wants B8 `camera.trinket.so` — only relevant if the B8 base wins.
5. **"Latest kernel" staleness.** README/ledger still cite R3-79 `aaaa56b1…`; r3_106 proves it is missing R3-55 (47 CRC mismatches, 9 modules fail). Latest = R3-103 `94e9d8df…`. Update README when committing.
6. **k37 test image was not a valid kernel test.** r3_44 §3–4: R3-37 Image had `MODULE_SIG_FORCE=y` and no wt-touch match; so the R3-66/r3_95 "kernel never brought up USB" conclusion applies to that image only, not to R3-103. r3_95 duplicates r3_66 (same text, stub).
7. **Defconfig still `MODULE_SIG_FORCE=y`** (r3_37) while builds use the modsigoff copy (r3_61, r3_103). Anyone building from `juniper_defconfig` directly will silently get sig enforcement.
8. **B8 recovery chain.** r3_39 says B8 drops the CHAIN recovery descriptor while r3_69 says trust is the same via footer `sub_E30C`; reconcile in r3_97 (does not affect the A5 phone).
9. **Premise corrected — techpack/audio.** The earlier claim "ginkgo lacks techpack/audio so the 33 audio `.ko` cannot load" is wrong (r3_106): the audio stack is self-contained in the 33 vendor `.ko`s; 0/33 fail on R3-103; no techpack/audio port needed for Track A.
10. **Premise corrected — BPF.** r3_19's "BPF_JIT_ALWAYS_ON missing" was corrected by r3_43 (userspace-only; crDroid 16 already carries most of fuck-bpf; 21/38 patches apply after CRLF strip).
11. **Premise corrected — arch.** r3_107: `TARGET_ARCH_VARIANT := armv8-a` + `TARGET_CPU_VARIANT := cortex-a73`, not `cortex-a53`.
12. **crDroid 16 vs 17.0.** Camera AIDL wrapper exists in crDroid 17.0 but not 16.0 (`r3_80`); r3_26 pins branch `16.0` — stay on 16.0 and vendor the wrapper.

## 5. Top-10 prioritized next actions

1. **Recover the phone** to TWRP and rollback to `boot_new.img`/`vbmeta_new.img` (runbook Steps A/B); confirm adb + TWRP hash `ed3580d5…`. (Blocks all device work.)
2. **Build, verify, flash and poll the R3-103 test pair** from `agents_out/_r3_103/Image.gz` (`94e9d8df…`) using `build_boot_k37test.py` + stock DTB/ramdisk; zero misc; poll adb/PnP; log in `debug_state.md` and close r3_95. On failure → pstore (r3_104) / BLLG oracle (r3_92), not a base rollback.
3. **Free 300–400 GB on C:** (r3_77) — gate for repo sync; start the cleanup in parallel with step 1.
4. **Resolve the A5-vs-B8 vendor question** (r3_97) before tree validation hardens: default A5 vendor + 4.14.117; record the decision in R3-107/R3-06 or flip their assumptions.
5. **Run the R3-96 extraction** on stock `vendor.img` into `vendor/vsmart/juniper` and validate `device_tree_crdroid16/` with the real blob list (89/89 verifier + soong namespace); finish kernel DTS (r3_102/r3_63 §4–8).
6. **Fold kernel extras into one final Image** on the R3-103 tree — R3-93 vsm, R3-45 fps, R3-100 KernelSU, R3-86 aw882xx/Wingtech (wait for report) — then re-run the ABI gate + R3-106 39/39 check; update prebuilt kernel + dtbo in the device tree.
7. **Sync and build crDroid 16**: `repo init -b 16.0` + local manifest, `breakfast crdroid_juniper`, `m bacon -j8`; fix compile errors (sepolicy product/system_ext r3-06/r3_98, camera wrapper r3_80, VNDK-29 r3_91).
8. **Close the in-flight Android-16-on-vendor-29 audits** needed for the device manifest: r3_91 (VNDK), r3_101 (vendor init), r3_98 (product/system_ext), r3_90 (charging/thermal), r3_89 (VoLTE/IMS), r3_86, r3_70 (WLAN/BT MAC), r3_87 (GSI fallback).
9. **Flash super + vbmeta_system from TWRP** (backup first, r3_32; one dd per command) per r3_23's descriptor rules, then **first-boot smoke test** with `juniper_smoketest.sh` + logcat/dmesg; record pass/fail per subsystem.
10. **Verify on-device load of all 39 stock modules** (dmesg `module_layout`/CRC, 33 audio + `qca_cld3_wlan`) and touch/NFC/fps/vsm symbols; keep TWRP signed copy and rollback assets at `C:\Users\Ignat\wsl_reloc\`.
