# R3-109 — Device tree gaps: WLAN/WCNSS, kernel prebuilt wiring, VINTF

**Status: DONE.** Host-only (phone not touched), no commit/push.
Workspace root: `C:\Users\Ignat\Downloads\Experiment\vsmart`. Evidence dir: `agents_out/_r3_109/`.

## 0. TL;DR

| # | Task | Result |
|---|---|---|
| A | WLAN/WCNSS firmware & config audit | Stock `vendor.img` blob list fully accounted (3739 entries, 0 missing) — **no additions to `proprietary-files.txt`**. Fixed 3 device-tree wifi/Soong defects (missing device `Android.bp`, undefined duplicate WCNSS symlink, `firmware_wlan_mac.bin_symlink`). **P0 OPEN**: stock HIDL wifi blobs are still active → prebuilt modules `hostapd`, `wpa_supplicant`, `hostapd_cli`, `wpa_cli`, `libwpa_client` collide with AOSP16 source modules (`base_rules.mk:316` hard error) and duplicate init services; needs a new drop block D12 + vendor makefile regeneration. |
| B | Kernel prebuilt wiring | Verified against AOSP16 `board_config.mk`/`Makefile` + LOS 23.2 `kernel.mk` prebuilt branch — wiring correct. Rewrote `prebuilts/README.md`, added `prebuilts/PREBUILTS.md` + `prebuilts/stage_prebuilts.sh` (tested incl. sabotage), staged 3 artifacts locally (not committed). |
| C | VINTF manifest analysis | Stock vendor manifest `target-level="4"` + stock device matrix (`<vendor-ndk>29`) is **not** an A16-clean final state (A16 ships no FCM-4 matrix; `checkDeprecation` → "Cannot find framework matrix at FCM version 4"; VNDK 29 rejected per R3-91 F2–F5). LOS 23.2 sm6125-common ships `target-level="7"` device manifest via `DEVICE_MANIFEST_FILE`. Tree VINTF wiring left unchanged (needs manifest authoring + blob-list change + vendor regen); only the stale BoardConfig comment was corrected. |
| D | Verification | `verify_tree.py`: **111 checks, 111 PASS, 0 FAIL** (was 89 PASS). Output: `agents_out/r3_109_verify_output.txt`. |

---

## A. WLAN/WCNSS firmware & config audit

### A.1 Method / evidence

- Tool: `agents_out/_r3_109/audit_vendor.py`; full log: `agents_out/_r3_109/vendor_audit.txt`.
- Stock source: WSL Debian `/root/stock/vendor.img` (read-only mount), 620,224,512 B,
  sha256 `b4f113877d8bd5c2c0d5732f85514afea9e9758ed669872fc5b134be159314ca`,
  sha1 `dc0e5ddc08569cfc50d6c6a20f2af4bcb6e12f7a` (both re-verified this session).
- Compared every stock file/symlink against `device_tree_crdroid16/device/vsmart/juniper/proprietary-files.txt`
  (3329 active entries, sha256 `493eeea614d8351cf2633790ad07dfb29f6eb969796027588ae49c9e5ef5325d`,
  identical to `agents_out/_r3_96/proprietary-files.fixed.txt`).

### A.2 Results (`vendor_audit.txt`)

```
stock entries: 3499 files + 240 symlinks = 3739
list active entries: 3329 ; matched on disk: 3329 ; missing: 0
list symlink rules: 182 ; matched: 182 ; missing: 0
list external symlinks: 58 ; matched: 58 ; missing: 0
list drop candidates: 170 ; matched: 170 ; missing: 0
accounted total: 3329 = 3329 active + 182 symlinks + 58 ext-symlinks + 170 drops
sha1 mismatches (active entries): 0
unaccounted entries: 0
wifi/firmware-related entries: 236
```

- **No stock wifi/firmware file is absent from the list.** All 236 wifi/firmware-related
  stock entries are either ACTIVE or DROPPED (`#` blocks D01–D11). Nothing to add; active
  count stays 3329, so `agents_out/_r3_96/proprietary-files.fixed.txt` and `verify_tree.py`
  counts are unchanged.
