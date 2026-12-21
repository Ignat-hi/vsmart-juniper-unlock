# R3-26 — crDroid 16 (Android 16) manifest, build system, host prerequisites and a copy-pasteable build checklist for `juniper`

Scope: research only (web + `gh api` + read-only WSL probes). No phone/adb, no repo sync/build attempted,
no commit/push. Scratch artefacts from the killed 05:15 run in `agents_out/_r3_crdroidbuild/` were
validated and reused (below). Sibling report `agents_out/r3_01_a30s_stack.md` (HyperRamzey A30s stack
anatomy) is treated as the reference for the device-tree template and is only summarised in §4.

Evidence date: 2026-12-21. GitHub API answers are live as of this run.

---

## 0. Bottom line

| Question | Answer |
|---|---|
| Official manifest repo | **`crdroidandroid/android`** (GitHub). There is **no** `crdroidandroid/android_manifest` or `crdroidandroid/manifest` repo (both 404). |
| Android 16 branch | **`16.0`** — head `682ead12d95711438f71d34368127efae8bc8adf` (2026-11-17, *"Merge 'lineage-23.2' into 16.0"*). It tracks **LineageOS 23.2** and AOSP tag **`android-16.0.0_r4`** (Android 16 QPR2), release config **`bp4a`**. Older Android-16 branches: `16.0-qpr1` (lineage-23.1 / `android-16.0.0_r3`) and `16.0-qpr0` (lineage-23.0 / `android-16.0.0_r1`). `17.0` (Android 17) is the newest branch now in the repo. |
| `repo init` | `repo init -u https://github.com/crdroidandroid/android.git -b 16.0 --git-lfs --no-clone-bundle` |
| Device tree naming | **`lineage_<device>.mk` / `PRODUCT_NAME := lineage_<device>`** (e.g. `lineage_juniper`) — *not* `crdroid_juniper.mk`. `breakfast juniper` → `lunch lineage_juniper-bp4a-userdebug`; `brunch juniper` = breakfast + `mka bacon`. |
| Local manifest | `.repo/local_manifests/*.xml`. `roomservice.py` (run by `lunch`/`breakfast`) auto-writes **`.repo/local_manifests/roomservice.xml`** from GitHub search in the `crdroidandroid` org + the device tree's **`crdroid.dependencies`** (not `lineage.dependencies`). juniper is not in the crDroid org → a **manual XML** in `.repo/local_manifests/` is required first. |
| JDK | **OpenJDK 21, shipped in-tree** (`prebuilts/jdk/jdk21`, cloned by the manifest). No host JDK needed; `soong_ui` sets `JAVA_HOME`/`ANDROID_JAVA_HOME` to it and fatals if an old `EXPERIMENTAL_USE_OPENJDK17_TOOLCHAIN` is forced. JDK 25 is also in the manifest but only used behind `useJdk25`. |
| Host (per AOSP/LineageOS 2026 docs) | 64-bit Linux, **64 GB RAM**, **400 GB free disk** (250 checkout + 150 build), 50 GB ccache, ~“hours” first build. |
| Our WSL Debian (observed) | Debian forky/sid, 20 cores, **15 GiB RAM + 4 GiB swap** (WSL default = 50 % of host 32 GB; `.wslconfig` sets no memory), **885 GB free inside `/dev/sdd`** — but the VHDX lives on **E:`\wsl\Debian\ext4.vhdx` (76.76 GB) and host E: has only 14.2 GB free** (C: 48.9 GB free) → **the virtual disk cannot grow to hold the tree**. No JDK on PATH (JDK 11 only at `/opt/temurin11`, TWRP), python 3.14.11, git 2.53.0, repo launcher 2.75, ccache 4.14.3 (max 5 GiB, 0 used), `ulimit -n` 10240, `unshare -m` OK, ~13 apt packages still missing (list in §5). All packages resolvable on forky (`apt-get install -s` RC=0). |
| HyperRamzey forks worth using | Mostly the device/vendor/kernel repos (Exynos-only; template value) + 2 tiny build fixes (`android_prebuilts_build-tools` `crdroid-16`, `android_external_hafnium` `crdroid-16`) + `android_vendor_crdroid` `16.0` (aconfig bp4a fix). His `android_build` / `android_build_soong` / `android_system_core` 16.0 forks are **behind** upstream — use `crdroidandroid` upstream. `fuck-bpf` (`sixteen-qpr2`) is directly relevant to juniper's 4.14 kernel on A16 QPR2. |

The two immediate, load-bearing gaps before any sync: **(1) host E: disk space** (VHDX on a 14 GB-free
volume), **(2) RAM/swap** (16 GB WSL with default ninja parallelism will OOM; raise `.wslconfig` and cap `-j`).
Everything else is a normal apt + repo init + local manifest + `breakfast`/`m bacon`.

---

## 1. The manifest

### 1.1 Repo, branches, heads (gh api, 2026-12-21)

`repos/crdroidandroid/android` → default branch `17.0`, description "Build crDroid and some general information".
Branch list (`repos/crdroidandroid/android/branches`), 16.x/17.x part:

| Branch | Head SHA | Head date | `default.xml`: AOSP tag / LineageOS base |
|---|---|---|---|
| `16.0-qpr0` | `62a77740d363…` | 2025-12-08 | `refs/tags/android-16.0.0_r1` / `lineage-23.0` |
| `16.0-qpr1` | `44c38e6159e0…` | 2026-01-11 | `refs/tags/android-16.0.0_r3` / `lineage-23.1` |
| **`16.0`** | **`682ead12d95711438f71d34368127efae8bc8adf`** | **2026-11-17** | **`refs/tags/android-16.0.0_r4` / `lineage-23.2`** |
| `17.0` | `7ce5fb3db5b8…` | 2026-12-18 | (Android 17, newest) |

Use **`16.0`**. Its `default.xml` line 16: `<default revision="refs/heads/lineage-23.2" remote="github" sync-c="true" sync-j="4" />`;
line 14: AOSP remote revision `refs/tags/android-16.0.0_r4`.

### 1.2 What the 16.0 manifest contains (validated scratch copies)

`agents_out/_r3_crdroidbuild/` from the killed run matches upstream **byte-for-byte** (git blob sha == GitHub
`contents.sha`):

| Scratch file | Upstream path @`16.0` | Upstream blob sha | Projects |
|---|---|---|---|
| `default_16.0.xml` | `default.xml` | `d3491151cdd4b19f1bc91137802d2c5de82812a3` | **993** `<project>` |
| `crdroid_16.0.xml` | `snippets/crdroid.xml` | `324f330bcb6ec616e61134cb356c45f789189607` | **66** |
| `lineage_16.0.xml` | `snippets/lineage.xml` | `28c2100f3831f9c858c83fd2364b2c3e7fecd157` | **182** |

`default.xml` ends with `<include name="snippets/crdroid.xml" />` + `<include name="snippets/lineage.xml" />`
(lines 1030–1031). Remotes:

- `github` — `fetch=".."` (resolves via `urllib.parse.urljoin(manifest_url, "..")` to `https://github.com/`;
  verified with the repo source in `/root/twrp/.repo/repo/manifest_xml.py:229-247`: fetch URL = fetchUrl + "/" + projectName).
  So `<project name="LineageOS/…">` and `<project name="HyperRamzey/…">` both work with `remote="github"`.
- `aosp` — `https://android.googlesource.com`, revision `refs/tags/android-16.0.0_r4`.
- `crdroid` and `crdroid-gitlab` (defined in `snippets/crdroid.xml`, `fetch=https://github.com/` and
  `https://gitlab.com/`, revision `refs/heads/16.0`).

crDroid overrides worth knowing (in `snippets/crdroid.xml`):
`build/make`→`crdroidandroid/android_build`, `build/soong`→`crdroidandroid/android_build_soong`,
`bootable/recovery`→`crdroidandroid/android_bootable_recovery`, `vendor/lineage`→`crdroidandroid/android_vendor_crdroid`,
`device/lineage/sepolicy`→`crdroidandroid/android_device_crdroid_sepolicy`,
`system/sepolicy`→`crdroidandroid/android_system_sepolicy`,
`hardware/qcom-caf/sm8150/display`→`crdroidandroid/android_hardware_qcom_display` **rev `16.0-caf-sm8150`**
(the LineageOS entry is commented out in `lineage.xml:142`),
`packages/apps/FaceUnlock`→`crdroidandroid/android_packages_apps_FaceUnlock` on **`crdroid-gitlab`** (gitlab.com must be reachable),
plus crDroid apps (crDroidSettings, LineageParts, GameSpace, ThemeStore, OmniJaws/OmniStyle, MatLog…), `vendor/addons`,
`vendor/crDroidOTA`, `vendor/themes`, `vendor/certification`.

