# AVB "testkey" bypass — custom boot + persistent TWRP on a locked Vsmart Joy 4 (`juniper`)

On this device the stock top-level `vbmeta` is signed with the **AOSP test key**
(RSA-4096, `testkey_rsa4096.pem`, the public key shipped in AOSP and used by
`avbtool` defaults). The Qualcomm ABL's `ValidateVbmetaPublicKey()` (IDA
`sub_AEB4` in `abl_pe.efi`) accepts that exact 1032-byte public-key blob whether
or not the bootloader is unlocked, and the top-level vbmeta contains a
`CHAIN "recovery"` descriptor whose key is the same test key.

Consequences (all verified live on the locked phone, 2026-12-21):

1. A recovery image with an embedded vbmeta (footer) signed with the test key
   boots on the **locked** bootloader: TWRP 3.7.1_12-1 starts, `adb` works, and
   verified boot still reports `green` / `flash.locked=1`.
2. The top-level vbmeta can be re-signed with the same test key, which lets a
   **modified boot image** boot. That is used here to run a first-stage `/init`
   wrapper which makes the recovery partition read-only at every Android boot,
   so Android's `install-recovery.sh` cannot restore the stock recovery over
   TWRP.

This is an **AVB bypass**, not a bootloader unlock: the lock flag is untouched,
fastboot flashing stays blocked, and the `vbmeta_system` chain (Vsmart RSA-2048
key) is unchanged. Do not run `fastboot continue` on this phone (it burns the
per-boot sw-fuse #1 and kills keymaster 0x202/0x203).

## Why it works — evidence

* Stock top-level vbmeta (`refs/backup/vbmeta.img`, 65,536 B, sha256
  `8472f3bad05f95ae0385fa1b4654eee67fd403fbaa50bbd5ceb1d2db110e3a01`):
  AVB0 1.0, `SHA256_RSA4096` (alg 2), auth 576, aux 3968, rollback_index 0,
  flags 0, RIL 0. Descriptors: `CHAIN "recovery"` (rollback location 1,
  pk len 1032, pk sha256 `7728e30f50bfa5ce…` = testkey blob), `CHAIN
  "vbmeta_system"` (rollback location 2, pk len 520, Vsmart RSA-2048 key,
  pk sha256 `22de3994532196f6…`), 6 × `PROPERTY`, `HASH "boot"` (image_size
  12,726,272, salt `dc82a720…`, digest `f8e784d5…`), `HASH "dtbo"`
  (image_size 117,968, salt `cf0a49bb…`, digest `791769bc…`), then the
  remaining HASHTREE descriptors for system/vendor (untouched).
* AOSP testkey public blob: 1032 bytes, sha256
  `7728e30f50bfa5ce…`, sha1 `2597c218aae470a130f61162feaae70afd97f011`;
  private key = `testkey_rsa4096.pem` in this directory (public AOSP material,
  not a secret).
* ABL `ValidateVbmetaPublicKey()` (`sub_AEB4`, AvbOps `+0x28`): if the
  vbmeta public key equals the built-in testkey blob (`byte_46D17`, 1032
  bytes, `memcmp`) or the user key, it returns success — independent of
  `IsDeviceUnlocked`. The stock recovery's own embedded vbmeta also verifies
  with the test key, which is what makes the chain descriptor's key equal to
  the test key in the first place.
* `verify_sig_testkey.py` (local scratch, `agents_out/_keycheck/`) confirmed
  the math: stock top vbmeta and stock recovery embedded vbmeta signatures
  verify with the test key; `vbmeta_system` does not (Vsmart RSA-2048).
* Live: `ro.boot.verifiedbootstate=green`, `ro.boot.flash.locked=1`,
  `ro.boot.vbmeta.device_state=locked` with TWRP booted and with the modified
  boot image. `ro.boot.vbmeta.digest` went from `9d4be4df…` (stock) to
  `daf90832…` (TWRP recovery + stock vbmeta; size 9024 = 4800 top + 2112
  recovery chain + 2112 vbmeta_system chain) to
  `ae9556ac2429b592b1d38738c163cf190d9e7d55558a807062e40998f4831f1b`
  (new top vbmeta).

## What is in this directory

| File | Purpose |
|---|---|
| `testkey_rsa4096.pem` | AOSP test RSA-4096 private key (public AOSP test material). |
| `build_boot_vbmeta.py` | Self-contained builder/verifier: repacks the stock boot ramdisk (`/init` → `/init.real`, wrapper as `/init`), rebuilds the boot image (new `ramdisk_size`, recomputed AOSP android-10 `mkbootimg` id), patches only the `HASH "boot"` descriptor (`image_size` + `digest`) in the stock top vbmeta, recomputes the auth hash, re-signs with the test key, self-verifies, writes `boot_new.img` and `vbmeta_new.img`. |
| `boot_init_wrapper.c` | First-stage `/init` wrapper (static aarch64 musl, 40,896 B): forks a watcher in the pre-policy kernel domain, then `execv("/init.real")`. The watcher finds the recovery block device (by-name paths, else `/sys/class/block/*/uevent` `PARTNAME=recovery` + `mknod`), issues `BLKROSET(1)` and logs the result to `/dev/kmsg`; then, as a fallback, tries to bind-mount a no-op script over `/system/bin/install-recovery.sh`. |
| `blkroset.c` | Tiny diagnostic: `blkroset <dev> [0|1]` → `BLKROSET` + `BLKROGET`, prints `BLKROSET(1) -> BLKROGET=1`. |

## Why a boot wrapper is needed — `install-recovery`

Stock Android on this phone restores the stock recovery at each normal boot:

* `/system/bin/install-recovery.sh` (service `flash_recovery`, `class main`,
  `oneshot`, `/init.rc` line 881) runs
  `applypatch --check EMMC:…/recovery:100663296:5d881bc8…`;
* if the recovery partition is not the stock image (sha1
  `5d881bc8f63a362c99163d2e51edc1f8d2da92fc`), it runs
  `applypatch --patch /system/recovery-from-boot.p --source EMMC:…/boot:67108864:a2da3354… --target EMMC:…/recovery:100663296:5d881bc8…`
  (the source is the stock boot partition, sha1 `a2da3354ef560d9011fc97451cab0f4c2bf7c076`);
* it logs `recovery: Installing new recovery image: succeeded|failed` or
  `Recovery image already installed`.

`BLKROSET(1)` on the recovery block device (`/dev/block/sda11`, 8:11) makes
writes fail with `EPERM`:

```
applypatch: Failed to write 100663296 bytes to "EMMC:/dev/block/bootdevice/by-name/recovery:100663296:5d881bc8…": Operation not permitted
recovery: Installing new recovery image: failed
```

Proven with the helper: `BLKROSET(1)` → failed, recovery hash stayed TWRP
`ad055154…`; negative control `BLKROSET(0)` → succeeded, recovery returned to
stock `d6c7fba9…`. The boot wrapper sets the flag at ~1.5 s uptime, before
`flash_recovery` starts (~20 s, `ro.boottime.flash_recovery=20025584106`).

Wrapper details:

* The stock ramdisk's `/init` is renamed to `/init.real`; the wrapper is
  installed as `/init`. It must not pre-create `/dev/kmsg` or other device
  nodes: the real first-stage init `CHECKCALL`s its `mknod`s and aborts with
  `LOG(FATAL)` on `EEXIST`.
* The watcher runs in the kernel domain before SELinux policy load, so
  `mknod`/ioctl are not subject to the shell-domain policy. It logs to
  `/dev/kmsg`: `juniper_boot: BLKROSET recovery=1 ok` (or `FAILED` /
  `recovery partition not found`).
* Fallback: after setting the flag it polls `access("/system/bin/install-recovery.sh", F_OK)`
  for up to 30 s, writes `/debug_ramdisk/.juniper_noop.sh` (`#!/system/bin/sh` +
  `exit 0`) and tries `mount(noop, "/system/bin/install-recovery.sh", NULL, MS_BIND, NULL)`.
  In practice this fallback never logged success (not needed; `BLKROSET` is the
  working barrier — the mount likely comes after the system is mounted read-only
  / policy is loaded).

## Build

All commands from the repository root. `zig` 0.14.1 is used as a cross
compiler (`root/tools/zig-x86_64-windows-0.14.1/zig.exe`; any aarch64 musl
toolchain works). Stock inputs come from your own pre-unlock backups
(`refs/backup/`, not committed).

```sh
ZIG=root/tools/zig-x86_64-windows-0.14.1/zig.exe
"$ZIG" cc -target aarch64-linux-musl -static -Os -s -Wall -Wextra \
    -o init_wrapper root/avb_unlock/boot_init_wrapper.c
"$ZIG" cc -target aarch64-linux-musl -static -Os -s -Wall -Wextra \
    -o blkroset root/avb_unlock/blkroset.c

# boot_new.img (12,750,848 B, sha256 8c596295…), vbmeta_new.img (65,536 B, sha256 d4f0e03a…)
python -I -X utf8 root/avb_unlock/build_boot_vbmeta.py \
    --boot-stock boot_stock.img \
    --vbmeta-stock refs/backup/vbmeta.img \
    --wrapper init_wrapper \
    --key root/avb_unlock/testkey_rsa4096.pem \
    --out-dir out
```

`boot_stock.img` is the decompressed stock `boot` partition image (64 MiB
partition, 12,726,272-byte image, sha256 `0b8dd5aa…`); `vbmeta_stock.img` is
`refs/backup/vbmeta.img` (65,536 B). The script prints every check and ends
with `ALL CHECKS PASSED`; the output hashes are deterministic
(`init_wrapper` rebuild = `ec7b4f0ee408ccbc4b48dd3a408fd184aea4fa60ffff683d27646d95dbb47999`,
`blkroset` = `39dbeb5f40447fa46b24e0ed9d38cc7e5a50a76df867cad0aae736cf9672f329`).
It needs Python `cryptography`.

### TWRP recovery with testkey footer

`recovery_twrp.img` is the TWRP 3.7.1_12 image (`twrp-3.7.1_12-juniper.img`,
36,106,240 B, sha256 `5cf4c2e855b3ce6e0a570d6ece76a80f5db40f940647f45bb235dcc15686526a`)
padded to the 100,663,296-byte recovery partition with an `avbtool` hash footer:

```sh
avbtool add_hash_footer \
    --image recovery_twrp.img \
    --partition_size 100663296 --partition_name recovery \
    --algorithm SHA256_RSA4096 --key testkey_rsa4096.pem \
    --rollback_index 1 \
    --salt 7a1c3f55b2e94d0a8c6d1f2e3a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d
```

(avbtool 1.2.0 from android-12; in this workspace `agents_out/_keycheck/avbtool_py3`.
On Windows Python `avbtool verify_image` failed opening the temp file with
Git's OpenSSL — verification was run inside WSL2 Debian; `verify_image` also
expects `<partition_name>.img` next to the image.) Resulting
`recovery_twrp.img` sha256 `bb96ba684063dfba017096c69c793fb336116cc16615cdde966b1df825ff40d7`,
vbmeta at offset 36,106,240 (rollback_index 1, flags 0, HASH `recovery`
image_size 36,106,240, digest `7ed2ea1c…`), AVBf footer in the last 64 bytes.
Re-running the command above reproduces the file byte-for-byte.

History: the first testkey-signed TWRP image (sha256 `ad055154…`, built from
the 36,098,048 B `f87282a5…` image) booted on the locked phone, but the TWRP
UI hung on the splash screen. Root cause: the recovery ramdisk lacked
`libion.so` and the two VINTF manifests, so `qseecomd`, keymaster@4.0,
gatekeeper@1.0 and keystore2 never registered and `Decrypt_DE` blocked forever
in `AServiceManager_waitForService(keystore2)`. The rebuilt image above
contains `system/lib64/libion.so` (installed via
`PRODUCT_PACKAGES += libion.recovery`), `vendor/etc/vintf/manifest.xml` and
`system/etc/vintf/manifest.xml`; see
[`device_tree_juniper/README_BUILD.md`](../../device_tree_juniper/README_BUILD.md)
("Boot-hang fix") and `verify_twrp_image.py` (48/48 PASS; the old image fails
exactly the three new checks). It was flashed **from TWRP itself** (TWRP has a
root adb shell): `adb push recovery_twrp.img /tmp/recovery_twrp_new.img`,
`dd if=/tmp/recovery_twrp_new.img of=/dev/block/by-name/recovery bs=1048576; sync`
(readback sha256 `bb96ba68…`), zero the first 4096 B of `misc`, then
`adb reboot recovery`. Cold boot: new TWRP reached `I:Set page: 'main2'` in
`/tmp/recovery.log`, keystore2 running, `ro.boot.verifiedbootstate=green`.

## Flash (device, locked bootloader, temp root v4 running)

Push `recovery_twrp.img`, `boot_new.img`, `vbmeta_new.img` to
`/data/local/tmp/`, then write partitions through the temp-root client:

```sh
adb shell '/data/local/tmp/juniper_root_v4 su -c "dd if=/data/local/tmp/recovery_twrp.img of=/dev/block/by-name/recovery bs=1048576; sync"'
adb shell '/data/local/tmp/juniper_root_v4 su -c "dd if=/data/local/tmp/boot_new.img of=/dev/block/by-name/boot bs=4096; sync"'
adb shell '/data/local/tmp/juniper_root_v4 su -c "dd if=/data/local/tmp/vbmeta_new.img of=/dev/block/by-name/vbmeta bs=4096; sync"'
```

v4 is RAM-only, so re-run `/data/local/tmp/juniper_root_v4` after every
reboot before using `su`.

### TWRP notes / cautions

* `adb reboot recovery` from Android boots TWRP (Android 10 init passes the
  reboot target to the kernel/ABL; the misc BCB is not required for this).
* TWRP **writes the BCB** in `misc` at startup (`boot-recovery` /
  `recovery`; its `startupArgs::parse` reads the BCB and
  `update_bootloader_message()` writes it). Its own
  `TWFunc::Clear_Bootloader_Message()` did not leave `misc` zero, and
  `Disable_Stock_Recovery_Replace()` cannot rename on read-only `/system`.
  Before leaving TWRP, zero the BCB, otherwise a cold boot can land in
  recovery again:

  ```sh
  # in TWRP shell (adb -s 1387a80d0013 shell)
  dd if=/dev/zero of=/dev/block/by-name/misc bs=4096 count=1; sync
  od -An -tx1 -N16 /dev/block/by-name/misc     # must be all 00
  ```

* The stock `misc` backup contained `bootonce-bootloader` in its first bytes;
  after zeroing the first 4096 bytes, `misc` sha256 is
  `30e14955ebf1352266dc2ff8067e68104607e750abb9d3b36582b8af909fcb58`
  (the rest of `misc` is zeros).
* `adb reboot` from TWRP boots Android normally.

## Verification evidence (live, 2026-12-21)

Two full cycles of "Android → TWRP → Android" with the new boot/vbmeta:

| Check | Boot 1 (after flash) | Boot 2 (after TWRP cycle) |
|---|---|---|
| kernel `boot_id` | `37deb99b-d5f1-4ee2-b30a-3d82fd65c11b` | `41a99c36-e74a-4ecb-b174-2bcb989a49a7` |
| `ro.boot.verifiedbootstate` | `green` | `green` |
| `ro.boot.flash.locked` / `vbmeta.device_state` | `1` / `locked` | `1` / `locked` |
| `ro.boot.vbmeta.digest` | `ae9556ac…831f1b` | `ae9556ac…831f1b` |
| `ro.boot.vbmeta.size` | 9024 | 9024 |
| dmesg wrapper line | `[ 1.469755] juniper_boot: BLKROSET recovery=1 ok` | `[ 1.534018] juniper_boot: BLKROSET recovery=1 ok` |
| recovery partition sha256 after Android boot | `ad055154…7c4d` (TWRP) | `ad055154…7c4d` (TWRP) |
| boot partition prefix (3113 × 4096 B) sha256 | `8c596295…358d` | `8c596295…358d` |
| vbmeta sha256 | `d4f0e03a…9731` | `d4f0e03a…9731` |
| `misc` first 16 bytes | — | all `00` |

Note: the table covers the earlier `ad055154…` image. After the rebuilt
boot-hang-fixed image (`bb96ba68…`) was flashed from TWRP in-place at
~04:10 local on 2026-12-21, the recovery partition holds `bb96ba68…`, a cold
`adb reboot recovery` reaches the TWRP main menu (`I:Set page: 'main2'`), and
`adb` + USB gadget (`mtp,adb`, UDC `4e00000.dwc3`, `ffs.adb`, `mtp.gs0`) were
re-verified on that boot.

TWRP live check in the second cycle: `adb devices` → `1387a80d0013 recovery`;
`ro.twrp.version=3.7.1_12-1`, `ro.build.version.release=16.1.0`,
`ro.product.device=juniper`, `id` → `uid=0(root) context=u:r:su:s0`.
Temp root v4 re-ran after boot 2: `ROOT_OK`, daemon pid 20290.

Notes from the investigation:

* The boot-time `recovery: Installing new recovery image: failed` line from
  `flash_recovery` was not visible later: the main logcat buffer had already
  rotated (it held only the last ~2,800 lines). The service did run
  (`ro.boottime.flash_recovery=20025584106`, `init.svc.flash_recovery=stopped`),
  and there are no `install_recovery` AVC denials in dmesg.
* A manual `sh -x /system/bin/install-recovery.sh` under temp root logs
  `recovery: Installing new recovery image: failed` and leaves the recovery
  hash unchanged.
* With the modified boot image, `applypatch` cannot even use its source
  (boot sha1 is no longer `a2da3354…`); `BLKROSET` is still the primary,
  earlier barrier.

## Rollback

Phone `/data/local/tmp` contains copies (also keep your own backups):

| Image | sha256 | size |
|---|---|---|
| `recovery_stock.img` | `d6c7fba911e9ddd1d710c551c937104669acffad15a1e2fc3b395d29861444ad` | 100,663,296 |
| `boot_stock.img` | `0b8dd5aae0ae76c7ac8736cec0c6b6ad654b5cfec76b7f49887f1fc116c61ea6` | 67,108,864 (64 MiB partition; image 12,726,272) |
| `vbmeta_stock.img` | `8472f3bad05f95ae0385fa1b4654eee67fd403fbaa50bbd5ceb1d2db110e3a01` | 65,536 |
| `misc` (first 4 KiB zeroed) | `30e14955…fcb58` | 1 MiB |

Write them back with the same `dd` commands (recovery / boot / vbmeta), zero
the BCB in `misc`, and reboot. After restoring the stock boot image, the
stock `install-recovery.sh` can also restore the stock recovery itself on the
next Android boot (source boot hash matches again), provided `recovery` is
writable (i.e. wrapper no longer running).

These partition images are copies of the author's own device partitions and
are **not tracked** in this repository (`*.img` is ignored; `refs/backup/` is
ignored).
