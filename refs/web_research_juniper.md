# Vsmart Joy 4 (`juniper`) — community resources for TWRP / custom ROM / firmware

Research date: 2026-12-18. Scope: web + GitHub search for existing TWRP/recovery trees, LineageOS/custom
ROM device trees, kernel sources, firmware dumps, and public builds/guides for the Vsmart Joy 4
(`juniper`, `juniper_open` / `juniper_rus`, SM6125 / trinket, Android 10, build
`QKQ1.200603.001.V441E_RUS_U_A5_201208`).

## TL;DR

* **No public juniper-specific TWRP device tree, OrangeFox/PBRP tree, LineageOS/custom-ROM device tree,
  or kernel source exists** (GitHub repo search, GitHub code search, DuckDuckGo, 4PDA, GSMForum, XDA all
  checked). `juniper` appears on GitHub only as a *firmware dump* and *build.prop* snapshots.
* **What does exist**
  * One complete firmware dump: `THE-Neutron/vsmart_juniper_dump` (Android 10, `V441A_OPN_U_A3_201022`,
    1.6 GB, includes boot/kernel/ramdisk, dtbo + dts, `tz.img`, system/vendor/product, ikconfig, dts dump).
  * Official OTA zip URLs posted on 4PDA: the exact Russian build on this phone
    (`V441E_RUS_U_A5_201208`, already downloaded locally as `root/firmware/google_ota_673c346d.zip`) and the
    Android 11 Vietnamese/“open” build (`V441A_OPN_U_B8_210521`, `update.zip` local is the Android 10 open `A3` build).
  * xdafirmware.com Google Drive mirror `Vsmart_Joy_4_Qual_3.0_OTA.zip` (identical to the local
    `root/firmware/Vsmart_Joy_4_Qual_3.0_OTA.zip`, whose inner `Firmware/update.zip` is the `V441A_OPN_U_A3_201022` OTA).
  * 4PDA thread #1012846 (291 pages, only a discussion thread, no development sub-forum); GSMForum thread
    #347161 (EDL test points, paid dump/backup, loader in `emmc_tool2`).
* **Best base device tree: none for juniper → build a fresh tree** using the **Xiaomi Redmi Note 8
  (`ginkgo`) TWRP tree as the structural template** (same SM6125/trinket, A-only, dynamic partitions with
  `super`, same 4.14 kernel family) — specifically `TeamWin/android_device_xiaomi_ginkgo` (`android-12.1`)
  and/or `mauronofrio/android_device_xiaomi_ginkgo` (`android-9.0`), plus
  `LineageOS/android_device_xiaomi_ginkgo` (`lineage-17.1`/`lineage-20`) and
  `xiaomi-trinket/android_device_xiaomi_trinket-common` (`ruby`) for common bits. Secondary reference:
  `TeamWin/android_device_xiaomi_laurel_sprout` (Mi A3, SM6125, but A/B recovery-as-boot — only the
  trinket-specific pieces are reusable). If a built kernel is ever needed,
  `LineageOS/android_kernel_xiaomi_sm6125` (`lineage-17.1` for Android 10) is the closest SM6125 CAF 4.14 base.
  Reuse juniper's **prebuilt stock kernel** (`4.14.117-perf`, `CONFIG_ARCH_TRINKET=y`) for the first TWRP build —
  the ginkgo TWRP trees already use the `TARGET_PREBUILT_KERNEL` + `BOARD_PREBUILT_DTBOIMAGE` approach.

---

## 1. Juniper-specific resources

### 1.1 `THE-Neutron/vsmart_juniper_dump` — full firmware dump (GitHub)

* URL: https://github.com/THE-Neutron/vsmart_juniper_dump
* Only branch (default): `juniper_open-user-10-QKQ1.200603.001-V441A_OPN_U_A3_201022-release-keys`
* Repo size 1,666,396 KB; commits all dated 2022-02-08 (`Add system…`, `Add apps…`, `Add vendor…`,
  `Add extras…`); produced by *Phoenix Firmware Dumper* (DroidDumps/phoenix_firmware_dumper).
* README: `Manufacturer: vsmart, Platform: trinket, Codename: juniper, Brand: vsmart, Flavor: juniper_open-user,
  Release Version: 10, Id: QKQ1.200603.001, Incremental: V441A_OPN_U_A3_201022, A/B Device: false`.