From `default.xml` (LineageOS base): `build/release` → `LineageOS/android_build_release` (line 34),
`prebuilts/build-tools` (830, AOSP), `prebuilts/clang/host/linux-x86` (836, AOSP, clone-depth 1),
`prebuilts/jdk/jdk21` + `jdk25` + `jdk8` (845–847, AOSP), `prebuilts/gcc/linux-x86/host/x86_64-linux-glibc2.17-4.8` (840),
`prebuilts/rust` (880), `prebuilts/go/linux-x86` (843), `kernel/prebuilts/*` (659–676), `trusty/*`.
From `lineage.xml`: `tools/extract-utils` (line 58 → `LineageOS/android_tools_extract-utils`),
`hardware/qcom-caf/sm8150/{audio,media}` rev `lineage-23.2-caf-sm8150` (141, 143),
`hardware/qcom-caf/common` (102), `device/qcom/sepolicy*` (91–97), `prebuilts/kernel-build-tools` (87).

### 1.3 `repo init` / `repo sync` (source: `crdroidandroid/android` README.mkdn @16.0 §1.1–1.2)

```bash
mkdir -p ~/bin && export PATH=~/bin:$PATH       # our WSL already has repo 2.75 at /usr/local/bin/repo
curl https://storage.googleapis.com/git-repo-downloads/repo > ~/bin/repo && chmod a+x ~/bin/repo
mkdir -p ~/crDroid && cd ~/crDroid
repo init -u https://github.com/crdroidandroid/android.git -b 16.0 --git-lfs --no-clone-bundle
repo sync                                      # manifest defaults: sync-c=true, sync-j=4
# recovery from interrupted syncs (README):
repo sync --force-sync --no-tags --no-clone-bundle -j8
# use -c to limit to the current branch where the README says it is appropriate:
repo sync -c -j8
```

README also asks for `git lfs install` (git-lfs 3.8.1 is installed in WSL) and a git identity.
`build/envsetup.sh` in crdroidandroid/android_build is plain AOSP envsetup plus `vendor/lineage/build/envsetup.sh`
(loaded automatically; it adds `brunch`, `breakfast`, `eat`, `croot`…).

### 1.4 Local manifest: `roomservice.xml` vs manual XML

Source: `crdroidandroid/android_vendor_crdroid/build/tools/roomservice.py` @16.0 (and
`android_build/envsetup.sh:570-632`).

Constants in `roomservice.py`:

```python
custom_local_manifest   = ".repo/local_manifests/roomservice.xml"
custom_default_revision = "16.0"
custom_dependencies     = "crdroid.dependencies"
org_manifest            = "crdroidandroid"
```

Flow when you run `lunch lineage_juniper-bp4a-userdebug` (or `breakfast juniper`):

1. `check_product lineage_juniper bp4a` — fails if `device/*/juniper` is not present yet.
2. `roomservice.py lineage_juniper` → device name = text after `_` (`juniper`) → GitHub search
   `q=juniper+user:crdroidandroid+in:name+fork:true` for a repo named `android_device_<oem>_juniper`,
   checks its branches with `git ls-remote` (prefers `16.0`, else `ROOMSERVICE_BRANCHES`). **No such repo
   exists for juniper** → prints "Repository for juniper not found … you may need to manually add it to
   your `.repo/local_manifests/roomservice.xml`" and lunch fails. → **manual local manifest is mandatory.**
3. Once the device dir exists (from our manual XML), `lunch` calls `roomservice.py lineage_juniper true`
   ("deps-only"): `get_from_manifest("juniper")` scans **every** `.repo/local_manifests/*.xml` for a project whose
   `path` starts with `device/` and ends with `/juniper`; then `fetch_dependencies(path)` reads
   **`<device path>/crdroid.dependencies`** (a JSON array, same shape as Lineage's `lineage.dependencies`:
   `[{"repository": "...", "target_path": "...", "branch": "(optional, default 16.0)", "remote": "(optional)"}]`),
   appends missing projects to `roomservice.xml` (with `remote="crdroid"` if the repository contains `/`, else
   `remote="crdroidandroid"`), recurses into nested deps, and runs
   `repo sync --force-sync --no-tags --current-branch --no-clone-bundle -j2 <paths>`.
4. `validate_repository()` (roomservice.py) — **hard rules for `crdroid.dependencies`**:
   repository name must contain `crdroidandroid`, `themuppets` or `lineageos`; if it contains `lineageos`
   it is only accepted when `"kernels"` is in the repo name **or** the target path contains `hardware`/`sepolicy`.
   Anything else → *"Aborting: one or more dependencies are not valid; not syncing repositories."* + `exit(1)`.
   → **HyperRamzey repos, local/unpublished repos, and LineageOS kernel/device/vendor repos must go into a
   manual XML, not `crdroid.dependencies`.**
5. `crdroidandroid` official rule (`rules-and-guidelines/README.md`): "Device trees and device-specific
   sources must be cloned via `crdroid.dependencies`. Any source alteration or cloning through
   `vendorsetup.sh` or other scripts is not allowed." That is for **official** maintainers; for juniper bring-up
   a manual `.repo/local_manifests/juniper.xml` is the supported path.

Manual manifest example `~/crdroid16/.repo/local_manifests/juniper.xml` (repos verified to exist with a
`lineage-23.2` branch; replace `<org>/…juniper` with our own repos once published):

```xml
<?xml version="1.0" encoding="UTF-8"?>
<manifest>
  <!-- our juniper device tree + vendor (HyperRamzey-style forks or our own repos) -->
  <project path="device/vsmart/juniper"
           name="<org>/android_device_vsmart_juniper" remote="github" revision="16.0" />
  <project path="vendor/vsmart/juniper"
           name="<org>/proprietary_vendor_vsmart_juniper" remote="github" revision="16.0" />
  <!-- kernel: LineageOS upstream (4.14 trinket) or our fork -->
  <project path="kernel/vsmart/juniper"
           name="LineageOS/android_kernel_xiaomi_sm6125" remote="github" revision="lineage-23.2" />
  <!-- LineageOS SM6125 common tree + vendor blobs (no crDroid 16.0 fork exists) -->
  <project path="device/xiaomi/sm6125-common"
           name="LineageOS/android_device_xiaomi_sm6125-common" remote="github" revision="lineage-23.2" />
  <project path="vendor/xiaomi/sm6125-common"
           name="TheMuppets/proprietary_vendor_xiaomi_sm6125-common" remote="github" revision="lineage-23.2" />
  <project path="hardware/xiaomi"
           name="LineageOS/android_hardware_xiaomi" remote="github" revision="lineage-23.2" />
</manifest>
```

Notes:
- `remote="github"` = `fetch=".."` = `https://github.com/`; `remote="crdroid"` also = `https://github.com/`
  (with default revision `refs/heads/16.0`). Both accept `org/repo` names.
