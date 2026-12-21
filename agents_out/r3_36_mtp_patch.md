# R3-36 — TWRP MTP double-open start race: source-level fix design

Scope: host-only analysis of `/root/twrp` (WSL2 Debian, read-only — nothing in the tree was
modified), kernel reference `/root/k35/src` (Linux 4.14.117), phone log
`agents_out/_r3_phone/recovery_coldboot.log`, and upstream/forks via GitHub API.

Deliverables:
- Proposed patch: `agents_out/r3_36_mtp_fix.diff` (paths relative to the TWRP source root `/root/twrp`)
- Scratch (gitignored): `agents_out/_r3_36_scratch/`

Status: **root cause confirmed; one-line fix designed; diff dry-run applies cleanly from both
`/root/twrp` (`git apply`) and `/root/twrp/bootable/recovery` (`git apply -p3`). Not built, not
applied.** Risk: **low**.

---

## TL;DR

`E:[MTP] Failed to start usb driver!` (recovery_coldboot.log:934) is a guaranteed, benign-but-noisy
artifact of a **double open of the single-open `/dev/mtp_usb` node**:

1. `twmtp_MtpServer::start()` pre-opens `/dev/mtp_usb` **O_WRONLY** (`mtp_MtpServer.cpp:77`) and hands
   the fd to `MtpDevHandle` via the `MtpServer` constructor (`MtpServer.cpp:128` → `MtpDevHandle.cpp:36-38`).
2. `MtpDevHandle::start()` then calls `mFd.reset(TEMP_FAILURE_RETRY(open(mtp_dev_path, O_RDWR)))`
   (`MtpDevHandle.cpp:63`). The `open(O_RDWR)` is evaluated **while the O_WRONLY fd is still held**,
   so the kernel's `f_mtp` driver (`mtp_open()` → `mtp_lock(&open_excl)`, f_mtp.c:1277-1291) returns
   **-EBUSY**.
3. `unique_fd::reset(-1)` then closes the first fd (releasing `open_excl`), `start()` returns -1,
   `MtpServer::run()` logs the error (`MtpServer.cpp:169`) and returns.
4. The outer loop in `twmtp_MtpServer::start()` (`mtp_MtpServer.cpp:101-104`) sleeps 800 ms and calls
   `server->run()` again; the second `start()` now opens `/dev/mtp_usb` once → succeeds.
   Total = 0.8 s initial `usleep` (line 63) + 0.8 s retry `usleep` (line 103) ≈ **1.6 s**, matching
   "MTP succeeds ~1.6 s later".

Fix: **close the inherited fd before reopening** — add one line `mFd.reset();` at the top of
`MtpDevHandle::start()` (plus a 3-line comment). The first attempt then succeeds; the error line
disappears; MTP comes up ~800 ms sooner; no other behaviour changes.

---

## 1. Exact code path of `E:[MTP] Failed to start usb driver!`

### 1.1 Source locations (all under `/root/twrp/`)

