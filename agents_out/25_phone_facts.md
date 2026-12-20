# 25 — Phone fact sheet (Vsmart Joy 4 / `juniper`)

Offline-only fact sheet (no adb, no phone access; all Bash calls bounded). Workspace: `C:\Users\Ignat\Downloads\Experiment\vsmart`.
Artifacts: `refs/backup/*` (pre-unlock dumps, 2026-12-20 01:56), `fastboot_getvar_all.txt` (2026-12-17), `device_tree_extracted/*` (2026-12-18), `root/abl_dec/*.md` (static ABL analysis), `POST_REBOOT_RUNBOOK.md`, `NEXT_STEPS.md`.
Bracketed tags are sources; all paths are workspace-relative unless noted.

## 1. Identity & build

| Field | Value | Source |
|---|---|---|
| Model / brand / manufacturer | **Vsmart Joy 4** / `vsmart` / `vsmart` | `refs/backup/getprop.txt` (`ro.product.model`, `.brand`, `.manufacturer`) |
| Device / product / flavor | `juniper` / `juniper_rus` / `juniper_rus-user` | getprop (`ro.product.device`, `.name`, `ro.build.flavor`); fastboot `model-name:juniper` |
| SoC / platform | **Qualcomm SM6125 "trinket"** (QRD), 4×Cortex-A73 + 4×Cortex-A53, armv8-a; `arm64-v8a,armeabi-v7a,armeabi` | `device_tree_juniper/BoardConfig.mk`; getprop `ro.board.platform=trinket`, `ro.product.board=trinket`, `ro.baseband=msm`, `ro.hardware=qcom`; fastboot `product:trinket`, `variant:SM_ UFS` |
| Board / revision | `hw-revision:10000`; `hwversion`/`hardware.revision` `MP1.0`; `board_id K89441BA1_BLK`; buyer code `RUS`; SKU `nfc` | fastboot; getprop `ro.boot.*`; `refs/backup/proc_cmdline.txt` |
| Android / SDK | **10 (Q)** / API **29**; first API level 29; Treble `true`; zygote `zygote64_32` | getprop `ro.build.version.*`, `ro.product.first_api_level`, `ro.treble.enabled` |
| Build ID / incremental | `QKQ1.200603.001` / **`V441E_RUS_U_A5_201208`** (user, release-keys) | getprop `ro.build.id`, `ro.build.version.incremental` |
| Build date | Tue **Dec 8 17:46:57 +07 2020** (UTC 1607424417); host `vsm-build-svr09-pp`, user `vsmart` | getprop `ro.build.date*`, `ro.build.host`, `ro.build.user` |
| Security patch | **2020-12-01** (framework and vendor) | getprop `ro.build.version.security_patch`, `ro.vendor.build.security_patch` |
| Fingerprint | `vsmart/juniper_rus/juniper:10/QKQ1.200603.001/V441E_RUS_U_A5_201208:user/release-keys` | getprop `ro.build.fingerprint` |
| Locale / tz | `ru-RU` / `Asia/Almaty` | getprop `ro.product.locale`, `persist.sys.timezone` |
| Kernel | **Linux 4.14.117-perf+** (`vsmart@vsm-build-svr09-pp`, clang 8.0.12), `#1 SMP PREEMPT Tue Dec 8 18:34:52 +07 2020` | `device_tree_extracted/hardware/proc_version.txt` |
| Display / touch | 1080×2340@60 Hz, Tianma `td4320` (`dsi_td4320_tianma_vid_display`), density 480; `synaptics_tcm` SPI touch | `device_tree_extracted/SUMMARY.md`; `refs/backup/proc_cmdline.txt` |
| Encryption | `ro.crypto.state=encrypted`, `type=file` (FBE `fileencryption=ice,wrappedkey`, metadata encryption, `reservedsize=128M,quota,checkpoint=fs`); /data f2fs | getprop; `device_tree_extracted/SUMMARY.md` |

## 2. Serial numbers / identifiers (three distinct IDs)