- `repo sync` never deletes unmanaged directories, so a local git clone dropped straight into
  `device/vsmart/juniper` also works without a manifest entry (but then `get_from_manifest("juniper")` won't
  see it and `crdroid.dependencies` won't be processed).
- Existing crDroid 16 official trees name their deps file `crdroid.dependencies`
  (example `crdroidandroid/android_device_xiaomi_surya/AndroidProducts.mk|crdroid.dependencies` @16.0:
  kernel `crdroidandroid/android_kernel_xiaomi_surya` → `kernel/xiaomi/surya`, `crdroidandroid/android_hardware_xiaomi` →
  `hardware/xiaomi`, vendor on `remote: "crdroid-gitlab"` → `vendor/xiaomi/surya`).
  A tree copied from LineageOS with `lineage.dependencies` (e.g. ginkgo has one) must rename it to
  `crdroid.dependencies` for crDroid roomservice to see it.

---

## 2. What crDroid 16 expects from a device tree

### 2.1 Product naming: `lineage_juniper`, never `crdroid_juniper`

Evidence:
- `crdroidandroid/android_build/envsetup.sh` `check_product()` (vendor/lineage/build/envsetup.sh lines 18-33):
  `if (echo -n $1 | grep -q -e "^lineage_") ; then LINEAGE_BUILD=$(echo -n $1 | sed -e 's/^lineage_//g')`.
- `breakfast()` (same file) sources `vendor/lineage/vars/aosp_target_release` and calls
  `lunch lineage_$target-$aosp_target_release-$variant`; `brunch()` = `breakfast $*` then `mka bacon`.
- `vendor/lineage/vars/aosp_target_release` @16.0: `aosp_target_release=bp4a`.
- Official crDroid 16 device tree `crdroidandroid/android_device_xiaomi_surya` @16.0: `AndroidProducts.mk`
  `PRODUCT_MAKEFILES := $(LOCAL_DIR)/lineage_surya.mk`; `lineage_surya.mk` `PRODUCT_NAME := lineage_surya`,
  inherits `vendor/lineage/config/common_full_phone.mk`. HyperRamzey a30s tree is the same
  (`lineage_a30s.mk`, `PRODUCT_NAME := lineage_a30s`).
- Repo/branch naming rule (`crdroidandroid/rules-and-guidelines` README): release branches are named after
  the Android version, Android 16 → `16.0` (or `16.0-<device>` when a device-specific branch is needed).

### 2.2 File set and inheritance chain (crDroid 16)

```
device/vsmart/juniper/
  AndroidProducts.mk          PRODUCT_MAKEFILES := $(LOCAL_DIR)/lineage_juniper.mk   (+ variants, e.g. _testing/_gapps)
  lineage_juniper.mk          PRODUCT_NAME := lineage_juniper ; PRODUCT_DEVICE := juniper ;
                              PRODUCT_BRAND / PRODUCT_MANUFACTURER / PRODUCT_MODEL ; PRODUCT_GMS_CLIENTID_BASE
  BoardConfig.mk              DEVICE_PATH := device/vsmart/juniper ;
                              include vendor/vsmart/juniper/BoardConfigVendor.mk ;
                              include device/<oem>/<common>/BoardConfigCommon.mk
  device.mk                   inherit common tree + vendor/<oem>/<dev>/<dev>-vendor.mk ; PRODUCT_COPY_FILES / PRODUCT_PACKAGES
  Android.bp                  soong_namespace {}   (needed if the tree ships local Soong modules, e.g. prebuilt/Android.bp)
  extract-files.py / .sh      + setup-makefiles.py / .sh + proprietary-files.txt   (Lineage tools/extract-utils)
  crdroid.dependencies        JSON array (optional; read by crDroid roomservice)
  manifest.xml / overlay/ / rootdir/ / configs/ / sepolicy/ ... (hardware wiring — juniper's own)
  vendor.prop / system.prop   (TARGET_VENDOR_PROP / TARGET_SYSTEM_PROP)
```

`lineage_juniper.mk` order (copy the surya/Lineage 23.2 shape):

```make
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base_telephony.mk)
# non-ab devices: lineage trees also inherit $(SRC_TARGET_DIR)/product/non_ab_device.mk
# (A30s deliberately does NOT — it ships applypatch/vendor_flash_recovery.rc that overwrites recovery; see R3-01)
$(call inherit-product, vendor/lineage/config/common_full_phone.mk)
$(call inherit-product, device/vsmart/juniper/device.mk)
PRODUCT_NAME := lineage_juniper
PRODUCT_DEVICE := juniper
...
```

Inheritance chain of the ROM side (read from `crdroidandroid/android_vendor_crdroid` @16.0):

```
lineage_juniper.mk
 └─ vendor/lineage/config/common_full_phone.mk
     ├─ vendor/lineage/config/common_mobile_full.mk
     │   └─ vendor/lineage/config/common_mobile.mk
     │       └─ vendor/lineage/config/common.mk
     │           ├─ vendor/lineage/config/crdroid.mk        (if exists)
     │           ├─ vendor/addons/config.mk                 (if exists)
     │           ├─ vendor/lineage/audio/audio.mk
     │           ├─ vendor/lineage/config/version.mk
     │           ├─ vendor/lineage/config/lineage_sdk_common.mk
     │           └─ vendor/lineage/config/partner_gms.mk    (if exists)
     └─ vendor/lineage/config/telephony.mk
 └─ device/vsmart/juniper/device.mk
     ├─ $(call inherit-product, device/xiaomi/sm6125-common/common.mk)     # SM6125 common tree
     └─ $(call inherit-product, vendor/vsmart/juniper/juniper-vendor.mk)   # blobs
```

Key points:
- There is **no device-side `crdroid.mk`**. `vendor/lineage/config/crdroid.mk` is the crDroid feature file and is
  inherited automatically from `common.mk` (line 3: `$(call inherit-product-if-exists, vendor/lineage/config/crdroid.mk)`).
- `vendor/lineage/config/version.mk`: `PRODUCT_VERSION_MAJOR = 16`, `PRODUCT_VERSION_MINOR = 0`,
  **`CR_VERSION := 12.14`** → `LINEAGE_VERSION := crDroidAndroid-16.0-$(date +%Y%m%d)-$(LINEAGE_BUILD)-v12.14`
  and `ro.crdroid.build.version=12.14`, `ro.crdroid.version=16.0`.
- `build/tasks/bacon.mk` renames the OTA zip to `out/target/product/juniper/crDroidAndroid-16.0-<date>-juniper-v12.14.zip`,
  writes `.sha256sum`, and runs `vendor/lineage/build/tools/createjson.sh` → `out/target/product/juniper/juniper.json`
  (reads optional metadata from `vendor/crDroidOTA/juniper.json`).
- crDroid-specific product knobs consumed by `vendor/lineage/config/crdroid.mk` (set them in `lineage_juniper.mk`
  *before* the inherit, like the a30s `TARGET_SUPPORTS_BLUR := false`):
  `TARGET_SUPPORTS_BLUR` (default on), `TARGET_SUPPORTS_QUICK_TAP` (ColumbusService), `TARGET_DISABLE_MATLOG`,
  `TARGET_FACE_UNLOCK_SUPPORTED` (FaceUnlock app + `ro.face.sense_service`), `TARGET_BUILD_DEVICE_AS_WEBCAM`.
  From `common.mk`: `WITH_ADB_INSECURE` (must stay unset for `ro.adb.secure=1`),
  `PRODUCT_NOT_DEBUGGABLE_IN_USERDEBUG`, `TARGET_DISABLE_LINEAGE_SDK`, `TARGET_DISABLE_EPPE`
  (`enforce-product-packages-exist-internal`), `WITH_SU`, `PRODUCT_BRAND ?= crDroidAndroid`.

### 2.3 BoardConfig wiring; `BoardConfigLineage.mk` is auto-included

`crdroidandroid/android_build/core/config.mk:478` has `include vendor/lineage/config/BoardConfigLineage.mk`
(you do **not** include it from the device `BoardConfig.mk`; neither surya nor Lineage ginkgo does).
`vendor/lineage/config/BoardConfigLineage.mk` pulls in:
- `vendor/lineage/config/BoardConfigKernel.mk` (kernel build vars, toolchain defaults, `TARGET_KERNEL_SOURCE`
  defaulting to `kernel/$(TARGET_DEVICE_DIR with device→kernel)`, `TARGET_KERNEL_CONFIG`,
  `TARGET_KERNEL_CLANG_COMPILE`, `TARGET_KERNEL_CLANG_PATH`, `TARGET_KERNEL_ADDITIONAL_FLAGS`, `TARGET_KERNEL_NO_GCC`,
  `BOARD_KERNEL_IMAGE_NAME`, …, plus `KERNEL_MAKE_FLAGS` with `KBUILD_BUILD_USER/HOST="build-user"/"build-host"`),
- `hardware/qcom-caf/common/BoardConfigQcom.mk` **iff `BOARD_USES_QCOM_HARDWARE := true`** (needed for sm6125/trinket trees),
- `vendor/lineage/config/BoardConfigSoong.mk` (exports `KERNEL_*`/`TARGET_KERNEL_*` to Soong via the
  `lineageVarsPlugin` soong config namespace; bootanimation, charger density, libui gralloc bits).

LineageOS's `device/xiaomi/sm6125-common/BoardConfigCommon.mk` @lineage-23.2 sets the SM6125 baseline
(`TARGET_ARCH arm64 + arm`, `TARGET_2ND_ARCH arm`, `TARGET_BOARD_PLATFORM := trinket`,
`BOARD_USES_QCOM_HARDWARE := true`, `BOARD_BOOTIMG_HEADER_VERSION := 2`, `BOARD_KERNEL_BASE := 0x00000000`,
`BOARD_KERNEL_PAGESIZE := 4096`, `BOARD_INCLUDE_DTB_IN_BOOTIMG := true`, `BOARD_KERNEL_SEPARATED_DTBO := true`,
`TARGET_KERNEL_SOURCE := kernel/xiaomi/sm6125`, `TARGET_KERNEL_CONFIG := vendor/trinket-perf_defconfig vendor/xiaomi-trinket.config`,
`TARGET_KERNEL_NO_GCC := true`, `BOARD_USES_METADATA_PARTITION := true`, `BOARD_USES_QCOM_HARDWARE := true`,
`include device/qcom/sepolicy_vndr/SEPolicy.mk`, `include device/lineage/sepolicy/libperfmgr/sepolicy.mk`,
AVB testkey settings, `include vendor/xiaomi/sm6125-common/BoardConfigVendor.mk`, and
`hardware/qcom-caf/sm8150/media/conf_files/sm6150/c2_manifest.xml`). crDroid's manifest provides the
`hardware/qcom-caf/sm8150/{audio,display,media}` projects for exactly this platform family
(display from crDroid fork, branch `16.0-caf-sm8150`).

### 2.4 Common tree naming: `device/xiaomi/sm6125-common`, not `device/qcom/trinket-common`

- LineageOS 23.2 has `LineageOS/android_device_xiaomi_sm6125-common` (branches `lineage-17.1` … `lineage-23.2`, `lineage-24.0`),
  used by `LineageOS/android_device_xiaomi_ginkgo` @lineage-23.2 via
  `include device/xiaomi/sm6125-common/BoardConfigCommon.mk` and
  `$(call inherit-product, device/xiaomi/sm6125-common/common.mk)`.
  `COMMON_PATH := device/xiaomi/sm6125-common`.
  A Motorola variant `LineageOS/android_device_motorola_sm6125-common` exists only on `lineage-24.0`.
- crDroid org: `crdroidandroid/android_device_xiaomi_sm6125-common` exists but only with branch **`15.0`**;
  `crdroidandroid/android_device_xiaomi_ginkgo` has up to `15.0` (no 16.0). So the SM6125 common tree for
  crDroid 16 must be ported/forward-ported from LineageOS 23.2.
- There is no `device/qcom/trinket-common` in the Lineage/crDroid manifests. `lineage.dependencies` of
  `sm6125-common` @lineage-23.2: `android_hardware_xiaomi` → `hardware/xiaomi`,
  `android_kernel_xiaomi_sm6125` → `kernel/xiaomi/sm6125`. ginkgo's `lineage.dependencies`:
  `android_device_xiaomi_sm6125-common` → `device/xiaomi/sm6125-common`.

### 2.5 Release config `bp4a` (a config trap for device flags)

`vendor/lineage/release/`:
- `release_configs/bp4a.textproto`: `name: "bp4a"`, `inherits: "bp3a"`, `aconfig_value_sets: "aconfig_value_set-lineage-bp4a"`.
- `release_config_map.mk`: `$(call declare-release-config, bp4a, $(local_dir)build_config/bp4a.scl)`.
- `release/build_config/bp4a.textproto`: `RELEASE_ACONFIG_VALUE_SETS = "aconfig_value_set-lineage-bp4a"`.
- `release/aconfig/bp4a/…` and `release/flag_values/bp4a/…` hold crDroid's flag values.
- HyperRamzey commit `4f9848bbb7` (on his `android_vendor_crdroid` 16.0) documents the trap: `bp4a` is a
  released config with `RELEASE_ACONFIG_REQUIRE_ALL_READ_ONLY=true`, so any aconfig value placed in
  `vendor/lineage/release/aconfig/bp4a/<namespace>/…` must be `READ_ONLY` (a `READ_WRITE` value is rejected at
  cache creation); and flags not given a bp4a value are simply absent from `/system/etc/aconfig_flags.pb`.
  `vendor/lineage/vars/common` names this base `topic=BP4A`, `common_aosp_tag=android-16.0.0_r4` (Dec 2025, A16 QPR2),
  `os_branch=lineage-23.2`.

### 2.6 Kernel build wiring

- Inline kernel build: set `TARGET_KERNEL_SOURCE := kernel/<vendor>/<device>` + `TARGET_KERNEL_CONFIG` in
  `BoardConfigCommon.mk`/`BoardConfig.mk`; `vendor/lineage/build/tasks/kernel.mk` compiles it with the
  prebuilt clang (`prebuilts/clang/host/linux-x86/clang-<LLVM_AOSP_PREBUILTS_VERSION>`, i.e. the AOSP clang
  from the manifest, or `TARGET_KERNEL_CLANG_PATH` override). The a30s tree overrides
  `TARGET_KERNEL_CLANG_PATH ?= $(HOME)/toolchains` (Neutron Clang 24) and passes
  `TARGET_KERNEL_ADDITIONAL_FLAGS` (`HOSTCC=…`, `CLANG_TRIPLE`, `CROSS_COMPILE`, `STRIP=…`) — see R3-01 §2.2.
  `TARGET_KERNEL_NO_GCC := true` is the default for ≥5.10 kernels (BoardConfigKernel.mk); on 4.14 you set it
  explicitly like sm6125-common does.
- Prebuilt kernel: `TARGET_PREBUILT_KERNEL := …` (then `INLINE_KERNEL_BUILDING` is unset by `_lunch_meat`
  in crdroid envsetup) or `TARGET_NO_KERNEL := true`.
- Targets: `m bootimage` (kernel + boot.img, what the A30s guide uses), `m dtboimage`/`m dtbimage`,
  `m recoveryimage`, `m bacon` (full). Outputs under `out/target/product/juniper/` (`boot.img`, `dtbo.img`,
  `recovery.img`, `system.img`/`vendor.img`/`product.img`/`system_ext.img` or `super.img`, `kernel`, `System.map`).

### 2.7 `vendorsetup.sh`, `extract-files`, `Android.bp`

- `vendorsetup.sh`: AOSP `envsetup.sh:1096-1122` sources `device|vendor|product/**/vendorsetup.sh` up to depth 4
  unless an `allowed-vendorsetup_sh-files` marker restricts them. Optional; crDroid rules forbid using it to
  clone sources. You do not need one for juniper.
- `extract-files`: LineageOS 23.2 trees ship `extract-files.py` + `setup-makefiles.py` + `proprietary-files.txt`
  (ginkgo and sm6125-common both do) and call `tools/extract-utils/extract_utils.sh` from the tree root
  (`tools/extract-utils` is pulled by `snippets/lineage.xml:58`). The A30s tree uses `extract-files.sh` /
  `setup-makefiles.sh` wrappers around the common tree's scripts (R3-01 §4).
- `Android.bp` with `soong_namespace {}` is required if the device tree defines local Soong modules and
  lists `PRODUCT_SOONG_NAMESPACES += $(LOCAL_PATH)` (A30s does this for `prebuilt/Android.bp`).

### 2.8 Commands and outputs

```bash
cd ~/crdroid16
source build/envsetup.sh
breakfast juniper            # -> lunch lineage_juniper-bp4a-userdebug   (never pipe breakfast: subshell loses TARGET_RELEASE)
m bacon -j8                  # or: mka bacon -j8   /   brunch juniper
m bootimage -j8              # kernel + boot.img only
```
Explicit equivalent: `lunch lineage_juniper-bp4a-userdebug` then `mka bacon -j8`.
Zip name: `out/target/product/juniper/crDroidAndroid-16.0-YYYYMMDD-juniper-v12.14.zip` (+ `.sha256sum`, `juniper.json`).
`brunch juniper` = `breakfast juniper && mka bacon`.

---

## 3. Android 16 host build requirements

### 3.1 OS / architecture

- AOSP (`source.android.com/docs/setup/start/requirements`, updated 2026-12-16): 64-bit Linux, glibc ≥ 2.17;
  AOSP/LineageOS package lists are written for Ubuntu 18.04+/22.04; Debian forky/sid (glibc 2.43) is fine.
- WSL2 kernel 6.18.58.1 supports everything (`unshare -m` tested OK; no AppArmor unprivileged-userns restriction,
  which is the Ubuntu 23.10+ issue documented on android-building — not applicable here).

### 3.2 Packages (validated on our Debian forky with `apt-get install -s` → RC=0)

Union of `crdroidandroid/android` README.mkdn @16.0, LineageOS wiki build page (`/devices/bacon/build/`, current
2026 package list) and AOSP requirements page:

```bash
apt-get update
apt-get install -y \
  bc bison build-essential ccache curl erofs-utils flex g++-multilib gcc-multilib git git-lfs gnupg \
  gperf imagemagick kmod protobuf-compiler python3-protobuf lib32readline-dev lib32z1-dev libdw-dev \
  libelf-dev libgnutls28-dev lz4 libsdl1.2-dev libssl-dev libxml2-utils lzop pngcrush rsync schedtool \
  squashfs-tools xsltproc xxd zip zlib1g-dev lib32ncurses-dev libncurses-dev unzip fontconfig \
  libgl1-mesa-dev libx11-dev x11proto-core-dev libc6-dev-i386 libwxgtk3.2-dev
```

Debian forky notes (checked with `apt-cache policy`):
- `libxml2` has **no candidate** on forky — the library package is `libxml2-16` (already installed, 2.15.4).
  Drop `libxml2` from the Lineage list (Lineage wiki itself says: Ubuntu 26.04+ → use `libxml2-16`).
- `openjdk-17-jdk` does not exist on forky; `openjdk-21-jdk` (21.0.13) does — not needed for the build (§3.3).
- `libncurses5` / `libtinfo5` do not exist on forky. Android 16 does **not** need them (AOSP removed the
  curses dependency; google-building thread confirms A14 QPR2+ and main build without libncurses5). Only an
  *old* prebuilt clang would want `libncurses.so.5`/`libtinfo.so.5`; if that ever happens, unpack the
  Ubuntu 23.04 / Debian bookworm `libtinfo5`/`libncurses5` .deb (not needed for android-16.0.0_r4, clang r563880c).
- `lib32readline-dev` (8.3-5), `lib32z1-dev`, `lib32ncurses-dev`, `libsdl1.2-dev`, `libwxgtk3.2-dev`,
  `erofs-utils` (1.9.4), `protobuf-compiler`/`python3-protobuf` (3.21.12), `libdw-dev`, `libgnutls28-dev`, `xxd`,
  `imagemagick` (7.1.2) all exist on forky.
- Already installed in WSL (no-op): gcc-multilib, g++-multilib, lib32z1-dev, lib32ncurses-dev, libncurses-dev,
  libssl-dev, libxml2-utils, libxml2-16, zlib1g-dev, libc6-dev-i386, libelf-dev, bc, bison, ccache, flex, gperf,
  git-lfs 3.8.1, gnupg 2.4.9, kmod, lz4, lzop, pngcrush, rsync, schedtool, squashfs-tools, xsltproc, unzip, zip,
  fontconfig, python-is-python3, cpio, m4, perl, patch, diffutils.
  Missing at probe time: **erofs-utils, protobuf-compiler, python3-protobuf, libdw-dev, libgnutls28-dev, xxd,
  imagemagick, lib32readline-dev, libsdl1.2-dev, libgl1-mesa-dev, libx11-dev, x11proto-core-dev, libwxgtk3.2-dev**
  (+ gnupg was reported missing by `command -v` because the `gpg`/`gnupg` binaries are not named `gnupg`, but
  the `gnupg` package *is* installed).
- `erofs-utils` matters if any image is EROFS: the A30s tree builds system/vendor as EROFS and relies on host
  `mkfs.erofs`.

### 3.3 JDK: OpenJDK **21**, in-tree prebuilt (not 17)

- Manifest `default_16.0.xml:845-847`: `prebuilts/jdk/jdk21`, `prebuilts/jdk/jdk25`, `prebuilts/jdk/jdk8`
  (AOSP, `clone-depth="1"`).
- `crdroidandroid/android_build_soong/ui/build/config.go:565-601` (`ConfigJavaEnvironment`):
  `java21Home := prebuilts/jdk/jdk21/linux-x86`, `java25Home := prebuilts/jdk/jdk25/linux-x86`;
  default = `jdk21` unless `useJdk25` (= `BUILD_WITH_JDK25`-style flag); it sets `JAVA_HOME`, `ANDROID_JAVA_HOME`,
  `ANDROID_JAVA8_HOME` and prepends the JDK bin to `PATH`. Explicit fatal if
  `EXPERIMENTAL_USE_OPENJDK11_TOOLCHAIN`/`…17…`/`…21…` is set to something other than `true`:
  *"An OpenJDK 21 toolchain is now the global default."*
- `java/config/config.go`: `JlinkVersion` returns `21` (or `25` if `BuildWithJdk25()`).
- LineageOS wiki: "LineageOS 18.1+: JDK included in source download"; thecustomrom 2026 guide: "You do not need to
  install a JDK."
- → **Do not install or point `JAVA_HOME`/`OVERRIDE_ANDROID_JAVA_HOME` at a host JDK.** If a host `java` is ever
  needed for standalone tools, `openjdk-21-jdk` is the forky package (21.0.13).
- `OVERRIDE_ANDROID_JAVA_HOME` is honoured by soong_ui if a custom JDK is deliberately wanted.

### 3.4 Python / repo / git

- Host `python3` is used by `repo` and several build scripts; the manifest does not contain `prebuilts/python`.
  WSL has **Python 3.14.11**, repo launcher **2.75**, git **2.53.0**, git-lfs **3.8.1**, `python-is-python3` installed.
  AOSP/LineageOS test on Ubuntu 22.04's Python 3.10; 3.14 is untested territory (3.12 removed `distutils`,
  3.13 removed more stdlib modules). Risk is low for android-16.0.0_r4 (A14 QPR2+ already fixed for 3.12) but if a
  build script dies on a removed module, the workaround is a 3.13 venv / `python3.13` or patching the script.
