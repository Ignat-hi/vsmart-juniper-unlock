#!/usr/bin/env python3
"""Juniper AVB "testkey" boot image builder.

The top-level vbmeta of the Vsmart Joy 4 (juniper) is signed with the AOSP
test key (RSA-4096).  The ABL's ValidateVbmetaPublicKey() trusts that exact
public-key blob, so a modified boot image can be authorised on a locked
device by re-signing only the top-level vbmeta and keeping every other
descriptor intact.

Steps:
  1. parse the stock boot partition image (header v2, page 4096),
  2. unpack the first-stage ramdisk (gzip + cpio newc), rename /init to
     /init.real and add the wrapper binary as /init,
  3. repack the ramdisk and rebuild the boot image (same kernel/dtb/header,
     new ramdisk_size, recomputed mkbootimg id),
  4. patch the HASH "boot" descriptor of the stock top-level vbmeta
     (image_size + digest = sha256(salt || new boot image), stock salt),
  5. recompute the vbmeta authentication hash and re-sign it with the AOSP
     testkey_rsa4096 private key (RSA-4096 PKCS#1 v1.5 / SHA-256),
  6. verify everything and write boot_new.img + vbmeta_new.img.

Usage:
  python build_boot_vbmeta.py --boot-stock boot_stock.img \
      --vbmeta-stock vbmeta.img --wrapper init_wrapper \
      --key testkey_rsa4096.pem --out-dir out
"""
import argparse
import gzip
import hashlib
import os
import struct
import sys
from typing import NoReturn

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa

PAGE = 4096
HDR_PAGE = 4096
VBMETA_PART_SIZE = 65536
AVB0_HDR = 256
BOOT_IMG_MAGIC = b'ANDROID!'
CHAIN_DESC_SIZE = 76


def al(x, pg=PAGE):
    return (x + pg - 1) // pg * pg


def die(msg: str) -> NoReturn:
    print('FAIL: ' + msg)
    sys.exit(1)


# ----------------------------------------------------------------------------
# boot image
# ----------------------------------------------------------------------------
def parse_boot(data):
    if len(data) < HDR_PAGE or data[:8] != BOOT_IMG_MAGIC:
        die('not an Android boot image')
    h = data[:HDR_PAGE]
    v = struct.unpack_from('<10I', h, 8)
    f = dict(kernel_size=v[0], kernel_addr=v[1], ramdisk_size=v[2], ramdisk_addr=v[3],
             second_size=v[4], second_addr=v[5], tags_addr=v[6], page_size=v[7],
             header_version=v[8], os_version=v[9])
    if f['page_size'] != PAGE:
        die('unexpected page size %d' % f['page_size'])
    f['recovery_dtbo_size'] = struct.unpack_from('<I', h, 1632)[0]
    f['recovery_dtbo_offset'] = struct.unpack_from('<Q', h, 1636)[0]
    f['header_size'] = struct.unpack_from('<I', h, 1644)[0]
    if f['header_version'] >= 2:
        f['dtb_size'] = struct.unpack_from('<I', h, 1648)[0]
        f['dtb_addr'] = struct.unpack_from('<Q', h, 1652)[0]
    else:
        f['dtb_size'] = 0
        f['dtb_addr'] = 0
    if f['second_size'] != 0 or f['recovery_dtbo_size'] != 0:
        die('second/recovery_dtbo sections are not supported by this builder')
    off = HDR_PAGE
    kernel = data[off:off + f['kernel_size']]
    off += al(f['kernel_size'])
    ramdisk = data[off:off + f['ramdisk_size']]
    off += al(f['ramdisk_size'])
    dtb = data[off:off + f['dtb_size']]
    off += al(f['dtb_size'])
    f['image_size'] = off
    return f, h, kernel, ramdisk, dtb


def mkbootimg_id(kernel, ramdisk, dtb):
    """AOSP android-10 mkbootimg.py update_sha() sequence (header v2):
    per section data + u32le(size); missing sections contribute u32le(0)."""
    s = hashlib.sha1()
    for sec in (kernel, ramdisk, None, None, dtb):
        if sec is None:
            s.update(struct.pack('<I', 0))
        else:
            s.update(sec)
            s.update(struct.pack('<I', len(sec)))
    return s.digest() + b'\x00' * 12  # 32-byte id field


def build_boot(header, kernel, dtb, new_ramdisk_gz):
    hdr = bytearray(header)
    struct.pack_into('<I', hdr, 16, len(new_ramdisk_gz))  # ramdisk_size
    hdr[576:608] = mkbootimg_id(kernel, new_ramdisk_gz, dtb)
    img = bytearray()
    img += hdr
    img += kernel
    img += b'\x00' * (al(len(kernel)) - len(kernel))
    img += new_ramdisk_gz
    img += b'\x00' * (al(len(new_ramdisk_gz)) - len(new_ramdisk_gz))
    img += dtb
    img += b'\x00' * (al(len(dtb)) - len(dtb))
    return bytes(img)


