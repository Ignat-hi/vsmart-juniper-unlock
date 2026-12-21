# R3-23 — juniper boot.img build + AVB signing + flash runbook (crDroid 16, AVB testkey bypass)

Date: 2026-12-21. Host-only: no adb, phone untouched (sitting in TWRP, serial 1387a80d0013, `bb96ba68…` recovery).
Scratch: `agents_out/_r3_avbflow/` (`juniper_vbmeta.py`, `dump_desc.py`, `testkey_pub.bin`, `vbmeta_*.img`, `t1/`).
Everything below was re-derived on the host from `refs/backup/*`, `agents_out/_keycheck/*`, `device_tree_juniper/*`,
`root/avb_unlock/*`, `agents_out/_r3_phone/*`, `device_tree_extracted/partitions/*`; live values from
`agents_out/_r3_phone/juniper_proc.txt`, `recovery_coldboot.log`, `debug_state.md`.

## TL;DR

- State: bootloader **locked** (`flash.locked=1`), yet `verifiedbootstate=green` because ABL's
  `ValidateVbmetaPublicKey()` accepts the AOSP testkey blob and the stock top-level vbmeta is testkey-signed.
  Chain: top vbmeta (testkey) -> CHAIN recovery (testkey) -> TWRP footer; CHAIN vbmeta_system (Vsmart RSA-2048,
  still stock); HASH boot; HASH dtbo; HASHTREE vendor.
- `vbmeta` partition is **65,536 B** (not 8192). `vbmeta_system` is **stock**. The live `boot` has **no** embedded
  vbmeta footer; top-level `HASH "boot"` covers `boot.img[0:12,750,848]`.
- New boot.img (crDroid 16): header v2, kernel `Image.gz`, **gzip** ramdisk (stock kernel has no `CONFIG_RD_LZ4`),
  dtb field = 512,494-B stock 9-FDT blob (or R3-20 rebuild), BoardConfig cmdline. Then update the single
  `HASH "boot"` descriptor (`image_size` + `sha256(salt||img)`) in the stock top vbmeta and re-sign RSA-4096 with
  the testkey — proven byte-exact (`juniper_vbmeta.py` reproduces live `d4f0e03a…`). Keep `--flags 0`, top rollback 0.
- Flash from TWRP: `adb push` -> `/tmp` -> device-side `sha256sum` -> `dd` to `/dev/block/by-name/boot` and `vbmeta`
  (bs=4096) -> readback prefix sha256 -> zero `misc` first 4096 B -> `adb reboot`. Never `fastboot continue`.
  No wipe for boot/vbmeta-only changes.
- ROM swap (new system/product in super): re-sign `vbmeta_system` with testkey (rollback_index >= 1606780800,
  flags 0) and swap the `CHAIN vbmeta_system` public key in the top vbmeta to the testkey blob (both pieces tested:
  `vbmeta_system_testkey.img` `23b1ade7…`, `vbmeta_testkeychain.img` `167bfdca…`). Do not use `--flags 3`.
- Kernel-only updates: stock AnyKernel3 breaks AVB (writes boot only, vbmeta stale). Use a host-built
  `(boot.img, vbmeta.img)` pair via TWRP dd, or a custom zip that writes both.
- The `/init` wrapper (BLKROSET recovery) belongs to the stock-Android boot. Android 16 ramdisk has `/init` as a
  symlink to `/system/bin/init`. crDroid 16 drops the Android 10 `install-recovery.sh`, but Lineage's
  `non_ab_device.mk` style `vendor_flash_recovery.rc` may rewrite recovery (measured on A30s, R3-01) — check/keep.

---

## 0. Premise corrections (checked)

1. **`vbmeta` partition is 65,536 B, not 8192.** `device_tree_extracted/partitions/by_name_sizes.txt`:
   `vbmeta /dev/block/sde15 128` sectors x512 = 65,536; `vbmeta_system /dev/block/sda13 128` = 65,536. The
   backups `refs/backup/vbmeta.img` / `vbmeta_system.img` are 65,536-B files (blob at offset 0, zero padding).
   (`avbtool --padding_size 4096` gives a 4,096-B file; the blob is self-sized by its header, but write 65,536-B files.)
2. **`vbmeta_system` is NOT modified.** Live `androidboot.vbmeta.digest=2c1202ae…` equals
   `sha256(top_new blob 0ae048a6… || recovery_twrp blob ebf87129… || stock vbmeta_system blob 9789ef9a…)` —
   recomputed on the host (§1.6). `ro.boot.vbmeta.size=9024 = 4800 + 2112 + 2112`.
3. **Current boot has no embedded vbmeta footer.** `boot_new.img` (12,750,848 B) contains no `AVB0`/`AVBf`; the
   top-level `HASH "boot"` covers the whole file. (Stock boot had an unsigned 704-B footer; libavb's
   HASH-descriptor path never reads one: `avb_slot_verify.c:278-444` hashes `sha256(salt || partition[0:image_size])`.)
4. "bootloader unlocked via testkey AVB bypass": the lock is untouched (`ro.boot.flash.locked=1`,
   `ro.boot.vbmeta.device_state=locked`). Only the trust anchor is the testkey (ABL accepts the AOSP testkey blob
   independent of lock state).
5. Sizes: boot 67,108,864 (file 12,750,848); recovery 100,663,296; dtbo 25,165,824 (file 117,968);
   vbmeta 65,536 (blob 4,800); vbmeta_system 65,536 (blob 2,112); misc 1,048,576.
6. "TWRP + persistent TWRP + boot wrapper done; boot/recovery/vbmeta/vbmeta_system modified" — correct, except
   vbmeta_system is still stock.

---

## 1. Current AVB layout and chain

### 1.1 Partition map

| by-name | node | sectors (512 B) | bytes | AVB role |
|---|---|---|---|---|
| boot | /dev/block/sde19 | 131,072 | 67,108,864 | top vbmeta HASH "boot" |
| dtbo | /dev/block/sde16 | 49,152 | 25,165,824 | top vbmeta HASH "dtbo" |
| recovery | /dev/block/sda11 | 196,608 | 100,663,296 | CHAIN "recovery" -> footer vbmeta |
| vbmeta | /dev/block/sde15 | 128 | 65,536 | top-level vbmeta, offset 0 |
| vbmeta_system | /dev/block/sda13 | 128 | 65,536 | CHAIN "vbmeta_system" -> vbmeta at offset 0 (no footer) |
| misc | /dev/block/sda3 | 2,048 | 1,048,576 | BCB (zero first 4096 B before leaving TWRP) |
| super | /dev/block/sda14 | 9,437,184 | 4,831,838,208 | logical system/product/csc/vendor |
| vbmetabak, vbmeta_systembak | sde34, sda15 | 128, 128 | 65,536 | not used by this flow — do not touch |

Super logical (super_lp_metadata.txt): system 1,836,347,392; product 945,614,848; csc 367,349,760;
vendor 620,224,512; group max 4,827,643,904; super 4,831,838,208; used extents end at 3,774,341,120.

### 1.2 Top-level vbmeta (`vbmeta` partition)

Stock `refs/backup/vbmeta.img`: 65,536 B sha256 `8472f3bad05f95ae0385fa1b4654eee67fd403fbaa50bbd5ceb1d2db110e3a01`;
blob 4,800 B sha256 `eee25c9d489a5b95da98ad4316766cb33cccb8ef24ebad6aeb0281393a77449d`.
Live `agents_out/_keycheck/newavb/vbmeta_new.img`: 65,536 B sha256
`d4f0e03a6421c8af460e0379df4c0a71c65d9bcb8ec2532b3ef914f9d9d19731`; blob 4,800 B sha256
`0ae048a642c4072119f6ed640c104eba337f246525cd0aa48b70d7c12055669c`.

