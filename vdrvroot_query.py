"""Reproduce virtdisk!FindVirtualDiskShimForFile's VDRVROOT query IOCTL (0x2D592C).

Confirmed struct layouts (IDA):
  input (>=36 bytes, we send 40):
    +0  DWORD version (1 or 2; OpenVirtualDisk sends 2)
    +4  DWORD device_id (1=VHD, 2=VHDX, 3=VHD set, 4=VHDX set)
    +8  16-byte vendor GUID {ec984aec-a0f9-47e9-901f-715a66345b34}
    +24 DWORD filename offset (0 when no filename; 36 with filename)
    +28 DWORD filename length in bytes
    +32 DWORD hba/slot index (vdrvroot slot = 0 or 1; virtdisk first tries 1, then 0)
    +36 WCHAR filename[] (optional)
  output (48 bytes, returned):
    +0  DWORD drive type code
    +4  16-byte vendor GUID
    +20 DWORD 28 (path offset)
    +24 DWORD 20 (path byte length)
    +28 WCHAR "\\\\.\\VHDMP"

vdrvroot slot state machine (VdrvpDoStaticEnumeration):
  state 0: ZwLoadDriver("\\Registry\\Machine\\System\\CurrentControlSet\\Services\\FsDepends")
           -> success or STATUS_IMAGE_ALREADY_LOADED (0xC000010E) only: add child (bus id = slot+0x68; slot0=1, slot1=2)
           -> WdfChildListAddOrUpdateChildDescriptionAsPresent < 0: return that error (state stays 0)
           -> else state=1, wait on slot event up to 45 s; if still 1 -> state=2
  state 3: call vhdmp!VhdmpQuerySymbolicLink handler (fills the 48-byte output)
  otherwise VdrvDeviceControl returns 0xC00000BB (STATUS_NOT_SUPPORTED)
"""
import ctypes
import ctypes.wintypes as wt
import struct
import sys
import time

IOCTL_QUERY = 0x2D592C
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

# VIRTUAL_STORAGE_TYPE_VENDOR_MICROSOFT = {ec984aec-a0f9-47e9-901f-71415a66345b}
# (bytes verified in vhdmp.sys at 0x140064390: ec4a98ec f9a0 e947 901f7141 5a66345b)
VENDOR_MS = bytes.fromhex("ec4a98ecf9a0e947901f71415a66345b")


def build_input(device_id=2, version=2, slot=1, filename=None):
    fn_off = 0
    fn_len = 0
    fn_bytes = b""
    if filename is not None:
        fn_off = 36
        fn_bytes = filename.encode("utf-16-le") + b"\x00\x00"
        fn_len = len(fn_bytes)
    # +24 fn_off, +28 fn_len, +32 slot, +36 filename (virtdisk: Heap[6]=36, Heap[8]=a5, Heap+9=name)
    buf = struct.pack("<II", version, device_id) + VENDOR_MS + struct.pack("<III", fn_off, fn_len, slot) + fn_bytes
    return buf


def query(h, inp, outlen=64):
    outbuf = ctypes.create_string_buffer(max(outlen, 1))
    returned = wt.DWORD(0)
    t0 = time.time()
    ok = k32.DeviceIoControl(h, IOCTL_QUERY, inp, len(inp), outbuf, outlen, ctypes.byref(returned), None)
    dt = time.time() - t0
    err = ctypes.get_last_error()
    return int(bool(ok)), err, returned.value, dt, outbuf.raw[:returned.value]


def parse_out(data):
    if len(data) < 48:
        return None
    dtype = struct.unpack_from("<I", data, 0)[0]
    path_off = struct.unpack_from("<I", data, 20)[0]
    path_len = struct.unpack_from("<I", data, 24)[0]
    raw = data[path_off:path_off + path_len]
    if raw.startswith(b"\xff\xfe"):
        raw = raw[2:]
    try:
        path = raw.decode("utf-16-le").rstrip("\x00")
    except Exception:
        path = repr(raw)
    return dtype, path_off, path_len, path


def main():
    out = []

    def log(s):
        out.append(s)
        print(s, flush=True)

    h = k32.CreateFileW(r"\\.\GLOBAL\VDRVROOT", GENERIC_READ | GENERIC_WRITE, 3, None, OPEN_EXISTING, 0, None)
    if h == INVALID_HANDLE_VALUE or not h:
        log("CreateFile failed err=%d" % ctypes.get_last_error())
        return 2
    log("CreateFile OK")

    arg_slot = 1
    devs = [2, 1, 3, 4]
    if len(sys.argv) > 1:
        arg_slot = int(sys.argv[1])
        if len(sys.argv) > 2:
            devs = [int(x) for x in sys.argv[2].split(",")]
    for dev in devs:
        inp = build_input(device_id=dev, version=2, slot=arg_slot)
        ok, err, ret, dt, data = query(h, inp)
        log("query(dev=%d,slot=%d) ok=%d err=%d (0x%08x) ret=%d t=%.2fs data=%s" % (
            dev, arg_slot, ok, err, err & 0xFFFFFFFF, ret, dt, data.hex()))
        parsed = parse_out(data)
        if ok and parsed:
            log("  parsed: type=%d path_off=%d path_len=%d path=%r" % parsed)
        if ok:
            break
        # only a fast failure (state stayed 0) is worth retrying with another device id;
        # a long wait means the slot was consumed (state 1 -> 2), stop.
        if dt > 2.0:
            log("  long call: slot state changed; stopping")
            break

    k32.CloseHandle(h)
    try:
        with open(r"C:\Users\Ignat\Downloads\Experiment\vsmart\vdrvroot_query.txt", "w", encoding="utf-8") as f:
            f.write("\n".join(out) + "\n")
    except Exception as e:
        print("report write failed %r" % e)
    return 0


if __name__ == "__main__":
    sys.exit(main())
