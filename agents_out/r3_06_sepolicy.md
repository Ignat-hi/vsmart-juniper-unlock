# R3-06 — Stock SELinux policy analysis for juniper (Android 10) and crDroid 16 implications

Host-only analysis (no adb, no phone). Evidence: read-only loop mounts of the fixed stock images
`/root/stock/{system,vendor,product}.img` (WSL Debian), the Android 16 GSI
`aosp_arm64-exp-BP2A.250605.031.A3-13578795-82277143.zip` (`system.img`, mounted ro, build BP2A),
AOSP `android16-release` sources, LineageOS/crDroid GitHub repos, local
`device_tree_juniper/`, and sibling reports (`r3_01_a30s_stack.md`, `r3_26_crdroid16_build.md`).
All stock numbers below were re-verified against the current fixed images on 2026-12-21 after the
E:-disk incident; hashes are sha256 (first 16 hex). Compile tests: host `secilc` 3.12 with `-c 30`.

## 0. Bottom line

- Stock juniper is a normal Android-10 / API 29 Treble split policy: `plat_sepolicy_vers.txt` = `29.0`,
  vendor ships **both** text CIL (`vendor_sepolicy.cil`, 530,016 B; `plat_pub_versioned.cil`) and a
  precompiled binary (`precompiled_sepolicy`, 708,920 B, `SE Linux policy v30`). No system_ext/odm
  partition exists (super list `system vendor product csc`, `device_tree_juniper/BoardConfig.mk:74`).
- Android 16 (platform sepolicy **202504**, `SEPOLICY_VERSION=30`) still ships compat for 29.0:
  `/system/etc/selinux/mapping/29.0.cil` (112,994 B) + `29.0.compat.cil` (2,470 B).
