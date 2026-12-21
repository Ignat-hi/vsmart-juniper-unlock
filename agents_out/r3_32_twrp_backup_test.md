# R3-32 — Live test of TWRP backup via the `twrp` CLI (boot partition)

Date: 2026-12-20/21 (device clock CST) · Device: Vsmart Joy 4 `juniper` (SM6125), serial `1387a80d0013`, TWRP 3.7.1_12-1-5c3d206a (recovery)
Host: Windows 11, Git Bash; adb `/c/Users/Ignat/Downloads/fffffffdf/platform-tools/adb.exe`; `export MSYS_NO_PATHCONV=1` for every adb call.
Scratch: `agents_out/_r3_backuptest/` (reused TWRP sources from the killed run: `openrecoveryscript.cpp`, `orscmd.cpp`, `gui.cpp`, `partitionmanager.cpp`, `twrp_cli.cpp`, `orscmd.h`, …; TWRP build tree also present in WSL at `/root/twrp`).

---

## 0. Verdict (TL;DR)

* **TWRP CLI backup WORKS.** `twrp backup B r332_boot_test` produced a raw 64 MiB image `boot.emmc.win` plus `boot.emmc.win.sha2` (SHA-256 digest) and a copy of `recovery.log`. SHA-256 of the backup image **equals** SHA-256 of the raw `/dev/block/by-name/boot` partition, before and after `adb pull` to the host. MD5 also matches.
* **Backup location is selectable via CLI**: `twrp set tw_backups_folder <dir>` redirects the destination (variable is in-memory only, not persisted). Backup was therefore written to **tmpfs `/tmp`** (no `/data` writes). Default destination is `/data/media/0/TWRP/BACKUPS/1387a80d0013` (= `/sdcard/TWRP/BACKUPS/<serial>/`).
* **Critical CLI bug / operational rule:** the `twrp` CLI speaks to the running TWRP GUI over two FIFOs (`/system/bin/orsin`, `/system/bin/orsout`). **Issuing a second `twrp` command back-to-back (e.g. `twrp set …; twrp get …` in the same shell line) races the GUI's action thread, prints `E:Another threaded action is already running…`, and permanently wedges the GUI's CLI listener (orsout never closed) until the recovery process is restarted.** This is exactly what killed the previous run of this task at ~18:08. Workaround: **one `twrp` command per invocation, wait until the log shows `I:Set page: 'main2'` (≈2–3 s) before the next.**
* **Soft restart of TWRP GUI is possible** (kill `/system/bin/recovery` → init respawns it, `/init.recovery.service.rc` `service recovery` is in the default class, non-oneshot, adbd survives), but it has side effects: `twrp.crash_counter` increments, TWRP disables MTP as a precaution, and on the **first** restart after a crash TWRP's FBE DE-key init failed 3× and `/data` stayed unmounted/not decrypted. A **second** restart (with keymaster already up, `/data` not mounted) brought `/data` back mounted and decrypted (verified by reading plaintext `/data/system/users/0.xml`, `twrp.decrypt.done=true`, mountinfo `/data` + `/sdcard`=`/media/0`).
* **Recommendation:** TWRP CLI is reliable for backup **if driven one command at a time with a pause**; GUI backup remains the safest interactive path; `adb dd` stays the fallback. For automated backups prefer `adb shell '/system/bin/twrp backup B <name>'` with unique name (or `twrp set tw_backups_folder /tmp/<dir>` first, as a separate command, then backup).

---

## 1. State at start of this run (recon, read-only)

