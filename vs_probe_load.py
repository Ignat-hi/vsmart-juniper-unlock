"""Call NtLoadDriver on FsDepends (the same service path ZwLoadDriver uses in vdrvroot)
and report the NTSTATUS.  Enables SeLoadDriverPrivilege first.
"""
import ctypes
from ctypes import wintypes as wt

class UNICODE_STRING(ctypes.Structure):
    _fields_ = [("Length", wt.USHORT), ("MaximumLength", wt.USHORT), ("Buffer", wt.LPWSTR)]

class LUID(ctypes.Structure):
    _fields_ = [("LowPart", wt.DWORD), ("HighPart", wt.LONG)]

class LUID_AND_ATTRIBUTES(ctypes.Structure):
    _fields_ = [("Luid", LUID), ("Attributes", wt.DWORD)]

class TOKEN_PRIVILEGES(ctypes.Structure):
    _fields_ = [("PrivilegeCount", wt.DWORD), ("Privileges", LUID_AND_ATTRIBUTES * 1)]

advapi = ctypes.WinDLL("advapi32", use_last_error=True)
k32 = ctypes.WinDLL("kernel32", use_last_error=True)
advapi.OpenProcessToken.argtypes = [wt.HANDLE, wt.DWORD, ctypes.POINTER(wt.HANDLE)]
advapi.LookupPrivilegeValueW.argtypes = [wt.LPCWSTR, wt.LPCWSTR, ctypes.POINTER(LUID)]
advapi.AdjustTokenPrivileges.argtypes = [wt.HANDLE, wt.BOOL, ctypes.POINTER(TOKEN_PRIVILEGES), wt.DWORD, ctypes.c_void_p, ctypes.c_void_p]
k32.GetCurrentProcess.restype = wt.HANDLE

tok = wt.HANDLE()
if not advapi.OpenProcessToken(k32.GetCurrentProcess(), 0x28, ctypes.byref(tok)):
    print("OpenProcessToken failed", ctypes.get_last_error())
luid = LUID()
if not advapi.LookupPrivilegeValueW(None, "SeLoadDriverPrivilege", ctypes.byref(luid)):
    print("LookupPrivilegeValue failed", ctypes.get_last_error())
tp = TOKEN_PRIVILEGES()
tp.PrivilegeCount = 1
tp.Privileges[0].Luid = luid
tp.Privileges[0].Attributes = 2  # SE_PRIVILEGE_ENABLED
ok = advapi.AdjustTokenPrivileges(tok, False, ctypes.byref(tp), 0, None, None)
print("AdjustTokenPrivileges ok=%s err=%d" % (bool(ok), ctypes.get_last_error()))

ntdll = ctypes.WinDLL("ntdll")
ntdll.NtLoadDriver.restype = ctypes.c_long
ntdll.NtLoadDriver.argtypes = [ctypes.POINTER(UNICODE_STRING)]
ntdll.RtlNtStatusToDosError.restype = wt.ULONG
ntdll.RtlNtStatusToDosError.argtypes = [ctypes.c_ulong]

path = r"\Registry\Machine\System\CurrentControlSet\Services\FsDepends"
buf = ctypes.create_unicode_buffer(path)
us = UNICODE_STRING()
us.Buffer = ctypes.cast(buf, wt.LPWSTR)
us.Length = len(path) * 2
us.MaximumLength = us.Length + 2
st = ntdll.NtLoadDriver(ctypes.byref(us))
print("NtLoadDriver(FsDepends) status = 0x%08x (%d) win32=%d" % (st & 0xFFFFFFFF, st, ntdll.RtlNtStatusToDosError(st & 0xFFFFFFFF)))
