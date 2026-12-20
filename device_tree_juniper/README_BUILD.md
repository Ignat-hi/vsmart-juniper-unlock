# TWRP device tree - Vsmart Joy 4 (`juniper`)

Target: TWRP 3.7.1_12 on `platform_manifest_twrp_aosp`, branch `twrp-12.1`
(Android 12.1.0_r4). Device path inside the source tree:
`device/vsmart/juniper/`.

Hardware (measured, see `../device_tree_extracted/SUMMARY.md`):
Qualcomm SM6125 (trinket), 4x Cortex-A73 + 4x Cortex-A53 (armv8-a), Android 10
(API 29), A-only (separate `boot` sde19, `recovery` sda11 = 96 MiB, `dtbo` sde16),
UFS, dynamic partitions in `super` (sda14, 4,831,838,208 B), FBE (`ice`) +
metadata (`wrappedkey`) encryption.

## Tree layout

```
device_tree_juniper/
  Android.mk                 include sub-makefiles for TARGET_DEVICE=juniper
  AndroidProducts.mk         PRODUCT_MAKEFILES + COMMON_LUNCH_CHOICES (twrp_juniper-eng)
  BoardConfig.mk             board, kernel, partition, TWRP flags (see hashes below)
  device.mk                  API 29, dynamic partitions, qcom_decrypt(_fbe), libion + libion.recovery packages
  twrp_juniper.mk            product definition (inherits base, core_64_bit, vendor/twrp, device.mk)
  prebuilt/
    Image.gz                 copy of root/firmware/boot_kernel.bin (stock boot.img kernel)
    dtbo.img                 copy of refs/_dtbo_trimmed.img
    dtb/00.dtb .. 08.dtb     copies of refs/_dtb_split/ (order preserved, feeds DTB image)
  recovery/
    root/
      init.recovery.qcom.rc      backlight, bootdevice symlink, decrypt import, USB props
      init.recovery.usb.rc       configfs gadget (g1: adb, fastboot, mtp.gs0, mass_storage.0)
      system/
        etc/recovery.fstab       fstab v2 (canonical, TARGET_RECOVERY_FSTAB)
        etc/twrp.flags           TWRP flags (canonical, read from /etc/twrp.flags)
        etc/vintf/manifest.xml   AOSP framework VINTF manifest (boot-hang fix; keystore2 needs it)
        bin/                     qseecomd, keymaster@4.0, gatekeeper@1.0, qseecom@1.0 services
        (blobs are under root/system/bin and root/vendor/lib64 - see "Decrypt blobs")
      vendor/
        etc/vintf/manifest.xml   device VINTF manifest: keymaster@4.0 + gatekeeper@1.0 (boot-hang fix)
        lib64/                   20 vendor decrypt libs + lib64/hw/ gatekeeper impl
  recovery.fstab             mirror of recovery/root/system/etc/recovery.fstab
  twrp.flags                 mirror of recovery/root/system/etc/twrp.flags
  verify_device_tree.py      offline validation script (54 checks, PASS/FAIL table)
  README_BUILD.md            this file
```

Notes on the two copies of the fstab/flags: `BoardConfig.mk` points
`TARGET_RECOVERY_FSTAB` at `recovery/root/system/etc/recovery.fstab`, and
`TARGET_RECOVERY_DEVICE_DIRS += $(DEVICE_PATH)` copies `recovery/root/*` into the
recovery ramdisk (so both land in `/system/etc/`). The copies at the tree root
exist because the plan lists `system/etc/...` at the root of the device tree;
`verify_device_tree.py` enforces that they stay byte-identical. Edit the
canonical files under `recovery/root/system/etc/` and copy them up.

Why no `vendorsetup.sh` / `AndroidBoard.mk`: TWRP 12.1 picks the build target
from `AndroidProducts.mk` (`COMMON_LUNCH_CHOICES`); the plan does not list
either file and neither is needed.

## Copying into the TWRP source tree and building