- Git identity: `/root/.gitconfig` already has `[user] name = builder, email = builder@localhost` and
  `[safe] directory = *`. Optional: `git config --global trailer.changeid.key "Change-Id"` (Lineage wiki).
- `git lfs install` once.

### 3.5 RAM / swap / CPU

- AOSP requirements page (2026-12-16): **minimum 64 GB RAM**; Google's 72-core/64 GB machine ≈ 40 min full build,
  a 6-core/64 GB machine ≈ 6 h. LineageOS wiki (lineage-21+): 64 GB RAM, 400 GB storage; "less works but
  builds get much slower; enabling ZRAM helps"; "if you run out of memory, lower `-j`".
- Our WSL: 20 cores, **15 GiB RAM + 4 GiB swap** (`free -h`), host 32 GB; `/mnt/c/Users/Ignat/.wslconfig` has
  only `[experimental] bestEffortDnsParsing=true` → WSL2 default 50 % memory = 16 GB.
- Recommendation: set in `C:\Users\Ignat\.wslconfig`:
  ```ini
  [wsl2]
  memory=24GB
  processors=16
  swap=16GB
  ```
  then `wsl --shutdown` (this restarts WSL only; do **not** reboot the host) and re-enter. Even with 24 GB,
  cap the build: `m bacon -j8` (soong/ninja will otherwise use all 20 threads and kill javac/linker/soong on
  ~16–24 GB). zram/extra swap is the fallback.

