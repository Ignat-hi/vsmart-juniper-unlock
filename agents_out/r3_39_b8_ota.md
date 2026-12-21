# R3-39 — Juniper B8 (Android 11 / VOS 4.0) official OTA: retrieval, analysis, A5-vs-B8 porting verdict

Date: 2026-12-21. Host-only (no adb, no phone, nothing flashed, no tracked files edited).
Work done in WSL2 Debian (root) under `/root/b8/` (B8 OTA/artifacts) and `/root/a5_ref/` (A5 reference),
scratch copy / scripts under `agents_out/_r3_b8/`.

## Bottom line

- The B8 OTA **is real and is the full, signed, block-based Android 11 release** for juniper
  (`V441A_OPN_U_B8_210521`, SDK 30, SPL 2021-05-01). It is the *open* (OPN) variant, not the
  phone's RUS variant.
- **B8 is the better offline vendor/blob/props base for porting** (VNDK 30, AIDL power/light/vibrator,
  newer display/audio/gnss/radio HALs, `system_ext`, newer firmware blobs, 4.14.190 kernel binaries).
- **A5 stays the base of record for the unlock / AVB / TWRP / kernel-source work**: B8 updates the whole
  boot chain (ABL, XBL, TZ, all blobs), ships a hardened 4.14.190 kernel with **no public matching source**,
  drops the `CHAIN recovery` descriptor the A5 testkey-TWRP setup relies on, and bumps rollback indexes.
- **Do NOT OTA/flash the phone to B8.** Adopt B8 *offline* into the device tree
  (vendor blobs + VINTF manifest + fstab layout + props); re-validate AVB/TWRP against B8 on the bench
  before switching anything on the phone.

---

## 1. Retrieval

| item | value |
|---|---|
| URL | `https://android.googleapis.com/packages/ota-api/package/b509d2a5eb4453eeb6e8c3c8930f84ace0342478.zip` |
| HTTP | 200 OK, `Accept-Ranges: bytes` |
| Size | **1,925,692,765 bytes** (1,836.2 MiB / 1.79 GiB) |
| Last-Modified | Sat, 22 May 2021 06:22:27 GMT |
| ETag | `b509d2a5eb4453eeb6e8c3c8930f84ace0342478` |
| sha256 | **`b66acdba15929622079ee116509c7ecdb2fa3cda492c0e0fa4708f2af33a0cb6`** |
| zip entries | 38 |
| META-INF/com/android/metadata | `ota-type=BLOCK`, `post-build=vsmart/juniper_open/juniper:11/RKQ1.201105.002/V441A_OPN_U_B8_210521:user/release-keys`, `post-build-incremental=V441A_OPN_U_B8_210521`, `post-sdk-level=30`, `post-security-patch-level=2021-05-01`, `post-timestamp=1621652539`, `pre-device=juniper`, `ota-required-cache=0` |
| otacert sha256 | `5a2f8191923fc97753d0b146452badcf05d95a75f334624817859b3197c80937` — **identical to the A5 OTA otacert** (same Vsmart SignApk release cert) |

Record: `agents_out/_r3_b8/b8_art/ota_info.txt`; WSL `TEMP: /root/b8/dl/curl.log`, `/root/b8/dl/b8_ota.zip.sha256`.
The raw zip was **deleted after extraction** (host `E:` was full at the time — the WSL VHDX lives on
`E:\wsl\Debian\ext4.vhdx`; deleting the 1.9 GB zip freed E: to ~29 GB). Everything needed was
extracted to `/root/b8/img` and copied to `C:` before deletion.

## 2. Package format and extraction

- **Format: BLOCK (non-A/B, dynamic partitions) — `.new.dat.br` + `.transfer.list`**, NOT `payload.bin`.
  `payload-dumper-go` was fetched to `/root/b8/tools/` but is unused. Extracted with our own brotli
  range-seek extractor `agents_out/_r3_b8/extract_b8.py` (per-block streaming brotli, per-range seek,
  truncate to max_end, leftover check).
- Zip contents (38 entries): META-INF (metadata, otacert, update-binary, updater-script),
  `dynamic_partitions_op_list`, 4× (`*.new.dat.br` + `*.transfer.list`), `boot.img`, `dtbo.img`,
  `vbmeta.img`, `vbmeta_system.img`, 17 `firmware-update` blobs, plus the usual small OTA support files.