```sh
# 1. copy the device tree (from WSL)
mkdir -p ~/twrp/device/vsmart
cp -a /mnt/c/Users/Ignat/Downloads/Experiment/vsmart/device_tree_juniper \
      ~/twrp/device/vsmart/juniper
# NTFS does not keep the +x bit: restore it for the recovery binaries
chmod 755 ~/twrp/device/vsmart/juniper/recovery/root/system/bin/*

# 2. device/qcom/twrp-common (REQUIRED: supplies /init.recovery.qcom_decrypt.rc,
#    /init.recovery.qcom_decrypt.fbe.rc and /system/bin/prepdecrypt.sh)
git clone https://github.com/CaptainThrowback/android_device_qcom_twrp-common \
      -b android-10 ~/twrp/device/qcom/twrp-common
#    NOTE: CaptainThrowback has only android-8.1/9.0/10 branches, no twrp-12.1.
#    Its default branch is android-10 and that is what the ginkgo twrp-12.1
#    tree uses. Alternative fork with an android-12.1 branch:
#    https://github.com/twindragon6/android_device_qcom_twrp-common -b android-12.1

# 3. build
cd ~/twrp
source build/envsetup.sh
lunch twrp_juniper-eng
mka -j12 recoveryimage
# -> out/target/product/juniper/recovery.img
```

`twrp-common` contains only makefiles, rc files and `prepdecrypt.sh` - **no
binaries or libraries**. Its `qcom_decrypt` package auto-appends
`import /init.recovery.qcom_decrypt.rc` to the recovery init rc if missing (we
also import it explicitly at the top of `init.recovery.qcom.rc`), and
`qcom_decrypt_fbe` (requires `BOARD_USES_QCOM_FBE_DECRYPTION := true`) adds the
FBE rc and script. Its rc files reference both a vestigial
`/init.recovery.services.qcom_decrypt(.fbe).rc` (not present in the repo; init
ignores a missing import) and inline service definitions for `prepdecrypt`,
`qseecomd`, `keymaster@3.0/3.0-qti/4.0/4.0-qti`, `gatekeeper@1.0(-qti)`,
`keystore`, all with
`LD_LIBRARY_PATH=/vendor/lib64:/vendor/lib:/system/lib64:/system/lib:/sbin`.
That is why the decrypt libraries live in `recovery/root/vendor/lib64/`.

## Prebuilt provenance and hashes

| tree file | source | size | sha256 |
|---|---|---|---|
| `prebuilt/Image.gz` | `root/firmware/boot_kernel.bin` | 11394799 | `d5c73d254f0236f21d81117724fe5533738f1c1d76d4c881621b10c018ca8767` |
| `prebuilt/dtbo.img` | `refs/_dtbo_trimmed.img` | 117968 | `79b1fa6a6b89c9d962a331894612312fedc73d71130e4489997fbac28a8b4498` |
| `prebuilt/dtb/00..08.dtb` | `refs/_dtb_split/00..08.dtb` | 512494 total | concat = `1fd9acf560d9fcee2ec79fdd9f7c747b92d473e8a9fe65afffe61cb3d3eeacc8` (`refs/_dtb.bin`) |

DTBs were copied, not regenerated; `07.dtb` (336057 B) is the `qcom,trinket`
DTB. All 9 start with FDT magic `d00dfeed`.

## Decrypt blobs (`recovery/root/`)

`twrp-common` ships no binaries, so the FBE decrypt stack was added to the
ramdisk directly. Sources were checked against the local dumps only (no device
access):

* `root/device/*` copies (8 files) were confirmed byte-identical to the same
  paths inside the A5 OTA's `vendor.img`: `qseecomd`, `libQSEEComAPI.so`,
  `libkeymasterdeviceutils.so`, `libkeymasterutils.so`, `libqtikeymaster4.so`,
  `vendor.qti.hardware.qseecom@1.0.so`, `android.hardware.keymaster@4.0-service-qti`,
  `vendor.qti.hardware.qseecom@1.0-service`.
* Everything else was extracted from `root/firmware/google_ota_673c346d.zip`:
  `vendor.new.dat.br` (217,698,234 B) -> brotli -> `vendor.new.dat` -> sdat2img
  v4 (per `vendor.transfer.list`) -> raw ext4 `vendor.img` (620,224,512 B,
  same size as the A5 `dynamic_partitions_op_list` vendor entry) -> 7-Zip.
* Binaries in `recovery/root/system/bin/`: `qseecomd`,
  `android.hardware.gatekeeper@1.0-service-qti`,
  `android.hardware.keymaster@4.0-service-qti`,
  `vendor.qti.hardware.qseecom@1.0-service` (all `/system/bin/linker64`,
  aarch64 ELF).