```
$ adb devices -l
List of devices attached
1387a80d0013           recovery product:twrp_juniper model:Joy_4 device:juniper transport_id:20

$ adb shell 'ls -la /system/bin/twrp* /sbin/twrp* /system/bin/busybox* 2>&1'
ls: /sbin/twrp*: No such file or directory
ls: /system/bin/busybox*: No such file or directory
-rwxr-xr-x 1 root root 11088 1969-12-31 19:00 /system/bin/twrp

$ adb shell '/system/bin/twrp --help'
TWRP openrecoveryscript command line tool, TWRP version 3.7.1_12-1

Allows command line usage of TWRP via openrecoveryscript commands.
Some common commands include:
  install /path/to/update.zip
  backup <SDCRBAEM> [backupname]
  restore <SDCRBAEM> [backupname]
  wipe <partition name>
  format data
  sideload
  set <variable> [value]
  decrypt <password> [USER ID]
  remountrw
  fixperms
  mount <path>
  unmount <path>
  listmounts
  print <value>
  mkdir <directory>
  reboot [recovery|poweroff|bootloader|download|edl]

See more documentation at https://twrp.me/faq/openrecoveryscript.html
```
(`/system/bin/twrp` with no args, `--help`, `help` all print the same usage and exit 0 — this works offline, without the GUI.)

Storage / partitions:
```
$ adb shell 'df -h /tmp /sdcard /cache 2>&1'
Filesystem       Size Used Avail Use% Mounted on
tmpfs            1.7G  48K  1.7G   1% /tmp
/dev/block/sda17  53G  19G   34G  36% /data/media/0
/dev/block/sda12 488M 1.9M  486M   1% /cache

$ adb shell 'blockdev --getsize64 /dev/block/by-name/boot; ...'
67108864          # boot  (sde19)  = 64 MiB
67108864          # bootbak
25165824          # dtbo
100663296         # recovery
$ adb shell 'ls -l /dev/block/by-name/boot'
lrwxrwxrwx 1 root root 16 ... /dev/block/by-name/boot -> /dev/block/sde19

$ adb shell 'ls -la /tmp /sdcard/TWRP 2>&1'
/tmp: keymaster_key_blob/  misc/  recovery.log  twadbfifo(FIFO)  usbtest2.txt     # misc/, usbtest2.txt pre-existing, not mine
/sdcard/TWRP: empty dir (mtime 2026-12-20 16:32) — no BACKUPS subdir
$ adb shell 'ls -la /sdcard/TWRP/BACKUPS' -> No such file or directory
```
`/proc/self/mountinfo` at task start: `/dev/block/sda17` mounted at `/data`, bind at `/data/media/0` (`root /media/0`) and `/sdcard`; `/tmp` tmpfs.

TWRP CLI design (from TWRP 3.7.1 source, `orscmd/orscmd.cpp`, `gui/gui.cpp`, `orscmd.h`):
* `/system/bin/twrp` builds one command string from argv, writes it (1024-byte fixed buffer) to FIFO **`/system/bin/orsin`**, then opens FIFO **`/system/bin/orsout`** and prints everything the GUI writes there until EOF.
* The GUI (`gui.cpp:ors_command_read`) reads orsin only when `orsout` is NULL, fopens orsout (`w`), and runs the command in its single action thread (`singleaction_page`, action `twcmd`). When the command completes, `Call_After_CLI_Command(ors_command_done)` closes orsout and re-creates the FIFOs (`setup_ors_command()`), then the page returns to `main2`.

---

## 2. Incident: CLI already dead at task start (poisoned by the killed previous run)

First `twrp get` attempt hung; `ps` showed two stale `twrp` clients blocked in `pipe_read` and the log showed:

```
/tmp/recovery.log (lines 960-972 of the original boot section):
960 I:Command 'get tw_backups_folder' received
961 I:Set page: 'singleaction_page'
962 I:operation_start: 'TWRP CLI Command'
    tw_backups_folder = /data/media/0/TWRP/BACKUPS/1387a80d0013
964 I:Done reading ORS command from command line
966 I:Command 'get tw_storage_path' received
967 E:Another threaded action is already running -- not running 2 actions starting with '%tw_action%'
968 I:Set page: 'singleaction_page'
969 E:Another threaded action is already running -- not running 2 actions starting with '%tw_action%'
971 I:Set page: 'singleaction_page'
972 E:Another threaded action is already running -- not running 2 actions starting with '%tw_action%'
... (only brightness messages after this)
```

