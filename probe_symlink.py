import ctypes
import ctypes.wintypes as wt

nt = ctypes.WinDLL("ntdll")


class UNICODE_STRING(ctypes.Structure):
    _fields_ = [("Length", wt.USHORT), ("MaximumLength", wt.USHORT), ("Buffer", wt.LPWSTR)]


class OBJECT_ATTRIBUTES(ctypes.Structure):
    _fields_ = [("Length", wt.ULONG), ("RootDirectory", wt.HANDLE), ("ObjectName", ctypes.POINTER(UNICODE_STRING)),
                ("Attributes", wt.ULONG), ("SecurityDescriptor", ctypes.c_void_p), ("SecurityQualityOfService", ctypes.c_void_p)]


def check(name):
    b = ctypes.create_unicode_buffer(name)
    us = UNICODE_STRING()
    us.Buffer = ctypes.cast(b, wt.LPWSTR)
    us.Length = len(name) * 2
    us.MaximumLength = us.Length + 2
    oa = OBJECT_ATTRIBUTES()
    oa.Length = ctypes.sizeof(OBJECT_ATTRIBUTES)
    oa.ObjectName = ctypes.pointer(us)
    oa.Attributes = 0x40
    h = wt.HANDLE()
    st = nt.NtOpenSymbolicLinkObject(ctypes.byref(h), 1, ctypes.byref(oa))
    print("%-24s open status=0x%08x" % (name, st & 0xFFFFFFFF))
    if st == 0:
        buf = ctypes.create_unicode_buffer(260)
        us2 = UNICODE_STRING()
        us2.Buffer = ctypes.cast(buf, wt.LPWSTR)
        us2.MaximumLength = 520
        rl = wt.ULONG(0)
        st2 = nt.NtQuerySymbolicLinkObject(h, ctypes.byref(us2), ctypes.byref(rl))
        print("    target status=0x%08x %r" % (st2 & 0xFFFFFFFF, buf.value))
        nt.NtClose(h)


for n in (r"\??\VHDMP", r"\DosDevices\VHDMP", r"\??\GLOBAL\VDRVROOT"):
    check(n)