- `dynamic_partitions_op_list`: group **`qti_dynamic_partitions` max 4,827,643,904** (same as A5),
  partitions **system, vendor, product, system_ext**. **`csc` is gone; `system_ext` is new.**

| image | zip entry size (.br) | extracted .img size | blocks new/max | leftover | sha256 (img) |
|---|---:|---:|---|---:|---|
| system | 815,938,859 | **1,731,260,416** | 421,314 / 422,671 | 0 | `21ce624809520ae6810b7fc203ab0aa67ebb7094b7de81111c2549df09959117` |
| vendor | 220,020,960 | **596,799,488** | 145,216 / 145,703 | 0 | `a3be138d552b9dc40095fea80184fef0af842312bf5026e2c43ccb249bc72e47` |
| product | 690,818,727 | **1,522,352,128** | 370,482 / 371,668 | 0 | `c81945796567c4982504fc6b6c28b1aa3ada9dcb6c00570b9c2411d5f1a95c4c` |
| system_ext | 117,983,384 | **350,580,736** | 85,302 / 85,591 | 0 | `89303f2141c8eb7caede7f4e20718eb162fc9ee069961d4b2356b72c38f57f23` |

Extraction time 46.2 s for system; all four extracted cleanly (leftover 0).

Other zip artifacts (sizes from `unzip -l`):

| file | size (B) | file | size (B) |
|---|---:|---|---:|
| boot.img | 67,108,864 | dtbo.img | 8,388,608 |
| vbmeta.img | 8,192 | vbmeta_system.img | 4,096 |
| NON-HLOS.bin | 108,802,048 | dspso.bin | 33,554,432 |
| xbl.elf | 3,007,688 | tz.mbn | 2,007,040 |
| BTFM.bin | 765,952 | cmnlib64.mbn | 515,708 |
| cmnlib.mbn | 395,044 | hyp.mbn | 369,800 |
| km4.mbn | 242,223 | rpm.mbn | 221,428 |
| abl.elf | 184,320 | uefi_sec.mbn | 128,791 |
| imagefv.elf | 69,632 | xbl_config.elf | 49,276 |
| qupv3fw.elf | 49,211 | devcfg.mbn | 42,648 |
| storsec.mbn | 20,477 | | |

sha256: boot `524313da45247451f5974d77edfc211a9bd36ff03e6e05c573fc566f878bfec1`,
dtbo `7930bda28adc52d7aaedfbad2e973159564308ea18f8f0f5f1ebbe157992de5b`,
vbmeta `70a8f60646139bef8f6cdcd6d245071b09d31e076513bc0b97683b8223a5ff25`,
vbmeta_system `851d5a63c334cd7c1faaf6cfa56802e111e4dc6f351e8b54a285fa0538e795d9`.

A5 reference hashes (from `/root/a5_ref/`): boot `0b8dd5aa…`, dtbo `0409395b…`, vbmeta `10fb2211…`, vbmeta_system `91712599…`.

## 3. A5 vs B8 — comparison

### 3.1 Partition layout (dynamic group size identical, 4,827,643,904)

| partition | A5 (Android 10) | B8 (Android 11) | delta |
|---|---:|---:|---:|
| system | 1,836,347,392 | 1,731,260,416 | −105,086,976 |
| product | 945,614,848 | 1,522,352,128 | +576,737,280 |
| vendor | 620,224,512 | 596,799,488 | −23,425,024 |
| system_ext | — | 350,580,736 | **new** |
| csc | 367,349,760 | — | **removed** |

B8 layout: symlinks at root of system (`/system/etc`, `/system/bin` …) with the real content under
`system/system/` (standard Android 11 layout); product and system_ext have their own build.prop.

### 3.2 Identity / build props

| field | A5 (reference) | B8 |
|---|---|---|
| release | Android 10 | **Android 11** |
| build id | QKQ1.200603.001 | RKQ1.201105.002 |
| incremental | V441E_RUS_U_A5_201208 (RUS) | **V441A_OPN_U_B8_210521 (OPN / juniper_open)** |
| fingerprint | vsmart/juniper…:10/… | `vsmart/juniper_open/juniper:11/RKQ1.201105.002/V441A_OPN_U_B8_210521:user/release-keys` |
| build date (UTC) | 2020-12 | Sat May 22 10:02:19 +07 2021 = 1621652539 |
| security patch | 2020-12-05 | 2021-05-01 |
| `ro.build.version.sdk` | 29 | 30 |
| `ro.vndk.version` | 29 | **30** |
| `ro.product.first_api_level` | 29 | 29 |
| `ro.treble.enabled` | true | true |
| `ro.product.property_source_order` | …, product_services, csc | odm,vendor,product,**system_ext**,system |
| `ro.boot.dynamic_partitions` | true | true |