* Libraries in `recovery/root/vendor/lib64/`: `libGPreqcancel.so`,
  `libGPreqcancel_svc.so`, `libQSEEComAPI.so`, `libStDrvInt.so`, `libdiag.so`,
  `libdrmfs.so`, `libdrmtime.so`, `libkeymasterdeviceutils.so`,
  `libkeymasterprovision.so`, `libkeymasterutils.so`, `libqisl.so`,
  `libqtikeymaster4.so`, `librpmb.so`, `libsecureui.so`,
  `libsecureui_svcsock.so`, `libssd.so`, `libtime_genoff.so`,
  `vendor.display.config@1.0.so`, `vendor.qti.hardware.qseecom@1.0.so`,
  `vendor.qti.hardware.tui_comm@1.0.so`, plus the HIDL passthrough
  implementation `vendor/lib64/hw/android.hardware.gatekeeper@1.0-impl-qti.so`
  (gatekeeper@1.0-service-qti dlopens it from `hw/`).
* `qseecomd` also dlopens `libspl.so` and `libops.so`; neither exists in the
  juniper A5 vendor image (stock works without them), so they are not included.
* System libs expected from the TWRP recovery image (not shipped in the tree):
  `android.hardware.gatekeeper@1.0.so`, `android.hardware.keymaster@4.0.so`,
  `android.hidl.allocator@1.0.so`, `android.hidl.memory@1.0.so`, `libbase`,
  `libbinder`, `libc`, `libc++`, `libcrypto`, `libcutils`, `libdl`,
  `libhardware`, `libhidlbase`, `libhidlmemory`, `libhidltransport`,
  `libhwbinder`, `liblog`, `libm`, `libutils`, `libxml2`.
* `libion.so` is **not** provided by the TWRP tree (its recovery ramdisk has no
  `system/lib64/libion.so`): `device.mk` adds `libion` + `libion.recovery` so the
  build compiles `system/memory/libion` and installs the recovery variant to
  `recovery/root/system/lib64/libion.so` (10,656 B, sha256 `21295cc3…`). See
  "Boot-hang fix" below for why this is mandatory.
* Exact sizes and sha256 of all 25 blobs are embedded in
  `verify_device_tree.py` (`BLOBS`); the script also parses ELF `DT_NEEDED`
  headers to check the dependency closure.

## Boot-hang fix — libion.so + VINTF manifests

Symptom: TWRP stayed on its splash screen. The recovery main thread was blocked in
`Decrypt_DE → fscrypt_initialize_systemwide_keys → … → vold::Keymaster::Keymaster() →
AServiceManager_waitForService("android.system.keystore2.IKeystoreService/default")`
because keystore2 never registered. Three independent causes, each fixed in this tree:

1. **`libion.so` missing from the recovery ramdisk.**
   `CANNOT LINK EXECUTABLE "/system/bin/qseecomd": library "libion.so" not found: needed by
   /vendor/lib64/libQSEEComAPI.so`. `qseecomd` is a oneshot service: it died before setting
   `vendor.sys.listeners.registered=true`, so `keymaster-4-0-qti` and `gatekeeper-1-0-qti`
   (started by `on property:vendor.sys.listeners.registered=true`) never ran.
   Fix: `device.mk` → `PRODUCT_PACKAGES += libion libion.recovery`. Plain `libion` only
   installs the core `/system/lib64` variant; the ramdisk copy is the separate Soong
   prebuilt module `libion.recovery` (`recovery/root/system/lib64/libion.so`). No recovery
   binary links `libion.recovery`, so it is not pulled in automatically — with only
   `libion` in `PRODUCT_PACKAGES` the ninja install rule exists but never runs.
2. **No device VINTF manifest.** With `qseecomd` up, keymaster/gatekeeper refused to
   register (`Could not register service for Keymaster 4.0 (-2147483648)`); libhidlbase
   logged `Service android.hardware.keymaster@4.0::IKeymasterDevice/default must be in
   VINTF manifest in order to register/get.` (and the same for gatekeeper@1.0). The
   ramdisk had no `/vendor/etc/vintf/manifest.xml` (only the health@2.1 fragment).
   Fix: `recovery/root/vendor/etc/vintf/manifest.xml` (1,321 B): device manifest declaring
   keymaster@4.0 `IKeymasterDevice/default` and gatekeeper@1.0 `IGatekeeper/default`.
3. **No framework VINTF manifest.** keystore2 then died with
   `Check failed: serviceManager.get() Failed to get ServiceManager (at km_compat.cpp:1354)`:
   its `libkm_compat_service.so` asks hwservicemanager for
   `android.hidl.manager@1.2::IServiceManager/default`, which is declared only in the
   framework manifest. The ramdisk had no `/system/etc/vintf/manifest.xml`.
   Fix: `recovery/root/system/etc/vintf/manifest.xml` (2,992 B, sha256 `1ca6a12d…`),
   a verbatim copy of AOSP `system/libhidl/vintfdata/manifest.xml`; it also enables loading
   the `/system/etc/vintf/manifest/android.system.keystore2-service.xml` fragment.

