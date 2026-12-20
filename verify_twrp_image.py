#!/usr/bin/env python3
"""Offline verification gate for the Vsmart Joy 4 (juniper) TWRP recovery image.

Validates an Android boot image (header v0/v1/v2, recovery expected to be v2) against:
  * the device tree BoardConfig.mk (addresses, sizes, page size, header version, cmdline,
    recovery partition size),
  * the extracted reference blobs in refs/ (_dtb.bin, _dtbo_trimmed.img and, when present,
    _stock_recovery_head.bin for the stock os_version/header_size/cmdline),
  * the device tree prebuilt inputs (prebuilt/Image.gz, prebuilt/dtbo.img,
    prebuilt/dtb/*.dtb),
  * the image payloads themselves (gzip magic + sha256 for kernel/ramdisk, dtb/dtbo sha256,
    ramdisk cpio listing, page alignment, total size < recovery partition size).

Usage:
    python verify_twrp_image.py <image> --refs <refs dir> --devicetree <device_tree_juniper dir>

Exit status: 0 = PASS, 1 = verification failure, 2 = usage / unreadable input.
Only the Python standard library is used, so the same script runs on Windows and inside WSL.
"""

from __future__ import annotations

import argparse
import gzip
import hashlib
import re
import struct
import sys
from pathlib import Path

MAGIC = b"ANDROID!"
HEADER_V0_SIZE = 1632
HEADER_V1_SIZE = 1648
HEADER_V2_SIZE = 1660

# Stock recovery header constants (refs/_stock_recovery_head.bin), used as fallback when the
# stock header dump is absent.
STOCK_OS_VERSION = 0x1400014C  # Android 10.0.0, patch 2020-12
STOCK_HEADER_SIZE = 0x67C      # 1660 = sizeof(boot_img_hdr_v2)
STOCK_KERNEL_SIZE = 11394799
STOCK_DTB_SIZE = 512494
STOCK_RECOVERY_DTBO_SIZE = 117968
STOCK_PARTITION_SIZE = 100663296  # 96 MiB recovery partition (sda11)
STOCK_CMDLINE = (
    "console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0 "
    "androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 "
    "msm_rtb.filter=0x237 service_locator.enable=1 swiotlb=1 earlycon=msm_geni_serial,0x4a90000 "
    "loop.max_part=7 cgroup.memory=nokmem,nosocket buildvariant=user"
)

# Recovery binary path: the stock juniper recovery ramdisk (refs/_stock_recovery.cpio) and
# TWRP 12.1 both install it as system/bin/recovery -- bootable/recovery/Android.mk sets
# LOCAL_MODULE_PATH := $(TARGET_RECOVERY_ROOT_OUT)/system/bin and etc/init.recovery.service22.rc
# runs "service recovery /system/bin/recovery". There is no sbin/recovery in either ramdisk
# (sbin only holds the sh/bash symlinks created by bootable/recovery/prebuilt/Android.mk).
REQUIRED_RAMDISK_ENTRIES = (
    "init",
    "system/bin/recovery",
    "system/etc/twrp.flags",
    "init.recovery.qcom.rc",
    # Boot-hang fix (TWRP splash froze in AServiceManager_waitForService(keystore2)):
    #  - libion.so is DT_NEEDED of libQSEEComAPI.so; without it qseecomd cannot link and
    #    exits, so listener registration/property never happens and keymaster never starts.
    #  - vendor/etc/vintf/manifest.xml declares keymaster@4.0 + gatekeeper@1.0 (HIDL VINTF
    #    enforcement rejects their registration without it).
    #  - system/etc/vintf/manifest.xml (AOSP framework manifest) declares
    #    android.hidl.manager@1.2 IServiceManager/default, which keystore2's km_compat needs.
    "system/lib64/libion.so",
    "vendor/etc/vintf/manifest.xml",
    "system/etc/vintf/manifest.xml",
)
DECRYPT_ENTRY_RE = re.compile(r"qcom_decrypt|qseecomd|keymaster|gatekeeper", re.IGNORECASE)


class HeaderError(Exception):
    """Raised when the boot image header cannot be parsed."""


