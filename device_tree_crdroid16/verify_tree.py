#!/usr/bin/env python3
"""verify_tree.py — static sanity checks for device_tree_crdroid16/ (juniper, crDroid 16).

Host-only (no build tree, no adb). Exit code 0 = all checks passed.
Run:  python device_tree_crdroid16/verify_tree.py
"""
import hashlib
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
WS = os.path.dirname(HERE)
DEV = os.path.join(HERE, "device", "vsmart", "juniper")
VEN = os.path.join(HERE, "vendor", "vsmart", "juniper")

results = []


def check(name, ok, detail=""):
    results.append((name, bool(ok), detail))
    print(("PASS  " if ok else "FAIL  ") + name + (("  -- " + detail) if detail else ""))
    return ok


def read(path):
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        return f.read()


def active(text):
    """Return text with full-line comments (#, //) stripped."""
    out = []
    for l in text.splitlines():
        st = l.lstrip()
        if st.startswith("#") or st.startswith("//"):
            continue
        out.append(l)
    return "\n".join(out)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


# ---------------------------------------------------------------------------
# 1. proprietary-files.txt
# ---------------------------------------------------------------------------
pf = os.path.join(DEV, "proprietary-files.txt")
fixed = os.path.join(WS, "agents_out", "_r3_96", "proprietary-files.fixed.txt")
check("proprietary-files.txt exists", os.path.isfile(pf))
if os.path.isfile(pf) and os.path.isfile(fixed):
    check("proprietary-files.txt == R3-96 validated fixed list (sha256)",
          sha256(pf) == sha256(fixed), sha256(pf)[:16])
    entries = [l for l in read(pf).splitlines()
               if l.strip() and not l.strip().startswith("#")]
    check("proprietary-files.txt has 3329 non-comment entries", len(entries) == 3329,
          "got %d" % len(entries))
    t = read(pf)
    ta = active(t)
    check("ODM NFC manifest is in blob list (vendor/odm/etc/vintf/manifest_nfc.xml)",
          "vendor/odm/etc/vintf/manifest_nfc.xml" in t)
    # NB: vendor/odm/csc/{OPN,RUS}/build.prop are ODM (inside vendor.img) props kept
    # per R3-50 — the dropped thing is the csc *partition* (blob paths starting csc/).
    csc_blobs = [l for l in ta.splitlines()
                 if l.startswith("csc/") or "vendor/csc/" in l]
    check("no csc-partition blobs (active lines: no csc/... or vendor/csc/ paths; odm/csc allowed)",
          not csc_blobs, "; ".join(csc_blobs[:3]))

# ---------------------------------------------------------------------------
# 2. vendor/vsmart/juniper generated files (R3-96)
# ---------------------------------------------------------------------------
for fn in ("Android.bp", "Android.mk", "BoardConfigVendor.mk", "juniper-vendor.mk"):
    p = os.path.join(VEN, fn)
    check("vendor/vsmart/juniper/%s exists and non-empty" % fn,
          os.path.isfile(p) and os.path.getsize(p) > 0,
          "%d B" % (os.path.getsize(p) if os.path.isfile(p) else 0))
bp = read(os.path.join(VEN, "Android.bp"))
vmk = read(os.path.join(VEN, "juniper-vendor.mk"))
check("vendor Android.bp declares soong_namespace with device/vsmart/juniper + vendor/vsmart/juniper",
      "soong_namespace" in bp and '"device/vsmart/juniper"' in bp and '"vendor/vsmart/juniper"' in bp)
check("juniper-vendor.mk adds PRODUCT_SOONG_NAMESPACES += vendor/vsmart/juniper",
      "PRODUCT_SOONG_NAMESPACES += \\\n    vendor/vsmart/juniper" in vmk)
check("juniper-vendor.mk has PRODUCT_COPY_FILES for proprietary/vendor/...",
      "vendor/vsmart/juniper/proprietary/vendor/" in vmk)
check("juniper-vendor.mk is named for juniper (no xiaomi/ginkgo paths)",
      "xiaomi" not in vmk and "ginkgo" not in vmk)