Caveat: comparison is **A5 RUS vs B8 OPN** — region/variant properties (NFC, buyer code, carrier
customisations) will differ for reasons that are not Android-version related. Phone cmdline shows
`androidboot.buyercode=RUS` and `androidboot.nfc=true`.

### 3.3 Kernel and boot image

| | A5 | B8 |
|---|---|---|
| Linux version | `4.14.117-perf+` (vsmart@vsm-build-svr09-pp) clang 8.0.12, #1 SMP PREEMPT Tue Dec 8 18:34:52 +07 2020 | **`4.14.190-perf+`** (vsmart@VSM-BUILD-SVR26) clang 10.0.7, GNU ld 2.27, #1 SMP PREEMPT Sat May 22 11:08:33 +07 2021 |
| boot header | v2, page 4096, header_size 1660 | v2, page 4096, header_size 1660 |
| kernel (gzip) | 11,394,799 | 14,369,008 |
| ramdisk (gzip) | 809,598 | 712,085 |
| dtb | 512,494 (9 FDTs, has `android,fstab` node) | 335,147 (2 FDTs, no fstab strings) |
| os_version_raw | 0x1400014c → Android 10, patch 2020-12 | 0x16000155 → Android 11, patch 2021-05 |
| embedded AVB (AVBf) | offset 12,726,272, vsz 704 | offset 15,425,536, vsz 896 |

Kernel config diff (embedded IKCFG; full B8 config in `agents_out/_r3_b8/b8_kernel_config.txt`, 5941 lines,
158,694 B): **28 changed, 75 only-A5, 144 only-B8**. Notable B8 changes vs A5:

- hardening: `ARM64_PAN` n→**y**, `STATIC_USERMODEHELPER` n→**y**, `DEBUG_FS` y→**n**,
  `MODULE_FORCE_UNLOAD` y→**n**, `CORESIGHT` y→n
- features: `BPF_JIT` n→y (+`BPF_JIT_ALWAYS_ON`), `PSI` n→y, `DM_SNAPSHOT` n→y, `UTS_NS` n→y, `VETH` n→y,
  `FPR_FPC` n→y, `SEC_NFC_*` n→m, **added `FS_ENCRYPTION_INLINE_CRYPT`, `BLK_INLINE_ENCRYPTION`, `ANDROID_BINDERFS`**
- `EXT4_ENCRYPTION` **y→n** (moved to fscrypt v2 / inline crypto)
- both: `KPROBES=n`, `MODULE_SIG_FORCE=y`, `KALLSYMS_ALL=y`

Porting note: the A5 temp-root exploit path (kgsl etc.) and `DEBUG_FS`/`MODULE_FORCE_UNLOAD`-dependent tricks
are **very likely dead** on the 4.14.190 B8 kernel.

### 3.4 DTBO / DTB

- Both DTBO partitions contain **1** devicetree entry; header version 0, page size 2048.
  A5: total 117,968 / blob 117,904; B8: total 118,966 / blob 118,902.
- Same board: `qcom,trinket-qrd`, `K89441_qrd_fenghua_4V4_4920mAh` (SM6125 Trinket QRD).
- Boot-dtb difference: A5 multi-FDT with `android,fstab` node; B8 has 2 FDTs and **no fstab node** —
  B8 moved fstab selection fully into the ramdisk/vendor (`fstab.default`/`fstab.emmc`), no DT fstab.

### 3.5 Vendor VINTF manifest (parsed from `/vendor/etc/vintf/{manifest,manifest/*}.xml`)

A5: 96 HAL entries, manifest **v1.0**, target-level 4. B8: 91 entries, manifest **v2.0**, target-level 4.
51 entries identical. Key changes (B8 values):

- **AIDL conversions**: power 1.0 → `android.hardware.power.IPower`; light 2.0 → `ILights`;
  vibrator 1.0 → `IVibrator` (B8 is the first with AIDL power/light/vibrator — matters for modern frameworks).