| File:line | Code / role |
|---|---|
| `bootable/recovery/mtp/ffs/MtpDebug.h:32` | `#define MTPE(...) fprintf(stdout, "E:[MTP] " __VA_ARGS__)` → the `E:[MTP]` prefix |
| `bootable/recovery/mtp/ffs/MtpServer.cpp:169` | `MTPE("Failed to start usb driver!\n");` — **the only occurrence in the tree** |
| `bootable/recovery/mtp/ffs/mtp_MtpServer.cpp:52-105` | `twmtp_MtpServer::start()`: pre-open, ctor, `while (true) { server->run(); usleep(800000); }` |
| `bootable/recovery/mtp/ffs/mtp_MtpServer.cpp:63` | `usleep(800000);` (initial delay, comment: "some devices are not ready") |
| `bootable/recovery/mtp/ffs/mtp_MtpServer.cpp:72-78` | `ffs_ok = access(FFS_MTP_EP0, W_OK) == 0` → **false** on juniper → `controlFd = open(mtp_device, O_WRONLY);` |
| `bootable/recovery/mtp/ffs/mtp_MtpServer.cpp:80` | `MTPE("could not open MTP driver, errno: %d\n", errno); return;` (not hit on juniper) |
| `bootable/recovery/mtp/ffs/mtp_MtpServer.cpp:85-91` | `server = new MtpServer(mtpdb, controlFd, usePtp, ...)` |
| `bootable/recovery/mtp/ffs/mtp_MtpServer.cpp:101-104` | `while (true) { server->run(); usleep(800000); }` ← **the retry loop** |
| `bootable/recovery/mtp/ffs/MtpServer.cpp:122-129` | ctor: same `access(FFS_MTP_EP0, W_OK)` test → `mHandle = new MtpDevHandle(controlFd);` (line 128) |
| `bootable/recovery/mtp/ffs/MtpDevHandle.cpp:34` | `constexpr char mtp_dev_path[] = "/dev/mtp_usb";` |
| `bootable/recovery/mtp/ffs/MtpDevHandle.cpp:36-38` | ctor: `mFd.reset(controlFd);` — takes ownership of the pre-opened O_WRONLY fd |
| `bootable/recovery/mtp/ffs/MtpDevHandle.cpp:62-66` | `start()`: `mFd.reset(TEMP_FAILURE_RETRY(open(mtp_dev_path, O_RDWR)));` — **the second open** |
| `bootable/recovery/mtp/ffs/MtpDevHandle.cpp:68-70` | `close()`: `mFd.reset();` |
| `bootable/recovery/mtp/ffs/MtpDevHandle.h:25` | `android::base::unique_fd mFd;` (sole owner) |
| `bootable/recovery/mtp/ffs/MtpServer.cpp:104-130` | `MtpServer` ctor: picks `MtpFfsHandle`/`MtpFfsCompatHandle` if `FFS_MTP_EP0` is writable, else `MtpDevHandle` |
| `bootable/recovery/mtp/ffs/MtpDescriptors.h:25` | `constexpr char FFS_MTP_EP0[] = "/dev/usb-ffs/mtp/ep0";` |
| `bootable/recovery/partitionmanager.cpp:2772-2824` | `TWPartitionManager::Enable_MTP()`: pipe, `sys.usb.config` dance, `twrpMtp *mtp = new twrpMtp(...)`, `mtppid = mtp->forkserver(mtppipe)` (line 2804), `Add_All_MTP_Storage()` |
| `bootable/recovery/partitionmanager.cpp:2840-2875` | `Disable_MTP()`: `kill(mtppid, SIGKILL)` (line 2860), `waitpid`, close pipe, `sys.usb.config=adb` |
| `bootable/recovery/mtp/ffs/twrpMtp.cpp:78-86, 96-115` | `forkserver()` forks; child sets `mtp_read_pipe` and calls `start()` (line 106) → `twmtp_MtpServer::start()` |
| `system/libbase/include/android-base/unique_fd.h:105, 135-150` | `reset(int new_value = -1)` closes the held fd, stores the new one, **preserves errno** |
| `/root/k35/src/drivers/usb/gadget/function/f_mtp.c:427-435` | `mtp_lock()`: `atomic_inc_return(excl)==1 ? 0 : atomic_dec, -1` |
| `/root/k35/src/drivers/usb/gadget/function/f_mtp.c:1277-1291` | `mtp_open()`: `if (mtp_lock(&_mtp_dev->open_excl)) { pr_err("%s mtp_release not called returning EBUSY\n", __func__); return -EBUSY; }` |
| `/root/k35/src/drivers/usb/gadget/function/f_mtp.c:1293-1299` | `mtp_release()`: `mtp_unlock(&_mtp_dev->open_excl);` (nothing else) |
| `/root/k35/src/drivers/usb/gadget/function/f_mtp.c:1725, 105, 1314-1319` | `misc_register(&mtp_device)`, name `mtp_shortname` = `"mtp_usb"` → `/dev/mtp_usb` |
| `/root/twrp/device/vsmart/juniper/recovery/root/init.recovery.usb.rc:55, 119, 132` | `mkdir .../functions/mtp.gs0`; symlink `mtp.gs0` into `configs/b.1/f1` for `sys.usb.config=mtp` and `mtp,adb` |

### 1.2 Why the FFS path is not taken on juniper