for fn in ("extract-files.py", "setup-makefiles.py"):
    p = os.path.join(DEV, fn)
    check("device/vsmart/juniper/%s exists" % fn, os.path.isfile(p))

# ---------------------------------------------------------------------------
# 3. Product makefiles
# ---------------------------------------------------------------------------
ap = read(os.path.join(DEV, "AndroidProducts.mk"))
cj = read(os.path.join(DEV, "crdroid_juniper.mk"))
dm = read(os.path.join(DEV, "device.mk"))
dcm = read(os.path.join(DEV, "device-common.mk"))
check("AndroidProducts.mk lists crdroid_juniper.mk and lineage_juniper.mk",
      "$(LOCAL_DIR)/crdroid_juniper.mk" in ap and "$(LOCAL_DIR)/lineage_juniper.mk" in ap)
check("lineage_juniper.mk inherits crdroid_juniper.mk",
      "inherit-product, device/vsmart/juniper/crdroid_juniper.mk" in
      read(os.path.join(DEV, "lineage_juniper.mk")))
check("crdroid_juniper.mk: PRODUCT_NAME := crdroid_juniper", "PRODUCT_NAME := crdroid_juniper" in cj)
check("crdroid_juniper.mk: PRODUCT_DEVICE := juniper", "PRODUCT_DEVICE := juniper" in cj)
check("crdroid_juniper.mk: brand/manufacturer vsmart + model Joy 4",
      "PRODUCT_MANUFACTURER := vsmart" in cj and "PRODUCT_BRAND := vsmart" in cj and "PRODUCT_MODEL := Joy 4" in cj)
check("crdroid_juniper.mk: core_64_bit + full_base_telephony + common_full_phone + device.mk",
      all(s in cj for s in ("$(SRC_TARGET_DIR)/product/core_64_bit.mk",
                            "$(SRC_TARGET_DIR)/product/full_base_telephony.mk",
                            "vendor/lineage/config/common_full_phone.mk",
                            "device/vsmart/juniper/device.mk")))
# juniper-vendor.mk reachable through the inherit chain: crdroid -> device.mk -> juniper-vendor.mk
check("crdroid_juniper.mk -> device.mk -> vendor/vsmart/juniper/juniper-vendor.mk (inherit chain)",
      "inherit-product, vendor/vsmart/juniper/juniper-vendor.mk" in dm
      and "inherit-product, $(DEVICE_PATH)/device-common.mk" in dm)
check("device.mk: PRODUCT_USE_DYNAMIC_PARTITIONS := true", "PRODUCT_USE_DYNAMIC_PARTITIONS := true" in dm)
check("device.mk: PRODUCT_BUILD_SUPER_PARTITION := true", "PRODUCT_BUILD_SUPER_PARTITION := true" in dm)
check("device.mk: PRODUCT_SHIPPING_API_LEVEL := 29", "PRODUCT_SHIPPING_API_LEVEL := 29" in dm)
check("device.mk: A-only (no AB_OTA_UPDATER / no VIRTUAL_AB)",
      "AB_OTA_UPDATER" not in dm and "VIRTUAL_AB" not in dm and "AB_OTA_UPDATER := false" in read(os.path.join(DEV, "BoardConfig.mk")))
check("device.mk: RUS identity props (ro.product.name=juniper_rus, ro.csc.carrier=RUS, ru-RU, Europe/Moscow)",
      all(s in dm for s in ("ro.product.name=juniper_rus", "ro.csc.carrier=RUS",
                            "ro.product.locale=ru-RU", "persist.sys.timezone=Europe/Moscow")))
all_mk = active(cj + "\n" + dm + "\n" + dcm + "\n" + read(os.path.join(DEV, "BoardConfig.mk")) + "\n" + ap)
check("no ro.product.property_source_order in active mk lines", "property_source_order" not in all_mk)
check("product.prop has ro.vendor.qti.va_odm.support=1",
      "ro.vendor.qti.va_odm.support=1" in read(os.path.join(DEV, "product.prop")))
active_dcm = active(dcm)
check("device-common.mk active lines have no Xiaomi-only packages",
      not any(s in active_dcm for s in ("xiaomi-multihal", "fingerprint-service.xiaomi",
                                        "hardware/xiaomi", "libperfmgr-ext-xiaomi")))