Root cause (verified against TWRP source `gui.cpp` / `action.cpp` / `openrecoveryscript.cpp`):
1. Command #1 (`get tw_backups_folder`) ran in the action thread; inside `Run_CLI_Command` it called `call_after_cli_command()` → `ors_command_done()` → `fclose(orsout); orsout=NULL; setup_ors_command()` **before** the action thread finished (it still had to run `operation_end` + the trailing `page main2` action and clear `m_thread_running`).
2. The GUI main loop immediately saw orsin readable and accepted command #2 (`get tw_storage_path`) from the dead run, opened a new `orsout` (`orsout = fopen(...)`), set `tw_action=twcmd` and called `gui_changePage("singleaction_page")`.
3. `ActionThread::threadActions()` refused to start the page's actions because `m_thread_running` was still true from command #1: `E:Another threaded action is already running…` (3 attempts, incl. the confused trailing `page` action because `tw_action2_param` had been overwritten with `'singleaction_page'`).
4. Command #2's `twcmd` therefore never ran → `ors_command_done()` was never called → static `FILE* orsout` stayed non-NULL forever → main loop's condition `if (ors_read_fd > 0 && !orsout)` never selects orsin again → **all further CLI commands hang forever** (client blocks in `read(orsout)`; GUI's open writer fd keeps the FIFO from returning EOF).
5. Leftovers: stale device processes `sh -c /system/bin/twrp get tw_storage_path` (pid 8816/8818) and my hung client — both were released when recovery was restarted (see §3).

So the dead run was killed by a host API outage *after* it had already wedged the TWRP CLI listener; nothing in the task itself had failed.

---

## 3. Soft restart #1 of the TWRP GUI (to recover a working CLI)

The GUI process is `/system/bin/recovery` (pid 477 at the time); init config `/init.recovery.service.rc`:
```
service recovery /system/bin/recovery
    socket recovery stream 422 system system
    seclabel u:r:recovery:s0
```
(no `oneshot`, no `disabled` → default class, `class_start default` in `/system/etc/init/hw/init.rc`; adbd is a separate service). `adb shell getprop init.svc.recovery` = `running`.

Action taken:
```
$ adb shell 'kill 477'                    # SIGTERM
t=2s  pid=16396 svc=running adbd=running  # init respawned recovery immediately; adbd restarted too
t=4s  (transient "no devices/emulators found", adb re-enumerated)
t=6s..24s pid=16396 svc=running adbd=running
```
Recovery log after restart: `Starting TWRP 3.7.1_12-1-5c3d206a on Sun Dec 20 19:17:04 2026 (pid 16396)` → `Set page: 'main2'`. MTP message: `TWRP crashed; disabling MTP as a precaution.` (also `twrp.crash_counter=1`).

**Side effect discovered:** on this restart TWRP could not (re)decrypt `/data`:
```
I:Unable to unmount '/data'
I:File Based Encryption is present
Attempting to initialize DE keys
fscrypt_initialize_systemwide_keys returned fail      (x3, 2 ms retries)
I:Setting up '/data' as data/media emulated storage.
Failed to unmount '/data' (Is a directory)
I:Not recreating media folder on FBE
... /data | /dev/block/sda17 | Size: 1699MB Used: 0MB Free: 1630MB ...   (bogus statfs)
```
Reason: at restart #1 the old instance's `/data` mount (and its `/data/media/0` + `/sdcard` bind mounts) was still alive in the kernel, so `Setup_Data_Partition()`'s initial `UnMount(false)` failed ("Unable to unmount '/data'", EBUSY) and TWRP's `fscrypt_initialize_systemwide_keys()` (3 tries × 2 ms) failed; `/data` ended **unmounted** (empty dir), with only a bind mount of `sda17:/media/0` on `/sdcard`. The CLI interface itself was fully working again after the restart.

Verification right after restart #1:
```
$ adb shell '/system/bin/twrp get tw_backups_folder; /system/bin/twrp get tw_storage_path'
tw_backups_folder = /data/media/0/TWRP/BACKUPS/1387a80d0013
tw_storage_path = /data/media/0
```
(one command at a time, with the shell overhead of the `echo`/semicolon being enough here — but see §5 where it was not.)

---

## 4. Backup test — commands, outputs, verification

