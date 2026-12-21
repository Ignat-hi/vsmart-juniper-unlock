# R3-81 — SM6125 / SM6225 (trinket-family) device landscape and reuse map for juniper → Android 16 (crDroid 16 / LineageOS 23.x)

Agent R3-81 (fresh replacement for R3-27). Host-only (no adb, phone untouched), no commit/push.
Status: COMPLETE — all sections filled (2026-12-21); host-only research, no phone, no builds.

## 0. TL;DR / ranked recommendations

1. **Landscape.** SM6125 = **trinket** (SD665, msm-4.14) and is the only "trinket family" SoC. Public
   trees exist for: Xiaomi Redmi Note 8 / 8T (`ginkgo` / `willow`), Xiaomi Mi A3 (`laurel_sprout`),
   Motorola G8 family (`rav`, `doha`, `sofia`/`sofiar`/`sofiap`), Nokia 5.3 (`CAP`), Realme 5 series
   (`r5x`), OPPO A9/A5 2020 / A11x (`CPH1937`/`PCHM30`…), Sony Xperia 10 II (`pdx201`), and Vsmart
   Joy 4 (`juniper`, nothing public). **SM6225 is not trinket**: it is `holi` (SD680) on **msm-4.19**
   (`LineageOS/android_kernel_motorola_sm6225` = 4.19.325, shared with SM6115/SM4250 Motorola
   devices) — only its driver *sources* are reusable, never its trees/blobs.
2. **Android 16 / crDroid 16 status (checked 2026-12-21).**
   - **Official crDroid 16.0 in the `crdroidandroid` org exists for exactly one SM6125 device:
     Realme 5 series `r5x`** — `android_device_realme_r5x`, `android_kernel_realme_r5x` (4.14.357-openela),
     `proprietary_vendor_realme_r5x`, all branch `16.0`, pushed 2026-09-12 … 2026-11-24.
   - crDroid org for Xiaomi trinket stops at **15.0** (ginkgo, sm6125-common, laurel_sprout, vendor, kernel).
   - **LineageOS official**: `ginkgo` + `willow` (one tree), `laurel_sprout`, `sm6125-common` on
     `lineage-23.0/23.1/23.2` (Android 16) and **`lineage-24.0` (Android 17)**; kernel
     `android_kernel_xiaomi_sm6125` is **4.14.357-openela** on both 23.2 and 24.0.
   - **New (2026-12-11)**: LineageOS `android_device_motorola_rav` + `sm6125-common` +
     `android_kernel_motorola_sm6125` @`lineage-24.0` (skeleton in the LineageOS org; fleshed out in
     the `motorola-sm6125` org for `rav`/`doha`/`sofia`/`sofiap`/`sofiar`). Moto = A/B.
   - **crDroid 16 for ginkgo/willow exists only as community trees**: `FloppyBuilds/android_device_xiaomi_ginkgo`
     + `..._sm6125-common` + vendor @`cr-16` (head 2026-01-28), kernel `FlopKernel-Series/flop_ginkgo_kernel`
     @`floppy-unity` (4.14.357-openela, 2026-12-08); plus personal forks (`4admn`, `monoyuh`/OnomiumROM,
     Evolution-X `bka` 4.14.356).
   - Others: Nokia 5.3 last at lineage-22.2 (2025-06); Sony pdx201 last at lineage-21 (2025-05);
     OPPO/Realme 5 community on Android 16 (`Amritorock/...r5x` android-16; PCHM30 port kernels 4.14.357).