### 3.6 Disk and ccache

- AOSP: **400 GB free** (250 GB checkout + 150 GB build); LineageOS wiki: 300–400 GB for lineage-21+;
  ccache 25–100 GB (50 GB recommended; `ccache -o compression=true` → ~20 GB for one device).
- Inside WSL: `/dev/sdd 1007G, 72G used, 885G avail (8 %)` — looks fine, **but** the distro is WSL2 on
  `E:\wsl\Debian\ext4.vhdx` (76.76 GB dynamic VHDX) and the **host E: volume has only 14.2 GB free**
  (`Get-Volume`: E: 447 GB, 14.2 GB remaining; C: 953.8 GB, 48.9 GB remaining; `E:\wsl` holds only Debian
  76.76 GB + rootfs 0.62 GB + ccache 0.02 GB). The VHDX cannot grow by 300–400 GB on E:.
  → **Must be fixed before `repo sync`**: free E: (need ~350–400 GB), or move the distro
  (`wsl --manage Debian --move <newdir>` / export-import) to a volume with space, or attach a separate large
  VHDX. Check the host volume's free space, not `df` inside WSL, whenever WSL's vdisk lives on it.
- ccache in WSL: 4.14.3 installed, `/root/ccache` exists, `ccache -s` = 0.0 / **5.0 GiB** max.
  Set `export USE_CCACHE=1; export CCACHE_EXEC=/usr/bin/ccache; ccache -M 50G; ccache -o compression=true`
  (and, if `/root/ccache` should be used instead of the default `~/.cache/ccache`, `export CCACHE_DIR=/root/ccache`).
  `vendor/lineage/config/BoardConfigKernel.mk` passes `CCACHE_EXEC` to the kernel build when `USE_CCACHE` is set.

### 3.7 repo sync, soong, ninja, make targets

- `repo sync` (manifest defaults `-c -j4`), `repo sync -c -j8`, or `repo sync --force-sync --no-tags --no-clone-bundle -j8`
  (README). First sync is tens of GB / hours.
- Build entry points: `source build/envsetup.sh` → `breakfast <device>` (or `lunch <product>-<release>-<variant>`) →
  `m` / `mka` (soong_ui / kati + ninja under the hood). Common single-target modules: `bootimage`, `dtboimage`,
  `recoveryimage`, `systemimage`, `vendorimage`, `bacon`. `showcommands` to see commands.
- `mka` = `make -j<nproc>` using soong (`build/soong/soong_ui.bash --make-mode`); `-j` overrides parallelism.

### 3.8 Realistic build time (estimates, not measured)

- AOSP's own numbers: ~40 min on 72 cores / 64 GB; ~6 h on 6 cores / 64 GB.
- On this host (20 cores, 16–24 GB WSL RAM, ext4 VHDX on host SSD): first `m bacon` likely **3–6 h** if it does
  not OOM; with `-j8` on 16 GB maybe **6–10 h**. With warm ccache (~50 GB) incremental builds are ~5–20 min for a
  device-tree change and ~30–60 min after a `repo sync` that touches frameworks. The TWRP 12.1 build in the same
  WSL took minutes only because it was a minimal recovery tree (47 GB in `/root/twrp`), not comparable.
  Marked as estimate: no crDroid 16 build has been run.

### 3.9 Common Android 16 build errors and fixes on Debian/WSL

