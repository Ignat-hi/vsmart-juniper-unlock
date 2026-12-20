#!/usr/bin/env python3
"""Unpack the Qualcomm ABL UEFI firmware volume (LZMA GUID sections) from abl.elf."""
import lzma
import struct
import sys
import os

LZMA_GUID = bytes.fromhex("98584eee143959429d6edc7bd79403cf")  # EE4E5898-3914-4259-9D6E-DC7BD79403CF (LE)
LZMA_GUID2 = bytes.fromhex("ee4e5898391442599d6edc7bd79403cf")  # big-endian form just in case

STATES = {0x00: "HEADER", 0x01: "DATA", 0x02: "TAIL", 0xF8: "VALID", 0xFF: "ERASED"}
SECTIONS = {
    0x01: "COMPRESSION", 0x02: "GUID_DEFINED", 0x03: "DISPOSABLE", 0x10: "PE32",
    0x11: "PIC", 0x12: "TE", 0x13: "DXE_DEPEX", 0x14: "VERSION", 0x15: "USER_INTERFACE",
    0x16: "COMPRESS", 0x17: "FV_IMAGE", 0x18: "RAW", 0x19: "RAW", 0x1B: "PEI_DEPEX",
    0x1C: "MM", 0xEF: "FREEFORM_SUBTYPE_GUID",
}

OUT = []
COUNT = [0]


def u24(b, o):
    return b[o] | (b[o + 1] << 8) | (b[o + 2] << 16)


def save(tag, blob):
    COUNT[0] += 1
    name = f"{COUNT[0]:03d}_{tag}.bin"
    OUT.append((name, blob))
    return name


def lzma_decompress(payload):
    for mode in (lzma.FORMAT_ALONE, lzma.FORMAT_AUTO):
        try:
            return lzma.decompress(payload, format=mode)
        except Exception:
            pass
    if len(payload) >= 13:
        try:
            d = bytearray(payload)
            d[5:13] = b"\xff" * 8
            return lzma.decompress(bytes(d), format=lzma.FORMAT_ALONE)
        except Exception:
            pass
    try:
        props = payload[:5]
        v = props[0]
        lc = v % 9
        v //= 9
        lp = v % 5
        pb = v // 5
        dict_size = struct.unpack_from("<I", props, 1)[0]
        filt = {"id": lzma.FILTER_LZMA1, "dict_size": dict_size, "lc": lc, "lp": lp, "pb": pb}
        dec = lzma.LZMADecompressor(format=lzma.FORMAT_RAW, filters=[filt])
        return dec.decompress(payload[5:])
    except Exception:
        pass
    return None


def parse_fv(data, fv, out, depth=0):
    if data[fv + 0x28:fv + 0x2c] != b"_FVH":
        i = data.find(b"_FVH", fv)
        if i < 0:
            print("  " * depth + f"no _FVH near {fv:#x}")
            return
        fv = i - 0x28
    fv_len = struct.unpack_from("<Q", data, fv + 0x20)[0]
    hdr_len = struct.unpack_from("<H", data, fv + 0x30)[0]
    fv_end = min(fv + fv_len, len(data))
    print("  " * depth + f"FV@{fv:#x} len={fv_len:#x} hdr={hdr_len:#x}")
    off = (fv + hdr_len + 7) & ~7
    n = 0
    while off + 24 <= fv_end:
        name = data[off:off + 16]
        integ, ftype, attr = struct.unpack_from("<HBB", data, off + 16)
        size = u24(data, off + 20)
        state = data[off + 23]
        if state == 0xFF:
            print("  " * depth + f"  file@{off:#x} ERASED -> end")
            break
        if size < 24 or off + size > fv_end:
            print("  " * depth + f"  bad file@{off:#x} type={ftype:#x} size={size:#x} state={state:#x}")
            break
        print("  " * depth + f"  file@{off:#x} type={ftype:#x} size={size:#x} state={STATES.get(state, hex(state))}")
        n += 1
        if state == 0xF8 and ftype != 0x01:
            parse_sections(data, off + 24, off + size, out, depth + 1)
        off = (off + size + 7) & ~7


def parse_sections(data, base, end, out, depth=0):
    off = base
    while off + 4 <= end:
        size = u24(data, off)
        stype = data[off + 3]
        hdr = 4
        if size == 0xFFFFFF:
            if off + 8 > end:
                break
            size = struct.unpack_from("<I", data, off + 4)[0]
            hdr = 8
        if size < hdr or off + size > end:
            print("  " * depth + f"bad section at {off:#x}: size={size:#x} type={stype:#x}")
            break
        nm = SECTIONS.get(stype, hex(stype))
        body_start = off + hdr
        if stype == 0x02 and off + size >= body_start + 20:
            guid = data[body_start:body_start + 16]
            data_off, attrs = struct.unpack_from("<HH", data, body_start + 16)
            payload = data[off + data_off: off + size]
            print("  " * depth + f"sec@{off:#x} GUID_DEFINED guid={guid.hex()} dataoff={data_off:#x} attrs={attrs:#x} payload={len(payload)}")
            if guid in (LZMA_GUID, LZMA_GUID2):
                dec = lzma_decompress(payload)
                if dec is not None:
                    print("  " * depth + f"  LZMA -> {len(dec)} bytes")
                    parse_sections(dec, 0, len(dec), out, depth + 1)
                    save("lzma_dec", dec)
                else:
                    print("  " * depth + "  LZMA decompress FAILED")
                    save("lzma_fail", payload)
            else:
                save("guid_" + nm.lower(), payload)
        elif stype == 0x17:
            body = data[body_start:off + size]
            print("  " * depth + f"sec@{off:#x} FV_IMAGE size={size:#x}")
            parse_fv(body, 0, out, depth + 1)
        else:
            body = data[body_start:off + size]
            print("  " * depth + f"sec@{off:#x} {nm} size={size:#x}")
            save(nm.lower(), body)
        off = (off + size + 3) & ~3


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else "firmware/abl.elf"
    data = open(src, "rb").read()
    idx = data.find(b"_FVH")
    if idx < 0:
        print("no _FVH")
        return
    fv = idx - 0x28
    parse_fv(data, fv, OUT)
    outdir = os.path.join(os.path.dirname(os.path.abspath(src)), "abl_unpacked2")
    os.makedirs(outdir, exist_ok=True)
    for nm, blob in OUT:
        open(os.path.join(outdir, nm), "wb").write(blob)
    print(f"outputs={len(OUT)} -> {outdir}")


if __name__ == "__main__":
    main()