`init.recovery.usb.rc` mounts functionfs only for `adb` and `fastboot`. MTP is the legacy configfs
function `mtp.gs0` (rc lines 55, 119, 132) — the kernel `f_mtp` gadget, which registers
`/dev/mtp_usb` when the configfs instance is created (`mkdir .../functions/mtp.gs0` at `on boot` →
`mtp_alloc_inst` → `alloc_inst_mtp_ptp(true)` → `mtp_setup_configfs` → `__mtp_setup` →
`misc_register`, f_mtp.c:1725). `/dev/usb-ffs/mtp/ep0` therefore does not exist, `access(FFS_MTP_EP0,
W_OK) != 0` in both `twmtp_MtpServer::start()` (mtp_MtpServer.cpp:72) and the `MtpServer` ctor
(MtpServer.cpp:122), and the code takes the `MtpDevHandle` branch. `TW_MTP_DEVICE` is not set in the
device tree, so `mtp_device == "/dev/mtp_usb"` (mtp_MtpServer.cpp:70).
Note the pre-open also does **not** require the gadget to be bound (`mtp_open()` only takes the
`open_excl` lock); it is the configfs `mkdir` that creates the node, well before `Enable_MTP()`.

### 1.3 Step-by-step flow (cold boot, current code)

1. `TWPartitionManager::Enable_MTP()` (partitionmanager.cpp:2772) → `twrpMtp::forkserver()` → child
   `twrpMtp::start()` → `twmtp_MtpServer::start()` (mtp_MtpServer.cpp:52).
   (The "Cannot find file /sys/class/android_usb/android0/idVendor" lines in the log come from the
   legacy sysfs writes in `Enable_MTP()`; harmless on configfs.)
2. Line 63: `usleep(800000)`.
3. Line 72: `ffs_ok = false`. Line 77: **open #1** `controlFd = open("/dev/mtp_usb", O_WRONLY)` → e.g. fd 3.
4. Lines 85-91: `new MtpServer(...)`; ctor line 128: `mHandle = new MtpDevHandle(3)`;
   `MtpDevHandle::MtpDevHandle(3)` (`MtpDevHandle.cpp:36-38`) does `mFd.reset(3)` → `mFd` now owns fd 3.
   Logs `I:[MTP] created new mtpserver object` (line 93) and `I:[MTP] mtppipe add storage 65539
   '/data/media/0'` (line 94/161).
5. Line 102: `server->run()` (`MtpServer.cpp:167`). Line 168: `mHandle->start(mPtp)` →
   `MtpDevHandle::start()` (`MtpDevHandle.cpp:62-66`):
   ```cpp
   mFd.reset(TEMP_FAILURE_RETRY(open(mtp_dev_path, O_RDWR)));
   ```
   The argument `open("/dev/mtp_usb", O_RDWR)` is evaluated **before** `reset()` runs, i.e. while
   `mFd` still owns fd 3. `mtp_open()` (f_mtp.c:1277) sees `open_excl == 1` → `-EBUSY` (not EINTR
   → `TEMP_FAILURE_RETRY` returns -1 immediately). `reset(-1)` then closes fd 3 (`mtp_release` →
   `mtp_unlock(open_excl)`), sets `mFd = -1`, preserves errno (`unique_fd.h:135-150`).
   `if (mFd == -1) return -1;` → `start()` returns -1.
6. `MtpServer.cpp:169`: `MTPE("Failed to start usb driver!\n")` → **`E:[MTP] Failed to start usb
   driver!`** (recovery_coldboot.log:934). Line 170: `mHandle->close()` (no-op, mFd already -1).
   Lines 171-179 (from upstream commit 495ad93f): `open(FFS_MTP_EP0, O_RDWR)` → -1 (ENOENT),
   `ffs_ok = false`, `mHandle = new MtpDevHandle(-1)` (old handle object leaked, no fd), `return`.
7. Back in `twmtp_MtpServer::start()`: line 103 `usleep(800000)`; line 102 `server->run()` again.
   `start()`: `mFd` is -1 → `open("/dev/mtp_usb", O_RDWR)` now succeeds (`open_excl` was released in
   step 5) → `mFd.reset(newfd)` → returns 0 → `MtpServer::run()` enters the request loop
   (`MtpServer.cpp:183+`). **Retry source = the `while (true)` loop in `twmtp_MtpServer::start()`
   (mtp_MtpServer.cpp:101-104); nothing in init.rc, the composer or USB configfs retries for it.**
8. Timing: 0.8 s + ~0 s failure + 0.8 s = ~1.6 s → matches the phone observation.

### 1.4 fd ownership / lifecycle (current)