check("device-common.mk does not copy frameworks permissions/audio xmls into /vendor (blob collision)",
      "frameworks/native/data/etc" not in active_dcm and "frameworks/av/services/audiopolicy/config" not in active_dcm)
check("device-common.mk active lines: no android.hardware.audio@7.0-impl / ipacm / drm-service.clearkey",
      not any(s in active_dcm for s in ("android.hardware.audio@7.0-impl", "    ipacm \\", "drm-service.clearkey")))
check("device-common.mk includes camera AIDL provider + camera.qcom",
      "android.hardware.camera.provider-service_32.lineage" in active_dcm and "camera.qcom" in active_dcm)
check("device-common.mk includes AIDL light + vibrator + health + thermal",
      all(s in active_dcm for s in ("android.hardware.light-service.lineage",
                                    "vendor.qti.hardware.vibrator.service",
                                    "android.hardware.health-service.qti",
                                    "android.hardware.thermal-service.qti")))
check("camera shim present (camera/Android.bp + camera.cpp)",
      os.path.isfile(os.path.join(DEV, "camera", "Android.bp")) and
      os.path.isfile(os.path.join(DEV, "camera", "camera.cpp")))
check("config.fs exists (TARGET_FS_CONFIG_GEN)", os.path.isfile(os.path.join(DEV, "config.fs")))
check("vendor.prop / system.prop exist and non-empty",
      os.path.getsize(os.path.join(DEV, "vendor.prop")) > 100 and
      os.path.getsize(os.path.join(DEV, "system.prop")) > 100)

# ---------------------------------------------------------------------------
# 4. BoardConfig.mk
# ---------------------------------------------------------------------------
bc = read(os.path.join(DEV, "BoardConfig.mk"))
twrp_bc = read(os.path.join(WS, "device_tree_juniper", "BoardConfig.mk"))


def mkval(text, var):
    m = re.search(r"^%s\s*:?=\s*(.*)$" % re.escape(var), text, re.M)
    return m.group(1).strip() if m else None


check("BoardConfig: TARGET_ARCH := arm64", mkval(bc, "TARGET_ARCH") == "arm64")
check("BoardConfig: TARGET_ARCH_VARIANT := armv8-a + TARGET_CPU_VARIANT := cortex-a73 (ref sm6125-common)",
      mkval(bc, "TARGET_ARCH_VARIANT") == "armv8-a" and mkval(bc, "TARGET_CPU_VARIANT") == "cortex-a73")
check("BoardConfig: TARGET_BOARD_PLATFORM := trinket", mkval(bc, "TARGET_BOARD_PLATFORM") == "trinket")
check("BoardConfig: TARGET_OTA_ASSERT_DEVICE = juniper,juniper_rus,juniper_open",
      mkval(bc, "TARGET_OTA_ASSERT_DEVICE") == "juniper,juniper_rus,juniper_open")

cmd = mkval(bc, "BOARD_KERNEL_CMDLINE")
stock_cmd = "console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 msm_rtb.filter=0x237 service_locator.enable=1 swiotlb=1 earlycon=msm_geni_serial,0x4a90000 loop.max_part=7 cgroup.memory=nokmem,nosocket buildvariant=user"
check("BoardConfig: BOARD_KERNEL_CMDLINE == stock 322-char string", cmd == stock_cmd,
      "len=%d (stock len=%d)" % (len(cmd or ""), len(stock_cmd)))
check("stock cmdline is a verbatim substring of the live /proc/cmdline dump",
      stock_cmd in read(os.path.join(WS, "device_tree_extracted", "partitions", "proc_cmdline.txt")))
check("BoardConfig: kernel cmdline matches the TWRP tree's stock cmdline",
      mkval(twrp_bc, "BOARD_KERNEL_CMDLINE") == cmd)