| Symptom | Cause | Fix |
|---|---|---|
| `E: Package 'libxml2' has no installation candidate` | forky renamed the runtime package to `libxml2-16` | drop `libxml2` from the apt list; `libxml2-16` + `libxml2-utils` already installed |
| `error while loading shared libraries: libncurses.so.5` / `libtinfo.so.5` | legacy prebuilt binary wanting ncurses 5 | not expected on android-16.0.0_r4 (clang r563880c); if hit, unpack the bookworm/Ubuntu-23.04 `libtinfo5`/`libncurses5` debs |
| `The environment variable EXPERIMENTAL_USE_OPENJDK17_TOOLCHAIN is no longer supported. An OpenJDK 21 toolchain is now the global default.` | stale env var / wrong JAVA_HOME | unset `JAVA_HOME`, `EXPERIMENTAL_USE_OPENJDK*`, `OVERRIDE_ANDROID_JAVA_HOME`; let soong use `prebuilts/jdk/jdk21` |
| javac/soong/ninja killed, "Out of memory" / `Signal 9` | 16 GB WSL × 20 threads | `m bacon -j8` (or lower), raise `.wslconfig memory=24GB swap=16GB`, ZRAM/swap |
| `mkfs.erofs: command not found` | `erofs-utils` not installed | `apt-get install erofs-utils` |
| `ninja: error: ...` missing `xxd`, `protoc`, `dtc` | missing host tools | install `xxd`, `protobuf-compiler`, `python3-protobuf` (the apt list in §3.2) |
| `Too many open files` during soong/ninja | WSL default `ulimit -n` = 10240 | `ulimit -n 65536` before building (or raise in `/etc/security/limits.conf`) |
| `nsjail` / `unshare: Operation not permitted` warnings | Ubuntu 23.10+ AppArmor userns restriction | not present in WSL (`unshare -m` OK as root); on Ubuntu set `kernel.apparmor_restrict_unprivileged_userns=0` |
| `fatal: detected dubious ownership in repository` | repo tree owned by another user | already covered: `/root/.gitconfig` has `safe.directory = *` |
| `repo sync` dies partway, "uncommitted changes"/conflicts | interrupted sync / dirty tree | `repo sync --force-sync --no-tags --no-clone-bundle -j8` (README), `repo forall -c 'git reset --hard'` as last resort |
| `breakfast` succeeds then `TARGET_RELEASE` is empty | `breakfast juniper | tee log` — pipe runs it in a subshell | run `breakfast juniper` directly (R3-01 §1) |
| `Don't have a product spec for: 'lineage_juniper'` | device tree/vendor not on disk, roomservice found no crDroid repo | add `.repo/local_manifests/juniper.xml` (§1.4), `repo sync`, then `breakfast juniper` |
| `Aborting: one or more dependencies are not valid; not syncing repositories.` | `crdroid.dependencies` names a repo outside `crdroidandroid`/`themuppets`/`lineageos` (or a LineageOS repo that is not hardware/sepolicy/kernels) | move those projects to the manual local manifest |
| `flag … has permission READ_WRITE, but allow_read_write is false` | aconfig flag written into `vendor/lineage/release/aconfig/bp4a/…` with READ_WRITE | mark the value `READ_ONLY` in bp4a (HyperRamzey `4f9848bbb7`) |
| Disk fills during sync/out (`No space left on device`) | WSL VHDX cannot grow — host E: only 14.2 GB free | free/move the VHDX first (§3.6); check host volume free, not `df` |
| Script fails with `ModuleNotFoundError` / removed stdlib on python 3.14 | host python 3.14.11 newer than AOSP-tested 3.10 | run with a python3.13 venv or patch; report the script |
| `TARGET_KERNEL_SOURCE` kernel build fails on missing clang/toolchain | `TARGET_KERNEL_CLANG_PATH`/`TARGET_KERNEL_ADDITIONAL_FLAGS` not set for a 4.14 tree (see R3-22) | point `TARGET_KERNEL_CLANG_PATH` at a working clang; or `TARGET_PREBUILT_KERNEL` for bring-up |

---

## 4. HyperRamzey forks/branches worth importing (delta vs upstream, 2026-12-21)

`gh api repos/<upstream>/compare/16.0...HyperRamzey:16.0` and per-commit inspection:

| Repo (HyperRamzey/…) | Branch @ head | Delta vs `crdroidandroid` upstream | Verdict for juniper |
|---|---|---|---|
| `android_vendor_crdroid` | `16.0` @ `4a7c142d57` (2026-11-30) | compare says ahead 152 / behind 0; real fork-local commits are `4f9848bbb7` *aconfig: enable android.system_dialer_phone_call_fgs_grant on bp4a (READ_ONLY)* and `5f3920e831` *lineage: drop Gallery2 for a30s and pass HOME=/tmp for build-manifest.xml* (+ merge `4a7c142d57` on top of upstream `7fed9c77d9` "Bump to version 12.14") | Keep the **bp4a aconfig READ_ONLY lesson**; do not take the a30s Gallery2 drop. Upstream `crdroidandroid/android_vendor_crdroid@16.0` is the base to use. |
| `android_build` | `16.0` | **behind 3, ahead 0** | Use upstream `crdroidandroid/android_build@16.0` (head `947fc70c90b3`, 2026-10-25). Fork has no local value. |
| `android_build_soong` | `16.0` | **behind 3, ahead 0** | Use upstream (`1df8022d97a7`). |
| `android_build_release` | `lineage-23.2` (AOSP build/release content, head `d76088e515` 2026-05-24) + extra branch `derp-bp4a-aconfigd` (`300ad7f2ff`, *a30s: enable aconfigd sockets in the bp4a release config*) | manifest maps `build/release` to `LineageOS/android_build_release@lineage-23.2`; the fork branch is a snapshot, the `derp-bp4a-aconfigd` commit is an a30s-specific aconfigd socket fix | Not needed unless juniper hits the aconfigd_system socket-log issue; then cherry-pick `300ad7f2ff`. |
| `android_system_core` | `16.0` | **behind 11, ahead 0** (upstream head `7138b8bdc192` 2026-12-13) | Use upstream. Note: the A30s `device.mk` claims a 00755 `libksud.so` entry in `system/core/libcutils/fs_config.cpp`, but the **GitHub branch 16.0 of the fork has no `ksud` entry** → that change is local-only/unpushed. On juniper add it yourself if you copy the KernelSU prebuilt wiring. |
| `android_prebuilts_build-tools` | `crdroid-16` @ `ae383eec3f` (2026-10-29), single root commit | snapshot of AOSP `prebuilts/build-tools` @ `412724a` (android-16.0.0_r4) minus **6 symlinks** `path/{darwin-x86,linux-arm64,linux-x86}/{date,tar}` → toybox date/tar (commit message records the removal, does not justify it) | Fork exists so the repo can be pointed at instead of AOSP's (fixes "build-tools on this tree"); needs listing as a `<remove-project>`/`<project>` override in a local manifest if wanted. Low risk, unclear benefit. |
| `android_external_hafnium` | `crdroid-16` @ `848ccb5c27` (2026-10-29), single root commit | snapshot of AOSP `external/hafnium` @ `3de19c1` (android-16.0.0_r4) with the `prebuilts` gitlink (mode 160000) dropped — `repo sync` never initialises that submodule, so every `repo status` showed a deletion | Safe (and tidy) local override; optional. |
| `android_bootable_recovery` | `17.0` @ `497e86a6…`, also `crdroid-16` | fork of `crdroidandroid/android_bootable_recovery`, **identical to upstream 17.0** (compare: identical) | Use upstream. crDroid 16 recovery is AOSP-based; a30s ships OrangeFox instead. |
| `device_samsung_a30s` (`crdroid-16` @ `884e786a…`), `device_samsung_exynos7885-common` (`crdroid-16` @ `fafa012d…`), `vendor_samsung_a30s` (`crdroid-16` @ `e43a18c8…`), `vendor_samsung_exynos7885-common` (`rom-crdroid16` @ `15e9eee4…`), `Eureka-Kernel-R24U` (`rom-crdroid16` @ `f3423eae…`) | as listed | Exynos7885/Exynos7904 + 4.4 kernel — hardware-specific | **Template only** (see R3-01 §2–§7): product split, overlay-per-channel, prebuilt KernelSU wiring (`prebuilt/Android.bp` + 5 libs + `ksud`), gphotos first-boot `pm install` helper (`gphotos/Android.bp`, `derp-gphotos-install.{sh,rc}`), first-boot scripts, property load-order tricks, `ro.bpf.kver_override`, EROFS content-sized images. Nothing Exynos transfers. |
| `android_hardware_samsung*` (`lineage-23.2`), `android_hardware_google_pixel` (`lineage-23.2`), `android_external_*`, `android_packages_*` on 17.0 | — | Mar/Exynos-specific | Not for juniper. |
| **`fuck-bpf`** (fork of `techyminati/fuck-bpf`, branch **`sixteen-qpr2`**, identical to upstream, 34 patches) | `sixteen-qpr2` | Patches reverting Android 16 QPR2 mandatory-BPF requirements so kernels ≤ 4.19 boot A16 QPR2; README: **4.14 tested OK**, 4.4/4.9 support added untested; use `./fuck-bpf/apply.sh --mb` from the source root | **Directly relevant to juniper (4.14.117)** — A16 QPR2 (BP4A) added the hard BPF requirement. Coordinate with R3-24 (Android 16 kernel reqs) / R3-03. |