- Correction to R3-107: `vendor/etc/wifi/WCNSS_qcom_cfg.ini` **is** active, line 3333, with
  `;SYMLINK=vendor/firmware/wlan/qca_cld/WCNSS_qcom_cfg.ini`; `grippower.info` line 3335
  likewise. The R3-96 extract-utils run already turned them into vendor modules
  `vendor_firmware_wlan_qca_cld_WCNSS_qcom_cfg_ini` / `..._grippower_info`
  (`vendor/vsmart/juniper/Android.bp` lines 74810-74815; `juniper-vendor.mk`
  lines 2976-2977).

### A.3 Device-tree wifi/Soong fixes (done)

1. **Created `device/vsmart/juniper/Android.bp`.** The generated
   `vendor/vsmart/juniper/Android.bp` starts with
   `soong_namespace { imports: ["device/vsmart/juniper", "vendor/vsmart/juniper"] }`;
   Soong `FindNamespaceImports` (`soong/android/namespace.go:303-317`) returns a hard error
   when an imported namespace does not exist, so the device tree must own a `soong_namespace`.
   The file declares `soong_namespace { imports: ["hardware/google/interfaces",
   "hardware/google/pixel"] }` (LOS sm6125-common mirror, minus `hardware/xiaomi`) and
   `install_symlink firmware_wlan_mac.bin_symlink` (vendor:
   `firmware/wlan/qca_cld/wlan_mac.bin` → `/mnt/vendor/persist/wlan_mac.bin`).
2. **`device-common.mk`**: removed `firmware_WCNSS_qcom_cfg.ini_symlink` from
   `PRODUCT_PACKAGES` — undefined in the device tree and the same installed_location is
   already provided by the vendor-generated module; kept `firmware_wlan_mac.bin_symlink`.
   Wifi `PRODUCT_PACKAGES` block (lines 110-116) unchanged:
   `android.hardware.wifi-service hostapd libwifi-hal-ctrl libwifi-hal-qcom wpa_supplicant wpa_supplicant.conf`.
3. Shared objects / configs verified active: WCNSS ini (3333), grippower (3335), wpa_supplicant
   configs (3337-3339), hostapd configs (3322-3324), icm/fstman (3334, 3336), permission XMLs
   (3216-3219), `qca_cld3_wlan.ko` (248).

### A.4 P0 OPEN — stock HIDL wifi blobs collide with A16 source modules

**Fact (blob list, active lines):**
`bin/hw/android.hardware.wifi@1.0-service` (3017) + rc (60), `bin/hw/hostapd` (3018),
`bin/hw/wpa_supplicant` (3040), `bin/hostapd_cli` (3073), `bin/wpa_cli` (3146),
`etc/init/hostapd.android.rc` (66), `bin/fstman` (3067) + rc (100) + `lib64/vendor.qti.hardware.fstman@1.0.so` (2924),
`bin/wifilearner` (3145) + rc (112), `lib64/vendor.qti.hardware.wifi.{hostapd@1.0,hostapd@1.1,supplicant@2.0,supplicant@2.1,supplicant@2.2,wifilearner@1.0}.so` (2969-2974),
`lib{,64}/libwifi-hal-ctrl.so` (2359, 2848), `lib{,64}/libwifi-hal-qcom.so` (2360, 2849),
`lib64/libwifi-hal.so` (2850), `lib{,64}/libwpa_client.so` (2362, 2852).

