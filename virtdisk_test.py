"""Exercise virtdisk.dll VHDX create/open/attach paths directly (same calls WSL makes)."""
import ctypes
import ctypes.wintypes as wt
import os

import sys

vd = ctypes.WinDLL("virtdisk", use_last_error=False)

VENDOR_MS = bytes.fromhex("ec4a98ecf9a0e947901f71415a66345b")


class VIRTUAL_STORAGE_TYPE(ctypes.Structure):
    _fields_ = [("DeviceId", wt.DWORD), ("VendorId", ctypes.c_ubyte * 16)]


def vst(device_id=2):
    t = VIRTUAL_STORAGE_TYPE()
    t.DeviceId = device_id
    for i, b in enumerate(VENDOR_MS):
        t.VendorId[i] = b
    return t


CREATE_VERSION_1 = 1
CREATE_VERSION_2 = 2
OPEN_VERSION_1 = 1
OPEN_VERSION_2 = 2


class CREATE_V1(ctypes.Structure):
    _fields_ = [("UniqueId", ctypes.c_ubyte * 16), ("MaximumSize", ctypes.c_ulonglong),
                ("BlockSizeInBytes", wt.ULONG), ("SectorSizeInBytes", wt.ULONG),
                ("ParentPath", wt.LPCWSTR), ("SourcePath", wt.LPCWSTR)]


class CREATE_PARAMS(ctypes.Structure):
    _fields_ = [("Version", wt.DWORD), ("V1", CREATE_V1), ("pad", ctypes.c_ubyte * 256)]


class OPEN_V1(ctypes.Structure):
    _fields_ = [("RWDepth", wt.ULONG)]


class OPEN_PARAMS(ctypes.Structure):
    _fields_ = [("Version", wt.DWORD), ("V1", OPEN_V1), ("pad", ctypes.c_ubyte * 256)]


def create(path, version=CREATE_VERSION_1, maxsize=0x100000000, access=0, flags=0, dtype=2):
    st = vst(dtype)
    p = CREATE_PARAMS()
    p.Version = version
    p.V1.MaximumSize = maxsize
    h = wt.HANDLE()
    if version == CREATE_VERSION_1:
        r = vd.CreateVirtualDisk(ctypes.byref(st), path, wt.DWORD(access), None, wt.DWORD(flags), wt.ULONG(0), ctypes.byref(p), None, ctypes.byref(h))
    else:
        # V2 layout: GUID, u64 maxsize, u32 block, u32 sector, u32 physsector, pad4, ptr parent, ptr source, u32 openflags...
        class CREATE_V2(ctypes.Structure):
            _fields_ = [("UniqueId", ctypes.c_ubyte * 16), ("MaximumSize", ctypes.c_ulonglong),
                        ("BlockSizeInBytes", wt.ULONG), ("SectorSizeInBytes", wt.ULONG),
                        ("PhysicalSectorSizeInBytes", wt.ULONG), ("pad", wt.ULONG),
                        ("ParentPath", wt.LPCWSTR), ("SourcePath", wt.LPCWSTR),
                        ("OpenFlags", wt.DWORD), ("pad2", ctypes.c_ubyte * 128)]
        class CREATE_PARAMS2(ctypes.Structure):
            _fields_ = [("Version", wt.DWORD), ("V2", CREATE_V2), ("pad", ctypes.c_ubyte * 256)]
        p2 = CREATE_PARAMS2()
        p2.Version = version
        p2.V2.MaximumSize = maxsize
        r = vd.CreateVirtualDisk(ctypes.byref(st), path, wt.DWORD(access), None, wt.DWORD(flags), wt.ULONG(0), ctypes.byref(p2), None, ctypes.byref(h))
    return r, h


def open_(path, access=0, flags=0, version=1, dtype=2):
    st = vst(dtype)
    p = OPEN_PARAMS()
    p.Version = version
    p.V1.RWDepth = 1
    h = wt.HANDLE()
    r = vd.OpenVirtualDisk(ctypes.byref(st), path, wt.DWORD(access), wt.DWORD(flags), ctypes.byref(p) if version else None, ctypes.byref(h))
    return r, h


def attach(h, flags=0, version=1):
    p = OPEN_PARAMS()
    p.Version = version
    r = vd.AttachVirtualDisk(h, None, wt.DWORD(flags), wt.ULONG(0), ctypes.byref(p), None)
    return r


def physical_path(h):
    buf = ctypes.create_string_buffer(520)
    n = wt.DWORD(520)
    r = vd.GetVirtualDiskPhysicalPath(h, ctypes.byref(n), buf)
    return r, buf.value.decode("utf-16-le", "replace") if r == 0 else ""


def hv(src, r, h):
    print("%-34s rc=%d (0x%08x)%s" % (src, r, r & 0xFFFFFFFF, (" handle=0x%x" % h.value) if r == 0 and h and h.value else ""))


def close(h):
    if h and h.value:
        ctypes.WinDLL("kernel32").CloseHandle(h)


def main():
    d = r"E:\wsl\vdtest"
    os.makedirs(d, exist_ok=True)
    p = os.path.join(d, "t.vhdx")
    try:
        os.remove(p)
    except OSError:
        pass
    if len(sys.argv) > 1 and sys.argv[1] == "open":
        r, h = open_(p)
        hv("OpenVirtualDisk(v1,access=0)", r, h)
        close(h)
        return
    r, h = create(p)
    hv("CreateVirtualDisk(v1,max=4G)", r, h)
    if r == 0:
        rp, pp = physical_path(h)
        print("  GetVirtualDiskPhysicalPath rc=%d path=%r" % (rp, pp))
        ra = attach(h)
        print("  AttachVirtualDisk rc=%d (0x%08x)" % (ra, ra & 0xFFFFFFFF))
        rp, pp = physical_path(h)
        print("  GetVirtualDiskPhysicalPath rc=%d path=%r" % (rp, pp))
        close(h)
    r, h = open_(p)
    hv("OpenVirtualDisk(v1,access=0)", r, h)
    close(h)
    try:
        print("  file size:", os.path.getsize(p))
    except OSError as e:
        print("  no file:", e)


if __name__ == "__main__":
    main()
    # keep console readable
    sys.stdout.flush()