Notes:
- The "ahead 152 / behind 0" on `android_vendor_crdroid` is a history artefact of the fork; the only
  fork-local commits are the two listed.
- HyperRamzey's `hm_mod` build helpers are **not published**; the a30s local manifest used on his build host
  is not published either (R3-01 §0/§1).
- The `android_vendor_crdroid@16.0` local manifest pin to HyperRamzey's vendor fork would also pull the a30s
  Gallery2-drop; for juniper take upstream `crdroidandroid/android_vendor_crdroid@16.0` and cherry-pick
  `4f9848bbb7` only if the same Dialer FGS crash appears.

---

## 5. WSL Debian state (read-only probe, 2026-12-21) and gaps

Command used: `MSYS_NO_PATHCONV=1 WSL_UTF8=1 wsl.exe -d Debian -u root -- bash -s <<'EOF' … EOF` (read-only:
`uname`, `os-release`, `free`, `df`, `command -v`, `apt-cache policy`, `dpkg -l`, `ulimit`, `unshare -m true`,
`ccache -s`, `ls /root`, `cat /root/.gitconfig /root/.bashrc /etc/wsl.conf`), plus PowerShell `Get-Volume` /
`Get-PSDrive` / LXSS registry (`BasePath = E:\wsl\Debian`, Version 2, `ext4.vhdx` 76.76 GB).

| Item | Observed | Status |
|---|---|---|
| Distro | Debian GNU/Linux forky/sid, kernel `6.18.58.1-microsoft-standard-WSL2`, x86_64 | OK |
| CPU / RAM / swap | 20 cores; `Mem 15Gi total, 904Mi used, 14Gi available`; `Swap 4.0Gi` | **GAP**: below 64 GB; raise `.wslconfig` to 24 GB + 16 GB swap and cap `-j8` |
| Disk inside WSL | `/dev/sdd 1007G, 72G used, 885G avail (8 %)` | looks OK but see next row |
| Host volumes | C: 953.8 GB (48.9 free); **E: 447 GB (14.2 free)**; `E:\wsl\Debian\ext4.vhdx` = 76.76 GB (+rootfs 0.62, ccache 0.02, others ~0) | **BLOCKER**: VHDX cannot grow ~400 GB on E:; free/move first |
| `/etc/wsl.conf` | `[boot] systemd=true` | OK |
| `.wslconfig` | `[experimental] bestEffortDnsParsing=true` (no memory/swap/processors) | add `[wsl2] memory=24GB processors=16 swap=16GB` |
| git | 2.53.0; `/root/.gitconfig`: `[user] builder <builder@localhost>`, `[safe] directory = *` | OK (`git lfs install` once) |
| git-lfs | 3.8.1 | OK |
| repo | `/usr/local/bin/repo`, launcher 2.75 | OK (needs `--git-lfs`, ok) |
| python | python3 3.14.11, python → python3 (`python-is-python3` 3.14.7) | **risk** (newer than AOSP-tested 3.10) |
| java / javac | **MISSING** on PATH; `/opt/temurin11` (JDK 11, used for TWRP) exists | OK for crDroid (in-tree jdk21); optional `openjdk-21-jdk` available |
| ccache | 4.14.3, `/root/ccache` exists, `ccache -s` = 0.0 / 5.0 GiB | **GAP**: `ccache -M 50G` + `USE_CCACHE=1`/`CCACHE_EXEC`/`CCACHE_DIR` |
| build tools present | flex, bison, make, gcc/g++, zip, unzip, rsync, curl, wget, lz4, bc, gperf, lzop, pngcrush, schedtool, xsltproc, cpio, m4, perl, patch, diffutils, tar, file, bzip2, `squashfs-tools`, `kmod` | OK |
| packages missing | **erofs-utils, protobuf-compiler, python3-protobuf, libdw-dev, libgnutls28-dev, xxd, imagemagick, lib32readline-dev, libsdl1.2-dev, libgl1-mesa-dev, libx11-dev, x11proto-core-dev, libwxgtk3.2-dev** | install via §6 step 1 (`apt-get install -s` RC=0) |
| `ulimit -n` | 10240 | raise to 65536 in build shell |
| `unshare -m true` | OK | OK (no userns/AppArmor issue) |
| Existing trees | `/root/twrp` (47 GB, Android 12.1 TWRP), `/root/twrp/.repo` (repo checkout, no local_manifests); no `/root/rom`, `/root/crDroid`, `/root/android*` | no crDroid tree exists yet |
| `TARGET_OS` / driver | `/mnt/c` / `/mnt/e` drvfs (slow) | keep the tree in WSL ext4 (`/root/crdroid16`), not `/mnt/*` |

---

## 6. Copy-pasteable build checklist (mapped to this WSL Debian)

```bash
# ---- STEP 0: host fixes (run on Windows / PowerShell) ------------------------------------------
# (a) DISK: E: has only 14.2 GB free and hosts E:\wsl\Debian\ext4.vhdx (76.8 GB). Free ~350-400 GB on E:,
#     or move the distro to a volume with space:
#       wsl --shutdown
#       wsl --manage Debian --move D:\wsl\Debian      (destination must exist; D:/other volume)
#     Verify with: Get-Volume | Format-Table DriveLetter,@{n='FreeGB';e={[math]::Round($_.SizeRemaining/1GB,1)}}
# (b) RAM (optional but recommended): add to C:\Users\Ignat\.wslconfig
#       [wsl2]
#       memory=24GB
#       processors=16
#       swap=16GB
#     then: wsl --shutdown   (restarts WSL only)

# ---- STEP 1: WSL packages (forky-adapted; validated with apt-get install -s, RC=0) ------------
MSYS_NO_PATHCONV=1 WSL_UTF8=1 wsl.exe -d Debian -u root -- bash -lc '
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y bc bison build-essential ccache curl erofs-utils flex g++-multilib gcc-multilib \
  git git-lfs gnupg gperf imagemagick kmod protobuf-compiler python3-protobuf lib32readline-dev \
  lib32z1-dev libdw-dev libelf-dev libgnutls28-dev lz4 libsdl1.2-dev libssl-dev libxml2-utils \
  lzop pngcrush rsync schedtool squashfs-tools xsltproc xxd zip zlib1g-dev lib32ncurses-dev \
  libncurses-dev unzip fontconfig libgl1-mesa-dev libx11-dev x11proto-core-dev libc6-dev-i386 \
  libwxgtk3.2-dev
# do NOT install libxml2 (forky: libxml2-16 already present), libncurses5/libtinfo5 (not needed for A16)
'   # ~13 packages actually get installed (see §5); the rest are already present

# ---- STEP 2: build env inside WSL ------------------------------------------------------------
MSYS_NO_PATHCONV=1 WSL_UTF8=1 wsl.exe -d Debian -u root -- bash -l <<'EOF'
set -e
git config --global user.name  "builder"
git config --global user.email "builder@localhost"
git config --global trailer.changeid.key "Change-Id"
git lfs install
ulimit -n 65536
export USE_CCACHE=1
export CCACHE_EXEC=/usr/bin/ccache
export CCACHE_DIR=/root/ccache
ccache -M 50G
ccache -o compression=true

# ---- STEP 3: init + sync crDroid 16 (Android 16 QPR2, LineageOS 23.2, BP4A) -------------------
mkdir -p /root/crdroid16 && cd /root/crdroid16
repo init -u https://github.com/crdroidandroid/android.git -b 16.0 --git-lfs --no-clone-bundle
repo sync -c -j8        # or plain `repo sync` (manifest default -c -j4); on failure: repo sync --force-sync --no-tags --no-clone-bundle -j8

# ---- STEP 4: local manifest (juniper is NOT in the crdroidandroid org) -----------------------
mkdir -p .repo/local_manifests
cat > .repo/local_manifests/juniper.xml <<'XML'
<?xml version="1.0" encoding="UTF-8"?>
<manifest>
  <!-- replace <org> with our published repos; remote="github" == https://github.com/ -->
  <project path="device/vsmart/juniper"        name="<org>/android_device_vsmart_juniper"        remote="github" revision="16.0" />
  <project path="vendor/vsmart/juniper"        name="<org>/proprietary_vendor_vsmart_juniper"    remote="github" revision="16.0" />
  <!-- kernel: LineageOS sm6125 (4.14) or our fork -->
  <project path="kernel/vsmart/juniper"        name="LineageOS/android_kernel_xiaomi_sm6125"      remote="github" revision="lineage-23.2" />
  <!-- SM6125 common tree + blobs: only LineageOS/TheMuppets have 23.2 branches -->
  <project path="device/xiaomi/sm6125-common"  name="LineageOS/android_device_xiaomi_sm6125-common" remote="github" revision="lineage-23.2" />
  <project path="vendor/xiaomi/sm6125-common"  name="TheMuppets/proprietary_vendor_xiaomi_sm6125-common" remote="github" revision="lineage-23.2" />
  <project path="hardware/xiaomi"              name="LineageOS/android_hardware_xiaomi"          remote="github" revision="lineage-23.2" />
</manifest>
XML
# If juniper is a local-only git repo (not on GitHub), clone it straight into device/vsmart/juniper
# instead; do NOT put HyperRamzey/LineageOS kernel+device+vendor repos into crdroid.dependencies
# (roomservice validate_repository rejects them).
repo sync -c -j8 device/vsmart/juniper vendor/vsmart/juniper kernel/vsmart/juniper \
                 device/xiaomi/sm6125-common vendor/xiaomi/sm6125-common hardware/xiaomi

# ---- STEP 5: device tree essentials for crDroid 16 (see §2) ----------------------------------
#   device/vsmart/juniper/AndroidProducts.mk   -> PRODUCT_MAKEFILES := $(LOCAL_DIR)/lineage_juniper.mk
#   device/vsmart/juniper/lineage_juniper.mk   -> PRODUCT_NAME := lineage_juniper; PRODUCT_DEVICE := juniper;
#                                                 inherit vendor/lineage/config/common_full_phone.mk + device.mk
#   device/vsmart/juniper/BoardConfig.mk       -> include vendor/vsmart/juniper/BoardConfigVendor.mk;
#                                                 include device/xiaomi/sm6125-common/BoardConfigCommon.mk
#   device/vsmart/juniper/device.mk            -> inherit device/xiaomi/sm6125-common/common.mk + vendor mk
#   (BoardConfigLineage.mk / BoardConfigKernel.mk are auto-included by build/make/core/config.mk:478)
#   blobs: ./extract-files.py (Lineage 23.2 trees) or extract-files.sh, then setup-makefiles.*; trim to juniper
#   optional: crdroid.dependencies only for crdroidandroid/TheMuppets repos (and LineageOS hardware/sepolicy/kernels)

# ---- STEP 6: build ----------------------------------------------------------------------------
cd /root/crdroid16
source build/envsetup.sh
breakfast juniper                 # == lunch lineage_juniper-bp4a-userdebug   (do NOT pipe it through tee)
m bootimage -j8                   # kernel + boot.img first (fast feedback)
m bacon -j8                       # full ROM + zip (or: mka bacon -j8 / brunch juniper)

# ---- STEP 7: outputs / verification ----------------------------------------------------------
ls -la out/target/product/juniper/ | grep -E 'boot|dtbo|dtb|recovery|super|system|vendor|crDroidAndroid|\.json|sha256'
# expected zip: out/target/product/juniper/crDroidAndroid-16.0-YYYYMMDD-juniper-v12.14.zip (+ .sha256sum, juniper.json)
# zip name comes from vendor/lineage/config/version.mk: CR_VERSION 12.14, PRODUCT_VERSION 16.0
EOF
```

