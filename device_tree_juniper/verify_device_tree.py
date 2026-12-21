#!/usr/bin/env python3
"""verify_device_tree.py - offline validation of the Vsmart Joy 4 (juniper) TWRP device tree.

Usage:
    python verify_device_tree.py [--tree PATH] [--workspace PATH]

The script is read-only. It validates:
  * every required file of the device tree exists (makefiles, prebuilts, ramdisk
    files, decrypt blobs, README, this script)
  * prebuilt Image.gz / dtbo.img / dtb/00..08.dtb sizes and sha256 against the
    embedded expectations and, when present, against the source artifacts
    (root/firmware/boot_kernel.bin, refs/_dtb_split/, refs/_dtbo_trimmed.img,
    refs/_dtb.bin)
  * dtb count, names, order (concatenation == _dtb.bin) and FDT magic; blob 7
    is the trinket DTB
  * BoardConfig.mk parses cleanly, holds the values measured from the device,
    and every file/dir it references exists inside the device tree
  * recovery.fstab and twrp.flags parse, contain every required partition, and
    agree with each other and with the partition table dump
  * init scripts contain the required triggers/commands; the USB rc exists
    because TW_EXCLUDE_DEFAULT_USB_INIT is true
  * recovery decrypt blobs match the sha256 manifest generated from the local
    A5 OTA vendor image / root/device, are aarch64 ELFs, and their DT_NEEDED
    closure is satisfied (present locally or in TWRP's system libs)
  * root-level recovery.fstab / twrp.flags mirrors equal the canonical files

Exit status: 0 if every check PASSes, 1 otherwise.
"""

import argparse
import hashlib
import re
import struct
import sys
from pathlib import Path

# ---------------------------------------------------------------------------
# Embedded expectations (from refs/twrp_build_plan.md + device_tree_extracted)
# ---------------------------------------------------------------------------

KERNEL_SRC = "root/firmware/boot_kernel.bin"
KERNEL_SIZE = 11394799
KERNEL_SHA = "d5c73d254f0236f21d81117724fe5533738f1c1d76d4c881621b10c018ca8767"

DTBO_SRC = "refs/_dtbo_trimmed.img"
DTBO_SIZE = 117968
DTBO_SHA = "79b1fa6a6b89c9d962a331894612312fedc73d71130e4489997fbac28a8b4498"

DTB_SRC_DIR = "refs/_dtb_split"
DTB_CONCAT_SRC = "refs/_dtb.bin"
DTB_CONCAT_SIZE = 512494
DTB_CONCAT_SHA = "1fd9acf560d9fcee2ec79fdd9f7c747b92d473e8a9fe65afffe61cb3d3eeacc8"
EXPECTED_DTBS = [
    ("00.dtb", 54743, "b9157f69ca534ee022aeab18f00fc61b345c06372189af7cad1c7bf84ece04c1"),
    ("01.dtb", 33269, "073fb1995bc30c53d9db6f0a702b8c9e61a1bf626cea7e23f33a5d7a29db5c42"),
    ("02.dtb", 4065, "c870adec605c0109630d34f4f5207655c09bdb58f382278f5891587faa8955c6"),
    ("03.dtb", 46749, "75df380a33f37803e360c7c25f181ae57a4dacdd6e1e22061470edbef0f76b97"),
    ("04.dtb", 5306, "daac83fa3cf8e5ca0bc4a387cb830dd3021151197f9d60ea438c53ac546dd640"),
    ("05.dtb", 4753, "aef4a1c033c98c54dfc3dbe54d18c13babe7573eb6aa04862ee7af1070832151"),
    ("06.dtb", 27379, "1cb26c9a5b46ce04f4d750f2442770eca00cddf365df96cbe220640e338acc3a"),
    ("07.dtb", 336057, "360c8521c0e787e732586f335959dc1ee99960fa50b1d9af8e600ef797667142"),
    ("08.dtb", 173, "c3c97b718d3ad95bb97337cde512600530c0b31c550e203972b52371cdcfff38"),
]

BOARD_KERNEL_CMDLINE = (
    "console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0 "
    "androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 "
    "msm_rtb.filter=0x237 service_locator.enable=1 swiotlb=1 earlycon=msm_geni_serial,0x4a90000 "
    "loop.max_part=7 cgroup.memory=nokmem,nosocket buildvariant=user"
)
BOARD_MKBOOTIMG_ARGS = (
    "--ramdisk_offset $(BOARD_RAMDISK_OFFSET) --tags_offset $(BOARD_KERNEL_TAGS_OFFSET) "
    "--dtb_offset $(BOARD_DTB_OFFSET) --header_version $(BOARD_BOOTIMG_HEADER_VERSION)"
)

