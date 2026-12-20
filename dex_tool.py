#!/usr/bin/env python3
"""Minimal DEX (035-039) parser / disassembler for static inspection of Settings.apk."""
import struct
import sys

DATA = None
STRINGS = []
TYPES = []
PROTOS = []
FIELDS = []
METHODS = []
CLASSES = []          # list of dicts
CODE_TO_METHOD = {}   # code_off -> (class_desc, method_name, proto_sig, access)


def uleb(data, off):
    result = 0
    shift = 0
    while True:
        b = data[off]
        off += 1
        result |= (b & 0x7F) << shift
        if not (b & 0x80):
            break
        shift += 7
    return result, off


def sleb(data, off):
    result = 0
    shift = 0
    while True:
        b = data[off]
        off += 1
        result |= (b & 0x7F) << shift
        shift += 7
        if not (b & 0x80):
            if shift < 32 and (b & 0x40):
                result |= -(1 << shift)
            break
    return result, off


def decode_mutf8(data, off):
    _utf16_size, off = uleb(data, off)
    units = []
    while True:
        b = data[off]
        if b == 0:
            break
        if b < 0x80:
            units.append(b)
            off += 1
        elif (b & 0xE0) == 0xC0:
            b2 = data[off + 1]
            units.append(((b & 0x1F) << 6) | (b2 & 0x3F))
            off += 2
        elif (b & 0xF0) == 0xE0:
            b2 = data[off + 1]
            b3 = data[off + 2]
            units.append(((b & 0x0F) << 12) | ((b2 & 0x3F) << 6) | (b3 & 0x3F))
            off += 3
        else:
            units.append(0xFFFD)
            off += 1
    raw = struct.pack('<%dH' % len(units), *units)
    return raw.decode('utf-16-le', errors='replace'), off + 1


def load(path):
    global DATA, STRINGS, TYPES, PROTOS, FIELDS, METHODS, CLASSES, CODE_TO_METHOD
    DATA = data = open(path, 'rb').read()
    if data[:4] != b'dex\n':
        raise SystemExit('not a dex file')
    (str_size, str_off, type_size, type_off, proto_size, proto_off,
     field_size, field_off, meth_size, meth_off, cls_size, cls_off) = struct.unpack_from('<12I', data, 56)

    STRINGS = []
    for i in range(str_size):
        so = struct.unpack_from('<I', data, str_off + 4 * i)[0]
        STRINGS.append(decode_mutf8(data, so)[0])

    TYPES = [STRINGS[struct.unpack_from('<I', data, type_off + 4 * i)[0]] for i in range(type_size)]

    PROTOS = []
    for i in range(proto_size):
        shorty_idx, ret_type, params_off = struct.unpack_from('<III', data, proto_off + 12 * i)
        params = []
        if params_off:
            n = struct.unpack_from('<I', data, params_off)[0]
            for j in range(n):
                tidx = struct.unpack_from('<H', data, params_off + 4 + 2 * j)[0]
                params.append(TYPES[tidx])
        PROTOS.append((TYPES[ret_type], params))

    FIELDS = []
    for i in range(field_size):
        cidx, tidx, nidx = struct.unpack_from('<HHI', data, field_off + 8 * i)
        FIELDS.append((TYPES[cidx], STRINGS[nidx], TYPES[tidx]))

    METHODS = []
    for i in range(meth_size):
        cidx, pidx, nidx = struct.unpack_from('<HHI', data, meth_off + 8 * i)
        METHODS.append((TYPES[cidx], STRINGS[nidx], PROTOS[pidx]))

    CLASSES = []
    for i in range(cls_size):
        (cidx, access, super_idx, ifaces_off, src_idx, ann_off, data_off,
         sv_off) = struct.unpack_from('<8I', data, cls_off + 32 * i)
        cls = {
            'desc': TYPES[cidx], 'access': access,
            'super': TYPES[super_idx] if super_idx != 0xFFFFFFFF else None,
            'source': STRINGS[src_idx] if src_idx != 0xFFFFFFFF else None,
            'methods': [], 'static_fields': [], 'static_values_off': sv_off,
        }
        if data_off:
            off = data_off
            sf, off = uleb(data, off)
            inf, off = uleb(data, off)
            dm, off = uleb(data, off)
            vm, off = uleb(data, off)
            fidx = 0
            for _ in range(sf):
                d, off = uleb(data, off)
                _a, off = uleb(data, off)
                fidx += d
                cls['static_fields'].append(fidx)
            fidx = 0
            for _ in range(inf):
                d, off = uleb(data, off)
                _a, off = uleb(data, off)
                fidx += d
            for count in (dm, vm):
                midx = 0
                for _ in range(count):
                    diff, off = uleb(data, off)
                    acc, off = uleb(data, off)
                    code_off, off = uleb(data, off)
                    midx += diff
                    c, name, (ret, params) = METHODS[midx]
                    sig = '%s %s(%s)' % (ret, name, ','.join(params))
                    entry = (midx, sig, acc, code_off, cls['desc'])
                    cls['methods'].append(entry)
                    if code_off:
                        CODE_TO_METHOD[code_off] = (cls['desc'], name, sig, acc)
        CLASSES.append(cls)
    return data