- Construct-time fd (O_WRONLY): opened at `mtp_MtpServer.cpp:77`, ownership transferred to
  `MtpDevHandle::mFd` at `MtpDevHandle.cpp:37`. It is only ever closed by the `mFd.reset(-1)` inside
  the failed `open()` at `MtpDevHandle.cpp:63` (or by `close()` if `start()` were never called).
- Working fd (O_RDWR): opened at `MtpDevHandle.cpp:63`, owned by `mFd`, used for all
  `read/write/ioctl` (`MtpDevHandle.cpp:42-60`). Closed by `MtpDevHandle::close()` at the end of
  `MtpServer::run()` (`MtpServer.cpp:259`) when the request loop breaks (USB unplug / error), and by
  the kernel on `SIGKILL` from `Disable_MTP()`.
- Sole owner in all cases; no other process or file in the tree opens `/dev/mtp_usb` (grep of
  `bootable/recovery` and the device tree: only `MtpDevHandle.cpp` / `mtp_MtpServer.cpp`; the legacy
  `/sys/class/android_usb/android0/*` writes in `Enable_MTP()` do not touch it).
- History: before upstream commit `95244dd6` (2019-03-26) `MtpDevHandle()` ignored `controlFd`
  (`mFd(-1)`), so the construct-time O_WRONLY fd **leaked** and the retry loop could never succeed
  (permanent EBUSY). `95244dd6` made the fd owned by `mFd`, which made the failed open's
  `reset(-1)` close it — i.e. it made the double-open self-healing at the cost of one EBUSY, the
  error log line, and 800 ms. It did not remove the double-open itself.

### 1.5 History / upstream status (task item 2)

- Local tree: `/root/twrp/bootable/recovery` HEAD `5c3d206a5eeb3d446bcda8248a405a4b278bab5c` ==
  `TeamWin/android-12.1`; `git diff HEAD TeamWin/android-12.1 -- mtp/ffs` is **empty** → the MTP code
  is stock upstream TWRP twrp-12.1. `git status --porcelain` is clean.
- **TeamWin upstream has not fixed it**: raw fetches of `TeamWin/android_bootable_recovery`
  `android-12.1`, `android-13`, `android-14`, `android-14.1` `mtp/ffs/MtpDevHandle.cpp` (1953 B) and
  `mtp/ffs/mtp_MtpServer.cpp` (6523 B) are byte-identical to ours (diff: identical).
- **AOSP is different by design**: `frameworks/av/media/mtp/MtpDevHandle.cpp` (android12-release and
  main, fetched from android.googlesource.com) has `MtpDevHandle::MtpDevHandle() : mFd(-1)` and
  `start()` opens `/dev/mtp_usb` O_RDWR as the only opener; AOSP `MtpServer.cpp` ctor does
  `mHandle = new MtpDevHandle();` (no `controlFd`). The pre-open `open(mtp_device, O_WRONLY)` is a
  TWRP addition from the squashed import commit `af32bb9c` ("MTP FFS updates", 2018-12-18).
- TWRP commits touching this code:
  - `af32bb9c4f4f06e92de3435ed2db3153c0701094` (2018-12-18) "MTP FFS updates" — import.
  - `95244dd6c0e7ccb85a32eaac94ecb3376fb3a095` (dianlujitao, 2019-03-26) "Transfer /dev/mtp_usb fd
    ownership when instancing MtpDevHandle" — passes `controlFd` to `MtpDevHandle`, keeps the reopen.
  - `495ad93fc79416f8ad13d367c0b9b1b1bbd8db76` (nijel8, 2022-01-14) "MtpServer: create new ffs handle
    if current one fails" — added `MtpServer.cpp:171-179`.
  - `13b2978e` (2019-05-28) date touch; `6ab80704` (2022-06-24) >4G transfer; no other commits.
- Third-party TWRP forks that already fixed exactly this (GitHub commit search, 2026-12-21):
  - `Oichkatzelesfrettschen/android_bootable_recovery-m8-twrp` commit
    `596f3de221` (2026-10-05) "mtp: close the construction descriptor before MtpDevHandle reopens
    /dev/mtp_usb" — https://github.com/Oichkatzelesfrettschen/android_bootable_recovery-m8-twrp/commit/596f3de221
    (1 file, +4: `mFd.reset();` before the open).
  - `mkdsamdmdnd-create/camellia-twrp-ayanokoji` commit `6470404e9c` (2026-12-11) "Fix MTP usb
    driver start, ship mke2fs.conf, keep LF line endings" —
    https://github.com/mkdsamdmdnd-create/camellia-twrp-ayanokoji/commit/6470404e9c
    (`patches/bootable_recovery/0003-fix-mtp-dev-handle.patch`: `mFd.reset();` before the open + a
    MTPE log; also drops the `MtpServer::run()` mirror re-open block and flips
    `open(mtp_device, O_WRONLY)` → `O_RDWR`).
