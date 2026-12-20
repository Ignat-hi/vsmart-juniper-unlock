import ctypes
import ctypes.wintypes as wt
import sys

nt = ctypes.WinDLL("ntdll")


class UNICODE_STRING(ctypes.Structure):
    _fields_ = [("Length", wt.USHORT), ("MaximumLength", wt.USHORT), ("Buffer", wt.LPWSTR)]


class OBJECT_ATTRIBUTES(ctypes.Structure):
    _fields_ = [("Length", wt.ULONG), ("RootDirectory", wt.HANDLE), ("ObjectName", ctypes.POINTER(UNICODE_STRING)),
                ("Attributes", wt.ULONG), ("SecurityDescriptor", ctypes.c_void_p), ("SecurityQualityOfService", ctypes.c_void_p)]


def ustr(s):
    b = ctypes.create_unicode_buffer(s)
    u = UNICODE_STRING()
    u.Buffer = ctypes.cast(b, wt.LPWSTR)
    u.Length = len(s) * 2
    u.MaximumLength = u.Length + 2
    return u, b


def main():
    dirname = sys.argv[1] if len(sys.argv) > 1 else r"\??"
    filt = (sys.argv[2] if len(sys.argv) > 2 else "vhd").lower()
    us, _keep = ustr(dirname)
    oa = OBJECT_ATTRIBUTES()
    oa.Length = ctypes.sizeof(OBJECT_ATTRIBUTES)
    oa.ObjectName = ctypes.pointer(us)
    oa.Attributes = 0x40  # OBJ_CASE_INSENSITIVE
    h = wt.HANDLE()
    st = nt.NtOpenDirectoryObject(ctypes.byref(h), 0x1, ctypes.byref(oa))
    print("NtOpenDirectoryObject(%s) status=0x%08x" % (dirname, st & 0xFFFFFFFF))
    if st != 0:
        return
    buf = ctypes.create_string_buffer(0x10000)
    ctx = wt.ULONG(0)
    while True:
        rlen = wt.ULONG(0)
        st = nt.NtQueryDirectoryObject(h, buf, len(buf), 0, 0, ctypes.byref(ctx), ctypes.byref(rlen))
        if st & 0xFFFFFFFF not in (0, 0x80000005):  # STATUS_NO_MORE_ENTRIES
            print("query status=0x%08x" % (st & 0xFFFFFFFF))
            break
        off = 0
        while True:
            # OBJECT_DIRECTORY_INFORMATION: UNICODE_STRING Name; UNICODE_STRING TypeName;
            name_len, name_max, name_buf = ctypes.c_uint16.from_buffer_copy(buf.raw, off).value, ctypes.c_uint16.from_buffer_copy(buf.raw, off + 2).value, ctypes.c_uint64.from_buffer_copy(buf.raw, off + 8).value
            type_len, type_max, type_buf = ctypes.c_uint16.from_buffer_copy(buf.raw, off + 16).value, ctypes.c_uint16.from_buffer_copy(buf.raw, off + 18).value, ctypes.c_uint64.from_buffer_copy(buf.raw, off + 24).value
            if name_len == 0 and name_buf == 0:
                break
            name = ctypes.wstring_at(name_buf, name_len // 2)
            typ = ctypes.wstring_at(type_buf, type_len // 2) if type_buf else ""
            if filt in name.lower() or filt in typ.lower():
                print("  %-40s %s" % (name, typ))
            off += 32
        if st & 0xFFFFFFFF == 0x80000005 or ctx.value == 0:
            break
    nt.NtClose(h)


if __name__ == "__main__":
    main()