for var in ("BOARD_KERNEL_BASE", "BOARD_KERNEL_PAGESIZE", "BOARD_KERNEL_OFFSET",
            "BOARD_RAMDISK_OFFSET", "BOARD_KERNEL_TAGS_OFFSET", "BOARD_DTB_OFFSET",
            "BOARD_BOOTIMG_HEADER_VERSION"):
    check("BoardConfig: %s matches TWRP tree (%s)" % (var, mkval(twrp_bc, var)),
          mkval(bc, var) == mkval(twrp_bc, var))

check("BoardConfig: TARGET_PREBUILT_KERNEL -> $(DEVICE_PATH)/prebuilts/kernel/Image.gz",
      mkval(bc, "TARGET_PREBUILT_KERNEL") == "$(DEVICE_PATH)/prebuilts/kernel/Image.gz")
check("BoardConfig: prebuilts/kernel README documents Image.gz/dtbo/dtb",
      os.path.isfile(os.path.join(DEV, "prebuilts", "README.md")))

check("BoardConfig: BOARD_SUPER_PARTITION_SIZE 4831838208", mkval(bc, "BOARD_SUPER_PARTITION_SIZE") == "4831838208")
check("BoardConfig: BOARD_QTI_DYNAMIC_PARTITIONS_SIZE 4827643904", mkval(bc, "BOARD_QTI_DYNAMIC_PARTITIONS_SIZE") == "4827643904")
check("BoardConfig: dynamic partition list = system vendor product (no csc)",
      mkval(bc, "BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST") == "system vendor product")
for var, val in (("BOARD_SYSTEMIMAGE_PARTITION_SIZE", "1836347392"),
                 ("BOARD_PRODUCTIMAGE_PARTITION_SIZE", "945614848"),
                 ("BOARD_VENDORIMAGE_PARTITION_SIZE", "620224512"),
                 ("BOARD_BOOTIMAGE_PARTITION_SIZE", "67108864"),
                 ("BOARD_RECOVERYIMAGE_PARTITION_SIZE", "100663296"),
                 ("BOARD_DTBOIMG_PARTITION_SIZE", "25165824"),
                 ("BOARD_USERDATAIMAGE_PARTITION_SIZE", "57181810688")):
    check("BoardConfig: %s == %s" % (var, val), mkval(bc, var) == val)

# cross-check against the live lpdump (super_lp_metadata.txt)
lp = read(os.path.join(WS, "device_tree_extracted", "partitions", "super_lp_metadata.txt"))
check("super sizes cross-check vs stock super_lp_metadata.txt",
      "max_size=4827643904" in lp and "size_bytes=4831838208" in lp and
      "total_bytes=1836347392" in lp and "total_bytes=945614848" in lp and "total_bytes=620224512" in lp)

check("BoardConfig: TARGET_USES_PREBUILT_VENDOR_SEPOLICY := true (R3-06 Option B)",
      mkval(bc, "TARGET_USES_PREBUILT_VENDOR_SEPOLICY") == "true")
check("BoardConfig: SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS -> sepolicy/private",
      "SYSTEM_EXT_PRIVATE_SEPOLICY_DIRS += $(DEVICE_PATH)/sepolicy/private" in bc)
check("BoardConfig: PRODUCT_PRIVATE_SEPOLICY_DIRS -> sepolicy/product",
      "PRODUCT_PRIVATE_SEPOLICY_DIRS += $(DEVICE_PATH)/sepolicy/product" in bc)
check("BoardConfig: no BOARD_VENDOR_SEPOLICY_DIRS (Option B must not add vendor rules)",
      not re.search(r"^\s*BOARD_VENDOR_SEPOLICY_DIRS", bc, re.M))
check("BoardConfig: BOARD_AVB_ENABLE := false", mkval(bc, "BOARD_AVB_ENABLE") == "false")
check("BoardConfig: BOARD_USES_METADATA_PARTITION := true", mkval(bc, "BOARD_USES_METADATA_PARTITION") == "true")
check("BoardConfig: no DEVICE_MANIFEST_FILE/DEVICE_MATRIX_FILE (stock vendor VINTF blobs kept)",
      not re.search(r"^\s*(DEVICE_MANIFEST_FILE|DEVICE_MATRIX_FILE)\s*\+?=", bc, re.M))