- AOSP `MtpServer` daemon front-end (`mtp_MtpServer.cpp`) does not exist in AOSP android12-release
  (404 on googlesource); it is TWRP-specific, so there is nothing further to pull from AOSP.

---

## 2. Proposed fix (minimal, safe)

`agents_out/r3_36_mtp_fix.diff` — 1 file, +4 lines (3 comment + 1 code):

```diff
diff --git a/bootable/recovery/mtp/ffs/MtpDevHandle.cpp b/bootable/recovery/mtp/ffs/MtpDevHandle.cpp
index e22ba55..0fe977d 100644
--- a/bootable/recovery/mtp/ffs/MtpDevHandle.cpp
+++ b/bootable/recovery/mtp/ffs/MtpDevHandle.cpp
@@ -60,6 +60,10 @@ int MtpDevHandle::sendEvent(mtp_event me) {
 }
 
 int MtpDevHandle::start(bool /* ptp */) {
+	// /dev/mtp_usb is single-open: f_mtp's mtp_open() fails with -EBUSY while
+	// open_excl is held. Release the construction-time descriptor (opened by
+	// twmtp_MtpServer::start()) before opening the device read-write here.
+	mFd.reset();
 	mFd.reset(TEMP_FAILURE_RETRY(open(mtp_dev_path, O_RDWR)));
 	if (mFd == -1) return -1;
 	return 0;
```

Exact changed lines in `bootable/recovery/mtp/ffs/MtpDevHandle.cpp` (original lines 62-66):
- new line 63: `\tmFd.reset();` (inserted; closes the inherited O_WRONLY fd, or no-op if `mFd == -1`)
- new lines 60-62: 3 comment lines

### 2.1 Why this fix

- It fixes the root cause at the only place where the second open happens, and makes
  `MtpDevHandle::start()` idempotent-safe: whatever descriptor the handle was constructed with is
  released before the reopen. After failed opens `mFd` is already -1, so repeated `start()` calls
  simply `open()` once.
- It is exactly the change two independent TWRP forks converged on (596f3de221, 6470404e9c).
- `mFd.reset()` (default arg -1) is already used in `MtpDevHandle::close()` (line 69) in the same
  file → no new include/API, guaranteed to compile; no `-W` impact.
- Zero change to control flow, timing structure, logging, or ABI; only the spurious failed open
  (and therefore the error line and the extra 800 ms) goes away.

### 2.2 Alternatives considered and rejected

| Alternative | Why not |
|---|---|
| Remove the non-FFS pre-open in `twmtp_MtpServer::start()` and pass `-1` (AOSP design; `MtpDevHandle::start()` becomes the only opener) | Also correct, but changes failure semantics: today a missing `/dev/mtp_usb` fails at the pre-open ("could not open MTP driver", child exits); with the pre-open removed `MtpServer::run()` would log `Failed to start usb driver!` every 800 ms forever. Leaves `mtp_device` unused; more lines touched. For a minimal rebuild-and-retest patch on a working device, keep the behaviour identical. |
| In `MtpDevHandle::start()` reuse an already-valid fd (`if (mFd >= 0) return 0;`) | **Broken with the current pre-open**: the pre-open is `O_WRONLY` (`mtp_MtpServer.cpp:77`), and `MtpDevHandle::read()` does `::read(mFd, ...)` which would fail `EBADF`. Would also require changing the pre-open to `O_RDWR` (2 files) and changes fd lifetime (fd stays open over `run()` return). |
| On `EBUSY` in `start()`, close and retry | More code than `reset()` first, same result. |
| Change only `open(mtp_device, O_WRONLY)` → `O_RDWR` | Does nothing: the node is still opened twice and `mtp_open()` still returns -EBUSY. |

### 2.3 Side-effect analysis

- **fd ownership**: unchanged — `MtpDevHandle::mFd` remains the sole owner. At most one fd is open
  at any time; the close happens before the open instead of after it. `unique_fd::reset()` preserves
  errno, so on a genuine failure `start()` still returns -1 with the `open()` errno.