# ----------------------------------------------------------------------------
# cpio newc
# ----------------------------------------------------------------------------
def cpio_parse(raw):
    ents = []
    pos = 0
    while True:
        hdr = raw[pos:pos + 110]
        if hdr[:6] not in (b'070701', b'070702'):
            die('bad cpio magic at %d' % pos)
        f = [int(hdr[6 + 8 * i:6 + 8 * i + 8], 16) for i in range(13)]
        ino, mode, uid, gid, nlink, mtime, fsz, dmaj, dmin, rmaj, rmin, nsz, _chk = f
        name = raw[pos + 110:pos + 110 + nsz - 1].decode('utf-8')
        doff = (pos + 110 + nsz + 3) & ~3
        data = raw[doff:doff + fsz]
        ents.append(dict(ino=ino, mode=mode, uid=uid, gid=gid, nlink=nlink, mtime=mtime,
                         devmajor=dmaj, devminor=dmin, rdevmajor=rmaj, rdevminor=rmin,
                         name=name, data=data))
        pos = (doff + fsz + 3) & ~3
        if name == 'TRAILER!!!':
            break
    return ents


def cpio_build(ents):
    out = bytearray()
    for e in ents:
        name = e['name'].encode('utf-8') + b'\x00'
        data = e['data']
        hdr = b'070701' + b''.join(b'%08x' % v for v in (
            e['ino'], e['mode'], e['uid'], e['gid'], e['nlink'], e['mtime'], len(data),
            e['devmajor'], e['devminor'], e['rdevmajor'], e['rdevminor'], len(name), 0))
        out += hdr + name
        while len(out) % 4:
            out += b'\x00'
        out += data
        while len(out) % 4:
            out += b'\x00'
    while len(out) % 512:
        out += b'\x00'
    return bytes(out)


def repack_ramdisk(stock_ramdisk_gz, wrapper_path):
    raw = gzip.decompress(stock_ramdisk_gz)
    ents = cpio_parse(raw)
    names = [e['name'] for e in ents]
    if 'init' not in names:
        die('ramdisk has no /init')
    if 'init.real' in names:
        die('ramdisk already contains /init.real (not a stock ramdisk?)')
    wrapper = open(wrapper_path, 'rb').read()
    if wrapper[:4] != b'\x7fELF' or wrapper[4] != 2 or int.from_bytes(wrapper[18:20], 'little') != 183:
        die('wrapper is not an aarch64 ELF')
    max_ino = max(e['ino'] for e in ents)
    trailer = ents[-1]
    body = ents[:-1]
    for e in body:
        if e['name'] == 'init':
            e['name'] = 'init.real'
    new_init = dict(ino=max_ino + 1, mode=0o100755, uid=0, gid=0, nlink=1, mtime=0,
                    devmajor=0, devminor=0, rdevmajor=0, rdevminor=0,
                    name='init', data=wrapper)
    ents2 = body + [new_init, trailer]
    raw2 = cpio_build(ents2)
    gz2 = gzip.compress(raw2, compresslevel=9, mtime=0)
    # round-trip sanity
    ents3 = cpio_parse(gzip.decompress(gz2))
    d = {e['name']: e for e in ents3}
    if d['init']['data'] != wrapper:
        die('ramdisk round-trip: /init mismatch')
    if hashlib.sha256(d['init.real']['data']).digest() != hashlib.sha256(
            next(e for e in ents if e['name'] in ('init.real', 'init'))['data']).digest():
        die('ramdisk round-trip: /init.real mismatch')
    return gz2, len(raw2)