With all three in the ramdisk, a cold boot reaches the main menu
(`/tmp/recovery.log`: `I:Set page: 'main2'`), keystore2 is running, and
`vendor.sys.listeners.registered=true`. `verify_device_tree.py` checks the declarations in
both manifests and `libion.recovery` in `device.mk`; `verify_twrp_image.py` checks the three
ramdisk entries (`system/lib64/libion.so`, `vendor/etc/vintf/manifest.xml`,
`system/etc/vintf/manifest.xml`). Rebuilt image: `twrp-3.7.1_12-juniper.img` 36,106,240 B
sha256 `5cf4c2e8…`, testkey-signed `recovery_twrp.img` sha256 `bb96ba68…` (see
`root/avb_unlock/README.md`).

## Deviations from `refs/twrp_build_plan.md`

1. **Dynamic partition sizes**: the plan's section 2 numbers
   (1912471552 / 945577984 / 620171264) come from the older A3 OTA
   (`update.zip`). `BoardConfig.mk` uses the phone's A5 metadata
   (`google_ota_673c346d.zip!dynamic_partitions_op_list`):
   system **1836347392**, product **945614848**, vendor **620224512**, csc
   **367349760** (sum 3,769,536,512 <= group 4,827,643,904 <= super
   4,831,838,208). The plan's section 0 lists A3 `csc` 292241408 but its
   BoardConfig block omits `csc` size/fs (and the plan itself says to re-check
   the A5 op-list); `BOARD_CSCIMAGE_PARTITION_SIZE` /
   `BOARD_CSCIMAGE_FILE_SYSTEM_TYPE := ext4` were added and `csc` is in the
   partition list.
