import ctypes
import os

k32 = ctypes.WinDLL("kernel32", use_last_error=True)
k32.CreateFileW.restype = ctypes.c_void_p
k32.CreateFileW.argtypes = [ctypes.c_wchar_p, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_void_p]
k32.CloseHandle.argtypes = [ctypes.c_void_p]

os.makedirs(r"E:\wsl\vdtest", exist_ok=True)
p = r"E:\wsl\vdtest\t2.vhdx"
with open(p, "wb") as f:
    f.write(b"\0" * 1024)

names = [
    "\\\\.\\VHDMP",
    "\\\\.\\VHDMP\\" + p,
    "\\??\\VHDMP",
    "\\??\\VHDMP\\" + p,
    "\\\\.\\GLOBAL\\VDRVROOT",
]
for name in names:
    h = k32.CreateFileW(name, 0xC0000000, 7, None, 3, 0, None)
    hx = hex(h) if h and h != ctypes.c_void_p(-1).value else repr(h)
    err = ctypes.get_last_error()
    print("%-45s -> handle=%s err=%d" % (name, hx, err))
    if h and h != ctypes.c_void_p(-1).value:
        k32.CloseHandle(ctypes.c_void_p(h))
os.remove(p)