# ----------------------------------------------------------------------------
# vbmeta
# ----------------------------------------------------------------------------
def avb_pubkey_blob(pub):
    nums = pub.public_numbers()
    n = nums.n
    keybits = n.bit_length()
    if keybits % 8:
        die('unexpected key size')
    buf = n.to_bytes(keybits // 8, 'big')
    n0 = int.from_bytes(buf[-4:], 'big')
    n0inv = (-pow(n0, -1, 1 << 32)) & 0xFFFFFFFF
    rr = (1 << (2 * keybits)) % n
    return struct.pack('>II', keybits, n0inv) + buf + rr.to_bytes(keybits // 8, 'big')


def parse_vbmeta_header(v):
    if v[:4] != b'AVB0':
        die('not an AVB0 vbmeta')
    (maj, mnr) = struct.unpack_from('>II', v, 4)
    auth_sz, aux_sz = struct.unpack_from('>QQ', v, 12)
    alg = struct.unpack_from('>I', v, 28)[0]
    names = ['hash_offset', 'hash_size', 'signature_offset', 'signature_size',
             'public_key_offset', 'public_key_size', 'public_key_metadata_offset',
             'public_key_metadata_size', 'descriptors_offset', 'descriptors_size']
    vals = struct.unpack_from('>10Q', v, 32)
    h = dict(major=maj, minor=mnr, auth_sz=auth_sz, aux_sz=aux_sz, alg=alg,
             rollback_index=struct.unpack_from('>Q', v, 112)[0],
             flags=struct.unpack_from('>I', v, 120)[0],
             ril=struct.unpack_from('>I', v, 124)[0])
    h.update(zip(names, vals))
    return h


def find_hash_desc(aux, h, wanted):
    p = h['descriptors_offset']
    end = p + h['descriptors_size']
    found = []
    while p < end:
        tag, nf = struct.unpack_from('>QQ', aux, p)
        body = aux[p + 16:p + 16 + nf]
        if tag == 2:  # AVB_DESCRIPTOR_TAG_HASH
            image_size = struct.unpack_from('>Q', body, 0)[0]
            alg = body[8:40].rstrip(b'\x00')
            pnl, sl, dl, fl = struct.unpack_from('>IIII', body, 40)
            var = body[116:]
            name = var[:pnl]
            salt = var[pnl:pnl + sl]
            digest = var[pnl + sl:pnl + sl + dl]
            found.append(dict(name=name, image_size=image_size, alg=alg, salt=salt,
                              digest=digest, digest_len=dl, flags=fl,
                              desc_off=p, image_size_off=p + 16,
                              digest_off=p + 16 + 116 + pnl + sl))
        p += 16 + nf
    for d in found:
        if d['name'] == wanted:
            return d
    return None


def verify_vbmeta_file(v, pub, label):
    ok = True
    h = parse_vbmeta_header(v)
    auth_sz, aux_sz = h['auth_sz'], h['aux_sz']
    msg = bytes(v[:AVB0_HDR]) + bytes(v[AVB0_HDR + auth_sz:AVB0_HDR + auth_sz + aux_sz])
    stored_hash = bytes(v[AVB0_HDR + h['hash_offset']:AVB0_HDR + h['hash_offset'] + h['hash_size']])
    calc_hash = hashlib.sha256(msg).digest()
    print('%s: hash_match=%s' % (label, stored_hash == calc_hash))
    ok &= stored_hash == calc_hash
    pk_blob = bytes(v[AVB0_HDR + auth_sz + h['public_key_offset']:
                      AVB0_HDR + auth_sz + h['public_key_offset'] + h['public_key_size']])
    pk_ok = pk_blob == avb_pubkey_blob(pub)
    print('%s: pk_blob == testkey blob: %s (len %d, sha256 %s)' % (
        label, pk_ok, len(pk_blob), hashlib.sha256(pk_blob).hexdigest()[:16]))
    ok &= pk_ok
    sig = bytes(v[AVB0_HDR + h['signature_offset']:AVB0_HDR + h['signature_offset'] + h['signature_size']])
    try:
        pub.verify(sig, msg, padding.PKCS1v15(), hashes.SHA256())
        print('%s: RSA-4096 testkey signature VERIFIES over hdr||aux' % label)
    except Exception:
        print('%s: RSA-4096 testkey signature INVALID' % label)
        ok = False
    return ok


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--boot-stock', required=True)
    ap.add_argument('--vbmeta-stock', required=True)
    ap.add_argument('--wrapper', required=True)
    ap.add_argument('--key', required=True)
    ap.add_argument('--out-dir', required=True)
    a = ap.parse_args()

    os.makedirs(a.out_dir, exist_ok=True)
    priv = serialization.load_pem_private_key(open(a.key, 'rb').read(), password=None)
    if not isinstance(priv, rsa.RSAPrivateKey):
        die('key is not an RSA private key')
    pub = priv.public_key()

    boot_stock = open(a.boot_stock, 'rb').read()
    f, hdr, kernel, ramdisk_gz, dtb = parse_boot(boot_stock)
    print('stock boot: kernel=%d ramdisk=%d dtb=%d image_size=%d hdr_ver=%d id=%s' % (
        len(kernel), len(ramdisk_gz), len(dtb), f['image_size'], f['header_version'],
        hdr[576:596].hex()))

    vbmeta_stock = open(a.vbmeta_stock, 'rb').read()
    if len(vbmeta_stock) < VBMETA_PART_SIZE:
        die('stock vbmeta partition smaller than 64 KiB')
    vb = bytearray(vbmeta_stock[:VBMETA_PART_SIZE])
    vh = parse_vbmeta_header(vb)
    blob_len = AVB0_HDR + vh['auth_sz'] + vh['aux_sz']
    aux_base = AVB0_HDR + vh['auth_sz']
    aux = bytes(vb[aux_base:aux_base + vh['aux_sz']])
    boot_d = find_hash_desc(aux, vh, b'boot')
    if boot_d is None:
        die('HASH "boot" descriptor not found')
    if boot_d['alg'] != b'sha256' or boot_d['digest_len'] != 32 or boot_d['flags'] != 0:
        die('unexpected boot hash descriptor parameters')
    if boot_d['image_size'] != f['image_size']:
        die('stock boot size %d != descriptor image_size %d' % (f['image_size'], boot_d['image_size']))
    stock_dig = hashlib.sha256(boot_d['salt'] + boot_stock[:boot_d['image_size']]).digest()
    if stock_dig != boot_d['digest']:
        die('stock boot image does not match its vbmeta HASH descriptor')
    print('stock vbmeta HASH "boot": image_size=%d salt=%s digest OK' % (
        boot_d['image_size'], boot_d['salt'].hex()[:16] + '...'))

    # 1) ramdisk + boot image
    new_rd_gz, new_rd_raw_len = repack_ramdisk(ramdisk_gz, a.wrapper)
    print('new ramdisk: gzip=%d (stock %d) cpio_raw=%d' % (len(new_rd_gz), len(ramdisk_gz), new_rd_raw_len))
    boot_new = build_boot(hdr, kernel, dtb, new_rd_gz)
    f2, hdr2, k2, rd2, dt2 = parse_boot(boot_new)
    if k2 != kernel or dt2 != dtb or rd2 != new_rd_gz:
        die('boot rebuild round-trip mismatch')
    new_size = len(boot_new)
    print('new boot: image_size=%d ramdisk_size=%d id=%s' % (
        new_size, f2['ramdisk_size'], hdr2[576:596].hex()))

    # 2) patch HASH "boot" descriptor
    new_dig = hashlib.sha256(boot_d['salt'] + boot_new[:new_size]).digest()
    struct.pack_into('>Q', vb, aux_base + boot_d['image_size_off'], new_size)
    vb[aux_base + boot_d['digest_off']:aux_base + boot_d['digest_off'] + 32] = new_dig
    # header is untouched; aux changed only in those two fields
    aux2 = bytes(vb[aux_base:aux_base + vh['aux_sz']])
    diffs = [i for i in range(len(aux)) if aux[i] != aux2[i]]
    allowed = set(range(boot_d['image_size_off'], boot_d['image_size_off'] + 8)) | \
        set(range(boot_d['digest_off'], boot_d['digest_off'] + 32))
    if not set(diffs) <= allowed:
        die('unexpected aux bytes changed: %r' % sorted(set(diffs) - allowed))
    if bytes(vb[:AVB0_HDR]) != bytes(vbmeta_stock[:AVB0_HDR]):
        die('vbmeta header changed unexpectedly')

    # 3) recompute auth hash + signature
    msg = bytes(vb[:AVB0_HDR]) + aux2
    vb[AVB0_HDR + vh['hash_offset']:AVB0_HDR + vh['hash_offset'] + vh['hash_size']] = \
        hashlib.sha256(msg).digest()
    sig = priv.sign(msg, padding.PKCS1v15(), hashes.SHA256())
    if len(sig) != vh['signature_size']:
        die('signature size %d != %d' % (len(sig), vh['signature_size']))
    vb[AVB0_HDR + vh['signature_offset']:AVB0_HDR + vh['signature_offset'] + vh['signature_size']] = sig

    # 4) verify
    if not verify_vbmeta_file(vb[:blob_len], pub, 'new vbmeta'):
        die('new vbmeta verification failed')
    aux3 = bytes(vb[aux_base:aux_base + vh['aux_sz']])
    bd2 = find_hash_desc(aux3, vh, b'boot')
    if bd2 is None:
        die('patched HASH "boot" descriptor not found')
    if bd2['image_size'] != new_size or bd2['digest'] != new_dig:
        die('patched descriptor readback mismatch')
    if hashlib.sha256(bd2['salt'] + boot_new[:bd2['image_size']]).digest() != bd2['digest']:
        die('new boot digest self-check failed')
    print('new vbmeta HASH "boot": image_size=%d digest=%s OK' % (new_size, new_dig.hex()[:16] + '...'))

    vbmeta_out = bytearray(VBMETA_PART_SIZE)
    vbmeta_out[:blob_len] = vb[:blob_len]
    # tail must stay zero like stock
    open(os.path.join(a.out_dir, 'boot_new.img'), 'wb').write(boot_new)
    open(os.path.join(a.out_dir, 'vbmeta_new.img'), 'wb').write(vbmeta_out)
    print('wrote boot_new.img sha256=%s' % hashlib.sha256(boot_new).hexdigest())
    print('wrote vbmeta_new.img sha256=%s' % hashlib.sha256(vbmeta_out).hexdigest())
    print('ALL CHECKS PASSED')


if __name__ == '__main__':
    main()