def fmt_proto(idx):
    c, name, (ret, params) = METHODS[idx]
    return '%s->%s(%s)%s' % (c, name, ''.join(params), ret)


def fmt_field(idx):
    c, name, t = FIELDS[idx]
    return '%s->%s:%s' % (c, name, t)


# ----------------------------------------------------------------------------
# opcode table: (opcode, name, format)
# ----------------------------------------------------------------------------
_OPCODES = """
00 nop 10x|01 move 12x|02 move/from16 22x|03 move/16 32x|04 move-wide 12x|05 move-wide/from16 22x|06 move-wide/16 32x|07 move-object 12x|08 move-object/from16 22x|09 move-object/16 32x|0a move-result 11x|0b move-result-wide 11x|0c move-result-object 11x|0d move-exception 11x|0e return-void 10x|0f return 11x|10 return-wide 11x|11 return-object 11x|12 const/4 11n|13 const/16 21s|14 const 31i|15 const/high16 21h|16 const-wide/16 21s|17 const-wide/32 31i|18 const-wide 51l|19 const-wide/high16 21h|1a const-string 21c|1b const-string/jumbo 31c|1c const-class 21c|1d monitor-enter 11x|1e monitor-exit 11x|1f check-cast 21c|20 instance-of 22c|21 array-length 12x|22 new-instance 21c|23 new-array 22c|24 filled-new-array 35c|25 filled-new-array/range 3rc|26 fill-array-data 31t|27 throw 11x|28 goto 10t|29 goto/16 20t|2a goto/32 30t|2b packed-switch 31t|2c sparse-switch 31t|2d cmpl-float 23x|2e cmpg-float 23x|2f cmpl-double 23x|30 cmpg-double 23x|31 cmp-long 23x|32 if-eq 22t|33 if-ne 22t|34 if-lt 22t|35 if-ge 22t|36 if-gt 22t|37 if-le 22t|38 if-eqz 21t|39 if-nez 21t|3a if-ltz 21t|3b if-gez 21t|3c if-gtz 21t|3d if-lez 21t|40 unused_40 10x|41 unused_41 10x|42 unused_42 10x|43 unused_43 10x|44 aget 23x|45 aget-wide 23x|46 aget-object 23x|47 aget-boolean 23x|48 aget-byte 23x|49 aget-char 23x|4a aget-short 23x|4b aput 23x|4c aput-wide 23x|4d aput-object 23x|4e aput-boolean 23x|4f aput-byte 23x|50 aput-char 23x|51 aput-short 23x|52 iget 22c|53 iget-wide 22c|54 iget-object 22c|55 iget-boolean 22c|56 iget-byte 22c|57 iget-char 22c|58 iget-short 22c|59 iput 22c|5a iput-wide 22c|5b iput-object 22c|5c iput-boolean 22c|5d iput-byte 22c|5e iput-char 22c|5f iput-short 22c|60 sget 21c|61 sget-wide 21c|62 sget-object 21c|63 sget-boolean 21c|64 sget-byte 21c|65 sget-char 21c|66 sget-short 21c|67 sput 21c|68 sput-wide 21c|69 sput-object 21c|6a sput-boolean 21c|6b sput-byte 21c|6c sput-char 21c|6d sput-short 21c|6e invoke-virtual 35c|6f invoke-super 35c|70 invoke-direct 35c|71 invoke-static 35c|72 invoke-interface 35c|73 unused_73 10x|74 invoke-virtual/range 3rc|75 invoke-super/range 3rc|76 invoke-direct/range 3rc|77 invoke-static/range 3rc|78 invoke-interface/range 3rc|7b neg-int 12x|7c not-int 12x|7d neg-long 12x|7e not-long 12x|7f neg-float 12x|80 neg-double 12x|81 int-to-long 12x|82 int-to-float 12x|83 int-to-double 12x|84 long-to-int 12x|85 long-to-float 12x|86 long-to-double 12x|87 float-to-int 12x|88 float-to-long 12x|89 float-to-double 12x|8a double-to-int 12x|8b double-to-long 12x|8c double-to-float 12x|8d int-to-byte 12x|8e int-to-char 12x|8f int-to-short 12x|90 add-int 23x|91 sub-int 23x|92 mul-int 23x|93 div-int 23x|94 rem-int 23x|95 and-int 23x|96 or-int 23x|97 xor-int 23x|98 shl-int 23x|99 shr-int 23x|9a ushr-int 23x|9b add-long 23x|9c sub-long 23x|9d mul-long 23x|9e div-long 23x|9f rem-long 23x|a0 and-long 23x|a1 or-long 23x|a2 xor-long 23x|a3 shl-long 23x|a4 shr-long 23x|a5 ushr-long 23x|a6 add-float 23x|a7 sub-float 23x|a8 mul-float 23x|a9 div-float 23x|aa rem-float 23x|ab add-double 23x|ac sub-double 23x|ad mul-double 23x|ae div-double 23x|af rem-double 23x|b0 add-int/2addr 12x|b1 sub-int/2addr 12x|b2 mul-int/2addr 12x|b3 div-int/2addr 12x|b4 rem-int/2addr 12x|b5 and-int/2addr 12x|b6 or-int/2addr 12x|b7 xor-int/2addr 12x|b8 shl-int/2addr 12x|b9 shr-int/2addr 12x|ba ushr-int/2addr 12x|bb add-long/2addr 12x|bc sub-long/2addr 12x|bd mul-long/2addr 12x|be div-long/2addr 12x|bf rem-long/2addr 12x|c0 and-long/2addr 12x|c1 or-long/2addr 12x|c2 xor-long/2addr 12x|c3 shl-long/2addr 12x|c4 shr-long/2addr 12x|c5 ushr-long/2addr 12x|c6 add-float/2addr 12x|c7 sub-float/2addr 12x|c8 mul-float/2addr 12x|c9 div-float/2addr 12x|ca rem-float/2addr 12x|cb add-double/2addr 12x|cc sub-double/2addr 12x|cd mul-double/2addr 12x|ce div-double/2addr 12x|cf rem-double/2addr 12x|d0 add-int/lit16 22s|d1 rsub-int 22s|d2 mul-int/lit16 22s|d3 div-int/lit16 22s|d4 rem-int/lit16 22s|d5 and-int/lit16 22s|d6 or-int/lit16 22s|d7 xor-int/lit16 22s|d8 add-int/lit8 22b|d9 rsub-int/lit8 22b|da mul-int/lit8 22b|db div-int/lit8 22b|dc rem-int/lit8 22b|dd and-int/lit8 22b|de or-int/lit8 22b|df xor-int/lit8 22b|e0 shl-int/lit8 22b|e1 shr-int/lit8 22b|e2 ushr-int/lit8 22b|fa invoke-polymorphic 45cc|fb invoke-polymorphic/range 4rcc|fc invoke-custom 35c|fd invoke-custom/range 3rc|fe const-method-handle 21c|ff const-method-type 21c
"""
OP = {}
for part in _OPCODES.replace('\n', '').split('|'):
    if not part.strip():
        continue
    o, n, f = part.split()
    OP[int(o, 16)] = (n, f)

