"""Trigger vdrvroot lazy child enumeration (IOCTL 0x2D592C) so MsVhdHba exists.

After the debloat tool disabled ROOT\\VDRVROOT\\0000, enabling it does not
re-enumerate the VHD HBA child.  vdrvroot.sys only adds the child description
in VdrvpDoStaticEnumeration, reached from VdrvDeviceControl on IOCTL 0x2D592C.
This script opens \\\\.\\GLOBAL\\VDRVROOT and sends a valid
VhdmpQuerySymbolicLink request (VIRTUAL_STORAGE_TYPE Microsoft vendor).
"""
import ctypes
import ctypes.wintypes as wt
import struct
import sys
import time

IOCTL_VDRV_QUERY_SYMlink = 0x2D592C
GENERIC_READ = 0x80000000
GENERIC_WRITE = 0x40000000
OPEN_EXISTING = 3
FILE_SHARE_READ = 1
FILE_SHARE_WRITE = 2
INVALID_HANDLE_VALUE = ctypes.c_void_p(-1).value

k32 = ctypes.WinDLL("kernel32", use_last_error=True)
k32.CreateFileW.restype = wt.HANDLE
k32.CreateFileW.argtypes = [wt.LPCWSTR, wt.DWORD, wt.DWORD, ctypes.c_void_p, wt.DWORD, wt.DWORD, wt.HANDLE]
k32.DeviceIoControl.restype = wt.BOOL
k32.DeviceIoControl.argtypes = [wt.HANDLE, wt.DWORD, ctypes.c_void_p, wt.DWORD, ctypes.c_void_p, wt.DWORD, ctypes.POINTER(wt.DWORD), ctypes.c_void_p]
k32.CloseHandle.argtypes = [wt.HANDLE]

VENDOR_MS = bytes.fromhex("ec4a98ecf9a0e947901f715a66345b34")  # {ec984aec-a0f9-47e9-901f-715a66345b34}

def build_input(device_id=1):
    # layout from vhdmp!VhdmpQuerySymbolicLink / VhdmpiGetDriveType:
    # +0  DWORD version (<=2), +4 DWORD device id (1..4), +8 16-byte vendor GUID
    # +24 DWORD filename offset (0), +28 DWORD filename length (0)
    return struct.pack("<II", 1, device_id) + VENDOR_MS + struct.pack("<II", 0, 0)

def main():
    path = r"\\.\GLOBAL\VDRVROOT"
    out = []
    def log(s):
        out.append(s)
        print(s, flush=True)

    h = k32.CreateFileW(path, GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, None, OPEN_EXISTING, 0, None)
    if h == INVALID_HANDLE_VALUE or not h:
        log("CreateFile(%s) failed err=%d (0x%08x)" % (path, ctypes.get_last_error(), ctypes.get_last_error() & 0xFFFFFFFF))
        write_report(out)
        return 2
    log("CreateFile OK handle=0x%x" % h)

    for devid in (1, 2, 3, 4):
        inp = build_input(devid)
        outbuf = ctypes.create_string_buffer(0x80)
        returned = wt.DWORD(0)
        t0 = time.time()
        ok = k32.DeviceIoControl(h, IOCTL_VDRV_QUERY_SYMlink, inp, len(inp), outbuf, len(outbuf), ctypes.byref(returned), None)
        dt = time.time() - t0
        err = ctypes.get_last_error()
        data = outbuf.raw[:returned.value]
        log("DeviceIoControl(0x%X, devid=%d) ok=%d err=%d (0x%08x) returned=%d elapsed=%.2fs data=%s" % (
            IOCTL_VDRV_QUERY_SYMlink, devid, int(bool(ok)), err, err & 0xFFFFFFFF, returned.value, dt, data.hex()))
        if returned.value >= 48:
            try:
                log("  output ascii: %r" % data)
                log("  DeviceId=%d VendorId=%s" % (struct.unpack_from("<I", data, 0)[0], data[4:20].hex()))
            except Exception as e:
                log("  parse error %r" % e)
        if ok:
            break
        # if a negative NTSTATUS came back as error code, report it
        if err & 0x80000000:
            log("  NTSTATUS=0x%08x" % (err & 0xFFFFFFFF))
    k32.CloseHandle(h)
    write_report(out)
    return 0

REPORT = r"C:\Users\Ignat\Downloads\Experiment\vsmart\vdrvroot_trigger.txt"

def write_report(lines):
    try:
        with open(REPORT, "w", encoding="utf-8") as f:
            f.write("\n".join(lines) + "\n")
    except Exception as e:
        print("report write failed: %r" % e, file=sys.stderr)

if __name__ == "__main__":
    sys.exit(main())