def sha256(data, limit=None) -> str:
    h = hashlib.sha256()
    if isinstance(data, memoryview):
        h.update(data if limit is None else data[:limit])
    else:
        h.update(data if limit is None else data[:limit])
    return h.hexdigest()


def align(value: int, page: int) -> int:
    return (value + page - 1) & ~(page - 1)


def normalize_ws(text: str) -> str:
    return " ".join(text.split())


def cs(s: str) -> str:
    """Split a NUL-terminated C string field decoded as UTF-8."""
    return s.split("\0", 1)[0]


def parse_header(data: bytes) -> dict:
    """Parse an Android boot image header (v0, v1 or v2)."""
    if len(data) < 48:
        raise HeaderError("file too short to contain a boot image header (%d bytes)" % len(data))
    magic = bytes(data[0:8])
    if magic != MAGIC:
        raise HeaderError("bad magic %r (expected %r)" % (magic, MAGIC))

    (kernel_size, kernel_addr, ramdisk_size, ramdisk_addr, second_size, second_addr,
     tags_addr, page_size, header_version, os_version) = struct.unpack_from("<10I", data, 8)

    if page_size == 0 or page_size > 1024 * 1024 or (page_size & (page_size - 1)) != 0:
        raise HeaderError("invalid page_size field %d" % page_size)

    need = page_size
    if len(data) < min(need, HEADER_V0_SIZE):
        raise HeaderError("file too short for header fields (%d bytes)" % len(data))

    hdr = {
        "magic": magic,
        "kernel_size": kernel_size,
        "kernel_addr": kernel_addr,
        "ramdisk_size": ramdisk_size,
        "ramdisk_addr": ramdisk_addr,
        "second_size": second_size,
        "second_addr": second_addr,
        "tags_addr": tags_addr,
        "page_size": page_size,
        "header_version": header_version,
        "os_version": os_version,
        "name": cs(data[48:64].decode("utf-8", "replace")),
        "cmdline": cs(data[64:576].decode("utf-8", "replace")),
        "id": bytes(data[576:608]).hex(),
        "extra_cmdline": cs(data[608:1632].decode("utf-8", "replace")),
        "recovery_dtbo_size": 0,
        "recovery_dtbo_offset": 0,
        "header_size": 0,
        "dtb_size": 0,
        "dtb_addr": 0,
    }

    if header_version == 0:
        pass
    elif header_version in (1, 2):
        if len(data) < HEADER_V1_SIZE:
            raise HeaderError("file too short for v%d header (%d bytes)" % (header_version, len(data)))
        rd_size, rd_off, hdr_size = struct.unpack_from("<IQI", data, 1632)
        hdr["recovery_dtbo_size"] = rd_size
        hdr["recovery_dtbo_offset"] = rd_off
        hdr["header_size"] = hdr_size
        if header_version == 2:
            if len(data) < HEADER_V2_SIZE:
                raise HeaderError("file too short for v2 header (%d bytes)" % len(data))
            dtb_size, dtb_addr = struct.unpack_from("<IQ", data, 1648)
            hdr["dtb_size"] = dtb_size
            hdr["dtb_addr"] = dtb_addr
    else:
        raise HeaderError("unsupported header_version %d (only 0, 1, 2 are defined)" % header_version)

    return hdr


def compute_layout(hdr: dict) -> dict:
    """Compute the page-aligned file offsets implied by the header sizes."""
    page = hdr["page_size"]
    kernel_off = page
    ramdisk_off = kernel_off + align(hdr["kernel_size"], page)
    second_off = ramdisk_off + align(hdr["ramdisk_size"], page)
    rd_off = second_off + align(hdr["second_size"], page)
    dtb_off = rd_off + align(hdr["recovery_dtbo_size"], page)
    if hdr["header_version"] == 0:
        end = second_off + align(hdr["second_size"], page)
    elif hdr["header_version"] == 1:
        end = rd_off + align(hdr["recovery_dtbo_size"], page)
    else:
        end = dtb_off + align(hdr["dtb_size"], page)
    return {
        "kernel_off": kernel_off,
        "ramdisk_off": ramdisk_off,
        "second_off": second_off,
        "recovery_dtbo_off": rd_off,
        "dtb_off": dtb_off,
        "end": end,
    }