SIZE = {'10x': 1, '12x': 1, '11n': 1, '11x': 1, '10t': 1, '20t': 2, '22x': 2, '21t': 2,
        '21s': 2, '21h': 2, '21c': 2, '23x': 2, '22b': 2, '22t': 2, '22s': 2, '22c': 2,
        '30t': 3, '32x': 3, '31i': 3, '31t': 3, '31c': 3, '35c': 3, '3rc': 3, '51l': 5,
        '45cc': 4, '4rcc': 4}

TYPE_IDX_OPS = ('const-class', 'check-cast', 'new-instance', 'instance-of', 'new-array',
                'const-method-handle', 'const-method-type')
FIELD_OPS_PREFIX = ('iget', 'iput', 'sget', 'sput')


def s4(v):
    return v - 16 if v >= 8 else v


def s8(v):
    return v - 256 if v >= 128 else v


def s16(v):
    return v - 65536 if v >= 32768 else v


def s32(v):
    return v - (1 << 32) if v >= (1 << 31) else v


def s64(v):
    return v - (1 << 64) if v >= (1 << 63) else v


def code_insns(code_off):
    data = DATA
    regs, ins, outs, tries, dbg, n = struct.unpack_from('<HHHHII', data, code_off)
    insns = struct.unpack_from('<%dH' % n, data, code_off + 16)
    return regs, ins, outs, tries, insns


