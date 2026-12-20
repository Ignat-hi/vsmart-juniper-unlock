"""Probe vdrvroot state machine (elevated or not) and report statuses.

Sequence:
  1. 0x2D9938 input DWORD=1  -> VdrvpNotifyNetStopEvent: 0 if handler reached (no slot in state 3),
                                or negative if a slot notify fails; invalid param if *in != 1.
  2. 0x2D9938 input DWORD=0  -> expect STATUS_INVALID_PARAMETER (0xC000000D -> win32 87)
  3. 0x2D592C tiny input (8) -> expect STATUS_BUFFER_TOO_SMALL (0xC0000023 -> win32 122)
  4. 0x2D592C valid 32-byte query (version 2, device 1..4, MS vendor GUID), 0x80 out
  5. 0x2D592C bad version=3 (if handler reached -> STATUS_INVALID_PARAMETER 87; else 0xC00000BB->50)
"""
import ctypes
import ctypes.wintypes as wt
import struct
import sys
import time

IOCTL_QUERY = 0x2D592C
IOCTL_NOTIFY = 0x2D9938
GENERIC_READ = 0x80000000
GENERIC_WRITE = 0x40000000
OPEN_EXISTING = 3
INVALID_HANDLE_VALUE = ctypes.c_void_p(-1).value

k32 = ctypes.WinDLL("kernel32", use_last_error=True)
k32.CreateFileW.restype = wt.HANDLE
k32.CreateFileW.argtypes = [wt.LPCWSTR, wt.DWORD, wt.DWORD, ctypes.c_void_p, wt.DWORD, wt.DWORD, wt.HANDLE]
k32.DeviceIoControl.restype = wt.BOOL
k32.DeviceIoControl.argtypes = [wt.HANDLE, wt.DWORD, ctypes.c_void_p, wt.DWORD, ctypes.c_void_p, wt.DWORD, ctypes.POINTER(wt.DWORD), ctypes.c_void_p]
k32.CloseHandle.argtypes = [wt.HANDLE]

VENDOR_MS = bytes.fromhex("ec4a98ecf9a0e947901f715a66345b34")  # {ec984aec-a0f9-47e9-901f-715a66345b34}

def build_input(device_id=1, version=2):
    # layout confirmed against vhdmp!VhdmpQuerySymbolicLink / VhdmpiGetDriveType:
    # +0  DWORD version (<=2), +4 DWORD device id (1..4), +8..+24 16-byte vendor GUID
    # +24 DWORD filename offset (0), +28 DWORD filename length (0)
    return struct.pack("<II", version, device_id) + VENDOR_MS + struct.pack("<II", 0, 0)

def call(h, ioctl, inp, outlen=0x80):
    outbuf = ctypes.create_string_buffer(max(outlen, 1))
    returned = wt.DWORD(0)
    t0 = time.time()
    ok = k32.DeviceIoControl(h, ioctl, inp, len(inp), outbuf, outlen, ctypes.byref(returned), None)
    dt = time.time() - t0
    err = ctypes.get_last_error()
    return int(bool(ok)), err, returned.value, dt, outbuf.raw[:returned.value]

def main():
    out = []
    def log(s):
        out.append(s)
        print(s, flush=True)

    h = k32.CreateFileW(r"\\.\GLOBAL\VDRVROOT", GENERIC_READ | GENERIC_WRITE, 3, None, OPEN_EXISTING, 0, None)
    if h == INVALID_HANDLE_VALUE or not h:
        log("CreateFile failed err=%d" % ctypes.get_last_error())
        return 2
    log("CreateFile OK handle=0x%x" % h)

    ok, err, ret, dt, data = call(h, IOCTL_NOTIFY, struct.pack("<II", 1, 0), 0)
    log("notify(*in=1) ok=%d err=%d (0x%08x) ret=%d t=%.2fs" % (ok, err, err & 0xFFFFFFFF, ret, dt))

    ok, err, ret, dt, data = call(h, IOCTL_NOTIFY, struct.pack("<II", 0, 0), 0)
    log("notify(*in=0) ok=%d err=%d (0x%08x) ret=%d t=%.2fs" % (ok, err, err & 0xFFFFFFFF, ret, dt))

    ok, err, ret, dt, data = call(h, IOCTL_QUERY, struct.pack("<II", 2, 1), 0x80)
    log("query(tiny 8B) ok=%d err=%d (0x%08x) ret=%d t=%.2fs" % (ok, err, err & 0xFFFFFFFF, ret, dt))

    ok, err, ret, dt, data = call(h, IOCTL_QUERY, build_input(1, 3), 0x80)
    log("query(version=3) ok=%d err=%d (0x%08x) ret=%d t=%.2fs" % (ok, err, err & 0xFFFFFFFF, ret, dt))

    for devid in (1, 2, 3, 4):
        inp = build_input(devid, 2)
        outbuf = ctypes.create_string_buffer(0x80)
        returned = wt.DWORD(0)
        t0 = time.time()
        ok = k32.DeviceIoControl(h, IOCTL_QUERY, inp, len(inp), outbuf, len(outbuf), ctypes.byref(returned), None)
        dt = time.time() - t0
        err = ctypes.get_last_error()
        data = outbuf.raw[:returned.value]
        log("query(valid dev=%d,ver=2) ok=%d err=%d (0x%08x) ret=%d t=%.2fs data=%s" % (
            devid, int(bool(ok)), err, err & 0xFFFFFFFF, returned.value, dt, data[:64].hex()))
        if ok:
            break

    k32.CloseHandle(h)
    try:
        with open(r"C:\Users\Ignat\Downloads\Experiment\vsmart\vdrvroot_probe.txt", "w", encoding="utf-8") as f:
            f.write("\n".join(out) + "\n")
    except Exception as e:
        print("report write failed %r" % e)
    return 0

if __name__ == "__main__":
    sys.exit(main())
