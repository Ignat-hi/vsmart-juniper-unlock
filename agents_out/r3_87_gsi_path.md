# R3-87 (replacement for R3-29/R3-74) — GSI / Treble path for Vsmart Joy 4 `juniper` (SM6125)

Status: final, 2026-12-21. Host-only desk research (phone is stuck in failed-boot state, no adb — nothing was
flashed and nothing was run against the phone as part of this task).

## 1. Verdict (go / no-go)

**Conditional GO for a proof-of-concept GSI only. NO-GO as a daily driver right now.**

The Treble / stock-vendor + GSI route is *feasible* and the sizes *do* fit, but three things stand between
"idea" and "booted":

1. **Phone state (blocker 0).** The device is in failed-boot after the k37 kernel test (no adb, no USB
   enumeration). Nothing GSI-related can start until it is brought back manually: key combo to fastboot
   (Vol Down + Power) → raw-USB `reboot-recovery` → in TWRP dd `/data/local/tmp/boot_new.img` (`8c596295…`) and
   `/data/local/tmp/vbmeta_new.img` (`d4f0e03a…`) back to `by-name` boot/vbmeta, zero misc 4 KiB, reboot.
2. **AVB (blocker 1, the real work item).** Stock chained `vbmeta_system` (Vsmart RSA-2048) carries HASHTREE
   descriptors for `system` (image_size 1,807,282,176, root `590d5e1d…`) and `product` (930,607,104, root
   `6f247e79…`). Stock Android 10 first-stage init, on a locked bootloader (`allow_verification_error=false`),
   calls `AvbHandle::Open()` → `SetUpAvbHashtree()` and needs a matching HASHTREE descriptor for `/system`;
   with the stock descriptor a GSI `/system` fails dm-verity / mount and boot stops at
   "Failed to mount required partitions early". So a plain GSI flash over the stock `vbmeta_system` does not
   boot. Fix (pieces already tested in R3-23): re-sign `vbmeta_system` with the testkey, carrying the 6 stock
   PROPERTY descriptors + stock product HASHTREE + a **new HASHTREE for the GSI system**, rollback_index
   1606780800, flags 0; and swap the CHAIN `vbmeta_system` pk in the top vbmeta to the testkey blob
   (`juniper_vbmeta.py --vbmeta-system-key`, reusing the live top that already hashes `boot_new`). This keeps
   verified-boot state **green**. The alternative (top vbmeta `--flags 2`, verification disabled) is *unproven*
   on this locked ABL and is not recommended.
3. **Space vs `product` (blocker 2, avoidable for the PoC).** A16 Google GSI vanilla and TrebleDroid A16 fit
   in the stock layout with *all* stock logical partitions kept (≤ 2,894,454,784 B max system; the preferred
   images are ~1.95 GB). Only the bigger builds (Google GMS, crDroid 12.12/13.1) need `csc` (always safe to
   delete) or `product` (safe only if the GSI ships `skip_mount.cfg` listing `/product` — verified that AOSP
   GSI builds do, see §6; must be confirmed inside the actual image before deleting product).

**Recommended PoC pick:** TrebleDroid `ci-20250617` `system-td-arm64-vanilla-old.img.xz` (Android 16.0.0_r1,
VNDK 28/29 only — built for old vendors; raw `system.img` 1,954,988,032 B) or Google `aosp_arm64-exp-BP2A`
(1,958,629,376 B). Both fit without deleting anything, so blocker 2 is not exercised in the PoC.

**Position in the roadmap:** the GSI is a *stepping stone* (proves stock-vendor-blob compatibility, FBE,
telephony/audio/camera behaviour under a newer framework while keeping the stock vendor partition and the
stock kernel) before the real crDroid 16 build, which ships its own vbmeta/vbmeta_system/fstab and bypasses
this AVB surgery completely.

## 2. Device facts (from local evidence)

- SoC SM6125 (Snapdragon 665). Stock Android 10 (A5 = base of record; `V441A_OPN_U_B8_210521` exists but is
  not used, R3-39). `ro.build.version.sdk=29`, `ro.vndk.version=29`, `ro.treble.enabled=true`,
  `ro.product.first_api_level=29`, `ro.boot.dynamic_partitions=true`.
- **A-only** (no `_a/_b` slot suffixes), non-retrofit dynamic partitions, separate recovery partition.
  System-as-root (launched with Android 10 → `b` / `ab` / SAR GSIs are the correct flavor; the deprecated
  `a` / "A-only = system-as-system" flavor is *not*).
- Treble compliance: stock `system/system/etc/ld.config.29.txt`, `[vendor]` section has
  `namespace.default.isolated = true` → per Google's GSI doc, fully VNDK-compliant → newer-OS GSIs allowed.
- **Stock fstab** (`E:/wsl/stock/tree/vendor/etc/fstab.qcom`):
  - `system … avb=vbmeta_system,logical,first_stage_mount,avb_keys=/avb/q-gsi.avbpubkey:/avb/r-gsi.avbpubkey:/avb/s-gsi.avbpubkey`
  - `product … avb=vbmeta_system,logical,first_stage_mount`
  - `vendor … avb,logical,first_stage_mount`
  - `csc … logical` (no `first_stage_mount` → second-stage, non-fatal if the partition is missing)
  - `/data f2fs fileencryption=ice,wrappedkey` (FBE v1, ICE + wrappedkey, no metadata encryption)
  - Stock boot ramdisk (`agents_out/_keycheck/ramdisk_stock/`) has `fstab.qcom` but **no `/avb/*.avbpubkey`**
    files, so the `avb_keys=` fallback path is moot; the `avb` flag selects the vbmeta route.
