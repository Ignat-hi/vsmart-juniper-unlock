# 15 — Pre-unlock backup integrity verification

Date: 2026-12-20
Target: `C:\Users\Ignat\Downloads\Experiment\vsmart\refs\backup`
Mode: read-only (no adb, no phone access)

## Verdict: PASS

All 23 recorded artifacts verify against `SHA256SUMS.txt`. No mismatches, no missing files, no unlisted artifacts, no hidden files.

## Verification runs

1. `cd refs/backup && sha256sum -c SHA256SUMS.txt`
   - Exit code 0; all 23 lines `OK`.
2. `bash root/tools/backup_pre_unlock.sh --verify`
   - Read-only path (no adb check in verify mode; confirmed by reading `verify_backups()`).
   - Exit code 0: `[verify] OK: 23 file(s) verified against /c/Users/Ignat/Downloads/Experiment/vsmart/refs/backup/SHA256SUMS.txt`
3. `gzip -t` on all `.gz` archives (supplementary, read-only)
   - 5/5 OK: `boot.img.gz`, `dtbo.img.gz`, `metadata.img.gz`, `persist.img.gz`, `recovery.img.gz`.

## Counts and size

| Metric | Value |
|---|---:|
| Files in `refs/backup` | 24 (23 artifacts + `SHA256SUMS.txt`) |
| Manifest entries | 23 |
| Pass | 23 |
| Fail | 0 |
| Missing | 0 |
| Mismatched | 0 |
| Unlisted/extra files | 0 |
| Total size | 56,429,880 bytes (~53.82 MiB / 54M on disk) |
| Artifacts only (excl. manifest) | 56,428,053 bytes |

## Manifest (all OK)

| File | Bytes | Notes |
|---|---:|---|
| `recovery.img.gz` | 21,716,403 | 96 MiB raw partition, gzip |
| `boot.img.gz` | 12,283,312 | 64 MiB raw partition, gzip |
| `fsg.img` | 10,485,760 | raw 10 MiB |
| `super_head_4MiB.bin` | 4,194,304 | first 4 MiB of super (LP metadata) |
| `modemst1.img` | 2,097,152 | raw 2 MiB |
| `modemst2.img` | 2,097,152 | raw 2 MiB |
| `misc.img` | 1,048,576 | raw 1 MiB |
| `oeminfo.img` | 1,048,576 | raw 1 MiB |
| `persist.img.gz` | 529,953 | 32 MiB raw partition, gzip |
| `frp.img` | 524,288 | raw 512 KiB |
| `fsc.img` | 131,072 | raw 128 KiB |
| `vbmeta.img` | 65,536 | raw 64 KiB |
| `vbmeta_system.img` | 65,536 | raw 64 KiB |
| `dtbo.img.gz` | 55,182 | 24 MiB raw partition, gzip |
| `getprop.txt` | 38,440 | text dump |
| `metadata.img.gz` | 18,420 | 16 MiB raw partition, gzip |
| `proc_iomem.txt` | 7,378 | text dump |
| `ls_by_name.txt` | 6,429 | text dump |
| `by_name_map.txt` | 4,237 | text dump |
| `devinfo.img` | 4,096 | raw 4 KiB |
| `proc_partitions.txt` | 3,843 | text dump |
| `proc_cmdline.txt` | 1,232 | text dump |
| `lpdump.txt` | 1,176 | text dump |

Optional backup sets (`splash`, `modem`, full `super`) were not captured — expected for the default set.

## Other verification artifacts in `refs/backup`

Text dumps (7): `getprop.txt`, `lpdump.txt`, `ls_by_name.txt`, `by_name_map.txt`, `proc_cmdline.txt`, `proc_iomem.txt`, `proc_partitions.txt`.

Device info recovered from dumps:
- Model: vsmart Joy 4 (`ro.product.device=juniper`, `ro.product.name=juniper_rus`)
- Android 10 / SDK 29, build `QKQ1.200603.001.V441E_RUS_U_A5_201208` (incremental `V441E_RUS_U_A5_201208`, build date 2020-12-08 UTC)
- Serial: `BKG00129482` (matches script default `ANDROID_SERIAL`)
- Boot state at backup time: `ro.boot.flash.locked=1`, `androidboot.verifiedbootstate=green`, `androidboot.veritymode=enforcing`, `ro.debuggable=0`, `verifiedbootstate=green`
- `ro.treble.enabled=true`
- `lpdump.txt` contains a valid super partition layout (`system`, `product`, `csc`, `vendor` in group `qti_dynamic_partitions`; super size 4,831,838,208 bytes). Note: README warns lpdump can fail live, but the captured dump is populated and self-consistent with `super_head_4MiB.bin`.

## Conclusion

Pre-unlock backup is intact and cryptographically consistent: 23/23 checksums pass, all gzip streams decode cleanly, device identity and lock state are documented. Safe to proceed with unlock work from an integrity standpoint.