# BoardConfig.mk values that must match exactly (whitespace-normalized for lists)
BOARD_EXPECTED_GROUPS = {
    "BoardConfig: arch/platform values match device dump": {
        "TARGET_ARCH": "arm64",
        "TARGET_ARCH_VARIANT": "armv8-a",
        "TARGET_CPU_ABI": "arm64-v8a",
        "TARGET_CPU_VARIANT": "cortex-a73",
        "TARGET_2ND_ARCH": "arm",
        "TARGET_2ND_ARCH_VARIANT": "armv8-a",
        "TARGET_2ND_CPU_ABI": "armeabi-v7a",
        "TARGET_2ND_CPU_ABI2": "armeabi",
        "TARGET_2ND_CPU_VARIANT": "cortex-a73",
        "TARGET_USES_64_BIT_BINDER": "true",
        "TARGET_BOARD_PLATFORM": "trinket",
        "TARGET_BOOTLOADER_BOARD_NAME": "trinket",
        "BOARD_USES_QCOM_HARDWARE": "true",
        "TARGET_RECOVERY_QCOM_RTC_FIX": "true",
        "TARGET_OTA_ASSERT_DEVICE": "juniper,juniper_rus,juniper_open",
    },
    "BoardConfig: A-only flags (no A/B, separate recovery)": {
        "AB_OTA_UPDATER": "false",
        "TARGET_NO_RECOVERY": "false",
        "BOARD_USES_RECOVERY_AS_BOOT": "false",
    },
    "BoardConfig: partition sizes match by_name_sizes.txt": {
        "BOARD_FLASH_BLOCK_SIZE": "131072",
        "BOARD_BOOTIMAGE_PARTITION_SIZE": "67108864",
        "BOARD_RECOVERYIMAGE_PARTITION_SIZE": "100663296",
        "BOARD_DTBOIMG_PARTITION_SIZE": "25165824",
        "BOARD_METADATAIMAGE_PARTITION_SIZE": "16777216",
        "BOARD_CACHEIMAGE_PARTITION_SIZE": "536870912",
        "BOARD_USERDATAIMAGE_PARTITION_SIZE": "57181810688",
    },
    "BoardConfig: dynamic sizes match A5 super metadata": {
        "BOARD_SUPER_PARTITION_SIZE": "4831838208",
        "BOARD_SUPER_PARTITION_GROUPS": "qti_dynamic_partitions",
        "BOARD_QTI_DYNAMIC_PARTITIONS_SIZE": "4827643904",
        "BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST": "system vendor product csc",
        "BOARD_SYSTEMIMAGE_PARTITION_SIZE": "1836347392",
        "BOARD_PRODUCTIMAGE_PARTITION_SIZE": "945614848",
        "BOARD_VENDORIMAGE_PARTITION_SIZE": "620224512",
        "BOARD_CSCIMAGE_PARTITION_SIZE": "367349760",
    },
    "BoardConfig: filesystem flags": {
        "TARGET_USERIMAGES_USE_EXT4": "true",
        "TARGET_USERIMAGES_USE_F2FS": "true",
        "BOARD_USERDATAIMAGE_FILE_SYSTEM_TYPE": "f2fs",
        "BOARD_CACHEIMAGE_FILE_SYSTEM_TYPE": "ext4",
        "BOARD_SYSTEMIMAGE_FILE_SYSTEM_TYPE": "ext4",
        "BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE": "ext4",
        "BOARD_PRODUCTIMAGE_FILE_SYSTEM_TYPE": "ext4",
        "BOARD_CSCIMAGE_FILE_SYSTEM_TYPE": "ext4",
        "TARGET_COPY_OUT_VENDOR": "vendor",
        "TARGET_COPY_OUT_PRODUCT": "product",
        "BOARD_BUILD_SYSTEM_ROOT_IMAGE": "false",
        "TARGET_USES_MKE2FS": "true",
        "BOARD_SUPPRESS_SECURE_ERASE": "true",
    },
    "BoardConfig: kernel/boot header args match stock boot.img": {
        "TARGET_PREBUILT_KERNEL": "$(DEVICE_PATH)/prebuilt/Image.gz",
        "BOARD_KERNEL_IMAGE_NAME": "Image.gz",
        "BOARD_KERNEL_BASE": "0x00000000",
        "BOARD_KERNEL_PAGESIZE": "4096",
        "BOARD_KERNEL_OFFSET": "0x00008000",
        "BOARD_RAMDISK_OFFSET": "0x01000000",
        "BOARD_KERNEL_TAGS_OFFSET": "0x00000100",
        "BOARD_DTB_OFFSET": "0x01f00000",
        "BOARD_BOOTIMG_HEADER_VERSION": "2",
        "BOARD_KERNEL_CMDLINE": BOARD_KERNEL_CMDLINE,
        "BOARD_MKBOOTIMG_ARGS": BOARD_MKBOOTIMG_ARGS,
        "BOARD_INCLUDE_DTB_IN_BOOTIMG": "true",
        "BOARD_INCLUDE_RECOVERY_DTBO": "true",
        "BOARD_KERNEL_SEPARATED_DTBO": "true",
        "BOARD_RAMDISK_USE_LZ4": "false",
    },
    "BoardConfig: recovery/TWRP flags match plan": {
        "TARGET_RECOVERY_PIXEL_FORMAT": "RGBX_8888",
        "TARGET_RECOVERY_FSTAB": "$(DEVICE_PATH)/recovery/root/system/etc/recovery.fstab",
        "TARGET_RECOVERY_DEVICE_DIRS": "$(DEVICE_PATH)",
        "TW_THEME": "portrait_hdpi",
        "TW_DEVICE_VERSION": "1",
        "TW_BRIGHTNESS_PATH": '"/sys/class/backlight/panel0-backlight/brightness"',
        "TW_MAX_BRIGHTNESS": "255",
        "TW_DEFAULT_BRIGHTNESS": "200",
        "TW_FRAMERATE": "60",
        "TW_EXCLUDE_DEFAULT_USB_INIT": "true",
        "TW_USE_TOOLBOX": "true",
        "TW_EXCLUDE_APEX": "true",
        # R3-30/R3-59: TW_EXCLUDE_TWRPAPP was a no-op in TWRP 12.1 (apk always
        # shipped via TWRP_REQUIRED_MODULES) and was removed from BoardConfig;
        # TW_USE_LEGACY_BATTERY_SERVICES fixes the 1 Hz health@2.0 lookup
        # errors and the fake battery level.
        "TW_USE_LEGACY_BATTERY_SERVICES": "true",
        "TW_INCLUDE_NTFS_3G": "true",
        "TW_EXTRA_LANGUAGES": "true",
        "TW_DEFAULT_LANGUAGE": "en",
        "TW_SCREEN_BLANK_ON_BOOT": "true",
        "RECOVERY_SDCARD_ON_DATA": "true",
        "TW_INCLUDE_CRYPTO": "true",
        "TW_INCLUDE_CRYPTO_FBE": "true",
        "TW_INCLUDE_FBE_METADATA_DECRYPT": "true",
        "BOARD_USES_QCOM_FBE_DECRYPTION": "true",
        "BOARD_USES_METADATA_PARTITION": "true",
        "ALLOW_MISSING_DEPENDENCIES": "true",
    },
}

BOARD_FILE_KEYS = [
    "TARGET_PREBUILT_KERNEL",
    "BOARD_PREBUILT_DTBIMAGE_DIR",
    "BOARD_PREBUILT_DTBOIMAGE",
    "TARGET_RECOVERY_FSTAB",
    "TARGET_RECOVERY_DEVICE_DIRS",
]

# recovery.fstab required entries: mount point -> (src, fstype, required flag tokens)
FSTAB_REQUIRED = {
    "/system": ("system", "ext4", ["logical"]),
    "/product": ("product", "ext4", ["logical"]),
    "/vendor": ("vendor", "ext4", ["logical"]),
    "/csc": ("csc", "ext4", ["logical"]),
    "/cache": ("/dev/block/bootdevice/by-name/cache", "ext4", ["wait"]),
    "/metadata": ("/dev/block/bootdevice/by-name/metadata", "ext4", ["wrappedkey"]),
    "/data": ("/dev/block/bootdevice/by-name/userdata", "f2fs",
              ["fileencryption=ice", "wrappedkey", "reservedsize=128M", "quota", "checkpoint=fs"]),
    "/boot": ("/dev/block/bootdevice/by-name/boot", "emmc", []),
    "/recovery": ("/dev/block/bootdevice/by-name/recovery", "emmc", []),
    "/dtbo": ("/dev/block/bootdevice/by-name/dtbo", "emmc", []),
    "/vbmeta": ("/dev/block/bootdevice/by-name/vbmeta", "emmc", []),
    "/vbmeta_system": ("/dev/block/bootdevice/by-name/vbmeta_system", "emmc", []),
    "/misc": ("/dev/block/bootdevice/by-name/misc", "emmc", []),
    "/persist": ("/dev/block/bootdevice/by-name/persist", "ext4", []),
    "/modem": ("/dev/block/bootdevice/by-name/modem", "emmc", []),
    "/bluetooth": ("/dev/block/bootdevice/by-name/bluetooth", "emmc", []),
    "/vendor/firmware_mnt": ("/dev/block/bootdevice/by-name/modem", "vfat", ["mounttodecrypt"]),
    "/vendor/bt_firmware": ("/dev/block/bootdevice/by-name/bluetooth", "vfat", []),
    "/vendor/dsp": ("/dev/block/bootdevice/by-name/dsp", "ext4", []),
    "/sdcard1": ("/dev/block/mmcblk0p1", "auto", ["wait"]),
    "/usb-otg": ("/dev/block/sdg1", "auto", ["wait"]),
}