- audio / audio.effect 5.0→**6.0**; composer 2.3→**2.4**; allocator 2.0→**3.0,4.0**; mapper 2.1→**3.0,4.0**;
  cas 1.1→1.2; drm 1.2→1.3; gnss 1.1/2.0→2.1, vendor.qti.gnss 3.0→4.0; health 2.0→2.1;
  neuralnetworks 1.2→1.3; sensors 1.0→2.0; thermal 1.0→1.0,2.0; wifi 1.3→1.4, hostapd 1.1→1.2,
  supplicant 1.2→1.3; secure_element 1.0→1.2; uceservice 2.1→2.2; vendor.display.config 1.11→2.0;
  radio.ims 1.5→1.6; imsrtpservice 2.1→3.0; perf 2.0→2.2; servicetracker 1.1→1.2;
  esepowermanager 1.0→1.1; bluetooth_sar 1.0→1.1; btconfigstore 1.0→2.0;
  display.allocator 1.0→3.0,4.0; display.mapper 2.0→3.0,4.0; ant package
  `com.qualcomm.qti.ant`→`com.dsi.ant`.
- added: cacert 1.0, dsp 1.0, embmssl 1.1, qccvndhal 1.0, wifi.hostapd 1.2, ims.factory 1.0.
- dropped: fpsensorhidlsvc 2.0, qdutils_disp 1.0, qcriNvOpt 1.0, scve.objecttracker / scve.panorama 1.0,
  wigig.netperftuner / wigig.supptunnel 1.0.
- **Unchanged**: keymaster **4.0**, gatekeeper **1.0**, biometrics.fingerprint **2.1**,
  vendor.vin.vTzService 1.0. → no keymaster HAL version jump; keymaster risk comes only from the TEE blob update (§3.11).

Full lists: `agents_out/_r3_b8/{a5,b8}_vintf.txt`, `{a5,b8}_hal.txt`.

### 3.6 SELinux / VNDK

| item | A5 | B8 |
|---|---|---|
| `plat_sepolicy_vers` | 29.0 | **30.0** |
| `precompiled_sepolicy` | 708,920 B | 794,636 B |
| `vendor_sepolicy.cil` | 530,016 B | 642,994 B |
| extra | — | `precompiled_sepolicy.system_ext_*`, `selinux_denial_metadata`, `vendor_service_contexts` |
| VNDK snapshot | `/system/etc/vndksp.libraries.29.txt` | **`/system/apex/com.android.vndk.current.apex`** (113,693,346 B) + empty `/system/etc/vndkcorevariant.libraries.txt` |
| `/vendor/lib/vndk` | 2 libs (`libstagefright_foundation.so`, `libstagefright_omx.so`) | same 2 libs |

### 3.7 Vendor kernel modules

- Both ship **39 `.ko`** with **identical file names** (e.g. audio_adsp_loader.ko, audio_apr.ko …).
- vermagic changes `4.14.117-perf+` → **`4.14.190-perf+`** (`SMP preempt mod_unload modversions aarch64`).
- ⇒ A5 and B8 modules are **not interchangeable**; B8 vendor must be paired with a 4.14.190-matching kernel
  (B8 prebuilt kernel works; no public 4.14.190 SM6125 source — ginkgo-q-oss 4.14.117 is the A5 match).

### 3.8 fstab / init / FBE / metadata

| | A5 | B8 |
|---|---|---|
| fstab file(s) | `/vendor/etc/fstab.qcom`, ramdisk `/fstab.qcom`, DT `android,fstab` | ramdisk `/fstab.default` + `/fstab.emmc`, vendor copies; **no DT fstab** |
| `mount_all` | `mount_all /vendor/etc/fstab.qcom --early/--late` | `mount_all --early/--late` (no path → fs_mgr suffix resolution) |
| `ro.hardware`/suffix dependency | explicit `.qcom` | **needs `androidboot.fstab_suffix` (or default fallback)**; phone is UFS (`4804000.ufshc`) → `fstab.default` is the one that applies |
| FBE (UFS fstab.default) | ICE FBE v1 | same **`fileencryption=ice,wrappedkey` + `inlinecrypt`** (+ `resize`) |
| FBE (fstab.emmc) | — | **FBE v2**: `fileencryption=aes-256-xts:aes-256-cts:v2+emmc_optimized+wrappedkey_v0,metadata_encryption=aes-256-xts:wrappedkey_v0,keydirectory=/metadata/vold/metadata_encryption`; metadata `wait,check,formattable,first_stage_mount` |
| /metadata | same entry | same + `resize` |
| system/system_ext/product | `avb=vbmeta_system,logical,first_stage_mount` | same + **system `/avb/{q,r,s}-gsi.avbpubkey` keys**; ramdisk now has `/avb/` (A5 ramdisk lacks it) |
| logical partitions | system, product, vendor (+ csc) | system, system_ext, product, vendor |