- **Kernel state at close**: `mtp_release()` (f_mtp.c:1293-1299) only calls `mtp_unlock(open_excl)`.
  Nothing was ever read/written on the O_WRONLY fd, and `mtp_open()` re-initialises `state` on the
  next open, so closing it loses nothing. The reopen immediately re-takes the single-open slot.
- **First start now succeeds** (`MtpServer.cpp:168` false branch); the `MtpServer.cpp:171-179` block
  is not executed on cold boot; `I:[MTP] created new mtpserver object` / `mtppipe add storage 65539`
  lines are unchanged; `E:[MTP] Failed to start usb driver!` disappears; MTP is reachable ~0.8 s
  earlier.
- **MtpServer threads**: untouched. `mtppipe_thread` is created at `mtp_MtpServer.cpp:96-99` before
  `run()` and only touches `storages` / `server->addStorage` under the storage mutex; it never
  touches `mFd`. `sendObjectAdded/Removed` only emit events when `mSessionOpen` (false before the
  host opens a session), so the early store events are no-ops either way.
- **Disable_MTP / kill**: there is no `kill_connection` in this tree. `Disable_MTP()`
  (partitionmanager.cpp:2840-2875) does `kill(mtppid, SIGKILL)`; the kernel closes the child's single
  fd → `mtp_release` → `open_excl` unlocked. Since the fix never holds more than one fd, SIGKILL
  cannot leave a stale lock. Re-enabling (re-fork) then re-opens cleanly.
- **Repeated `start()` / `close()`**:
  - after `run()` ends (read error / unplug): `MtpServer.cpp:259 mHandle->close()` → `mFd.reset()`
    → next `run()` → `start()`: `mFd.reset()` is a no-op, one `open()` → same as before;
  - back-to-back `start()` without `close()` (not done by current code): now closes then opens →
    no EBUSY (previously EBUSY);
  - **retry path leak check**: on a failed `start()`, `mFd` is already -1 (the old fd was closed by
    the `reset(-1)` inside `start()`), so the `MtpServer.cpp:171-179` block creates
    `new MtpDevHandle(controlFd)` with `controlFd == -1` (non-FFS) and **does not delete the old
    `mHandle` object** → leaks one small `IMtpHandle` heap object per failure, **no fd leak**. This
    is pre-existing upstream behaviour (commit 495ad93f) and, with this patch, no longer reached on
    cold boot. (Optional follow-up, NOT in the diff: `delete mHandle;` before replacing it, or drop
    the mirror block as fork2 did. Left out to keep the patch minimal.)
- **FFS path** (if `/dev/usb-ffs/mtp/ep0` existed): not touched. `MtpFfsHandle` owns `mControl`
  (opened at `mtp_MtpServer.cpp:75`) and its `start()` never reopens it; `MtpDevHandle` is not used.
- **fastbootd / adb / MTP coexistence**: unchanged. The gadget switch is done by init
  (`sys.usb.config=none` → `mtp,adb` in `Enable_MTP()`; `Disable_MTP()` sets `adb`), with the MTP
  child SIGKILLed before the switch. `mtp.gs0` (f_mtp → `/dev/mtp_usb`) and `ffs.fastboot` /
  `ffs.adb` are separate functions/configs; the fix only affects the legacy `/dev/mtp_usb` handle.

---

## 3. Patch application (for the main thread — NOT applied here)

The diff paths are relative to the TWRP source root `/root/twrp` (`a/bootable/recovery/...`).

```bash
# dry-run checks done here (all rc=0):
#   cd /root/twrp                 && git apply --check -v  agents_out/r3_36_mtp_fix.diff
#   cd /root/twrp/bootable/recovery && git apply --check -p3 -v agents_out/r3_36_mtp_fix.diff
#   cd /root/twrp                 && patch -p1 --dry-run < agents_out/r3_36_mtp_fix.diff
# apply:
MSYS_NO_PATHCONV=1 WSL_UTF8=1 wsl.exe -d Debian -u root -- bash -lc \
  'cd /root/twrp && git apply /mnt/c/Users/Ignat/Downloads/Experiment/vsmart/agents_out/r3_36_mtp_fix.diff'
# (inside the bootable/recovery git repo: cd /root/twrp/bootable/recovery && git apply -p3 <diff>)
```