def disasm(code_off, show_tries=True):
    data = DATA
    regs, ins, outs, tries, insns = code_insns(code_off)
    n = len(insns)
    lines = []
    base = code_off + 16
    try_items = []
    if tries:
        toff = base + 2 * n + (2 if (n & 1) else 0)
        hoff = toff + 8 * tries
        hbase = hoff
        handler_count, hoff2 = uleb(data, hbase)
        handler_lists = {}
        p = hoff2
        for _ in range(handler_count):
            start_p = p
            size, p = sleb(data, p)
            pairs = []
            for _ in range(abs(size)):
                tidx, p = uleb(data, p)
                addr, p = uleb(data, p)
                pairs.append((TYPES[tidx], addr))
            catch_all = None
            if size <= 0:
                catch_all, p = uleb(data, p)
            handler_lists[start_p - hbase] = (pairs, catch_all)
        for i in range(tries):
            start, count, h_off = struct.unpack_from('<IHH', data, toff + 8 * i)
            pairs, catch_all = handler_lists.get(h_off, ([], None))
            try_items.append((start, start + count, pairs, catch_all))

    i = 0
    while i < n:
        unit = insns[i]
        opb = unit & 0xFF
        hi = (unit >> 8) & 0xFF
        # payload pseudo-instructions
        if unit == 0x0100:  # packed-switch payload
            if i + 3 >= n:
                lines.append('  %04x: packed-switch-payload [TRUNCATED]' % i); break
            size = insns[i + 1] | (insns[i + 2] << 16)
            if i + 4 + 4 * size > n:
                lines.append('  %04x: packed-switch-payload size=%d [OOB]' % (i, size)); break
            first_key = struct.unpack_from('<i', struct.pack('<HH', insns[i + 3], insns[i + 4]))[0]
            tgt = []
            for k in range(size):
                off = i + 5 + 2 * size + 2 * k
                val = struct.unpack_from('<i', struct.pack('<HH', insns[off], insns[off + 1]))[0]
                tgt.append(val)
            lines.append('  %04x: packed-switch-payload size=%d first_key=%d targets=%s' % (i, size, first_key, tgt))
            i += 4 + 4 * size
            continue
        if unit == 0x0200:  # sparse-switch payload
            if i + 3 >= n:
                lines.append('  %04x: sparse-switch-payload [TRUNCATED]' % i); break
            size = insns[i + 1] | (insns[i + 2] << 16)
            if i + 3 + 4 * size > n:
                lines.append('  %04x: sparse-switch-payload size=%d [OOB]' % (i, size)); break
            keys = []
            tgts = []
            for k in range(size):
                off = i + 3 + 2 * k
                keys.append(struct.unpack_from('<i', struct.pack('<HH', insns[off], insns[off + 1]))[0])
            for k in range(size):
                off = i + 3 + 2 * size + 2 * k
                tgts.append(struct.unpack_from('<i', struct.pack('<HH', insns[off], insns[off + 1]))[0])
            lines.append('  %04x: sparse-switch-payload size=%d keys=%s targets=%s' % (i, size, keys, tgts))
            i += 2 + 4 * size
            continue
        if unit == 0x0300:  # fill-array-data payload
            if i + 3 >= n:
                lines.append('  %04x: fill-array-data-payload [TRUNCATED]' % i); break
            ew = insns[i + 1]
            size = insns[i + 2] | (insns[i + 3] << 16)
            if i + 4 + (ew * size + 1) // 2 > n:
                lines.append('  %04x: fill-array-data-payload width=%d size=%d [OOB]' % (i, ew, size)); break
            total_bytes = ew * size
            units = (total_bytes + 1) // 2
            lines.append('  %04x: fill-array-data-payload width=%d size=%d' % (i, ew, size))
            i += 4 + units
            continue
        if opb not in OP:
            lines.append('  %04x: %04x (unknown opcode)' % (i, unit))
            i += 1
            continue
        name, fmt = OP[opb]
        sz = SIZE[fmt]
        if i + sz > n:
            lines.append('  %04x: %04x %s [TRUNCATED]' % (i, unit, name))
            break
        w1 = insns[i + 1] if sz >= 2 else 0
        w2 = insns[i + 2] if sz >= 3 else 0
        w3 = insns[i + 3] if sz >= 4 else 0
        args = ''
        if fmt == '10x':
            args = ''
        elif fmt == '12x':
            args = 'v%d, v%d' % (hi & 0xF, hi >> 4)
        elif fmt == '11n':
            args = 'v%d, #%d' % (hi & 0xF, s4(hi >> 4))
        elif fmt == '11x':
            args = 'v%d' % hi
        elif fmt == '10t':
            args = '-> L%04x' % (i + s8(hi))
        elif fmt == '20t':
            args = '-> L%04x' % (i + s16(w1))
        elif fmt == '22x':
            args = 'v%d, v%d' % (hi, w1)
        elif fmt == '21t':
            args = 'v%d, -> L%04x' % (hi, i + s16(w1))
        elif fmt == '21s':
            args = 'v%d, #%d' % (hi, s16(w1))
        elif fmt == '21h':
            if name.startswith('const-wide'):
                args = 'v%d, #%d' % (hi, s16(w1) << 48)
            else:
                args = 'v%d, #%d' % (hi, s16(w1) << 16)
        elif fmt == '21c':
            idx = w1
            if name == 'const-string':
                args = 'v%d, "%s"' % (hi, STRINGS[idx])
            elif name in TYPE_IDX_OPS:
                args = 'v%d, %s' % (hi, TYPES[idx])
            elif name.startswith(FIELD_OPS_PREFIX):
                args = 'v%d, %s' % (hi, fmt_field(idx))
            else:
                args = 'v%d, @%d' % (hi, idx)
        elif fmt == '23x':
            args = 'v%d, v%d, v%d' % (hi, w1 & 0xFF, w1 >> 8)
        elif fmt == '22b':
            args = 'v%d, v%d, #%d' % (hi, w1 & 0xFF, s8(w1 >> 8))
        elif fmt == '22t':
            args = 'v%d, v%d, -> L%04x' % (hi >> 4, hi & 0xF, i + s16(w1))
        elif fmt == '22s':
            args = 'v%d, v%d, #%d' % (hi >> 4, hi & 0xF, s16(w1))
        elif fmt == '22c':
            idx = w1
            if name in TYPE_IDX_OPS:
                args = 'v%d, v%d, %s' % (hi & 0xF, hi >> 4, TYPES[idx])
            elif name.startswith(FIELD_OPS_PREFIX):
                args = 'v%d, v%d, %s' % (hi & 0xF, hi >> 4, fmt_field(idx))
            else:
                args = 'v%d, v%d, @%d' % (hi & 0xF, hi >> 4, idx)
        elif fmt == '30t':
            off = struct.unpack_from('<i', struct.pack('<HH', w1, w2))[0]
            args = '-> L%04x' % (i + off)
        elif fmt == '32x':
            args = 'v%d, v%d' % (w1, w2)
        elif fmt == '31i':
            val = struct.unpack_from('<i', struct.pack('<HH', w1, w2))[0]
            args = 'v%d, #%d' % (hi, val)
        elif fmt == '31t':
            off = struct.unpack_from('<i', struct.pack('<HH', w1, w2))[0]
            args = 'v%d, -> L%04x' % (hi, i + off)
        elif fmt == '31c':
            idx = w1 | (w2 << 16)
            if name == 'const-string/jumbo':
                args = 'v%d, "%s"' % (hi, STRINGS[idx])
            else:
                args = 'v%d, @%d' % (hi, idx)
        elif fmt == '35c':
            midx = w1
            count = hi >> 4
            g = hi & 0xF
            c = w2 & 0xF
            d = (w2 >> 4) & 0xF
            e = (w2 >> 8) & 0xF
            f = (w2 >> 12) & 0xF
            regs_ = [c, d, e, f, g][:count]
            callee = fmt_proto(midx) if name != 'invoke-custom' else 'call_site@%d' % midx
            args = '{%s}, %s' % (', '.join('v%d' % r for r in regs_), callee)
        elif fmt == '3rc':
            midx = w1
            count = hi
            first = w2
            callee = fmt_proto(midx) if not name.endswith('/range') or 'custom' not in name else 'call_site@%d' % midx
            args = '{%s}, %s' % (', '.join('v%d' % r for r in range(first, first + count)), callee)
        elif fmt == '51l':
            val = struct.unpack_from('<q', struct.pack('<HHHH', w1, w2, w3, insns[i + 4]))[0]
            args = 'v%d, #%d' % (hi, val)
        elif fmt == '45cc':
            midx = w1
            count = hi >> 4
            g = hi & 0xF
            c = w2 & 0xF
            d = (w2 >> 4) & 0xF
            e = (w2 >> 8) & 0xF
            f = (w2 >> 12) & 0xF
            regs_ = [c, d, e, f, g][:count]
            args = '{%s}, %s, proto %s' % (', '.join('v%d' % r for r in regs_), fmt_proto(midx), PROTOS[w3])
        elif fmt == '4rcc':
            midx = w1
            count = hi
            first = w2
            args = '{%s}, %s, proto %s' % (', '.join('v%d' % r for r in range(first, first + count)), fmt_proto(midx), PROTOS[w3])
        # annotate try coverage
        try_note = ''
        if show_tries:
            for (s, e, pairs, ca) in try_items:
                if s <= i < e:
                    try_note = '  [try]'
        lines.append('  %04x: %04x %-20s %s%s' % (i, unit, name, args, try_note))
        i += sz
    if show_tries and try_items:
        lines.append('  -- try/catch items --')
        for (s, e, pairs, ca) in try_items:
            lines.append('    try L%04x..L%04x handlers=%s catch_all=%s' % (
                s, e, [(t, 'L%04x' % a) for t, a in pairs], ('L%04x' % ca) if ca is not None else None))
    return lines, (regs, ins, outs)


