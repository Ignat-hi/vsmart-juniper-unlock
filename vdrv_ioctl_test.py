import ctypes, ctypes.wintypes as w, sys, time

log = open(r"C:\Users\Ignat\Downloads\Experiment\vsmart\vdrv_ioctl_test.txt", "w")

def P(*a):
    s = " ".join(str(x) for x in a)
    print(s)
    log.write(s + "\n"); log.flush()

k32 = ctypes.WinDLL("kernel32", use_last_error=True)
k32.CreateFileW.restype = w.HANDLE
k32.CreateFileW.argtypes = [w.LPCWSTR, w.DWORD, w.DWORD, w.LPVOID, w.DWORD, w.DWORD, w.HANDLE]
k32.DeviceIoControl.argtypes = [w.HANDLE, w.DWORD, w.LPVOID, w.DWORD, w.LPVOID, w.DWORD, ctypes.POINTER(w.DWORD), w.LPVOID]
k32.DeviceIoControl.restype = w.BOOL
k32.CloseHandle.argtypes = [w.HANDLE]

path = r"\\.\GLOBAL\VDRVROOT"
h = k32.CreateFileW(path, 0xC0000000, 3, None, 3, 0, None)
P("CreateFileW(GENERIC_RW) handle =", hex(h if isinstance(h, int) else 0), "err =", ctypes.get_last_error())
if h is None or h == ctypes.c_void_p(-1).value or h == 2**64 - 1 or h == -1:
    h = k32.CreateFileW(path, 0x80000000, 3, None, 3, 0, None)
    P("CreateFileW(GENERIC_READ) handle =", hex(h if isinstance(h, int) else 0), "err =", ctypes.get_last_error())
if h is None or h == 2**64 - 1 or h == -1:
    P("FAILED to open device")
    sys.exit(1)

inbuf = (ctypes.c_ubyte * 32)()
outbuf = (ctypes.c_ubyte * 64)()
ret = w.DWORD(0)
t0 = time.time()
ok = k32.DeviceIoControl(h, 0x2D592C, inbuf, 32, outbuf, 64, ctypes.byref(ret), None)
err = ctypes.get_last_error()
ms = int((time.time() - t0) * 1000)
P("IOCTL 0x2D592C (2971948) -> ok =", bool(ok), "err =", err, "(0x%08X)" % err, "bytesReturned =", ret.value, "elapsed_ms =", ms)
P("out =", bytes(outbuf[:min(ret.value, 64)]).hex())
k32.CloseHandle(h)

time.sleep(2)
P("done")
log.close()