3. **Kernel forks.** 4.14 trinket forks are all 4.14.3xx-openela LTS rebases of the same CAF base:
   `LineageOS/android_kernel_xiaomi_sm6125` (23.2/24.0, 4.14.357), `..._motorola_sm6125` (24.0, 4.14.357),
   `crdroidandroid/android_kernel_realme_r5x` (16.0, 4.14.357), `FlopKernel-Series/flop_ginkgo_kernel`
   (4.14.357), `tejas101k` kmain (4.14.357), `log1cs/msm-4.14` trinket/* (4.14.357), `Evolution-X-Devices` bka
   (4.14.356-rc1), `log1cs/android_kernel_nokia_sm6125` (4.14.356-rc1), `JingOS-team/kernel4.14` (4.14.133).
   **One gets you two of the four juniper drivers for free**: LineageOS `android_kernel_xiaomi_sm6125`
   (and flop) already carry the **newer Synaptics TCM release** (same file set R3-53 ported from JingOS:
   `synaptics_tcm_{core,device,diagnostics,i2c,recovery,reflash,spi,testing,touch,zeroflash}.c`,
   compatible `synaptics,tcm-spi`, `FW_IMAGE_NAME "synaptics_firmware.img"`) **and Wingtech
   `drivers/input/touchscreen/touch-info.c`** enabled by `laurel_sprout.config` (`CONFIG_TOUCHSCREEN_TID_*`).
   **No trinket kernel contains**: `wt-touch,touchscreen` (GitHub-wide code search: **0 hits**),
   chipone fingerprint (`fpsensor_spi_tee`), `sec_nfc`, or `aw882xx` in-tree. Sources live in sibling
   kernels: chipone `chipone_fps_mmi` in `LineageOS/android_kernel_motorola_sm6150` @lineage-20 (4.14.190,
   R3-45) and `LineageOS/android_kernel_motorola_sm6225` @lineage-24.0 (4.19.325); `sec_nfc` in
   `LineageOS/android_kernel_motorola_sm6225` @lineage-24.0 (`drivers/nfc/sec_nfc/`, R3-71); aw882xx in
   `LineageOS/android_kernel_xiaomi_sm6150` @lineage-24.0 (**4.14.357**, `techpack/audio/asoc/codecs/awinic/`,
   `AW882XX_DRIVER_VERSION "v0.3.0.3"`).
4. **Device-tree template ranking for juniper v2** (detail in §5):
   1. `LineageOS/android_device_xiaomi_sm6125-common` + `android_device_xiaomi_ginkgo` @`lineage-23.2`
      (A16, **A-only**, same SoC, same kernel fork, same 2026 build system), with `FloppyBuilds` @`cr-16`
      as the crDroid-16 delta and `crdroidandroid/android_device_realme_r5x` @`16.0` as the official
      crDroid-16 A-only SM6125 reference.
   2. `motorola-sm6125` org `lineage-24.0` trees — newest SM6125 bring-up, but **A/B** and Moto hardware.
   3. `log1cs/android_device_nokia_CAP` @lineage-22.2 / `Amritorock/..._r5x` @android-16 / OPPO PCHM30 —
      reference only. Avoid `laurel_sprout` (A/B + udfps) as the base; `olive`/`olivelite`, `casuarina`
      are different SoCs.
5. **Ranked recommendation for juniper** (detail in §7):
   - **Stack A — "boot now" (Track A, continue what exists)**: `ginkgo-q-oss` 4.14.117 + **A5 vendor**
     (R3-05 `proprietary-files.txt`, 4.14.117 vendor `.ko`) + juniper_defconfig + R3-53 touch / R3-45
     chipone / R3-71 sec_nfc (+ aw882xx stays the stock vendor module `audio_aw882xx.ko`). Device tree
     seeded from ginkgo + sm6125-common @lineage-23.2, crDroid-16 deltas from FloppyBuilds cr-16.
   - **Stack B — "Android-16-native" (Track B)**: `LineageOS/android_kernel_xiaomi_sm6125` @`lineage-23.2`
     (4.14.357-openela; already newer TCM + touch-info + in-tree `techpack/audio`, `qcacld-3.0`,
     `qca-wifi-host-cmn`) + **B8 vendor** (Android 11, VNDK 30, AIDL light/power/vibrator, `system_ext`;
     R3-39) + in-tree aw882xx (from xiaomi_sm6150 lineage-24.0) + R3-53 hold-over patch (wt-touch
     compatible + `hdl_firmware.img` + `update_tpfw_notifier`) + R3-45 + R3-71 re-based. This is the
     stack that matches what the ginkgo lineage-23.2 tree expects (stock Android 11 vendor) and what
     crDroid 16/Android 16 expects (VNDK 30, no csc, system_ext).
   - **Blobs**: never from another device (hardware differs). Own A5 for Stack A; own B8 for Stack B;
     B8 modules (4.14.190-perf+) are not interchangeable with A5/A5-source kernels (R3-39 §3.7).

## 1. Scope, corrections, method

**Task**: landscape of other SM6125/SM6225 devices and what juniper (Vsmart Joy 4, SM6125, stock
Android 10 / A5; B8 = Android 11 OTA offline) can reuse for an Android 16 port (crDroid 16 /
LineageOS 23.x): devices + latest ROM/kernel, reuse matrix, cross-device porting opportunities,
ranked recommendations.

**Method** (all live 2026-12-21, host-only, no phone, no builds):
`gh api repos/...` (metadata, branches, compare, contents), `gh search repos`, `gh api search/code`
(code search: 10/min; `search` 30/min; core 5000/h — counts quoted where it matters),
`raw.githubusercontent.com` file fetches, LineageOS wiki `_data/devices/*.yml`, and the prior
workspace reports: `r3_02_sm6125_kernel.md`, `r3_05_blobs.md`, `r3_06_sepolicy.md`, `r3_26_crdroid16_build.md`,
`r3_28_juniper_community.md`, `r3_34_driver_matrix.md`, `r3_39_b8_ota.md`, `r3_45_chipone_fps_kernel.md`,
`r3_50_csc_odm.md`, `r3_53_touch_driver_port.md`, `r3_63_juniper_dts.md` (skeleton still TBD; only
`_r3_63/work/` artifacts exist), `r3_71_nfc_sec_nfc_port.md`, `r3_79_combined_kernel_build.md`,
`r3_66_k37_boot_failure.md` (skeleton TBD), `debug_state.md`.
Local scratch: `agents_out/_r3_81/` (fetched device-tree files: `moto_sm6125_common/`, `moto_org/`,
`moto_rav/`, `crd_r5x/`, `los24_*` kernel configs/TCM sources).

### Premise corrections (each verified)

| # | premise in the brief | fact (evidence) |
|---|---|---|
| 1 | "SM6125/SM6225 (trinket-family)" | **SM6125 = trinket** (SD665). **SM6225 = holi** (SD680), a different SoC on **msm-4.19**: `LineageOS/android_kernel_motorola_sm6225` @lineage-24.0 Makefile `4.19.325`; its `sm6225-common` tree also serves SM6115 (SD662) and SM4250 (SD460) Moto devices (wiki: rhode=g52, hawao=g42, devon=g32, borneo=g power 2021, bathena=defy 2021, cebu=g9 power, guam/g10 K12, capri=g10, caprip=g30). Only driver sources reusable. |
| 2 | "Redmi 8/8A `olive`/`olivelite`?" | **Not SM6125** — Redmi 8 / 8A are SDM439: LineageOS org has no `android_device_xiaomi_olive`/`olivelite` (404); LineageOS kernel is `android_kernel_xiaomi_sdm439` (default `lineage-20`); community trees `mi-sdm439/android_device_xiaomi_olives` (lineage-18.1), `AltsecDEV/android_device_xiaomi_olivelite` (twrp-10.0). |
| 3 | "Samsung A21s?" | **Not SM6125** — Galaxy A21s = Exynos 850 (4.19): `LineageOS/android_device_samsung_a21s` (+ `-common`), `samsungexynos850/android_device_samsung_a21s-common`, `jameskdev/android_kernel_samsung_a21s-common` ("android kernel 4.19"). Galaxy A20s = SD450/msm8953 (`GalaxyA20s/android_kernel_samsung_a20s`, has ChipOne `chipone/fpsensor_spi_tee.c`). A real SM6225 Samsung with `sec_nfc` is **Galaxy A05s** (SM-A057F): `Rightcod/android_device_samsung_a05s` `modules.alias` lists `sec_nfc` (same for twrp trees). |
| 4 | "Nokia 5.3/8.3?" | Only **Nokia 5.3** is SM6125 (`CAP`, `CAP_sprout`); Nokia 8.3 5G is SD765G (`noth`), not trinket. |
| 5 | "Moto G8/G8 Power `sofia`/`odessa`?" | `odessa` is **moto g(9) plus** (`sm6150-motorola/android_device_motorola_odessa` `lineage_odessa.mk`: `PRODUCT_MODEL := moto g(9) plus`) — not trinket. The trinket Moto family is **rav** = moto g(8) / moto g fast (`LineageOS/android_device_motorola_rav` @lineage-24.0: `PRODUCT_MODEL := moto g(8)`, `BuildFingerprint motorola/rav_retail/rav:11/RPJS31.Q4U-47-35-17`; old `trinket-common/..._rav` @lineage-18.1 said "moto g fast"), **doha** = moto g(8) plus, **sofiar** = moto g(8) power, **sofiap** = XT2043-4 (moto g(8) power variant, stock A12 `sofiap_ao/sofiap_sprout:12/S0PRS32M.44-11-10-26`), **sofia** = moto g(8) power (18.1). |
| 6 | "Vsmart other models" | Only `juniper` is SM6125. The only Vsmart with official LineageOS is `casuarina` (Joy 3, SDM632/msm8953, lineage-22.2); Live 1 = sm6150; `vsmart-open-src` org has nothing for juniper/SM6125 (R3-28). |
| 7 | "LineageOS 23.x" vs kernel `lineage-24.0` | LineageOS `lineage-23.2` manifest default.xml pins AOSP `refs/tags/android-16.0.0_r4` (Android 16 QPR2); `lineage-24.0` pins `android-17.0.0_r1` (Android 17). crDroid `16.0` tracks lineage-23.2 / `bp4a` (R3-26). |

## 2. Device inventory (SoC, latest ROM, kernel, device-tree repos)

All rows SM6125 (trinket) unless noted. "A-only" = recovery partition / no `AB_OTA_UPDATER`.

| Device | Codename | Part. | Latest custom ROM (2026-12-21) | ROM kernel | Trees / repos (branch) |
|---|---|---|---|---|---|
| Xiaomi Redmi Note 8 | `ginkgo` | A-only | **LineageOS official** `lineage-24.0` (current; wiki versions `[17.1, 18.1, 22.2, 23.0, 23.2, 24.0]`); crDroid official **15.0** only; crDroid 16 community (`FloppyBuilds` `cr-16`, `4admn` lunaris-16/lineage-23.x, `monoyuh` forks, Evolution-X `bka` 4.14.356) | 4.14.357-openela (`android_kernel_xiaomi_sm6125` @lineage-24.0 `e51dd574901c`) | `LineageOS/android_device_xiaomi_ginkgo` + `android_device_xiaomi_sm6125-common` (@lineage-23.2 → 24.0); `crdroidandroid/android_device_xiaomi_ginkgo` @15.0; `FloppyBuilds/android_device_xiaomi_ginkgo` + `..._sm6125-common` + `proprietary_vendor_...` @cr-16; kernel `FlopKernel-Series/flop_ginkgo_kernel` @floppy-unity |
| Xiaomi Redmi Note 8T | `willow` | A-only | same as ginkgo (wiki `ginkgo_variant2.yml`; `manifest_willow.xml` in ginkgo tree) | same | same tree |
| Xiaomi Mi A3 | `laurel_sprout` | **A/B** (wiki `is_ab_device: true`, recovery in boot) | **LineageOS official** `lineage-24.0` current; wiki versions `[22.2, 23.0, 23.2, 24.0]`; crDroid official 15.0 | 4.14.357-openela; `laurel_sprout.config` enables `CONFIG_TOUCHSCREEN_TID_SUPPORT=y` | `LineageOS/android_device_xiaomi_laurel_sprout` @lineage-23.2/24.0; vendor `TheMuppets/proprietary_vendor_xiaomi_laurel_sprout` |
| Motorola Moto G8 / G Fast | `rav` | A/B | **LineageOS `lineage-24.0`** bring-up started 2026-12-11 (skeleton in LineageOS org; fleshed out in `motorola-sm6125` org incl. `seventeen-qpr2`); older lineage-18.1 in `trinket-common` | 4.14.357-openela (`LineageOS/android_kernel_motorola_sm6125` @lineage-24.0 `61ab82ce4da8`) | `LineageOS/android_device_motorola_rav` + `android_device_motorola_sm6125-common`; `motorola-sm6125/*` (device/common/kernel/vendor/hardware/manifests); `trinket-common/*` @lineage-18.1 |
| Motorola Moto G8 Plus | `doha` | A/B | `motorola-sm6125/android_device_motorola_doha` @lineage-24.0 (pushed 2026-11-30) | 4.14.357-openela | same common + `android_kernel_motorola_sm6125`; `trinket-common/..._doha` @lineage-18.1 |
| Motorola Moto G8 Power | `sofia`, `sofiar`, `sofiap` | A/B | `sofiap` @lineage-24.0 (2026-12-01, XT2043-4); `sofiar`/`sofia` @lineage-18.1 (2025-05/06) | 4.14.357 / 4.14.117 | `motorola-sm6125/android_device_motorola_{sofia,sofiar,sofiap}`; `trinket-common/android_device_motorola_sm6125-common` @android-13 (full old common tree) |
| Nokia 5.3 | `CAP` / `CAP_sprout` | A/B (`AB_OTA_UPDATER := true`) | LineageOS unofficial `lineage-22.2` (2025-06-29; also 21) | 4.14.356-rc1 (`log1cs/android_kernel_nokia_sm6125`) / `log1cs/msm-4.14` `trinket/lineage-24.0` 4.14.357 | `log1cs/android_device_nokia_CAP` @lineage-22.2, `log1cs/proprietary_vendor_nokia_CAP` |
| Realme 5 / 5i / 5s / 5NFC / Q | `r5x` | A-only, dynamic super (`system`+`vendor` block devices, 6.57 GB, `r5x_dynpart`) | **crDroid official 16.0 (Android 16)** — device/kernel/vendor; crDroid 15.0; community `Amritorock/android_device_realme_r5x` @android-16 (2026-12-20) | 4.14.357-openela (`crdroidandroid/android_kernel_realme_r5x` @16.0 `4c5b48ca74aa`, 2026-11-24) | `crdroidandroid/android_device_realme_r5x` + `android_kernel_realme_r5x` + `proprietary_vendor_realme_r5x` @16.0; `Amritorock/kernel_realme_sm6125` @android-17 |
| OPPO A9 2020 / A5 2020 / A11x | `CPH1937`…, `PCHM30`, `PCHM10` | A-only | no official LineageOS/crDroid; community TWRP/OrangeFox + 4.14.357 kernels + EROFS ports (`hhsbjbsj/android_device_oppo_PCHM30`, `hhsbjbsj/android_kernel_oppo_sm6125-resukisu-final` 2026-12-20, `yaki-builds/orangefox-cph1937-a16.` 2026-12-19) | OSS `oppo-source/android_kernel_oppo_sm6125` @oppo/sm6125_r_11.1 4.14.180 → community 4.14.357 | `oppo-source/android_kernel_oppo_sm6125` (+ `..._modules_and_devicetree_oppo_sm6125`) |
| Sony Xperia 10 II | `pdx201` | A-only, dynamic (Sony SOD) | LineageOS unofficial `lineage-21` (`lineageos-on-pdx201`, 2025-05); `sonyxperiadev/device-sony-pdx201` master | `kernel/sony/sm6125` (`pdx201_defconfig`), 4.14 | `lineageos-on-pdx201/android_device_sony_pdx201`; `sonyxperiadev/device-sony-pdx201`; `sony-sm6125/android_device_sony_pdx201` @lineage-18.1 |
| **Vsmart Joy 4** | `juniper` | A-only, dynamic (`system`+`product`+`vendor`+`csc`; B8: `system_ext` instead of `csc`) | **none public** (R3-28) | stock 4.14.117 (A5) / 4.14.190 (B8); ours: ginkgo-q-oss 4.14.117, Track B 4.14.357 | this workspace only (`device_tree_juniper` = TWRP 12.1; no ROM tree) |
| *(not trinket)* SM6225 holi ref. | Moto G52/G42/G32 `rhode`/`hawao`/`devon`; Samsung A05s | A/B | LineageOS 24.0 / 23.x (wiki SM6225 list: rhode, hawao, devon + SM6115/SM4250 siblings) | 4.19.325 | `LineageOS/android_device_motorola_sm6225-common`, `android_kernel_motorola_sm6225` — **source of `chipone_fps_mmi` and `sec_nfc`** |

## 3. ROM & kernel-fork landscape for trinket (4.14.117 → 4.14.357+, LineageOS 23.x/24.0, crDroid 16)

### 3.1 Branch ↔ Android map (verified from manifest default.xml)

| ROM | branch | AOSP tag | Android |
|---|---|---|---|
| LineageOS | `lineage-23.0` / `23.1` / `23.2` | `android-16.0.0_r1` / `_r3` / `_r4` | 16 / 16 QPR1 / 16 QPR2 |
| LineageOS | `lineage-24.0` | `android-17.0.0_r1` | 17 |
| crDroid | `16.0` (`16.0-qpr1`, `16.0-qpr0`) | tracks lineage-23.2, release config `bp4a` (R3-26) | 16 QPR2 |
| crDroid | `17.0` (newest, 2026-12-18) | lineage-24.0 | 17 |

Device-tree drift 23.2 → 24.0 is tiny: ginkgo 3 commits (extract-files camera HAL → Lineage displayservice,
two-stage init mounting, `androidboot.boot_devices`), laurel_sprout 3 (same), sm6125-common 9 (drop
configstore/genfs disabling, legacy gralloc/libion flags, power-libperfmgr namespace, fastbootd default,
lineage displayservice, drop `TARGET_KERNEL_NO_GCC`, drop UFFD flags, notification light permissions).
So a `lineage-23.2` tree is an almost-exact template for crDroid 16.0 (`16.0` = lineage-23.2), and the
24.0 delta is a small patch set if ever needed.

### 3.2 crDroid official vs community for trinket

- `crdroidandroid` org: `android_device_xiaomi_ginkgo` branches `10.0 … 15.0` (default `15.0`,
  2025-05-26), `android_device_xiaomi_sm6125-common` only `15.0` (2025-05-29), `android_device_xiaomi_laurel_sprout`
  `15.0` (2025-01-21), `android_kernel_xiaomi_sm6125` `15.0` (2025-05-29), `proprietary_vendor_xiaomi_sm6125-common` `15.0`.
  **No 16.0** for Xiaomi trinket.
- `crdroidandroid` org: `android_device_realme_r5x`, `android_kernel_realme_r5x`, `proprietary_vendor_realme_r5x`
  all `16.0` (device `8a60f49f1d8d` 2026-11-15 "r5x: Switch to the OSS audio HAL"; kernel `4c5b48ca74aa`
  2026-11-24 4.14.357-openela; vendor 2026-09-12). `crdroid.dependencies` = kernel + vendor + dolby
  (`crdroidandroid/android_hardware_dolby` sony-1.2). **This is the only official crDroid 16 SM6125 tree.**
- Community crDroid 16 for ginkgo/willow: `FloppyBuilds/android_device_xiaomi_ginkgo` + `..._sm6125-common`
  + vendor @`cr-16` (heads `95141148607f` / `ddf35988af87`, 2026-01-28; default branch `lunaris-16`; also
  `lineage-23.2`, `pixel-16`, `cr-15`). Local manifest (`_r3_rom/cmp/floppy_cr16_local_manifest_ginkgo.xml`):
  kernel `FlopKernel-Series/flop_ginkgo_kernel` @floppy-unity, `hardware/xiaomi` @lineage-23.0, miuicamera,
  YAAP GMS, Dolby (`Meow-prjkt/android_hardware_dolby` @lineage-23.1). Delta vs LineageOS 23.2 (normalized
  diff of the BoardConfigs): erofs compression + `PARTITIONS := system vendor` retrofit dynamic
  partitions, `PRODUCT_NO_CAMERA := true`, ART flags, `tsinit` + `androidboot.boot_devices`,
  `BUILD_BROKEN_*` hacks, Dolby, `PRODUCT_ENABLE_UFFD_GC`, `livedisplay-service.sdm`,
  `camera.provider-service_32.lineage`, `TARGET_USES_ION`.

### 3.3 Kernel forks (all trinket 4.14.x; `gh api repos/<r>/contents/Makefile`)

| repo @ branch | version | head (committer date) | juniper-relevant content |
|---|---|---|---|
| `MiCode/Xiaomi_Kernel_OpenSource` @`ginkgo-q-oss` | 4.14.117 | `82e7d59525bd` (2021-02-01) | current juniper base (R3-02/37/61/79): CAF LA.UM.8.11.r1-02400, **no** `techpack/audio`, **no** `qcacld-3.0`; old synaptics_tcm; no TID/chipone/sec_nfc/aw882xx |
| `LineageOS/android_kernel_xiaomi_sm6125` @`lineage-23.2` | 4.14.357-openela | `77d2912bc00e` (2026-09-19) | unified ginkgo + laurel_sprout: **newer TCM release**, **`touch-info.c` (Wingtech TID, enabled by laurel_sprout.config)**, in-tree `techpack/audio`, `drivers/staging/qcacld-3.0`, `qca-wifi-host-cmn`, `fw-api`; configs `vendor/trinket-perf_defconfig` + `xiaomi-trinket.config` + `ginkgo.config` + `laurel_sprout.config`; dts `arch/arm64/boot/dts/xiaomi/{ginkgo,laurel_sprout}` |
| `LineageOS/android_kernel_xiaomi_sm6125` @`lineage-24.0` | 4.14.357-openela | `e51dd574901c` (2026-11-26, pushed 2026-12-20) | same + A17 rebase (`Merge remote-tracking branch 'sm8150/lineage-20'`) |
| `LineageOS/android_kernel_motorola_sm6125` @`lineage-24.0` | 4.14.357-openela | `61ab82ce4da8` (2026-12-09) | newer TCM (`synaptics,tcm-spi`, `synaptics_firmware.img`), **no** touch-info/TID, **no** `drivers/input/fingerprint`, no sec_nfc/aw882xx; `techpack/audio` present; configs `trinket-perf_defconfig` + `mot-trinket.config` (per motorola-sm6125 BoardConfig) |
| `FlopKernel-Series/flop_ginkgo_kernel` @`floppy-unity` (mirror `flop_trinket-mi_kernel`) | 4.14.357-openela | `6fc28c03cb` (2026-12-08) | newer TCM, **`touch-info.c`**, `nt36xxx_spi_c3j`, fpc1020/goodix_fod, nq-nci; no chipone/sec_nfc/aw882xx; many branches (floppy-new, a14/*, floppy-losbase-p8…) |
| `crdroidandroid/android_kernel_realme_r5x` @`16.0` | 4.14.357-openela | `4c5b48ca74aa` (2026-11-24) | synaptics_tcm, NT36525B, nq-nci; no TID/chipone/sec_nfc/aw882xx |
| `Amritorock/kernel_realme_sm6125` @`android-17` | 4.14.357-openela | `204bb51dd7` (2026-10-05) | same family (NT36525B, synaptics_tcm) |
| `tejas101k/android_kernel_xiaomi_sm6125` @`kmain` | 4.14.357-openela | `b73a113717` (2026-11-13) | Xiaomi trinket fork (KSU-Next CI base, R3-02) |
| `Evolution-X-Devices/kernel_xiaomi_sm6125` @`bka` | 4.14.356-openela-rc1 | `9eacaaff21` (2026-01-21) | Xiaomi trinket fork |
| `log1cs/msm-4.14` @`trinket/lineage-24.0` | 4.14.357-openela | `fc91845cd3` (2026-12-11) | unified Nokia/Motorola trinket (`mot-trinket.config`), branches `trinket/lineage-23.2`, `seventeen-qpr2` |
| `log1cs/android_kernel_nokia_sm6125` @`lineage-22.2` | 4.14.356-openela-rc1 | `76da8d2bf8` (2025-06-29) | Nokia CAP |
| `JingOS-team/kernel4.14` @`master` | 4.14.133 | `84a635cee6` (2021-11-23) | source of the newer TCM release (R3-53) |
| `oppo-source/android_kernel_oppo_sm6125` @`oppo/sm6125_r_11.1` | 4.14.180 | `47e5e4fb39` | `oppo_touchscreen/{Novatek/NT36672A_noflash,NT36525B_noflash,Himax,Goodix,ilitek}`, synaptics_tcm |
| `realme-kernel-opensource/realme5-kernel-source` @`master` | 4.14.98 | `9f3bb66869` (2019-11) | Wingtech ODM tree: `drivers/wt_sys/*`, touch-info.c, NT36525B |
| **sibling sources** `LineageOS/android_kernel_motorola_sm6150` @`lineage-20` | 4.14.190 | `112b525abb` | **chipone_fps_mmi** (R3-45 source; import `86e68fa84b8b`); no lineage-24.0 branch |
| `LineageOS/android_kernel_motorola_sm6225` @`lineage-24.0` | 4.19.325 | `cddd49a14f5c` (2026-12-19) | **chipone_fps_mmi + chipone_fps_mmi_v1** (`drivers/input/misc/`), **`drivers/nfc/sec_nfc/` + `drivers/nfc/samsung/sec_nfc.c`** (R3-71 source), aw88261 codec |
| `LineageOS/android_kernel_xiaomi_sm6150` @`lineage-24.0` | 4.14.357-openela | — | **`techpack/audio/asoc/codecs/awinic/` = aw882xx v0.3.0.3** (same techpack framework, same 4.14.357 base) |
| `LineageOS/android_kernel_vsmart_msm8953` @`lineage-22.2` | 4.14 | — | Vsmart casuarina: `drivers/input/fingerprint/fpsensor/fpsensor_spi_tee.c` (same ChipOne driver family) |

## 4. Driver reuse matrix (wt-touch / synaptics_tcm, NT36672A, TID touch-info, chipone fps, sec_nfc, aw882xx, vsm, abov)

Juniper stock facts from R3-34/R3-53/R3-45/R3-71 (DT overlay `ov0.dts`, stock config, vmlinux).

| # | juniper hardware (stock driver) | ginkgo-q-oss 4.14.117 | LOS xiaomi_sm6125 4.14.357 | other public source | juniper port status | action for v2 |
|---|---|---|---|---|---|---|
| 1 | Touch: `wt-touch,touchscreen` SPI node; stock builds **Synaptics TCM** (live: `synaptics_tcm_touch`) + **Novatek NT36672A HOSTDL** (`CONFIG_TOUCHSCREEN_NT36672_HOSTDL_SPI=y`) | old `synaptics_tcm` (`synaptics,tcm-i2c`-era); no wt-touch; no NT36672 HOSTDL | **newer TCM release** (core/device/diagnostics/i2c/recovery/reflash/spi/testing/touch/zeroflash), compatible `synaptics,tcm-spi`, `FW_IMAGE_NAME "synaptics_firmware.img"`; still no wt-touch | JingOS 4.14.133 (R3-53); FlopKernel floppy-unity = newer TCM too; Bosch? none | **R3-53 done** on ginkgo-q-oss → R3-79 combined: newer TCM + `wt-touch,touchscreen` of_match + FW `hdl_firmware.img` + `/vendor/firmware/` path + Wingtech `update_tpfw_notifier` (header+src+`dsi_panel.c` call+resume work). GitHub code search `wt-touch,touchscreen` = **0 hits** anywhere. |
| 2 | Wingtech TID touch-info (`CONFIG_TOUCHSCREEN_TID_SUPPORT/PROC/OPENSHORT_TEST/LOCKDOWNINFO/GESTURE`, `touch-info.c`) | absent (Kconfig has no TID after olddefconfig: 31 stock-only symbols dropped, R3-37) | **present**: `drivers/input/touchscreen/touch-info.c` (Wingtech copyright `smcdef@wingtech.com`), Kconfig menu `TOUCHSCREEN_TID_SUPPORT` (+ `_PROC`, `_OPENSHORT_TEST`, `_STORE_RESULT`, `_LOCKDOWNINFO`, `_GESTURE`); `laurel_sprout.config` sets `TID_SUPPORT=y`, `OPENSHORT_TEST=y`, `OPENSHORT_TEST_STORE_RESULT=y` | FlopKernel floppy-unity, `realme5-kernel-source` (Wingtech ODM) | not ported yet on Track A (needs touch-info.c + R3-53 hook) | **free on Track B**: enable the stock TID options in `juniper_defconfig` (drop-in file already in tree). On Track A pull `touch-info.c` (+ Kconfig) from xiaomi_sm6125 or flop. |
| 3 | ChipOne fingerprint `qcom,fingerprint-gpio` SPI (`fpsensor_*`, `/dev/fpsensor`, `vccfp` = PM8008 LDO7, irq 0x5c, reset 0x5d) | absent (`drivers/input/fingerprint/` = fpc1020 only) | absent (fpc1020, gf3208, goodix_fod) | **`LineageOS/android_kernel_motorola_sm6150` @lineage-20** `drivers/input/fingerprint/chipone_fps_mmi/` (R3-45 source; import `86e68fa84b8b`, 4.14.190; also `sm6150-motorola`); **`LineageOS/android_kernel_motorola_sm6225` @lineage-24.0** `drivers/input/misc/chipone_fps_mmi{,_v1}/`; `crdroidandroid/android_kernel_motorola_sm8250`; `sm8550-modules`; `LineageOS/android_kernel_xiaomi_earth`; `LineageOS/android_kernel_vsmart_msm8953` (Vsmart casuarina, `fpsensor/fpsensor_spi_tee.c`) | **R3-45 done** on ginkgo-q-oss (`drivers/input/fingerprint/chipone_fps_mmi/`, `CONFIG_FINGERPRINT=y` + `CONFIG_CHIPONE_FINGERPRINT=y`, build rc=0, symbols+strings in Image). **NOT in R3-61/R3-79 combined tree** (`resolved.config` has no CONFIG_FINGERPRINT/CHIPONE) | add the R3-45 patch to the combined candidate; re-base onto Track B (driver is 4.14.190-clean, R3-45 already adapted wakeup_source/regulator). |
| 4 | NFC `sec-nfc` I2C@27 (`sec-nfc,ven/firm/irq/clk_req-gpio`, `boot_nfc-gpio`, `ldo_en`, `OSC_NFC`, `SEC_NFC_PRODUCT_N5`) | only `nq-nci.c` (NXP) | only `nq-nci.c` | **`LineageOS/android_kernel_motorola_sm6225` @lineage-24.0** `drivers/nfc/sec_nfc/{sec_nfc.c,sec_nfc.h,Kbuild,Android.mk,Makefile}` + `drivers/nfc/samsung/sec_nfc.c` (Samsung SM8250 4.14 flavour, R3-34) | **R3-71 done** on ginkgo-q-oss and **in R3-79 combined** (`drivers/nfc/sec_nfc.c` 1221 lines + `include/linux/nfc/sec_nfc.h`; 29 symbols in System.map; `CONFIG_SEC_NFC=y` + N5/I2C/GPIO_CLK/LDO_EN) | re-apply R3-71 patch unchanged on Track B (drivers/ + include/ paths identical). |
| 5 | AW882xx smart PA I2C@34 (`awinic,aw882xx_smartpa`; stock **vendor module** `audio_aw882xx.ko` v0.1.17, `vermagic 4.14.117-perf+`, not built-in) | absent | absent | **`LineageOS/android_kernel_xiaomi_sm6150` @lineage-24.0** `techpack/audio/asoc/codecs/awinic/` (src: `aw882xx.c`, `aw_bin_parse.c`, `aw_calib.c`, `aw_device.c`, `aw_dsp.c`, `aw_init.c`, `aw_monitor.c`, …; `AW882XX_DRIVER_VERSION "v0.3.0.3"`, Kbuild); also v0.1.17/v0.2.0 flavours in realme/oppo 4.14 trees (R3-34); `crdroidandroid/android_kernel_realme_sm7125` op? no — use sm6150 | Track A: **stay on stock vendor module** (loads under 4.14.117 provided MODVERSIONS CRC gate holds, R3-33/R3-61) | Track B: port awinic v0.3.0.3 into `techpack/audio/asoc/codecs/` + juniper DT node + `audio_aw882xx` config (R3-58 scope). |
| 6 | VSM (`vsm_class`/`vsm,oem-devinfo`/`VSM-Charge` in smb5/qg) | absent | absent | **none public** (Vsmart-private, R3-34) | not ported | stub sysfs/oeminfo or RE the 3 pieces (non-boot-critical). |
| 7 | ABOV sar `abov,abov_sar`, `AbovCapSense` | absent | absent | Motorola `abov_sar.c` (different props) | `# CONFIG_INPUT_ABOV is not set` in stock, zero symbols in vmlinux | skip. |
| 8 | NXP NFC `nq-nci` | `drivers/nfc/nq-nci.c` | present | all trinket trees | juniper uses `sec_nfc` (ODM gates the NFC SKU, R3-50) | leave `NFC_NQ` disabled for juniper. |

**Cross-device porting opportunities that exist today**: (a) ChipOne fps: `chipone_fps_mmi` is actively
maintained in LineageOS 4.19 SM6225 + 4.14 SM6150 trees, **and** in `LineageOS/android_kernel_vsmart_msm8953`
(Vsmart casuarina, official LineageOS 22.2) — a Vsmart-branded precedent; (b) `sec_nfc`: Moto SM6225
lineage-24.0 ships it enabled for `rhode`/`hawao`; (c) newer TCM + Wingtech `touch-info.c`: already in
the Xiaomi trinket lineage-24.0 kernel (laurel_sprout enables TID); (d) aw882xx in-tree on a 4.14.357
base in xiaomi_sm6150 lineage-24.0. **Nothing** upstream has `wt-touch,touchscreen`, so the R3-53
one-line compatible + firmware-name + notifier work remains juniper-specific on every base.

## 5. Device-tree template comparison for juniper device tree v2

### 5.1 Juniper constraints the template must satisfy (measured: `device_tree_juniper/BoardConfig.mk`, R3-05/39/50)

- **A-only**: separate recovery partition 96 MiB (`sda11`), `AB_OTA_UPDATER := false`, `BOARD_USES_RECOVERY_AS_BOOT` unset.
- **Dynamic super**: `BOARD_SUPER_PARTITION_SIZE := 4831838208`, group `qti_dynamic_partitions` max 4,827,643,904;
  A5 list = `system 1,836,347,392 + product 945,614,848 + vendor 620,224,512 + csc 367,349,760`; B8 replaces
  `csc` with `system_ext` (R3-39). `csc` is dropped from the port (R3-50: 32 files of preinstalled Vsmart apps only;
  `odm` dir stays inside `/vendor`).
- **Boot image**: header v2, `Image.gz` (no `-dtb` suffix), `BOARD_KERNEL_SEPARATED_DTBO := true` (dtbo 24 MiB),
  boot 64 MiB, metadata 16 MiB, cache 512 MiB, userdata ~57 GB f2fs, FBE `fileencryption=ice,wrappedkey`;
  cmdline `console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.memcg=1
  lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 msm_rtb.filter=0x237
  service_locator.enable=1 swiotlb=1 earlycon=msm_geni_serial,0x4a90000 loop.max_part=7
  cgroup.memory=nokmem,nosocket buildvariant=user`; `PRODUCT_SHIPPING_API_LEVEL := 29`; A5 vendor → VNDK 29,
  B8 vendor → VNDK 30 (R3-39).
- **Hardware deltas vs every Xiaomi/Moto tree**: wt-touch + Synaptics TCM/NT36672A HOSTDL, ChipOne fps,
  `sec_nfc` (ODM-gated NFC SKU manifest), AW882xx smart PA (vendor module), no UDFPS, no A/B.

### 5.2 Template comparison

| Template (repo @ branch) | Part. | Boot / kernel | Super / dynamic | Deps / sepolicy | Verdict for juniper |
|---|---|---|---|---|---|
| **`LineageOS/android_device_xiaomi_sm6125-common` + `android_device_xiaomi_ginkgo` @`lineage-23.2`** (local `_r3_refs/`, heads `abd7e008…` / `f5bdfd86dc49`) | **A-only** (`AB_OTA_UPDATER := false`) | header **v2**, `Image.gz`, `TARGET_KERNEL_SOURCE := kernel/xiaomi/sm6125`, `TARGET_KERNEL_CONFIG := vendor/trinket-perf_defconfig vendor/xiaomi-trinket.config` (+ `vendor/ginkgo.config`) | **static**: system 4,831,838,208 + vendor 1,610,612,736 (overlayfs/GMS) | `device/qcom/sepolicy_vndr`, `libperfmgr`, qcom-caf **sm8150** media `c2_manifest`, `hardware/xiaomi` vintf matrix, per-SKU ODM manifest `ODM_MANIFEST_SKUS` (`manifest_willow.xml`) | **#1 base skeleton** — same SoC, A-only, header v2, same kernel fork, Android 16 (23.2), current build system. Must be converted to dynamic partitions and have hardware/xiaomi deps reviewed. |
| `FloppyBuilds/android_device_xiaomi_ginkgo` + `..._sm6125-common` @`cr-16` (heads `95141148607f` / `ddf35988af87`) | A-only | same kernel configs | **retrofit dynamic**: group `ginkgo_dynapart`, `PARTITIONS := system vendor`, device sizes 6,442,450,944; EROFS compression when WITH_GMS | adds Dolby (`Meow-prjkt/android_hardware_dolby`), `hardware/xiaomi` @lineage-23.0, miuicamera | **#1a crDroid-16 delta** on top of #1: dynamic-partition block, `tsinit`/`androidboot.boot_devices`, `PRODUCT_NO_CAMERA` (do **not** copy — juniper has a camera), `BUILD_BROKEN_*` hacks, Dolby (do not copy). |
| `crdroidandroid/android_device_realme_r5x` @`16.0` (head `8a60f49f1d8d`, 2026-11-15; local `_r3_81/crd_r5x/`) | A-only | header **v1**, `Image.gz-dtb`, `BOARD_KERNEL_BASE 0`, cmdline `earlycon=msm_geni_serial,0x4a90000`, `kpti=off`, `androidboot.android_dt_dir=/non-existent`; `TARGET_KERNEL_SOURCE := kernel/realme/r5x`, `vendor/trinket-perf_defconfig vendor/r5x.config` | dynamic `r5x_dynpart` 6,566,707,200 list `odm product system system_ext vendor`, block devices `vendor system` | `crdroid.dependencies` (kernel, vendor, **`android_hardware_dolby`**), same sepolicy includes, `BOARD_SUPPORTS_OPENSOURCE_STHAL := true`, `TARGET_VENDOR_PROP/SYSTEM_EXT_PROP/ODM_PROP/…`, `BOARD_VENDORIMAGE_PARTITION_RESERVED_SIZE := 150000000`, AVB RSA4096 testkey | **official Android-16 crDroid reference** for crDroid conventions (dependencies file, prop splitting, OSS audio HAL), but wrong device class: header v1/Image.gz-dtb (juniper = v2/Image.gz), super includes `odm`+`system_ext` (juniper A5 has `csc`). Copy conventions, not values. |
| `LineageOS/android_device_motorola_rav` + `..._sm6125-common` @`lineage-24.0` (fleshed in `motorola-sm6125` org; local `_r3_81/moto_org/`) | **A/B** (`AB_OTA_UPDATER := true`) | header v2, `kernel/motorola/sm6125`, `vendor/trinket-perf_defconfig vendor/mot-trinket.config` | A/B virtual partitions | `motorola-sm6125/android_hardware_motorola`, moto sepolicy | Newest (2026-12) but A/B and Moto; only useful as **24.0-delta reference** (two-stage init, `androidboot.boot_devices`, displayservice HIDL). Strip A/B. |
| `log1cs/android_device_nokia_CAP` @`lineage-22.2` | A/B | `kernel/nokia/sm6125` | A/B | — | skip (A15, A/B). |
| `lineageos-on-pdx201/android_device_sony_pdx201` @`lineage-21` | A-only | `kernel/sony/sm6125`, `pdx201_defconfig` | dynamic 12,884,901,888 `SOD` partitions | Sony-specific | skip (A14-era, Sony partition scheme). |
| `LineageOS/android_device_vsmart_casuarina` @`lineage-22.2` (msm8953, Joy 3) | A-only | — | — | `lineage_casuarina.mk`, generic `fingerprint-service.lineage`, `persist.vendor.fingerprint.type=rear` | not a template; **Vsmart-brand precedent** for naming/fingerprint service conventions. |
| **`device_tree_juniper`** (TWRP 12.1, verified 54/54) | A-only | prebuilt stock `Image.gz`, header v2, DTBO 24 MiB | values in §5.1 | `qcom_decrypt`, FBE flags | **seed**: copy all measured values into the new `BoardConfig.mk`. |

### 5.3 File-by-file reuse list for `device/vsmart/juniper` (from #1 + #1a)

| File | Source | Juniper edits |
|---|---|---|
| `BoardConfigCommon.mk` + `BoardConfig.mk` | sm6125-common + ginkgo @lineage-23.2 | arch/cortex-a73, ALSA audio flags, qcwcn wifi flags, sepolicy includes: keep. Replace partitions with §5.1 + dynamic block from Floppy cr-16 (`BOARD_SUPER_PARTITION_*`, `qti_dynamic_partitions`-style group `juniper_dynpart`, `TARGET_COPY_OUT_*`). `TARGET_KERNEL_SOURCE := kernel/vsmart/juniper`, `TARGET_KERNEL_CONFIG := juniper_defconfig` (Track A) or `vendor/trinket-perf_defconfig vendor/xiaomi-trinket.config vendor/juniper.config` (Track B). cmdline from `device_tree_juniper`. Header v2 + `Image.gz` (already ginkgo's). `TARGET_OTA_ASSERT_DEVICE := juniper,juniper_rus,juniper_open`. Drop `hardware/xiaomi` vintf matrix or vendor it. Drop `TARGET_SCREEN_DENSITY 440` → measure juniper panel. |
| `common.mk` / `device.mk` / `lineage_juniper.mk` | sm6125-common + ginkgo | audio configs (`audio_policy_configuration.xml`, `audio_effects.xml`, `audio_io_policy.conf`, `audio_tuning_mixer_tavil.txt`, `audio_tuning_mixer.txt`), `configs/wifi`, `configs/powerhint.json`, `configs/public.libraries.txt`, `qti_whitelist.xml`, `rro_overlays/WifiOverlay`, `overlay*`: carry and verify against juniper stock `/vendor/etc`. `PRODUCT_NAME := lineage_juniper`, `PRODUCT_DEVICE := juniper`, `PRODUCT_MODEL := Vsmart Joy 4`; drop Xiaomi packages (miuicamera, `hardware/xiaomi` camera if unused). |
| `rootdir/bin/init.qcom.*.sh`, `rootdir/etc/init.qcom.rc`, `init.target.rc`, `ueventd.rc`, `fstab.zram` | sm6125-common | carry, diff against juniper stock `/vendor/etc/init/` + A5 `fstab.qcom` (drop `csc` line, keep metadata/FBE lines: `fileencryption=ice,wrappedkey`). |
| `config.fs`, `sepolicy/{vendor,private}` | sm6125-common | start from stock A5 vendor CIL (R3-06: compiles under A16 secilc v30, Test A PASS); add juniper nodes (`/dev/fpsensor`, `sec_nfc`, `wt-touch`, aw882xx sysfs). |
| `proprietary-files.txt`, `extract-files.py`, `setup-makefiles.py`, vendor `Android.bp` | own store (R3-05) | not from Xiaomi. A5 list for Track A; B8 list for Track B (R3-39). |
| `manifest.xml` + ODM manifest | ginkgo/sm6125-common | use ginkgo's per-SKU `ODM_MANIFEST_SKUS` + `manifest_willow.xml` pattern for juniper's NFC SKU (`odm/etc/vintf/manifest_nfc.xml`, R3-50). |
| `crdroid.dependencies` | r5x @16.0 | `android_kernel_vsmart_juniper`, `proprietary_vendor_vsmart_juniper`, optional dolby (only if juniper audio config needs it — it does not; aw882xx is the smart PA). |

## 6. Blob source: stock A5 vs B8 vs another device's vendor

| | A5 (V441E_RUS_U_A5_201208, A10, SDK 29) | B8 (V441A_OPN_U_B8_210521, A11, SDK 30) |
|---|---|---|
| VNDK | 29 | 30 (AIDL power/light/vibrator) |
| vendor kernel modules | **37** `.ko`, vermagic `4.14.117-perf+` | **39** `.ko`, vermagic `4.14.190-perf+` |
| partitions | `/vendor` (+ `odm/` inside) + `product` + `csc` | `system_ext` instead of `csc`; `odm` in vendor |
| VINTF manifest | v1.0, 96 HAL entries, target-level 4 | v2.0, 91 entries, target-level 4 |
| fstab in boot | A5 multi-FDT with `android,fstab` node | B8: 2 FDTs, **no fstab node** (ramdisk/vendor `fstab.default`/`fstab.emmc`) |
| AVB / OTA | has `CHAIN recovery` descriptor that testkey-TWRP unlock relies on | drops `CHAIN recovery`, bumps rollback indexes |
| size | vendor blob lines 3,329 active / 734,307,894 B (R3-05) | comparable (R3-39) |

- **R3-39 verdict stands**: B8 is the better *offline* vendor/blob/props/VINTF/fstab base for an Android 16 port
  (VNDK 30, AIDL light/power/vibrator, system_ext); A5 remains the base of record for unlock/AVB/TWRP/kernel-source.
  **Do not OTA/flash the phone to B8.**
- **Blob ↔ kernel pairing is not free.** Vendor `.ko` are `CONFIG_MODVERSIONS=y` + signed (stock A5 has
  `MODULE_SIG_FORCE=y`, R3-61), vermagic-pinned to the stock kernel version string:
  - **A5 modules** load only on a 4.14.117-perf+ kernel — that is exactly `ginkgo-q-oss` 4.14.117 (R3-61: with
    `MODULE_SIG_FORCE` off, stock modules load tainted `'E'`, `module_layout` CRC `0x28758ded` matches, 33 CRCs
    still to repair per R3-55 — Wi-Fi/audio dead until then).
  - **B8 modules** are 4.14.190-perf+ and will **not** load on a 4.14.357-openela kernel (Track B) without either
    vermagic/LOCALVERSION alignment + CRC repair or rebuilding those modules in-tree. This is the main
    Track B cost and is **not yet measured** (§8).
- **Other devices' vendors: no.** Hardware differs on every board (touch controller, fps ChipOne vs FPC/goodix,
  NFC sec_nfc vs nq-nci, cameras, sensors, display panel). Only tiny public pieces are reusable:
  juniper's own stock firmware images (`hdl_firmware.img`, `synaptics_firmware.img` come from the device vendor
  partition), audio tuning XMLs as format reference (ginkgo `configs/audio/*`), Wi-Fi ini (`WCNSS_qcom_cfg.ini`)
  as reference. The aw882xx userspace HAL config stays juniper's A5/B8 vendor one; the kernel driver
  (Track B only) comes from `xiaomi_sm6150` awinic v0.3.0.3. Casuarina (Vsmart, msm8953) shares nothing at
  binary level (different SoC), only naming conventions.
- **Caveat (R3-39)**: the A5 dump is RUS and B8 is OPN — NFC SKU, buyer props (`ro.csc.carrier`) and preinstalled
  apps differ; do not mix A5-RUS props with B8-OPN blobs blindly.

## 7. Ranked recommendations (device tree, kernel fork, blobs)

**Answer in one line**: device tree = `xiaomi_sm6125-common` + `ginkgo` @`lineage-23.2` + FloppyBuilds `cr-16`
dynamic-partition delta + `device_tree_juniper` measured values; kernel = **keep `ginkgo-q-oss` 4.14.117 now**
(Track A, boots-first) and **start `LineageOS/android_kernel_xiaomi_sm6125` @`lineage-23.2` 4.14.357-openela**
as the Android-16-native Track B; blobs = **own A5 vendor for Track A, own B8 vendor for Track B**, never
another device's.

### 7.1 Device tree (device/vsmart/juniper v2)

1. **Base**: `device/vsmart/juniper` ← `device/xiaomi/sm6125-common` + `device/xiaomi/ginkgo` @`lineage-23.2`
   (A-only, header v2, `Image.gz`, same SoC, same kernel fork, current A16 build system), board values taken
   from `device_tree_juniper/BoardConfig.mk` (§5.1), dynamic-partition block from `FloppyBuilds` `cr-16`,
   crDroid 16 conventions (`crdroid.dependencies`, prop splitting, `lineage_juniper.mk`) from
   `crdroidandroid/android_device_realme_r5x` @`16.0` (values not copied — r5x is header v1 / different super).
2. **Per-SKU NFC**: reuse ginkgo's `ODM_MANIFEST_SKUS` + `manifest_willow.xml` pattern for juniper's
   `odm/etc/vintf/manifest_nfc.xml` (R3-50).
3. **Sepolicy**: compile the stock A5 vendor CIL under A16 secilc v30 as verified in R3-06 (Test A PASS); add
   juniper device nodes (`/dev/fpsensor`, `sec_nfc`, `wt-touch`, aw882xx).
4. **Drop**: `csc` partition, `hardware/xiaomi`-specific packages/matrix (vendor or stub), Xiaomi camera/miuicamera,
   ginkgo screen density.

### 7.2 Kernel fork (ranked)

| Rank | Fork | Why | What to add |
|---|---|---|---|
| **A (now, continues R3-61/R3-79)** | `MiCode/Xiaomi_Kernel_OpenSource` @`ginkgo-q-oss` 4.14.117 (local `kernel_juniper`) | already builds: R3-79 combined rc=0, 160 s, `Image.gz` 11,032,578 B, 24-file patch (20 touch + 4 NFC); stock A5 `.ko` vermagic 4.14.117-perf+ matches | add **R3-45 chipone fps** (built separately rc=0, **missing from R3-79 tree**), R3-71 sec_nfc (in), R3-53 touch (in), optionally `touch-info.c` TID port from xiaomi_sm6125/flop, R3-55 CRC repair (33 CRCs) + `MODULE_SIG_FORCE=n`; aw882xx stays vendor module |
| **B (target)** | `LineageOS/android_kernel_xiaomi_sm6125` @`lineage-23.2` `77d2912bc00e` 4.14.357-openela (not 24.0: crDroid 16 = lineage-23.2; the 24.0 delta is only the A17 rebase) | gets **newer TCM + Wingtech `touch-info.c` (TID)** for free, plus in-tree `techpack/audio`, `qcacld-3.0`, `qca-wifi-host-cmn` — what the ginkgo 23.2 device tree expects | re-base R3-53 hold-over patch (wt-touch compatible + `hdl_firmware.img` + `update_tpfw_notifier`), R3-45 chipone (4.14.190→4.14.357), R3-71 sec_nfc; add awinic aw882xx v0.3.0.3 from `LineageOS/android_kernel_xiaomi_sm6150` @`lineage-24.0`; juniper DTS under `arch/arm64/boot/dts/` + `juniper_defconfig` |
| C (fallback) | `FlopKernel-Series/flop_ginkgo_kernel` @`floppy-unity` 4.14.357-openela `6fc28c03cb` | same TCM + touch-info as B, extra features (KSU); community not official | same as B |
| no | `android_kernel_motorola_sm6125`, `android_kernel_realme_r5x`, Nokia, OPPO, JingOS | no juniper advantage (Moto/R5x = no TID; older) | — |

### 7.3 Blobs

1. **Track A (ginkgo-q-oss 4.14.117)**: **own A5 vendor** (R3-05 `proprietary-files.txt`, 3,329 lines,
   734 MB, 37 `.ko` 4.14.117-perf+; VNDK 29 works with A16 system because vendor is A10 and the framework
   compat matrix tolerates VNDK 29 — same situation as ginkgo's A11 vendor). Do not use B8 modules here.
2. **Track B (4.14.357-openela)**: **own B8 vendor offline** (VNDK 30, AIDL light/power/vibrator, `system_ext`
   replacing `csc`; R3-39), after solving the 4.14.190→4.14.357 module loading question (§8). Keep A5 as the
   TWRP/AVB reference state; never flash B8.
3. **Other devices' vendor**: never wholesale. Only reference material (audio XML shape, WCNSS ini) and the
   in-tree kernel driver sources listed in §4.

## 8. Open questions / next steps

1. **Track B module loading**: line up `LOCALVERSION`/vermagic and `CONFIG_MODVERSIONS` of `android_kernel_xiaomi_sm6125`
   with B8's `4.14.190-perf+` modules, or rebuild the needed modules in-tree (qcacld, aw882xx, touch, sensors).
   Unmeasured: how many CRCs (R3-55's analogue for A5 was 33) and whether any blobs are unusable. **Measure
   first before committing to Track B as the shipping stack.**
2. **Juniper DTS** (R3-63 skeleton is still TBD; only `_r3_63/work/{transform_overlay.py,test-overlay-181.dtbo,trinket_144.dts}`
   exist): no public tree has a juniper DTS; Track A target = `arch/arm64/boot/dts/qcom/` (CAF) and Track B
   target = `arch/arm64/boot/dts/xiaomi/` (or qcom). Needed for touch/fps/NFC/aw882xx nodes.
3. **TID `touch-info.c` on Track A**: exists only in xiaomi_sm6125/flop/realme5 ODM; port to ginkgo-q-oss
   only if userspace expects `/sys/.../tid` nodes (stock juniper enables `CONFIG_TOUCHSCREEN_TID_*`).
4. **`hardware/xiaomi` dependency**: the ginkgo tree uses `hardware/xiaomi` (vintf XML, extract utils) — vendor
   only the matrix or drop.
5. **B8-Opn vs A5-RUS variants**: decide which buyer SKU the port targets (NFC SKU, `ro.csc.carrier`).
6. **camera/display/sensors HAL wiring** for juniper: ginkgo tree carries Xiaomi camera; juniper has no public
   camera source — blobs from A5/B8 vendor and a generic QCOM C2 manifest only; check which HAL packages
   (`camera.qcom`, `android.hardware.camera.provider@2.4`) the stock A5/B8 vendor expects.

## 9. Sources / evidence log (all live 2026-12-21; artifacts under `agents_out/_r3_81/`, `_r3_refs/`, `_r3_devs/files/`)

- `gh api repos/crdroidandroid/android_device_realme_r5x` + `.../commits` (16.0 head `8a60f49f1d8d` 2026-11-15);
  `.../android_kernel_realme_r5x` @16.0 `4c5b48ca74aa` 2026-11-24 (Makefile 4.14.357-openela);
  `proprietary_vendor_realme_r5x` 16.0; files saved `_r3_81/crd_r5x/{BoardConfig.mk,device.mk,lineage_r5x.mk,crdroid.dependencies,AndroidProducts.mk}`.
- `gh api repos/crdroidandroid/android_device_xiaomi_ginkgo/branches` (10.0…15.0, default 15.0 2025-05-26);
  `android_device_xiaomi_sm6125-common` only 15.0 (2025-05-29); `android_device_xiaomi_laurel_sprout` 15.0;
  `android_kernel_xiaomi_sm6125` 15.0.
- `gh api repos/FloppyBuilds/android_device_xiaomi_ginkgo/branches` (`cr-16` `95141148607f` 2026-01-28, default
  `lunaris-16`); `..._sm6125-common` `cr-16` `ddf35988af87`; `..._proprietary_vendor_xiaomi_*`; local manifest
  `_r3_rom/cmp/floppy_cr16_local_manifest_ginkgo.xml`; BoardConfig normalized diff (floppy vs LOS).
- `gh api repos/LineageOS/android_device_xiaomi_ginkgo/commits?sha=lineage-23.2|lineage-24.0`
  (`f5bdfd86dc49` / `b06ce2f0d887`); `..._sm6125-common` (`abd7e008` / `0e2b2bbfbc21`, 9 commits between);
  `..._laurel_sprout` (`0dde155c` / `d389daeb`); `android_kernel_xiaomi_sm6125` (`77d2912bc00e` 2026-09-19 /
  `e51dd574901c` 2026-11-26, pushed 2026-12-20).
- `gh api repos/LineageOS/android_device_motorola_rav` (created 2026-12-11) + `..._sm6125-common` (stub 241 B);
  `LineageOS/android_kernel_motorola_sm6125` @lineage-24.0 `61ab82ce4da8` 2026-12-09; org `motorola-sm6125`
  repos (`device_motorola_{sm6125-common,rav,doha,sofia,sofiap,sofiar}`, `android_kernel_motorola_sm6125`,
  `proprietary_vendor_*`, `android_hardware_motorola`, manifests); fetched `_r3_81/moto_org/{BoardConfigCommon.mk,common.mk,extract-files.py,lineage.dependencies}`.
- `gh api repos/LineageOS/android_kernel_xiaomi_sm6125/contents/arch/arm64/configs/vendor` (`trinket-perf_defconfig`,
  `xiaomi-trinket.config`, `ginkgo.config`, `laurel_sprout.config` → `_r3_81/los24_*`); `drivers/input/touchscreen`
  (`synaptics_tcm/*` 14 files, `touch-info.c` Wingtech, `nt36xxx_spi_c3j`, `goodix_gtx8`), `drivers/input/fingerprint`
  (`fpc1020`, `gf3208`, `goodix_fod`), `drivers/nfc` (`nq-nci` only), `techpack/audio`, `qcacld-3.0` in-tree.
- `gh api repos/FlopKernel-Series/flop_ginkgo_kernel` @`floppy-unity` `6fc28c03cb` 2026-12-08 (`git ls-remote`);
  `log1cs/msm-4.14` @`trinket/lineage-24.0` `fc91845cd3` 2026-12-11; `log1cs/android_kernel_nokia_sm6125` @lineage-22.2
  `76da8d2bf8`; `Amritorock/kernel_realme_sm6125` @android-17 `204bb51dd7`; `tejas101k/...` @kmain `b73a113717`;
  `Evolution-X-Devices/kernel_xiaomi_sm6125` @bka `9eacaaff21`; `JingOS-team/kernel4.14` @master `84a635cee6`
  (4.14.133); `oppo-source/android_kernel_oppo_sm6125` @oppo/sm6125_r_11.1 `47e5e4fb39` (4.14.180);
  `realme-kernel-opensource/realme5-kernel-source` @master `9f3bb66869` (4.14.98).
- `gh api repos/LineageOS/android_kernel_motorola_sm6150` (default `lineage-20`, 4.14.190, `chipone_fps_mmi`,
  import `86e68fa84b8b`); `LineageOS/android_kernel_motorola_sm6225` @lineage-24.0 (4.19.325 `cddd49a14f5c`
  2026-12-19; `drivers/input/misc/chipone_fps_mmi{,_v1}`, `drivers/nfc/sec_nfc/*` 11 files, `nfc/samsung/sec_nfc.c`,
  `techpack/audio/asoc/codecs/aw88261`); `LineageOS/android_kernel_xiaomi_sm6150` @lineage-24.0 (4.14.357-openela;
  `techpack/audio/asoc/codecs/awinic/` v0.3.0.3, `aw882xx.c` 48832 B); `LineageOS/android_kernel_vsmart_msm8953`
  @lineage-22.2 (`drivers/input/fingerprint/fpsensor/fpsensor_spi_tee.c`).
- `gh api search/code`: `"wt-touch,touchscreen"` → **0** results; `fpsensor_spi_tee` → 436; `qcom,fingerprint-gpio`
  → 423 (includes moto sm6225/sm6150 chipone_fps_mmi); `aw882xx_smartpa` → 1922; `sec_nfc` moto sm6225 → 11 files.
- `curl raw.githubusercontent.com/LineageOS/android/{lineage-23.2,lineage-24.0}/default.xml` → default revision
  `refs/tags/android-16.0.0_r4` / `android-17.0.0_r1`.
- Local ground truth: `device_tree_juniper/BoardConfig.mk` (measured partitions/header/cmdline), `_r3_refs/`
  (`device_xiaomi_ginkgo`, `device_xiaomi_sm6125-common`, `hardware_xiaomi` @lineage-23.2; `crdroid_device_xiaomi_*`
  @15.0; vendor BoardConfigVendor.mk), `_r3_devs/files/` (moto sofia/sofiap/doha/rav, nokia, pdx201, pchm30, amrit r5x),
  prior reports `r3_02`, `r3_05`, `r3_06`, `r3_26`, `r3_28`, `r3_34`, `r3_39`, `r3_45`, `r3_50`, `r3_53`, `r3_61`,
  `r3_71`, `r3_79`.