def method_info(cls_entry):
    return cls_entry


def parse_encoded_value(off):
    """returns (value, new_off). value: ('string', idx) / ('array', [..]) / ('int', n) / ('null',) / ('bool', b) / other"""
    data = DATA
    b = data[off]
    off += 1
    vtype = b & 0x1F
    arg = b >> 5
    nbytes = arg + 1
    if vtype == 0x17:  # VALUE_STRING
        idx = int.from_bytes(data[off:off + nbytes], 'little')
        return ('string', idx), off + nbytes
    if vtype == 0x1C:  # VALUE_ARRAY
        size, off = uleb(data, off)
        arr = []
        for _ in range(size):
            v, off = parse_encoded_value(off)
            arr.append(v)
        return ('array', arr), off
    if vtype == 0x1E:  # NULL
        return ('null',), off
    if vtype == 0x1F:  # BOOLEAN
        return ('bool', bool(arg)), off
    if vtype in (0x00, 0x02, 0x03, 0x04, 0x06):
        val = int.from_bytes(data[off:off + nbytes], 'little', signed=(vtype in (0x00, 0x02, 0x04, 0x06)))
        return ('int', val), off + nbytes
    if vtype in (0x15, 0x16, 0x18, 0x19, 0x1A, 0x1B):
        val = int.from_bytes(data[off:off + nbytes], 'little')
        return ('idx_%02x' % vtype, val), off + nbytes
    return ('raw_%02x' % vtype, None), off + nbytes