**Collision 1 — duplicate Kati module ids (hard build failure).**
The R3-96 vendor makefiles give these prebuilt modules the plain names
(`vendor/vsmart/juniper/Android.bp`): `hostapd` (70841), `wpa_supplicant` (71598),
`hostapd_cli` (69788), `wpa_cli` (73377), `libwpa_client` (18754), `libwifi-hal` (67880),
`libwifi-hal-ctrl` (18613), `libwifi-hal-qcom` (18648);
`juniper-vendor.mk` line 5-6 adds `PRODUCT_SOONG_NAMESPACES += vendor/vsmart/juniper`
(so the vendor namespace is exported to Kati), and selects all of them in
`PRODUCT_PACKAGES` (2669, 2698, 2699, 2721, 2793).
AOSP 16 root namespace (`external/wpa_supplicant_8`, no `soong_namespace`) builds source
modules with the same names and same classes: `wpa_supplicant` (Android.bp:1307),
`wpa_cli` (1268), `hostapd` (683), `hostapd_cli` (649),
`libwpa_client` (1433, `cc_library_shared`). `build/make/core/base_rules.mk:312-317`:
`module_id := MODULE.TARGET.<class>.<name>` and
`$(error $(LOCAL_PATH): $(module_id) already defined by $($(module_id)))`.
Both sides are exported to Make → **guaranteed build failure** for at least
`hostapd`, `wpa_supplicant`, `hostapd_cli`, `wpa_cli`, `libwpa_client`.
(`libwifi-hal-ctrl`/`libwifi-hal-qcom` are LOS `hardware/qcom/wlan` source modules; LOS
ships them without namespace export in sm6125-common — they must be dropped per R3-14
anyway and would collide when that namespace is exported.)

**Collision 2 — duplicate init service names.**
Stock `vendor/etc/init/hostapd.android.rc`: `service hostapd ... interface
android.hardware.wifi.hostapd@1.0/1.1`; stock `vendor/etc/init/hw/init.qcom.rc:628`:
`service wpa_supplicant ... interface android.hardware.wifi.supplicant@1.0/1.1`
(also `:847 service hostapd_fst`, `:642 vendor.wigig_supplicant`,
`:531 on property:init.svc.wpa_supplicant=stopped stop dhcpcd`).
AOSP16 AIDL rc (same service names): `interface aidl
android.hardware.wifi.hostapd.IHostapd/default` and `...supplicant.ISupplicant/default`.

**R3-14 §0.4/§2/§4.1 already ruled:** A16 must use the AIDL stack
(`android.hardware.wifi-service` + source `wpa_supplicant`/`hostapd` + LOS
`hardware/qcom/wlan` `libwifi-hal-*`), and **must NOT carry** stock
`android.hardware.wifi@1.0-service`+rc, `bin/hw/wpa_supplicant`, `bin/hw/hostapd`+rc,
`bin/wifilearner`+rc, `fstman` rc, HIDL wifi/hostapd/supplicant libs.