* Contents (verified through the GitHub contents API):
  * `boot/` — `kernel` (11,396,501 B), `dtb.img` (512,494 B), `ramdisk.packed` (809,598 B), `ramdisk/`, `img_info`
  * `bootRE/` — `boot.elf` (38,186,611 B), `ikconfig` (156,165 B):
    `Linux/arm64 4.14.117 Kernel Configuration`, `CONFIG_LOCALVERSION="-perf"`, `CONFIG_ARCH_TRINKET=y`
  * `bootimg/` — `00_kernel` (12,214,272 B), `08_dtbdump_Qualcomm_Technologies,_Inc._TRINKET_SoC.dtb` (336,057 B),
    `09_dtbdump__1jyz].dtb` (54,382,271 B, a malformed dump artifact)
  * `bootdts/` — `08_dtbdump_Qualcomm_Technologies,_Inc._TRINKET_SoC.dts` (425,667 B) (+ generic dumps of other SoCs)
  * `dtbo.img` (25,165,824 B), `dtbo/00_kernel` (64 B), `dtbo/01_dtbdump_qcom,trinket-qrd.dtb` (25,165,760 B),
    `dtbodts/01_dtbdump_qcom,trinket-qrd.dts` (185,599 B)
  * `tz.img` (2,002,944 B)
  * `modem/` (`image/`, `verinfo/`)
  * `product/` — `build.prop` (`ro.product.build.fingerprint=vsmart/juniper_open/juniper:10/QKQ1.200603.001/V441A_OPN_U_A3_201022…`), app/bin/etc/framework/lib/lib64/media/overlay/priv-app/usr/csc
  * `system/` — `init.rc` (34,641 B), `init.recovery.qcom.rc` (3,343 B), `init.environ.rc`, `init.usb.rc`, `init.usb.configfs.rc`, `odm/`, `res/`, `default.prop`… (note: the repo root looks like a flattened ramdisk+system extraction; `system/` has 18 entries, `product/` 12, `vendor/` 14)
  * `vendor/` — `build.prop` (7,787 B), `manifest.xml` (30,960 B), `etc/fstab.qcom`, `etc/charger_fstab.qti`, `etc/init`, `firmware/`, `lib/`, `lib64/`, `odm/etc/build.prop`, `radio/`, `rfs/`, `ueventd.rc`
  * `board-info.txt`:
    ```
    require version-baseband=4.3.1-00376-NICOBAR_GEN_PACK-1.326116.1
    require version-trustzone=TZ.XF.5.1.1-00098
    require version-vendor=1603286450
    ```
  * `all_files.txt` (466,164 B), `join_split_files.sh`, `boot.img.aa` (49,283,072 B) + `boot.img.ab` (17,825,792 B) = 64 MiB boot image.

**Use for the device tree:** stock kernel + ramdisk + dtb (`boot/`), `ikconfig`, `fstab.qcom`,
`init.recovery.qcom.rc`, `dtbodts/01_dtbdump_qcom,trinket-qrd.dts`, `vendor/build.prop`, `tz.img` for comparison.

### 1.2 Build.prop archives (three juniper builds)

* `oujunke/PlayInterityPIFs` — folders under `vsmart/juniper/`:
  * `juniper_open-user-10-QKQ1.200603.001-V441A_OPN_U_A3_201022-release-keys/` (`build.prop`, `vendor-build.prop`, `custom.pif.json`)
  * `juniper_open-user-10-QKQ1.200603.001-V441A_OPN_U_A5_201208-release-keys/`
  * `juniper_open-user-11-RKQ1.201105.002-V441A_OPN_U_B8_210521-release-keys/`
  URL: https://github.com/oujunke/PlayInterityPIFs
* `xdaGari/tadiphone-buildprop-archive` —
  `.other/vsmart/juniper/juniper_open-user-11-RKQ1.201105.002-V441A_OPN_U_B8_210521-release-keys/`
  (`product.build.prop`, `system_ext.build.prop`, `vendor.build.prop`, `vendor.odm.etc.build.prop`, `system.system.build.prop`)
  URL: https://github.com/xdaGari/tadiphone-buildprop-archive
* These confirm the Android 11 build for `juniper_open` is `V441A_OPN_U_B8_210521` on `RKQ1.201105.002`.

### 1.3 Official OTA zips (from the 4PDA thread header)

Fetched via `scrapling.make_request` on https://4pda.to/forum/index.php?showtopic=1012846 (page 1) and
the linked posts:

* **Post #193** (https://4pda.to/forum/index.php?showtopic=1012846&view=findpost&p=103141515), link label
  “Прошивка для recovery” — actually the official Android 10 Russian update OTA
  “Обновление ПО Vsmart Joy 4 NFC Rus (120850055)”:
  `https://android.googleapis.com/packages/data/ota-api/package/673c346dd5d36a22430fb0245cc1746df4fa58d2.zip`
  → local copy `root/firmware/google_ota_673c346d.zip`. Verified: `META-INF/com/android/metadata`
  `post-build=vsmart/juniper_rus/juniper:10/QKQ1.200603.001/V441E_RUS_U_A5_201208:user/release-keys`,
  SPL 2020-12-01 — **exactly the build currently on the phone**.
  It contains `boot.img`, `firmware-update/` (cmnlib, cmnlib64, hyp, km4→keymaster, tz, xbl_config,
  vbmeta_system.img, uefi_sec.mbn, qupv3fw, imagefv…), `system/vendor/product/csc` `.new.dat.br`,
  `dynamic_partitions_op_list`, `compatibility.zip`. **No `recovery.img`** (recovery partition is not
  updated by the OTA).
* **Post #2255** (https://4pda.to/forum/index.php?showtopic=1012846&view=findpost&p=107422333), guide
  “Инструкция по установке VOS 4, android 11” (Vietnam build, no NFC, no rollback, “разблокировать
  загрузчик пока нет” as of 2021-06): firmware link
  `https://android.googleapis.com/packages/ota-api/package/b509d2a5eb4453eeb6e8c3c8930f84ace0342478.zip`
  (apply via stock recovery `apply update from SD card` or `adb sideload android11.zip`).
  Likely corresponds to `V441A_OPN_U_B8_210521` (per build.prop archives above; not byte-verified).
* Local `root/firmware/update.zip` (1,760,474,269 B) = the payload inside xdafirmware's wrapper:
  metadata `post-build=vsmart/juniper_open/juniper:10/QKQ1.200603.001/V441A_OPN_U_A3_201022:user/release-keys`,
  SPL 2020-10-01. Identical size to `Firmware/update.zip` inside `Vsmart_Joy_4_Qual_3.0_OTA.zip`.

OTA `dynamic_partitions_op_list` (Android 10, both builds):
`group qti_dynamic_partitions` max size 4,827,643,904 B; members `product` (945,614,848), `vendor`
(620,224,512), `system` (1,836,347,392), `csc` (367,349,760). Note **`csc` is a Vsmart-specific dynamic
partition** that a juniper recovery.fstab/board config must know about.

### 1.4 Firmware mirrors and repair threads

* **xdafirmware.com** — https://xdafirmware.com/vsmart-joy-4/ (fetched): file
  `Vsmart_Joy_4_Qual_3.0_OTA.zip`, 1.6 GB, “flash from recovery”.
  Mirror 1 (free, Google Drive): https://drive.google.com/file/d/1yEnQL7sn2kHgCAWs4I8aQeINHVDGz3xD/view
  Mirror 2 (paid): https://firmwaredrive.com/index.php?a=downloads&b=file&id=66771
* **firmwaredrive.com** — https://firmwaredrive.com/folders/32413 (fetched): single file
  `Vsmart_Joy_4_Qual_3.0_OTA.zip`, 1.63 GB, https://firmwaredrive.com/files/66771 (paid).
* **GSMForum** — https://gsmforum.ru/threads/vsmart-joy-4-juniper-4-testpointy-i-proshivka-damp.347161/
  (“VSmart Joy 4 [juniper] 4 тестпоинты и прошивка + дамп”, 2024-11-11, Radiotrance) — fetched: loader
  exists in `emmc_tool2`, EDL/Sahara backup + dump behind paid access; Sahara `HW_ID:
  0x0010A0E1016E0000 (VinSmart)`. Hardware-repair oriented (SM6125 reball), no TWRP/ROM.
* **4PDA** — https://4pda.to/forum/index.php?showtopic=1012846 (“Vsmart Joy 4 — Обсуждение”, 291 pages,
  since 2020-12-18). Header links: Vsmart USB drivers, working GCam, notification LED mod, partial NFC fix,
  teardown (Vietnamese), manual VOS 4 (Android 11, no NFC) upgrade, engineering-menu entry, FPS test,
  “Прошивка для recovery” (= the OTA above), launcher fix, mini-FAQ (`p=106052459`). The author of the
  first posts already asked for “прошивки, рут и рекавери” (Dec 2020) — none appeared in the header.
  No separate 4PDA “Прошивки”/“Разработка” sub-forum for juniper was found.
  (4PDA blocks `ddg-search.fetch_content` with 403; `scrapling.make_request` works.)