| ID | Value | Source |
|---|---|---|
| Fastboot `serialno` = cmdline `androidboot.serialno` = `ro.phone.serialno` | **`1387a80d0013`** | `fastboot_getvar_all.txt`; `refs/backup/proc_cmdline.txt`; getprop |
| Android `ro.serialno` = `ro.boot.serialno` = `persist.serialno` / `persist.sys.phone.serialno` | **`BKG00129482`** | getprop; `NEXT_STEPS.md` |
| PCB / radio serial (`gsm.serial`, `persist.sys.pcb.serialno`, `persist.vendor.radio.factory_sn`) | `S02F010660001404` | getprop |
| `persist.radio.factory_phone_sn` | `0129482` | getprop |
| `ro.boot.serialNoHash` | (empty) | getprop |

## 3. Current lock / verified-boot state

| Key | Value | Source |
|---|---|---|
| Fastboot lock | **`unlocked:no`**, `secure:yes`, `is-userspace:no` | `fastboot_getvar_all.txt` |
| Kernel-reported | `ro.boot.flash.locked=1`, `ro.boot.vbmeta.device_state=locked`, `ro.boot.verifiedbootstate=green`, `ro.boot.veritymode=enforcing`, `ro.boot.secureboot=yes` | getprop; `refs/backup/proc_cmdline.txt` |
| OEM unlock | `ro.oem_unlock_supported=1`, `sys.oem_unlock_allowed=0` | getprop |
| Android security posture | `ro.secure=1`, `ro.debuggable=0`, `ro.adb.secure=1`, `buildvariant=user` | getprop; cmdline |
| `devinfo` partition (4 KiB) | backup is **all zero** (unlock/critical bytes 0) → locked | `refs/backup/devinfo.img` |
| `oeminfo` partition (1 MiB) | only 3 non-zero bytes: ASCII **`RUS`** at 0x15–0x17 | `refs/backup/oeminfo.img` |
| `misc` partition command | **`bootonce-bootloader`** | `refs/backup/misc.img` |
| Fastboot unlock gate (static ABL) | `flashing unlock`/`flashing lock` always denied; `flash:` denied while locked; `erase:`, `set_active`, `flashing get_unlock_ability` denied; `vsm unlock`/`vsm lock`/`vsm erase` require RSA-2048 VSM session token (VinSmart server key); `vsm getinfo` reports `version=2`, `mode=avb rsa`, `build_time=Dec  8 2020 18:33:06` | `root/abl_dec/agent_vsm_auth_findings.md`, `agent_fastboot_reach_findings.md` |
| ABL fastboot bug (design only) | host bulk-OUT gets armed 16 MiB into the 1 MiB RX buffer after every reply (locked, unauthenticated, repeatable; up to 15 MiB linear overwrite). Exploit endgame (set unlock byte `byte_6A985` in the ABL device-info block + persist via `oem off-mode-charge`/charger-screen VB write) **not yet solved statically / not live-tested** | `root/abl_dec/agent_abl_vuln_findings.md` §1, `agent_exploit_design.md` §0–§1; `NEXT_STEPS.md` |
| Root state at notes time | Android booted, RAM-only temp root v3 (`juniper_rootd`, uid 0, SELinux permissive, fscrypt keyring intact); lost on phone reboot | `NEXT_STEPS.md` |

## 4. Slot layout & recovery

- **A-only, non-A/B**: no `androidboot.slot_suffix` in cmdline; zero `slot` properties in getprop; fastboot dump has **no** `current-slot` / `slot-count` / `has-slot` / `is-logical` variables; no `_a`/`_b` by-name links. LP-metadata `slot count: 2` means two metadata copies, not A/B. Sources: `refs/backup/getprop.txt`, `refs/backup/proc_cmdline.txt`, `refs/backup/by_name_map.txt`, `refs/backup/lpdump.txt`, `fastboot_getvar_all.txt`.
- **`recovery` is a separate partition** (`sda11`, 96 MiB, raw) — recovery is **not** in boot. Stock recovery = AOSP Android 10 (non-A/B `recovery.fstab`); `boot` is 64 MiB (`sde19`). `BoardConfig.mk`: `AB_OTA_UPDATER := false`, `TARGET_NO_RECOVERY := false`, `BOARD_USES_RECOVERY_AS_BOOT := false`. (`bootbak`, `dtbobak`, `vbmetabak`, `ablbak`, … are Qualcomm backup copies, not slots.) Sources: `refs/backup/by_name_map.txt`, `device_tree_juniper/BoardConfig.mk`, `refs/stock_recovery_notes.md`.