def strip_make_comment(value: str) -> str:
    return re.sub(r"(^|\s)#.*$", "", value).strip()


def parse_make_vars(path: Path) -> dict:
    """Minimal recursive-expansion parser for BoardConfig.mk style assignments."""
    text = path.read_text(encoding="utf-8", errors="replace")
    lines = []
    buf = ""
    for raw in text.splitlines():
        line = raw
        if buf:
            line = buf + " " + line.lstrip()
        if line.rstrip().endswith("\\"):
            buf = line.rstrip()[:-1] + " "
            continue
        buf = ""
        lines.append(line)
    if buf:
        lines.append(buf)

    variables = {}
    for line in lines:
        m = re.match(r"^\s*([A-Za-z_][A-Za-z0-9_]*)\s*(:=|\?=|\+=|=)\s*(.*)$", line)
        if not m:
            continue
        name, op, val = m.group(1), m.group(2), m.group(3)
        val = strip_make_comment(val)
        if op == "+=" and name in variables:
            variables[name] = variables[name] + " " + val
        elif op == "?=" and name in variables:
            continue
        else:
            variables[name] = val

    var_re = re.compile(r"\$\(([A-Za-z0-9_]+)\)|\$\{([A-Za-z0-9_]+)\}")

    def expand(value: str, depth: int = 0) -> str:
        if depth > 12:
            return value

        def repl(match):
            key = match.group(1) or match.group(2)
            return variables.get(key, match.group(0))

        new = var_re.sub(repl, value)
        if new != value:
            return expand(new, depth + 1)
        return new

    return {k: expand(v) for k, v in variables.items()}


def parse_make_int(value: str, name: str) -> int:
    v = value.strip().strip('"').strip("'")
    try:
        return int(v, 0)
    except ValueError:
        raise ValueError("cannot parse %s=%r as an integer" % (name, value))


def normalize_cpio_name(name: str) -> str:
    name = name.replace("\\", "/")
    while name.startswith("./"):
        name = name[2:]
    name = name.lstrip("/")
    name = name.rstrip("/")
    return name


def cpio_list_names(raw: bytes):
    """Return the entry names from a newc/crc cpio archive (raises ValueError on corruption)."""
    names = []
    pos = 0
    n = len(raw)
    while pos + 110 <= n:
        hdr = raw[pos:pos + 110]
        magic = hdr[0:6]
        if magic not in (b"070701", b"070702"):
            raise ValueError("unsupported cpio magic %r at offset %d" % (magic, pos))
        try:
            fields = [int(hdr[6 + i * 8:6 + (i + 1) * 8], 16) for i in range(13)]
        except ValueError:
            raise ValueError("non-hex cpio header field at offset %d" % pos)
        filesize = fields[6]
        namesize = fields[11]
        if namesize == 0 or pos + 110 + namesize > n:
            raise ValueError("corrupt cpio namesize %d at offset %d" % (namesize, pos))
        raw_name = raw[pos + 110:pos + 110 + namesize].split(b"\0", 1)[0]
        name = raw_name.decode("utf-8", "replace")
        name_offset = (pos + 110 + namesize + 3) & ~3
        pos = (name_offset + filesize + 3) & ~3
        if name == "TRAILER!!!":
            return names
        names.append(normalize_cpio_name(name))
    raise ValueError("cpio archive has no TRAILER!!! entry (truncated or not cpio)")


class Report:
    def __init__(self):
        self.items = []  # (status, name, detail)

    def check(self, ok: bool, name: str, detail: str = ""):
        self.items.append(("PASS" if ok else "FAIL", name, detail))
        return ok

    def info(self, name: str, detail: str = ""):
        self.items.append(("INFO", name, detail))

    @property
    def failed(self):
        return [i for i in self.items if i[0] == "FAIL"]

    @property
    def passed(self):
        return [i for i in self.items if i[0] == "PASS"]

    def render(self, image_path: Path, result: str) -> str:
        lines = []
        lines.append("=== TWRP recovery image offline verification ===")
        lines.append("image: %s" % image_path)
        lines.append("")
        for status, name, detail in self.items:
            if detail:
                lines.append("[%s] %s: %s" % (status, name, detail))
            else:
                lines.append("[%s] %s" % (status, name))
        lines.append("")
        lines.append("RESULT: %s (%d passed, %d failed)" % (result, len(self.passed), len(self.failed)))
        return "\n".join(lines) + "\n"