# twrp.flags required entries: mount point -> (device, alt device or None, required flag tokens)
TWRP_FLAGS_REQUIRED = {
    "/boot": ("/dev/block/bootdevice/by-name/boot", None, ["display=\"Boot\"", "backup=1", "flashimg=1"]),
    "/recovery": ("/dev/block/bootdevice/by-name/recovery", None, ["display=\"Recovery\"", "backup=1", "flashimg=1"]),
    "/dtbo": ("/dev/block/bootdevice/by-name/dtbo", None, ["display=\"Dtbo\"", "backup=1", "flashimg=1"]),
    "/vbmeta": ("/dev/block/bootdevice/by-name/vbmeta", None, ["display=\"VBMeta\"", "backup=1", "flashimg=1"]),
    "/system": ("/dev/block/bootdevice/by-name/system", None, ["display=\"System\"", "backup=1", "wipeingui", "flashimg=1"]),
    "/vendor": ("/dev/block/bootdevice/by-name/vendor", None, ["display=\"Vendor\"", "backup=1", "wipeingui", "flashimg=1"]),
    "/product": ("/dev/block/bootdevice/by-name/product", None, ["display=\"Product\"", "backup=1", "wipeingui", "flashimg=1"]),
    "/csc": ("/dev/block/bootdevice/by-name/csc", None, ["display=\"CSC\"", "backup=1", "wipeingui", "flashimg=1"]),
    "/metadata": ("/dev/block/bootdevice/by-name/metadata", None, ["wrappedkey", "wipeingui"]),
    "/data": ("/dev/block/bootdevice/by-name/userdata", None, ["fileencryption=ice", "wrappedkey", "display=\"Data\""]),
    "/cache": ("/dev/block/bootdevice/by-name/cache", None, ["display=\"Cache\"", "backup=1", "wipeingui"]),
    "/persist": ("/dev/block/bootdevice/by-name/persist", None, ["display=\"Persist\"", "backup=1"]),
    "/misc": ("/dev/block/bootdevice/by-name/misc", None, []),
    "/modem": ("/dev/block/bootdevice/by-name/modem", None, ["display=\"Modem\"", "backup=1", "flashimg=1"]),
    "/bluetooth": ("/dev/block/bootdevice/by-name/bluetooth", None, ["display=\"Bluetooth\"", "backup=1", "flashimg=1"]),
    "/sdcard1": ("/dev/block/mmcblk0p1", None, ["display=\"MicroSD\"", "storage", "wipeingui", "removable"]),
    "/usb-otg": ("/dev/block/sdg1", "/dev/block/sdg", ["removable", "storage", "display=\"USB OTG\""]),
}

# Decrypt blobs: relpath under recovery/root -> (size, sha256, root/device source or None)
BLOBS = {
    "system/bin/qseecomd": (19848, "af1b37d4710c45ba5e1191514f6e375d8d481d2c66e807fc8bd6c90a070f2adb", "qseecomd"),
    "system/bin/android.hardware.gatekeeper@1.0-service-qti": (11520, "c208528886a56b51b080bf6460e9271a4c076875639bb068060a2c99a10ccb2b", None),
    "system/bin/android.hardware.keymaster@4.0-service-qti": (11784, "5a7b3b0f461deef10efdad6dfb53b27054cb7fde21652dba1e13dde3600bea24", "android.hardware.keymaster@4.0-service-qti"),
    "system/bin/vendor.qti.hardware.qseecom@1.0-service": (11600, "d1208d6621ee2457bb533c81347055b6db85132c1f6efa2d650bac665b4bad76", "vendor.qti.hardware.qseecom@1.0-service"),
    "vendor/lib64/libGPreqcancel.so": (23768, "d9d20d43e14e4e0907393c541e2f713c328f3d79ea026a312ea391747148bc08", None),
    "vendor/lib64/libGPreqcancel_svc.so": (27792, "2e59a78f4924ff375d59cdf7fdded18d363a749ff81fcb82d663ffc8f368d480", None),
    "vendor/lib64/libQSEEComAPI.so": (35968, "5c4c2baf68c45eccab49d96f73d9d55b2df94f0dae17104467e9100f1f0ac4b1", "libQSEEComAPI.so"),
    "vendor/lib64/libStDrvInt.so": (15336, "60b4d0ed0813eeaa85aec1cb958872c4b574c37e5b72e571859702b7435ff4f5", None),
    "vendor/lib64/libdiag.so": (186968, "0146b112644789738f13249c5de8733b792140ba5c29b584f77bea7dc8981544", None),
    "vendor/lib64/libdrmfs.so": (36472, "b76372e448381881bb5dcd3a236d81ec2d959afe4e2a096be21ae2b677146b0c", None),
    "vendor/lib64/libdrmtime.so": (19464, "8746ce319d075af082fb751fa6060325d937514237672f6d5fe021e74e720b8a", None),
    "vendor/lib64/libkeymasterdeviceutils.so": (19536, "68054a35b96f0cc84d7e756daee5892fb2e5891f1e9d963707ca11790ed78f12", "libkeymasterdeviceutils.so"),
    "vendor/lib64/libkeymasterprovision.so": (32272, "c277a9d1a0caa801fb27357342b2056a32e873cdfe348290a2e12596a760c154", None),
    "vendor/lib64/libkeymasterutils.so": (42696, "6467856ec023cbb220f4cc778a92ef3525ad3455b3f9ed0c090a0a8745073fb6", "libkeymasterutils.so"),
    "vendor/lib64/libqisl.so": (23944, "245ebee6993398ed4d51ffe1739b1440d8ed0ee3f916fabdae883e3e477611b7", None),
    "vendor/lib64/libqtikeymaster4.so": (96000, "2c9efdc6a0c3d80be8a0513b8a592774ab79a79432c6db1ef11c56a02571aba0", "libqtikeymaster4.so"),
    "vendor/lib64/librpmb.so": (36456, "7c7aefeb71de9f8a74c12eddee6b09f0279ddf2d56739cd9d00666cf73d98316", None),
    "vendor/lib64/libsecureui.so": (33192, "a3923b3e379de7865903f8e0412a6ca0a80394b1ee7c6925e951fbed921ad56f", None),
    "vendor/lib64/libsecureui_svcsock.so": (38440, "1ae9a1bf78d464df1c2e3fe50f6b87fd6f77d16ec0e58d2e56bd3ee5ae756747", None),
    "vendor/lib64/libssd.so": (15320, "f3d5dd11aeb4a35c887753688ccc82d83213f23d55039f546fa08dc1e2c3086e", None),
    "vendor/lib64/libtime_genoff.so": (15152, "be42c2676025fad859720fe01de0c7db63376305a1d9d57e657f6a327733d5ea", None),
    "vendor/lib64/vendor.display.config@1.0.so": (135968, "8f7bcc32e029898270a2b3741eaf3e88c1672a83e817295114256feb4e839e7f", None),
    "vendor/lib64/vendor.qti.hardware.qseecom@1.0.so": (127064, "41c72ae25ae12ccd9ca8bacbbe2aea06c638d2d35c0064454f3587fc0dbea5e1", "vendor.qti.hardware.qseecom@1.0.so"),
    "vendor/lib64/vendor.qti.hardware.tui_comm@1.0.so": (143696, "593763a6d0fd70165360d385ad4cfbad908458e45da94698ded3454ad35ffb8c", None),
    "vendor/lib64/hw/android.hardware.gatekeeper@1.0-impl-qti.so": (29024, "c993d440c510cfd4aa4dc09a2953aeed4f8f0f3375281cb5a3c83a47fd8fec56", None),
}