## 5. Partitions — key ones (85 partitions total; fastboot sizes == proc_partitions == by-name, 0 mismatches)

| Partition | by-name | Size (hex) | Bytes | Human | Notes |
|---|---|---|---|---|---|
| `super` | `sda14` | `0x120000000` | 4,831,838,208 | 4.50 GiB | raw; LP metadata v10.0 @0x1000, max 65536 B, slot_count 2; block dev first sector 2048; group `qti_dynamic_partitions` max 4,827,643,904 |
| `boot` | `sde19` | `0x4000000` | 67,108,864 | 64 MiB | raw; `ANDROID!` v2, kernel 11,394,799 + ramdisk 809,598 + dtb; AVB footer: orig image 12,726,272 B (0xC23000), embedded vbmeta 704 B @12,726,272 |
| `dtbo` | `sde16` | `0x1800000` | 25,165,824 | 24 MiB | raw; AVB hashes 117,968 B (0x1CCD0); `dtbobak` sde35 24 MiB |
| `vbmeta` | `sde15` | `0x10000` | 65,536 | 64 KiB | raw; 4,800 B AVB image (rest zero); `vbmetabak` sde34 64 KiB |
| `vbmeta_system` | `sda13` | `0x10000` | 65,536 | 64 KiB | raw; 2,112 B AVB image; `vbmeta_systembak` sda15 64 KiB |
| `recovery` | `sda11` | `0x6000000` | 100,663,296 | 96 MiB | raw; stock AOSP 10 recovery; orig image 22,249,472 B (0x1538000), embedded vbmeta 2,112 B @22,249,472 |
| `userdata` | `sda17` | `0xD504D3000` | 57,181,810,688 | 53.25 GiB | **f2fs**; /data 53G, 18G used; FBE ice+wrappedkey, reserve 128M, quota, checkpoint |
| `metadata` | `sda16` | `0x1000000` | 16,777,216 | 16 MiB | raw (ext4, wrappedkey) |
| `misc` | `sda3` | `0x100000` | 1,048,576 | 1 MiB | raw; contains `bootonce-bootloader` |
| `persist` | `sda2` | `0x2000000` | 33,554,432 | 32 MiB | raw (ext4 /mnt/vendor/persist) |
| `modemst1` | `sdf2` | `0x200000` | 2,097,152 | 2 MiB | raw |
| `modemst2` | `sdf3` | `0x200000` | 2,097,152 | 2 MiB | raw |
| `fsg` | `sdf5` | `0xA00000` | 10,485,760 | 10 MiB | raw |
| `fsc` | `sdf4` | `0x20000` | 131,072 | 128 KiB | raw |
| `oeminfo` | `sda10` | `0x100000` | 1,048,576 | 1 MiB | raw; only non-zero bytes `RUS` @0x15 |
| `frp` | `sda5` | `0x80000` | 524,288 | 512 KiB | raw; fastboot `support-erase-frp:yes` |
| `devinfo` | `sde39` | `0x1000` | 4,096 | 4 KiB | raw; all-zero backup → locked |

**Logical partitions inside `super`** (`refs/backup/lpdump.txt`; all `READONLY`, group `qti_dynamic_partitions`, LINEAR; sum 3,769,536,512 B = 3.51 GiB of 4.50 GiB → ~0.99 GiB free):

| Name | Bytes | Human | Mount (dm) | AVB |
|---|---|---|---|---|
| `system` | 1,836,347,392 | 1.71 GiB | `/` (dm-4) | hashtree in `vbmeta_system` |
| `product` | 945,614,848 | 901.8 MiB | `/product` (dm-5) | hashtree in `vbmeta_system` |
| `vendor` | 620,224,512 | 591.5 MiB | `/vendor` (dm-6) | hashtree in `vbmeta` |
| `csc` | 367,349,760 | 350.3 MiB | `/csc` (dm-2) | (fstab `logical`, no avb flag) |