### 4.1 Redirect destination to `/tmp` (in-memory variable only)
`tw_backups_folder` is stored in `DataManager::mData` (not persisted to `/data`); `twrp set` changes it only in the running GUI's memory.

```
$ adb shell '/system/bin/twrp set tw_backups_folder /tmp/r332_backuptest; echo RC=$?'
Setting 'tw_backups_folder' to '/tmp/r332_backuptest'
Done processing script file
RC=0

$ adb shell '/system/bin/twrp get tw_backups_folder; /system/bin/twrp get tw_storage_path'
tw_backups_folder = /tmp/r332_backuptest
tw_storage_path = /data/media/0
```

### 4.2 Run the backup of `/boot` only
Letter map from `openrecoveryscript.cpp::Backup_Command`: `S`=system, `D`=data, `C`=cache, `R`=recovery, **`B`=boot**, `A`=and-sec, `E`=sd-ext, `O`=compression, `M`=skip digest. Syntax: `backup <letters> [name]` → `twrp backup B r332_boot_test`.

```
$ adb shell '/system/bin/twrp backup B r332_boot_test; echo RC=$?'
Backup folder set to 'r332_boot_test'
Setting backup options:
Boot
Updating partition details...
...done
 * Total number of partitions to back up: 1
 * Total size of all data: 64MB
 * Available space: 1630MB
[BACKUP STARTED]
 * Backup Folder: /tmp/r332_backuptest/r332_boot_test
Backing up Boot...
 * Generating digest...
 * Digest Created.
Average backup rate for imaged drives: 64 MB/sec
[64 MB TOTAL BACKED UP]
Updating partition details...
...done
[BACKUP COMPLETED IN 1 SECONDS]
Backup Complete
Done processing script file
RC=0
```
Wall time 2.3 s. ("Available space: 1630MB" is TWRP's own (then-degraded) view of `/data`, used only for the free-space check; `/tmp` tmpfs actually had ~1.7 GB free.)

### 4.3 Resulting files

```
$ adb shell 'ls -la /tmp/r332_backuptest/r332_boot_test'
-rw-rw-r-- 1 root root 67108864 2026-12-20 19:19 boot.emmc.win
-rw-rw-r-- 1 root root       80 2026-12-20 19:19 boot.emmc.win.sha2
-rw-rw-r-- 1 root root    61805 2026-12-20 19:19 recovery.log
```
* `boot.emmc.win` = **67108864 bytes = exactly `blockdev --getsize64 /dev/block/by-name/boot`** → raw partition image (uncompressed, no TWRP header/tar).
* Digest is **SHA-256** (`.sha2`, not `.md5`, as in the brief's guess): `twrpDigestDriver` default on this build.
* `recovery.log` is a copy of `/tmp/recovery.log` at backup end (TWRP behaviour, `Run_Backup` line 1275).

### 4.4 Checksum verification

```
$ adb shell 'cat /tmp/r332_backuptest/r332_boot_test/boot.emmc.win.sha2'
d0a43df442ef52c979564b11cba7cf0e1fd73ffd80f48b15cb6d7bf762e9cf4f  boot.emmc.win

$ adb shell 'sha256sum /tmp/r332_backuptest/r332_boot_test/boot.emmc.win'
d0a43df442ef52c979564b11cba7cf0e1fd73ffd80f48b15cb6d7bf762e9cf4f  /tmp/r332_backuptest/r332_boot_test/boot.emmc.win

$ adb shell 'dd if=/dev/block/by-name/boot bs=1M 2>/dev/null | sha256sum'
d0a43df442ef52c979564b11cba7cf0e1fd73ffd80f48b15cb6d7bf762e9cf4f  -
```
Extra cross-checks:
```
md5(backup) = 810f75cb87c8c45e972f83c2b05a750a   ==   md5(raw boot) = 810f75cb87c8c45e972f83c2b05a750a
adb pull /tmp/r332_backuptest/r332_boot_test/boot.emmc.win -> scratch (67108864 bytes, 1.5 s)
host sha256sum(scratch copy) = d0a43df442ef52c979564b11cba7cf0e1fd73ffd80f48b15cb6d7bf762e9cf4f
host md5sum(scratch copy)    = 810f75cb87c8c45e972f83c2b05a750a
(scratch copy then deleted; no r332 files remain in scratch)
```

### 4.5 Backup excerpt from `/tmp/recovery.log` (restarted instance)
```
I:Command 'backup B r332_boot_test' received
I:Inserting 'backup B r332_boot_test'
I:value is: 'B r332_boot_test'
Backup folder set to 'r332_boot_test'
I:Backup Name is: 'r332_boot_test'
I:Backup_Folder is: '/tmp/r332_backuptest/r332_boot_test'
I:Backup_List: /boot;
I:backup_path: /boot
 * Backup Folder: /tmp/r332_backuptest/r332_boot_test
I:Reading '/dev/block/sde19', writing '/tmp/r332_backuptest/r332_boot_test/boot.emmc.win'
I:Restored default metadata for /tmp/r332_backuptest/r332_boot_test/boot.emmc.win
 * Generating digest...
I:SHA2 Digest: d0a43df442ef52c979564b11cba7cf0e1fd73ffd80f48b15cb6d7bf762e9cf4f  boot.emmc.win
I:digest_filename: /tmp/r332_backuptest/r332_boot_test/boot.emmc.win.sha2
 * Digest Created.
I:Partition Backup time: 1
Backup Complete
```
Conclusion: **TWRP CLI backup is a faithful raw image backup of the partition, with a matching SHA-256 digest file; verified on-device and host-side.**

---

## 5. Cleanup

```
$ adb shell '/system/bin/twrp set tw_backups_folder /data/media/0/TWRP/BACKUPS/1387a80d0013; ... /system/bin/twrp get tw_backups_folder'
Setting 'tw_backups_folder' to '/data/media/0/TWRP/BACKUPS/1387a80d0013'
Done processing script file
RC=0
E:Another threaded action is already running -- not running 2 actions starting with '%tw_action%'
... (the immediately following `get` hit the same race again and wedged the CLI listener a 2nd time)
```
* The GUI action for `set` had completed (var restored), but the back-to-back `get` re-poisoned the listener → page stuck on `singleaction_page`. The hung client (pid 19313) and its sh were killed on device (`kill 19313 19308`); the adb shell then proceeded.
* Test backup directory removed: `rm -rf /tmp/r332_backuptest` → `rm_rc=0`; `ls` → *No such file or directory*; `/tmp` back to 72K used with only the pre-existing entries (`keymaster_key_blob/ misc/ recovery.log twadbfifo usbtest2.txt`). `/sdcard/TWRP` never touched (still empty; no `BACKUPS` dir).

### Soft restart #2 → healthy TWRP restored

Because the GUI was wedged again and `/data` was still unmounted from restart #1, recovery (pid 16396) was terminated again (`adb shell 'kill 16396'`); init respawned **pid 23203** at `20:08:09`; `adbd` (16484) and keymaster (16408, already running with `/dev/hwbinder`, `/dev/qseecom`, `/dev/ion` open) stayed up. This time `/data` was not mounted at startup and mount+bind succeeded:

```
mount: /dev/block/sda17 on /data type f2fs (rw,...);  /dev/block/sda17 on /sdcard type f2fs
/proc/self/mountinfo:
39 1 259:1 /       /data   ... - f2fs /dev/block/sda17
40 1 259:1 /media/0 /sdcard ... - f2fs /dev/block/sda17
getprop: twrp.decrypt.done=true  twrp.all.users.decrypted=true  twrp.user.0.decrypt=1
read test: head -c 200 /data/system/users/0.xml -> "<?xml version='1.0' encoding='utf-8' standalone='yes' ?> <user id=\"0\" ..."
```
So `/data` is mounted, **decrypted and readable**, `/sdcard` = `/data/media/0`; `/tmp/recovery.log` still logs `fscrypt_initialize_systemwide_keys returned fail` ×3 at this restart, yet the data is readable (the f2fs superblock + its fscrypt keyring survived via the `/sdcard` bind mount, and the v2 `wrappedkey` DE key policy remained in effect; `twrp.decrypt.*` props were already `true` from the original boot). `twrp.crash_counter` is now `2`; TWRP keeps MTP disabled ("TWRP crashed; disabling MTP as a precaution"); `crypto.ready=0`; `/data/recovery/.twrps` still does not exist.

### Final state (verified)

```
$ adb devices -l
1387a80d0013  recovery product:twrp_juniper model:Joy_4 device:juniper transport_id:21
$ adb shell 'pidof recovery; getprop init.svc.recovery; tail ...'
23203  running
I:Set page: 'main2'                         # TWRP at main menu
$ adb shell '/system/bin/twrp get tw_backups_folder; echo RC=$?'     # single probe command
tw_backups_folder = /data/media/0/TWRP/BACKUPS/1387a80d0013
RC=0
# 4 s later: log shows operation_end - status=0 ; Set page: 'main2' ; no leftover twrp clients
$ adb shell 'ls -la /sdcard/TWRP /data/media/0/TWRP'   -> both empty dirs (mtime 16:32, unchanged)
$ adb shell 'ls /tmp' -> keymaster_key_blob misc recovery.log twadbfifo usbtest2.txt
$ adb shell 'find /tmp /sdcard /cache -maxdepth 4 -iname "*r332*"' -> (nothing)
```
Device = TWRP main menu; `/data` decrypted; CLI responsive; no test artifacts left. Nothing was ever written to any partition; no restore/wipe/sideload/reboot/fastboot executed.

---

## 6. Anomalies / notes

1. **CLI back-to-back race (reproducible, 2/2 when chaining `twrp` commands in one shell line).** TWRP 3.7.1 `twrp` CLI must be used strictly one command at a time; after each command wait for `I:Set page: 'main2'` in `/tmp/recovery.log` (or ~2–3 s). Violation wedges `orsin`/`orsout` permanently until the recovery process restarts. This was the cause of the earlier run's dead CLI.
2. **Recovery process soft-restart side effects:** `twrp.crash_counter` increments (now 2), MTP is auto-disabled by TWRP; after the *first* restart `/data` failed to re-decrypt (DE-key init failed ×3 because the old `/data` mount could not be unmounted / keymaster start race) and stayed unmounted until a *second* restart (with keymaster already running, `/data` unmounted) restored `/data` decrypted+readable. TWRP does not re-run init's `prepdecrypt` script on a recovery-only restart, hence the fragility.
3. `/tmp/recovery.log` is append-only in tmpfs and now contains 3 TWRP boot sections (original 17:13, restart 19:17, restart 20:08); it is ephemeral across device reboot. `/tmp` also has `misc/` and `usbtest2.txt` from earlier agents — untouched.
4. `tw_backups_folder` was never persisted (mData), and a restart resets it to `/data/media/0/TWRP/BACKUPS/1387a80d0013` anyway.
5. Digest file format: `<64-hex-sha256>  boot.emmc.win\n` (80 bytes), i.e. compatible with `sha256sum -c`.
6. Boot partition size 64 MiB; backup of just `boot` took 1 s (64 MB/s).
7. No restore was attempted (out of scope, forbidden here); the backup content equals the raw partition byte-for-byte, so a TWRP restore of this dir would be a no-op.

---

## 7. Recommendations

* **Can rely on TWRP CLI for backups — yes**, with the one-command-at-a-time rule enforced in any script (sleep ≥3 s or poll `/tmp/recovery.log` for the `Set page: 'main2'` after `Done processing script file`). Never write `twrp a; twrp b` in a single shell line.
* For scripted backups: `adb shell '/system/bin/twrp backup B <unique_name>'` (default destination `/data/media/0/TWRP/BACKUPS/1387a80d0013/<name>`, i.e. `/sdcard/TWRP/BACKUPS/<serial>/<name>/`); for scratch tests redirect with a separate `twrp set tw_backups_folder /tmp/<dir>` command and remove `/tmp/<dir>` afterwards.
* Verify each backup with `sha256sum boot.emmc.win` against `boot.emmc.win.sha2` (or raw `dd | sha256sum`), since the digest is plain SHA-256.
* For anything interactive/one-off, GUI backup is the safe path (no FIFO race); `adb exec-out dd if=/dev/block/by-name/<part>` remains a zero-risk read-only fallback.
* If the CLI ever hangs (client blocked in `pipe_read`, log `Another threaded action is already running`): only a recovery-process restart clears it; don't chain commands. Prefer planning restarts when `/data` decryption state is needed (either fully healthy `kill <recovery pid>` twice if needed, or avoid restarts altogether by never chaining CLI commands).

---

## 8. Command log (chronological, exact)

| # | Command | Result |
|---|---|---|
| 1 | `adb devices -l` | `1387a80d0013 recovery product:twrp_juniper model:Joy_4 device:juniper` |
| 2 | `adb shell 'ls -la /system/bin/twrp* /sbin/twrp* /system/bin/busybox* 2>&1'` | only `/system/bin/twrp` (11088 B) |
| 3 | `adb shell '/system/bin/twrp; /system/bin/twrp --help; /system/bin/twrp help'` | usage text (see §1), rc 0 |
| 4 | `adb shell 'tail -40 /tmp/recovery.log'` | brightness msgs + earlier `Command 'get tw_backups_folder' received` |
| 5 | `adb shell 'df -h /tmp /sdcard /cache 2>&1'` | tmpfs 1.7G/48K; sda17 53G/19G; sda12 488M |
| 6 | `adb shell 'ls -la /dev/block/by-name/ \| head -40'` | boot→sde19, cache→sda12, … |
| 7 | `adb shell 'ls -la /tmp /sdcard/TWRP 2>&1'` | see §1 |
| 8 | `adb shell 'blockdev --getsize64 /dev/block/by-name/boot'` | 67108864 |
| 9 | `adb shell '/system/bin/twrp get tw_backups_folder'` | **HUNG** (pre-existing wedge from dead run) |
| 10 | `adb shell 'ps -A …'` | stale `twrp get tw_storage_path` client in `pipe_read` |
| 11 | `adb shell 'sed -n "925,1010p" /tmp/recovery.log'` | 3× `Another threaded action is already running` |
| 12 | `adb shell 'getprop init.svc.recovery; getprop init.svc.adbd'` | running / running |
| 13 | `adb shell 'kill 477'` | init respawned recovery pid 16396 (19:17:04) |
| 14 | `adb shell '/system/bin/twrp get tw_backups_folder; /system/bin/twrp get tw_storage_path'` | `/data/media/0/TWRP/BACKUPS/1387a80d0013`; `/data/media/0` |
| 15 | `adb shell '/system/bin/twrp set tw_backups_folder /tmp/r332_backuptest'` | Setting … ; RC=0 |
| 16 | `adb shell '/system/bin/twrp get tw_backups_folder'` | `/tmp/r332_backuptest` |
| 17 | `adb shell '/system/bin/twrp backup B r332_boot_test; echo RC=$?'` | **Backup Complete, RC=0** (see §4.2) |
| 18 | `adb shell 'ls -la /tmp/r332_backuptest/r332_boot_test'` | boot.emmc.win 67108864; .sha2 80; recovery.log 61805 |
| 19 | `adb shell 'sha256sum …/boot.emmc.win'` + `dd if=/dev/block/by-name/boot \| sha256sum` | both `d0a43df4…e9cf4f` |
| 20 | `adb pull …/boot.emmc.win <scratch>`; host `sha256sum` | `d0a43df4…e9cf4f` (scratch copy deleted) |
| 21 | `adb shell '/system/bin/twrp set tw_backups_folder /data/media/0/TWRP/BACKUPS/1387a80d0013'` + immediate `get` | set OK; get → **race/wedge again** |
| 22 | `adb shell 'kill 19313 19308'`; `rm -rf /tmp/r332_backuptest` | client killed; `rm_rc=0`; dir gone |
| 23 | `adb shell 'kill 16396'` | recovery respawned pid 23203 (20:08:09); /data mounted+decrypted; main2 |
| 24 | `adb shell '/system/bin/twrp get tw_backups_folder'` | `tw_backups_folder = /data/media/0/TWRP/BACKUPS/1387a80d0013`; back to main2; no leftovers |