# Libraries expected to come from the TWRP recovery system image (not from vendor)
TWRP_PROVIDED_LIBS = {
    "android.hardware.gatekeeper@1.0.so",
    "android.hardware.keymaster@4.0.so",
    "android.hidl.allocator@1.0.so",
    "android.hidl.memory@1.0.so",
    "libbase.so",
    "libbinder.so",
    "libc++.so",
    "libc.so",
    "libcrypto.so",
    "libcutils.so",
    "libdl.so",
    "libhardware.so",
    "libhidlbase.so",
    "libhidlmemory.so",
    "libhidltransport.so",
    "libhwbinder.so",
    "libion.so",
    "liblog.so",
    "libm.so",
    "libutils.so",
    "libxml2.so",
    "libz.so",
}

REQUIRED_FILES = [
    "Android.mk",
    "AndroidProducts.mk",
    "BoardConfig.mk",
    "device.mk",
    "twrp_juniper.mk",
    "prebuilt/Image.gz",
    "prebuilt/dtbo.img",
] + ["prebuilt/dtb/%s" % n for n, _, _ in EXPECTED_DTBS] + [
    "recovery/root/init.recovery.qcom.rc",
    "recovery/root/init.recovery.usb.rc",
    "recovery/root/system/etc/twrp.flags",
    "recovery/root/system/etc/recovery.fstab",
    "recovery/root/system/etc/vintf/manifest.xml",
    "recovery/root/vendor/etc/vintf/manifest.xml",
    "recovery.fstab",
    "twrp.flags",
    "README_BUILD.md",
    "verify_device_tree.py",
] + ["recovery/root/" + p for p in BLOBS]

RESULT = []


def add(section, check, ok, detail=""):
    RESULT.append((section, check, bool(ok), str(detail)))


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def text_of(path):
    return Path(path).read_text(encoding="utf-8", errors="replace")


def read_mk(path):
    """Parse simple Makefile VAR := value assignments (incl. +=)."""
    values = {}
    for raw in text_of(path).splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        line = line.split("#", 1)[0].strip()
        m = re.match(r"^([A-Za-z0-9_]+)\s*(\+=|:=|\?=|=)\s*(.*)$", line)
        if not m:
            continue
        name, op, val = m.group(1), m.group(2), m.group(3).strip()
        if op == "+=" and values.get(name):
            values[name] = values[name] + " " + val
        else:
            values[name] = val
    return values


def norm_ws(s):
    return re.sub(r"\s+", " ", s.strip())


def resolve_device_path(value, tree):
    """Resolve $(DEVICE_PATH)/... values to paths inside the device tree."""
    v = value.replace("$(DEVICE_PATH)", "device/vsmart/juniper").replace("$(LOCAL_PATH)", "device/vsmart/juniper")
    out = []
    # Split on whitespace but keep $(...) tokens with spaces intact (none expected here)
    for tok in v.split():
        tok = tok.strip().strip('"')
        if tok.startswith("device/vsmart/juniper/"):
            out.append(tree / tok[len("device/vsmart/juniper/"):])
        elif tok == "device/vsmart/juniper":
            out.append(tree)
        elif tok.startswith("$("):
            out.append(None)  # unresolved make variable: ignore
        else:
            out.append(Path(tok))
    return out