check("BoardConfig: BOARD_VNDK_VERSION left unset pending R3-91 (commented)",
      mkval(bc, "BOARD_VNDK_VERSION") is None and "# BOARD_VNDK_VERSION := 29" in bc)
check("BoardConfig: includes vendor/vsmart/juniper/BoardConfigVendor.mk",
      "include vendor/vsmart/juniper/BoardConfigVendor.mk" in bc)

# ---------------------------------------------------------------------------
# 5. fstab.qcom
# ---------------------------------------------------------------------------
fs = read(os.path.join(DEV, "rootdir", "etc", "fstab.qcom"))
fsa = active(fs)
lines = [l for l in fs.splitlines() if l.strip() and not l.lstrip().startswith("#")]
check("fstab: has fileencryption=ice,wrappedkey on /data",
      any("/data" in l and "fileencryption=ice,wrappedkey" in l for l in lines))
check("fstab: active lines have NO metadata_encryption= and NO keydirectory= (R3-64)",
      "metadata_encryption" not in fsa and "keydirectory" not in fsa)
check("fstab: /data is f2fs with checkpoint=fs, reservedsize=128M, quota",
      any("/data" in l and "f2fs" in l and "checkpoint=fs" in l and "reservedsize=128M" in l and "quota" in l for l in lines))
check("fstab: system/product/vendor are logical + first_stage_mount",
      all(any(re.match(r"^%s\s+/%s\s" % (p, p), l) and "logical" in l and "first_stage_mount" in l
              for l in lines) for p in ("system", "product", "vendor")))
check("fstab: no csc entry (R3-50)", not any(re.match(r"^\s*csc\s", l) for l in lines))
check("fstab: no avb= / avb_keys= flags in active lines (BOARD_AVB_ENABLE false)", "avb=" not in fsa and "avb_keys" not in fsa)
check("fstab: /metadata first-stage with wrappedkey,formattable",
      any("/metadata" in l and "first_stage_mount" in l and "wrappedkey" in l and "formattable" in l for l in lines))
check("fstab: /mnt/vendor/persist present", any("/mnt/vendor/persist" in l for l in lines))
check("fstab: zram swap entry present", any("/dev/block/zram0" in l for l in lines))

rabp = read(os.path.join(DEV, "rootdir", "Android.bp"))
check("rootdir/Android.bp: prebuilt_etc fstab.qcom (vendor)", "fstab.qcom" in rabp and "vendor: true" in rabp)
check("rootdir/Android.bp: prebuilt_etc init.juniper.rc", "init.juniper.rc" in rabp)
check("rootdir/etc/init.juniper.rc exists", os.path.isfile(os.path.join(DEV, "rootdir", "etc", "init.juniper.rc")))
check("rootdir/etc/init.juniper.rc does not set property_source_order or csc",
      "property_source_order" not in read(os.path.join(DEV, "rootdir", "etc", "init.juniper.rc")))

# ---------------------------------------------------------------------------
# 6. sepolicy / prebuilts / misc
# ---------------------------------------------------------------------------
check("sepolicy/private + sepolicy/product dirs exist with README",
      os.path.isdir(os.path.join(DEV, "sepolicy", "private")) and
      os.path.isdir(os.path.join(DEV, "sepolicy", "product")) and
      os.path.isfile(os.path.join(DEV, "sepolicy", "README.md")))
check("overlay/README.md exists", os.path.isfile(os.path.join(DEV, "overlay", "README.md")))

# no xiaomi leftovers in the active build files
bad = []
for fn in ("AndroidProducts.mk", "crdroid_juniper.mk", "lineage_juniper.mk", "BoardConfig.mk",
           "device.mk", "device-common.mk", "vendor.prop", "system.prop", "product.prop",
           "config.fs", "rootdir/etc/fstab.qcom", "rootdir/etc/init.juniper.rc", "rootdir/Android.bp"):
    t = active(read(os.path.join(DEV, fn))).lower()
    for word in ("xiaomi", "ginkgo", "willow"):
        if word in t:
            bad.append("%s:%s" % (fn, word))
check("no active xiaomi/ginkgo/willow references in build files", not bad, "; ".join(bad[:4]))