* **droidrecovery.com** — https://droidrecovery.com/vsmart-joy-4-recovery-mode/ (fetched): only stock
  recovery/fastboot key combinations and `adb reboot recovery|bootloader`. No custom recovery.
* **voz.vn** — https://voz.vn/t/up-rom-vsmart-joy-4.746617/ (“Up rom Vsmart Joy 4”, Vietnamese; seen in
  search results, not fetched). Likely another VOS flashing thread, not development.
* **NeFeroN's PortHub (SourceForge)** — “Vsmart Joy 4 - VOS 4.0.zip” under `Vsmart/Joy/`
  (https://sourceforge.net/projects/neferon-s-porthub/files/Vsmart/Joy/ — fetch returned 403; search
  snippet describes the project as “Ports by NeFeroN for Whyred”). It is a VOS 4.0 **port for other
  devices**, not a juniper ROM; not usable for the device tree.

---

## 2. Vsmart TWRP / device trees that DO exist (other models — style/structure references only)

None of these target SM6125/trinket; they are useful only as examples of Vsmart-specific conventions
(partition names, fstab, product makefiles).

| Repo | Device | Default branch / branches | Notes |
|---|---|---|---|
| https://github.com/nhglong/twrp_device_vsmart_casuarina | Vsmart Joy 3 / Joy 3+ (V430A, `casuarina`) | `twrp-11.0` | `TARGET_BOARD_PLATFORM := msm8953` (SDM450-class — NOT trinket), `TARGET_BOOTLOADER_BOARD_NAME := MSM8953`, prebuilt kernel, `twrp_casuarina.mk`, `twrp.fstab` |
| https://github.com/hyperion70/twrp_device_vsmart_casuarina | same | default `android-10`; branches `android-10`, `main` | older TWRP base |
| https://github.com/long266/twrp_device_vsmart_casuarina | same | default `twrp-10`; branches `ofox-10`, `twrp-10`, `twrp-11-wip` | TWRP + OrangeFox variants |
| https://github.com/long266/twrp_device_vsmart_willowpro | Vsmart Star 4 (`willowpro`, MT6765) | default `fox_10.0` | OrangeFox tree |
| https://github.com/twrpdtgen/android_device_vsmart_willowpro | Vsmart Star 4 | (generated by twrpdtgen) | example of auto-generated Vsmart tree |
| https://github.com/PitchBlackRecoveryProject/android_device_vsmart_V620A-pbrp | Vsmart Active 3 (V620A) | — | PBRP tree |
| https://github.com/thinhx2/android_device_vsmart_V620A-pbrp | V620A | `android-9.0` | |
| https://github.com/thinhx2/android_device_vsmart_V620A | V620A | `mkq` | |
| https://github.com/thinhx2/android_vendor_vsmart_V620A | V620A vendor | `mkq` | |
| https://github.com/thinhx2/android_device_vsmart_sm6150-common | Vsmart sm6150 common | `mkq` | common tree pattern |
| https://github.com/thinhx2/android_vendor_vsmart_sm6150-common | sm6150 common vendor | `master` | |
| https://github.com/thinhx2/android_device_vsmart_V530A-twrp | Vsmart Star 5 (V530A) | `master` | |
| https://github.com/thinhx2/android_device_vsmart_V530A (and `android_vendor_vsmart_V530A`) | V530A | `master` | |
| https://github.com/thinhx2/android_device_vsmart_V420A-TWRP | Vsmart Joy 2+ (V420A) | `master` | |
| https://github.com/thinhx2/android_device_vsmart_V430A-TWRP | V430A | `master` | |
| https://github.com/thinhx2/android_device_vsmart_V320A_TWRP, `..._V330A_TWRP`, `..._V230A-twrp`, `..._V220A-twrp` (as `androd_device_Vsmart_V220A-twrp`), `..._V740A`, `..._live-twrp`, `..._zangyapro-twrp`, `..._PQ4001-twrp`, `..._abies`, `..._jacaranda5g`, `..._poinciana` | various Vsmart phones | mostly `master`/`main` | thinhx2 is the main Vsmart device-tree collector (Vietnamese) |

`gh search repos "juniper twrp"`, `"juniper android device tree"`, `"twrp_juniper"`, `gh search code
"twrp_juniper"` → **0 juniper hits**.

---

## 3. Kernel sources and ROM trees

### 3.1 Vsmart official / leaked sources (none are trinket)

