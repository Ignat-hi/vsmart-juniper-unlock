# R3-28 — Vsmart Joy 4 (`juniper`) community work: repos, ROMs, trees, kernels, TWRP, GSI, unlock

Date: 2026-12-21
Scope: host-only (no adb, no phone), no subagents, no repo changes. Sources: GitHub API (`gh api` / `gh search`), DuckDuckGo + deep fetch, 4PDA, Telegram web previews, SourceForge, XDA tag page, tinhte.vn.
Evidence tags:

- **[V]** — fetched in this task run (HTTP 200, content read; GitHub facts via `gh api`).
- **[S]** — search-result snippet only (page 403 / login wall / JS).
- **[X]** — carried from the previous pass `agents_out/30_web_juniper.md` (2026-12-20), **not** re-fetched today.
- **[L]** — local workspace artifact (not public).

Scratch artifacts: `agents_out/_r3_community/` — `gh_vsmart_open_src_repos.json` (74 repos), `gh_bq_repos.json` (177), `thinhx2_repos.json` (558), `gh_search_repos_vsmart.json`. (The scratch dir was empty when this run started; all files are from this run.)

---

## 0. Bottom line

1. **Premise corrected — `github.com/vsmart-open-src` is not VinSmart and holds nothing for juniper.** 74 public repos, **all forks** (`fork=true`), created 2020-07-16 .. 2020-08-28, newest push 2020-08-24. Fork parents spot-checked: `bq/*` (official BQ/VinSmart drops) and `thinhx2/*` (community mirror of the 2019–2020 Vsmart work). The repo names cover only pre-2021 Vsmart/BQ devices (Active 1/1+, Joy 1/1+, Live V620A, Bee V220A, Joy 2+ V420A, Active 3 V530A, Active 4 V740A, Joy 3 casuarina V430A, Zangya Pro, Zero 6 Pro, Towa, Aquaris X2/X2 Pro/C, …). **Zero repos or branches matching `juniper | sm6125 | trinket | joy4 | v441`.**
2. **Official VinSmart kernel source exists only in the `github.com/bq` org, for the 2019 phones**: `bq/active-1`, `bq/active-1-Plus`, `bq/joy-1`, `bq/joy-1-Plus`, plus `bq/wlan_module_qcom_vsmart`, `bq/qca-wifi-host-cmn_vsmart`, `bq/fw-api_vsmart` (created 2019-03-26..29; last Vsmart push 2019-07-17). **No SM6125/trinket kernel drop, official or leaked, exists on GitHub.**
3. **No juniper device tree, vendor tree, kernel, TWRP, ROM or GSI success report exists publicly.** Same verdict as `30_web_juniper.md` (2026-12-20), re-verified today: `gh api search/repositories?q=vsmart+juniper` returns **2 repos total** — our own and the stock dump; `juniper+sm6125` returns 0.
4. **Only juniper-specific public artifacts**: (a) A3 Android 10 stock dump `THE-Neutron/vsmart_juniper_dump`; (b) **Android 11 (VOS 4.0, B8) build.prop sets** in `xdaGari/tadiphone-buildprop-archive`; (c) **Play Integrity JSONs** for A3 / A5 / B8 in `oujunke/PlayInterityPIFs`; (d) our own repo `Ignat-hi/vsmart-juniper-unlock`.
5. **VOS 4.0 (Android 11) was ported to Redmi Note 5 Pro (whyred) by NeFeroN** — `Vsmart Joy 4 - VOS 4.0.zip`, 1.3 GB, 2021-09-30 (`sourceforge.net/projects/neferon-s-porthub/files/Vsmart/Joy/`), Telegram `t.me/s/WhyredOOS/442` ("VSmart Joy 4 — Android 11 - VOS 4.0 … Based on 4.19 Kernel"). It ports Joy 4's VOS 4.0 **to whyred, not to juniper** — but it proves the Android 11 base was extracted and booted on another device, and its notes (what works/broke) are a data point about the VOS 4.0 base.
6. **Unlock**: no public juniper unlock exists. The 4PDA "unlock guide" quote (#4864, 15.04.2022) is the **Vsmart Live** guide (tinhte.vn thread 3040031, 2019): `fastboot flashing unlock` + `fastboot flashing unlock_critical`, flash TWRP, `fastboot --disable-verity --disable-verification flash vbmeta`. It needs the OEM-unlock toggle in Developer options and a Vsmart Live (A/B); the 4PDA replies show no confirmation for Joy 4. A UMT "Reset FRP OK" post via EDL (forum.gsmhosting.com 3313927 [S]) is repair-only. The CVE-2021-1931 route from the previous report is unchanged (no public juniper exploit).
7. **Adjacent Vsmart community**: casuarina (Joy 3, SDM632 / msm8953) is the only Vsmart device with official LineageOS — `LineageOS/android_device_vsmart_casuarina` + `android_kernel_vsmart_msm8953`, branch lineage-22.2 (Android 15); /e/OS, LineageOS-for-microG and LMODroid builds exist too (latest casuarina build 2026-12-14) [V via customdroid.info]. Active 5 / Aris 5G trees by thinhx2 (2023) are empty or README-only placeholders. Live 1 (sm6150) kernel `LumiPlayground/android_kernel_vsmart_vin6150` (lineage-20, 2024, "Untested"). The most recently active Vsmart kernel is `log1cs/android_kernel_vsmart_msm8953` (casuarina, lineage-22.2, 1.66 GB, pushed 2026-05-11). `itzfelixv/casuarina-exploit` (2026-12-11) is a high-level write-up only (no exploit code) of a casuarina root from `adb shell` (uhid UAF + CVE-2022-25664 KGSL leak).
8. **For the crDroid 16 port: nothing juniper to copy — it is greenfield.** Use our TWRP 12.1 tree + stock A11/A10 blobs, casuarina (LineageOS 22.2) and SM6125 trinket trees (R3-27) as structure templates, R3-02 for the kernel base, and the B8 build.prop / PIF data for product props and fingerprint.

---

## 1. Method and obstacles

### GitHub API runs (2026-12-21)

- Org/user repo dumps: `vsmart-open-src` (74), `bq` (177), `thinhx2` (558), `log1cs`, `LumiPlayground`, `kuroyae`, `nhglong`, `leeminh888`, `Vsmart-Developer`, `itzfelixv`, `Linux-On-Sdm6Series`.
- Repo searches: `vsmart juniper`, `"Vsmart Joy 4"`, `juniper sm6125`, `vsmart kernel`, `vsmart device tree`, `vsmart twrp`, `vsmart rom`, `vsmart org:LineageOS`; plus `gh search repos vsmart`.
- Code search: `juniper_open in:path` (24 hits, 3 genuine repos), `V441A_OPN_U_B8_210521` (8 hits, 2 genuine repos); earlier also `"juniper twrp"` (0).
- Metadata, fork parents, branches, commits, releases, directory listings fetched for every repo cited below.
- Rate limit: the `gh search code` endpoint returned a parse error near the end of the run (rate limit); the last searches were re-run via `gh api search/repositories` and `search/code` with results shown above.

### Web runs

- DDG: short queries only (long ones trigger bot-detection "No results"): `Vsmart Joy 4 custom ROM LineageOS crDroid`, `"Vsmart Joy 4" root GSI 2025`, `romprovider VOS 4.0 Firmware Vsmart Joy 4`, plus the earlier batch (TWRP, root, unlock, GSI, juniper, SM6125, 4PDA, voz.vn, gsmhosting, reddit, youtube).
- Fetched [V]: 4PDA thread 1012846 pages `st=0`, `st=4860`, `st=5100`, `st=5800`; `xdaforums.com/tags/vsmart/`; `t.me/s/vsmartupdate`; `t.me/s/WhyredOOS` (around post 442); `t.me/s/hlongupdates`; `sourceforge.net/projects/neferon-s-porthub/files/Vsmart/Joy/`; `romprovider.com/vos-4-0-firmware-vsmart-joy-4/`; `xdafirmware.com/vsmart-joy-4/`; `tinhte.vn/thread/…3040031/`; `customdroid.info/device/vsmart-joy-3`.
- Blocked [S]: `voz.vn/t/up-rom-vsmart-joy-4.746617/` and `voz.vn/t/unlock-boot-loader-vsmart-joy-4…1290221/` — Cloudflare 403 (plain and `browser_fetch_once solve_cloudflare`); `forum.gsmhosting.com/vbb/f970/vsmart-joy-4-v441a-reset-frp-ok-3313927/` — Cloudflare 403; `gsmforum.ru` threads 347161 / 25006 — not re-fetched today ([X]); `thecustomrom.com` — 403; `vsfan.vn` — domain does not resolve (dead); Facebook groups — login wall; `w3bsit3-dns` — no Joy 4 material found; GitLab / Codeberg — no Vsmart/juniper repos; `romgsivn/Vsmart` releases — fetched earlier in this run [V].

---

## 2. `vsmart-open-src` re-verification (the premise to correct)

Source: `gh api orgs/vsmart-open-src/repos --paginate` → `_r3_community/gh_vsmart_open_src_repos.json`.

| Fact | Value |
|---|---|
| Public repos | 74 |
| `fork` | 74 / 74 `true` |
| Created | 2020-07-16 .. 2020-08-28 |
| Newest `pushed_at` | 2020-08-24 |
| Fork parents (spot-checked) | `bq/qca-wifi-host-cmn`, `bq/fw-api`, `bq/wlan_module_qcom`, `bq/aquaris-X2-Pro`, `bq/aquaris-X2`, `bq/aquaris-C`, `bq/wlan_module_qcom_vsmart`, `bq/qca-wifi-host-cmn_vsmart`, `bq/fw-api_vsmart`, `bq/active-1-Plus`; `thinhx2/active-1`, `thinhx2/joy-1`, `thinhx2/android_kernel_vsmart_casuarina-open`, `thinhx2/android_device_vsmart_live-twrp`, `thinhx2/android_device_vsmart_V620A` |
| juniper / SM6125 / trinket / Joy 4 / V441 repos or branches | **none** |

Repo names (74): `qca-wifi-host-cmn, fw-api, wlan_module_qcom, aquaris-X2-Pro, aquaris-X2, aquaris-C, wlan_module_qcom_vsmart, qca-wifi-host-cmn_vsmart, fw-api_vsmart, active-1-Plus, android_kernel_bq_msm8953, jeice8940-q, jeice8940-p, zangyapro-q, linux-vsmart-jeice8940, device-vsmart-jeice8940, joy-1, joy-1-Plus, active-1, …, android_device_vsmart_V620A, android_vendor_vsmart_sm6150-common, android_device_vsmart_sm6150-common, v620a-line, sm6150-common-line, android_device_vsmart_V530A, …, android_kernel_vsmart_casuarina-open, android_device_Vsmart_V230A-twrp, android_device_vsmart_V430A-TWRP, android_device_vsmart_V330A_TWRP, android_device_vsmart_V320A_TWRP, android_device_vsmart_live-twrp, android_device_Vsmart_V420A-TWRP, vsmart_NARA_DxE, android_kernel_bq_sdm660, android_kernel_nokia_sdm660, android_kernel_vsmart_sdm660, android_device_Vsmart_V220A, androd_device_Vsmart_V220A-twrp, android_device_vsmart_V230A, android_system_core-1, android_device_vsmart_V530A-twrp, android_frameworks_opt_net_wifi, android_vendor_vsmart_V530A, android_frameworks_base, android_device_vsmart_jeice8940, android_device_vsmart_zangyapro, android_device_vsmart_zero6pro, android_device_vsmart_towa, androd_vendor_Vsmart_V220A, android_device_Vsmart_PQ4001-twrp, bbb, msm-3.18, msm-4.4, android_vendor_vsmart_V620A, android_vsmart_zangyapro_twrp, android_device_vsmart_zangyapro-twrp, zangyapro_twrp, android_device_vsmart_V740A, android_vendor_vsmart_V740A, android_device_bq_sdm660-common, android_device_bq_zangyapro, proprietary_vendor_bq, android_device_vsmart_V620A-pbrp, android_device_vsmart_V620A-pbrp-1`.

**Verdict:** a community fork-mirror (the 2019–2020 Vsmart modding scene: thinhx2, and the official drops it forked from `bq`). It is **not** an official VinSmart GitHub organisation and has no Juniper/SM6125 material. Do not cite it as a VinSmart source in the port docs.

---

## 3. Juniper-specific artifacts (complete public list)

### 3.1 `THE-Neutron/vsmart_juniper_dump` — stock A3 (Android 10) dump [V]

| Field | Value |
|---|---|
| URL | https://github.com/THE-Neutron/vsmart_juniper_dump |
| Created / pushed | 2022-02-08 07:16Z / 07:23Z |
| Default branch | `juniper_open-user-10-QKQ1.200603.001-V441A_OPN_U_A3_201022-release-keys` (only branch) |
| Head | `b998c1720458` ("Add system for …A3…"), history: extras → vendor → apps → system (4 commits, all 2022-02-08) |
| Size / stats | 1 666 396 KB (≈1.67 GB); ★1, 0 forks, 0 issues |
| Relevance | firmware dump only. Same tree used for the fstab/build.prop analysis in `30_web_juniper.md` §3. **Not a device tree** — no `Android.bp`, `BoardConfig.mk`, `*.mk` product makefiles; it is an extracted stock filesystem. |

### 3.2 Android 11 / VOS 4.0 (B8) build props — `xdaGari/tadiphone-buildprop-archive` [V]

- URL: https://github.com/xdaGari/tadiphone-buildprop-archive/tree/main/.other/vsmart/juniper/juniper_open-user-11-RKQ1.201105.002-V441A_OPN_U_B8_210521-release-keys
- Repo: "build.prop collection from dumps.tadiphone.dev/dumps" (created 2024-07-19); `.other/vsmart/` also has casuarina, clover, fivestar, jacaranda, jacarandapro, v620a, willowpro — **no other juniper variant**.
- Files (5): `product.build.prop`, `system.system.build.prop`, `system_ext.build.prop`, `vendor.build.prop`, `vendor.odm.etc.build.prop`.
- Verified values: fingerprint `vsmart/juniper_open/juniper:11/RKQ1.201105.002/V441A_OPN_U_B8_210521:user/release-keys`; SDK 30; build date 2021-05-22; SPL 2021-05-01; `ro.build.characteristics=nosdcard`; `ro.product.product.model=Joy 4`.
- Relevance: **primary source for a crDroid device/vendor tree's product props** (product/system_ext/vendor/odm split), and confirmation that the Android 11 B8 firmware is public.

### 3.3 Play Integrity JSONs — `oujunke/PlayInterityPIFs` [V]

- URL: https://github.com/oujunke/PlayInterityPIFs/tree/main/vsmart/juniper (repo created 2024-01-27)
- Three dirs, each `custom.pif.json` + `build.prop` + `vendor-build.prop`:
  - `juniper_open-user-10-QKQ1.200603.001-V441A_OPN_U_A3_201022-release-keys` (SECURITY_PATCH 2020-10-01, FIRST_API_LEVEL 29)
  - `juniper_open-user-10-QKQ1.200603.001-V441A_OPN_U_A5_201208-release-keys` (SECURITY_PATCH 2020-12-01)
  - `juniper_open-user-11-RKQ1.201105.002-V441A_OPN_U_B8_210521-release-keys` (SECURITY_PATCH 2021-05-01)
- Common fields: PRODUCT `juniper_open`, DEVICE `juniper`, MANUFACTURER/BRAND `vsmart`, MODEL `Joy 4`, FIRST_API_LEVEL 29.
- Relevance: fingerprint/security-patch values; reference PIF config (not a ROM).

### 3.4 Our own repo (for completeness, not prior art)

- https://github.com/Ignat-hi/vsmart-juniper-unlock — created 2026-12-20, pushed 2026-12-21; "Vsmart Joy 4 (juniper): temporary root v3, TWRP 12.1 device tree, ABL bootloader-unlock research"; ★0, 0 forks.
- It is now the only juniper repo besides the dump that GitHub search returns (`vsmart juniper` → 2 results).

### 3.5 Firmware / OTA links for juniper found in the sweep

| Link | What | Tag |
|---|---|---|
| https://t.me/s/vsmartupdate/255 | channel "Đây Là Channel Vsmart Dev Việt" (435 subs): `#Joy4 #Vos4 #Offical` → full OTA `https://android.googleapis.com/packages/ota-api/package/b509d2a5eb4453eeb6e8c3c8930f84ace0342478.zip` | [V] |
| https://romprovider.com/vos-4-0-firmware-vsmart-joy-4/ | "VOS_4.0 Full OTA, up to 1.8GB, SDM665, Gapps included" — page links the same OTA; says "stock recovery → install update from SD card" | [V] |
| https://xdafirmware.com/vsmart-joy-4/ | `Vsmart_Joy_4_Qual_3.0_OTA.zip`, 1.6 GB (VOS 3.0/A10), free mirror + paid mirror; recovery install | [V] |
| https://4pda.to/forum/index.php?showtopic=1012846&st=40 (link `p=107422333` in post #1) | "Ручное обновление до VOS4 (Вьетнамская прошивка без NFC)" | [V] (post #1 text) |
| https://4pda.to/forum/index.php?showtopic=1012846 (post #1 links `p=103141515` "Прошивка для recovery", `p=106052459` mini-FAQ, GCam, NFC partial fix, teardown) | thread index | [V] |

---

## 4. Vsmart / SM6125 community repos — and why none of them is reusable for juniper

All metadata below fetched via `gh api` on 2026-12-21 [V].

### 4.1 Official VinSmart kernel source drops (`github.com/bq`)

| Repo | Description | Created | Last push | Note |
|---|---|---|---|---|
| https://github.com/bq/active-1 | Linux Kernel source code for the device Vsmart Active 1 | 2019-03-26 | 2019-07-03 | 2019 Vsmart drop |
| https://github.com/bq/active-1-Plus | Linux Kernel source code for the device Vsmart Active 1+ | 2019-03-26 | 2019-07-03 | 2019 Vsmart drop |
| https://github.com/bq/joy-1 | Linux Kernel source code for the device Vsmart Joy 1 | 2019-03-26 | 2019-07-03 | 2019 Vsmart drop |
| https://github.com/bq/joy-1-Plus | Linux Kernel source code for the device Vsmart Joy 1+ | 2019-03-26 | 2019-07-17 | 2019 Vsmart drop |
| https://github.com/bq/wlan_module_qcom_vsmart | Wlan module source code for Vsmart qcom devices | 2019-03-29 | 2019-07-17 | WLAN |
| https://github.com/bq/qca-wifi-host-cmn_vsmart | CNSS WLAN Host Driver | 2019-03-29 | 2019-07-03 | WLAN |
| https://github.com/bq/fw-api_vsmart | (WLAN fw-api) | 2019-03-29 | 2019-07-03 | WLAN |

(Device-side branch names in the 2022 casuarina repo list these pre-2020 models as QM215/SDM450/SDM632 era — see `log1cs/android_kernel_vsmart_msm8953` branches: `VSM_V320_QM215…`, `VSM_V330_QM215…`, `VSM_V420_SDM450…`, `VSM_V430-SAILFISHOS_SDM632…`; none of them is SM6125.)

The `bq` org has 177 repos (2014–2023, mostly BQ phones); **no trinket / SM6125 / Vsmart repo exists there** — the Vsmart kernel drops stop at 2019.

### 4.2 Community Vsmart trees/kernels (all non-juniper)

| Repo | Device / chip | Date | Note |
|---|---|---|---|
| https://github.com/LineageOS/android_device_vsmart_casuarina | Joy 3 / Joy 3+ (V430A, SDM632) | lineage-22.2, pushed 2025-09-12 | **official LineageOS**; the only Vsmart device with official LineageOS |
| https://github.com/LineageOS/android_kernel_vsmart_msm8953 | casuarina | lineage-22.2, pushed 2026-11-14 | official kernel |
| https://github.com/log1cs/android_kernel_vsmart_msm8953 | casuarina (V430, SDM632; branches also 2018 V320/V330/V420 names) | created 2024-11-01, pushed 2026-05-11, 1.66 GB, default `lineage-22.2`, ★2 | "Stock kernel CAF tag: LA.UM.7.6.2.r1-08800-89xx.0"; newest active Vsmart kernel |
| https://github.com/kuroyae/android_kernel_vsmart_msm8953 | casuarina | 2026-11-01 | same CAF tag |
| https://github.com/kuroyae/kernel_vsmart_vin8953 | casuarina | 2024-03-14 | WIP 4.9 |
| https://github.com/kuroyae/android_device_vsmart_casuarina | casuarina | 2024-03-22 | device tree |
| https://github.com/kuroyae/vendor_vsmart_vin8953 | casuarina | 2024-03-22 | vendor |
| https://github.com/LumiPlayground/android_kernel_vsmart_vin8953 | casuarina msm8953/37 | 2024-03-22 | "msm-4.9 based" |
| https://github.com/LumiPlayground/android_device_vsmart_msm8953-common | casuarina common | 2024-03-22 | |
| https://github.com/LumiPlayground/android_device_vsmart_vin8953 | "Vsmart Joy 3 (vin8953) device tree" | 2024-03-22 | |
| https://github.com/LumiPlayground/android_kernel_vsmart_vin6150 | Vsmart Live 1 (sm6150) | created 2024-05-08, pushed 2024-05-09, 1.38 GB, default `lineage-20` | "STATUS: Untested"; commits "arm64: dts: qcom: Add Vsmart Live dtbs", "techpack: asoc: sm6150: Add Vsmart changes" |
| https://github.com/nhglong/twrp_device_vsmart_casuarina | casuarina | 2022-09-07 → 2024-03-03 | TWRP tree |
| https://github.com/nhglong/twrp_device_vsmart_willowpro | Star 4 | 2023-07-04 | TWRP tree |
| https://github.com/leeminh888/recovery-tree-V420A | Joy 2+ V420A | 2021-03-24 | SHRP/recovery |
| https://github.com/leeminh888/twrp_device_vsmart_casuarina | casuarina | 2021-03-19 | |
| https://github.com/long266/twrp_device_vsmart_casuarina / _willowpro / _sugarcane | Joy 3 / Star 4 / Star 3 | 2022 | TWRP trees |
| https://github.com/thinhx2/android_kernel_vsmart_casuarina-open | casuarina | 2020-04-24, 180 MB | "base on tag: LA.UM.8.6.2.r2-01900-89xx.0, working 80%" |
| https://github.com/thinhx2/android_kernel_vsmart_sdm660 | SDM660 Vsmarts | 2019-12-06 | rebased kernel |
| https://github.com/thinhx2/msm-4.9 | — | 2022-10-21, reported size 0 KB | "Vsmart kernel leaked source"; default branch `VSM_V430-SAILFISHOS_SDM632_2018…`; branch names only for V320/V330/V420/V430 (QM215/SDM450/SDM632) — **no SM6125 branch** |
| https://github.com/thinhx2/msm-4.4 | Active 1 | 2020-04-28 | CAF 4.4 |
| https://github.com/thinhx2/vsmdtb | legacy Vsmart | 2020-07-17 | dtb for lk2nd |
| https://github.com/thinhx2/android_device_vsmart_abies | Active 5 | 2023-05-24 | **empty repo** ("This repository is empty") |
| https://github.com/thinhx2/android_device_vsmart_jacaranda5g | Aris 5G Pro | 2023-06-14 | **README.md only**; vendor repo also README.md only |
| https://github.com/thinhx2/android_device_vsmart_poinciana | Aris 5G proto | 2023-05-23 | **empty repo** |
| https://github.com/Linux-On-Sdm6Series/kernel_vsmart_PQ6001 | Active 1 | 2020-06-21 | halium-9.0 |
| https://github.com/Vsmart-Developer (org) | V620A (Live) | 2020-02-23 | device/vendor/kernel/recovery, V620A only |
| https://github.com/AndroidBlobs/device_vsmart_V620A / _V220A / _V420A | dummy trees | 2020 | "Dummy device tree" |
| https://github.com/nguyenphuthai2k6/android_device_vsmart_star4 | Star 4 | 2023-11-02 | device tree |
| https://github.com/romgsivn/Vsmart | "VOS GSI (Vsmart smartphone) for all Treble device" | 2020-07-03 | releases: `vos3.0/VOS3.0Bitch.zip` (1.6 GB, "VOS 3.0 for Vsmart Joy 2+"), `pixel/PixelExperience_ARM64AB-10.0-20200118-2138-GSI.img.xz` (1.02 GB), `joy3/joy3_full_ota.zip` (1.58 GB) — **not juniper** |
| https://github.com/hyperion70/twrp_device_vsmart_casuarina | casuarina | 2021-01-22 | TWRP [X] |
| https://github.com/itzfelixv/casuarina-exploit | Joy 3 casuarina (MSM8953, Android 10, kernel 4.9.206) | 2026-12-11 | **write-up only** ("exploit source code, binary payloads, offsets are omitted"): uhid UAF + CVE-2022-25664 KGSL leak → uid 0, `u:r:kernel:s0` from `adb shell`. Not juniper, not bootloader unlock |

### 4.3 SM6125 pointers (other devices — R3-27 territory, listed only as signposts)

| Repo | What | Date |
|---|---|---|
| https://github.com/log1cs/android_kernel_nokia_sm6125 | "Kernel source for Nokia SM6125 platform. Rebased on top of LineageOS/android_kernel_qcom_sm8150 kernel." (Nokia 5.3, CAP) | created 2023-08-10, pushed 2025-06-29 |
| https://github.com/log1cs/msm-4.14 | "msm-4.14 for supported devices: Nokia MSM8998 [experimental], Motorola SM6125 [trinket]" | pushed 2026-12-16 |

No Vsmart/SM6125 tree exists in any Vsmart-related user/org (checked LumiPlayground, kuroyae, nhglong, leeminh888, thinhx2, log1cs, itzfelixv, Vsmart-Developer, LineageOS org).

---

## 5. GSI / custom ROM success reports

- **No juniper GSI or custom ROM success report exists** in any source checked (XDA, 4PDA, voz.vn, tinhte, Telegram, GitHub, Reddit, YouTube, Facebook snippets). The juniper modding footprint is firmware/modding Q&A only.
- XDA `https://xdaforums.com/tags/vsmart/` [V] — exactly **3 threads**: "GSI For Vsmart Active 1+" (Mar 2026), "Red screen during boot animation" (Joy 3, Oct 2022), "Why QFIL failed on stock firmware… Joy 1 Plus (PQ4002)" (Mar 2021). **No Joy 4 thread.**
- XDA other-Vsmart threads surfaced in searches: "Vsmart Live V620A - TUT unlock bootloader-root-rom" (thread 4005729), "[ROM][10][ARM64] VsmartOS (VOS) 3.0 Port for Galaxy J7 2016" (4326349 — VOS 3.0 from Joy 2+ V420A), "[SHARE] Vsmart Star 4 (3GB RAM) Full Stock Dump ROM (VOS 4.0 / Android 11) via MTK Client" (4795277), Star 4 TWRP / mtkclient unlock guide, `realdtn2/Vsmart-Star-4-Images` — all MTK/other devices [S]/[X].
- Custom-ROM index sites: thecustomrom.com / customdroid.info list **only casuarina** for Vsmart (LineageOS 22.2 official Android 15 by Tuan Anh & nhglong, /e/OS 4.5.1, LineageOS-for-microG 22.2, LMODroid 6.2; latest build 2026-12-14) [V via customdroid; thecustomrom 403].
- **The one VOS 4.0 port that exists** — NeFeroN's `Vsmart Joy 4 - VOS 4.0.zip` for **whyred (Redmi Note 5 Pro)**:
  - SourceForge listing [V]: https://sourceforge.net/projects/neferon-s-porthub/files/Vsmart/Joy/ — one file, `Vsmart Joy 4 - VOS 4.0.zip`, 1.3 GB, dated 2021-09-30; "Ports by NeFeroN for Whyred!"; direct download URL `…/Vsmart/Joy/Vsmart%20Joy%204%20-%20VOS%204.0.zip/download`.
  - Telegram `t.me/s/WhyredOOS/442` [V]: "VSmart Joy 4 — Android 11 - VOS 4.0 · Build date 30.09.2021 · Based on 4.19 Kernel. Changelog: BT working, Hotspot working, 'Ok, Google' working, DT2W working. Bugs: SafetyNet (need magisk module), Face unlock. Instruction: Wipe System, Vendor, Data, Cache, Dalvik. Download: Pling https://www.pling.com/p/1390237/#files-panel. Thanks: EdwinMoq, CyberPhantom, Creativchic, Arnav and testers."
  - YouTube demo videos `z3OjNzuLpSc`, `QFAwPdym2GY` [S].
  - Read as: the Joy 4 VOS 4.0 base (system/vendor) was unpacked and booted on a 4.19 whyred — evidence the A11 base is usable as a blob source, **not** a juniper port.
- 4PDA thread 1012846 [V]: 291 pages (~5811 posts), last post 2026-11-13; 2026 pages are battery/hardware failures only; no ROM/GSI/TWRP success posts in the fetched pages (`st=0`, `4860`, `5100`, `5800`).
- voz.vn threads 746617 ("Up rom Vsmart Joy 4" — "Con Joy 4 Vos 4.0 có up dc rom khác, cụ thể là rom pixel không các bác nhỉ", i.e. a question; page 2 heat-mod talk) and 1290221 ("Unlock Boot Loader Vsmart Joy4", Oct 2026, 0 replies) [S].
- Telegram `t.me/s/vsmartupdate` [V] ("Đây Là Channel Vsmart Dev Việt", 435 subs): mostly OTA links for other Vsmart models, post 255 = Joy 4 VOS 4.0 OTA, post 252 = MIUI 12 port for Vsmart Live; no juniper ROM.
- Telegram `t.me/s/hlongupdates/174` [S]: "LineageOS 22.2 - OFFICIAL | Android 15 For Vsmart Joy 3 / Joy 3+ NFC (casuarina) … By Tuan Anh & nhglong" — casuarina, not juniper.

---

## 6. Unlock-method discussion found in the sweep

- **4PDA post #4864 (15.04.2022, the_garden_fox), page `st=4860`** [V]: quotes a Vietnamese "unlock bootloader if on ROM without OEM unlock" guide. The guide is **tinhte.vn thread 3040031, "Vsmart live - Hướng dẫn unlock boot - root - teamwin - rom", 20/11/2019, for Vsmart Live (V620A, A/B)** [V]:
  - enable OEM unlocking in Developer options (the poster offered to enable it by remote help for ROMs where the toggle is hidden);
  - `adb reboot bootloader`; `fastboot flashing unlock`; confirm on phone (wipes); boot to bootloader again; `fastboot flashing unlock_critical`;
  - flash TWRP over fastboot, flash Magisk;
  - `fastboot --disable-verity --disable-verification flash vbmeta vbmeta.img`; reboot;
  - GSI install notes (do not wipe vendor; resize system for GApps).
  - 4PDA replies #4865–4881 show **no confirmation** that any of this works on Joy 4 ("судя по отсутствию ответов, рут так и не пришёл").
- **4PDA #5102–5110 (Aug 2022, page `st=5100`)** [V]: no OEM unlock toggle on Android 10/11; "При попытке прошить раздел frp просит аутентификацию"; no Vietnamese unlock firmware for Joy 4.
- **forum.gsmhosting.com thread 3313927 "Vsmart Joy 4 V441A Reset FRP OK = UMT"** [S]: UMT box FRP reset via EDL (phone off, Vol UP + Vol DOWN + USB). FRP only, no bootloader unlock.
- **gsmforum.ru threads 347161 / 25006** [X]: EDL backup/dump, Sahara handshake HW_ID `0x0010A0E1016E0000 (VinSmart)`, emmc_tool2, paid partial dump.
- **Facebook groups** (modandroidvn, congdongandroidroot, VsmartVietnam, VsmartFansClubVN) [S]: login-walled; the "How to unlock Bootloader Vsmart Joy 4" post is a copied Sony `fastboot -i 0x0fce oem unlock` guide (not applicable).
- **CVE-2021-1931** (Qualcomm ABL fastboot RX overflow; SD665/SM6125 listed) — no public juniper exploit found today; conclusion of `30_web_juniper.md` §0/§5 stands unchanged.
- No new unlock tool, key, firehose programmer or auth bypass appeared in any 2026 search.

---

## 7. Leaked / stock kernel source and Qualcomm BSP status

- **Virgin stock/leaked juniper kernel source: none found.** GitHub code search for juniper-specific strings returns only the build.prop / PIF repos above; repo search `vsmart kernel` returns the 20 repos listed in §4 (bq 2019 drops, thinhx2/sdm660/casuarina, log1cs casuarina, LumiPlayground vin6150/vin8953, LineageOS casuarina) — **none SM6125**.
- VinSmart's kernel publication practice: source drops for the 2019 phones on `github.com/bq` only; nothing for the 2020 devices (casuarina, juniper, V620A was community) — the community mirrored/forked what existed (`vsmart-open-src`, `thinhx2`).
- The "Vsmart kernel leaked source" label on `thinhx2/msm-4.9` (2022-10-21) is a 0-KB repo holding only 2018-era branch names (V320/V330/V420/V430, QM215/SDM450/SDM632) — **no SM6125**.
- Qualcomm BSP: public SM6125/trinket CAF kernel trees exist via CodeLinaro and GitHub mirrors (in R3-02/R3-27 scope); Vsmart has published no 4.19/trinket source and no juniper DTS. Nothing juniper-specific here.
- Local: `root/ksrc` holds only 14 flattened generic 4.14 files, no source tree (see `22_ksrc.md`) [L].

---

## 8. Recommendations for the crDroid 16 port

1. **Treat the port as greenfield.** There is no juniper tree, kernel, vendor blob set or ROM to fork; searches are exhausted (GitHub, XDA, 4PDA, voz.vn, Telegram, tinhte, Facebook). Do not budget time on more "prior art" hunting; only the artifacts in §3 are worth downloading.
2. **Blob source**: use the B8 (Android 11) OTA (`b509d2a5eb4453eeb6e8c3c8930f84ace0342478.zip`, §3.5) if it downloads, else our dump of the phone (A5/A3). Cross-check the B8 build.prop set in `xdaGari/…/.other/vsmart/juniper/…B8…` for the product/system_ext/vendor/odm split before writing product makefiles.
3. **Device/vendor tree**: structure it like `LineageOS/android_device_vsmart_casuarina` + the SM6125 trinket-common trees of R3-27; start from our working TWRP tree (fstab, board flags) and the dump's property files. The B8 fingerprint `vsmart/juniper_open/juniper:11/RKQ1.201105.002/V441A_OPN_U_B8_210521:user/release-keys` and the PIF JSONs are ready-made for `PRODUCT_BUILD_PROP_OVERRIDES` / fingerprint props.
4. **Kernel**: decide in R3-02. A 4.19 SM6125 CAF base (LA.UM.x trinket) + juniper dtb/dtbo extracted from the phone is the line to pursue; `log1cs/android_kernel_nokia_sm6125` (SM6125 kernel rebased onto the LineageOS sm8150 common kernel) and `log1cs/msm-4.14` are reference patterns for "SM6125 on a modern Android common kernel" (R3-27 has the device details).
5. **Vsmart conventions**: for Vsmart-specific quirks look at `casuarina` (official LineageOS 22.2, device tree + kernel, and the community lineage-22.2 trees by LumiPlayground / kuroyae / log1cs) and the older Vsmart trees (thinhx2 V620A/V420A/V430A) for stock layout habits; do not expect chipset-level reuse (SDM632 vs SM6125).
6. **Community**: the only active Vsmart dev concentrators are the casuarina maintainers (nhglong, Tuan Anh), the `thinhx2`/`log1cs`/`LumiPlayground`/`kuroyae` users, Telegram `t.me/vsmartupdate` and `t.me/vsmartvietnam`, and the 4PDA thread — none has juniper work, but they are the only people with Vsmart-specific know-how. `itzfelixv/casuarina-exploit` (Dec 2026) shows the Vsmart rooted-kernel-exploit scene is alive (different SoC/kernel; write-up only).
7. **Unlock**: nothing public supersedes our ABL / CVE-2021-1931 work; the 4PDA quote is a Live guide and the UMT item is FRP-only.

---

## 9. Link index (all URLs cited)

Juniper:
- https://github.com/THE-Neutron/vsmart_juniper_dump
- https://github.com/xdaGari/tadiphone-buildprop-archive/tree/main/.other/vsmart/juniper
- https://github.com/oujunke/PlayInterityPIFs/tree/main/vsmart/juniper
- https://github.com/Ignat-hi/vsmart-juniper-unlock
- https://t.me/s/vsmartupdate/255
- https://romprovider.com/vos-4-0-firmware-vsmart-joy-4/
- https://xdafirmware.com/vsmart-joy-4/
- https://4pda.to/forum/index.php?showtopic=1012846 (+ `&st=40`, `&st=4860`, `&st=5100`, `&st=5800`)
- https://voz.vn/t/up-rom-vsmart-joy-4.746617/ ; https://voz.vn/t/unlock-boot-loader-vsmart-joy4.1290221/
- https://forum.gsmhosting.com/vbb/f970/vsmart-joy-4-v441a-reset-frp-ok-3313927/
- https://gsmforum.ru/threads/vsmart-joy-4-juniper-4-testpointy-i-proshivka-damp.347161/ ; https://gsmforum.ru/resources/vsmart-joy-4-juniper-b-ekap-edl-i-damp.25006/
- https://www.pling.com/p/1390237/ ; https://sourceforge.net/projects/neferon-s-porthub/files/Vsmart/Joy/ ; https://t.me/s/WhyredOOS/442

Vsmart community / kernels / trees:
- https://github.com/vsmart-open-src ; https://github.com/bq ; https://github.com/thinhx2 ; https://github.com/Vsmart-Developer
- https://github.com/LineageOS/android_device_vsmart_casuarina ; https://github.com/LineageOS/android_kernel_vsmart_msm8953
- https://github.com/log1cs/android_kernel_vsmart_msm8953 ; https://github.com/log1cs/android_kernel_nokia_sm6125 ; https://github.com/log1cs/msm-4.14
- https://github.com/kuroyae/android_kernel_vsmart_msm8953 ; https://github.com/kuroyae/kernel_vsmart_vin8953 ; https://github.com/kuroyae/android_device_vsmart_casuarina ; https://github.com/kuroyae/vendor_vsmart_vin8953
- https://github.com/LumiPlayground/android_kernel_vsmart_vin6150 ; https://github.com/LumiPlayground/android_kernel_vsmart_vin8953 ; https://github.com/LumiPlayground/android_device_vsmart_msm8953-common ; https://github.com/LumiPlayground/android_device_vsmart_vin8953
- https://github.com/nhglong/twrp_device_vsmart_casuarina ; https://github.com/nhglong/twrp_device_vsmart_willowpro
- https://github.com/leeminh888/recovery-tree-V420A ; https://github.com/leeminh888/twrp_device_vsmart_casuarina
- https://github.com/long266/twrp_device_vsmart_casuarina ; …_willowpro ; …_sugarcane ; https://github.com/hyperion70/twrp_device_vsmart_casuarina
- https://github.com/thinhx2/android_kernel_vsmart_casuarina-open ; …_sdm660 ; msm-4.9 ; msm-4.4 ; vsmdtb ; android_device_vsmart_abies ; _jacaranda5g ; _poinciana
- https://github.com/romgsivn/Vsmart ; https://github.com/itzfelixv/casuarina-exploit
- https://xdaforums.com/tags/vsmart/ ; https://customdroid.info/device/vsmart-joy-3 ; https://thecustomrom.com/devices/vsmart
- https://t.me/s/vsmartupdate ; https://t.me/s/hlongupdates/174 ; https://t.me/vsmartvietnam
- https://tinhte.vn/thread/vsmart-live-huong-dan-unlock-boot-root-teamwin-rom.3040031/

Scratch data (this run):
- `agents_out/_r3_community/gh_vsmart_open_src_repos.json` — 74 repos, vsmart-open-src
- `agents_out/_r3_community/gh_bq_repos.json` — 177 repos, bq org
- `agents_out/_r3_community/thinhx2_repos.json` — 558 repos, user thinhx2
- `agents_out/_r3_community/gh_search_repos_vsmart.json` — 100 results, `gh search repos vsmart`