B8 ramdisk unpack (`/root/b8/ramdisk_b8/`): `/init`, `/fstab.default`, `/fstab.emmc`, `/avb/q-gsi.avbpubkey`,
`r-gsi.avbpubkey`, `s-gsi.avbpubkey`, `adb_ga.prop`, `debug_ramdisk`, `dev`, `proc`, `sys`, `mnt`.

### 3.9 install-recovery / recovery-from-boot (moved)

| | A5 | B8 |
|---|---|---|
| script | `/system/bin/install-recovery.sh` | **`/vendor/bin/install-recovery.sh`** (shebang `#!/vendor/bin/sh`) |
| patch | `/system/recovery-from-boot.p` | **`/vendor/recovery-from-boot.p`** |
| service | `flash_recovery` in `/init.rc` (line ~881) | **`vendor_flash_recovery`** in `/vendor/etc/init/vendor_flash_recovery.rc` |
| target recovery | 96 MiB, sha1 `5d881bc8…` (from A5 ref / unlock notes) | `EMMC:/dev/block/bootdevice/by-name/recovery:100663296:07764dfc427ae9649e9def791f4b02a140a1ffd4` |
| source boot | sha1 `a2da3354…` | `EMMC:/dev/block/bootdevice/by-name/boot:67108864:bc10f87711fd41f4e96eb3ed5196afb04183ba5a` |

B8 script (`/root/b8/install-recovery.sh`): `applypatch --check EMMC:…/recovery$(getprop ro.boot.slot_suffix):100663296:07764dfc…`,
then `applypatch --patch /vendor/recovery-from-boot.p --source …/boot:67108864:bc10f877… --target …/recovery:100663296:07764dfc…`.

Porting impact: the A5 boot-wrapper trick (`/init`→`/init.real`, BLKROSET on the recovery block device to stop
install-recovery.sh overwriting TWRP) must be re-implemented against **B8's ramdisk `/init`** and the
**vendor** service; patching files inside the vendor image is not enough if VB/vbmeta re-sign is not done.

### 3.10 AVB / vbmeta (the load-bearing part for unlock/TWRP)

| | A5 top `vbmeta` | B8 top `vbmeta` |
|---|---|---|
| image / blob | 8192 B / 4800 B | 8192 B / 4160 B |
| algorithm | 2 = SHA256_RSA4096 | 2 = SHA256_RSA4096 |
| public key sha256 | `7728e30f50bfa5cea165f473175a08803f6a8346642b5aa10913e9d9e6defef6` — **AOSP testkey blob (1032 B)** | **same AOSP testkey blob** |
| descriptors | CHAIN **recovery** (ril 1, testkey pk); CHAIN **vbmeta_system** (ril 2, `22de3994…`); 6 PROP; HASH boot (off 12,726,272, salt dc82a720…, digest f8e784d5…); HASH dtbo (off 117,968); HASHTREE vendor (610,353,152 B) | CHAIN **vbmeta_system** (ril 2, `22de3994…`); 8 PROP (incl. vendor/boot/dtbo fingerprints); HASH boot (off 15,425,536, salt 61ef174f…, digest 00f343db…); HASH dtbo (off 118,966); HASHTREE vendor (587,300,864 B) — **NO CHAIN recovery** |
| embedded boot vbmeta (AVBf) | 704 B | 896 B (HASH boot + PROPs) |

`vbmeta_system` (both): alg 1 = SHA256_RSA2048, same **Vsmart RSA-2048 key**
(`22de3994532196f61c039e90260d78a93a4c57362c7e789be928036e80b77c8c`, 520 B), rollback index
**A5 1606780800 → B8 1619827200**, HASHTREE product/system (+system_ext on B8):
A5 product 930,607,104 / system 1,807,282,176;
B8 product 1,498,243,072 / system 1,703,858,176 / **system_ext 344,961,024**.