`/root/twrp/bootable/recovery` was clean before and after the dry-runs (git status empty; file sha1
unchanged). Build with `wsl_twrp_build_debian.sh`, then re-test on the phone.

---

## 4. Risk assessment

**Risk: LOW.**

- 1 functional line in 1 file; uses an API already called in the same file; no header, no makefile,
  no init.rc, no device-tree change.
- Only affects the non-FFS `/dev/mtp_usb` handle path (the one juniper uses).
- Removes a failed syscall sequence; cannot make a previously working path fail — after the fix the
  state at the start of the read loop is identical to what the old code reached on its second
  attempt (single O_RDWR fd owned by `mFd`), only 800 ms earlier and without the error line.
- Residual caveats: (1) compile not run here (read-only tree) — the main thread's rebuild is the
  compile check; (2) the pre-existing heap leak in the `MtpServer::run()` failure block remains,
  untouched and unreached on the happy path; (3) if `/dev/mtp_usb` is absent at Enable_MTP time the
  behaviour is unchanged (pre-open fails → child exits as before).

---

## 5. What to check on the rebuilt TWRP on the phone

1. **Cold boot to TWRP, pull the log** (`adb pull /tmp/recovery.log`): expect
   `I:[MTP] Starting MTP`, `I:[MTP] MTP fd: N`, `I:[MTP] created new mtpserver object`,
   `I:[MTP] mtppipe add storage 65539 '/data/media/0'`, and **no**
   `E:[MTP] Failed to start usb driver!` (and no `E:[MTP] could not open MTP driver`). There should
   be no 800 ms retry gap between "created new mtpserver object" and the first MTP traffic.
2. **Kernel side** (`adb shell dmesg | grep -i mtp`): exactly one `mtp_open` per enable, and **no**
   `mtp_open mtp_release not called returning EBUSY` line.
3. **Single fd** (`adb shell 'ls -l /proc/*/fd 2>/dev/null | grep mtp_usb'`): exactly one entry, in
   the forked MTP child (a `recovery` pid), none in the parent. During an MTP session this fd should
   be the only open of `/dev/mtp_usb`.
4. **Windows MTP**: plug in; Explorer shows the device; read a file from Internal Storage and write
   one back (same procedure as R3-31) — both succeed. Time from "Starting MTP" in the log to the
   device appearing on Windows should be ~0.8 s (was ~1.6 s).
5. **Toggle MTP off/on** in the TWRP UI (or `twrp` actions): MTP reconnects; log stays clean;
   after disabling, the `ls -l /proc/*/fd | grep mtp_usb` one-liner returns nothing (fd released on
   SIGKILL).
6. **Unplug/replug USB cable** without toggling: the request loop breaks, `run()` closes the fd and
   the outer loop reopens it — MTP recovers. (A single `E:[MTP] request read returned ...` line on
   unplug is the normal disconnect path, not this bug.)
7. **Regression spot-check**: `adb devices` / sideload still work when toggling `sys.usb.config`
   (`mtp,adb` ↔ `adb`); fastboot gadget untouched.

---

## 6. Reference evidence snippets

`agents_out/_r3_phone/recovery_coldboot.log`:
```
902:I:Starting MTP
905:I:[MTP] Starting MTP
932:I:[MTP] created new mtpserver object
933:I:[MTP] mtppipe add storage 65539 '/data/media/0'
934:E:[MTP] Failed to start usb driver!
```
(grep of the whole log: the string occurs exactly once; no `could not open MTP driver`, no
`Opening FFS EPO`, no `Using '...' for MTP device`.)

Kernel (Linux 4.14.117, `/root/k35/src/drivers/usb/gadget/function/f_mtp.c`, matches phone
`4.14.117` in `agents_out/_r3_phone/juniper_config.txt:3`):
```c
static int mtp_open(struct inode *ip, struct file *fp)
{
	printk(KERN_INFO "mtp_open\n");
	if (mtp_lock(&_mtp_dev->open_excl)) {
		pr_err("%s mtp_release not called returning EBUSY\n", __func__);
		return -EBUSY;
	}
	...
```
`dmesg_coldboot.txt` in `agents_out/_r3_phone/` is an Android-side dmesg and contains no MTP
lines, so the kernel-side EBUSY could not be quoted from a phone capture; it is established from
the 4.14.117 driver source plus the recovery.log timing.