def parse_twrp_flags(path):
    entries = {}
    for lineno, raw in enumerate(text_of(path).splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        # Tokenize on whitespace but keep quoted spans (display="USB OTG") intact
        toks = re.findall(r'(?:[^\s"]|"[^"]*")+', line)
        if len(toks) < 3:
            entries.setdefault("__bad__", []).append("line %d: %s" % (lineno, line))
            continue
        mp, fstype, dev = toks[0], toks[1], toks[2]
        alt, flags, extra = None, "", []
        for tok in toks[3:]:
            if tok.startswith("/"):
                if alt is None:
                    alt = tok
                else:
                    extra.append(tok)
            elif tok.startswith("flags="):
                flags = tok[len("flags="):]
            else:
                extra.append(tok)
        entries[mp] = {"fstype": fstype, "dev": dev, "alt": alt, "flags": flags, "line": line, "extra": extra}
        # R3-30 P1-B: the 4th positional column is captured with trailing text by
        # TWRP's pre-scan; the supported syntax is the altdevice= flag token.
        for tok in re.split(r";", flags):
            if tok.startswith("altdevice=") and alt is None:
                entries[mp]["alt"] = tok[len("altdevice="):]
    return entries


def parse_fstab(path):
    entries = {}
    for lineno, raw in enumerate(text_of(path).splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        toks = line.split()
        if len(toks) != 5:
            entries.setdefault("__bad__", []).append("line %d: %d columns: %s" % (lineno, len(toks), line))
            continue
        src, mp, fstype, mnt_flags, flags = toks
        entries[mp] = {"src": src, "fstype": fstype, "mnt_flags": mnt_flags,
                       "flags": flags, "flag_tokens": flags.split(","), "line": line}
        if mp in entries and mp != "__bad__":
            pass
    return entries


def elf_info(path):
    """Return (machine, needed list, interpreter) for a 64-bit LE ELF, or None."""
    data = Path(path).read_bytes()
    if len(data) < 64 or data[:4] != b"\x7fELF":
        return None
    if data[4] != 2 or data[5] != 1:
        return None
    e_type, e_machine = struct.unpack_from("<HH", data, 16)
    e_phoff = struct.unpack_from("<Q", data, 32)[0]
    e_phentsize = struct.unpack_from("<H", data, 54)[0]
    e_phnum = struct.unpack_from("<H", data, 56)[0]
    loads, dyn, interp = [], None, None
    for i in range(e_phnum):
        off = e_phoff + i * e_phentsize
        if off + 56 > len(data):
            break
        p_type, _p_flags, p_offset, p_vaddr, _p_paddr, p_filesz, _p_memsz, _p_align = \
            struct.unpack_from("<IIQQQQQQ", data, off)
        if p_type == 1:
            loads.append((p_vaddr, p_offset, p_filesz))
        elif p_type == 2:
            dyn = (p_offset, p_filesz)
        elif p_type == 3:
            interp = data[p_offset:p_offset + p_filesz].rstrip(b"\x00").decode("ascii", "replace")
    needed = []
    if dyn:
        tags = []
        for o in range(dyn[0], dyn[0] + dyn[1], 16):
            if o + 16 > len(data):
                break
            t, v = struct.unpack_from("<qQ", data, o)
            if t == 0:
                break
            tags.append((t, v))

        def v2o(v):
            for va, po, fs in loads:
                if va <= v < va + fs:
                    return po + (v - va)
            return None

        strtab = None
        for t, v in tags:
            if t == 5:
                strtab = v2o(v)
        if strtab is not None:
            for t, v in tags:
                if t == 1:
                    end = data.find(b"\x00", strtab + v)
                    if end > 0:
                        needed.append(data[strtab + v:end].decode("ascii", "replace"))
    return e_machine, needed, interp


# ---------------------------------------------------------------------------
# Checks
# ---------------------------------------------------------------------------

def check_files(tree):
    missing = [p for p in REQUIRED_FILES if not (tree / p).is_file()]
    add("files", "all required tree files exist (%d)" % len(REQUIRED_FILES), not missing,
        "ok" if not missing else "missing: " + ", ".join(missing[:6]))
    unexpected_dtb = sorted(p.name for p in (tree / "prebuilt/dtb").glob("*")
                            if p.name not in [n for n, _, _ in EXPECTED_DTBS]) if (tree / "prebuilt/dtb").is_dir() else []
    add("files", "no unexpected files in prebuilt/dtb", not unexpected_dtb,
        "9 dtbs" if not unexpected_dtb else "extra: " + ", ".join(unexpected_dtb))
    leftovers = [p.name for p in tree.iterdir() if p.name.startswith(".staging") or p.name.endswith(".tmp")]
    add("files", "no staging/temp leftovers", not leftovers,
        "clean" if not leftovers else ", ".join(leftovers))
    readme = tree / "README_BUILD.md"
    ok_readme = readme.is_file() and readme.stat().st_size > 500
    add("files", "README_BUILD.md present and non-trivial", ok_readme,
        "%d bytes" % readme.stat().st_size if readme.is_file() else "missing")


def check_prebuilts(tree, ws):
    # Kernel
    k = tree / "prebuilt/Image.gz"
    if k.is_file():
        size = k.stat().st_size
        digest = sha256_file(k)
        src = ws / KERNEL_SRC
        src_ok = True
        src_detail = "source absent; embedded hash only"
        if src.is_file():
            src_ok = (src.stat().st_size == size and sha256_file(src) == digest)
            src_detail = "== " + KERNEL_SRC
        add("prebuilt", "Image.gz size == 11394799", size == KERNEL_SIZE, str(size))
        add("prebuilt", "Image.gz sha256 == stock boot_kernel.bin", digest == KERNEL_SHA, digest[:16] + "...")
        add("prebuilt", "Image.gz matches source artifact", src_ok and digest == KERNEL_SHA, src_detail)
        add("prebuilt", "Image.gz starts with gzip magic 1f 8b 08",
            k.read_bytes()[:3] == b"\x1f\x8b\x08", k.read_bytes()[:3].hex())
    else:
        add("prebuilt", "Image.gz exists", False, "missing")

    # dtbo
    d = tree / "prebuilt/dtbo.img"
    if d.is_file():
        size = d.stat().st_size
        digest = sha256_file(d)
        src = ws / DTBO_SRC
        src_ok = True
        src_detail = "source absent; embedded hash only"
        if src.is_file():
            src_ok = (src.stat().st_size == size and sha256_file(src) == digest)
            src_detail = "== " + DTBO_SRC
        add("prebuilt", "dtbo.img size == 117968", size == DTBO_SIZE, str(size))
        add("prebuilt", "dtbo.img sha256 == _dtbo_trimmed.img", digest == DTBO_SHA, digest[:16] + "...")
        add("prebuilt", "dtbo.img matches source artifact", src_ok and digest == DTBO_SHA, src_detail)
    else:
        add("prebuilt", "dtbo.img exists", False, "missing")

    # dtbs
    dtb_dir = tree / "prebuilt/dtb"
    present = sorted(p.name for p in dtb_dir.glob("*.dtb")) if dtb_dir.is_dir() else []
    expected_names = [n for n, _, _ in EXPECTED_DTBS]
    add("prebuilt", "dtb count == 9 with names 00.dtb..08.dtb", present == expected_names,
        "%d present" % len(present))
    per_ok, per_detail = True, []
    for name, size, digest in EXPECTED_DTBS:
        p = dtb_dir / name
        if not p.is_file():
            per_ok = False
            per_detail.append(name + ": missing")
            continue
        data = p.read_bytes()
        if len(data) != size or hashlib.sha256(data).hexdigest() != digest:
            per_ok = False
            per_detail.append("%s: size/hash mismatch" % name)
        elif data[:4] != b"\xd0\x0d\xfe\xed":
            per_ok = False
            per_detail.append("%s: bad FDT magic" % name)
    add("prebuilt", "dtb sizes/sha256/FDT magic (each of 9)", per_ok,
        "all 9 match manifest" if per_ok else "; ".join(per_detail[:4]))

    src_dir = ws / DTB_SRC_DIR
    if src_dir.is_dir():
        src_ok, src_detail = True, []
        for name, _, digest in EXPECTED_DTBS:
            sp = src_dir / name
            tp = dtb_dir / name
            if not sp.is_file():
                src_ok = False
                src_detail.append("source missing " + name)
            elif not tp.is_file() or sha256_file(sp) != sha256_file(tp):
                src_ok = False
                src_detail.append(name + " differs from source")
        add("prebuilt", "dtb/00..08.dtb byte-identical to refs/_dtb_split", src_ok,
            "9/9 identical" if src_ok else "; ".join(src_detail[:4]))
    else:
        add("prebuilt", "dtb/00..08.dtb byte-identical to refs/_dtb_split", True,
            "source absent; embedded hashes only")

    # concat == _dtb.bin
    h = hashlib.sha256()
    total = 0
    for name in expected_names:
        p = dtb_dir / name
        if p.is_file():
            data = p.read_bytes()
            h.update(data)
            total += len(data)
    concat_sha = h.hexdigest()
    add("prebuilt", "concatenated dtb == _dtb.bin (size/sha/order)",
        total == DTB_CONCAT_SIZE and concat_sha == DTB_CONCAT_SHA,
        "%d B %s" % (total, concat_sha[:16] + "..."))
    blob7 = dtb_dir / "07.dtb"
    if blob7.is_file():
        data = blob7.read_bytes()
        add("prebuilt", "07.dtb is the trinket DTB (qcom,trinket)",
            b"qcom,trinket" in data and len(data) == 336057,
            "%d B" % len(data))
    concat_src = ws / DTB_CONCAT_SRC
    if concat_src.is_file():
        add("prebuilt", "concatenated dtb == refs/_dtb.bin file",
            concat_src.read_bytes() == b"".join((dtb_dir / n).read_bytes() for n in expected_names if (dtb_dir / n).is_file()),
            "byte-identical")


def check_boardconfig(tree):
    bc_path = tree / "BoardConfig.mk"
    bc = read_mk(bc_path)
    add("BoardConfig", "DEVICE_PATH == device/vsmart/juniper", bc.get("DEVICE_PATH") == "device/vsmart/juniper",
        bc.get("DEVICE_PATH", "missing"))
    for group, expected in BOARD_EXPECTED_GROUPS.items():
        bad = []
        for key, want in expected.items():
            got = bc.get(key)
            if got is None:
                bad.append(key + " missing")
            elif norm_ws(got) != norm_ws(want):
                bad.append("%s=%r" % (key, got[:60]))
        add("BoardConfig", group, not bad, "ok" if not bad else "; ".join(bad[:3]))

    # Dynamic size arithmetic
    try:
        sys_sz = int(bc["BOARD_SYSTEMIMAGE_PARTITION_SIZE"])
        prod_sz = int(bc["BOARD_PRODUCTIMAGE_PARTITION_SIZE"])
        ven_sz = int(bc["BOARD_VENDORIMAGE_PARTITION_SIZE"])
        csc_sz = int(bc["BOARD_CSCIMAGE_PARTITION_SIZE"])
        grp = int(bc["BOARD_QTI_DYNAMIC_PARTITIONS_SIZE"])
        sup = int(bc["BOARD_SUPER_PARTITION_SIZE"])
        total = sys_sz + prod_sz + ven_sz + csc_sz
        ok = total <= grp < sup and (sup - grp) == 4194304
        add("BoardConfig", "dynamic partition sum fits group/super", ok,
            "sum=%d group=%d super=%d" % (total, grp, sup))
    except (KeyError, ValueError) as exc:
        add("BoardConfig", "dynamic partition sum fits group/super", False, "parse error: %s" % exc)

    # Referenced files/dirs exist
    missing = []
    for key in BOARD_FILE_KEYS:
        val = bc.get(key)
        if not val:
            missing.append(key + " missing")
            continue
        for resolved in resolve_device_path(val, tree):
            if resolved is None:
                continue
            if not resolved.exists():
                missing.append("%s -> %s" % (key, resolved.name))
    add("BoardConfig", "all referenced prebuilt/fstab/dir paths exist", not missing,
        "5 refs resolved" if not missing else "; ".join(missing[:4]))
    dtb_dir_val = bc.get("BOARD_PREBUILT_DTBIMAGE_DIR", "")
    resolved_dirs = resolve_device_path(dtb_dir_val, tree) if dtb_dir_val else []
    dtb_ref_ok = bool(resolved_dirs) and resolved_dirs[0] is not None and resolved_dirs[0].is_dir() and \
        sorted(p.name for p in resolved_dirs[0].glob("*.dtb")) == [n for n, _, _ in EXPECTED_DTBS]
    add("BoardConfig", "BOARD_PREBUILT_DTBIMAGE_DIR holds 9 ordered dtbs", dtb_ref_ok, dtb_dir_val)


def check_makefiles(tree):
    ap = text_of(tree / "AndroidProducts.mk")
    add("makefiles", "AndroidProducts.mk -> twrp_juniper.mk + lunch twrp_juniper-eng",
        "twrp_juniper.mk" in ap and "twrp_juniper-eng" in ap, "ok")
    tj = text_of(tree / "twrp_juniper.mk")
    needed = [
        "$(SRC_TARGET_DIR)/product/base.mk",
        "$(SRC_TARGET_DIR)/product/core_64_bit.mk",
        "vendor/twrp/config/common.mk",
        "device/vsmart/juniper/device.mk",
        "PRODUCT_DEVICE := juniper",
        "PRODUCT_NAME := twrp_juniper",
        "PRODUCT_BRAND := vsmart",
        "PRODUCT_MODEL := Joy 4",
        "PRODUCT_MANUFACTURER := vsmart",
    ]
    bad = [n for n in needed if n not in tj]
    add("makefiles", "twrp_juniper.mk inherits base/64-bit/TWRP/device.mk", not bad,
        "ok" if not bad else "missing: " + ", ".join(bad[:3]))
    dmk_full = text_of(tree / "device.mk")
    dmk = "\n".join(l.split("#", 1)[0] for l in dmk_full.splitlines())
    bad = []
    if "PRODUCT_SHIPPING_API_LEVEL := 29" not in dmk:
        bad.append("shipping API 29")
    if "PRODUCT_USE_DYNAMIC_PARTITIONS := true" not in dmk:
        bad.append("PRODUCT_USE_DYNAMIC_PARTITIONS")
    if "qcom_decrypt" not in dmk or "qcom_decrypt_fbe" not in dmk:
        bad.append("qcom_decrypt packages")
    if not re.search(r"(?m)^\s*libion(?:\s*\\)?\s*$", dmk):
        bad.append("libion package (qseecomd DT_NEEDED)")
    if not re.search(r"(?m)^\s*libion\.recovery(?:\s*\\)?\s*$", dmk):
        bad.append("libion.recovery package (recovery ramdisk variant)")
    if "PRODUCT_RETROFIT_DYNAMIC_PARTITIONS" in dmk:
        bad.append("retrofit set (forbidden)")
    add("makefiles", "device.mk: API 29, dynamic partitions, qcom_decrypt(_fbe), libion(.recovery)", not bad,
        "ok" if not bad else "; ".join(bad))
    amk = text_of(tree / "Android.mk")
    ok = "all-makefiles-under" in amk and "TARGET_DEVICE),juniper" in amk
    add("makefiles", "Android.mk includes sub-makefiles for juniper", ok, "ok" if ok else "pattern missing")


def bc_dynamic_list(tree):
    p = tree / "BoardConfig.mk"
    if not p.is_file():
        return []
    return read_mk(p).get("BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST", "").split()


def check_fstabs(tree, ws):
    fstab_path = tree / "recovery/root/system/etc/recovery.fstab"
    flags_path = tree / "recovery/root/system/etc/twrp.flags"
    fstab = parse_fstab(fstab_path)
    twrp = parse_twrp_flags(flags_path)

    add("fstab", "recovery.fstab: all lines are 5-column v2 entries",
        "__bad__" not in fstab, "ok" if "__bad__" not in fstab else "; ".join(fstab["__bad__"][:3]))
    bad = []
    for mp, (src, fstype, req_flags) in FSTAB_REQUIRED.items():
        e = fstab.get(mp)
        if not e:
            bad.append(mp + " missing")
            continue
        if e["src"] != src:
            bad.append("%s src=%s" % (mp, e["src"]))
        if e["fstype"] != fstype:
            bad.append("%s fs=%s" % (mp, e["fstype"]))
        for rf in req_flags:
            if rf not in e["flag_tokens"]:
                bad.append("%s lacks %s" % (mp, rf))
    add("fstab", "recovery.fstab: all %d required partitions/fields" % len(FSTAB_REQUIRED), not bad,
        "ok" if not bad else "; ".join(bad[:4]))

    add("fstab", "twrp.flags: parsed %d entries, no malformed lines" % len(twrp),
        "__bad__" not in twrp and len(twrp) == len(TWRP_FLAGS_REQUIRED),
        "ok" if "__bad__" not in twrp else "; ".join(twrp["__bad__"][:3]))
    bad = []
    for mp, (dev, alt, req_flags) in TWRP_FLAGS_REQUIRED.items():
        e = twrp.get(mp)
        if not e:
            bad.append(mp + " missing")
            continue
        if e["dev"] != dev:
            bad.append("%s dev=%s" % (mp, e["dev"]))
        if alt is not None and e["alt"] != alt:
            bad.append("%s alt=%s" % (mp, e["alt"]))
        fl = e["flags"].split(";")
        for rf in req_flags:
            if rf not in fl:
                bad.append("%s lacks %s" % (mp, rf))
    add("fstab", "twrp.flags: all %d required partitions/devices/flags" % len(TWRP_FLAGS_REQUIRED), not bad,
        "ok" if not bad else "; ".join(bad[:4]))
    slot_hits = [mp for mp, e in twrp.items() if mp != "__bad__" and "slotselect" in e["line"].split()]
    add("fstab", "twrp.flags: no slotselect on any partition (A-only)", not slot_hits,
        "absent" if not slot_hits else ", ".join(slot_hits))

    # Cross-check shared mount points and by-name references
    bad = []
    for mp, fe in fstab.items():
        if mp in twrp and not fe["src"].startswith("/dev/block/"):
            continue  # logical entries use super names
        if mp in twrp and fe["src"] != twrp[mp]["dev"]:
            bad.append("%s: fstab=%s twrp.flags=%s" % (mp, fe["src"], twrp[mp]["dev"]))
    add("fstab", "recovery.fstab and twrp.flags agree on block devices", not bad,
        "ok" if not bad else "; ".join(bad[:3]))

    by_names = set()
    for path in (fstab_path, flags_path):
        for m in re.finditer(r"/dev/block/bootdevice/by-name/([A-Za-z0-9_]+)", text_of(path)):
            by_names.add(m.group(1))
    table = ws / "device_tree_extracted/partitions/by_name_sizes.txt"
    if table.is_file():
        known = set()
        for line in text_of(table).splitlines():
            parts = line.split()
            if parts:
                known.add(parts[0])
        # system/vendor/product/csc are logical partitions inside super (no by-name node)
        dynamic = set(bc_dynamic_list(tree))
        unknown = sorted(n for n in by_names if n not in known and n not in dynamic)
        physical = sorted(n for n in by_names if n in known)
        add("fstab", "all by-name devices exist in device partition table", not unknown,
            "%d physical + %d logical names verified" % (len(physical), len(by_names & dynamic))
            if not unknown else "unknown: " + ", ".join(unknown))
    else:
        add("fstab", "all by-name devices exist in device partition table", True,
            "partition dump absent; skipped")

    # mirrors
    for name, mirror in (("recovery.fstab", tree / "recovery.fstab"), ("twrp.flags", tree / "twrp.flags")):
        canon = tree / "recovery/root/system/etc" / name
        ok = mirror.is_file() and canon.is_file() and mirror.read_bytes() == canon.read_bytes()
        add("fstab", "root mirror %s == canonical recovery/root/system/etc/%s" % (name, name), ok,
            "identical" if ok else "differs/missing")


def check_init(tree, bc):
    q = text_of(tree / "recovery/root/init.recovery.qcom.rc")
    q_lines = [l.strip() for l in q.splitlines() if l.strip() and not l.strip().startswith("#")]
    q_ok = (
        "import /init.recovery.qcom_decrypt.rc" in q_lines
        and "write /sys/class/backlight/panel0-backlight/brightness 200" in q_lines
        and "wait /dev/block/platform/soc/${ro.boot.bootdevice}" in q_lines
        and "symlink /dev/block/platform/soc/${ro.boot.bootdevice} /dev/block/bootdevice" in q_lines
        and "setprop sys.usb.controller 4e00000.dwc3" in q_lines
        and "setprop sys.usb.config adb" in q_lines
    )
    add("init", "init.recovery.qcom.rc: decrypt import, backlight, bootdevice, USB", q_ok,
        "6/6 directives present" if q_ok else "directive(s) missing")

    u = text_of(tree / "recovery/root/init.recovery.usb.rc")
    u_lines = [l.strip() for l in u.splitlines() if l.strip() and not l.strip().startswith("#")]
    u_ok = (
        "setprop sys.usb.configfs 0" in u_lines
        and "setprop sys.usb.configfs 1" in u_lines
        and "setprop sys.usb.controller 4e00000.dwc3" in u_lines
        and "mount configfs none /config" in u_lines
        and "mkdir /config/usb_gadget/g1/functions/mtp.gs0" in u_lines
        and "mkdir /config/usb_gadget/g1/functions/ffs.adb" in u_lines
        and "mkdir /config/usb_gadget/g1/functions/mass_storage.0" in u_lines
        and "mount functionfs adb /dev/usb-ffs/adb uid=2000,gid=1000,rmode=0770,fmode=0660" in u_lines
        and "write /config/usb_gadget/g1/UDC ${sys.usb.controller}" in u_lines
    )
    triggers = [l for l in u_lines if l.startswith("on property:")]
    trig_ok = all(any(key in t for t in triggers) for key in (
        "sys.usb.config=adb", "sys.usb.config=mtp,adb", "sys.usb.config=sideload",
        "sys.usb.config=fastboot", "sys.usb.config=none"))
    add("init", "init.recovery.usb.rc: configfs gadget (g1, mtp.gs0, ffs.adb, UDC)", u_ok,
        "9/9 directives present" if u_ok else "directive(s) missing")
    add("init", "init.recovery.usb.rc: adb/mtp/sideload/fastboot/none triggers", trig_ok,
        "%d property triggers" % len(triggers))
    # consistency: TW_EXCLUDE_DEFAULT_USB_INIT requires our own usb rc carrying configfs
    consistent = bc.get("TW_EXCLUDE_DEFAULT_USB_INIT") == "true" and u_ok and trig_ok
    add("init", "TW_EXCLUDE_DEFAULT_USB_INIT covered by init.recovery.usb.rc", consistent,
        "ok" if consistent else "usb configfs setup missing")


def check_blobs(tree, ws):
    bin_paths = [p for p in BLOBS if p.startswith("system/bin/")]
    lib_paths = [p for p in BLOBS if p.startswith("vendor/lib64/") and "/hw/" not in p]
    hw_paths = [p for p in BLOBS if "/hw/" in p]

    def verify_group(paths, label):
        bad, missing = [], []
        for rel in paths:
            size, digest, _ = BLOBS[rel]
            p = tree / "recovery/root" / rel
            if not p.is_file():
                missing.append(rel)
                continue
            if p.stat().st_size != size:
                bad.append("%s size %d!=%d" % (rel.split("/")[-1], p.stat().st_size, size))
            elif sha256_file(p) != digest:
                bad.append(rel.split("/")[-1] + " sha mismatch")
        ok = not bad and not missing
        detail = "%d files, sha256 manifest match" % len(paths) if ok else \
            ("; ".join(missing + bad))[:120]
        add("blobs", label, ok, detail)

    verify_group(bin_paths, "recovery binaries: 4 present, sizes/sha256 match")
    verify_group(lib_paths, "vendor decrypt libs: %d present, sizes/sha256 match" % len(lib_paths))
    verify_group(hw_paths, "gatekeeper hw impl: present, size/sha256 match")

    # root/device cross check where a copy exists
    bad, checked = [], 0
    for rel, (_, digest, srcname) in BLOBS.items():
        if not srcname:
            continue
        src = ws / "root/device" / srcname
        if src.is_file():
            checked += 1
            if sha256_file(src) != digest:
                bad.append(srcname)
    add("blobs", "root/device copies match (%d checked)" % checked, not bad,
        "ok" if not bad else "differs: " + ", ".join(bad))

    # ELF sanity and closure
    bad, elf_count = [], 0
    provided = {}
    for rel in BLOBS:
        if rel.startswith("vendor/lib64/") and "/hw/" not in rel:
            provided[rel.split("/")[-1]] = tree / "recovery/root" / rel
    missing_needed = set()
    for rel in BLOBS:
        p = tree / "recovery/root" / rel
        if not p.is_file():
            continue
        info = elf_info(p)
        if info is None:
            bad.append(rel + ": not ELF64 LE")
            continue
        elf_count += 1
        machine, needed, interp = info
        if machine != 183:  # EM_AARCH64
            bad.append("%s: e_machine=%d" % (rel.split("/")[-1], machine))
        if rel.startswith("system/bin/") and interp != "/system/bin/linker64":
            bad.append("%s: interp=%s" % (rel.split("/")[-1], interp))
        for n in needed:
            if n not in provided and n not in TWRP_PROVIDED_LIBS:
                missing_needed.add(n)
    add("blobs", "all %d blobs are aarch64 ELF (linker64 for bins)" % len(BLOBS),
        not bad and elf_count == len(BLOBS), "ok" if not bad else "; ".join(bad[:4]))
    add("blobs", "DT_NEEDED closure satisfied (local vendor libs + TWRP system libs)",
        not missing_needed, "ok" if not missing_needed else "unresolved: " + ", ".join(sorted(missing_needed)))


def _vintf_hals(path):
    """Parse a VINTF manifest/fragment; return (type, {(hal, version, interface, instance)})."""
    import xml.etree.ElementTree as ET
    root = ET.parse(str(path)).getroot()
    hals = set()
    for hal in root.findall("hal"):
        name = (hal.findtext("name") or "").strip()
        version = (hal.findtext("version") or "").strip()
        for it in hal.findall("interface"):
            iname = (it.findtext("name") or "").strip()
            for inst in it.findall("instance"):
                hals.add((name, version, iname, (inst.text or "").strip()))
        for fq in hal.findall("fqname"):
            t = (fq.text or "").strip()
            if t.startswith("@") and "::" in t and "/" in t:
                v, rest = t[1:].split("::", 1)
                iname, inst = rest.split("/", 1)
                hals.add((name, v, iname, inst))
    return root.get("type"), hals


def check_vintf(tree):
    """Ramdisk VINTF manifests needed for HIDL registration + IServiceManager::getService()."""
    vm = tree / "recovery/root/vendor/etc/vintf/manifest.xml"
    try:
        vtype, vhals = _vintf_hals(vm)
        need = {("android.hardware.keymaster", "4.0", "IKeymasterDevice", "default"),
                ("android.hardware.gatekeeper", "1.0", "IGatekeeper", "default")}
        vok = vtype == "device" and need <= vhals
        add("vintf", "vendor manifest: device type, keymaster@4.0 + gatekeeper@1.0 default", vok,
            "ok" if vok else "type=%s missing=%s" % (vtype, sorted(need - vhals)))
    except Exception as e:  # noqa: BLE001 - report parse errors as failed checks
        add("vintf", "vendor manifest: device type, keymaster@4.0 + gatekeeper@1.0 default", False,
            "parse error: %s" % e)
    sm = tree / "recovery/root/system/etc/vintf/manifest.xml"
    try:
        stype, shals = _vintf_hals(sm)
        need = {("android.hidl.manager", "1.2", "IServiceManager", "default")}
        sok = stype == "framework" and need <= shals
        add("vintf", "framework manifest: framework type, android.hidl.manager@1.2 default", sok,
            "ok" if sok else "type=%s missing=%s" % (stype, sorted(need - shals)))
    except Exception as e:  # noqa: BLE001 - report parse errors as failed checks
        add("vintf", "framework manifest: framework type, android.hidl.manager@1.2 default", False,
            "parse error: %s" % e)


def check_plan_version_guard(tree):
    """README must document the A5 correction and twrp-common caveat."""
    readme = tree / "README_BUILD.md"
    if not readme.is_file():
        add("README", "documents A5 dynamic sizes + twrp-common + USB rc deviations", False, "missing")
        return
    t = text_of(readme)
    keys = ["1836347392", "945614848", "620224512", "367349760", "twrp-common", "init.recovery.usb.rc",
            "google_ota_673c346d.zip"]
    missing = [k for k in keys if k not in t]
    add("README", "documents A5 sizes, twrp-common caveat, USB rc, blob origin", not missing,
        "ok" if not missing else "missing: " + ", ".join(missing))


def main():
    ap = argparse.ArgumentParser(description="Verify the Vsmart Joy 4 (juniper) TWRP device tree")
    ap.add_argument("--tree", default=None, help="device tree directory (default: script directory)")
    ap.add_argument("--workspace", default=None, help="vsmart workspace with refs/ root/ device_tree_extracted/")
    args = ap.parse_args()
    tree = Path(args.tree).resolve() if args.tree else Path(__file__).resolve().parent
    ws = Path(args.workspace).resolve() if args.workspace else tree.parent

    check_files(tree)
    check_prebuilts(tree, ws)
    check_boardconfig(tree)
    check_makefiles(tree)
    check_fstabs(tree, ws)
    bc = read_mk(tree / "BoardConfig.mk") if (tree / "BoardConfig.mk").is_file() else {}
    check_init(tree, bc)
    check_blobs(tree, ws)
    check_vintf(tree)
    check_plan_version_guard(tree)

    # Print PASS/FAIL table
    headers = ("#", "Status", "Area", "Check", "Detail")
    rows = []
    for i, (area, check, ok, detail) in enumerate(RESULT, 1):
        rows.append((str(i), "PASS" if ok else "FAIL", area, check, detail))
    w_num = max(len(headers[0]), max(len(r[0]) for r in rows))
    w_area = max(len(headers[2]), max(len(r[2]) for r in rows))
    w_check = max(len(headers[3]), max(len(r[3]) for r in rows))
    w_status = 6
    line = "%-*s  %-*s  %-*s  %-*s  %s" % (w_num, headers[0], w_status, headers[1], w_area, headers[2],
                                           w_check, headers[3], headers[4])
    print(line)
    print("-" * len(line))
    for r in rows:
        print("%-*s  %-*s  %-*s  %-*s  %s" % (w_num, r[0], w_status, r[1], w_area, r[2], w_check, r[3], r[4]))
    passed = sum(1 for _, _, ok, _ in RESULT if ok)
    failed = len(RESULT) - passed
    print("-" * len(line))
    print("SUMMARY: %d checks, %d passed, %d failed -> %s" % (len(RESULT), passed, failed,
                                                               "PASS" if failed == 0 else "FAIL"))
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