Header (both): AVB0, required libavb 1.0, auth 576, aux 3,968, algorithm **2 = SHA256_RSA4096**, rollback_index
**0**, flags **0**, rollback_index_location 0, release "avbtool 1.1.0"; block offsets: hash 0+32, signature
32+512, public key 2896+1032, pkm 3928+0, descriptors 0+2896. Main public key = 1,032-B AOSP testkey blob,
sha256 `7728e30f50bfa5cea165f473175a08803f6a8346642b5aa10913e9d9e6defef6`, sha1 `2597c218…f011`.

Descriptors (2896 B; stock and live identical except HASH boot):

| off | type | fields |
|---|---|---|
| 0 | CHAIN `recovery` | ril=1, pk_len=1032, pk = testkey blob (`7728e30f…`) |
| 1136 | CHAIN `vbmeta_system` | ril=2, pk_len=520, pk sha256 `22de3994532196f61c039e90260d78a93a4c57362c7e789be928036e80b77c8c` (Vsmart RSA-2048) |
| 1768 | PROPERTY | `com.android.build.vendor.os_version` = "10" |
| 1840 | PROPERTY | `com.android.build.vendor.security_patch` = "2020-12-01" |
| 1928 | PROPERTY | `com.android.build.vendor.security_patch` = "2020-12-01" (stock duplicate) |
| 2016 | PROPERTY | `com.android.build.boot.os_version` = "10" |
| 2088 | PROPERTY | `com.android.build.boot.security_patch` = "2020-12-01" |
| 2176 | PROPERTY | `com.android.build.boot.security_patch` = "2020-12-01" (stock duplicate) |
| 2264 | HASH `boot` | image_size **12,726,272** (stock) -> **12,750,848** (live); salt(32) `dc82a720cbc96bbec9e2db88ee9cf9fdbc7125ec1cd38ffd1a54fac3b7d93c38`; digest `f8e784d5246bd9a05f2bbd92f8a20ae5a4f26d8e95685e736ccf0816f702aa26` (stock) -> `3db3046b5e291c727ddea7dca4564f1fa0e21a38f3a38b86072d1d8d31c9b9c1` (live); flags 0; alg sha256 |
| 2464 | HASH `dtbo` | image_size 117,968; salt(32) `cf0a49bb883ef9a2dd74065bef5873ada528f004274d018130f61693b73b4c7b`; digest `791769bc6bf772c1c3a9c96f072388978ecd40cdac8c678a22703a123b8a8475`; flags 0 |
| 2664 | HASHTREE `vendor` | image_size 610,353,152, tree_off 610,353,152, tree_sz 4,816,896, dm-verity 1, block 4096, fec_roots 2, sha1, salt `2c7ef27faf2e099c3667b775c4419d51d919a6e0`, root `e9d13ac2dd10b4e516812165cdbb2454fd16901a`, flags 0 |

Hand checks: sha256(salt_boot || boot_new.img) = `3db3046b…`; sha256(salt_dtbo || prebuilt dtbo.img 117,968 B) =
`791769bc…`. No KERNEL_CMDLINE descriptor. No HASH for recovery (recovery is verified only via the CHAIN + footer).
dtbo is HASH-only (no chain).

### 1.3 Chained `vbmeta_system` (stock, untouched)