# ---------------------------------------------------------------------------
# 7. Kernel prebuilt wiring, device Soong namespace, WLAN symlinks (R3-109)
# ---------------------------------------------------------------------------
# 7a. device/vsmart/juniper/Android.bp — vendor Android.bp imports this namespace
#     (Soong errors when an imported namespace does not exist).
dbp_path = os.path.join(DEV, "Android.bp")
check("device/vsmart/juniper/Android.bp exists (soong_namespace imported by vendor Android.bp)",
      os.path.isfile(dbp_path) and re.search(r"^\s*soong_namespace\s*\{", read(dbp_path), re.M) is not None)
dbp = active(read(dbp_path)) if os.path.isfile(dbp_path) else ""
check("device Android.bp: install_symlink firmware_wlan_mac.bin_symlink -> /mnt/vendor/persist/wlan_mac.bin",
      'name: "firmware_wlan_mac.bin_symlink"' in dbp and
      'installed_location: "firmware/wlan/qca_cld/wlan_mac.bin"' in dbp and
      'symlink_target: "/mnt/vendor/persist/wlan_mac.bin"' in dbp)
check("device Android.bp does not redefine firmware_WCNSS_qcom_cfg.ini_symlink (vendor-generated module covers it)",
      "firmware_WCNSS_qcom_cfg.ini_symlink" not in dbp)
check("device-common.mk active: one device symlink (firmware_wlan_mac.bin_symlink), WCNSS symlink left to vendor",
      "firmware_wlan_mac.bin_symlink" in active_dcm and
      "firmware_WCNSS_qcom_cfg.ini_symlink" not in active_dcm)
check("vendor Android.bp defines vendor_firmware_wlan_qca_cld_WCNSS_qcom_cfg_ini + grippower_info symlinks",
      'name: "vendor_firmware_wlan_qca_cld_WCNSS_qcom_cfg_ini"' in bp and
      'name: "vendor_firmware_wlan_qca_cld_grippower_info"' in bp)
check("juniper-vendor.mk PRODUCT_PACKAGES includes both vendor-generated wlan symlink modules",
      "vendor_firmware_wlan_qca_cld_WCNSS_qcom_cfg_ini \\" in vmk and
      "vendor_firmware_wlan_qca_cld_grippower_info \\" in vmk)
pf_text = read(pf) if os.path.isfile(pf) else ""
check("WCNSS_qcom_cfg.ini active in blob list with ;SYMLINK=vendor/firmware/wlan/qca_cld/WCNSS_qcom_cfg.ini",
      "vendor/etc/wifi/WCNSS_qcom_cfg.ini;SYMLINK=vendor/firmware/wlan/qca_cld/WCNSS_qcom_cfg.ini" in pf_text)
check("device-common.mk keeps the A16 AIDL wifi package list (wifi-service, hostapd, wpa_supplicant, libwifi-hal-*)",
      all(s in active_dcm for s in ("android.hardware.wifi-service", "hostapd",
                                     "libwifi-hal-ctrl", "libwifi-hal-qcom", "wpa_supplicant")))

# 7b. BoardConfig kernel prebuilt wiring (AOSP 16 board_config.mk + LOS 23.2 kernel.mk)
check("BoardConfig: BOARD_KERNEL_IMAGE_NAME == Image.gz", mkval(bc, "BOARD_KERNEL_IMAGE_NAME") == "Image.gz")
check("BoardConfig: BOARD_INCLUDE_DTB_IN_BOOTIMG := true", mkval(bc, "BOARD_INCLUDE_DTB_IN_BOOTIMG") == "true")
check("BoardConfig: BOARD_PREBUILT_DTBIMAGE_DIR -> $(DEVICE_PATH)/prebuilts/kernel/dtb",
      mkval(bc, "BOARD_PREBUILT_DTBIMAGE_DIR") == "$(DEVICE_PATH)/prebuilts/kernel/dtb")
check("BoardConfig: BOARD_PREBUILT_DTBOIMAGE -> $(DEVICE_PATH)/prebuilts/kernel/dtbo.img",
      mkval(bc, "BOARD_PREBUILT_DTBOIMAGE") == "$(DEVICE_PATH)/prebuilts/kernel/dtbo.img")