2. **`recovery/root/init.recovery.usb.rc` added**: `TW_EXCLUDE_DEFAULT_USB_INIT
   := true` removes TWRP's built-in USB init, and the plan's
   `init.recovery.qcom.rc` only sets `sys.usb.controller`/`sys.usb.config`; with
   TWRP's built-in `init.rc` that would leave `sys.usb.configfs` unset and no
   MTP function (TWRP's built-in rc only covers adb/fastboot/sideload). The new
   file (adapted from ginkgo / laurel_sprout) enables configfs, builds gadget
   `g1` at `/config` with `ffs.adb`, `ffs.fastboot`, `mtp.gs0` and
   `mass_storage.0`, sets the controller to `4e00000.dwc3`, and handles the
   `adb`, `mtp`, `mtp,adb`, `sideload`, `fastboot`, `none` triggers.
3. **Decrypt blobs**: added as described above (under `vendor/lib64`, plus
   `hw/`, not `system/lib64` as plan line 62 suggested), because `twrp-common`
   has no binaries and the HIDL passthrough impl must sit in `vendor/lib64/hw`.
   The `recovery.fstab` has `wrappedkey`/`fileencryption=ice` and the rc imports
   the qcom decrypt rc; the ginkgo tree's `TW_FORCE_KEYMASTER_VER` /
   `TW_USE_FSCRYPT_POLICY` / `TW_INCLUDE_FBE_METADATA_DECRYPT` extras: only
   `TW_INCLUDE_FBE_METADATA_DECRYPT := true` + `BOARD_USES_METADATA_PARTITION := true`
   are set (plan + required for metadata decrypt); no fscrypt policy override.
4. **TWRP 12.1 build hardening**: added ginkgo-style
   `SOONG_ALLOW_MISSING_DEPENDENCIES`, `BUILD_BROKEN_*`,
   `PLATFORM_SECURITY_PATCH := 2099-12-31`, `VENDOR_SECURITY_PATCH := 2099-12-31`,
   `PLATFORM_VERSION := 16.1.0`, `PLATFORM_VERSION_LAST_STABLE := $(PLATFORM_VERSION)`.
5. **`recovery.fstab`** is adapted from the stock `fstab.qcom` + stock recovery
   fstab, with mount points aligned to `twrp.flags`: v2 5-column entries,
   logical `system/product/vendor/csc`, `metadata` (`wrappedkey`), `data`
   (`fileencryption=ice,wrappedkey,reservedsize=128M,quota,checkpoint=fs`), plus
   entries not in the plan's flags list: `/vbmeta_system`, `/vendor/firmware_mnt`
   (modem vfat, `wait,mounttodecrypt`), `/vendor/bt_firmware`, `/vendor/dsp`.
   Root-level mirrors `recovery.fstab` / `twrp.flags` added for the plan's
   `system/etc/...` paths.
6. **Not created**: `vendorsetup.sh`, `AndroidBoard.mk` (not needed by TWRP 12.1
   or the plan).

## Assumptions and open questions (confirm on device)

* **SD card node**: `twrp.flags` uses `/sdcard1 auto /dev/block/mmcblk0p1` and
  `init.recovery.qcom.rc` waits on the UFS bootdevice; the stock fstab uses
  `voldmanaged=sdcard1:auto` on a separate `4784000.sdhci` host, which normally
  enumerates as `mmcblk1p1`, not `mmcblk0p1`. If the MicroSD does not appear,
  change the device to `/dev/block/mmcblk1p1` (or use `/external_sd` + vold).
* **OTG node**: `/dev/block/sdg1` (alt `/dev/block/sdg`) assumes UFS consumes
  sda..sdf, so the first USB disk is `sdg`; verify with a real stick.
* **External storage mount names**: `/sdcard1` and `/usb-otg` are copied
  verbatim from the plan (from the laurel_sprout twrp-14.1 tree). TWRP's
  automatic external-storage detection in `partition.cpp` only recognizes
  `/sdcard`, `/external_sd`, `/external_sdcard`; here both rely on
  `flags=storage;removable` (ginkgo uses `/external_sd` and `/usb_otg`). If
  they do not show up, rename to `/external_sd` and `/usb_otg`.
* **Firmware partition for keymaster**: ginkgo's `init.recovery.qcom.rc` waits
  for `bootdevice`, then `mkdir /firmware` + mounts the modem partition at
  `/firmware` vfat ro, and its `twrp.flags` marks `/firmware ... mounttodecrypt`.
  Our plan init script does none of that; instead `recovery.fstab` carries
  `/vendor/firmware_mnt` (stock mount point) with `mounttodecrypt`. If
  keymaster fails to load the keymaster firmware during decrypt, add the
  `on fs` mount of modem at `/firmware` and mark `/firmware` as
  `mounttodecrypt` in `twrp.flags`.
* **No `system.prop`**: ginkgo ships a `system.prop` with
  `sys.usb.controller`, `vendor.gatekeeper.disable_spu=true`,
  `keymaster_ver=4.0` and `ro.crypto.*` FBE v2 props. None were added (plan does
  not list them); USB controller is hard-set to `4e00000.dwc3` in both init
  scripts. If gatekeeper/keymaster fails on device, adding those properties is
  the first thing to try.
* **`twrp-common` branch**: CaptainThrowback has no `twrp-12.1` branch (use
  `android-10` as ginkgo does, or twindragon6's `android-12.1` fork); its rc
  files import a `services` rc that does not exist in the repo (non-fatal).
* **`/vbmeta_system`** appears only in `recovery.fstab`, not in `twrp.flags`
  (the plan's flags list omits it); it is readable as a plain emmc partition
  but has no GUI display/backup entry.
* **Exec bits** are lost when copying from NTFS to WSL; run the `chmod` in the
  copy step.
* **Validated on device (2026-12-21)**: the tree was built in WSL2 Debian
  (`wsl_twrp_build_debian.sh`, 48/48 verifier checks) and booted on the locked
  phone as a testkey-signed image (`bb96ba68…`); cold boot reaches the TWRP
  main menu. Earlier items above that were open at design time (SD/OTG nodes,
  firmware mount, system.prop) remain as noted unless listed in `debug_state.md`.
* `PLATFORM_VERSION := 16.1.0` / `PLATFORM_SECURITY_PATCH := 2099-12-31` are
  copied ginkgo idioms; their effect on the 12.1 tree was not build-tested.

## Verification

```sh
cd device_tree_juniper
python -I verify_device_tree.py
```

Checks 54 items: file inventory, prebuilt sizes/sha256 vs embedded values and
vs the workspace source artifacts (`../root/firmware/boot_kernel.bin`,
`../refs/_dtb_split/`, `../refs/_dtbo_trimmed.img`, `../refs/_dtb.bin`), dtb
count/order/FDT magic, BoardConfig values and referenced paths, makefile
cross-references (`libion` + `libion.recovery`), both fstab files and their
agreement with `../device_tree_extracted/partitions/by_name_sizes.txt`, init
script directives, blob sha256 manifest, aarch64 ELF + `DT_NEEDED` closure,
the two VINTF manifests (device type with keymaster@4.0 + gatekeeper@1.0
default; framework type with android.hidl.manager@1.2 default), and the root
mirrors. Prints a PASS/FAIL table; exit 0 only if all pass. If the workspace
sources are absent it falls back to the embedded hashes for the prebuilts.