B8 `vbmeta_system` PROP quirk: the **product** and **system_ext** fingerprint properties read
`user/test-keys` while system/boot/vendor read `release-keys` (build-system slip in the OPN build).

### 3.11 Firmware blobs (`firmware-update/`)

**Every** blob differs from A5: abl.elf, xbl.elf, xbl_config.elf, tz.mbn, km4.mbn, hyp.mbn, cmnlib.mbn,
cmnlib64.mbn, devcfg.mbn, rpm.mbn, storsec.mbn, uefi_sec.mbn, imagefv.elf, qupv3fw.elf, BTFM.bin,
NON-HLOS.bin (modem), dspso.bin. B8 `abl.elf` is 184,320 B (same size as A5, different content, ELF
without section headers, no plain fstab strings) — **the ABL that was RE'd for the A5 testkey-accept
path (`ValidateVbmetaPublicKey`, sub_AEB4) is not the same binary on B8.**

### 3.12 Quick summary table

| axis | A5 | B8 | porting read |
|---|---|---|---|
| OS / SDK | 10 / 29 | 11 / 30 | B8 newer |
| VNDK | 29 | 30 | B8 matches Android 11+ systems |
| HAL manifest | v1.0, 96 entries | v2.0, 91 entries, AIDL power/light/vibrator, composer 2.4, alloc 4.0 | **B8 better for modern ROM** |
| keymaster/gatekeeper/fp HAL | 4.0 / 1.0 / 2.1 | 4.0 / 1.0 / 2.1 | unchanged |
| kernel | 4.14.117-perf+ | 4.14.190-perf+ (hardened: PAN, STATIC_USERMODEHELPER, DEBUG_FS=n, FORCE_UNLOAD=n) | B8 newer, **no public source**, exploit-hostile |
| modules | 39 .ko, vermagic 4.14.117 | 39 same names, vermagic 4.14.190 | must pair with matching kernel |
| partitions | system/product/vendor/csc | system/product/vendor/system_ext | **tree must add system_ext, drop csc** |
| fstab | fstab.qcom + DT fstab | fstab.default (UFS) / fstab.emmc (FBE v2), suffix-driven | TWRP/device tree rework |
| install-recovery | /system/bin | /vendor/bin + vendor_flash_recovery | wrapper rework |
| top vbmeta key | AOSP testkey RSA-4096 | **same AOSP testkey** | bypass premise holds *if B8 ABL behaves like A5's* |
| top vbmeta recovery chain | CHAIN recovery (testkey) | **absent** | TWRP verification path **unknown** |
| vbmeta_system key | Vsmart RSA-2048 | same Vsmart RSA-2048 | not modifiable without re-chain/re-sign |
| rollback index | 1606780800 | 1619827200 | **flashing B8 may block going back to A5** |
| firmware blobs | old | all 17 updated | can't mix B8 vendor with A5 ABL/XBL/TZ blindly |

## 4. Porting feasibility

### 4.1 What the current (A5) testkey AVB bypass / TWRP setup rests on