**Remaining 68 partitions** (`name=node:size`; `fastboot_getvar_all.txt` + `by_name_map.txt`):

```
ALIGN_TO_128K_1=sdd1:104 KiB | ALIGN_TO_128K_2=sdf1:104 KiB | abl=sde8:1 MiB
ablbak=sde27:1 MiB | apdp=sde41:256 KiB | bluetooth=sde5:1 MiB
bluetoothbak=sde24:1 MiB | bootbak=sde38:64 MiB | cache=sda12:512 MiB
catecontentfv=sde54:1 MiB | catefv=sde53:512 KiB | cateloader=sde47:2 MiB
cdt=sdd2:128 KiB | cmnlib=sde11:512 KiB | cmnlib64=sde12:512 KiB
cmnlib64bak=sde31:512 KiB | cmnlibbak=sde30:512 KiB | ddr=sdd3:1 MiB
devcfg=sde13:128 KiB | devcfgbak=sde32:128 KiB | dip=sde40:1 MiB
dsp=sde9:32 MiB | dspbak=sde28:32 MiB | dtbobak=sde35:24 MiB
hyp=sde3:512 KiB | hypbak=sde22:512 KiB | imagefv=sde17:2 MiB
imagefvbak=sde36:2 MiB | keymaster=sde10:512 KiB | keymasterbak=sde29:512 KiB
keystore=sda4:512 KiB | limits=sde44:4 KiB | log=sda7:64 MiB
logdump=sde56:64 MiB | logfs=sde46:8 MiB | mdtp=sde7:32 MiB
mdtpbak=sde26:32 MiB | mdtpsecapp=sde6:4 MiB | mdtpsecappbak=sde25:4 MiB
modem=sde4:200 MiB | modembak=sde23:200 MiB | multiimgoem=sde49:32 KiB
multiimgqti=sde50:32 KiB | oem=sda6:64 MiB | qupfw=sde14:64 KiB
qupfwbak=sde33:64 KiB | rawdump=sde55:128 MiB | rpm=sde1:512 KiB
rpmbak=sde20:512 KiB | secdata=sde52:28 KiB | splash=sde43:32.64 MiB
spunvm=sde42:8 MiB | ssd=sda1:8 KiB | storsec=sde48:128 KiB
toolsfv=sde45:1 MiB | tz=sde2:4 MiB | tzbak=sde21:4 MiB
uefisecapp=sde18:2 MiB | uefisecappbak=sde37:2 MiB | uefivarstore=sde51:512 KiB
vbmeta_systembak=sda15:64 KiB | vbmetabak=sde34:64 KiB | vsm_reserve1=sda8:16 MiB
vsm_reserve2=sda9:4 MiB | xbl=sdb1:3.50 MiB | xbl_config=sdb2:128 KiB
xbl_configbak=sdc2:128 KiB | xblbak=sdc1:3.50 MiB
```

LUNs (`refs/backup/proc_partitions.txt`): `sda` 61,386,752 KiB = 58.54 GiB; `sdb` 8 MiB; `sdc` 8 MiB; `sdd` 8 MiB; `sde` 1 GiB; `sdf` 20 MiB → ~59.6 GiB total (64 GB-class UFS, `4804000.ufshc`).

## 6. AVB / verified boot

