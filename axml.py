#!/usr/bin/env python3
"""Tiny Android binary XML (AXML) dumper: prints elements + attributes."""
import struct, sys

def parse_pool(d, off):
    typ, hsz, size = struct.unpack_from('<HHI', d, off)
    cnt, styc, flags, soff, stos = struct.unpack_from('<IIIII', d, off + 8)
    utf8 = (flags & 0x100) != 0
    offs = struct.unpack_from('<%dI' % cnt, d, off + hsz)
    base = off + soff
    out = []
    for o in offs:
        p = base + o
        if utf8:
            # length: 1 or 2 bytes (utf16 length), then byte length 1 or 2 bytes
            x = d[p]; p += 1
            if x & 0x80: p += 1
            n = d[p]; p += 1
            if n & 0x80:
                n = ((n & 0x7f) << 8) | d[p]; p += 1
            out.append(d[p:p + n].decode('utf-8', 'replace'))
        else:
            n = struct.unpack_from('<H', d, p)[0]; p += 2
            if n & 0x8000:
                n = ((n & 0x7fff) << 16) | struct.unpack_from('<H', d, p)[0]; p += 2
            out.append(d[p:p + 2 * n].decode('utf-16-le', 'replace'))
    return out

def dump(path):
    d = open(path, 'rb').read()
    assert struct.unpack_from('<H', d, 0)[0] == 3, 'not AXML'
    pos = struct.unpack_from('<H', d, 2)[0]
    strings = []
    depth = 0
    total = len(d)
    while pos + 8 <= total:
        typ, hsz, size = struct.unpack_from('<HHI', d, pos)
        if size < 8: break
        if typ == 0x0001:
            strings = parse_pool(d, pos)
        elif typ == 0x0102:  # start element
            ns, name = struct.unpack_from('<II', d, pos + 16)
            astart, asize, acount = struct.unpack_from('<HHH', d, pos + 24)
            attrs = []
            for i in range(acount):
                ao = pos + 16 + astart + i * asize
                ns_i, name_i, raw_i = struct.unpack_from('<III', d, ao)
                tsize, res0, dtype, data = struct.unpack_from('<HBBI', d, ao + 12)
                an = strings[name_i] if name_i < len(strings) else '?'
                if raw_i != 0xFFFFFFFF and raw_i < len(strings):
                    val = repr(strings[raw_i])
                elif dtype == 0x12:  # boolean
                    val = 'true' if data else 'false'
                elif dtype == 0x10:
                    val = str(struct.unpack('<i', struct.pack('<I', data))[0])
                elif dtype == 0x01:
                    val = '@0x%08x' % data
                elif dtype == 0x03:
                    val = repr(strings[data]) if data < len(strings) else 'str#%d' % data
                else:
                    val = '0x%x(t%d)' % (data, dtype)
                attrs.append('%s=%s' % (an, val))
            nm = strings[name] if name < len(strings) else '?'
            print('  ' * depth + '<' + nm + (' ' + ' '.join(attrs) if attrs else '') + '>')
            depth += 1
        elif typ == 0x0103:
            depth = max(0, depth - 1)
        pos += size

if __name__ == '__main__':
    dump(sys.argv[1])