1. A5 top-level `vbmeta.img` is signed with the **AOSP testkey RSA-4096** (pk sha256 `7728e30f…`);
   the A5 ABL's `ValidateVbmetaPublicKey()` accepts that built-in testkey blob independently of lock state
   (RE'd, `sub_AEB4`). `root/avb_unlock/build_boot_vbmeta.py` patches the HASH ("boot") descriptor and
   re-signs with `root/avb_unlock/testkey_rsa4096.pem`.
2. A5 top vbmeta carries **`CHAIN recovery`** (rollback index 1, testkey key) — so a **testkey-signed TWRP**
   in the recovery partition passes verification; rollback index ≤ current.
3. A5 boot wrapper (`/init` → `/init.real`, BLKROSET the recovery block device) neutralises
   `install-recovery.sh` (`flash_recovery` in /init.rc) so it cannot overwrite TWRP.
4. A5 kernel has `DEBUG_FS=y`, `MODULE_FORCE_UNLOAD=y`, no PAN/STATIC_USERMODEHELPER — the temp-root path.
5. Kernel source base exists: ginkgo-q-oss 4.14.117 (matches A5 vermagic).

### 4.2 Would that still work on B8?

| dependency | B8 status | call |
|---|---|---|
| top vbmeta signed by AOSP testkey | **yes** (same 7728e30f… blob) | premise intact — *if* B8 ABL still accepts the testkey (not yet RE'd; abl.elf differs) |
| `CHAIN recovery` for testkey TWRP | **NO** — dropped from top vbmeta | **must be resolved**: either B8 ABL doesn't verify recovery (TWRP boots freely) or verification of a non-chained recovery fails; needs RE of B8 `abl.elf` / bench test. Do not assume |
| boot hash descriptor re-sign | same mechanism (HASH boot at off 15,425,536, 8 PROP descriptors; boot's embedded AVBf 896 B) | reusable pattern |
| vbmeta_system (product/system/system_ext) | still Vsmart RSA-2048, has no testkey chain; to modify any of system/product/system_ext you must re-chain + re-sign top vbmeta with testkey and re-sign vbmeta_system with testkey | doable offline with the existing script |
| rollback index | vbmeta_system RI 1619827200 > A5 1606780800 | **one-way door** if RI enforced in RPMB; don't flash B8 then expect A5 back |
| install-recovery neutralisation | script/service moved to `/vendor` (`vendor_flash_recovery`) | redo wrapper on B8 ramdisk `/init`; the A5 /system patch does not carry over |
| TWRP fstab/flags | `system_ext` must be added; `/csc` must go; fstab is `fstab.default` not `fstab.qcom`; `avb=vbmeta_system` + `/avb/*-gsi.avbpubkey` present; FBE ICE on UFS (FBE v2 only on the eMMC fstab) | `device_tree_juniper/recovery.fstab` + `twrp.flags` need edits; TWRP 3.7.1_12 (twrp-12.1) decrypt path (TW_INCLUDE_CRYPTO_FBE, METADATA_DECRYPT, BOARD_USES_QCOM_FBE_DECRYPTION) is the same ICE scheme → should still apply for UFS |
| temp-root exploit | 4.14.190: PAN=y, STATIC_USERMODEHELPER=y, DEBUG_FS=n, MODULE_FORCE_UNLOAD=n, CORESIGHT=n | **likely broken**; A5 exploit not portable |
| kernel source | **no public 4.14.190 SM6125 source** (ginkgo-q-oss is 4.14.117) | B8 kernel must be used as prebuilt or ported blind; A5 source keeps being the buildable one |

### 4.3 Risks / costs of choosing B8 as the *device* base

- All 17 firmware blobs change (incl. ABL/XBL/TZ/km4/hyp/storsec) → an ABL/TEE update can invalidate the
  A5 RE'd assumptions and the current temp-root state; rollback index bump may prevent reverting.
- OPN build, not RUS: region behaviour (NFC flag, buyer code, carrier configs) differs from the phone.
- B8 vendor product/system_ext fingerprints say `user/test-keys` (cosmetic, shows the build was not fully clean).
- `fstab.default` selection depends on bootloader-provided `androidboot.fstab_suffix` (or default fallback);
  mixing B8 vendor with the A5 bootloader without matching suffix could fail first-stage mount.
- 4.14.190 has no matching source; any custom kernel work stays on 4.14.117 unless a source is found.

## 5. Verdict & recommendation

**Base for the port's vendor/blobs/props: B8. Base of record for unlock/AVB/TWRP/kernel work on the
phone: A5. Do not flash the phone to B8 now.**

What to adopt from B8 (offline, into the juniper device tree):

1. **`/vendor` from B8** — all blobs, libs, HALs, firmware references, VINTF v2.0 manifest, vendor sepolicy,
   init scripts; pair with B8's 39 kernel modules.
2. **Build props / VINTF** — B8's `vendor/build.prop`, `product/build.prop`, `system_ext/build.prop`,
   `odm_build.prop` (property_source_order with system_ext; drop `csc`, `product_services`).
3. **Partition layout** — add `system_ext` (350,580,736 B) to `recovery.fstab`/`twrp.flags` and the board
   makefile; drop `csc`; `avb=vbmeta_system` on product/system/system_ext; keep `/avb/*-gsi.avbpubkey`.
4. **fstab** — B8 `fstab.default` for the UFS phone (ICE + wrappedkey + inlinecrypt + resize, metadata resize);
   keep `fstab.emmc` only as the eMMC variant reference; ensure `androidboot.fstab_suffix=default` or
   `ro.hardware` resolution if using B8's naming.
5. **Kernel** — do NOT adopt B8's 4.14.190 as a build target: use B8's prebuilt 4.14.190 + its modules only
   if staying stock-vendor; for a buildable kernel stay on ginkgo-q-oss 4.14.117 (A5) and re-check each
   B8 blob against it. Treat 4.14.190 config diffs as the hardening baseline to port forward.
6. **AVB/TWRP** — reuse `build_boot_vbmeta.py` logic, but before any phone flashing:
   RE B8 `abl.elf` for `ValidateVbmetaPublicKey` (testkey acceptance) and for how recovery is verified
   given the missing `CHAIN recovery`; write a testkey vbmeta_system chain for system/product/system_ext;
   port the BLKROSET boot-wrapper to B8's ramdisk `/init` + `vendor_flash_recovery`.
7. **Stay on A5 for the phone** until the B8 ABL questions and rollback-index consequences are settled.

## 6. Artifacts

WSL2 Debian (`/root/`, ext4 on `E:\wsl\Debian\ext4.vhdx`; ≈4.2 GB):

- `/root/b8/img/{system,vendor,product,system_ext}.img` (extracted B8 images, sha256 in §2)
- `/root/b8/ota_meta/` — metadata, otacert, updater-script, update-binary, `*.transfer.list`, `dynamic_partitions_op_list`, boot.img
- `/root/b8/fw/firmware-update/` — 17 B8 firmware blobs; `/root/b8/dl/b8_ota.zip.sha256`, `curl.log` (zip deleted)
- `/root/b8/boot_unpack/{kernel,gz→Image,ramdisk,dtb}`; `/root/b8/ramdisk_b8/` (unpacked initramfs)
- `/root/b8/dtbo_B8.dtb`, `/root/b8/dtbo_A5.dtb`, `/root/b8/{a5,b8}_modules.txt`, `/root/b8/kernel_config_a11.txt`, `/root/b8/install-recovery.sh`
- `/root/b8/tree/` (text subset, 320 files, 4.4 MB) — mirrored to `E:\wsl\b8\tree` (4.7 MB)
- `/root/b8/tools/{payload-dumper-go,dump_desc.py}`
- `/root/a5_ref/` (A5 reference: boot.img, boot_unpack, ramdisk_a5, firmware-update, fw_a5, modules) — untouched

Host scratch `C:\Users\Ignat\Downloads\Experiment\vsmart\agents_out\_r3_b8\`:

- scripts: `bootinfo.py`, `extract_b8.py`, `vbcheck.py`, `vintf_dump.py`, `dtbo_info.py`
- `b8_art/ota_info.txt`, `b8_art/meta/` (META-INF + transfer lists + op list), `b8_art/fw/` (vbmeta*, dtbo, blobs),
  `b8_art/boot/` (boot_b8.img, dtb, kernel.gz, ramdisk), `b8_art/vendor_etc/` (build.prop, default.prop, odm_build.prop,
  fstab.default, fstab.emmc, charger_fstab.qti, ueventd.rc, vintf/, init/), `b8_art/vendor_selinux/selinux/`
- `b8_tree/{system,product,system_ext}/` — full debugfs rdumps (2873 / 491 / 974 files; 1.7 G / 1.5 G / 346 M on C:)
- `b8_kernel_config.txt`; `{a5,b8}_vintf.txt`, `{a5,b8}_hal.txt`

Disk note: host `E:` was at 0 bytes at ~07:30 UTC (WSL VHDX on E:); WSL was restarted, the zip was deleted
after extraction and the sparse VHDX reclaimed space — `E:` back to ~20–29 GB free, WSL `/` 864 GB free.
Do not leave large files outside WSL ext4 for this work.

## 7. Evidence / method notes

- All sha256/sha1 computed from the actual files (`sha256sum`), OTA headers from `curl -sI`/`curl -I`,
  metadata read from the zip; OTA signature cert compared byte-for-byte with A5's `otacert`.
- VINTF diff via `vintf_dump.py` on both vendor images; kernel config extracted from the embedded IKCFG
  (gzip between `IKCFG_ST`…`IKCFG_ED`) and diffed against A5's config; module vermagic via `strings`/grep on the
  `.ko` files; AVB descriptors via `dump_desc.py` (AVB0 header + descriptors + AVBf footer).
- Open items that were **not** resolved (no phone allowed, and ABL RE is a separate task):
  B8 `abl.elf` `ValidateVbmetaPublicKey` behaviour; how B8 ABL treats a recovery image without `CHAIN recovery`;
  whether B8 rollback index enforcement is active on the phone.