| Item | Value | Source |
|---|---|---|
| Bootloader AVB | `ro.boot.avb_version=1.1`; `androidboot.vbmeta.avb_version=1.0`; `hash_alg=sha256`; `invalidate_on_error=yes`; `veritymode=enforcing`; `verifiedbootstate=green`; `device_state=locked` | getprop; `refs/backup/proc_cmdline.txt` |
| Bootloader `vbmeta.size` / `digest` | **9024 B** / `9d4be4df658e9ddd4fc16ca6714f93a97bd20c4caf272a2dc0090cdd7394d2b8` | cmdline / getprop |
| What the digest is | SHA-256 over the 3-blob chain **vbmeta (4800) ‖ recovery-embedded vbmeta (2112) ‖ vbmeta_system (2112) = 9024 B** — reproduced exactly (not sha256 of `vbmeta.img` alone, which is `eee25c9d…`) | verified from `refs/backup/vbmeta.img`, `vbmeta_system.img`, `recovery.img.gz` |
| `vbmeta` (`vbmeta.img`, 4,800 B) | `AVB0`, libavb 1.0, **SHA256_RSA4096**, rollback_index 0, flags 0, rloc 0, pk 1032 B (4096-bit); chains: `recovery` (rloc 1, RSA-4096 1032 B), `vbmeta_system` (rloc 2, RSA-2048 520 B); props `vendor`/`boot` os_version 10, security_patch 2020-12-01 | parsed (header/descriptor) |
| `vbmeta_system` (2,112 B, `sda13`) | libavb 1.0, **SHA256_RSA2048**, **rollback_index 1606780800 (= 2020-12-01)**, flags 0, pk 520 B; props `product`/`system` os_version 10, patch 2020-12-01 | parsed |
| recovery embedded vbmeta @22,249,472 | 2,112 B, **SHA256_RSA4096**, rollback_index 1, flags 0, pk 1032 B | parsed from `recovery.img.gz` |
| boot embedded vbmeta @12,726,272 | 704 B, algorithm **NONE** (hash-only), rollback_index 0, pk 0; props `boot` patch 2020-12-01 | parsed from `boot.img.gz` |
| Hash descriptors (recomputed → verified) | `boot` image 12,726,272 B sha256; `dtbo` image 117,968 B sha256; `recovery` image 22,249,472 B sha256 | sha256(salt‖image) == digest ✓ |
| Hashtree descriptors (dm-verity v1, sha1, 4096/4096 blocks, 2 FEC roots, flags 0) | `vendor` image 610,353,152 B (tree 4,816,896, fec 4,866,048); `product` 930,607,104 B (tree 7,331,840, fec 7,421,952); `system` 1,807,282,176 B (tree 14,237,696, fec 14,401,536) | parsed from vbmeta blobs |
| Other | `ro.wt.system_verity=true`; AVB flags 0 → verification + verity enabled | getprop; parsed |

## 7. `fastboot getvar all` — non-partition variables (captured 0.018 s; 85 partition-type/size pairs)

| Variable | Value | | Variable | Value |
|---|---|---|---|---|
| `model-name` | `juniper` | | `unlocked` | **`no`** |
| `product` | `trinket` | | `secure` | `yes` |
| `serialno` | `1387a80d0013` | | `is-userspace` | `no` |
| `hw-revision` | `10000` | | `variant` | `SM_ UFS` |
| `kernel` | `uefi` | | `max-download-size` | `804263936` (0x2FF01800, ~767 MiB) |
| `battery-voltage` | `4341` (mV) | | `battery-soc-ok` | `yes` |
| `off-mode-charge` | `0` | | `charger-screen-enabled` | `0` |
| `parallel-download-flash` | `yes` | | `support-erase-frp` | `yes` |
| `version-bootloader` | *(empty)* | | `version-baseband` | *(empty)* |
| `erase-block-size` | `0x1000` | | `logical-block-size` | `0x1000` |

**Not present** in the capture: `current-slot`, `slot-count`, `has-slot:*`, `is-logical:*`, `oem device-info` (none exist for this A-only device / were not emitted; `oem device-info` handler exists in ABL per `root/abl_dec/agent_fastboot_reach_findings.md` §2). `all:` followed by `Finished.` Source: `fastboot_getvar_all.txt`.

## 8. Bootloader / ABL