- On Android 16 the stock precompiled vendor policy is **rejected** (plat sha256 mismatch:
  system `fddc0e4d…` vs vendor's claim `48bd317c…`), init falls back to **on-device secilc** over
  `plat_sepolicy.cil(A16) + mapping/29.0.cil + 29.0.compat.cil + … + plat_pub_versioned.cil +
  vendor_sepolicy.cil`. **Replay of that exact compile on the host succeeds: exit 0, 0 diagnostics,
  1,048,746 B `SE Linux policy v30`** (Test A).
- **Trap**: the stock Android-10 `product_sepolicy.cil` does **not** compile against the A16 plat
  (Test B: `Failed to resolve typeattributeset statement at product_sepolicy.cil:1`) — it names 19
  platform types removed since Android 10 (`ashmemd`, `iorapd`, `racoon`, `sshd`, …). A crDroid 16
  build must use **fresh A16 product/system_ext images**, never the stock A10 product partition.
- Recommended: **(A)** rebuild vendor from source with Lineage 23.2 `legacy-um` (ginkgo/sm6125-common
  model — policy then built natively at 202504, no compat needed), or **(B)** keep the stock vendor
  image as-is (works via the A16 on-device compile for 29.0) with
  `TARGET_USES_PREBUILT_VENDOR_SEPOLICY := true`, put new rules in
  `SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS` / product dirs, and never add `BOARD_VENDOR_SEPOLICY_DIRS`
  unless the vendor image is rebuilt.

## 1. Stock SELinux build facts (verified)

Vendor (`/vendor/etc/selinux/`, from vendor.img; WSL `/mnt/e/wsl/stock/tree/vendor/etc/selinux`):

| file | size (B) | lines | sha256(16) | notes |
|---|---:|---:|---|---|
| `plat_sepolicy_vers.txt` | 5 | 1 | b9d9cd04657e084f | content `29.0` → vendor sepolicy API level 29.0 |
| `precompiled_sepolicy` | 708,920 | 4859 (binary) | 38b16d5edec602de | `file`: **SE Linux policy v30 MLS 8 symbols 7 ocons**; magic `8c ff 7c f9` + "SE Linux" → plain kernel-policy binary (secilc output), not a magisk container |
| `precompiled_sepolicy.plat_sepolicy_and_mapping.sha256` | 65 | 1 | 47bf9cde256550d1 | content `48bd317c…ba3a` (= sha256(plat_sepolicy.cil ‖ mapping/29.0.cil) of the A10 system, verified) |
| `precompiled_sepolicy.product_sepolicy_and_mapping.sha256` | 65 | 1 | 214862b428363d61 | content `5ce8d5d0…8443` (= stock product hash, verified) |
| `vendor_sepolicy.cil` | 530,016 | 6,973 | afa56c688bf6bb80 | text CIL, full vendor policy (see §2) |
| `plat_pub_versioned.cil` | 764,329 | 10,477 | cfec8bd73c9e1c9b | platform public types + `*_29_0` versioned attributes |
| `vendor_file_contexts` | 56,837 | 712 | d7cd9bdb3dad1264 | |
| `vendor_property_contexts` | 18,009 | 343 | 31d3d8a06634fea6 | |
| `vendor_hwservice_contexts` | 9,536 | 95 | d8e5ed9c72769ce6 | |
| `vndservice_contexts` | 460 | 6 | 5fe2fd5cf2a5ba54 | |
| `vendor_seapp_contexts` | 2,021 | 18 | 625377dea964524c | |
| `vendor_mac_permissions.xml` | 10,057 | — | 8197afcddd1a2876 | |

- No `/vendor/etc/selinux/genfs_labels_version.txt` (absent → A16 init defaults to 202404, §3.3).
- Stock `/system/etc/selinux/`: `plat_sepolicy.cil` 1,376,592 B (37a8adf74eb0822e), `plat_sepolicy_and_mapping.sha256`
  = `48bd317c…` (same as vendor's claim), `mapping/{26.0,27.0,28.0,29.0}.cil` = 42,813 / 79,799 /
  94,297 / 152,115 B (fccf124c / 5d6ddf13 / 58c25919 / 268ce3a4), plus the plat_*contexts files.
  `_29_0` occurrences: stock `plat_sepolicy.cil` 0, stock `mapping/29.0.cil` 3057, product 0.
- Stock `/product/etc/selinux/`: `product_sepolicy.cil` 8,405 B / 37 lines (11dcbf962e425529),
  `mapping/29.0.cil` 338 B (389d35ca1354c202, only remaps `hal_systemhelper_hwservice` and
  `systemhelper_app`), `product_sepolicy_and_mapping.sha256` = `5ce8d5d0…` (matches vendor's product hash).
- Hash formula (verified both sides): `sha256( cat plat_sepolicy.cil mapping/<PLATFORM_SEPOLICY_VERSION>.cil )`
  → A16 GSI: `sha(plat ‖ mapping/202504.cil)` = `fddc0e4d…d45e` = its `plat_sepolicy_and_mapping.sha256`;
  stock: `sha(plat ‖ mapping/29.0.cil)` = `48bd317c…` = vendor's claim. Source:
  `system/sepolicy/Android.bp` `plat_sepolicy_and_mapping.sha256_gen` — `cmd: "cat $(in) | sha256sum | cut -d' ' -f1 > $(out)"`
  (`/root/r306/a16/root_Android.bp:515-521`); inputs `:plat_sepolicy.cil` + `:plat_mapping_file`.
- Versioned-attribute usage (the compat contract): vendor `vendor_sepolicy.cil` contains `_29_0`
  tokens on **3,046 lines / 5,091 occurrences** (e.g. line 154 `(typeattributeset dev_type (device_29_0
  ashmem_device_29_0 …))`), `plat_pub_versioned.cil` 14,444; A16 `plat_sepolicy.cil` has none,
  its `mapping/29.0.cil` 1,948; stock `mapping/29.0.cil` 3,057.
- No `system_ext` / `odm` partition: `BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST := system vendor product csc`
  (`device_tree_juniper/BoardConfig.mk:74`); sizes lines 75-78; `TARGET_COPY_OUT_VENDOR := vendor`,
  `TARGET_COPY_OUT_PRODUCT := product` (lines 89-90); `BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE := ext4` (86).

## 2. Vendor policy inventory (`vendor_sepolicy.cil`, 6,973 lines)

Statement census (re-run on fixed image; `/root/r306/vendor_inventory.txt`): allow 4,195, type 738,
roletype 738, typeattributeset 347, typeattribute 209, dontaudit 205, typetransition 193, genfscon
153, neverallow 135, allowx 60. `vendor_init` is mentioned 80×.

- **738 types**, of which **174 carry `domain`** (vendor-declared domains; 311 names total in the
  vendor `typeattributeset domain`). 93 `hal_*` attributes; 58 `hal_*_default` types; 79 `*_prop` types.
- **209 typeattributes**: 93 `hal_*`, plus 108 `base_typeattr_NNN_29_0` attributes (vendor CIL
  6758 ff. `(typeattribute base_typeattr_608_29_0)` …), plus vendor-specific ones
  (`vendor_hal_factory_qti*`, `wifidisplayhalservice*`, `spunvm_file_type`, `vendor_persist_type`).
- HAL domains (`hal_*_default` + qti variants): `hal_alarm_qti_default`, `hal_atrace_default`,
  `hal_audio_default`, `hal_audiocontrol_default`, `hal_authsecret_default/qti`, `hal_bluetooth_*`,
  `hal_bootctl_default`, `hal_broadcastradio_default`, `hal_camera_default`,
  `hal_capabilityconfigstore_qti_default`, `hal_cas_default`, `hal_configstore_default`,
  `hal_confirmationui_default`, `hal_contexthub_default`, `hal_display_color_default`,
  `hal_dpmQmiMgr`, `hal_drm_clearkey/default/widevine`, `hal_dumpstate_default`,
  `hal_esepowermanager_qti`, `hal_evs_default`, `hal_face_default`, **`hal_fingerprint_default`**,
  **`hal_fingerprint_fpc`**, `hal_gatekeeper_default/qti`, `hal_gnss_default/qti`,
  `hal_graphics_allocator_default`, `hal_graphics_composer_default`, `hal_health_default`,
  `hal_health_storage_default`, `hal_imsrtp`, `hal_input_classifier_default`, `hal_iop_default`,
  `hal_ir_default`, `hal_keymaster_default/qti`, `hal_light_default`, `hal_lowpan_default`,
  `hal_memtrack_default`, `hal_neuralnetworks_default`, `hal_nfc_default`, `hal_pasrmanager_qti`,
  `hal_perf_default`, `hal_power_default`, `hal_power_stats_default`, `hal_qdutils_disp_qti`,
  `hal_qseecom_default`, `hal_qspmhal_default`, `hal_qteeconnector_qti`, `hal_radio_config_default`,
  `hal_radio_default`, `hal_rcsservice`, `hal_seccam_qti`, `hal_secure_element_default`,
  **`hal_sensors_default`**, `hal_sensorscalibrate_qti_default`, `hal_soter_qti`, `hal_spu_qti`,
  `hal_srvctracker_default`, `hal_tetheroffload_default`, `hal_thermal_default`, `hal_trustedui_qti`,
  `hal_tui_comm_qti`, `hal_tv_cec_default`, `hal_tv_input_default`, `hal_usb_default/qti`,
  `hal_vTzService`, `hal_vehicle_default`, `hal_vibrator_default`, `hal_vr_default`,
  `hal_wifi_default`, `hal_wifi_hostapd_default`, `hal_wifi_offload_default`,
  `hal_wifi_supplicant_default`.
- **Non-HAL vendor domains (93)**: adbkeys, adpl, adsprpcd, atfwd, bqcam_app, cdsprpcd,
  check_keybox, check_keymaster, chre, cnd, diag, esepmdaemon, feature_enabler_client, fstman,
  hbtp, hostapd, hvdcp, ims, imshelper_app, init-qcom-crashdata-sh, init-qcom-sensors-sh,
  init-qti-fbe-sh, init-qti-ims-sh, ipacm, ipacm-diag, irsc_util, location, mdm_helper, mediacodec,
  mlid, msm_irqbalanced, mutualex, netmgrd, nqnfcinfo, perfdump_app, port-bridge, power_off_alarm,
  poweroffalarm_app, qdcm-ss, qdma_app, qdmastatsd, qfp-daemon, qlogd, qmipriod, qmuxd, qrtr, qti,
  qti_init_shell, qtidataservices_app, qwesas_app, qwesd, rfs_access, rild, rmt_storage, sec_nvm,
  seccam_app, seemp_health_daemon, sensingdaemon, sensors, shsusrd, spdaemon, ssg_app, ssgqmigd,
  ssgtzd, sysmonapp_app, tcpdump, thermal-engine, time_daemon, timeservice_app, tlocd,
  vendor_audioftm, vendor_cvp, vendor_hal_factory_qti_default, vendor_mmi, vendor_modprobe,
  vendor_pd_mapper, vendor_per_mgr, vendor_per_proxy, vendor_qcomsysd, vendor_scve, vendor_ssr_diag,
  vendor_ssr_setup, vendor_vppservice, vsmkmsg, vsmlog, vsmloggerd, wcnss_service,
  wfdhdcphalservice_qti, wfdvndservice, wifidisplayhalservice_qti, wifilearnersvc, wigighalsvc,
  wigignpt.
- Context files: `vendor_file_contexts` 712 lines — e.g. `:153` `…fingerprint@2\.1-service` →
  `hal_fingerprint_default_exec`, `:159` `…-fpc` → `hal_fingerprint_fpc_exec`, `:115` thermal@1.x
  → `hal_thermal_default_exec`, `:131` sensors@2.x → `hal_sensors_default_exec`, `:304` `/vendor/bin/sensors.qti`
  → `sensors_exec`, `:247` kgsl-3d0 → `sysfs_kgsl`, `:268` lcd-backlight → `sysfs_graphics`,
  `:294` `…ssusb/power_supply/usb` → `sysfs_usb_supply`, `:297` `/sys/class/thermal(/.*)?` →
  `sysfs_thermal`, `:334-372` `/mnt/vendor/persist/...` → `persist_*_file`, `:408/:411`
  `by-name/persist` → `persist_block_device`; `:11` sscrpcd → `sensors_exec`; `:60`
  init.qcom.sensors.sh → `init-qcom-sensors-sh_exec`.
- `vendor_property_contexts` 343 lines (e.g. `:48` `persist.vendor.sensors.` → `sensors_prop`,
  `:52` `persist.vendor.audio.` → `vendor_audio_prop`, `:76-78` `vendor/ro.vendor/persist.vendor.display.`
  → `vendor_display_prop`, `:96` `persist.vendor.radio` → `vendor_radio_prop`); file headers show
  origins `device/qcom/sepolicy/generic/vendor/common` and Vsmart
  `vendor/vinsmart/packages/apps/PrivacyApps/VIsolateEnv/sepolicy/vendor`.
- `vendor_hwservice_contexts` 95 lines, `vndservice_contexts` 6, `vendor_seapp_contexts` 18
  (bqcam_app, qtidataservices_app, imshelper_app, poweroffalarm_app, sysmonapp_app, ssg_app, …).

## 3. How the vendor policy is compiled; what Android 16 does with it

### 3.1 Android 10 (how the stock artifacts were made)
AOSP 10 build: `plat_sepolicy.cil` (platform) + `mapping/29.0.cil`; `vendor_sepolicy.cil` is the
merged output of the vendor policy dirs (CAF `device/qcom/sepolicy` + Vsmart dirs) compiled by
`build_sepolicy` with `plat_pub_versioned.cil` (public platform types exposed as versioned
attributes `<type>_29_0`) — hence 5,091 `_29_0` references in `vendor_sepolicy.cil`;
`precompiled_sepolicy` = secilc output at policy version 30; the two `.sha256` files record the
`plat_sepolicy.cil ‖ mapping/29.0.cil` and `product_sepolicy.cil ‖ product/mapping/29.0.cil` digests
so init can decide whether the precompiled binary still matches the partitions.

### 3.2 Android 16 build-side facts (source: `/root/r306/a16/*` from android16-release)
- `build/make/core/config.mk:871-873`: `PLATFORM_SEPOLICY_VERSION := $(BOARD_API_LEVEL)`,
  `BOARD_SEPOLICY_VERS := $(PLATFORM_SEPOLICY_VERSION)`, `.KATI_READONLY := …` → **no mixed-build
  override any more** (the `BOARD_SEPOLICY_VERS != PLATFORM_SEPOLICY_VERSION` path and
  `prebuilts/api/<ver>` of Android 12.1 do not apply in A16).
- `build/make/core/board_config.mk:1013-1019`: `BOARD_API_LEVEL := $(RELEASE_BOARD_API_LEVEL)`
  (bp2a → `RELEASE_BOARD_API_LEVEL = 202504`).
- `config.mk:876-887`: `PLATFORM_SEPOLICY_COMPAT_VERSIONS := 29.0 30.0 31.0 32.0 33.0 34.0` plus
  `202404 202504` when `< current`. So **29.0 compat is still supported** in A16.
- `system/sepolicy/Android.bp:47`: `-DSEPOLICY_VERSION=30` → POLICYVERS 30.
- mapping files generated from `private/compat/<ver>/` and installed to
  `/system/etc/selinux/mapping/` (`root_Android.bp:109-110`, `369` `plat_mapping_file`).
- GSI reality (`/root/r306/gsi/mnt/system/etc/selinux`): `plat_sepolicy.cil` 2,334,448 B (8f1fe5da…),
  `mapping/29.0.cil` 112,994 B (1ce42f28…), `mapping/29.0.compat.cil` 2,470 B (db46612f…),
  `mapping/{30.0..34.0,202404,202504}.cil(+.compat.cil)`, `plat_sepolicy_genfs_202504.cil` and
  `plat_sepolicy_genfs_202604.cil` (142 B each; **no 202404 variant**), sha `fddc0e4d…`.

### 3.3 init boot path on Android 16 with the stock vendor partition (`system/core/init/selinux.cpp`)
1. `IsSplitPolicyDevice()` → `/system/etc/selinux/plat_sepolicy.cil` present → `OpenSplitPolicy()` (l.227).
2. `FindPrecompiledSplitPolicy()` (l.131) compares per-partition hash pairs (l.149-153):
   `/system/etc/selinux/plat_sepolicy_and_mapping.sha256` (A16: `fddc0e4d…`) vs
   `/vendor/etc/selinux/precompiled_sepolicy.plat_sepolicy_and_mapping.sha256` (stock: `48bd317c…`)
   → differ → error → **precompiled binary is ignored**, "Compiling SELinux policy".
   (Same for the product pair: A16 product sha `…` vs vendor's stock `5ce8d5d0…` → also differs;
   the assertion "both exist or both don't" means a stock vendor + fresh product also fails here.)
3. On-device compile args (l.342-380), `SEPOLICY_VERSION` = 30:
   `/system/bin/secilc /system/etc/selinux/plat_sepolicy.cil -m -M true -G -N -c 30
   /system/etc/selinux/mapping/29.0.cil -o /dev/sepolicy.XXXXXX -f /sys/fs/selinux/null
   /system/etc/selinux/mapping/29.0.compat.cil [system_ext files] [product_sepolicy.cil +
   /product/etc/selinux/mapping/29.0.cil] /vendor/etc/selinux/plat_pub_versioned.cil
   /vendor/etc/selinux/vendor_sepolicy.cil [odm] [genfs]`
   with `vend_plat_vers` read from `/vendor/etc/selinux/plat_sepolicy_vers.txt` = 29.0 (l.264-275).
4. genfs: `get_genfs_labels_version()` (l.333) reads `/vendor/etc/selinux/genfs_labels_version.txt`;
   absent on stroke vendor → default **202404** → `/system/etc/selinux/plat_sepolicy_genfs_202404.cil`
   does not exist in the A16 GSI → log `Missing …; skipping`. Vendor genfs labels therefore come
   only from the 153 `genfscon` statements in `vendor_sepolicy.cil`.
5. Any secilc failure → `LOG(FATAL) << "Unable to open SELinux policy"` (l.418) → boot fails.

### 3.4 Empirical replay of the on-device compile (host, secilc 3.12)
- **Test A — stock vendor vs A16 plat+compat: PASS.**
  `secilc <GSI>/plat_sepolicy.cil -m -M true -G -N -c 30 <GSI>/mapping/29.0.cil -o outA.bin -f /dev/null
  <GSI>/mapping/29.0.compat.cil <stock>/plat_pub_versioned.cil <stock>/vendor_sepolicy.cil`
  → **exit 0, 0 lines of output (no warnings), outA.bin 1,048,746 B**, `file`:
  `SE Linux policy v30 MLS 8 symbols 7 ocons`. So Android-16 plat + mapping/29.0 keeps the stock
  Android-10 vendor CIL compiling cleanly (versioned attributes resolve via mapping/29.0.cil).
- **Test B — adding the stock A10 product policy: FAIL.**
  same command + `<stock product>/product_sepolicy.cil` + `<stock product>/mapping/29.0.cil`
  → `Failed to resolve typeattributeset statement at product_sepolicy.cil:1` / `Failed to resolve AST`
  / `Failed to compile cildb: -2`. Line 1 is `(typeattributeset domain (adbd apexd … ))`; it names
  19 platform types that Android 16 no longer has (`ashmemd`, `install_recovery`, `iorapd`,
  `perfprofd`, `racoon`, `sshd`, `sshd_init`, `tzdatacheck`, `vr_hwc`, `wpantund`, `art_apex_*`
  (3), `dexoptanalyzer`, `fsverity_init`, `notify_traceur`, `viewcompiler`, `vdefensed`, `bt_logger`)
  plus QCOM/Vsmart names. → **stock product partition is not bootable with A16; product/system_ext
  must come from the crDroid 16 build.**
- (Not tested: the exact crDroid 16 `plat_sepolicy.cil`; the GSI's plat is the closest available
  stand-in. Host secilc 3.12 vs the A16 in-tree secilc may differ in diagnostics, but the compile
  inputs/semantics match the A16 source above.)

### 3.5 Override knobs that exist (and what does not)
- `BOARD_SEPOLICY_VERS` mixed-build: AOSP 12.1 has it (`system/sepolicy/Android.mk:89-137`,
  `mixed_sepolicy_build`); A16 makes it KATI_READONLY (= PLATFORM_SEPOLICY_VERSION) → dead.
- `SELINUX_IGNORE_NEVERALLOWS`: AOSP `system/sepolicy/Android.mk` — appends `-N` to build-time
  secilc; `$(error … cannot be used in user builds)`; only matters for a source build of the policy,
  the on-device compile already passes `-N`.
- No `BUILD_WITH_TWRP` flag anywhere in `/root/twrp` (grep over *.mk/*.bp/*.cpp) → TWRP does not
  change sepolicy knobs; its permissive domains are in `bootable/recovery/sepolicy/twrp.te`
  (`recovery_only(permissive recovery; permissive init; permissive logd; permissive adbd;
  permissive fastbootd; permissive postinstall; permissive ueventd; …)`), i.e. TWRP's recovery
  policy is permissive by construction.
- `BOARD_SEPOLICY_DIRS` = legacy alias, merged into `BOARD_VENDOR_SEPOLICY_DIRS`
  (`system/sepolicy/Android.mk` ~l.155: "replaced by BOARD_VENDOR_SEPOLICY_DIRS").
- Lineage/crDroid `device/lineage/sepolicy` (built-in, see §4): auto-included
  `device/lineage/sepolicy/common/sepolicy.mk` by the Lineage/crDroid build
  (`build/core/config.mk:1304-1310` in crdroidandroid/android_build 16.0: `ifneq ($(LINEAGE_BUILD),)`…
  `$(eval include device/lineage/sepolicy/common/sepolicy.mk)`), and
  `device/lineage/sepolicy/qcom/sepolicy.mk` via `hardware/qcom-caf/common/os_pickup_sepolicy_vndr.mk`
  (which for UM_4_14_FAMILY — trinket is in it, `qcom_defs.mk:9`: `UM_4_14_FAMILY := msmnile
  $(MSMSTEPPE) $(TRINKET) atoll` — includes `device/qcom/sepolicy_vndr/legacy-um/SEPolicy.mk`).

## 4. Concrete recommendations for the juniper crDroid 16 device tree

Assumed build shape (as in sibling R3-26): crDroid 16 / Lineage 23.2, `TARGET_BOARD_PLATFORM := trinket`,
`device_tree_juniper/BoardConfig.mk` already sets `TARGET_COPY_OUT_VENDOR := vendor` (:89),
`TARGET_COPY_OUT_PRODUCT := product` (:90), `BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE := ext4` (:86),
no system_ext/odm (:74).

### Option A — build vendor from source (ginkgo / sm6125-common model, recommended)
- In `device/vsmart/juniper/BoardConfigCommon.mk` (or BoardConfig.mk), after the common tree move:
  ```
  include device/qcom/sepolicy_vndr/SEPolicy.mk      # pulls legacy-um for trinket: generic + qva, incl. qva/vendor/trinket
  include device/lineage/sepolicy/libperfmgr/sepolicy.mk
  BOARD_VENDOR_SEPOLICY_DIRS += device/vsmart/juniper/sepolicy/vendor
  SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS += device/vsmart/juniper/sepolicy/private
  ```
  (same 4 lines as `device/xiaomi/sm6125-common/BoardConfigCommon.mk:100-103`; a30s analogue:
  `agents_out/_r3_a30s/device_samsung_exynos7885-common/BoardConfigCommon.mk:121-126`).
  `device/lineage/sepolicy/common/sepolicy.mk` and `…/qcom/sepolicy.mk` are auto-included by the
  build; do **not** set `TARGET_USES_PREBUILT_VENDOR_SEPOLICY` (it is only defaulted to true when
  `BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE` is empty: common/sepolicy.mk :7-12).
- Do **not** ship the stock `/vendor/etc/selinux/*`: the A16 build generates fresh
  `vendor_sepolicy.cil`, `plat_pub_versioned.cil`, `plat_sepolicy_vers.txt` (202504),
  `precompiled_sepolicy` + matching sha256 files. Everything is compiled natively at 202504 — no
  mapping/29.0 compat is involved. This is the only path that also gives you the qcom/lineage
  vendor rules the stock vendor image lacks for A16 (e.g. lineage HALs).
- Optionally add `legacy-um`'s twrp-style permissive leftovers? No — not needed for crDroid.
- Note the `BOARD_SEPOLICY_M4DEFS` renames in `device/lineage/sepolicy/qcom/sepolicy.mk`
  (active when the legacy-um vendor common dir is NOT in `BOARD_VENDOR_SEPOLICY_DIRS`):
  `sysfs_kgsl=vendor_sysfs_kgsl`, `sysfs_graphics=vendor_sysfs_graphics`,
  `sysfs_usb_supply=vendor_sysfs_usb_supply`, `hal_perf_default=vendor_hal_perf_default`,
  `hal_gnss_qti=vendor_hal_gnss_qti`, `location_domain=vendor_location`,
  `persist_block_device=vendor_persist_block_device`, `qdisplay_service=vendor_qdisplay_service`, …
  With `device/qcom/sepolicy_vndr/legacy-um/SEPolicy.mk` included (legacy-um dirs in
  `BOARD_VENDOR_SEPOLICY_DIRS`), the else branch applies: only `location_domain=location`.
  If you copy stock vendor type names into device `.te` files, use the un-suffixed names
  (`sysfs_kgsl`, …) that appear in `vendor_file_contexts` (§2).

### Option B — keep the stock vendor partition unchanged (prebuilt vendor)
- Set `TARGET_USES_PREBUILT_VENDOR_SEPOLICY := true` in the device BoardConfig. Then
  `device/lineage/sepolicy/common/{dynamic,system}` and `qcom/{dynamic,system}` go to
  `SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS` instead of `BOARD_VENDOR_SEPOLICY_DIRS`
  (common/sepolicy.mk:16-24; qcom/sepolicy.mk:14-22). Put juniper-specific rules there too
  (or in `PRODUCT_PRIVATE_SEPOLICY_DIRS` if you prefer product).
- Keep in `/vendor/etc/selinux`: `vendor_sepolicy.cil`, `plat_pub_versioned.cil`,
  `plat_sepolicy_vers.txt` (29.0) — all three are required for the A16 on-device compile
  (selinux.cpp:312-327 fails hard if the first two are missing). `precompiled_sepolicy` + its two
  `.sha256` files may stay (they are simply ignored after the hash mismatch) or be deleted.
- **Do not keep the stock A10 product partition** (and don't keep a stock system_ext if one is
  added): Test B shows the compile fails → `Unable to open SELinux policy` FATAL. Product/system_ext
  must be built from crDroid 16 sources.
- If you want to avoid the on-device compile, the only correct way is to precompile offline against
  the *exact* crDroid 16 plat (`secilc` with the same args, §3.3 step 3, `-c 30`) and write
  `precompiled_sepolicy` + `.plat_sepolicy_and_mapping.sha256` = the value in
  `/system/etc/selinux/plat_sepolicy_and_mapping.sha256` of that build (and the product pair).
  Given Test A, the on-device compile is ~seconds and avoids this hash bookkeeping — prefer
  leaving it to init.
- Don't add `BOARD_VENDOR_SEPOLICY_DIRS` in this mode: those rules only exist if vendor is rebuilt
  (they would silently not apply with a stock vendor image).

### Recovery / TWRP
- `device_tree_juniper` has **no sepolicy entries at all** (grep sepolicy/selinux → 0 hits); the
  TWRP 12.1 build supplies `sepolicy.recovery` from `system/sepolicy/Android.mk:1071`, and TWRP's
  `bootable/recovery/sepolicy/twrp.te` marks `recovery, init, logd, adbd, fastbootd, postinstall,
  ueventd` permissive (`recovery_only(...)`) → TWRP is permissive for its own domains. No
  `androidboot.selinux=permissive` in the juniper cmdline (`BoardConfig.mk:106`); recovery mode
  inherits init's enforcing default (A12.1 selinux.cpp: StatusFromProperty).
- For the crDroid 16 (Lineage recovery) build: nothing juniper-specific needed; Lineage recovery
  uses the A16 `sepolicy.recovery` from the same build. If you want TWRP 12.1 still bootable
  alongside, leave `device_tree_juniper` untouched.
- `BOARD_SEPOLICY_VERS`/`SELINUX_IGNORE_NEVERALLOWS` do not exist as escape hatches in an A16 tree
  (§3.5) — don't plan around them.

### Likely needed rules (from stock vendor types + sm6125-common sepolicy)
- **Charging/health**: vendor already has `hal_health_default`, `hal_health_storage_default`,
  `hvdcp`, `power_off_alarm`, `poweroffalarm_app`; A16 platform has its own health HAL. Check
  `/sys/class/power_supply/*`, `/sys/class/leds/lcd-backlight` (`sysfs_graphics`, stock
  vendor_file_contexts:268).
- **Touch**: Lineage provides `hal_lineage_touch` in `device/lineage/sepolicy/common/dynamic/hal_lineage_touch.te`
  (goes to vendor or system_ext depending on the mode); the stock `input_device`/sysfs nodes are
  labelled in the stock vendor contexts; if the touch HAL is the stock one, the vendor domain rules
  stay.
- **Fingerprint**: stock types `hal_fingerprint_default` / `hal_fingerprint_fpc` with exec contexts
  `hal_fingerprint_default_exec` / `hal_fingerprint_fpc_exec` (vendor_file_contexts:153,159);
  sm6125-common adds `hal_fingerprint_default.te` (data dirs `fingerprint_data_file`, device
  `fingerprint_device`, `set_prop(… vendor_fingerprint_prop)`, `hal_fingerprint_service_xiaomi`
  hwservice, `public_adsprpcd_file` read…). For juniper use the stock FPC/Goodix variant names.
- **Sensors**: `hal_sensors_default`, `sensors_exec` (`/vendor/bin/sensors.qti`,
  vendor_file_contexts:304), `init-qcom-sensors-sh` (:60), `/mnt/vendor/persist/sensors`
  (:362), `/data/vendor/sensors` (:313), `sensors_prop` (property_contexts:48-49);
  sm6125-common `hal_sensors_default.te` (audio socket + vendor_sysfs_graphics access).
- **QCOM sysfs**: `sysfs_kgsl` (kgsl-3d0, :247-255), `sysfs_graphics` (lcd-backlight, :268),
  `sysfs_usb_supply` (:294), `sysfs_thermal` (:297), `sysfs_leds` (vibrator, :358),
  `sysfs_devfreq`/`sysfs_battery_supply` (M4DEFS renames in §4 Option A).
- **Persist**: `/mnt/vendor/persist/...` typed (`persist_rfs_file`, `persist_drm_file`,
  `persist_time_file`, `persist_data_file`, `persist_audio_file`, `persist_alarm_file`,
  `persist_elabel_file`, `persist_qti_fp_file`, `persist_secnvm_file`, `persist_sensors_file`,
  `persist_haptics_file`, `persist_display_file`, `persist_bluetooth_file`, `persist_hvdcp_file`,
  …) and `by-name/persist` → `persist_block_device` (:408/:411). With `TARGET_USES_PREBUILT_VENDOR_SEPOLICY`
  the `persist_block_device=vendor_persist_block_device` rename applies.
- **Other sm6125-common dirs** (vendor/): adsprpcd, cdsprpcd, gpuservice, hal_audio_default,
  hal_bluetooth_default, hal_camera_default, hal_light_default, hal_neuralnetworks_default,
  hal_nfc_default, hal_power_default (dt2w: `input_device` chr_file rw), hal_wifi_default,
  kernel, property, radio, rild, sensors, system_app, system_server, tee, thermal-engine,
  uevent, vendor_init, vendor_qti_init_shell, vendor_wcnss_service; private/property_contexts
  (exported props). These are the closest template for a trinket device.

## 5. What Lineage / crDroid do for old-vendor (A10-era) devices on Android 14–16 (sources)

- `device/lineage/sepolicy` (in crDroid: `crdroidandroid/android_device_crdroid_sepolicy`, branch 16.0)
  `common/sepolicy.mk` + `qcom/sepolicy.mk`: the `TARGET_USES_PREBUILT_VENDOR_SEPOLICY` switch quoted
  in §3.5/§4 (when vendor is prebuilt, Lineage's own `dynamic`/`system`/`vendor` dirs land on
  system_ext instead of vendor, so they don't require rebuilding vendor). The qcom file's
  `BOARD_SEPOLICY_M4DEFS` renames (`sysfs_kgsl=vendor_sysfs_kgsl`, `hal_perf_default=vendor_hal_perf_default`,
  …) are the "old vendor type-name collision" trick for non-legacy-um devices.
  https://github.com/crdroidandroid/android_device_crdroid_sepolicy (common/sepolicy.mk, qcom/sepolicy.mk)
- `device/qcom/sepolicy_vndr` `legacy-um` branch (`lineage-23.2-legacy-um`), `SEPolicy.mk`:
  pulls `device/qcom/sepolicy` generic+qva (SYSTEM_EXT public/private, product public/private) and
  adds `device/qcom/sepolicy_vndr/legacy-um/{generic,qva}/vendor/$(TARGET_BOARD_PLATFORM)`
  (+ `qva/vendor/trinket` for SM6125) into `BOARD_VENDOR_SEPOLICY_DIRS`; manifest linkfile
  `os_pickup_sepolicy_vndr.mk` → `device/qcom/sepolicy_vndr/SEPolicy.mk`
  (`hardware/qcom-caf/common/os_pickup_sepolicy_vndr.mk`: UM_4_14_FAMILY → legacy-um).
  https://github.com/LineageOS/android_device_qcom_sepolicy_vndr (branch lineage-23.2-legacy-um)
- Reference SM6125 device tree `LineageOS/android_device_xiaomi_sm6125-common` @lineage-23.2:
  BoardConfigCommon lines 100-103 (include list + `sepolicy/{private,vendor}` dirs) and its
  `sepolicy/vendor/*.te` set (fingerprint, sensors, power/dt2w, light, audio, camera, wifi, radio,
  rild, thermal, tee, vendor_init, …) + `sepolicy/private/property_contexts`.
  https://github.com/LineageOS/android_device_xiaomi_sm6125-common
- Android docs: "Build SELinux policy" (precompiled + sha256/fallback to on-device compile)
  https://source.android.com/docs/security/features/selinux/build ; "Policy compatibility"
  (versioned attributes, mapping files, genfs labels version)
  https://source.android.com/docs/security/features/selinux/compatibility
- LineageOS engineering "Working with SELinux on Android" (partition dirs system/vendor/public/
  private/dynamic; legacy QCOM fork ignoring neverallows)
  https://lineageos.org/engineering/HowTo-SELinux/
- AOSP 16 sources: `platform/system/sepolicy` branch `android16-release` (compat list, Android.bp
  sha rules), `platform/build` `core/config.mk`, `core/board_config.mk`, `core/init/selinux.cpp`
  (all mirrored in `/root/r306/a16/`).
- No separate "Android-14..16 legacy-vendor sepolicy" hack was found beyond the above: the
  compatibility guarantee is AOSP's mapping/versioned-attribute mechanism (still shipping 29.0 in
  A16) plus Lineage's prebuilt-vendor switch / legacy-um trees.

## 6. Verification log / residual risk

- Test A cmd/result: see §3.4 — exit 0, 0 output lines, 1,048,746 B v30 binary (outA.bin).
- Test B: 3-line log, `Failed to resolve typeattributeset statement at …/product_sepolicy.cil:1`.
- sha formula: verified for stock (48bd317c…) and GSI (fddc0e4d…).
- Stock data taken from ro mounts of `/root/stock/*.img` (via `/root/r3_media_stock_system`,
  `/mnt/e/wsl/stock/tree/vendor`, `/mnt/e/wsl/stock/tree/product`), all matching the earlier
  scratch copies in `agents_out/_r3_sepolicy/stock_selinux/`.
- Residual: not tested on-device (host-only); the exact crDroid 16 plat/product policy files were
  not available (GSI BT2A stand-in); host secilc 3.12 may format diagnostics differently from the
  A16 in-tree secilc. Re-verify Test A against the first real crDroid 16 `plat_sepolicy.cil` when
  the build exists (same command, `-c 30`).
- Scratch: GSI zip/img and test outputs lived only in WSL `/root/r306/gsi/`, `/root/r306/compile_test/`
  (deleted the big images after the test; small logs kept).
- Environment note: host E: filled (~07:30 UTC) while this task was running (WSL VHDX, `/mnt/e`
  100%); WSL restarted with a sparse VHDX; all facts above were then re-verified from the fixed
  images after remount. No phone access, no commits.