### One-time checks before spending hours

1. `Get-Volume` — E: must have ≥ 350–400 GB free (or move VHDX) — **currently 14.2 GB → STOP until fixed**.
2. After `.wslconfig` change: `free -h` inside WSL shows ~24 GiB + 16 GiB swap (currently 15 GiB + 4 GiB).
3. `apt-get install -s …` RC=0 (already validated on forky).
4. `repo init` then `repo sync -c -j8` completes without disk/NFS errors; `ls build/soong/soong_ui.bash
   vendor/lineage/build/envsetup.sh vendor/lineage/config/version.mk` exist.
5. `source build/envsetup.sh && breakfast juniper` prints `TARGET_PRODUCT=lineage_juniper`,
   `TARGET_RELEASE=bp4a`, `TARGET_BUILD_VARIANT=userdebug` and `PLATFORM_VERSION=16` before building.

---

## 7. Sources (all fetched 2026-12-21)

- `github.com/crdroidandroid/android` @ `16.0`: `README.mkdn` (§1.1–1.2 apt + repo init), `default.xml`,
  `snippets/crdroid.xml`, `snippets/lineage.xml` (blob shas match `agents_out/_r3_crdroidbuild/*.xml`);
  branch heads via `gh api repos/crdroidandroid/android/branches` and `/commits/{16.0,16.0-qpr0,16.0-qpr1,17.0}`.
- `github.com/crdroidandroid/android_vendor_crdroid` @ `16.0`: `config/common.mk`, `common_mobile.mk`,
  `common_mobile_full.mk`, `common_full_phone.mk`, `crdroid.mk`, `version.mk`, `BoardConfigLineage.mk`,
  `BoardConfigKernel.mk`, `BoardConfigSoong.mk`, `vars/aosp_target_release`, `vars/common`, `vars/qcom`,
  `release/release_config_map.mk`, `release/release_configs/bp4a.textproto`, `release/build_config/bp4a.textproto`,
  `build/envsetup.sh`, `build/tools/roomservice.py`, `build/tools/createjson.sh`,
  `build/tasks/bacon.mk`, `build/tasks/kernel.mk`.
- `github.com/crdroidandroid/android_build` @ `16.0`: `envsetup.sh` (lunch/breakfast/brunch, `source_vendorsetup`),
  `core/config.mk:478` (`include vendor/lineage/config/BoardConfigLineage.mk`).
- `github.com/crdroidandroid/android_build_soong` @ `16.0`: `ui/build/config.go:565-601` (JDK 21/25), `java/config/config.go`.
- `github.com/crdroidandroid/rules-and-guidelines` (`master`): `README.md` (branch naming, `crdroid.dependencies` rule).
- crDroid device trees @ `16.0`: `android_device_xiaomi_surya` (`AndroidProducts.mk`, `lineage_surya.mk`,
  `BoardConfig.mk`, `crdroid.dependencies`); `android_device_xiaomi_ginkgo`/`android_device_xiaomi_sm6125-common`
  (branches: ginkgo up to `15.0`, sm6125-common only `15.0`).
- LineageOS @ `lineage-23.2`: `android_device_xiaomi_ginkgo` (`AndroidProducts.mk`, `lineage_ginkgo.mk`,
  `BoardConfig.mk`, `device.mk`, `lineage.dependencies`), `android_device_xiaomi_sm6125-common`
  (`BoardConfigCommon.mk`, `lineage.dependencies`); `TheMuppets/proprietary_vendor_xiaomi_sm6125-common` and
  `…_ginkgo` have `lineage-23.2`.
- `github.com/HyperRamzey/*`: `android_vendor_crdroid@16.0` (`4f9848bbb7`, `5f3920e831`, `4a7c142d57`),
  `android_build@16.0`, `android_build_soong@16.0`, `android_build_release@{lineage-23.2,derp-bp4a-aconfigd}`,
  `android_system_core@16.0`, `android_prebuilts_build-tools@crdroid-16`, `android_external_hafnium@crdroid-16`,
  `android_bootable_recovery@{17.0,crdroid-16}`, `fuck-bpf@sixteen-qpr2`; local clone `refs/device_samsung_a30s`.
- Docs: `source.android.com/docs/setup/start/requirements` (updated 2026-12-16: 400 GB disk, 64 GB RAM, glibc,
  apt list), `source.android.com/docs/setup/start`, `wiki.lineageos.org/devices/bacon/build/` (2026 package list,
  64 GB/400 GB for lineage-21+), `thecustomrom.com/guides/build-custom-rom` (Nov 2026, “no JDK needed”),
  `crdroid.net/blog/2026-01-31-crDroid-12.6-android-16-QPR2-base-ready` and
  `crdroid.net/blog/2025-08-31-crDroid-12-is-now-prime-time-ready` (crDroid 12 = Android 16; 12.6 = QPR2),
  `groups.google.com/g/android-building/c/DbDKuaIik3M` (libncurses5 not needed on A14 QPR2+; Ubuntu AppArmor userns).
- Local WSL read-only probes (2026-12-21) and PowerShell `Get-Volume` / LXSS registry.

### Caveats / not verified
- No `repo init`/`repo sync`/build was executed (research task; host E: disk and RAM are not ready anyway).
- Build-time figures in §3.8 are estimates from AOSP's published numbers, not measurements.
- HyperRamzey's `hm_mod` scripts and his build-host local manifest are unpublished; the A30s `fs_config.cpp`
  00755 `libksud.so` entry is not present on his public `android_system_core@16.0` branch.
- crDroid 16 (`16.0`) is still the current Android 16 branch while `17.0` is already in development; branch
  contents can move.
