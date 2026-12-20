# Pre-unlock backup (`backup_pre_unlock.sh`)

Host-side Git Bash script that backs up the Vsmart Joy 4 (`juniper`, serial
`BKG00129482`) partitions and state needed before bootloader-unlock or TWRP
flashing experiments, using the temporary root daemon
(`/data/local/tmp/juniper_root`). Output goes to `vsmart/refs/backup/` by default.

No reboot, no fastboot, and no writes to the phone's block devices are performed.

## Prerequisite: temporary root must be running

The script tests `juniper_root su -c id` for `uid=0` and aborts with instructions
if the daemon is down. Start it first:

```bash
adb shell "nohup /data/local/tmp/juniper_root 20 10 > /data/local/tmp/juniper_root_run.log 2>&1 < /dev/null &"
```

Wait 15-30 s, then confirm:

```bash
adb shell "/data/local/tmp/juniper_root su -c 'id'"
```

## Usage

```bash
cd /c/Users/Ignat/Downloads/Experiment/vsmart/root/tools
./backup_pre_unlock.sh                 # default set (recommended)
./backup_pre_unlock.sh --dry-run       # print plan; no adb/phone access, no writes
./backup_pre_unlock.sh --verify        # re-check every checksum in SHA256SUMS.txt (no adb)
./backup_pre_unlock.sh --with-splash   # also splash (32.6 MiB)
./backup_pre_unlock.sh --with-modem    # also modem (200 MiB)
./backup_pre_unlock.sh --with-super    # also full super (4.5 GiB)
```

Environment overrides: `ADB` (default
`/c/Users/Ignat/Downloads/fffffffdf/platform-tools/adb.exe`), `ANDROID_SERIAL`
(default `BKG00129482`), `BACKUP_DIR` (default `vsmart/refs/backup`).

## What is saved

Default partitions (raw `dd` via `/dev/block/by-name/<name>`):

| Partition | Raw size | Stored as |
|---|---:|---|
| `recovery` | 96 MiB | `recovery.img.gz` |
| `boot` | 64 MiB | `boot.img.gz` |
| `dtbo` | 24 MiB | `dtbo.img.gz` |
| `vbmeta`, `vbmeta_system` | 64 KiB each | `.img` |
| `misc` | 1 MiB | `misc.img` |
| `persist` | 32 MiB | `persist.img.gz` |
| `metadata` | 16 MiB | `metadata.img.gz` |
| `modemst1`, `modemst2` | 2 MiB each | `.img` |
| `fsg` | 10 MiB | `fsg.img` |
| `fsc` | 128 KiB | `fsc.img` |
| `oeminfo` | 1 MiB | `oeminfo.img` |
| `frp` | 512 KiB | `frp.img` |
| `devinfo` | 4 KiB | `devinfo.img` |

Optional: `splash` (`splash.img.gz`), `modem` (`modem.img.gz`), and full `super`
(`super.img.gz`).

Super metadata is always saved: `super_head_4MiB.bin` (first 4 MiB of `super`,
containing LP geometry + metadata) and `lpdump.txt` (best effort; `lpdump` is
known to fail on the live Android 10 build with "Cannot get lpdump service").

Text state dumps: `getprop.txt`, `proc_cmdline.txt`, `proc_partitions.txt`,
`ls_by_name.txt`, `by_name_map.txt`, `proc_iomem.txt`, `lpdump.txt`.

`fastboot getvar all` is intentionally not captured: fastboot requires rebooting
into the bootloader, which this read-only temp-root script avoids.

## Method and safety checks

1. Every text/root command runs through `adb shell` + `juniper_root su -c`,
   piped through `tr -d '\r'`, and bounded by GNU `timeout`.
2. For each image, the raw partition sha256 is computed on-device first.
3. The raw bytes are streamed with `adb exec-out` (binary-safe, no PTY/CR
   translation) to a temporary file under `refs/backup/.tmp.*`.
4. Pulled byte count must equal the known partition size, and the host sha256
   must equal the on-device sha256.
5. Files >= 16 MiB are gzip-compressed (`gzip -n`); the `.gz` is decompressed
   and re-hashed to confirm it still matches the on-device sha256.
6. The stored artifact is moved into place and its sha256 (the `.gz` file
   hash for compressed artifacts) is recorded in `SHA256SUMS.txt`.

All adb/root reads, host hashes, and gzip/gunzip steps have per-command
timeouts scaled by partition size (e.g. 4.5 GiB super transfer timeout is
~21 min). Any failed item leaves no partial artifact and makes the script exit
nonzero; successful items remain recorded.

Re-runs are idempotent: an artifact is skipped only if the file exists and its
current sha256 matches the value recorded in `SHA256SUMS.txt`. Use `--verify`
to re-check all recorded checksums, and `--dry-run` to preview without phone
contact.

## Restore notes (only after unlock)

```bash
gzip -dc recovery.img.gz > recovery.img
fastboot flash recovery recovery.img
```

Stock `vbmeta`/`vbmeta_system` and `recovery` dumps are needed to roll back
TWRP experiments. `userdata` is not backed up by this script (FBE-encrypted,
~64 GiB); copy personal data separately.