def load_file_bytes(path: Path, label: str, report: Report):
    try:
        data = path.read_bytes()
    except OSError as exc:
        report.check(False, label, "cannot read %s: %s" % (path, exc))
        return None
    if len(data) == 0:
        report.check(False, label, "empty file %s" % path)
        return None
    return data


def run_checks(image_path: Path, refs_dir: Path, dt_dir: Path, report: Report) -> None:
    # ---------------------------------------------------------------- inputs
    if not image_path.is_file():
        report.check(False, "input image exists", str(image_path))
        return
    image_data = image_path.read_bytes()
    image_size = len(image_data)
    report.info("input image", "%s (%d bytes, sha256 %s)" % (image_path, image_size, sha256(image_data)))

    board_path = dt_dir / "BoardConfig.mk"
    if not board_path.is_file():
        report.check(False, "device tree BoardConfig.mk exists", str(board_path))
        return
    try:
        bc = parse_make_vars(board_path)
    except Exception as exc:  # pragma: no cover - defensive
        report.check(False, "parse BoardConfig.mk", str(exc))
        return

    # ---------------------------------------------------------------- board expectations
    try:
        exp_base = parse_make_int(bc.get("BOARD_KERNEL_BASE", "0x00000000"), "BOARD_KERNEL_BASE")
        exp_page_size = parse_make_int(bc["BOARD_KERNEL_PAGESIZE"], "BOARD_KERNEL_PAGESIZE")
        exp_kernel_off = parse_make_int(bc["BOARD_KERNEL_OFFSET"], "BOARD_KERNEL_OFFSET")
        exp_ramdisk_off = parse_make_int(bc["BOARD_RAMDISK_OFFSET"], "BOARD_RAMDISK_OFFSET")
        exp_tags_off = parse_make_int(bc["BOARD_KERNEL_TAGS_OFFSET"], "BOARD_KERNEL_TAGS_OFFSET")
        exp_dtb_off = parse_make_int(bc["BOARD_DTB_OFFSET"], "BOARD_DTB_OFFSET")
        exp_header_version = parse_make_int(bc["BOARD_BOOTIMG_HEADER_VERSION"],
                                            "BOARD_BOOTIMG_HEADER_VERSION")
        exp_partition_size = parse_make_int(
            bc.get("BOARD_RECOVERYIMAGE_PARTITION_SIZE", str(STOCK_PARTITION_SIZE)),
            "BOARD_RECOVERYIMAGE_PARTITION_SIZE")
    except (KeyError, ValueError) as exc:
        report.check(False, "BoardConfig.mk defines required variables", str(exc))
        return

    mkboot_args = bc.get("BOARD_MKBOOTIMG_ARGS", "")
    m_second = re.search(r"--second_offset\s+(\S+)", mkboot_args)
    exp_second_off = parse_make_int(m_second.group(1), "--second_offset") if m_second else 0x00F00000
    exp_kernel_addr = exp_base + exp_kernel_off
    exp_ramdisk_addr = exp_base + exp_ramdisk_off
    exp_second_addr = exp_base + exp_second_off
    exp_tags_addr = exp_base + exp_tags_off
    exp_dtb_addr = exp_base + exp_dtb_off
    exp_cmdline = normalize_ws(bc.get("BOARD_KERNEL_CMDLINE", "").strip().strip('"').strip("'"))

    report.info(
        "BoardConfig expectations",
        "base=0x%x page=%d kernel_addr=0x%x ramdisk_addr=0x%x second_addr=0x%x "
        "tags_addr=0x%x dtb_addr=0x%x header_version=%d rec_partition=%d"
        % (exp_base, exp_page_size, exp_kernel_addr, exp_ramdisk_addr, exp_second_addr,
           exp_tags_addr, exp_dtb_addr, exp_header_version, exp_partition_size))

    # ---------------------------------------------------------------- reference / prebuilt blobs
    refs_dtb_path = refs_dir / "_dtb.bin"
    refs_dtbo_path = refs_dir / "_dtbo_trimmed.img"
    stock_head_path = refs_dir / "_stock_recovery_head.bin"
    prebuilt_kernel_path = dt_dir / "prebuilt" / "Image.gz"
    prebuilt_dtbo_path = dt_dir / "prebuilt" / "dtbo.img"
    prebuilt_dtb_dir = dt_dir / "prebuilt" / "dtb"

    refs_dtb = load_file_bytes(refs_dtb_path, "refs/_dtb.bin readable", report)
    refs_dtbo = load_file_bytes(refs_dtbo_path, "refs/_dtbo_trimmed.img readable", report)
    prebuilt_kernel = load_file_bytes(prebuilt_kernel_path, "prebuilt/Image.gz readable", report)
    prebuilt_dtbo = load_file_bytes(prebuilt_dtbo_path, "prebuilt/dtbo.img readable", report)

    dtb_files = sorted(prebuilt_dtb_dir.glob("*.dtb")) if prebuilt_dtb_dir.is_dir() else []
    prebuilt_dtb_concat = None
    if dtb_files:
        prebuilt_dtb_concat = b"".join(p.read_bytes() for p in dtb_files)
        report.info(
            "prebuilt dtb inputs",
            "%d blobs (%s .. %s), concat %d bytes, sha256 %s"
            % (len(dtb_files), dtb_files[0].name, dtb_files[-1].name,
               len(prebuilt_dtb_concat), sha256(prebuilt_dtb_concat)))
        if refs_dtb is not None:
            report.check(prebuilt_dtb_concat == refs_dtb, "prebuilt/dtb/*.dtb concat == refs/_dtb.bin",
                         "prebuilt sha256 %s, refs sha256 %s"
                         % (sha256(prebuilt_dtb_concat), sha256(refs_dtb)))
    else:
        report.check(False, "prebuilt/dtb/*.dtb present", str(prebuilt_dtb_dir))

    if prebuilt_dtbo is not None and refs_dtbo is not None:
        report.check(prebuilt_dtbo == refs_dtbo, "prebuilt/dtbo.img == refs/_dtbo_trimmed.img",
                     "prebuilt sha256 %s, refs sha256 %s"
                     % (sha256(prebuilt_dtbo), sha256(refs_dtbo)))

    stock = None
    if stock_head_path.is_file():
        try:
            stock = parse_header(stock_head_path.read_bytes())
            report.info("stock recovery header", "%s (os_version=0x%x header_size=0x%x cmdline=%d chars)"
                        % (stock_head_path, stock["os_version"], stock["header_size"],
                           len(stock["cmdline"])))
        except Exception as exc:
            report.info("stock recovery header", "could not parse %s: %s" % (stock_head_path, exc))
    else:
        report.info("stock recovery header", "absent (%s); using built-in stock constants" % stock_head_path)

    exp_os_version = stock["os_version"] if stock else STOCK_OS_VERSION
    exp_header_size = stock["header_size"] if stock else STOCK_HEADER_SIZE
    exp_stock_cmdline = normalize_ws(stock["cmdline"]) if stock else normalize_ws(STOCK_CMDLINE)

    # ---------------------------------------------------------------- parse image header
    try:
        hdr = parse_header(image_data)
    except HeaderError as exc:
        report.check(False, "boot image header parses", str(exc))
        return
    report.check(True, "boot image header parses",
                 "magic=%r header_version=%d page_size=%d header_size=0x%x"
                 % (hdr["magic"], hdr["header_version"], hdr["page_size"], hdr["header_size"]))
    report.info(
        "header fields",
        "kernel=%d@0x%x ramdisk=%d@0x%x second=%d@0x%x tags=0x%x os_version=0x%x "
        "recovery_dtbo=%d@0x%x dtb=%d@0x%x"
        % (hdr["kernel_size"], hdr["kernel_addr"], hdr["ramdisk_size"], hdr["ramdisk_addr"],
           hdr["second_size"], hdr["second_addr"], hdr["tags_addr"], hdr["os_version"],
           hdr["recovery_dtbo_size"], hdr["recovery_dtbo_offset"],
           hdr["dtb_size"], hdr["dtb_addr"]))

    # ---------------------------------------------------------------- header-level checks
    report.check(hdr["magic"] == MAGIC, "magic == ANDROID!")
    report.check(hdr["header_version"] == exp_header_version, "header_version == BoardConfig",
                 "image=%d expected=%d" % (hdr["header_version"], exp_header_version))
    report.check(hdr["page_size"] == exp_page_size and hdr["page_size"] >= 2048
                 and (hdr["page_size"] & (hdr["page_size"] - 1)) == 0,
                 "page_size == BoardConfig (power of two)",
                 "image=%d expected=%d" % (hdr["page_size"], exp_page_size))
    report.check(hdr["header_size"] == exp_header_size, "header_size == stock v2 header size",
                 "image=0x%x expected=0x%x" % (hdr["header_size"], exp_header_size))
    report.check(hdr["os_version"] == exp_os_version, "os_version == stock (10.0.0 / 2020-12)",
                 "image=0x%08x expected=0x%08x" % (hdr["os_version"], exp_os_version))
    report.check(hdr["kernel_addr"] == exp_kernel_addr, "kernel_addr == base + BOARD_KERNEL_OFFSET",
                 "image=0x%x expected=0x%x" % (hdr["kernel_addr"], exp_kernel_addr))
    report.check(hdr["ramdisk_addr"] == exp_ramdisk_addr,
                 "ramdisk_addr == base + BOARD_RAMDISK_OFFSET",
                 "image=0x%x expected=0x%x" % (hdr["ramdisk_addr"], exp_ramdisk_addr))
    report.check(hdr["second_addr"] == exp_second_addr,
                 "second_addr == base + second_offset", "image=0x%x expected=0x%x"
                 % (hdr["second_addr"], exp_second_addr))
    report.check(hdr["tags_addr"] == exp_tags_addr, "tags_addr == base + BOARD_KERNEL_TAGS_OFFSET",
                 "image=0x%x expected=0x%x" % (hdr["tags_addr"], exp_tags_addr))
    report.check(hdr["dtb_addr"] == exp_dtb_addr, "dtb_addr == base + BOARD_DTB_OFFSET",
                 "image=0x%x expected=0x%x" % (hdr["dtb_addr"], exp_dtb_addr))
    report.check(hdr["name"] == "", "board name field empty", repr(hdr["name"]))
    report.check(hdr["extra_cmdline"] == "", "extra_cmdline field empty", repr(hdr["extra_cmdline"]))
    report.check(normalize_ws(hdr["cmdline"]) == exp_cmdline, "cmdline == BoardConfig BOARD_KERNEL_CMDLINE",
                 "%d chars" % len(hdr["cmdline"]))
    report.check(normalize_ws(hdr["cmdline"]) == exp_stock_cmdline, "cmdline == stock recovery cmdline",
                 "%d chars" % len(hdr["cmdline"]))
    report.check(hdr["second_size"] == 0, "second_size == 0", str(hdr["second_size"]))

    if prebuilt_kernel is not None:
        report.check(hdr["kernel_size"] == len(prebuilt_kernel), "kernel_size == prebuilt/Image.gz size",
                     "image=%d expected=%d" % (hdr["kernel_size"], len(prebuilt_kernel)))
    else:
        report.check(hdr["kernel_size"] == STOCK_KERNEL_SIZE, "kernel_size == stock size",
                     "image=%d expected=%d" % (hdr["kernel_size"], STOCK_KERNEL_SIZE))
    report.check(hdr["ramdisk_size"] > 0, "ramdisk_size > 0", str(hdr["ramdisk_size"]))
    if refs_dtbo is not None:
        report.check(hdr["recovery_dtbo_size"] == len(refs_dtbo),
                     "recovery_dtbo_size == refs/_dtbo_trimmed.img size",
                     "image=%d expected=%d" % (hdr["recovery_dtbo_size"], len(refs_dtbo)))
    report.check(hdr["recovery_dtbo_size"] == STOCK_RECOVERY_DTBO_SIZE,
                 "recovery_dtbo_size == stock (117968)", str(hdr["recovery_dtbo_size"]))
    if refs_dtb is not None:
        report.check(hdr["dtb_size"] == len(refs_dtb), "dtb_size == refs/_dtb.bin size",
                     "image=%d expected=%d" % (hdr["dtb_size"], len(refs_dtb)))
    report.check(hdr["dtb_size"] == STOCK_DTB_SIZE, "dtb_size == stock (512494)", str(hdr["dtb_size"]))

    # ---------------------------------------------------------------- layout / alignment
    layout = compute_layout(hdr)
    report.info("computed file layout",
                "kernel@0x%x ramdisk@0x%x second@0x%x recovery_dtbo@0x%x dtb@0x%x end=0x%x (%d)"
                % (layout["kernel_off"], layout["ramdisk_off"], layout["second_off"],
                   layout["recovery_dtbo_off"], layout["dtb_off"], layout["end"], layout["end"]))
    page = hdr["page_size"]
    offsets = [layout["kernel_off"], layout["ramdisk_off"], layout["second_off"],
               layout["recovery_dtbo_off"], layout["dtb_off"]]
    report.check(all(o % page == 0 for o in offsets), "kernel/ramdisk/dtbo/dtb offsets page-aligned",
                 "page=%d offsets=%s" % (page, ", ".join("0x%x" % o for o in offsets)))
    if hdr["header_version"] >= 1 and hdr["recovery_dtbo_size"] > 0:
        report.check(hdr["recovery_dtbo_offset"] == layout["recovery_dtbo_off"],
                     "recovery_dtbo_offset == page-aligned position after ramdisk",
                     "header=0x%x computed=0x%x"
                     % (hdr["recovery_dtbo_offset"], layout["recovery_dtbo_off"]))
    else:
        report.check(hdr["recovery_dtbo_offset"] in (0, layout["recovery_dtbo_off"]),
                     "recovery_dtbo_offset consistent with absent/sized dtbo",
                     "header=0x%x computed=0x%x"
                     % (hdr["recovery_dtbo_offset"], layout["recovery_dtbo_off"]))
    report.check(image_size >= layout["end"], "image not truncated (size >= computed end)",
                 "size=%d end=%d" % (image_size, layout["end"]))
    report.check(image_size < exp_partition_size, "image size < recovery partition size",
                 "size=%d limit=%d (%d bytes headroom)"
                 % (image_size, exp_partition_size, exp_partition_size - image_size))
    report.check(layout["end"] < exp_partition_size, "computed image end < recovery partition size",
                 "end=%d limit=%d" % (layout["end"], exp_partition_size))

    # ---------------------------------------------------------------- payloads
    if image_size < layout["end"]:
        report.check(False, "payload checks skipped", "image truncated; cannot slice regions")
        return

    mv = memoryview(image_data)
    kernel = mv[layout["kernel_off"]:layout["kernel_off"] + hdr["kernel_size"]]
    ramdisk = mv[layout["ramdisk_off"]:layout["ramdisk_off"] + hdr["ramdisk_size"]]
    dtbo = mv[layout["recovery_dtbo_off"]:layout["recovery_dtbo_off"] + hdr["recovery_dtbo_size"]] \
        if hdr["header_version"] >= 1 and hdr["recovery_dtbo_size"] > 0 else b""
    dtb = mv[layout["dtb_off"]:layout["dtb_off"] + hdr["dtb_size"]] \
        if hdr["header_version"] >= 2 and hdr["dtb_size"] > 0 else b""

    kernel_bytes = bytes(kernel)
    ramdisk_bytes = bytes(ramdisk)
    dtbo_bytes = bytes(dtbo)
    dtb_bytes = bytes(dtb)

    # kernel: gzip magic + sha256 vs prebuilt Image.gz
    report.check(kernel_bytes[:3] == b"\x1f\x8b\x08", "kernel starts with gzip magic (1f 8b 08)",
                 kernel_bytes[:4].hex())
    ksha = sha256(kernel_bytes)
    report.check(ksha == sha256(prebuilt_kernel) if prebuilt_kernel is not None else False,
                 "kernel sha256 == prebuilt/Image.gz sha256", ksha)
    try:
        decompressed = gzip.decompress(kernel_bytes)
        report.check(len(decompressed) > 0, "kernel gzip stream decompresses", "%d bytes" % len(decompressed))
    except Exception as exc:
        report.check(False, "kernel gzip stream decompresses", str(exc))

    # ramdisk: gzip magic + decompress + cpio listing
    report.check(ramdisk_bytes[:3] == b"\x1f\x8b\x08", "ramdisk starts with gzip magic (1f 8b 08)",
                 ramdisk_bytes[:4].hex())
    report.check(ramdisk_bytes[:4] != b"\x04\x22\x4d\x18", "ramdisk is not LZ4-compressed",
                 "first4=%s" % ramdisk_bytes[:4].hex())
    ramdisk_names = None
    try:
        raw_cpio = gzip.decompress(ramdisk_bytes)
        ramdisk_names = cpio_list_names(raw_cpio)
        report.check(True, "ramdisk gzip decompresses to newc cpio",
                     "%d bytes decompressed, %d entries" % (len(raw_cpio), len(ramdisk_names)))
    except Exception as exc:
        report.check(False, "ramdisk gzip decompresses to newc cpio", str(exc))

    if ramdisk_names is not None:
        nameset = set(ramdisk_names)
        for entry in REQUIRED_RAMDISK_ENTRIES:
            report.check(entry in nameset, "ramdisk contains %s" % entry)
        decrypt_hits = [n for n in ramdisk_names if DECRYPT_ENTRY_RE.search(n)]
        report.check(bool(decrypt_hits), "ramdisk contains qcom decrypt entries",
                     ("%d matches: %s" % (len(decrypt_hits), ", ".join(sorted(decrypt_hits)[:6])))
                     if decrypt_hits else "none (expected qcom_decrypt/qseecomd/keymaster/gatekeeper)")

    # dtbo region
    if refs_dtbo is not None:
        report.check(dtbo_bytes == refs_dtbo, "appended recovery_dtbo == refs/_dtbo_trimmed.img",
                     "image sha256 %s, refs sha256 %s" % (sha256(dtbo_bytes), sha256(refs_dtbo)))
    report.check(len(dtbo_bytes) == STOCK_RECOVERY_DTBO_SIZE, "recovery_dtbo region length == 117968",
                 str(len(dtbo_bytes)))

    # dtb region
    if refs_dtb is not None:
        report.check(dtb_bytes == refs_dtb, "dtb region == refs/_dtb.bin",
                     "image sha256 %s, refs sha256 %s" % (sha256(dtb_bytes), sha256(refs_dtb)))
    report.check(len(dtb_bytes) == STOCK_DTB_SIZE, "dtb region length == 512494", str(len(dtb_bytes)))
    if prebuilt_dtb_concat is not None:
        report.check(dtb_bytes == prebuilt_dtb_concat, "dtb region == prebuilt/dtb/*.dtb concat")