check("BoardConfig: BOARD_INCLUDE_RECOVERY_DTBO := true", mkval(bc, "BOARD_INCLUDE_RECOVERY_DTBO") == "true")
check("BoardConfig: BOARD_RAMDISK_USE_LZ4 := false", mkval(bc, "BOARD_RAMDISK_USE_LZ4") == "false")
check("BoardConfig: TARGET_KERNEL_SOURCE unset (prebuilt branch of kernel.mk)",
      mkval(bc, "TARGET_KERNEL_SOURCE") is None)
check("prebuilts/PREBUILTS.md + prebuilts/stage_prebuilts.sh exist",
      os.path.isfile(os.path.join(DEV, "prebuilts", "PREBUILTS.md")) and
      os.path.isfile(os.path.join(DEV, "prebuilts", "stage_prebuilts.sh")))

# 7c. artifacts: source files must match the hashes documented in PREBUILTS.md; staged
#     payloads (optional, created by stage_prebuilts.sh) must match when present.
K_IMG_SRC = os.path.join(WS, "agents_out", "_r3_103", "Image.gz")
K_IMG_SHA = "94e9d8dfaed9b9f8d6729048a55bae77c44c25ced33db33d8e068e6ee21f69da"
K_DTBO_SRC = os.path.join(WS, "device_tree_juniper", "prebuilt", "dtbo.img")
K_DTBO_SHA = "79b1fa6a6b89c9d962a331894612312fedc73d71130e4489997fbac28a8b4498"
K_DTBD_SRC = os.path.join(WS, "device_tree_juniper", "prebuilt", "dtb")
K_DTB_SHA = "1fd9acf560d9fcee2ec79fdd9f7c747b92d473e8a9fe65afffe61cb3d3eeacc8"


def dtb_concat_sha(d):
    names = sorted(f for f in os.listdir(d) if f.endswith(".dtb"))
    if len(names) != 9:
        return None
    h = hashlib.sha256()
    for n in names:
        with open(os.path.join(d, n), "rb") as f:
            h.update(f.read())
    return h.hexdigest()


check("kernel source agents_out/_r3_103/Image.gz == sha256 94e9d8df...",
      os.path.isfile(K_IMG_SRC) and sha256(K_IMG_SRC) == K_IMG_SHA)
check("dtbo source device_tree_juniper/prebuilt/dtbo.img == sha256 79b1fa6a...",
      os.path.isfile(K_DTBO_SRC) and sha256(K_DTBO_SRC) == K_DTBO_SHA)
check("dtb source device_tree_juniper/prebuilt/dtb/ = 9 stock DTBs, concat sha256 1fd9acf5...",
      os.path.isdir(K_DTBD_SRC) and dtb_concat_sha(K_DTBD_SRC) == K_DTB_SHA)

st_k = os.path.join(DEV, "prebuilts", "kernel")
st_img = os.path.join(st_k, "Image.gz")
st_dtbo = os.path.join(st_k, "dtbo.img")
st_dtb = os.path.join(st_k, "dtb")
check("staged Image.gz (if present) == R3-103 sha256",
      (not os.path.isfile(st_img)) or sha256(st_img) == K_IMG_SHA,
      "staged" if os.path.isfile(st_img) else "not staged")
check("staged dtbo.img (if present) == trimmed stock table sha256",
      (not os.path.isfile(st_dtbo)) or sha256(st_dtbo) == K_DTBO_SHA,
      "staged" if os.path.isfile(st_dtbo) else "not staged")
check("staged dtb/ (if present) = 00..08.dtb concat sha256 1fd9acf5...",
      (not (os.path.isdir(st_dtb) and any(f.endswith(".dtb") for f in os.listdir(st_dtb))))
      or dtb_concat_sha(st_dtb) == K_DTB_SHA,
      "staged" if os.path.isdir(st_dtb) else "not staged")

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
npass = sum(1 for _, ok, _ in results if ok)
nfail = len(results) - npass
print("\n=== %d checks, %d PASS, %d FAIL ===" % (len(results), npass, nfail))
sys.exit(0 if nfail == 0 else 1)