def parse_static_values(off):
    if not off:
        return []
    size, p = uleb(DATA, off)
    vals = []
    for _ in range(size):
        v, p = parse_encoded_value(p)
        vals.append(v)
    return vals


def value_contains_string(val, ts):
    if val[0] == 'string':
        return val[1] in ts
    if val[0] == 'array':
        return any(value_contains_string(x, ts) for x in val[1])
    return False


def find_string_idx(text, exact=True):
    out = []
    for i, s in enumerate(STRINGS):
        if (s == text) if exact else (text in s):
            out.append(i)
    return out


def main():
    if len(sys.argv) < 3:
        print('usage: dex_tool.py <dex> <cmd> [args]')
        print('cmds: strings <substr> | classes <substr> | xrefs <exact-string> | disasm <class-substr> [method-substr] | methods <class-substr>')
        return
    load(sys.argv[1])
    cmd = sys.argv[2]
    if cmd == 'strings':
        for i, s in enumerate(STRINGS):
            if sys.argv[3].lower() in s.lower():
                print(i, repr(s))
    elif cmd == 'classes':
        sub = sys.argv[3]
        for c in CLASSES:
            if sub in c['desc']:
                print(c['desc'], 'super=', c['super'], 'src=', c['source'])
    elif cmd == 'methods':
        sub = sys.argv[3]
        for c in CLASSES:
            if sub in c['desc']:
                print('CLASS', c['desc'], 'super=', c['super'])
                for (midx, sig, acc, code, desc) in c['methods']:
                    print('   ', hex(acc), sig, 'code_off=%s' % (hex(code) if code else None))
    elif cmd == 'xrefs':
        targets = [int(x) for x in sys.argv[3].split(',')] if sys.argv[3].startswith('#') else None
        if targets is None:
            needle = sys.argv[3]
            if sys.argv[4:5] == ['substr']:
                targets = find_string_idx(needle, exact=False)
            else:
                targets = find_string_idx(needle, exact=True)
        tset = set(targets)
        print('target string indices:', [(t, STRINGS[t]) for t in targets])
        hits = []
        for code_off, (cdesc, mname, sig, acc) in CODE_TO_METHOD.items():
            regs, ins, outs, tries, insns = code_insns(code_off)
            for i in range(len(insns) - 1):
                unit = insns[i]
                opb = unit & 0xFF
                if opb == 0x1A:  # const-string
                    if insns[i + 1] in tset:
                        hits.append((code_off, cdesc, sig, i, 'const-string', insns[i + 1]))
                elif opb == 0x1B:  # const-string/jumbo
                    if i + 2 < len(insns) and (insns[i + 1] | (insns[i + 2] << 16)) in tset:
                        hits.append((code_off, cdesc, sig, i, 'const-string/jumbo',
                                     insns[i + 1] | (insns[i + 2] << 16)))
        seen = set()
        for code_off, cdesc, sig, i, kind, sidx in hits:
            key = (cdesc, sig)
            print('HIT %s %s @L%04x %s "%s" code_off=%s' % (cdesc, sig, i, kind, STRINGS[sidx], hex(code_off)))
            seen.add(key)
        print('total hits:', len(hits), 'distinct methods:', len(seen))
    elif cmd == 'strrefs':
        needle = sys.argv[3]
        tset = set(find_string_idx(needle, exact=True))
        if not tset:
            tset = set(find_string_idx(needle, exact=False))
        print('string indices:', [(t, STRINGS[t]) for t in sorted(tset)])
        field_ids = set()
        for c in CLASSES:
            if c['static_values_off']:
                vals = parse_static_values(c['static_values_off'])
                for n, v in enumerate(vals):
                    if value_contains_string(v, tset):
                        fidx = c['static_fields'][n] if n < len(c['static_fields']) else None
                        fdesc = fmt_field(fidx) if fidx is not None else '?'
                        print('STATIC_VALUE %s field[%d]=%s value=%s' % (c['desc'], n, fdesc, v))
                        if fidx is not None:
                            field_ids.add(fidx)
        for code_off, (cdesc, mname, sig, acc) in CODE_TO_METHOD.items():
            regs, ins, outs, tries, insns = code_insns(code_off)
            for i in range(len(insns)):
                u = insns[i]
                opb = u & 0xFF
                if opb == 0x1A and i + 1 < len(insns) and insns[i + 1] in tset:
                    print('CODE const-string "%s" in %s :: %s @L%04x' % (STRINGS[insns[i + 1]], cdesc, sig, i))
                elif opb == 0x1B and i + 2 < len(insns):
                    idx = insns[i + 1] | (insns[i + 2] << 16)
                    if idx in tset:
                        print('CODE const-string/jumbo "%s" in %s :: %s @L%04x' % (STRINGS[idx], cdesc, sig, i))
                elif 0x60 <= opb <= 0x6D and i + 1 < len(insns) and insns[i + 1] in field_ids:
                    print('CODE %s %s in %s :: %s @L%04x' % (OP[opb][0], fmt_field(insns[i + 1]), cdesc, sig, i))
                elif 0x52 <= opb <= 0x5F and i + 1 < len(insns) and insns[i + 1] in field_ids:
                    print('CODE %s %s in %s :: %s @L%04x' % (OP[opb][0], fmt_field(insns[i + 1]), cdesc, sig, i))
        print('field_ids:', [(f, fmt_field(f)) for f in field_ids])
    elif cmd == 'fieldxrefs':
        fids = set(int(x) for x in sys.argv[3].split(','))
        for code_off, (cdesc, mname, sig, acc) in CODE_TO_METHOD.items():
            regs, ins, outs, tries, insns = code_insns(code_off)
            for i in range(len(insns) - 1):
                opb = insns[i] & 0xFF
                if (0x60 <= opb <= 0x6D or 0x52 <= opb <= 0x5F) and insns[i + 1] in fids:
                    print('CODE %s %s in %s :: %s @L%04x code_off=%s' % (
                        OP[opb][0], fmt_field(insns[i + 1]), cdesc, sig, i, hex(code_off)))
    elif cmd == 'disasm':
        csub = sys.argv[3]
        msub = sys.argv[4] if len(sys.argv) > 4 else ''
        for c in CLASSES:
            if csub in c['desc']:
                for (midx, sig, acc, code, desc) in c['methods']:
                    if msub and msub not in sig:
                        continue
                    print('\n===== %s :: %s  (access=%s, code_off=%s) =====' % (c['desc'], sig, hex(acc), hex(code) if code else None))
                    if not code:
                        print('  (no code)')
                        continue
                    lines, regs = disasm(code)
                    print('  regs=%d ins=%d outs=%d' % regs)
                    for ln in lines:
                        print(ln)


if __name__ == '__main__':
    main()