**Exact remediation (D12 drop block, then regenerate):**
move active entries to a new `# [D12] stock HIDL wifi stack (A16 AIDL wifi replaces it)` block:
lines 60, 66, 100, 112, 2359, 2360, 2362, 2848, 2849, 2850, 2852, 2924, 2969-2974, 3017,
3018, 3040, 3067, 3073, 3145, 3146. Then re-run the R3-96 extract-utils flow to regenerate
`vendor/vsmart/juniper/{Android.bp,juniper-vendor.mk}` and update
`agents_out/_r3_96/proprietary-files.fixed.txt` + `verify_tree.py` counts.
**Not done here** because regenerating the vendor makefiles needs the full extract-utils
run (clone + fresh vendor.img dump; R3-96's working tree was already cleaned from WSL) —
half-editing `proprietary-files.txt` without regeneration would leave the generated vendor
makefiles inconsistent with the list. This is the single biggest wifi blocker for the build.

---

## B. Kernel prebuilt wiring

### B.1 Wiring check vs AOSP 16 / LOS 23.2

Reference sources read: AOSP16 `build/make/core/board_config.mk`, `build/make/core/Makefile`,
LOS 23.2 `vendor/lineage/build/tasks/kernel.mk` (`agents_out/_r3_109/dl_build/`).

- `TARGET_KERNEL_SOURCE` is unset → LOS `kernel.mk` sees empty `$(wildcard $(KERNEL_SRC))` →
  prebuilt branch (`FULL_KERNEL_BUILD=false`, `NEEDS_KERNEL_COPY=true`); dtb/dtbo source rules
  exist only in the `FULL_KERNEL_BUILD` branch, so they do not apply.
- `TARGET_PREBUILT_KERNEL := $(DEVICE_PATH)/prebuilts/kernel/Image.gz` with
  `BOARD_KERNEL_IMAGE_NAME := Image.gz` (BoardConfig.mk:55-56) is the correct prebuilt entry.
- `BOARD_PREBUILT_DTBIMAGE_DIR := $(DEVICE_PATH)/prebuilts/kernel/dtb` +
  `BOARD_INCLUDE_DTB_IN_BOOTIMG := true` (71-72): both required by `board_config.mk`;
  Makefile concatenates the **sorted** `*.dtb` → files must stay `00.dtb`..`08.dtb`.
- `BOARD_PREBUILT_DTBOIMAGE := $(DEVICE_PATH)/prebuilts/kernel/dtbo.img` +
  `BOARD_INCLUDE_RECOVERY_DTBO := true` (73-74) → `mkbootimg --recovery_dtbo`.
  `BOARD_KERNEL_SEPARATED_DTBO := true` (75) is inert in the prebuilt branch (no error).
- `BOARD_RAMDISK_USE_LZ4 := false` (76), `BOARD_AVB_ENABLE := false` (146), header v2 (63),
  mkbootimg args (69) — consistent with the trimmed dtbo and the unlocked workflow.
- Wifi build vars (BoardConfig.mk:189-200): `BOARD_WLAN_DEVICE := qcwcn`,
  `BOARD_HOSTAPD_DRIVER := NL80211`, `BOARD_WPA_SUPPLICANT_PRIVATE_LIB := lib_driver_cmd_qcwcn`
  → enable the AOSP16 `hostapd` source module (soong_config `wpa_build_hostapd=true`) and
  the LOS `hardware/qcom/wlan` HAL path.

No wiring change was needed (BoardConfig lines 55-56, 63, 69, 71-76 already correct).

### B.2 Artifacts, provenance, hashes

Binaries are NOT committed; `prebuilts/kernel/.keep` stays in the tree. Staged locally by
`prebuilts/stage_prebuilts.sh`:

| staged path | size (B) | sha256 | source |
|---|---:|---|---|
| `prebuilts/kernel/Image.gz` | 11,035,191 | `94e9d8dfaed9b9f8d6729048a55bae77c44c25ced33db33d8e068e6ee21f69da` | `agents_out/_r3_103/Image.gz` (R3-103 combined v2) |
| `prebuilts/kernel/dtbo.img` | 117,968 | `79b1fa6a6b89c9d962a331894612312fedc73d71130e4489997fbac28a8b4498` | `device_tree_juniper/prebuilt/dtbo.img` = `refs/_dtbo_trimmed.img` = first 117,968 B of stock `refs/_dtbo.img` (25,165,824 B; AVB0 footer at 118,784) |
| `prebuilts/kernel/dtb/00..08.dtb` | 512,494 | `1fd9acf560d9fcee2ec79fdd9f7c747b92d473e8a9fe65afffe61cb3d3eeacc8` (concat, name order) | `device_tree_juniper/prebuilt/dtb/` = `refs/_dtb_split/` = `refs/_dtb.bin` = `agents_out/_keycheck/boot_dtb.bin` (stock boot dtb section) |

Per-DTB sha256/sizes are in `prebuilts/PREBUILTS.md` §3 (00 `b9157f69…`, 01 `073fb199…`,
02 `c870adec…`, 03 `75df380a…`, 04 `daac83fa…`, 05 `aef4a1c0…`, 06 `1cb26c9a…`,
07 `360c8521…`, 08 `c3c97b71…`). Explicitly NOT used: R3-79 `Image.gz`
`aaaa56b1…` (superseded), `device_tree_juniper/prebuilt/Image.gz` `d5c73d25…` (stock boot
kernel), R3-103 `r3_103_dtbs.sha256` 14 generic reference DTBs.

### B.3 Files added/fixed

- `prebuilts/README.md` — rewritten: real layout, the 3 artifacts and hashes, what NOT to use,
  gaps (BOARD_VNDK_VERSION open per R3-91; WCNSS config already active; wifi blocker = stock
  HIDL blob prune; camera; blobs not extracted).
- `prebuilts/PREBUILTS.md` — NEW: exact source path, size, sha256 for kernel/dtbo/all 9 dtbs,
  BoardConfig variable mapping, staging commands, stock vendor.img provenance hashes.
- `prebuilts/stage_prebuilts.sh` — NEW (executable): copies sources into `prebuilts/kernel/`,
  checks size + sha256 (+ concat dtb hash), `--check` verify-only, exit 1 on mismatch/missing.
  Tested: `--check` on empty dir → rc=1 with MISSING lines; real run → all OK rc=0; sabotage
  (append 1 byte to staged dtbo.img) → rc=1 MISMATCH; re-staged → OK.

---

## C. VINTF manifest analysis

### C.1 Tree state before R3-109

- No `DEVICE_MANIFEST_FILE`, `DEVICE_MATRIX_FILE` or `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE`
  in BoardConfig/device makefiles; the stock vendor image's own files are kept in the blob
  list (all ACTIVE): `vendor/etc/vintf/manifest.xml` (33,153 B, `target-level="4"`), line 23;
  `vendor/etc/vintf/compatibility_matrix.xml` (2,275 B, `<vendor-ndk>29</vendor-ndk>`), line 22;
  fragments lines 24-28 (atrace, cas, gnss@2.0, widevine drm, vendor.qti.gnss@3.0);
  ODM NFC `vendor/odm/etc/vintf/manifest_nfc.xml;MAKE_COPY_RULE_ONLY` line 3443.
  Old pre-fragment `vendor/manifest.xml` is dropped (D09, line 3637).
- BoardConfig.mk lines 148-157 comment claimed the level-4 stock manifest "is accepted
  (R3-80 §2)". R3-80 (`r3_80_camera_bringup.md` L49-53) had argued: libvintf
  `CompatibilityMatrix::combine()` adds level == deviceLevel as required and higher levels as
  optional, so at deviceLevel 4 all A16 matrices are optional → "No VINTF blocker".

### C.2 What AOSP 16 actually does (source evidence)

- `hardware/interfaces/compatibility_matrices/` in A16 ships
  `compatibility_matrix.{5,6,7,8,202404,202504,202604,empty}.xml` — **no level-4 matrix**
  (5 is an empty deprecated stub). Saved copies in `agents_out/_r3_80/`.
- `system/libvintf/VintfObject.cpp` (`agents_out/_r3_109/lv16_VintfObject.cpp`):
  - `getCombinedFrameworkMatrix()` calls `CompatibilityMatrix::combine(deviceLevel,
    kernelLevel, &fragments, error)`; higher-level matrices are added as optional.
  - `checkCompatibility()` uses that combined matrix + device compatibility matrix + runtime
    info → this is the path R3-80 looked at.
  - `checkDeprecation()` (lines ~978-1035) partitions fragments by
    `deviceManifest->level()` and returns NAME_NOT_FOUND if no fragment has that level:
    line ~1021 `"Cannot find framework matrix at FCM version 4. Looked in: ..."`.
- R3-91 (`r3_91_android16_vendor29.md`) F2/F3/F4/F5 (same source reading):
  - **F2**: stock device matrix `<vendor-ndk>29` vs A16 framework manifest
    `PROVIDED_VNDK_VERSIONS` = [30..34] →
    `"Vndk version 29 is not supported. Supported versions in framework manifest are: [ 30 31 32 33 34]"`,
    INCOMPATIBLE → one-shot boot dialog "There's an internal problem with your device"
    (`VintfObject.verifyBuildAtBoot` / `Build.isBuildConsistent()`).
  - **F3**: `Cannot find framework matrix at FCM version 4` (check_vintf / vintf shell).
  - **F4**: at deviceLevel 4 the combined matrix has no sepolicy ranges →
    `"Sepolicy version 29.0 doesn't satisify the requirements."`
  - **F5**: at any real A16 level the stock FCM-4-era HIDL manifest fails HAL checks
    (audio 5.0 < min 6.0; AIDL-only HALs missing …) — "do not ship stock vendor manifest verbatim".

Reconciliation: R3-80 is correct only for the narrow `combine()` optional-matrix path; it
ignores `checkDeprecation()` (F3), the vendor-ndk check (F2), sepolicy (F4) and the HAL-level
requirements once a real level is chosen (F5). R3-91's conclusion stands: **target-level 4
stock manifest is not an A16-acceptable final state**.

### C.3 What LOS 23.2 sm6125-common ships (convention)

Reference: `agents_out/_r3_78/clones/los_sm6125-common_23.2/`:
- `manifest.xml` line 1: `<manifest version="2.0" type="device" target-level="7">` (264 lines,
  R3-88 line 231 lists its HAL entries).
- `BoardConfigCommon.mk` lines 38-41:
  `DEVICE_MATRIX_FILE += hardware/qcom-caf/common/compatibility_matrix.xml`;
  `DEVICE_MANIFEST_FILE += hardware/qcom-caf/sm8150/media/conf_files/sm6150/c2_manifest.xml`;
  `DEVICE_MANIFEST_FILE += $(COMMON_PATH)/manifest.xml`;
  `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE += hardware/qcom-caf/common/vendor_framework_compatibility_matrix.xml hardware/xiaomi/vintf/xiaomi_framework_compatibility_matrix.xml`.
- `device/xiaomi/ginkgo/BoardConfig.mk` lines 34-36: `ODM_MANIFEST_WILLOW_FILES` /
  `ODM_MANIFEST_SKUS += willow` for the ODM-only NFC fragment.
- R3-88 P0-06 (line 363): draft a `DEVICE_MANIFEST_FILE` at `target-level="7"` from the stock
  juniper entries (HIDL fingerprint 2.1 + fpsensorhidlsvc 2.0, gnss 2.0 + vendor.qti.gnss 3.0,
  nfc 1.2 ODM SKU only, bluetooth 1.0, bluetooth_sar 1.0, btconfigstore 1.0, usb, drm,
  camera 2.4 if used, … + AIDL light/vibrator/wifi/usb entries). `target-level="7"` is what
  LOS uses; 202504 is the other A16 option (R3-91 F3).

### C.4 Recommendation (tree left functionally unchanged)

1. **Do not keep the stock vendor `/vendor/etc/vintf` files as the final state.** Before the
   first full build, add a device manifest (`DEVICE_MANIFEST_FILE`) at target-level 7 or
   202504, a device compatibility matrix (`DEVICE_MATRIX_FILE`, no `<vendor-ndk>29`),
   `DEVICE_FRAMEWORK_COMPATIBILITY_MATRIX_FILE`, and ODM manifest handling for the NFC SKU,
   following the sm6125-common pattern; drop the stock `vendor/etc/vintf/{manifest.xml,
   compatibility_matrix.xml,manifest/*}` from `proprietary-files.txt` (new D12/D13 block) so
   build-generated files do not collide with the stock copies at the same `/vendor/etc/vintf/`
   destinations (Kati duplicate PRODUCT_COPY_FILES rules: first wins silently; a copy rule vs a
   Soong module install of the same file gives an overriding-recipe warning, nondeterministic
   winner).
2. **Why not changed now:** authoring the manifest needs per-HAL version decisions that belong
   to R3-91 (VNDK/sepolicy) and to the camera/audio/gnss/nfc bring-up; and removing the stock
   vendor vintf blobs requires regenerating `vendor/vsmart/juniper/{Android.bp,juniper-vendor.mk}`
   (R3-96 extract-utils flow, not re-runnable here). Editing BoardConfig alone would make the
   build collide. So the wiring decision stays with the follow-up owner; this report records
   the evidence so it cannot be mistaken for "already handled".
3. **Done here:** corrected the stale comment in `BoardConfig.mk` lines 148-159 (it cited
   R3-80 §2 as "accepted"; now states the A16 facts and points at this report). No VINTF make
   variable was added or removed.
4. Note for the follow-up: `verify_tree.py` has no checks on VINTF settings today (only the
   ODM NFC blob entry and "no xiaomi/ginkgo/willow refs"); once the manifest is added, add
   checks for `DEVICE_MANIFEST_FILE`, target-level, and removal of the stock vintf entries.

---

## D. Verification

Command (Python 3.13, `-I` isolated, UTF-8):

```
"C:/Program Files/Python313/python.exe" -I -X utf8 device_tree_crdroid16/verify_tree.py > agents_out/r3_109_verify_output.txt
```

Result: exit code 0; `=== 111 checks, 111 PASS, 0 FAIL ===` (113 lines, 111 PASS lines).
Output file: `agents_out/r3_109_verify_output.txt`
sha256 `ab7498123f8104a843eb0551fcb4ad07add49d20642d94ba98ea1b5ec727ad3d`.
Before R3-109: 89 checks. Added 22 checks in `verify_tree.py` §7:

- **7a** (6): device `Android.bp` exists with `soong_namespace`; `install_symlink
  firmware_wlan_mac.bin_symlink` fields; device `Android.bp` does NOT redefine
  `firmware_WCNSS_qcom_cfg.ini_symlink`; `device-common.mk` has only
  `firmware_wlan_mac.bin_symlink`; vendor `Android.bp` defines the two WCNSS/grippower symlink
  modules; `juniper-vendor.mk` lists them; WCNSS blob active with `;SYMLINK=…`; A16 wifi
  package list intact.
- **7b** (8): BoardConfig prebuilt wiring (`BOARD_KERNEL_IMAGE_NAME`, `BOARD_INCLUDE_DTB_IN_BOOTIMG`,
  `BOARD_PREBUILT_DTBIMAGE_DIR`, `BOARD_PREBUILT_DTBOIMAGE`, `BOARD_INCLUDE_RECOVERY_DTBO`,
  `BOARD_RAMDISK_USE_LZ4`, `TARGET_KERNEL_SOURCE` unset); PREBUILTS.md + stage script exist.
- **7c** (8): source artifact hashes (R3-103 Image.gz, dtbo, 9-DTB concat) + staged-if-present
  hashes (reported "staged"/"not staged").

`verify_tree.py` itself sha256: `635d40f5c21e8b742d2f9aa46dcec8549e077d4dc34dba024cb9dbe79f82274b`.

---

## Edits (file, why, sha256)

Paths relative to `C:\Users\Ignat\Downloads\Experiment\vsmart\device_tree_crdroid16\`.

| file | action / why | sha256 |
|---|---|---|
| `device/vsmart/juniper/Android.bp` | **NEW**. Device soong_namespace (vendor Android.bp imports `device/vsmart/juniper`; missing namespace = Soong hard error) + `install_symlink firmware_wlan_mac.bin_symlink` (persist MAC symlink; WCNSS/grippower symlinks are generated by extract-utils from `;SYMLINK=`). | `d23f6fd0b20988e63703b61a714bed031631a9cca73974ed053757537153a1b3` |
| `device/vsmart/juniper/device-common.mk` | Removed undefined/duplicate `firmware_WCNSS_qcom_cfg.ini_symlink`; kept `firmware_wlan_mac.bin_symlink`; wifi comments now point at active `;SYMLINK=` entries; wifi `PRODUCT_PACKAGES` unchanged. | `f303a4078642fdeade3a612c73fb835204ad0114c67b6ed6c929548a98e33b52` |
| `device/vsmart/juniper/BoardConfig.mk` | Comment-only fix (lines 148-159): A16 VINTF facts (no FCM 4, checkDeprecation error, VNDK 29 rejected) replacing the stale R3-80 "accepted" claim. No variable changed. | `b56c08a08b223f2a9ab7a8006f8949b67326f4127c333069266100a3db3d602f` |
| `device/vsmart/juniper/prebuilts/README.md` | Rewritten: real prebuilt layout, hashes, what NOT to use, open gaps. | `f8759f1b54138058edf0d0454ea464a96b2c4851da96c1a29764d50c3ad1206c` |
| `device/vsmart/juniper/prebuilts/PREBUILTS.md` | **NEW**. Exact source paths, sizes, sha256 (kernel/dtbo/9 dtbs), BoardConfig mapping, staging instructions, vendor.img provenance. | `12f7f9108e3bd20824560d26645e5801c7e266ff92f8f5b041b8a2f30a925f71` |
| `device/vsmart/juniper/prebuilts/stage_prebuilts.sh` | **NEW** (executable). Stages `agents_out/_r3_103/Image.gz`, `device_tree_juniper/prebuilt/dtbo.img`, `dtb/0[0-8].dtb` into `prebuilts/kernel/` with size+sha256 checks; `--check` mode; tested incl. sabotage. | `0173fd242db2bf1e167be0ab7edb2ecb61b518e70ed051753f57785d2b0b05c8` |
| `device/vsmart/juniper/prebuilts/kernel/{Image.gz,dtbo.img,dtb/}` | Staged binaries by the script — local only, **not committed** (`.keep` stays). | see §B.2 |
| `verify_tree.py` | Added §7 (22 checks: namespace/symlinks, prebuilt wiring, artifact + staged hashes) → 111 checks. | `635d40f5c21e8b742d2f9aa46dcec8549e077d4dc34dba024cb9dbe79f82274b` |
| `device/vsmart/juniper/proprietary-files.txt` | **UNCHANGED** (audit found 0 missing; 3329 active). | `493eeea614d8351cf2633790ad07dfb29f6eb969796027588ae49c9e5ef5325d` |
| `agents_out/r3_109_verify_output.txt` | **NEW**. Final verifier output (111/111 PASS). | `ab7498123f8104a843eb0551fcb4ad07add49d20642d94ba98ea1b5ec727ad3d` |
| `agents_out/_r3_109/*` | Evidence: `audit_vendor.py`, `vendor_audit.txt`, saved AOSP16/LOS23.2 makefiles+bp+Soong+VintfObject sources, `dl_build/` (Lineage build fork). | — |

No commit/push was made (workspace is not a git repo; `device_tree_crdroid16` untouched in git terms).

---

## Remaining unknowns / follow-ups

1. **[P0] Stock HIDL wifi blobs → D12 drop block + regenerate vendor makefiles** (A.4).
   Until done: `hostapd`, `wpa_supplicant`, `hostapd_cli`, `wpa_cli`, `libwpa_client` duplicate
   module ids (hard error at `base_rules.mk:316`); duplicate init services `hostapd` /
   `wpa_supplicant`; R3-14 says AIDL stack only. Regeneration needs the R3-96 extract-utils
   flow (clone + vendor.img dump), then update `_r3_96/proprietary-files.fixed.txt` and
   `verify_tree.py` counts.
2. **[P0] VINTF target-level**: ship device manifest at target-level 7 (or 202504) +
   device compatibility matrix (no `<vendor-ndk>29`) + ODM NFC SKU handling; drop stock
   `vendor/etc/vintf/*` from blob list; update `verify_tree.py`. Blocked on R3-91
   (BOARD_VNDK_VERSION) and per-HAL status. Current tree is not build-ready for A16 VINTF.
3. **`hardware/qcom/wlan` namespace export**: `device-common.mk` requests
   `libwifi-hal-ctrl libwifi-hal-qcom`; LOS 23.2 `hardware/qcom/wlan/Android.bp` declares
   `soong_namespace {}` (modules visible to Make only if the path is in
   `PRODUCT_SOONG_NAMESPACES`, `namespace.go` docstring), yet neither LOS sm6125-common
   `common.mk` nor juniper lists it. Not verified how LOS resolves it (likely via a module
   dependency or an inherited makefile) — check at first build; if unresolved add
   `hardware/qcom/wlan` to `PRODUCT_SOONG_NAMESPACES`.
4. **`wpa_supplicant.conf`**: source module `wpa_supplicant.conf` (Lineage wpa_supplicant_8
   fork `wpa_supplicant_conf_gen`) vs stock blob `vendor/etc/wifi/wpa_supplicant.conf` (line
   3338, PRODUCT_COPY_FILES in juniper-vendor.mk) → duplicate destination; Makefile duplicate
   PRODUCT_COPY_FILES rules are silently dropped (first wins, `core/Makefile:141-167`), and a
   copy rule vs module install triggers an overriding-recipe warning. Decide winner at build.
5. **`qca_cld3_wlan.ko`** (blob list line 248, active): whether the R3-103 kernel builds the
   wlan driver (then the prebuilt .ko is a duplicate) or the stock module is required —
   R3-106 / kernel module work, not checked here.
6. **Camera / other HIDL drops** (R3-80, R3-91 F5): stock manifest declares dropped wigig and
   old HIDL versions — part of the VINTF rewrite above.
7. **57 rfs external symlinks + D11 commented selinux items** remain as-is (out of scope).
8. **R3-91 BOARD_VNDK_VERSION** (BoardConfig.mk:130 still commented out) — owned by R3-91.