`refs/backup/vbmeta_system.img` 65,536 B sha256 `9a66263fb8526044aeb30e58e236fc6402afda44377d8bc298d72faa575603fd`;
blob 2,112 B sha256 `9789ef9a15463beb822ebffc14ee40c66a8a9520f259f8c51d3fca55ef5db1eb`.
Header: AVB0 1.0, auth 320, aux 1,536, algorithm **1 = SHA256_RSA2048**, rollback_index **1606780800**
(2020-12-01), flags 0, RIL 0 (location is the chain descriptor's = 2), release avbtool 1.1.0, pk 520 B
sha256 `22de3994…`.
Descriptors (960 B): 6 PROPERTY (product os_version 10, product patch 2020-12-01 x2, system os_version 10, system
patch 2020-12-01 x2); HASHTREE product (image_size 930,607,104, tree_off 930,607,104, tree_sz 7,331,840, fec_roots 2,
sha1, salt `6fe1bd4c3704a5ce311a89fdb892e23e68d7654e`, root `6f247e798c2507919974e61f5b009bc7859d3905`);
HASHTREE system (image_size 1,807,282,176, tree_off 1,807,282,176, tree_sz 14,237,696, fec_roots 2, sha1,
salt `711417e6837d2a48b8266808f564af061c3d76c0`, root `590d5e1dc82a36a8f68bdd58cb030672a6da6daf`).
Chained-partition rules from libavb (`agents_out/_keycheck/avb_slot_verify.c`):
- signing key must equal the blob embedded in the chain descriptor (lines 771-820);
- `rollback_index >= stored` for location 2 (lines 823-845) -> new vbmeta_system must stay >= 1606780800;
- **chained vbmeta flags must be 0** (lines 762-769);
- the chained vbmeta is taken from the partition's footer if present, else from offset 0 (lines 611-653).

### 1.4 Recovery chain: footers, TWRP vs stock

| | stock recovery | TWRP (current) |
|---|---|---|
| full partition image | `recovery_stock.img` 100,663,296 B, sha256 `d6c7fba911e9ddd1d710c551c937104669acffad15a1e2fc3b395d29861444ad` | `recovery_twrp.img` 100,663,296 B, sha256 `bb96ba684063dfba017096c69c793fb336116cc16615cdde966b1df825ff40d7` |
| payload before vbmeta | 22,249,472 B | 36,106,240 B (twrp-3.7.1_12-juniper.img sha `5cf4c2e8…`) |
| vbmeta offset / size | 22,249,472 / 2,112 | 36,106,240 / 2,112 |
| vbmeta blob sha256 | `71f8d56e7a8eb69914c280be9ca9c2537f2ffda66de1199643807e0a0e03b16f` | `ebf87129d7fcd22c15eac5e31072b83c7b4ed1b89b7130b2eb526461eaa1de45` |
| algorithm / key | 2 SHA256_RSA4096, testkey | 2 SHA256_RSA4096, testkey |
| auth / aux | 576 / 1280 | 576 / 1280 |
| rollback_index | 1 | 1 |
| flags / RIL | 0 / 0 | 0 / 0 |
| release | avbtool 1.1.0 | avbtool 1.2.0 |
| HASH `recovery` | image_size 22,249,472 | image_size 36,106,240, salt `7a1c3f55b2e94d0a8c6d1f2e3a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d`, digest `7ed2ea1c…` |
| AVBf 1.0 footer (last 64 B) | orig = voff = 22,249,472, vsz 2,112 | orig = voff = 36,106,240, vsz 2,112 |
| gap blob..end | zeros | zeros |

TWRP image generated by (README, reproducible byte-for-byte):
```
avbtool add_hash_footer --image recovery_twrp.img --partition_size 100663296 --partition_name recovery \
    --algorithm SHA256_RSA4096 --key testkey_rsa4096.pem --rollback_index 1 \
    --salt 7a1c3f55b2e94d0a8c6d1f2e3a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d
```
Top-level CHAIN `recovery` (ril 1, pk = testkey blob) verifies either image: key match, rollback 1 >= stored
loc-1 index 1, chained flags 0, HASH recovery matches.

### 1.5 Embedded vbmeta footers: stock boot vs current boot

Stock boot (`agents_out/_keycheck/boot_stock.img`, 67,108,864 B, sha256 `0b8dd5aa…`):
- header v2: kernel 11,394,799 B @0x00008000, ramdisk 809,598 B @0x01000000, second 0 @0x00f00000, tags 0x100,
  pagesize 4096, header_version 2, os_version field 0x1400014c (= 10.0.0 + patch 2020-12), header_size 1660,
  recovery_dtbo 0/0, dtb_size 512,494 @0x01f00000, cmdline §2.1, id `4d06b5b2…`.
- embedded vbmeta at 12,726,272 (704 B, sha256 `a9ee2cb1…`): AVB0 1.0, **algorithm 0 = NONE (unsigned)**, auth 0,
  aux 448, rollback 0, flags 0, RIL 0, release avbtool 1.1.0; HASH boot image_size 12,726,272 (same salt+digest as
  top) + 3 PROPERTY (boot.os_version "10", boot.security_patch "2020-12-01" x2).
- AVBf 1.0 footer in the last 64 B: original_image_size = vbmeta_offset = 12,726,272, vbmeta_size = 704.

Current boot (`newavb/boot_new.img`, 12,750,848 B, sha256 `8c596295…`): **no footer at all** (no AVB0/AVBf, zero
tail). For a HASH descriptor libavb hashes `sha256(salt || partition[0:image_size])` and never looks at a footer
(`avb_slot_verify.c:369-442`). The stock footer existed only because stock was built with `add_hash_footer`.

### 1.6 How `verifiedbootstate=green` is achieved with the testkey

1. ABL reads the main vbmeta from offset 0 of the `vbmeta` partition (no footer search for the main vbmeta —
   `avb_slot_verify.c:611-619`), checks `sha256(header||aux)` and the RSA-4096 signature.
2. Signing key is not the user key -> ABL calls `ValidateVbmetaPublicKey()` (AvbOps+0x28, `sub_AEB4`): memcmp of
   the 1,032-B pk blob against the built-in AOSP testkey blob (`byte_46D17`) -> trusted, **independent of lock state**
   (README "Why it works").
3. flags 0 -> libavb walks descriptors:
   - CHAIN recovery -> footer vbmeta at 36,106,240 (2,112 B): pk == chain pk (testkey blob) OK, rollback 1 >= 1 OK,
     flags 0 OK -> HASH recovery over 36,106,240 B OK;
   - CHAIN vbmeta_system -> no footer -> offset 0 (2,112 B): pk == Vsmart blob in descriptor OK, rollback
     1606780800 >= stored OK, flags 0 OK -> its HASHTREE descriptors (system, product) are loaded;
   - HASH boot -> sha256(salt_boot || boot[0:12,750,848]) == `3db3046b…` OK;
   - HASH dtbo OK; HASHTREE vendor loaded (dm-verity enforced later by first-stage init, veritymode=enforcing).
4. All checks pass with the lock still set -> bootloader passes `androidboot.verifiedbootstate=green`,
   `androidboot.veritymode=enforcing`, `androidboot.vbmeta.device_state=locked`,
   `androidboot.vbmeta.avb_version=1.0`, `androidboot.vbmeta.size=9024`, `androidboot.vbmeta.digest=2c1202ae…`.
5. `androidboot.vbmeta.digest` = sha256 over the concatenated loaded vbmeta blobs in load order (top, recovery
   chain, vbmeta_system chain). Host check: sha256(`0ae048a6…` || `ebf87129…` || `9789ef9a…`) =
   `2c1202aef448696189dbc58ea92a3a70d2b22c6e32838366784e63a5920d0715` == live `ro.boot.vbmeta.digest`
   (juniper_proc.txt, recovery_coldboot.log). History: stock `9d4be4df…`; TWRP ad055154 + stock top `daf90832…`;
   TWRP ad055154 + top_new `ae9556ac…`; TWRP bb96ba68 + top_new `2c1202ae…` = current.
6. Any mismatch (signature, pk, rollback, hash, chained flags) fails `avb_slot_verify` (allow_verification_error
   false at boot) -> red state, Android does not boot.

### 1.7 What must be recomputed when boot.img changes

| item | changes? | recompute |
|---|---|---|
| top vbmeta HASH `boot` | **yes** | `image_size = len(boot.img)` (file as written to the partition, no footer); `digest = sha256(salt_boot \|\| boot.img[0:image_size])`; salt stays `dc82a720…` (descriptor stays 184 B) |
| top vbmeta authentication | **yes** | `hash = sha256(header(256 B, hash+sig fields zeroed) \|\| aux block)`; `signature = RSA-4096 PKCS#1 v1.5 SHA-256` with `root/avb_unlock/testkey_rsa4096.pem`; layout unchanged (auth 576 = 32+512) |
| top vbmeta padding | yes (file only) | zeros to 65,536 B (not signed, not loaded) |
| `androidboot.vbmeta.digest` | **yes** | sha256(new_top_blob \|\| recovery_blob \|\| vbmeta_system_blob) — compute host-side, compare after boot |
| HASH `dtbo` | only if dtbo.img changes | image_size + sha256(salt_dtbo \|\| dtbo.img) |
| CHAIN recovery, CHAIN vbmeta_system, 6 PROPERTY, HASHTREE vendor | no | copied verbatim |
| vbmeta_system, recovery, rollback indices | no | top 0 / loc 0; recovery 1; vbmeta_system 1606780800 |
| boot's own footer | optional | not needed (HASH covers the file); if added (`add_hash_footer`, alg NONE, like stock), the top descriptor's image_size stays the **pre-footer** image length |

Proven in scratch: `python -I -X utf8 juniper_vbmeta.py --base refs/backup/vbmeta.img --key
root/avb_unlock/testkey_rsa4096.pem --boot agents_out/_keycheck/newavb/boot_new.img --out …` reproduces the live
`vbmeta_new.img` **byte-for-byte** (`d4f0e03a…`, blob `0ae048a6…`); with boot_stock.img + `--dtbo prebuilt/dtbo.img`
it reproduces stock `refs/backup/vbmeta.img` byte-for-byte (`8472f3ba…`).

---

## 2. New ROM build: boot.img assembly and AVB signing

### 2.1 Boot image header v2 — the juniper layout

Stock and current headers are identical except `ramdisk_size` / `id`:

| field | value |
|---|---|
| magic / header_version / header_size | "ANDROID!" / 2 / 1660 |
| kernel_size, kernel_addr | 11,394,799 (stock; R3-37 juniper-config build: 11,020,897 B), 0x00008000 |
| ramdisk_size, ramdisk_addr | 809,598 (stock), 833,898 (current), 0x01000000 |
| second_size, second_addr | 0, 0x00f00000 |
| tags_addr, page_size | 0x00000100, 4096 |
| os_version u32 | 0x1400014c = version 10.0.0 (10<<14) + patch 2020-12 (0x14c) |
| board name / extra_cmdline | "" / "" |
| cmdline | `console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 msm_rtb.filter=0x237 service_locator.enable=1 swiotlb=1 earlycon=msm_geni_serial,0x4a90000 loop.max_part=7 cgroup.memory=nokmem,nosocket buildvariant=user` |
| recovery_dtbo_size / offset | 0 / 0 |
| dtb_size, dtb_addr | **512,494**, 0x01f00000 |
| id[8] | sha1(kernel \|\| u32 len, ramdisk \|\| u32 len, u32 0, u32 0, dtb \|\| u32 len) — stock `4d06b5b2…`, current `ab30fbf6…` (formula confirmed) |

Layout (mkbootimg v2): `[4096 hdr][kernel||pad][ramdisk||pad][dtb||pad]`. Length = 4096 + align(kernel,4096) +
align(ramdisk,4096) + align(dtb,4096) = 12,726,272 (stock) / 12,750,848 (current: 4096+11,395,072+835,584+516,096).

Equivalent mkbootimg call (the build's `INTERNAL_KERNEL_CMDLINE` adds `buildvariant=...`; the Makefile adds
`--os_version`/`--os_patch_level` from PLATFORM_VERSION_LAST_STABLE / PLATFORM_SECURITY_PATCH):
```
mkbootimg --kernel out/.../Image.gz --ramdisk out/.../ramdisk.img --dtb out/.../dtb.img \
  --cmdline "<BOARD_KERNEL_CMDLINE>" \
  --base 0x00000000 --pagesize 4096 \
  --kernel_offset 0x00008000 --ramdisk_offset 0x01000000 --second_offset 0x00f00000 \
  --tags_offset 0x00000100 --dtb_offset 0x01f00000 \
  --header_version 2 --os_version 16.0.0 --os_patch_level 2026-12 \
  --output boot.img
```
(The offset defaults in AOSP mkbootimg.py are exactly these values; `--base 0` + them = stock addresses.)

### 2.2 BoardConfig.mk switches for the crDroid 16 juniper tree

Base: `device_tree_juniper/BoardConfig.mk`. Keep:
```
BOARD_BOOT_HEADER_VERSION := 2            # NOT 1 (r5x dev16 uses 1 + Image.gz-dtb -> wrong for juniper)
BOARD_KERNEL_BASE := 0x00000000
BOARD_KERNEL_PAGESIZE := 4096
BOARD_KERNEL_OFFSET := 0x00008000
BOARD_RAMDISK_OFFSET := 0x01000000
BOARD_KERNEL_TAGS_OFFSET := 0x00000100
BOARD_DTB_OFFSET := 0x01f00000
BOARD_MKBOOTIMG_ARGS := --ramdisk_offset $(BOARD_RAMDISK_OFFSET) --tags_offset $(BOARD_KERNEL_TAGS_OFFSET) \
    --dtb_offset $(BOARD_DTB_OFFSET) --header_version $(BOARD_BOOT_HEADER_VERSION)
BOARD_KERNEL_IMAGE_NAME := Image.gz        # NOT Image.gz-dtb: the dtb is the separate boot dtb section
BOARD_INCLUDE_DTB_IN_BOOTIMG := true
BOARD_PREBUILT_DTBIMAGE_DIR := $(DEVICE_PATH)/prebuilt/dtb     # sorted 00..08.dtb, concat 512,494 B
BOARD_KERNEL_SEPARATED_DTBO := true
BOARD_PREBUILT_DTBOIMAGE := $(DEVICE_PATH)/prebuilt/dtbo.img  # 117,968 B, dt_table 1 overlay
BOARD_BOOTIMAGE_PARTITION_SIZE := 67108864
BOARD_DTBOIMG_PARTITION_SIZE := 25165824
BOARD_RECOVERYIMAGE_PARTITION_SIZE := 100663296
BOARD_RAMDISK_USE_LZ4 := false             # CRITICAL, see 2.3
```
Build behaviour (AOSP Makefile, same knobs in 16): `mkbootimg ... --dtb $(INSTALLED_DTBIMAGE_TARGET) --cmdline
"$(INTERNAL_KERNEL_CMDLINE)" --base ... --pagesize ... --os_version ... --os_patch_level ... $(BOARD_MKBOOTIMG_ARGS)`
then `avbtool add_hash_footer --image boot.img --partition_size 67108864 --partition_name boot $(INTERNAL_AVB_BOOT_SIGNING_ARGS)
$(BOARD_AVB_BOOT_ADD_HASH_FOOTER_ARGS)`; without `BOARD_AVB_BOOT_KEY_PATH` the footer is unsigned (alg NONE) — as stock.
`buildvariant=$(TARGET_BUILD_VARIANT)` gets appended to the cmdline (stock: `buildvariant=user`); harmless.

### 2.3 Ramdisk: gzip, not lz4; Android 16 content; mkbootimg compat

- Stock kernel (`agents_out/_r3_phone/juniper_config.txt`, R3-19): `CONFIG_RD_GZIP=y`, `# CONFIG_RD_LZ4 is not set`.
  The kernel unpacks the boot ramdisk itself (initramfs); a non-gzip ramdisk fails with "junk in compressed archive"
  -> no init -> no boot.
- Android build: `BOARD_RAMDISK_USE_LZ4 := true` -> `lz4 -l -12 --favor-decSpeed` (legacy frame, magic 04 22 4d 18);
  default false -> minigzip `.gz` (build/make/core/Makefile:805-825, android-12.1). The r5x dev16 tree sets LZ4
  true — do **not** copy that unless `CONFIG_RD_LZ4=y` is added to the juniper kernel config and the kernel rebuilt
  (R3-37's juniper-config build does not set it). First bring-up: gzip.
- mkbootimg compatibility: v2 + separate `--dtb` is supported by the 12.1 `mkbootimg.py`
  (`/root/twrp/system/tools/mkbootimg/mkbootimg.py`: header_version <= 4; v2 writes dtb_size/dtb_addr at
  1648/1652 and includes the dtb in the id SHA1) and by current AOSP mkbootimg (same v2 path). `--os_version 16.0.0`,
  `--os_patch_level yyyy-mm[-dd]` formats accepted.
- Android 16 ramdisk content: first-stage init; `/init` is a **symlink** to `/system/bin/init` (ELF at
  system/bin/init); system-as-root (no /system tree in the ramdisk; system is a super logical partition). Standard
  since Android 11; seen in the 12.1 TWRP ramdisk too. Anything replacing `/init` must handle the symlink (§4.3).

### 2.4 DTB / dtbo — AVB and mkbootimg view (coordinated with R3-20)

- R3-20 stands: the stock boot dtb field is the plain concatenation of 9 FDTs
  `device_tree_juniper/prebuilt/dtb/00..08.dtb` = 512,494 B, sha256 `1fd9acf5…`, byte-identical to the stock boot
  dtb section. Index 7 (336,057 B) is the trinket base; the QRD hardware is the separate dtbo overlay
  (`prebuilt/dtbo.img`, 117,968 B, dt_table v0, 1 entry id 0 rev 0, 117,904 B payload; live `androidboot.dtbo_idx=0`,
  `androidboot.dtb_idx=7`).
- AVB/mkbootimg consequences: the dtb lives in boot.img's dtb section (header dtb_size + dtb_addr 0x01f00000) ->
  changing it only changes the `HASH "boot"` descriptor (§1.7). `mkbootimg --dtb <concat>` takes the blob as-is
  (does not parse FDTs). The dtbo partition is covered separately by `HASH "dtbo"`: with the stock
  `prebuilt/dtbo.img` the descriptor is unchanged (passing `--dtbo prebuilt/dtbo.img` to the patcher is a no-op:
  `vbmeta_dtbo_same.img` == stock `8472f3ba…`). If dtbo.img is rebuilt, recompute `HASH dtbo`
  (`image_size` = new length, digest = sha256(salt_dtbo || img)) — `juniper_vbmeta.py --dtbo` does it.
- If the source-built juniper DTB is adopted (R3-20 §5/§6.4): same 9-entry table shape with the juniper base at
  index 7 (or force dtb_idx), same msm-id/board-id so the overlay still applies; rebuild dtbo.img only if the
  overlay changes.
- Correction to R3-20 §6.2(a): "unlocking the bootloader and disabling vbmeta verification is required" is not
  true here — testkey-resigned boot + vbmeta gives green on the locked phone (live, README). R3-20's mkbootimg
  line is otherwise correct (its offsets are the mkbootimg defaults).

### 2.5 Signing a new boot.img — Route A (surgical top-vbmeta patch; proven, recommended)

1. Build `boot.img` (§2.1-2.3), length L, no footer.
2. Host patcher (same logic as `root/avb_unlock/build_boot_vbmeta.py`, generalised):
```
python -I -X utf8 agents_out/_r3_avbflow/juniper_vbmeta.py \
  --base refs/backup/vbmeta.img \
  --key  root/avb_unlock/testkey_rsa4096.pem \
  --boot out/boot.img [--dtbo device_tree_juniper/prebuilt/dtbo.img] \
  [--vbmeta-system-key agents_out/_r3_avbflow/testkey_pub.bin] \
  --out  out/vbmeta.img
```
It copies the stock top-vbmeta descriptor layout verbatim (CHAIN recovery, CHAIN vbmeta_system, PROPERTY,
HASH dtbo, HASHTREE vendor), replaces `HASH boot` with `image_size = len(boot.img)` and
`digest = sha256(salt_boot || boot.img)`, rebuilds header/aux, sets `hash = sha256(header || aux)`, signs
RSA-4096 PKCS#1 v1.5 SHA-256 with the testkey, zero-pads to 65,536, self-verifies, prints `ALL CHECKS PASSED`.
3. Cross-check with avbtool (WSL python3; Windows Python + Git OpenSSL fails): `avbtool verify_image --image
out/vbmeta.img --expected_chain_partition recovery:1:testkey_pub.bin --expected_chain_partition
vbmeta_system:2:<pk file>` in a staging dir containing `<partition_name>.img` files (`boot.img`, `dtbo.img`,
`recovery.img`, `vbmeta_system.img`, `vendor.img`). Dead-run result: `vbmeta: Successfully verified
SHA256_RSA4096 vbmeta struct`, both chains OK, boot and dtbo SHA-256 hashes OK (vendor hashtree failed only
because a zero dummy vendor.img was used). `testkey_pub.bin` = 1,032 B sha256 `7728e30f…` (avbtool extract_public_key);
the 520-B Vsmart blob is the tail of the stock CHAIN descriptor if a file is needed.
4. Patcher test evidence: `--boot boot_new.img` -> `d4f0e03a…` (= live vbmeta); `--boot boot_stock.img` -> stock
   `8472f3ba…`; `--dtbo prebuilt/dtbo.img` only -> stock; `--vbmeta-system-key testkey_pub.bin` -> `167bfdca…`
   (blob 5,312, aux 4,480) with `avbtool info_image` parsing it and verify_image chain OK.

### 2.6 Signing a new boot.img — Route B (avbtool-native; works, with caveats)

- `avbtool add_hash_footer` reproduces the stock boot footer shape (tested on boot_new.img):
```
avbtool add_hash_footer --image out/boot.img --partition_size 67108864 --partition_name boot \
  --algorithm NONE --salt dc82a720cbc96bbec9e2db88ee9cf9fdbc7125ec1cd38ffd1a54fac3b7d93c38 \
  --rollback_index 0 \
  --prop com.android.build.boot.os_version:<OS_VER> \
  --prop com.android.build.boot.security_patch:<YYYY-MM-DD> \
  --prop com.android.build.boot.security_patch:<YYYY-MM-DD>
```
Result for boot_new.img: 67,108,864 B, sha256 `dae95477…`; AVBf 1.0 footer at end with orig = voff = 12,750,848,
vsz = 704; vbmeta blob sha256 `5fda9092…`: AVB0 1.0, alg 0 NONE, auth 0, aux 448, rollback 0, flags 0, RIL 0,
release "avbtool 1.2.0" (stock 1.1.0); HASH boot image_size 12,750,848, same salt, digest `3db3046b…` + 3 PROPERTY
(pass security_patch twice — stock carries it twice). The `--algorithm NONE` footer mirrors stock; trust comes
from the top-level HASH descriptor.
- `avbtool make_vbmeta_image --include_descriptors_from_image …` is **not** a drop-in replacement for the stock
  vbmeta:
  - it re-includes the boot PROPERTY descriptors and reorders all descriptors (PROPERTY first, then HASH/HASHTREE
    sorted by name);
  - the two CHAIN descriptors must be re-added with `--chain_partition recovery:1:<pkfile> --chain_partition
    vbmeta_system:2:<pkfile>` (pk files in `avbtool extract_public_key` format);
  - the HASHTREE vendor descriptor needs an image that contains it (only WSL `/root/stock/vendor.img`, the
    610 MB extracted logical image, has it; `--include_descriptors_from_image refs/backup/vbmeta.img` would drag
    the old HASH boot/dtbo descriptors back in);
  - dead-run attempt produced 65,536 B with blob 5,056 B (`efbc28ee…`, file `5927d4a0…`), duplicate boot PROPERTY
    descriptors, reordered — plausible AVB (libavb does not care about order) but not byte-identical to stock;
  - flags if used: `--algorithm SHA256_RSA4096 --key testkey_rsa4096.pem --rollback_index 0 --flags 0`;
    `--padding_size 65536` (the partition is 65,536 B, not 8192).
- **Verdict**: Route A for boot/dtbo-only changes. make_vbmeta_image is what the ROM build does internally from
  consistently built images (§2.8) — don't hand-assemble it.

### 2.7 vbmeta_system, chain-key swap, flags — for the crDroid 16 system/product swap

When the ROM replaces system/product in super, stock vbmeta_system's HASHTREE descriptors no longer match ->
verification fails at boot (dm-verity). Options:

**Option 1 (keeps green; testkey chain swap — all pieces tested).**
1. Build `vbmeta_system.img` signed with testkey (tested with stock descriptors to prove the path):
```
avbtool make_vbmeta_image --output out/vbmeta_system.img \
  --algorithm SHA256_RSA4096 --key root/avb_unlock/testkey_rsa4096.pem \
  --rollback_index 1606780800 --flags 0 \
  --include_descriptors_from_image <new system/product images> \
  --padding_size 4096
```
Scratch result (`vbmeta_system_testkey.img`): 4,096 B, sha256 `23b1ade7…`, blob 2,880 B, aux 2,048, alg 2,
rollback 1606780800, flags 0, pk testkey; 6 PROPERTY + 2 HASHTREE preserved. For real use feed the new
system/product images; rollback_index stays >= 1606780800; flags MUST be 0.
2. Swap CHAIN `vbmeta_system` pk in top vbmeta from the 520-B Vsmart blob to the 1,032-B testkey blob and
   re-sign: `juniper_vbmeta.py ... --vbmeta-system-key testkey_pub.bin`. Result `vbmeta_testkeychain.img` 65,536 B
   sha256 `167bfdcaaef1bb81…`, blob 5,312 B (aux 4,480, desc 3,408 — the chain body grows 512 B); avbtool
   info_image parses; verify_image chain OK.
3. Flash vbmeta_system + vbmeta (+ boot) in one TWRP session. Expected `ro.boot.vbmeta.size` =
   len(top_blob) + 2112 + len(vsys_blob) (e.g. 5312 + 2112 + 2880 = 10,304); digest = sha256 of the three blobs.
4. If the ROM also replaces `vendor` (top-level HASHTREE vendor must be replaced, not just re-signed):
   `juniper_vbmeta.py` does not implement that yet — keep stock vendor in super (typical) or take the build's
   vbmeta (§2.8).

**Option 2 (flags-disabled, NOT recommended, untested).** `--flags 2` (VERIFICATION_DISABLED) or 3 (also
HASHTREE_DISABLED — the r5x dev16 tree uses `--flags 3`): libavb skips all descriptors and skips
`avb_append_options` (no androidboot.vbmeta.* cmdline, no dm-verity) — verifiedbootstate is no longer green, and
this locked ABL's behaviour with flags 2/3 is unproven. Keep **--flags 0**.

### 2.8 What the crDroid 16 build produces by itself / what to configure

- AOSP default AVB (android-12.1 Makefile ~line 3551): algorithm SHA256_RSA4096, key
  `external/avb/test/data/testkey_rsa4096.pem` — the same AOSP test key the stock top vbmeta already uses. A build
  with defaults yields testkey-signed vbmeta.img and (if configured) vbmeta_system.img.
- Recommended AVB block for the juniper crDroid 16 BoardConfig:
```
BOARD_AVB_ENABLE := true
BOARD_AVB_ALGORITHM := SHA256_RSA4096
BOARD_AVB_KEY_PATH := external/avb/test/data/testkey_rsa4096.pem
BOARD_AVB_MAKE_VBMETA_IMAGE_ARGS += --flags 0          # NOT --flags 3
BOARD_AVB_ROLLBACK_INDEX := 0
BOARD_AVB_VBMETA_SYSTEM := system product [system_ext]
BOARD_AVB_VBMETA_SYSTEM_KEY_PATH := external/avb/test/data/testkey_rsa4096.pem
BOARD_AVB_VBMETA_SYSTEM_ALGORITHM := SHA256_RSA4096
BOARD_AVB_VBMETA_SYSTEM_ROLLBACK_INDEX := 1606780800
BOARD_AVB_VBMETA_SYSTEM_ROLLBACK_INDEX_LOCATION := 2
# non-A/B: BOARD_AVB_RECOVERY_KEY_PATH / _ALGORITHM / _ROLLBACK_INDEX=1 / _ROLLBACK_INDEX_LOCATION=1
```
- Non-A/B consequence: with `TARGET_OTA_ALLOW_NON_AB=true` the generated top vbmeta has **no `CHAIN recovery`**
  descriptor. Either accept it (recovery not covered by the chain; TWRP still boots) or splice the 1,136-B CHAIN
  recovery descriptor back (it is descriptor #0 of the stock vbmeta) and re-sign. Verify what you get live.
- The generated top vbmeta's HASHTREE vendor descriptor comes from the built vendor image; if the ROM keeps the
  stock vendor partition this descriptor differs -> do not flash the build's vbmeta as-is unless you also flash the
  built vendor.img, or splice the stock vendor descriptor back in.
- When vbmeta_system is built by the ROM with testkey, its CHAIN pk in top (extracted from the same key) matches
  automatically; the remaining requirements are rollback >= 1606780800 and flags 0.

---

## 3. Flash runbook from TWRP (phone in TWRP, adb serial 1387a80d0013)

Scope: boot.img and/or vbmeta (optionally dtbo / vbmeta_system) changed. Recovery partition currently `bb96ba68…` (TWRP).
Host: `ADB="C:/Users/Ignat/Downloads/fffffffdf/platform-tools/adb.exe"` (MSYS_NO_PATHCONV=1), python `-I -X utf8`.

### 3.1 Host-side preparation

1. Build `boot.img` (§2). Record sha256(B) and L = length (multiple of 4096).
2. Produce `vbmeta.img` (Route A, §2.5). Record sha256(V) and blob length `blob = 256 + auth + aux` (script printout, e.g. 4800).
3. Compute the expected post-boot values:
   - `ro.boot.vbmeta.size` = blob + 2112 (recovery blob) + vsys_blob (2112 stock, or the new one);
   - `ro.boot.vbmeta.digest` = sha256(V_blob || rec_blob || vsys_blob) — e.g. for the current pair `2c1202ae…`.
     rec_blob = bytes 36,106,240..36,108,352 of `recovery_twrp.img`; vsys_blob = first 2,112 B of
     `refs/backup/vbmeta_system.img` (or the new vbmeta_system blob).
4. Self-verify: patcher `ALL CHECKS PASSED`; optional avbtool verify_image in WSL.
5. Sanity-check the boot header (3-line python): ANDROID!, header_version 2, header_size 1660, pagesize 4096,
   dtb_size 512,494 (or the new table), kernel/ramdisk sizes consistent with L, cmdline as expected.
6. Rollback images on the host: `refs/backup/vbmeta.img` (8472f3ba…), `_keycheck/boot_stock.img` (0b8dd5aa…),
   `_keycheck/recovery_stock.img` (d6c7fba9…), `_keycheck/recovery_twrp.img` (bb96ba68…),
   `_keycheck/newavb/boot_new.img` (8c596295…), `_keycheck/newavb/vbmeta_new.img` (d4f0e03a…).
7. Optional baseline readback before writing:
```
"$ADB" -s 1387a80d0013 shell 'dd if=/dev/block/by-name/boot bs=4096 count=3113 2>/dev/null | sha256sum; \
  dd if=/dev/block/by-name/vbmeta bs=4096 count=16 2>/dev/null | sha256sum; \
  dd if=/dev/block/by-name/recovery bs=4096 count=24576 2>/dev/null | sha256sum'
```
   expect boot prefix `8c596295…`, vbmeta `d4f0e03a…`, recovery `bb96ba68…`.

### 3.2 Push and verify on device

```
"$ADB" -s 1387a80d0013 push out/boot.img   /tmp/boot_new.img
"$ADB" -s 1387a80d0013 push out/vbmeta.img /tmp/vbmeta_new.img
"$ADB" -s 1387a80d0013 shell 'sha256sum /tmp/boot_new.img /tmp/vbmeta_new.img; ls -l /tmp/boot_new.img /tmp/vbmeta_new.img'
```
Device sha256 lines must equal the host values (TWRP has toybox sha256sum, dd, od).

### 3.3 Write (boot and vbmeta back-to-back in one shell; verify before rebooting)

```
"$ADB" -s 1387a80d0013 shell 'dd if=/tmp/boot_new.img of=/dev/block/by-name/boot bs=4096; sync; \
  dd if=/tmp/vbmeta_new.img of=/dev/block/by-name/vbmeta bs=4096; sync; \
  echo BOOT:;   dd if=/dev/block/by-name/boot   bs=4096 count=3113 2>/dev/null | sha256sum; \
  echo VBMETA:; dd if=/dev/block/by-name/vbmeta bs=4096 count=16   2>/dev/null | sha256sum'
```
- 12,750,848 = 3113 x 4096 exactly; vbmeta 65,536 = 16 x 4096. For a different L (always page-aligned) use
  `count=$((L/4096))`, or `head -c $L /dev/block/by-name/boot | sha256sum`.
- Expect readback = host sha256(boot.img), sha256(vbmeta.img).
- dtbo if changed: `dd if=/tmp/dtbo.img of=/dev/block/by-name/dtbo bs=4096; sync` (partition 25,165,824 = 6144
  pages; image 117,968 -> verify with `head -c 117968 /dev/block/by-name/dtbo | sha256sum`). vbmeta_system:
  `dd if=/tmp/vbmeta_system.img of=/dev/block/by-name/vbmeta_system bs=4096` (count=16, 65,536 B).
- Order: data partitions first (boot, dtbo...), vbmeta last, verify both immediately. Any single-part write
  leaves a mismatch window; TWRP recovery stays valid throughout (CHAIN recovery untouched), so it is repairable.
- dd with a shorter file leaves the partition tail untouched — harmless for boot (HASH covers only the first
  image_size bytes) and vbmeta (blob length from header). Do not write `vbmetabak`/`vbmeta_systembak` or offsets.

### 3.4 Before leaving TWRP: zero the BCB in misc (mandatory)

TWRP writes a bootloader message (boot-recovery/recovery) into `misc` at start; a cold boot would otherwise land
in recovery again.
```
"$ADB" -s 1387a80d0013 shell 'dd if=/dev/zero of=/dev/block/by-name/misc bs=4096 count=1; sync; \
  od -An -tx1 -N16 /dev/block/by-name/misc; sha256sum /dev/block/by-name/misc'
```
First 16 bytes all `00`; whole-misc sha256 `30e14955ebf1352266dc2ff8067e68104607e750abb9d3b36582b8af909fcb58`
(rest of the 1 MiB zeros). Zero exactly the first 4,096 bytes.

### 3.5 Reboot and post-boot verification

```
"$ADB" -s 1387a80d0013 reboot
# after boot:
"$ADB" -s 1387a80d0013 shell 'getprop ro.boot.verifiedbootstate; getprop ro.boot.flash.locked; \
  getprop ro.boot.vbmeta.device_state; getprop ro.boot.vbmeta.size; getprop ro.boot.vbmeta.digest; \
  getprop ro.boot.veritymode; getprop ro.boot.vbmeta.avb_version; getprop ro.boot.dtb_idx; getprop ro.boot.dtbo_idx'
```
Expect `green`, `1`, `locked`, `<blob+2112+2112>`, `<expected digest>`, `enforcing`, `1.0`, `7`, `0`.
If the wrapper is in the ramdisk: `adb shell dmesg | grep juniper_boot` (needs root; temp-root v4 is RAM-only and
must be re-run) -> `juniper_boot: BLKROSET recovery=1 ok`. On the next TWRP visit re-check the recovery partition
sha256 is still `bb96ba68…` while the booted system is the stock Android 10.

### 3.6 Pitfalls

- **NEVER `fastboot continue`**: burns per-boot sw-fuse #1 and kills keymaster (0x202/0x203) (README). Never use
  bootloader fastboot for flashing: locked (`flash.locked=1`), `fastboot flash`/`flashing`/`oem` refused.
- **Zero misc first 4 KiB before leaving TWRP** — otherwise cold boot loops to recovery (stock misc had
  `bootonce-bootloader` in its first bytes).
- Never flash a vbmeta that fails host verification (RSA signature/alg/key): a bad top vbmeta fails ABL
  verification -> red state (recovery also needs the top vbmeta). Route A self-verifies before writing.
- Rollback indices: top 0 (loc 0), recovery loc 1 = 1, vbmeta_system loc 2 = 1606780800 (floor; below ->
  ERROR_ROLLBACK_INDEX, `avb_slot_verify.c:836-845`). No top bump needed.
- Flags: top 0; chained vbmeta flags must be 0. Do not copy `--flags 3`.
- Salt: keep `dc82a720…` (boot), `cf0a49bb…` (dtbo); digest = sha256(salt || image).
- `vbmeta` partition is 65,536 B, not 8192; write 65,536-B files.
- Wipe: none for boot/vbmeta/dtbo-only changes. A ROM swap (new system/product/vendor + old Android 10 userdata)
  needs Format Data in TWRP (FBE / metadata encryption keys). Do not wipe for kernel-only updates.
- Do not flash super logical images in this runbook — that is the crDroid install phase and must go together with
  the matching vbmeta_system / vendor descriptors.

---

## 4. Kernel-only update options

### 4.1 AnyKernel3 for juniper — verdict

- AK3 (`anykernel.sh`: `dump_boot` -> `split_boot` -> replace kernel -> `repack_boot` with its shipped
  `mkbootimg` -> `flash_boot` dd to the boot partition) preserves the existing ramdisk and cmdline and does **not**
  touch vbmeta. On juniper that breaks AVB: new boot bytes, old `HASH "boot"` -> next boot fails verification
  (red state; recovery chain still OK, TWRP still boots).
- AK3 repack checks if ever used: header v2 + `dtb` section must be passed (`--dtb`); the zip's mkbootimg must be
  v2-capable (modern AOSP is); dtb must come from the "before" boot image. Not verified here.
- **Verdict: stock AK3 cannot preserve AVB.** Options:
  1. **Recommended**: host-side pair — build boot.img with the new kernel (same ramdisk/dtb/cmdline), run
     `juniper_vbmeta.py` -> (boot.img, vbmeta.img), flash both via the §3 runbook.
  2. **Custom flashable zip**: modify `anykernel.sh` (or a small update-binary zip) so that after `flash_boot` it
     also dd's a **pre-built `vbmeta.img`** shipped in the zip (built on the host together with the kernel so
     `HASH boot` matches), then zeroes misc. Signing must not be done on-device (no OpenSSL/RSA in TWRP).
  3. Never let AK3 write boot without vbmeta.

### 4.2 `fastboot flash boot` vs TWRP dd; fastbootd

- Bootloader fastboot: **not usable** — locked, flashing refused; plus the `fastboot continue` hazard.
- **fastbootd** (userspace fastboot inside TWRP): the current TWRP ramdisk contains `system/bin/fastbootd` and
  its init.rc service; TWRP sets `TW_FASTBOOT_MODE=1` because `PRODUCT_USE_DYNAMIC_PARTITIONS := true` (Reboot ->
  Fastboot). In this TWRP tree `GetDeviceLockStatus()` returns `false` unconditionally
  (`/root/twrp/system/core/fastboot/device/utility.cpp:206`), so the `Flashing is not allowed on locked devices`
  check in `FlashHandler` (commands.cpp:547-549) would not fire; `fastboot flash boot`/`vbmeta` would write the same block devices.
  **Not tested on juniper**; needs fastboot-mode USB drivers on the host, and has the same "write both or break
  the pair" issue. It is a transport alternative, not a risk reduction: TWRP adb + dd is proven and gives direct
  sha256 readback. Use TWRP dd.

### 4.3 What to keep in boot: first-stage wrapper vs Android 16 ramdisk

- **Current boot's first stage** (`root/avb_unlock/boot_init_wrapper.c`, 40,896 B static aarch64 musl, sha
  `ec7b4f0e…`): stock Android 10 `/init` renamed `/init.real`; `/init` = wrapper. Wrapper forks a watcher (kernel
  domain, pre-SELinux policy) that opens the recovery block device (by-name / sysfs PARTNAME=recovery + mknod),
  issues `BLKROSET(1)` (~1.5 s uptime), logs `juniper_boot: BLKROSET recovery=1 ok` to /dev/kmsg; parent
  `execv("/init.real")`. Must NOT pre-create `/dev/kmsg` etc. (FirstStageMain CHECKCALL mknod -> LOG(FATAL) on
  EEXIST). Purpose: make the stock Android 10 `install-recovery.sh` (`flash_recovery`, applypatch from
  /system/recovery-from-boot.p) fail EPERM so TWRP is not replaced by stock recovery.
- **Android 16 ramdisk**: `/init` is a symlink to `/system/bin/init`. To keep the wrapper: replace the symlink
  with the wrapper and `execv("/system/bin/init")` (current binary hard-codes `/init.real`; build a variant or
  rename `/system/bin/init` -> `/system/bin/init.real` and exec that). Untested with Android 16 init.
- **Needed with crDroid 16?** The original threat (`/system/bin/install-recovery.sh` of the Android 10 system) is
  gone once /system is crDroid 16. But a Lineage/crDroid non-A/B mechanism can still overwrite recovery: inheriting
  `$(SRC_TARGET_DIR)/product/non_ab_device.mk` installs applypatch's `vendor_flash_recovery.rc`, which runs
  install-recovery.sh and writes `/vendor/etc/recovery.img` over recovery on first boot (measured on A30s, R3-01;
  R3-26 §2.2). Check the juniper crDroid 16 product tree for `vendor_flash_recovery.rc` / `recovery.img` /
  `persist.vendor.recovery_update`; drop the include or keep an adapted wrapper (same BLKROSET trick, independent
  of Android version).
- **Recommendation**: first bring-up boot = the build's own Android 16 ramdisk, no wrapper; after the first boots
  verify from TWRP that the recovery partition is still `bb96ba68…`; if not, add the adapted wrapper or remove the
  vendor_flash_recovery source. Keep `boot_new.img` as the rollback boot for the stock Android 10.
- The wrapper is AVB-neutral: just ramdisk bytes -> covered by `HASH "boot"`.

---

## 5. Verification checklist and rollback plan

### 5.1 Checklist

**Host, before push**
- [ ] boot header: `ANDROID!`, header_version 2, header_size 1660, pagesize 4096, kernel/ramdisk/dtb sizes vs L; cmdline as intended.
- [ ] ramdisk magic gzip `1f 8b` (not lz4 `04 22 4d 18` unless `CONFIG_RD_LZ4=y` added).
- [ ] patcher prints `ALL CHECKS PASSED`; vbmeta file 65,536 B; blob = 256+auth+aux <= 65,536.
- [ ] optional WSL avbtool verify_image: `vbmeta: Successfully verified SHA256_RSA4096 vbmeta struct` + descriptors OK.
- [ ] expected digest = sha256(top_blob || rec_blob || vsys_blob); expected size = sum of blob lengths.
- [ ] sha256(boot.img), sha256(vbmeta.img) recorded; rollback images on host.

**TWRP, during flash**
- [ ] `adb devices` -> 1387a80d0013 recovery; `adb shell id` -> uid=0.
- [ ] device-side sha256sum of /tmp files == host sha256.
- [ ] dd rc=0; readback boot prefix (count=3113) == sha256(boot.img); vbmeta (count=16) == sha256(vbmeta.img);
      dtbo / vbmeta_system readback if changed.
- [ ] misc first 4096 B zero; `od` all 00; misc sha256 `30e14955…fcb58`.
- [ ] recovery untouched: prefix sha256 `bb96ba68…` (optional readback).

**After reboot (Android)**
- [ ] `ro.boot.verifiedbootstate=green`
- [ ] `ro.boot.flash.locked=1`, `ro.boot.vbmeta.device_state=locked`
- [ ] `ro.boot.vbmeta.size` == expected; `ro.boot.vbmeta.digest` == expected (proves the exact blobs are loaded)
- [ ] `ro.boot.veritymode=enforcing`; `ro.boot.vbmeta.avb_version=1.0`
- [ ] `ro.boot.dtb_idx=7`, `ro.boot.dtbo_idx=0` (if DT untouched)
- [ ] `sys.boot_completed=1`, no corrupt/red screen; `dmesg | grep juniper_boot` -> BLKROSET ok (wrapper boot)
- [ ] next TWRP visit: recovery sha256 still `bb96ba68…`

### 5.2 Rollback assets (host)

| state | file | sha256 | bytes |
|---|---|---|---|
| stock boot | `agents_out/_keycheck/boot_stock.img` | `0b8dd5aae0ae76c7ac8736cec0c6b6ad654b5cfec76b7f49887f1fc116c61ea6` | 67,108,864 |
| stock vbmeta | `refs/backup/vbmeta.img` | `8472f3bad05f95ae0385fa1b4654eee67fd403fbaa50bbd5ceb1d2db110e3a01` | 65,536 |
| stock recovery | `agents_out/_keycheck/recovery_stock.img` | `d6c7fba911e9ddd1d710c551c937104669acffad15a1e2fc3b395d29861444ad` | 100,663,296 |
| stock vbmeta_system | `refs/backup/vbmeta_system.img` | `9a66263fb8526044aeb30e58e236fc6402afda44377d8bc298d72faa575603fd` | 65,536 |
| stock dtbo | `device_tree_juniper/prebuilt/dtbo.img` (== refs backup) | `79b1fa6a…` (first 16) | 117,968 |
| testkey TWRP recovery | `agents_out/_keycheck/recovery_twrp.img` | `bb96ba684063dfba017096c69c793fb336116cc16615cdde966b1df825ff40d7` | 100,663,296 |
| wrapper boot (live) | `agents_out/_keycheck/newavb/boot_new.img` | `8c5962951651d35fc481d9c521f4337d9d23aded2bf2e1e90d7b706d5371358d` | 12,750,848 |
| wrapper vbmeta (live) | `agents_out/_keycheck/newavb/vbmeta_new.img` | `d4f0e03a6421c8af460e0379df4c0a71c65d9bcb8ec2532b3ef914f9d9d19731` | 65,536 |
| misc (zero BCB) | first 4 KiB zeros | `30e14955ebf1352266dc2ff8067e68104607e750abb9d3b36582b8af909fcb58` | 1,048,576 |

(Phone `/data/local/tmp` also had copies per README; host copies are authoritative.)

### 5.3 Rollback procedures

All from TWRP (`adb shell` root): push to /tmp, sha256 check, dd, zero misc, reboot.

A. **Back to the known-good live state (stock Android 10 + TWRP + wrapper):** boot_new.img -> boot; vbmeta_new.img ->
   vbmeta; recovery_twrp.img -> recovery (if needed); zero misc; `adb reboot`. Expect digest `2c1202ae…`, green.
B. **Back to fully stock:** boot_stock.img -> boot; stock vbmeta -> vbmeta; recovery_stock.img -> recovery; stock
   vbmeta_system -> vbmeta_system (if it was changed); zero misc; reboot. Expect stock digest `9d4be4df…`, green.
C. **After a failed crDroid attempt:** use A or B (if super logical partitions were replaced, restore stock
   system/product/vendor via the super restore path, outside this runbook, and stock vbmeta_system).
D. **Recovery entry after a bad boot:** hardware key combo to recovery. TWRP's CHAIN recovery is unchanged by
   boot/vbmeta HASH edits and its footer is still testkey-signed, so it stays bootable while the top vbmeta is
   valid (testkey signature) — go to TWRP and restore.
E. **Failure matrix**

| symptom | likely cause | fix |
|---|---|---|
| red screen / "device is corrupt", no boot | top vbmeta signature/alg/key wrong, HASH boot/dtbo mismatch, rollback error | TWRP -> restore pair (A/B) |
| boots but `verifiedbootstate=orange` | flags 2/3 set (verification disabled) or non-green state | reflash a flags-0 build |
| black screen / kernel hang but digest matches | kernel/DTB/ramdisk issue (AVB passed) | restore boot or fix kernel |
| boot loops to recovery | misc BCB not zeroed | zero misc first 4 KiB in TWRP |
| Android boots, recovery became stock | wrapper not running / install-recovery ran | reflash TWRP; fix wrapper or non_ab include |
| keymaster broken (0x202/0x203) | `fastboot continue` was used | avoid |

---

## Appendix — scratch artifacts (`agents_out/_r3_avbflow/`)

- `juniper_vbmeta.py` — surgical top-vbmeta patcher (boot/dtbo HASH, chain pk swap, re-sign, self-verify).
  CLI: `--base --key --boot [--dtbo] [--vbmeta-system-key] --out`. Proven byte-exact vs live `vbmeta_new.img`
  (`d4f0e03a…`) and stock (`8472f3ba…`).
- `dump_desc.py` — AVB descriptor dumper (stock top, live top, vbmeta_system, boot_stock footer; output quoted in §1).
- `testkey_pub.bin` — AOSP testkey public blob, 1,032 B, sha256 `7728e30f…`.
- `vbmeta_repro.img` (== vbmeta_new), `vbmeta_dtbo_same.img` (== stock vbmeta), `vbmeta_testkeychain.img`
  (`167bfdca…`, blob 5,312: CHAIN vbmeta_system pk -> testkey), `vbmeta_system_testkey.img` (`23b1ade7…`, 4,096 B,
  testkey-signed vbmeta_system from stock descriptors, rollback 1606780800).
- `t1/` — dead-run avbtool cross-checks: `testboot.img` (== boot_new), `testboot_signed.img` (add_hash_footer NONE,
  67,108,864 B, `dae95477…`, footer blob `5fda9092…`), `vbmeta_avbtool.img` (make_vbmeta_image attempt, file
  `5927d4a0…`, blob `efbc28ee…`, duplicate props / reordered), `vbmeta_ref.img` (== stock), `boot_footer_vbmeta.bin`,
  `avbtool` (1.2.0 copy).
- Host recomputations: live digest sha256(`0ae048a6…`||`ebf87129…`||`9789ef9a…`) = `2c1202ae…`;
  sha256(salt_boot||boot_new.img) = `3db3046b…`; sha256(salt_dtbo||dtbo.img) = `791769bc…`; boot header fields;
  footer parses; blob hashes.