def main(argv=None) -> int:
    script_dir = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(description="Offline verification gate for the juniper TWRP recovery image")
    parser.add_argument("image", help="path to the recovery image (recovery.img / twrp-*.img)")
    parser.add_argument("--refs", default=str(script_dir / "refs"),
                        help="reference blobs directory (default: <script dir>/refs)")
    parser.add_argument("--devicetree", default=str(script_dir / "device_tree_juniper"),
                        help="device tree directory containing BoardConfig.mk and prebuilt/ "
                             "(default: <script dir>/device_tree_juniper)")
    args = parser.parse_args(argv)

    image_path = Path(args.image)
    refs_dir = Path(args.refs)
    dt_dir = Path(args.devicetree)

    report = Report()
    if not refs_dir.is_dir():
        report.check(False, "refs directory exists", str(refs_dir))
    if not dt_dir.is_dir():
        report.check(False, "device tree directory exists", str(dt_dir))
    if report.failed:
        sys.stdout.write(report.render(image_path, "FAIL"))
        return 1

    try:
        run_checks(image_path, refs_dir, dt_dir, report)
    except Exception as exc:  # defensive: never crash without a report
        report.check(False, "unexpected verifier error", "%s: %s" % (type(exc).__name__, exc))

    result = "PASS" if not report.failed else "FAIL"
    sys.stdout.write(report.render(image_path, result))
    return 0 if result == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main())