- **AVB chain (stock / live):**
  - Top `vbmeta` 65,536 B, sha256 `8472f3ba…` (stock; testkey RSA-4096, rollback 0, flags 0): CHAIN `recovery`
    (ril 1, testkey), CHAIN `vbmeta_system` (ril 2, Vsmart RSA-2048 pk sha256 `22de3994…`), 6× PROPERTY,
    HASH `boot`, HASH `dtbo`, HASHTREE `vendor`.
  - Chained `vbmeta_system` 65,536 B, sha256 `9a66263f…` (RSA-2048, rollback 1606780800, flags 0, blob
    2,112 B): 6× PROPERTY + HASHTREE `system` (1,807,282,176, root `590d5e1d…`) + HASHTREE `product`
    (930,607,104, root `6f247e79…`).
  - Live top vbmeta `d4f0e03a…` = stock top re-signed by testkey with HASH `boot` updated for `boot_new`
    (`8c596295…`, 12,750,848 B, ramdisk `/init` = wrapper, kernel stock). Live `ro.boot.verifiedbootstate=green`,
    `flash.locked=1`. Live `vbmeta_system` is still stock.
- **TWRP 3.7.1_12 (testkey-signed, latest signed image `ed3580d5…` with MTP fix; unsigned `087fd438…`)**:
  FBE decrypt works (R3-64). Ramdisk contains `fastbootd`, `avbctl`, `dd`, toybox, `simg2img`, `resize2fs`,
  `make_f2fs`, `e2fsck`; **no lptools/lpdump**.
- **fastbootd in TWRP**: `/system/bin/fastbootd` is in the recovery ramdisk
  (`/root/twrp/out/target/product/juniper/recovery/root/system/bin/fastbootd`); service in
  `system/etc/init/hw/init.rc` (disabled), started via `on property:sys.usb.config=fastboot` (TWRP Reboot menu
  "Fastboot" path in `gui/action.cpp:2266`, `startupArgs.cpp:51`), USB id **18d1:4ee0**, function
  `ffs.fastboot`. `GetDeviceLockStatus()` in `system/core/fastboot/device/utility.cpp:206-208` returns **false
  unconditionally** → flash / create / delete / resize-logical-partition / update-super / gsi are all allowed
  on this locked bootloader.
- **Host raw-USB fastboot**: WinUSB is bound to the *bootloader* fastboot PID 18d1:d00d
  (`root/tools/fastboot_rawusb.py`, `fastboot_live.py`, both fixed to d00d, no logical-partition commands).
  fastbootd PID 18d1:4ee0 has no driver binding yet and no support in those scripts.