* GitHub org **`bq`** (VinSmart's GitHub org — https://github.com/orgs/bq/repositories): only older
  devices — `bq/joy-1`, `bq/joy-1-Plus`, `bq/active-1`, `bq/active-1-Plus` (kernel source), and WLAN
  driver repos `bq/wlan_module_qcom`, `bq/wlan_module_qcom_vsmart`, `bq/qca-wifi-host-cmn_vsmart`,
  `bq/fw-api_vsmart`; plus bq-branded legacy products. **No juniper / SM6125 repo.**
* **`thinhx2`** (https://github.com/thinhx2) — many Vsmart trees (see table) plus:
  * `thinhx2/msm-4.9` — “Vsmart kernel leaked source” (msm-4.9, not 4.14/trinket)
  * `thinhx2/android_kernel_vsmart_casuarina-open` — default `master` (README only); branches
    `casuarina_open_q` (Makefile: `VERSION=4, PATCHLEVEL=9, SUBLEVEL=206`; defconfigs `CASUARINA_OPEN_Q_defconfig`,
    `PINE-OPEN-Q_defconfig`, `msm8953*`, `sdm670*`), `LA.UM.8.6.2.r2-01900-89xx.0`
  * `thinhx2/android_kernel_vsmart_sdm660` — default `ten`; Makefile 4.4.165 (“Rebase Kernel Source Belongs to Vsmart SDM660 Devices”)
  * `thinhx2/vsmart_NARA_DxE` — “Uefi bootloader” (unrelated platform)
* `log1cs/android_kernel_vsmart_msm8953` (CAF tag LA.UM.7.6.2.r1-08800-89xx.0)
* `LumiPlayground/proprietary_vendor_vsmart_msm8953-common` (msm8953 common vendor tree)
* `Linux-On-Sdm6Series/kernel_vsmart_PQ6001` (Vsmart Active 1)
* **No Vsmart trinket/SM6125 kernel source found anywhere** (GitHub code search for `juniper_rus`,
  `V441E`, `juniper_open` only returned build.prop archives).

### 3.2 GSI / custom ROMs

* `romgsivn/Vsmart` — https://github.com/romgsivn/Vsmart — VOS GSI for Treble devices; releases:
  `vos3.0` (VOS 3.0 for Vsmart Joy 2+, 2020-07-10), `pixel` (Android 10 Pixel ROM for Vsmart devices),
  `joy3` (Vsmart Joy 3 full OTA). Generic GSI — could be booted on juniper only after the bootloader is
  unlocked / with a working recovery, not a device tree.
* No LineageOS / crDroid / ArrowOS / PixelExperience tree for `vsmart`/`juniper` exists.

---

## 4. SM6125 / trinket templates (for building the juniper tree from scratch)

### 4.1 Recommended primary templates (A-only + dynamic `super` + trinket)

| Repo | Branches | What it gives |
|---|---|---|
| https://github.com/TeamWin/android_device_xiaomi_ginkgo | default `android-12.1` | Official TWRP tree for Redmi Note 8 (`ginkgo`, SM6125, A-only, dynamic partitions). BoardConfig: `TARGET_PREBUILT_KERNEL := prebuilt/Image.gz`, `BOARD_PREBUILT_DTBOIMAGE := prebuilt/dtbo.img`, `BOARD_INCLUDE_RECOVERY_DTBO := true`, `BOARD_AVB_RECOVERY_*`, `BOARD_SUPER_PARTITION_*`, `BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST := odm product system system_ext vendor`, `qti_dynamic_partitions` group, `TARGET_RECOVERY_FSTAB := recovery/root/system/etc/recovery.fstab`, `BOARD_BOOTIMAGE_PARTITION_SIZE := 134217728`, `BOARD_RECOVERYIMAGE_PARTITION_SIZE := 67108864` |
| https://github.com/mauronofrio/android_device_xiaomi_ginkgo | default `android-9.0` | Older TWRP tree (prebuilt `Image.gz-dtb`, `dtbo.img`, `BOARD_RECOVERYIMAGE_PARTITION_SIZE := 67108864`, `RECOVERY_SDCARD_ON_DATA`, `TARGET_RECOVERY_QCOM_RTC_FIX`) — simpler starting point |
| https://github.com/LineageOS/android_device_xiaomi_ginkgo | `lineage-17.1`, `18.1`, `19.1`, `20`, `22.2`, `23.x`, `24.0` (default) | Full Android-side tree (device.mk, init, sepolicy, overlays, proprietary-files, extract-files) — best source for the `device/vsmart/juniper` product makefiles and recovery init/sepolicy on Android 10/11 |
| https://github.com/xiaomi-trinket/android_device_xiaomi_trinket-common | default `ruby` | Shared trinket common tree (BoardConfigCommon.mk, configs, init, lights, overlays, sepolicy, system.prop, proprietary-files.txt) |
| https://github.com/LineageOS/android_kernel_xiaomi_sm6125 | `lineage-17.1` (Android 10) … `lineage-24.0` (default) | SM6125 CAF 4.14 kernel source — only if a compiled kernel is needed |

Other mirrors of the same trinket/common trees: `ArrowOS-Devices/android_device_xiaomi_trinket-common`,
`ginkgo-dev/android_device_xiaomi_trinket-common`, `xiaomi-ginkgo/android_device_xiaomi_ginkgo`,
`crdroidandroid/android_device_xiaomi_ginkgo`, `abhishekfire08/android_device_xiaomi_ginkgo-twrp`,
`sudo-journey/twrp_device_xiaomi_ginkgo`, `azzazza/xiaomi_ginkgo_twrp-9`.

### 4.2 Secondary reference (same SoC, different partition scheme)

| Repo | Branches | Caveat |
|---|---|---|
| https://github.com/TeamWin/android_device_xiaomi_laurel_sprout | default `android-9.0` | Mi A3, SM6125 — but `BOARD_USES_RECOVERY_AS_BOOT := true` (A/B recovery-as-boot) → do **not** copy partition logic; useful only for trinket kernel/dtbo/init details |
| https://github.com/LineageOS/android_device_xiaomi_laurel_sprout | `lineage-22.2`…`lineage-24.0` | Android-side reference |
| https://github.com/Nikesh001/android_device_xiaomi_laurel_sprout-twrp, `romreviewer/android_device_xiaomi_laurel_sprout` | — | TWRP trees for Mi A3 |
| Realme 5 (`RMX1911`/`r5q`, SM6125): `realme-trinket-organization/android_device_realme_RMX1911` (`lineage-17.1`), `Realme-RMX1911/device_realme_RMX1911` (`pie`), `AndroidBlobs/kernel_realme_RMX1911` | | Realme 5 is close in SoC but check partition scheme before copying (Realme ships ColorOS dynamic layout) |

---

## 5. Device facts gathered on the host side (for the juniper tree)

From `adb shell` on the connected phone (`BKG00129482`) and from the local OTA zips
(`root/firmware/`), 2026-12-18:

* `getprop`: `ro.product.device=juniper`, `ro.build.fingerprint=vsmart/juniper_rus/juniper:10/QKQ1.200603.001/V441E_RUS_U_A5_201208:user/release-keys`,
  `ro.boot.dynamic_partitions=true`, `ro.boot.dtbo_idx=0`, `ro.build.ab_update` empty, `ro.boot.slot_suffix` empty → **A-only**.
* Partition table (`/dev/block/bootdevice/by-name/`, sector = 512 B):
  * `boot` → `sde19`, 131072 sectors = **64 MiB**; `bootbak` → `sde38`
  * `recovery` → `sda11`, 196608 sectors = **96 MiB** (dedicated recovery partition exists; not touched by OTA)
  * `dtbo` → `sde16`, 49152 sectors = **24 MiB**; `dtbobak` → `sde35`
  * `super` → `sda14`, 9437184 sectors = **4.5 GiB** (dynamic: system, vendor, product, csc)
  * `vbmeta` → `sde15` (128 sectors = 64 KiB), `vbmeta_system` → `sda13` (128 sectors), both with `*bak`
  * `metadata` → `sda16` (16 MiB), `userdata` → `sda17` (111,683,224 sectors), `misc` → `sda3`, `persist` → `sda2`,
    `modem` → `sde4` (409600 sectors = 200 MiB), `modembak` → `sde23`
  * Boot-chain copies with `*bak`: `abl`(sde8)/`ablbak`(sde27), `xbl`(sdb1)/`xblbak`(sdc1), `xbl_config`(sdb2)/`xbl_configbak`(sdc2), `tz`(sde2)/`tzbak`(sde21),
    `hyp`(sde3)/`hypbak`(sde22), `keymaster`(sde10)/`keymasterbak`(sde29), `cmnlib`, `cmnlib64`, `devcfg`, `dsp`, `imagefv`,
    `uefisecapp`, `qupfw`, `bluetooth`, `mdtp`, `mdtpsecapp`
  * Vsmart/OEM extras: `vsm_reserve1`, `vsm_reserve2`, `oeminfo`, `devinfo`, `oem`, `splash`, `rawdump`, `logdump`,
    `logfs`, `catefv`, `catecontentfv`, `cateloader`, `multiimgoem`, `multiimgqti`, `spunvm`, `storsec`, `uefivarstore`,
    `secdata`, `limits`, `apdp`, `dip`, `frp`, `fsc`, `fsg`, `modemst1/2`, `keystore`, `cache`(sda12), `log`(sda7),
    `ALIGN_TO_128K_1/2`, `cdt`, `ddr`, `toolsfv`
* Kernel: `Linux/arm64 4.14.117-perf`, `CONFIG_ARCH_TRINKET=y` (dump `bootRE/ikconfig`).
* OTA `updater-script` (both Android 10 zips): flashes `boot.img` to `by-name/boot`, updates firmware partitions
  (`cmnlib64`, `imagefv`, `cmnlib`, `hyp`, `keymaster`, `tz`, `xbl_config`, `vbmeta_system`, `uefisecapp`, `qupfw`…)
  from `firmware-update/`, and `system/vendor/product/csc` via `update_dynamic_partitions`. **No recovery.img.**

### Suggested tree skeleton (derived from TeamWin ginkgo + juniper facts)

```
device/vsmart/juniper/
  BoardConfig.mk        # DEVICE_PATH := device/vsmart/juniper
                        # TARGET_ARCH arm64 / TARGET_2ND_ARCH arm
                        # TARGET_PREBUILT_KERNEL := prebuilt/Image.gz-dtb (extract from stock boot.img / dump boot/kernel + dtb.img)
                        # BOARD_PREBUILT_DTBOIMAGE := prebuilt/dtbo.img (from juniper dtbo partition or dump dtbo.img)
                        # BOARD_INCLUDE_RECOVERY_DTBO := true
                        # BOARD_BOOTIMAGE_PARTITION_SIZE := 67108864
                        # BOARD_RECOVERYIMAGE_PARTITION_SIZE := 100663296   # 96 MiB, larger than ginkgo
                        # BOARD_DTBOIMG_PARTITION_SIZE := 25165824
                        # BOARD_SUPER_PARTITION_SIZE := 4831838208
                        # BOARD_SUPER_PARTITION_GROUPS := qti_dynamic_partitions
                        # BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST := system vendor product csc
                        # BOARD_QTI_DYNAMIC_PARTITIONS_SIZE := 4827643904
                        # TARGET_RECOVERY_FSTAB := recovery/root/system/etc/recovery.fstab (from vendor/etc/fstab.qcom + csc)
                        # TARGET_RECOVERY_PIXEL_FORMAT, TARGET_RECOVERY_QCOM_RTC_FIX, TARGET_NO_RECOVERY := false
  recovery/ / prebuilt/ / device.mk / omni_juniper.mk (or twrp_juniper.mk) / system.prop
  recovery.fstab / twrp.fstab
```

Android 10 base (`V441E_RUS_U_A5_201208`) is the consistent target for the phone's current build; the
Android 11 `V441A_OPN_U_B8_210521` OTA changes the vendor/recovery side and drops NFC — avoid mixing.

---

## 6. Search log (queries + outcome)

GitHub (`gh search repos` / `gh search code` / `gh api`, 2026-12-18):

* `gh search repos "vsmart juniper"` → `THE-Neutron/vsmart_juniper_dump` only.
* `gh search repos "juniper_open"`, `"vsmart_juniper"` → same dump repo only (plus unrelated Juniper Networks repos).
* `gh search repos "juniper twrp in:name,description,readme"`, `"juniper twrp"`, `"juniper android device tree"` → no Vsmart/juniper hit.
* `gh search code "juniper_rus"` → 0; `gh search code "V441E"` → unrelated; `gh search code "juniper_open"` / `"V441A_OPN"` → only `xdaGari/tadiphone-buildprop-archive` and `oujunke/PlayInterityPIFs`.
* `gh search repos "vsmart" --limit 100` → the list in §2 + bq org repos + `romgsivn/Vsmart`; no juniper.
* `gh api orgs/bq/repos` → legacy kernels/WLAN only.
* `gh api users/thinhx2/repos?per_page=100` → Vsmart trees in §2, kernels in §3.1; no trinket/juniper.
* `gh search repos "trinket-common"`, `"laurel_sprout"`, `"ginkgo twrp"`, `"realme 5 twrp"`, `"RMX1911"` → templates in §4.
* `gh api orgs/DroidDumps/repos`, `orgs/AndroidDumps/repos` (first 100 each) → no vsmart/juniper dump repos.
* `gh search repos "phoenix_firmware_dumper"` → `DroidDumps/phoenix_firmware_dumper` (the dumper used for the dump).

DuckDuckGo (`mcp__ddg-search__search`, 2026-12-18):

* `Vsmart Joy 4 kernel source juniper opensource` → only bq/joy-1 kernel, GSI, spec pages.
* `Vsmart Joy 4 TWRP custom recovery juniper` → Vsmart Joy 3 TWRP repos, droidrecovery generic page, nothing juniper.
* `Vsmart Joy 4 juniper кастомное рекавери TWRP 4pda` → 4PDA thread pages (st=620), generic TWRP guides.
* `Vsmart opensource source code kernel GPL site` → nothing Vsmart-specific (bq repos only).
* `Vsmart Joy 4 прошивка V441E_RUS скачать firmware juniper` → xdafirmware, firmwaredrive, mobilespecs, NeFeroN port, GSI.
* `"Vsmart Joy 4" TWRP OR OrangeFox OR "custom recovery" OR LineageOS` → droidrecovery only.
* `site:4pda.to Vsmart Joy 4 twrp OR рекавери OR кастомное` → 4PDA “Стол заказов кастомного рекавери” page (checked, posts #2442–#2461 are other devices — no juniper request there), generic threads.
* `"Vsmart Joy 4" GSI OR LineageOS OR "custom rom" OR Magisk root`, `"Vsmart Joy 4" twrp OR рекавери OR "root права" форум` → DDG bot-detection (“No results”), no useful hits.
* Earlier round: `Vsmart Joy 4 juniper 4 тестпоинты` → GSMForum thread; `xda vsmart` tag page shows no juniper forum.

## 7. Pages actually fetched (evidence)

| URL / API | Tool | Result |
|---|---|---|
| `gh api repos/THE-Neutron/vsmart_juniper_dump` (+ `/readme`, `/contents`, `/contents/<dir>`, `/branches`, `/commits`) | gh | README, 15 top-level entries, subfolder listings, single branch, 2022-02-08 commits |
| `gh api repos/THE-Neutron/vsmart_juniper_dump/contents/board-info.txt`, `.../bootRE/ikconfig`, `.../product/build.prop` | gh | baseband/TZ/vendor requirements; `4.14.117-perf` + `CONFIG_ARCH_TRINKET=y`; fingerprint |
| `gh search code` / `gh search repos` / `gh api` for every repo in §2–§4 (branches, BoardConfig.mk, Makefile, contents) | gh | branch names, BoardConfig values, platform values as quoted |
| https://4pda.to/forum/index.php?showtopic=1012846 | scrapling (text + markdown) | page 1, header links, post #1–#21 (DDG fetch of same URL got 403) |
| https://4pda.to/forum/index.php?showtopic=1012846&view=findpost&p=103141515 | scrapling | post #193 with `673c346d…zip` OTA link |
| https://4pda.to/forum/index.php?showtopic=1012846&view=findpost&p=107422333 | scrapling | post #2255 VOS 4 / Android 11 guide + `b509d2a5…zip` link |
| https://4pda.to/forum/index.php?showtopic=789936&st=2440 | scrapling | “Стол заказов кастомного рекавери” — no juniper request |
| https://gsmforum.ru/threads/vsmart-joy-4-juniper-4-testpointy-i-proshivka-damp.347161/ | ddg fetch | test points / `emmc_tool2` loader / paid EDL dump, HW_ID VinSmart |
| https://droidrecovery.com/vsmart-joy-4-recovery-mode/ | ddg fetch | stock recovery/fastboot combos only |
| https://xdafirmware.com/vsmart-joy-4/ | scrapling | `Vsmart_Joy_4_Qual_3.0_OTA.zip`, Google Drive mirror |
| https://firmwaredrive.com/folders/32413 | scrapling | paid mirror, same zip |
| https://sourceforge.net/projects/neferon-s-porthub/files/Vsmart/Joy/ | scrapling | 403 (classified from search snippet: VOS 4.0 port for Whyred) |
| Local: `root/firmware/{update.zip, google_ota_673c346d.zip, Vsmart_Joy_4_Qual_3.0_OTA.zip}` | Python `zipfile` (metadata/updater-script/op_list) | build IDs `V441A_OPN_U_A3_201022`, `V441E_RUS_U_A5_201208`; dynamic partition map; no recovery.img |
| Device over adb (`ls -l /dev/block/bootdevice/by-name/`, `getprop`, partition sizes) | adb | recovery 96 MiB, boot 64 MiB, dtbo 24 MiB, super 4.5 GiB, A-only, dynamic partitions=true |