- ABL partition `abl` = `sde8`, 1 MiB (`ablbak` `sde27`, 1 MiB). Image: QcomModulePkg **LinuxLoader** UEFI PE32+ ARM64, 479,232 B (`root/firmware/abl_unpacked2/abl_pe.efi`; from A5 package), build **`Dec  8 2020 18:33:08`**, `DEBUG_CLANG35`, path `/home/vsmart/qb10_8815/workspace/JUNIPER_OPEN/android/out/target/product/juniper/obj/ABL_OBJ/…`. Fastboot `version-bootloader` is blank; `ro.bootloader=unknown`. Sources: strings in `abl_pe.efi`; `root/abl_dec/agent_vsm_auth_findings.md` §3.1 (`vsm getinfo` `build_time=Dec  8 2020 18:33:06`); getprop.
- 25 registered fastboot commands (`root/abl_dec/agent_fastboot_reach_findings.md` §2). Unauthenticated state-changing reachability: `oem enable/disable-charger-screen`, `oem off-mode-charge 0|1` → VB write of ABL device-info block (`byte_6A987` only), `oem select-display-panel`, `reboot-*`. Unlock byte is `byte_6A985` (device-info block `unk_6A978 + 0x0D`); unlock setter `sub_22A08` reachable only via VSM-verified session (`sub_3AAC4`) or UI timer path (not reachable from fastboot). Sources: `agent_vsm_auth_findings.md`, `agent_fastboot_reach_findings.md`, `agent_abl_vuln_findings.md`.
- Boot cmdline essentials (`refs/backup/proc_cmdline.txt`): `androidboot.hardware=qcom`, `console=ttyMSM0,115200n8`, `buildvariant=user`, `verifiedbootstate=green`, `keymaster=1`, `vbmeta.device=PARTUUID=ffaf4694-a608-3498-1ad5-1c7ba6919ce6`, `veritymode=enforcing`, `bootdevice=4804000.ufshc`, `serialno=1387a80d0013`, `buyercode=RUS`, `nfc=true`, `secureboot=yes`, `baseband=msm`, `hwversion=MP1.0`, `board_id=K89441BA1_BLK`, `bootreason=hard-reset`, `dtbo_idx=0`, `dtb_idx=7`.

## 9. Caveats / traps

- **Three serials** (§2): fastboot/`ro.phone.serialno` `1387a80d0013` vs Android `BKG00129482` vs PCB `S02F010660001404` — all legitimate, different fields.
- Bootloader-reported `vbmeta.size=9024` / digest is the **3-blob chain**, not the 4,800-byte `vbmeta.img` (§6).
- `refs/_vbmeta.img` / `_vbmeta_system.img` are from the older **A3** OTA (patch 2020-10-01; `vbmeta_system` rollback 1601510400) — **not** the phone's image. `refs/backup/vbmeta*.img` are the phone's **A5** images (2020-12-01; rollback 1606780800).
- `device_tree_extracted/props/*.prop` carry `juniper_open` / `V441A_OPN_U_A5_201208` fingerprints (extracted from the open-variant OTA), not the phone's `juniper_rus` — use `refs/backup/getprop.txt` for phone properties.
- `ro.boot.hardware.nfc=false` coexists with `ro.boot.nfc=true` and `ro.boot.product.hardware.sku=nfc`.
- `devinfo` all-zero and `oeminfo` = `RUS` only; `misc` currently holds `bootonce-bootloader`.

## Sources

`fastboot_getvar_all.txt`; `refs/backup/{getprop.txt,proc_cmdline.txt,proc_partitions.txt,lpdump.txt,by_name_map.txt,ls_by_name.txt,SHA256SUMS.txt}`; `refs/backup/{vbmeta.img,vbmeta_system.img,vbmeta.img,recovery.img.gz,boot.img.gz,dtbo.img.gz,devinfo.img,oeminfo.img,misc.img}`; `device_tree_juniper/{BoardConfig.mk,recovery.fstab}`; `device_tree_extracted/{SUMMARY.md,hardware/proc_version.txt,partitions/df.txt}`; `root/firmware/abl_unpacked2/abl_pe.efi`; `root/abl_dec/{agent_abl_vuln_findings.md,agent_fastboot_reach_findings.md,agent_vsm_auth_findings.md,agent_leak_findings.md,agent_heap_layout_findings.md,agent_exploit_design.md}`; `refs/stock_recovery_notes.md`; `POST_REBOOT_RUNBOOK.md`; `NEXT_STEPS.md`.