- **Super geometry** (`device_tree_extracted/partitions/super_lp_metadata.txt`; `lpdump.txt` is empty — the
  stock shell's `lpdump` failed to reach the service, the metadata dump is the authoritative data):
  block device 4,831,838,208 B (9,437,184 sectors), group `qti_dynamic_partitions` max 4,827,643,904 B,
  metadata_max 65536, 2 metadata slots, logical_block_size 4096, alignment 524288.
  Partitions: `system` 1,836,347,392 (3 extents) · `product` 945,614,848 · `csc` 367,349,760 · `vendor`
  620,224,512 → sum 3,769,536,512 B; used extents end 7,371,760 sectors = 3,774,341,120 B.
- Rollback assets on phone `/data/local/tmp`: `boot_new.img` `8c596295…`, `vbmeta_new.img` `d4f0e03a…`,
  `boot_stock.img` `0b8dd5aa…`, `vbmeta_stock.img` `8472f3ba…`, `recovery_stock.img` `d6c7fba9…`,
  `recovery_twrp.img`. Stock logical images on host (WSL): `/root/stock/{system,product,csc,vendor}.img`
  (1,836,347,392 / 945,614,848 / 367,349,760 / 620,224,512 B). `refs/backup/vbmeta_system.img` = stock
  `9a66263f…`.

## 3. GSI candidates

Raw `system.img` sizes were measured without a full download — from the xz stream index / zip central
directory (`agents_out/_r3_gsi/zip_peek.py`, HTTP range requests). All are ext4 (Google GSI doc: GSI uses
ext4). Flavor note: on this device (Android 10, dynamic partitions, system-as-root) the phh/TrebleDroid
"`ab`"/`b` (SAR) images are the right ones; AndyYan's README defines `a` = "A-only, i.e. system-as-system
(deprecated)", `b` = "AB, i.e. system-as-root" — slot count is irrelevant here.

| # | Source / release | Asset (name, compressed size) | Raw `system.img` (uncompressed) | Flavor / notes |
|---|---|---|---|---|
| 1 | Google AOSP 16 stable, BP2A.250605.031.A3 | `aosp_arm64-exp-BP2A.250605.031.A3-82277143.zip` 915,606,688 B | **1,958,629,376** | vanilla arm64; zip also has `vbmeta.img` (4,096 B), `build.prop` |
| 2 | Google AOSP 16 GMS | `gsi_gms_arm64-exp-BP2A.250605.031.A3-38e52cb0.zip` 1,631,661,026 B | **3,360,964,608** | GMS arm64; needs `product` deleted |
| 3 | TrebleDroid `ci-20250617` (android_16.0.0_r1) | `system-td-arm64-vanilla-old.img.xz` 707,029,996 B | **1,954,988,032** | **best match**: release notes say `-old` = "only contains vndk 28/29, to reduce size for those old devices"; stock vendor is VNDK 29 |
| 4 | TrebleDroid `ci-20250617` | `system-td-arm64-vanilla.img.xz` 774,420,196 B | **2,211,401,728** | full VNDK set, fits |
| 5 | TrebleDroid `ci-20250415` (android_15.0.0_r26) | `system-td-arm64-ab-vanilla.img.xz` 753,229,200 B | **2,147,311,616** | A15; older release (April 2025 assets still carry the `-ab` suffix; June 2025 dropped it) |
| 6 | Doze-off `crdroid_gsi_treble` crDroid 12.12 (A16 QPR2, 2026-09-22) | `crDroid-12.12-GSI_treble_arm64-ab-VANILLA-20260922.img.xz` 974,151,100 B | **2,934,730,752** | arm64-ab; VANILLA; exceeds stock max by 40,275,968 B |
| 7 | Doze-off crDroid 12.12 | `…-GAPPS-20260922.img.xz` 1,166,993,320 B | **3,230,326,784** | needs csc (31.5 MB headroom, tight) or product deleted |
| 8 | Doze-off crDroid 13.1 (A17 QPR0, 2026-12-02) | `crDroid-13.1-GSI_treble_arm64-ab-VANILLA-20261202.img.xz` 957,622,288 B | **3,120,615,424** | needs csc or product deleted |
| 9 | naz664 `crDroid_gsi` v2025.03.08 | `crDroid-10.13-arm64_bvN-Unofficial.img.xz` 979,735,120 B | **2,874,834,944** | fits stock by only 19,619,840 B (tight); older crDroid 10.13 |
| 10 | AndyYan LineageOS GSI (SourceForge `andyyan-gsi`) | dirs seen in RSS: `lineage-20-td` (A13), `lineage-21-pre-qpr2-td` (A14), `lineage-21-pre-qpr2-light`, `lineage-pure-userdebug` (lineage-23.2-20260210, lineage-24.0-20261107 `gsi_arm64`), `aosp-pure-userdebug` (A17 CP4A, A16 CP2A, BP4A) | **unknown** (SourceForge range probes / files page blocked: 403/"no") | sizes unknown; RSS shows **no lineage-22/23-td dir** — LineageOS 22/23 only exist there as `lineage-pure-userdebug` 23.2/24.0; naming per README `{arm|a64|arm64}_{a|b}{v|g}{N|S}-{signed|vndklite|personal}` |

Not measured / not relevant: Doze-off MICROG builds (compressed 1,061,804,316 / 1,142,727,496 B), crDroid 13.1
GAPPS (1,263,244,696 B), naz664 `a64_bvN` (arm32_binder64, 779,310,104 B), TrebleDroid
`arm32_binder64-vanilla-old` (547,613,784 B), Google GMS variant of TrebleDroid (n/a).

Notes:
- "LineageOS 22/23 GSI" in the original brief: LineageOS does not ship official GSIs. Community builds are
  AndyYan's (SourceForge) — sizes could not be measured here; treat as an unquantified fallback.
- crDroid A16/A17 community GSIs (Doze-off) are the only "crDroid GSI" option and are *not* the crDroid 16
  device build (that one is a separate full-ROM milestone).

## 4. Layout / size fit in super

Source: `device_tree_extracted/partitions/super_lp_metadata.txt` (the `lpdump.txt` file is empty — the stock
`lpdump` could not reach the service; the metadata dump is authoritative).

- super block device: **4,831,838,208 B** (9,437,184 × 512); group `qti_dynamic_partitions` maximum:
  **4,827,643,904 B**; `first_logical_sector=2048` (1 MiB); alignment 524,288 B; 2 metadata slots × 64 KiB.
- partitions (all in `qti_dynamic_partitions`): `system` 1,836,347,392 · `product` 945,614,848 · `csc`
  367,349,760 · `vendor` 620,224,512 → **sum 3,769,536,512 B**; used extents end 7,371,760 sectors =
  3,774,341,120 B.
- free inside the group: 4,827,643,904 − 3,769,536,512 = **1,058,107,392 B** (258,327 × 4096).

`fastbootd` `ResizePartitionHandler` → `MetadataBuilder::ResizePartition` → `ValidatePartitionSizeChange`
(`/root/twrp/system/core/fs_mgr/liblp/builder.cpp:648`): a grow is refused when
`TotalSizeOfGroup + space_needed > group->maximum_size()` (only if max > 0 — which it is here), and
`GrowPartition` only allocates from the super block device's free regions (aligned, can use multiple extents).
So the cap on `system` is the group max minus the other partitions still in the group:

| layout | max `system` size | headroom vs 1,958,629,376 (AOSP 16 vanilla) |
|---|---|---|
| stock: product + csc + vendor kept | **2,894,454,784** | 935,825,408 |
| delete `csc` (always safe, see §6) | **3,261,804,544** | 1,303,174,000+ |
| delete `product` (needs GSI `skip_mount.cfg`, §6) | **3,840,069,632** | 1,881,440,256 |
| delete `product` + `csc` | **4,207,419,392** | 2,248,790,016 |

These maxima assume the freed sectors are fully usable; alignment/extent fragmentation eats a little (the
stock layout has small gaps: 392 sectors, 152 sectors and 6,984 sectors between extents; only the 6,984-sector
gap can hold aligned extents, ~6 × 512 KiB). **Treat the caps as upper bounds and keep ≥ 8–16 MiB slack**;
a 4,096 B-multiple size is required (logical block size 4096).

Fit of each candidate (§3) against the four layouts (headroom in MB, `—` = does not fit):

| Candidate raw size | stock 2,894,454,784 | +del csc 3,261,804,544 | +del product 3,840,069,632 | +del product+csc 4,207,419,392 |
|---|---|---|---|---|
| 1,958,629,376 (AOSP 16 vanilla) | 935.8 | 1,303.2 | 1,881.4 | 2,248.8 |
| 1,954,988,032 (TD 16 vanilla-old) | 939.5 | 1,306.8 | 1,885.1 | 2,252.4 |
| 2,211,401,728 (TD 16 vanilla) | 683.1 | 1,050.4 | 1,628.7 | 1,996.0 |
| 2,147,311,616 (TD 15 ab vanilla) | 747.1 | 1,114.5 | 1,692.8 | 2,060.1 |
| 2,874,834,944 (naz664 crDroid 10.13 bvN) | 19.6 (tight) | 387.0 | 965.2 | 1,332.6 |
| 2,934,730,752 (Doze-off crDroid 12.12 VANILLA) | — (−40.3) | 327.1 | 905.3 | 1,272.7 |
| 3,120,615,424 (Doze-off crDroid 13.1 VANILLA) | — (−226.2) | 141.2 | 719.5 | 1,086.8 |
| 3,230,326,784 (Doze-off crDroid 12.12 GAPPS) | — (−335.9) | 31.5 (tight) | 609.7 | 977.1 |
| 3,360,964,608 (Google AOSP 16 GMS) | — (−466.5) | — (−99.2) | 479.1 | 846.5 |

**AVB overhead.** With Route A (dm-verity kept, §6) the flashed `system` image is the GSI image **plus** an AVB
hashtree + footer, and the logical partition must be sized to that padded image. Overhead ≈ image_size/128
(32-byte SHA-256 per 4 KiB block, ~0.78 %) + 64 KiB footer, i.e. ~16 MB for a 2 GB image. Example: TD
`vanilla-old` 1,954,988,032 → ~1,970,884,000 B, still far below 2,894,454,784. Use
`avbtool calc_max_image_size --partition_size <P>` to confirm a chosen P fits before `add_hashtree_footer`.
Reserve the slack because `GrowPartition` must place the extra extents in the fragmented free regions.

## 5. Flashing paths (fastbootd / TWRP / dd)

### Path A — TWRP → fastbootd (the only sane way to write logical partitions). PRIMARY.

TWRP 12.1 for juniper contains `fastbootd` and starts it on `sys.usb.config=fastboot` (Reboot menu → Fastboot,
`gui/action.cpp:2266`; or `adb shell setprop sys.usb.config fastboot`). USB id **18d1:4ee0**, `ffs.fastboot`
function. Lock check is compiled out (`GetDeviceLockStatus()` always false, `utility.cpp:206-208`), so every
command is available on the locked bootloader. Verified from source in `/root/twrp/system/core/fastboot/device/`:

- command table `fastboot_device.cpp:46-64`: flash, erase, create-logical-partition, delete-logical-partition,
  resize-logical-partition, update-super, gsi (wipe/disable), snapshot-update, fetch, reboot/-bootloader/-fastboot/-recovery.
- `Flash()` (`flashing.cpp:148-172`): `OpenPartition` tries **logical first**, then physical by-name; raw and
  sparse images both supported; **no auto-resize** — if `image.size() > partition_size` the device returns
  `-EOVERFLOW`; the *host* fastboot client sends `resize-logical-partition` first (Google's fastboot client
  does this automatically when the image is larger: "Sending 'system'… Resizing 'system'…"). `CopyAVBFooter`
  only for boot.
- `ResizePartitionHandler` (commands.cpp): `builder->ResizePartition(partition, size)`; grow bound = group max
  minus group usage (§4), size aligned up to 4096. `CreatePartitionHandler`: `AddPartition(name, 0)` → group
  index 0 = `default` (max_size 0 = unlimited; note re-created partitions land in `default`, not
  `qti_dynamic_partitions` — harmless for mounting, but the §4 group caps then no longer describe them; the
  super block-device free space is still the hard limit).
- `RebootHandler` → `reboot,from_fastboot`; `RebootRecoveryHandler` → `reboot,recovery`.

Host side: the existing raw-USB tooling (`root/tools/fastboot_rawusb.py`, `fastboot_live.py`) is bound to
VID/PID **18d1:d00d** (bootloader fastboot) and has **no** resize/delete/create commands, so either
(a) bind WinUSB to 18d1:4ee0 with Zadig (same procedure as d00d, logs in `root/tools/zadig_step*.log`), add the
PID + the three logical-partition commands to the raw tool, or (b) use Google `fastboot.exe` (platform-tools)
against the WinUSB-bound 4ee0 device.

Typical fastbootd sequence (host):
```
fastboot delete-logical-partition product        # only if GSI skip_mount.cfg lists /product (see §6)
fastboot delete-logical-partition csc            # always safe (second-stage, non-fatal)
fastboot resize-logical-partition system <P>     # P = §4-legal size, 4096-aligned, >= padded image size
fastboot flash system system_gsi_htree.img       # Route A image with AVB hashtree footer (§6)
fastboot flash vbmeta_system vbmeta_system_gsi.img
fastboot flash vbmeta vbmeta_gsi.img
fastboot reboot                                  # or fastboot reboot recovery (see below)
```
- `vbmeta` / `vbmeta_system` are *physical* 128 KiB partitions (`/dev/block/sde15`, `/dev/block/sda13`) —
  flashing them from fastbootd uses the physical path; equally valid and simpler: `dd` the two 65,536-B files
  from TWRP (`/dev/block/by-name/vbmeta`, `/dev/block/by-name/vbmeta_system`, bs=4096).
- `fastboot reboot` from fastbootd goes to normal boot; to land in TWRP again to zero misc / Format Data use
  `fastboot reboot recovery` (handler exists) or the key combo.
- `max-download-size` on this device ≈ 804,263,936 B (from the bootloader getvar, R3 raw-USB live log); a
  2 GB image is split by the host client automatically.

### Path B — TWRP adb + `dd` for logical partitions. DO NOT.

No lptools/lpdump in the TWRP ramdisk; `super` is a 4.8 GB block device with two metadata slots — a raw `dd`
into `/dev/block/by-name/super` at the wrong offset destroys the whole logical layout. Even the dm-linear
mapped `/dev/block/mapper/*` devices only exist once TWRP/init has mapped them, and a *resized* partition has
no stable mapping. `dd` is only appropriate for the two 128 KiB vbmeta partitions (offset 0, bs=4096) and for
zeroing the first 4096 B of `misc`.

### Path C — bootloader fastboot (18d1:d00d). Only for rebooting.

The stock bootloader's fastboot cannot flash logical partitions (that is what fastbootd is for) and on a locked
BL its flashing set is restricted anyway. Use it only via `fastboot_rawusb.py` `reboot-recovery` (as in the
k37-recovery procedure) to get from fastboot back into TWRP.

### What is NOT needed
- No unlock, no `fastboot flashing unlock` (BL stays locked; testkey chain keeps `verifiedbootstate=green`).
- No changes to `boot`/`dtbo`/`vendor`/`recovery`: `boot_new` (`8c596295…`, stock kernel + init wrapper) and
  TWRP recovery stay exactly as they are.

## 6. AVB / verity / FBE / misc notes

### 6.1 How stock Android 10 first-stage init handles the GSI `system` (AOSP android10-release source, fetched to `agents_out/_r3_gsi/`)

- `system/core/fs_mgr/fs_mgr.cpp` → `FirstStageMount::MountPartitions()` (`first_stage_mount.cpp:527-560`):
  `TrySwitchSystemAsRoot()` (mounts the fstab `/system` entry, then `SwitchRoot("/system")` = chroot) →
  `SkipMountingPartitions(&fstab_)` → loop over the remaining `first_stage_mount` entries.
- `fs_mgr_avb.cpp` (android-10): entries with the `avb` flag → `AvbHandle::Open()` loads `/vbmeta` **and the
  chained vbmetas** via `avb_slot_verify()` with dummy `validate_vbmeta_public_key` (accepts testkey / Vsmart
  chain), dummy rollback (0) and `allow_verification_error = IsDeviceUnlocked()` = **false** (locked).
  - `SetUpAvbHashtree(entry, …)`: if the handle status is `kVerificationDisabled` (top vbmeta flags 2/3) →
    returns kDisabled → mount proceeds **without** dm-verity; otherwise
    `LoadAvbHashtreeToEnableVerity` → `GetHashtreeDescriptor(partition_name)` must find a HASHTREE descriptor
    in the loaded vbmeta images, else it returns kFail → the mount fails → first-stage **FATAL**
    ("Failed to mount required partitions early").
  - The `avb_keys=/avb/*.avbpubkey` standalone path (`SetUpStandaloneAvbHashtree`) is only taken when the
    `avb` flag is absent; the stock ramdisk has no `/avb/*.avbpubkey` anyway.
- Therefore on this device, `/system` (and `/product`, if mounted) **must** have a matching HASHTREE descriptor
  in the vbmeta chain. Stock `vbmeta_system` describes the stock `system` (1,807,282,176, root `590d5e1d…`)
  and stock `product` (930,607,104, root `6f247e79…`). A GSI has a different size and root digest →
  verification/mount fails. **A plain GSI flash over the stock vbmeta_system does not boot.**

### 6.2 Route A — re-sign `vbmeta_system` with the testkey + swap the CHAIN pk in top vbmeta (keeps green)

All the building blocks were exercised in R3-23 (`agents_out/r3_23_kernel_flash_avb.md` §2.7;
`agents_out/_r3_avbflow/`): `vbmeta_system_testkey.img` `23b1ade7…` (stock descriptors re-signed with
testkey SHA256_RSA4096, rollback 1606780800, flags 0, 4,096 B) and `vbmeta_testkeychain.img` `167bfdca…`
(top with CHAIN vbmeta_system pk swapped to the 1,032-B testkey blob, 65,536 B). libavb rules confirmed:
chained vbmeta flags **must be 0**, rollback_index(loc 2) **must be ≥ 1606780800**, chained pk must equal the
CHAIN descriptor pk, and the chained vbmeta is read from partition offset 0 (no footer).

For the GSI the descriptor set has to change (6 PROPERTY + stock product HASHTREE kept, system HASHTREE
replaced). Recipe (host, WSL, using `agents_out/_keycheck/avbtool`):

1. Size the partition `P` (§4 cap, 4096-aligned; must hold image + hashtree + footer):
   `avbtool calc_max_image_size --partition_size P` ≥ raw GSI size; then
   `avbtool add_hashtree_footer --image gsi_system.img --partition_name system --partition_size P [--salt <hex>]`
   → produces `system_gsi_htree.img` (padded to exactly P, footer vbmeta blob holds the HASHTREE descriptor).
   Then `fastboot resize-logical-partition system P` must precede the flash.
2. Build the new vbmeta_system — avbtool's `--include_descriptors_from_image` de-duplicates by
   `(descriptor type, partition_name)` and **last one wins** (`avbtool` `make_vbmeta_image`, lines 2762-2786):
   ```
   avbtool make_vbmeta_image --output vbmeta_system_gsi.img \
     --algorithm SHA256_RSA4096 --key root/avb_unlock/testkey_rsa4096.pem \
     --rollback_index 1606780800 --flags 0 \
     --include_descriptors_from_image refs/backup/vbmeta_system.img \
     --include_descriptors_from_image system_gsi_htree.img \
     --padding_size 4096
   ```
   → 6 PROPERTY (no partition_name → extended once) + HASHTREE product (stock) + HASHTREE system (new, wins
   over the stock one). Do **not** feed `product.img` (stock descriptor is already carried by the stock
   vbmeta_system include). Result is 4,096 B in R3-23's test; write it zero-padded to 65,536 B into the
   128 KiB partition like the stock file.
3. Top vbmeta — reuse the R3-23 prototype on the stock baseline with the live `boot_new` and the chain swap:
   ```
   python -I -X utf8 agents_out/_r3_avbflow/juniper_vbmeta.py --base refs/backup/vbmeta.img \
     --key root/avb_unlock/testkey_rsa4096.pem --boot <boot_new.img 8c596295…> \
     --vbmeta-system-key agents_out/_r3_avbflow/testkey_pub.bin --out vbmeta_gsi.img
   ```
   (`--base` stock top `8472f3ba…` + `--boot boot_new.img` reproduces the live top `d4f0e03a…` byte-for-byte;
   adding `--vbmeta-system-key` grows the CHAIN body by 512 B → `ro.boot.vbmeta.size` = len(top blob) + 2112 +
   len(vsys blob), digest = sha256 of the three blobs). Keep HASH boot = `boot_new`, HASH dtbo and HASHTREE
   vendor stock, flags 0.
4. Independent check: `avbtool verify_image` / `info_image` on both; `avb_slot_verify` logic re-check
   (R3-23 dead-run harness) or a boot test.
5. Flash `vbmeta_system_gsi.img` + `vbmeta_gsi.img` (from TWRP dd or fastbootd) and `system_gsi_htree.img`
   (fastbootd). Expected: green, locked, `ro.boot.vbmeta.size` ≈ 5312… + 2112 + 2880.

### 6.3 Route B — top vbmeta `--flags 2` (VERIFICATION_DISABLED). Unproven on this locked ABL — NOT recommended.

libavb `avb_slot_verify.c:876` — a vbmeta with the VERIFICATION_DISABLED bit set causes `load_and_verify_vbmeta`
to skip all descriptors (no chain load, no HASH/HASHTREE checks) and to return OK with verification disabled;
line 1433: the bootloader then does not append the `androidboot.*` AVB options and sets verified-boot state to
orange. fs_mgr would then see `kVerificationDisabled` → no dm-verity → `/system` mounts whatever is there.
Risks: whether this locked ABL accepts a verification-disabled vbmeta at all is untested (many QCOM ABLs
refuse non-green on locked devices); `ro.boot.verifiedbootstate` no longer green; flags 3 (also HASHTREE
disabled) was explicitly warned against in R3-23. Fallback experiment only, after Route A is understood.

### 6.4 Deleting `product` — `skip_mount.cfg` is a real, GSI-side mechanism (verified in A16 AOSP source)

- Stock A10 `fs_mgr_fstab.cpp:704-727` (`SkipMountingPartitions`, called right after SwitchRoot): reads
  `/system/etc/init/config/skip_mount.cfg` **from the GSI's system** (post-chroot), splits by line, removes
  fstab entries whose `mount_point` **equals** the line (`entry.mount_point == skip_mount_point`). The AOSP
  comment: *"For GSI to skip mounting /product and /product_services … When they're skipped here,
  /system/product and /system/product_services in GSI will be used."* A missing file is silently ignored.
- A16 AOSP build (`agents_out/_r3_vndk29/build.a16/target/product/`):
  - `gsi_release.mk:22`: *"Released GSI contains skip_mount.cfg to skip mounting prodcut paritition"*,
    `PRODUCT_PACKAGES += gsi_skip_mount.cfg` (+ `init.gsi.rc`, `init.vndk-nodef.rc`).
  - `gsi/gsi_skip_mount.cfg` content: `/oem`, `/product`, `/system_ext`, `/oem/*`, `/product/*`,
    `/system_ext/*`, `/system/*`.
  - `gsi/Android.bp`: `prebuilt_etc gsi_skip_mount.cfg` installed `system_ext_specific` at `init/config`, plus
    `install_symlink` under `/system/etc/init/config` pointing to `/system/system_ext/etc/init/config` with the
    comment: *"because first-stage init in Android 10.0 will read the skip_mount.cfg from /system/etc/* after
    chroot /system. TODO: remove this symlink when no need to support new GSI on Android 10."*
- Consequences: `fastboot delete-logical-partition product` is designed-for and safe **iff** the downloaded GSI
  contains that file/symlink and lists `/product`. Community GSIs (TrebleDroid, Doze-off, AndyYan) build off
  the same gsi targets, but **verify the actual image before deleting product** (WSL: loop-mount or `debugfs`
  the `system.img`, look for the `/system/etc/init/config/skip_mount.cfg` symlink → target, and its `/product`
  line). If absent → keep product (which costs 945,614,848 B of headroom; use a GSI that fits stock layout).
- `csc`: no `first_stage_mount` flag → mounted second-stage by init; if the logical partition is absent,
  fs_mgr logs and skips the entry (non-fatal). **Deleting csc is always safe** and frees 367,349,760 B. It
  holds only carrier apps/props (R3-50).

### 6.5 FBE / data / metadata / misc

- Stock `/data` is FBE v1 (`fileencryption=ice,wrappedkey`, no metadata encryption); TWRP decrypts it
  (R3-64). A14–A17 GSIs expect a newer keystore/FBE state than the A10 userdata → **Format Data in TWRP**
  before the first GSI boot (userdata backup exists on E:). TWRP's Format Data also recreates the FBE
  keystore files.
- `/metadata` (32 MiB, `/dev/block/sda16`): if the GSI's first boot complains about it, format it from TWRP
  (it is formattable); stock A10 metadata is not required by the GSI.
- `misc`: TWRP writes its BCB; **zero the first 4096 B of `misc` before leaving TWRP** on every flash session
  (R3-23; otherwise a cold boot re-enters recovery). `adb reboot recovery` from Android does not need the BCB.
- `boot_new` (stock kernel + init wrapper) stays flashed: the GSI uses the stock kernel. The BLKROSET(1)
  recovery-protection was needed only because stock `/system/bin/install-recovery.sh` reverted TWRP; once the
  GSI replaces stock system that script is gone, so the wrapper becomes a no-op (harmless) — keep it anyway.
- `vbmetabak` (sde34) / `vbmeta_systembak` (sda15): untouched, not used by this flow.
- The crDroid 16 *full ROM* later drops all of this: it builds its own boot/vbmeta/vbmeta_system and fstab.

## 7. Risks & rollback

### Risks, in order of likelihood × impact

1. **Phone is not yet recovered** — nothing can start until the k37 rollback (boot_new/vbmeta_new) is done
   from TWRP; a wrong key combo is the only manual dependency (Vol Down + Power → bootloader fastboot, then
   `fastboot_rawusb.py reboot-recovery`). TWRP itself is untouched by any GSI step.
2. **AVB artifact mismatch** — wrong hashtree salt/size, wrong padding, wrong chain pk, or non-zero flags on
   the chained vbmeta → bootloader refuses / dm-verity fails. Mitigation: the host build is deterministic
   (R3-23 tooling self-verifies), `avbtool verify_image`, and the expected `ro.boot.vbmeta.size/digest` is
   computed before flashing. Recovery: flash stock `vbmeta_system` + live top `vbmeta` back (dd from TWRP).
3. **`delete-logical-partition product` without `skip_mount.cfg`** → first-stage FATAL, bootloop. Mitigation:
   pre-flight check inside the image; don't delete product for the PoC at all (fits stock layout).
4. **`resize-logical-partition system` failure** ("Not enough space to resize partition") if P exceeds the
   group cap with product/csc still present. Mitigation: use the §4 table; delete csc first if needed.
5. **first boot of a newer GSI on stock vendor**: possible bootloop (vendor blobs vs new framework — audio,
   telephony, camera, sensors, display), or GSI crash → it just reboots; TWRP is always reachable via key
   combo. This is the *purpose* of the PoC — learn what breaks before the crDroid 16 build.
6. **Data loss**: Format Data / resize / delete csc destroy userdata and csc (backs exist). Other partitions
   (metadata, etc.) are not touched by these steps.
7. **`fastboot` host tooling**: 18d1:4ee0 has no WinUSB binding yet → device falls back to nothing after a
   timeout (harmless); bind via Zadig or use platform-tools fastboot.
8. **Rollback index**: new `vbmeta_system` must keep rollback_index ≥ 1606780800 and location 2 — using
   1606780800 exactly (as R3-23 did) is safe.

### Rollback assets (all verified earlier)

- Phone `/data/local/tmp`: `boot_new.img` `8c596295…`, `vbmeta_new.img` `d4f0e03a…`, `boot_stock.img`
  `0b8dd5aa…`, `vbmeta_stock.img` `8472f3ba…`, `recovery_stock.img` `d6c7fba9…`, `recovery_twrp.img`.
- Host: `refs/backup/` (full pre-unlock partition set + `vbmeta_system.img` `9a66263f…`), WSL
  `/root/stock/{system,product,csc,vendor}.img` (raw logical images: 1,836,347,392 / 945,614,848 /
  367,349,760 / 620,224,512 B), `agents_out/_r3_avbflow/vbmeta_system_testkey.img`, `vbmeta_testkeychain.img`,
  `refs/backup/super_head_512k.bin` (super metadata backup).
- TWRP stays in the recovery partition (`recovery_twrp.img` / latest `ed3580d5…`); bootloader fastboot via
  key combo is the hard fallback.

### Rollback to stock Android 10 (from TWRP → fastbootd)

```
fastboot resize-logical-partition system 1836347392
fastboot flash system /root/stock/system.img                 # 1,836,347,392 B
# only if product/csc were deleted:
fastboot create-logical-partition product 945614848  ; fastboot flash product /root/stock/product.img
fastboot create-logical-partition csc 367349760      ; fastboot flash csc /root/stock/csc.img
# restore AVB (dd in TWRP, by-name): vbmeta_system <- refs/backup/vbmeta_system.img (9a66263f…)
#                                    vbmeta        <- vbmeta_new.img (d4f0e03a…, HASH boot = boot_new)
# then: zero misc first 4096 B; reboot
```
(`create-logical-partition` puts re-created partitions in the `default` group — fine for mounting; the
original layout can be restored exactly with `refs/backup/super_head_512k.bin` only if ever needed.)
After stock system is back, `/system/bin/install-recovery.sh` is back — the `boot_new` BLKROSET wrapper
protects TWRP again as before.

## 8. Runbook

> Scope: GSI proof-of-concept with the **stock vendor partition** on the locked BL. Nothing here touches
> `boot`, `dtbo`, `vendor`, `recovery`. All `fastboot` steps happen with the phone in **TWRP-started
> fastbootd** (18d1:4ee0); the two vbmeta files are simplest via TWRP `dd` before switching to fastbootd.

### Gate list (any FAIL → stop, no-go)
- **G1** phone recovered: TWRP up, `boot` = `8c596295…`, `vbmeta` = `d4f0e03a…`, `ro.boot.verifiedbootstate=green`.
- **G2** GSI chosen: raw size ≤ cap for the planned layout (§4); ext4; if deleting `product`: image contains
  the `skip_mount.cfg` symlink and lists `/product` (§6.4); if deleting `csc`: no precondition.
- **G3** host AVB artifacts built and verified (§6.2): `system_gsi_htree.img`, `vbmeta_system_gsi.img`,
  `vbmeta_gsi.img`; expected `ro.boot.vbmeta.size`/digest computed; `avbtool verify_image` OK.
- **G4** rollback present on phone `/data/local/tmp` (`boot_new`, `vbmeta_new`, `vbmeta_stock`,
  `recovery_twrp`) and stock `vbmeta_system.img` (9a66263f…) available on host.
- **G5** host has a working 18d1:4ee0 path: WinUSB bound (Zadig) + tool supporting
  `resize-logical-partition` / `delete-logical-partition` / `flash` (extend `fastboot_rawusb.py` or use
  platform-tools `fastboot.exe`).

### Phase 0 — recover the phone (manual, out of this task's scope)
1. Hold **Vol Down + Power** → bootloader fastboot (18d1:d00d).
2. Host: `fastboot_rawusb.py` → `reboot-recovery` (or the recovery key combo).
3. In TWRP (adb shell): `dd if=/data/local/tmp/boot_new.img of=/dev/block/by-name/boot bs=4096`,
   `dd if=/data/local/tmp/vbmeta_new.img of=/dev/block/by-name/vbmeta bs=4096`, readback sha256 compare,
   `dd if=/dev/zero of=/dev/block/by-name/misc bs=4096 count=1`, `reboot`. Confirm Android boots green.

### Phase 1 — host pre-flight (WSL Debian, no phone needed)
1. Download the GSI (xz) and decompress to `gsi_system.img`; check size == §3 measurement; `file` says ext4.
2. `debugfs -R "ls -l /system/etc/init/config"` / loop-mount: record whether `skip_mount.cfg` exists and
   whether it lists `/product` (only matters if you will delete product).
3. Pick layout + P (partition size): `P = align_up(raw + ~raw/128 + 65536 + 8 MiB, 4096)` and P ≤ cap.
   For the PoC with candidates 1/3/4/5: layout = stock (delete nothing), cap 2,894,454,784.
4. `avbtool add_hashtree_footer --image gsi_system.img --partition_name system --partition_size P` →
   `system_gsi_htree.img` (optionally fixed `--salt`).
5. `avbtool make_vbmeta_image … --include_descriptors_from_image refs/backup/vbmeta_system.img
   --include_descriptors_from_image system_gsi_htree.img --padding_size 4096` → `vbmeta_system_gsi.img`
   (zero-pad file to 65,536 B for dd).
6. `juniper_vbmeta.py --base refs/backup/vbmeta.img --key root/avb_unlock/testkey_rsa4096.pem
   --boot boot_new.img --vbmeta-system-key agents_out/_r3_avbflow/testkey_pub.bin --out vbmeta_gsi.img`.
7. Verify both (avbtool info/verify; dead-run `avb_slot_verify`), compute expected digest/size.

### Phase 2 — TWRP session (phone in TWRP, adb serial 1387a80d0013)
1. Copy artifacts to `/tmp` (adb push): `system_gsi_htree.img`, `vbmeta_system_gsi.img`, `vbmeta_gsi.img`.
2. dd the two vbmeta images to `/dev/block/by-name/vbmeta_system` and `/dev/block/by-name/vbmeta` (bs=4096),
   readback and compare sha256. (Order does not matter while still in TWRP; do NOT reboot yet.)
3. Optional but recommended: Format Data (FBE key change) — **after** this, /data is empty.
4. `adb shell setprop sys.usb.config fastboot` (or Reboot → Fastboot) → host sees 18d1:4ee0.

### Phase 3 — fastbootd
```
fastboot getvar partition-size:system            # current = 1,836,347,392
fastboot resize-logical-partition system P
fastboot flash system system_gsi_htree.img       # 2 GB, takes minutes
fastboot getvar partition-size:system            # == P
fastboot reboot recovery                         # back to TWRP (RebootRecoveryHandler)
```
(If product/csc were planned for deletion: `fastboot delete-logical-partition product` /
`… csc` before the resize; then the cap in §4 is the bigger one.)

### Phase 4 — leave TWRP cleanly
1. In TWRP: `dd if=/dev/zero of=/dev/block/by-name/misc bs=4096 count=1` (zero BCB), `sync`.
2. `adb reboot` → first GSI boot (5–15 min; a reboot or two is normal).

### Phase 5 — acceptance checks
- `adb shell getprop ro.boot.verifiedbootstate` → green; `ro.boot.vbmeta.size` / `ro.boot.vbmeta.digest`
  match the host-computed values; `ro.build.version.sdk` = GSI level.
- `logcat` first-stage / `dmesg` for dm-verity errors; `/system/etc/init/config/skip_mount.cfg` honoured
  (no product mount / no mount errors).
- Functional smoke: UI, audio, calls/SIM, Wi-Fi, camera, sensors, USB/adb.
- If bootloop: keys → TWRP; rollback per §7; capture `/proc/last_kmsg` / pstore / logcat if reachable.

### Phase 6 — rollback
See §7 ("Rollback to stock Android 10"). Same gate logic applies in reverse (resize system down to
1,836,347,392 first).

## 9. Sources

Local (absolute paths, Windows view):
- `C:\Users\Ignat\Downloads\Experiment\vsmart\device_tree_extracted\partitions\super_lp_metadata.txt` — super
  geometry, partitions, extents, group max (lpdump.txt empty); `by_name_sizes.txt` — partition table.
- `C:\Users\Ignat\Downloads\Experiment\vsmart\agents_out\r3_23_kernel_flash_avb.md` §2.7 — vbmeta_system
  re-sign / chain swap / flags (tested artifacts in `agents_out\_r3_avbflow\`).
- `C:\Users\Ignat\Downloads\Experiment\vsmart\agents_out\r3_64_twrp_fbe_decrypt.md` (FBE), `r3_39_b8_ota.md`
  (B8), `r3_50_csc_odm.md` (csc), `r3_06_sepolicy.md`, `debug_state.md` (ledger, live hashes).
- `C:\Users\Ignat\Downloads\Experiment\vsmart\root\avb_unlock\` — `build_boot_vbmeta.py`,
  `testkey_rsa4096.pem`; `root\tools\fastboot_rawusb.py` / `fastboot_live.py` (18d1:d00d only).
- `C:\Users\Ignat\Downloads\Experiment\vsmart\agents_out\_r3_gsi\` — fetched A10 sources
  (`fs_mgr_a10.cpp`, `fs_mgr_fstab_a10.cpp`, `fs_avb_a10.cpp`, `first_stage_mount_a10.cpp`, …), release JSONs,
  `gsi_doc.txt`, `andyyan_README.md`, `zip_peek.py`; `_r3_vndk29\build.a16\target\product\{gsi_release.mk,
  gsi\gsi_skip_mount.cfg,gsi\Android.bp}`; `_keycheck\avbtool`, `_keycheck\avb_slot_verify.c`.
- `/root/twrp/system/core/fastboot/device/{fastboot_device.cpp,utility.cpp,flashing.cpp,commands.cpp}` and
  `/root/twrp/out/target/product/juniper/recovery/root/system/bin/avbctl` (WSL Debian).
- `/root/stock/{system,product,csc,vendor}.img`, `refs/backup/`, `E:\wsl\stock\tree\` (stock fstab,
  `ld.config.29.txt`).

Web (fetched during this research, cached in `agents_out/_r3_gsi/`):
- Google GSI releases: https://developer.android.com/topic/generic-system-image/releases (AOSP 16 BP2A zips)
- GSI overview: https://source.android.com/docs/setup/build/gsi
- TrebleDroid releases: https://github.com/TrebleDroid/treble_experimentations/releases (`ci-20250617`,
  `ci-20250415` incl. release notes)
- Doze-off crDroid GSI: https://github.com/Doze-off/crdroid_gsi_treble/releases
- naz664 crDroid GSI: https://github.com/naz664/crDroid_gsi/releases
- AndyYan LineageOS GSI: https://sourceforge.net/projects/andyyan-gsi/ (RSS + README naming rules)
- AOSP android10-release: https://android.googlesource.com/platform/system/core/+/refs/heads/android10-release/
  (`fs_mgr/fs_mgr_fstab.cpp`, `fs_mgr/fs_mgr_avb.cpp`, `fs_mgr/fs_mgr.cpp`, `init/first_stage_mount.cpp`)
- phhusson/treble_experimentations: https://github.com/phhusson/treble_experimentations/releases (`v416`)
