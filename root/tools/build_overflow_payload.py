#!/usr/bin/env python3
"""Build overflow payload binaries for `fastboot_rawusb.py overflow --payload-file`.

The output is byte-for-byte the single bulk-OUT buffer that
fastboot_rawusb.build_overflow_buffer() builds: command bytes at offset 0,
`fill` repeated to `size`, then patches applied in order (later patches win
on overlap).  The result is validated with the same overflow guard rails
(size in (0x100000, 0x1000000], not a multiple of MPS=512).

JSON spec
---------
{
  "size": "0x100010",
  "cmd": "getvar:max-download-size",     // ASCII command at offset 0
  "fill": "0x41",                        // optional, default 0x41
  "patches": [
    {"offset": "0x100000", "hex": "00000000deadbeef"},
    {"offset": 1048592, "file": "patch_tail.bin"},
    {"offset": 16, "byte": "0x00", "length": 48}
  ]
}
Use "cmd_hex" instead of "cmd" for non-ASCII command bytes.  A patch entry
may also be the string "0x10:41424344" (same syntax as --patch).  Patch
"file" paths are resolved relative to the spec file's directory.

Text spec (key=value lines, '#' comments, repeated patch= lines)
-----------------------------------------------------------------
size=0x100010
cmd=getvar:max-download-size
fill=0x41
patch=0x10:41424344
patch=0x100000:deadbeef

CLI options override the spec's fields; --patch entries are appended to the
spec's patches in order.

Usage:
  python build_overflow_payload.py spec.json --out payload.bin
  python build_overflow_payload.py --out payload.bin --size 0x100010 \
         --cmd "getvar:max-download-size" --fill 0x41 \
         --patch 0x100000:00000000deadbeef
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path
from typing import Any, Iterable, Sequence

try:
    from fastboot_rawusb import (
        DEFAULT_CHUNK,
        build_overflow_buffer,
        chunk_plan,
        parse_patch_spec,
        validate_overflow_transfer,
    )
except ImportError:  # pragma: no cover - running from another cwd
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from fastboot_rawusb import (  # type: ignore[no-redef]
        DEFAULT_CHUNK,
        build_overflow_buffer,
        chunk_plan,
        parse_patch_spec,
        validate_overflow_transfer,
    )


def parse_int(value: Any, what: str = "value") -> int:
    """Parse an int from a JSON int or a decimal/0x string."""
    if isinstance(value, bool):
        raise ValueError("%s must be an integer, got %r" % (what, value))
    if isinstance(value, int):
        return value
    if isinstance(value, str):
        text = value.strip()
        if not text:
            raise ValueError("%s is empty" % what)
        try:
            return int(text, 0)
        except ValueError:
            raise ValueError("%s is not an integer: %r" % (what, value)) from None
    raise ValueError("%s must be an integer, got %r" % (what, value))


def clean_hex(value: Any, what: str = "hex") -> str:
    """Normalize a hex string (strip whitespace, optional 0x prefix)."""
    if not isinstance(value, str):
        raise ValueError("%s must be a hex string, got %r" % (what, value))
    text = "".join(value.split())
    if text[:2].lower() == "0x":
        text = text[2:]
    if not text:
        raise ValueError("%s is empty" % what)
    return text


def load_spec_file(path: str | Path) -> dict[str, Any]:
    """Load a JSON or key=value text spec file (format auto-detected)."""
    p = Path(path)
    text = p.read_text(encoding="utf-8")
    stripped = text.lstrip()
    if stripped.startswith("{"):
        try:
            obj = json.loads(text)
        except json.JSONDecodeError as e:
            raise ValueError("%s: bad JSON spec: %s" % (p, e)) from None
        if not isinstance(obj, dict):
            raise ValueError("%s: JSON spec must be an object" % p)
        return obj
    spec: dict[str, Any] = {}
    patches: list[Any] = []
    for lineno, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if "=" not in line:
            raise ValueError("%s:%d: expected key=value, got %r" % (p, lineno, raw))
        key, value = line.split("=", 1)
        key = key.strip().lower()
        value = value.strip()
        if key in ("size", "cmd", "cmd_hex", "fill"):
            spec[key] = value
        elif key in ("patch", "patches"):
            patches.append(value)
        else:
            raise ValueError("%s:%d: unknown spec key %r" % (p, lineno, key))
    if patches:
        spec["patches"] = patches
    return spec


def normalize_patch(entry: Any, base_dir: Path) -> tuple[int, bytes]:
    """Turn one spec patch entry (string, or dict with hex/file/byte+length) into (offset, bytes)."""
    if isinstance(entry, str):
        return parse_patch_spec(entry)
    if not isinstance(entry, dict):
        raise ValueError("patch entry must be a string or object, got %r" % (entry,))
    if "offset" not in entry:
        raise ValueError("patch entry missing 'offset': %r" % (entry,))
    offset = parse_int(entry["offset"], "patch offset")
    if "hex" in entry:
        data = bytes.fromhex(clean_hex(entry["hex"], "patch hex"))
    elif "file" in entry:
        data = (base_dir / str(entry["file"])).read_bytes()
    elif "byte" in entry and "length" in entry:
        byte = parse_int(entry["byte"], "patch byte")
        if not 0 <= byte <= 0xFF:
            raise ValueError("patch byte must be 0..255, got %r" % (entry["byte"],))
        length = parse_int(entry["length"], "patch length")
        if length <= 0:
            raise ValueError("patch length must be positive, got %r" % (entry["length"],))
        data = bytes([byte]) * length
    else:
        raise ValueError("patch entry needs 'hex', 'file', or 'byte'+'length': %r" % (entry,))
    if not data:
        raise ValueError("patch at offset %#x has empty data" % offset)
    return offset, data


def build_payload_from_spec(spec: dict[str, Any], base_dir: Path,
                            extra_patches: Iterable[str] = ()) -> tuple[bytes, dict[str, Any]]:
    """Build the payload bytes from a spec dict plus extra CLI --patch strings.

    Returns (payload_bytes, summary_dict).
    """
    if "size" not in spec:
        raise ValueError("spec is missing required 'size'")
    size = parse_int(spec["size"], "size")
    fill = parse_int(spec.get("fill", 0x41), "fill")
    if "cmd" in spec and "cmd_hex" in spec:
        raise ValueError("spec must use either 'cmd' or 'cmd_hex', not both")
    if "cmd" in spec:
        if not isinstance(spec["cmd"], str):
            raise ValueError("'cmd' must be a string")
        cmd_bytes = spec["cmd"].encode("ascii")
    elif "cmd_hex" in spec:
        cmd_bytes = bytes.fromhex(clean_hex(spec["cmd_hex"], "cmd_hex"))
    else:
        cmd_bytes = b""

    raw_patches = spec.get("patches", [])
    if raw_patches is None:
        raw_patches = []
    if not isinstance(raw_patches, list):
        raise ValueError("'patches' must be a list")
    patches: list[tuple[int, bytes]] = [normalize_patch(p, base_dir) for p in raw_patches]
    patches.extend(parse_patch_spec(p) for p in extra_patches)

    buf = build_overflow_buffer(cmd=cmd_bytes, size=size, fill=fill, patches=patches)
    validate_overflow_transfer(len(buf))
    summary = {
        "size": len(buf),
        "fill": fill,
        "cmd": cmd_bytes,
        "patches": patches,
    }
    return buf, summary


def build_arg_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(
        description="Build an overflow payload binary (JSON or key=value text spec)")
    ap.add_argument("spec", nargs="?", default=None,
                    help="JSON or key=value text spec file (optional if all fields are on CLI)")
    ap.add_argument("-o", "--out", required=True, help="output payload binary")
    ap.add_argument("--size", default=None, help="payload size, decimal or 0x hex")
    ap.add_argument("--cmd", default=None, help="ASCII command at offset 0")
    ap.add_argument("--cmd-hex", default=None, help="command bytes as hex (alt to --cmd)")
    ap.add_argument("--fill", default=None, help="fill byte, decimal or 0x hex")
    ap.add_argument("--patch", action="append", default=[], metavar="OFF:HEXBYTES",
                    help="patch bytes at offset (repeatable, appended after spec patches)")
    ap.add_argument("--chunk", type=lambda x: int(x, 0), default=DEFAULT_CHUNK,
                    help="chunk size for the summary's chunk plan (default 0x10000)")
    return ap


def main(argv: Sequence[str] | None = None) -> None:
    ap = build_arg_parser()
    a = ap.parse_args(argv)
    base_dir = Path.cwd()
    spec: dict[str, Any] = {}
    if a.spec is not None:
        spec_path = Path(a.spec)
        base_dir = spec_path.resolve().parent
        spec = load_spec_file(spec_path)
    if a.size is not None:
        spec["size"] = a.size
    if a.cmd is not None and a.cmd_hex is not None:
        ap.error("use either --cmd or --cmd-hex, not both")
    if a.cmd is not None:
        spec.pop("cmd_hex", None)
        spec["cmd"] = a.cmd
    if a.cmd_hex is not None:
        spec.pop("cmd", None)
        spec["cmd_hex"] = a.cmd_hex
    if a.fill is not None:
        spec["fill"] = a.fill

    try:
        buf, summary = build_payload_from_spec(spec, base_dir, extra_patches=a.patch)
        plan = chunk_plan(len(buf), a.chunk)
        out = Path(a.out)
        if out.parent and not out.parent.exists():
            out.parent.mkdir(parents=True, exist_ok=True)
        out.write_bytes(buf)
    except (OSError, ValueError) as e:
        print("error: %s" % e, file=sys.stderr)
        raise SystemExit(2)

    last = plan[-1]
    print("wrote %s" % out)
    print("  size=%#x (%d bytes)" % (len(buf), len(buf)))
    print("  cmd=%r (%d bytes)" % (summary["cmd"], len(summary["cmd"])))
    print("  fill=%#x" % summary["fill"])
    print("  patches=%d: %s" % (len(summary["patches"]),
                                ", ".join("%#x+%d" % (o, len(d))
                                          for o, d in summary["patches"]) or "(none)"))
    print("  chunk_plan@%#x: %d chunk(s), last=%#x (%s)"
          % (a.chunk, len(plan), last, "short" if last % 512 else "exact"))
    print("  sha256=%s" % hashlib.sha256(buf).hexdigest())


if __name__ == "__main__":
    main()
