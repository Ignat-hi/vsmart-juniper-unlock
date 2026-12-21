# R3-31 — MTP end-to-end verification (Vsmart Joy 4 `juniper` in TWRP 3.7.1_12)

**VERDICT: YES — MTP works end-to-end from Windows on the currently booted TWRP.**
- Enumerate/list: YES (Shell COM sees `Joy 4` → `Internal Storage`, 17 top-level entries, subfolders list).
- Read (phone → Windows): YES (small 15 B file and 12.1 MB APK copied over MTP, sha256 matches device).
- Write (Windows → phone): YES (`mtp_test_r331.txt`, 11 B, created via Shell COM `CopyHere`; content/sha256 confirmed on device via adb; read back via MTP with matching hash).
- `E:[MTP] Failed to start usb driver!` in `/tmp/recovery.log`: **benign, one-shot, self-healing TWRP 12.1 startup double-open bug** — not a failure of MTP (full explanation + source path in §5).

Environment: Windows 11 (build 26200, PowerShell 7.6.11), phone serial `1387a80d0013`, `adb devices -l` →
`1387a80d0013           recovery product:twrp_juniper model:Joy_4 device:juniper transport_id:20`.
Scratch/logs: `agents_out/_r3_mtp/` (gitignored). No tracked files edited; no reboot; no partition writes; no fastboot/twrp commands.

---

## 1. Windows-side enumeration

### 1.1 PnP (`Get-PnpDevice -Class WPD` and the composite device)
```
Status  Class FriendlyName           InstanceId
------  ----- ------------           ----------
OK      WPD   Joy 4                  USB\VID_05C6&PID_9039&MI_00\7&1E6A65C1&0&0000
Unknown WPD   Joy 4                  USB\VID_18D1&PID_4EE2&MI_00\6&26AD32FA&0&0000   <- stale ghost (fastboot VID/PID), Present=False
```
`Get-PnpDeviceProperty` on `USB\VID_05C6&PID_9039&MI_00\7&1e6a65c1&0&0000`:
```
Status                 = OK   (Present=True)
Service                = WUDFWpdMtp
Manufacturer           = juniper
BusReportedDeviceDesc  = MTP
Parent                 = USB\VID_05C6&PID_9039\1387a80d0013
ContainerId            = {3FF8678A-C644-557D-B2DB-510871341A14}
ProblemCode            = 0
```
Composite parent `USB\VID_05C6&PID_9039\1387A80D0013` (Class USB) children:
```
Composite children: USB\VID_05C6&PID_9039&MI_00\7&1e6a65c1&0&0000; USB\VID_05C6&PID_9039&MI_01\7&1e6a65c1&0&0001
OK  WPD        Joy 4          USB\VID_05C6&PID_9039&MI_00\7&1E6A65C1&0&0000
OK  USBDevice  ADB Interface  USB\VID_05C6&PID_9039&MI_01\7&1E6A65C1&0&0001
```
(The other WPD entries — Samsung A52/A07, iPhone, Ventoy — are unrelated/ghost; only `VID_05C6&PID_9039` is this phone.)

### 1.2 Shell.Application COM `Namespace(17)` (PowerShell 7.6.11, `-Sta`)
`Namespace(17)` = "This PC", 3 items; portable device item `Joy 4`, `IsFolder=True`, WPD path
`::{20D04FE0-3AEA-1069-A2D8-08002B30309D}\\\?\usb#vid_05c6&pid_9039&mi_00#7&1e6a65c1&0&0000#{6ac27878-a6fa-4155-ba85-f98f491d4f33}`.
Children of `Joy 4`: 1 → `Internal Storage` (53.2 GB, 34.2 GB free, `SID-{10003,,57179713536}`), with **17 top-level items**:
```
Android  Music  Podcasts  Ringtones  Alarms  Notifications  Pictures  Movies  Download
DCIM  .adac  Call  .$recycle_bin$  games  Documents  panoramas  TWRP
```
Subfolder listings via the same MTP folder object:
```
/sdcard/.adac (5): settings, .nomedia, icons, icons.zip, .acbridge
/sdcard/Download (7): LuckyPatchers.com_Official_Installer_12.10.4.apk, video recordings,
  minecraft-pe-0_15_10.apk, com.teslacoilsw.launcher_..._apkmirror.com.apk, <folder> Google,
  F-Droid.apk, GCam_7.3.018_Urnyx05-v2.1_Wichaya_V2.7.3.apk
```
Logs: `agents_out/_r3_mtp/01_enum.ps1` / `01_enum.txt` (2.5 MB output: full MTP tree; Russian locale strings render as `?` in the redirected log — cosmetic).

---

## 2. READ test (phone → Windows over MTP)

Method: `$hostFolder.CopyHere($deviceFolderItem, 0x14)` then poll for the host file; hash with `Get-FileHash`; cross-check with adb `sha256sum` on the device.

Clean run (`05_read_check.ps1` / `05_read_check.txt`):
```
READ '/sdcard/.adac/settings' -> '...\agents_out\_r3_mtp\host\settings': 15 bytes in 283 ms;
  sha256=1489A0C81BBB5C12699BA0DEBF763A57D4D6A4C680F1D3BE3096193E2923150A;
  hex=73-68-6F-77-69-63-6F-6E-73-3D-74-72-75-65-0A; text='showicons=true\n'
```
adb cross-check (device):
```
-rw-rw-r-- 1 media_rw media_rw 15 2026-12-05 06:25 /sdcard/.adac/settings
1489a0c81bbb5c12699ba0debf763a57d4d6a4c680f1d3be3096193e2923150a  /sdcard/.adac/settings
```
Large-file read (in `02_rw.ps1` run; the function's own log line was swallowed by a PowerShell return-value artifact, but the file landed and was hashed by `sha256sum`):
```
device: -rw-rw-r-- 1 media_rw media_rw 12774751 2026-12-05 05:56 /sdcard/Download/F-Droid.apk
device: dac55a0d17b1edf7e7286b48cfbd70c7c52fbb32a00af062c68830a437c47959  /sdcard/Download/F-Droid.apk
host:   12774751 bytes  dac55a0d17b1edf7e7286b48cfbd70c7c52fbb32a00af062c68830a437c47959 *F-Droid.apk
```

---

## 3. WRITE test (Windows → phone over MTP)

Local file: 11 bytes `hello r331\n`, sha256 `956C13CEC8E5DEF5E2DEF304751B977AF427698563AD6D3A108272AA16C492F5`.
Action: `$internalFolder.CopyHere(<local path>, 0x14)` on the `Internal Storage` Folder object; the file appeared in a fresh `Shell.Application` enumeration after **563 ms** (`Internal Storage` 17 → 18 items).
adb cross-check (device, immediately after):
```
-rw-rw-r-- 1 root media_rw 11 2026-12-21 04:58 /sdcard/mtp_test_r331.txt
hello r331
od: 68 65 6c 6c 6f 20 72 33 33 31 0a
956c13cec8e5def5e2def304751b977af427698563ad6d3a108272aa16c492f5  /sdcard/mtp_test_r331.txt
```
Round-trip MTP read-back (`03_roundtrip.ps1` / `03_roundtrip.txt`):
```
[roundtrip] Shell COM sees 18 top-level items under Internal Storage; 'mtp_test_r331.txt' present = True
[roundtrip] copied device 'mtp_test_r331.txt' -> ...\roundtrip\mtp_test_r331.txt: 11 bytes, 367 ms,
  sha256=956C13CEC8E5DEF5E2DEF304751B977AF427698563AD6D3A108272AA16C492F5, content='hello r331\n'
```
Note on `02_rw.txt`: the first read-run log contains a PowerShell artifact (`Write-Output` inside the helper function was captured into the return value, so `ReadAllBytes` threw on a string array); the CopyHere itself succeeded and `Get-FileHash` printed the correct hash. The clean re-run is `05_read_check.txt`. No functional issue.

---

## 4. On-device cross-check (adb, read-only)

```
# adb devices -l
1387a80d0013  recovery product:twrp_juniper model:Joy_4 device:juniper transport_id:20
# id
uid=0(root) ... context=u:r:su:s0

# USB gadget
sys.usb.state=mtp,adb   sys.usb.config=mtp,adb   sys.usb.configfs=1   sys.usb.controller=4e00000.dwc3
/config/usb_gadget/g1/UDC = 4e00000.dwc3
/config/usb_gadget/g1/configs/b.1: f1 -> mtp.gs0 ; f2 -> ffs.adb
/config/usb_gadget/g1/functions: ffs.adb  ffs.fastboot  mass_storage.0  mtp.gs0

# ps -A | grep -i mtp
root  478  2  ...  rescuer_thread  ... I [f_mtp]      <- kernel f_mtp thread
root  750  477 ... mtp_read        ... S recovery      <- forked MTP server process (wchan=mtp_read)

# /proc/750: PPid=477, cmdline=/system/bin/recovery, Threads=3, fd 24 -> /dev/mtp_usb
# /dev/mtp_usb: crw-rw---- 1 root mtp 10, 47
# /dev/usb-ffs: only adb/ and fastboot/ (no mtp/ -> FFS MTP endpoint absent, kernel f_mtp path used)
# cat /proc/mounts | grep -i mtp  -> (no output, rc=1)
#   expected: MTP is a USB function + userspace server, not a filesystem mount;
#   /sdcard is /dev/block/sda17 f2fs rw

# /tmp/recovery.log (MTP-related lines, whole file grepped):
902:I:Starting MTP
903:I:Cannot find file /sys/class/android_usb/android0/idVendor
904:I:Cannot find file /sys/class/android_usb/android0/idProduct
905:I:[MTP] Starting MTP
906:I:sending message to add 65539 '/data/media/0' 'Internal Storage'
907:I:Message sent, add storage ID: 65539 '/data/media/0'
908:MTP Enabled
932:I:[MTP] created new mtpserver object
933:I:[MTP] mtppipe add storage 65539 '/data/media/0'
934:E:[MTP] Failed to start usb driver!
```
Only **one** `E:[MTP] Failed to start usb driver!` in the entire log (line 934); no later MTP errors, and the server is alive (`pid 750` blocked in kernel `mtp_read`, fd 24 = `/dev/mtp_usb`).

---

## 5. Explanation of `E:[MTP] Failed to start usb driver!` vs actual state

Source: TWRP 12.1 tree in WSL Debian at `/root/twrp` (matches the built image), `bootable/recovery/...`.

1. `partitionmanager.cpp:2772-2810` `TWPartitionManager::Enable_MTP()` creates a pipe and calls `mtp->forkserver(mtppipe)`; `twrpMtp.cpp:96` forks a child that runs `twrpMtp::start()` → `twmtp_MtpServer::start()` (this is why the server is separate process **750**, child of recovery 477, with comm `recovery`).
2. `mtp/ffs/mtp_MtpServer.cpp:72-80`: `ffs_ok = access(FFS_MTP_EP0, W_OK) == 0`, with `FFS_MTP_EP0 = "/dev/usb-ffs/mtp/ep0"` (`MtpDescriptors.h:24`). On this device the gadget is configfs `mtp.gs0`/`f_mtp`; `/dev/usb-ffs` contains only `adb` and `fastboot`, so `ffs_ok == false` → `controlFd = open("/dev/mtp_usb", O_WRONLY)` (succeeds — this is the first open; the alternative failure log `could not open MTP driver, errno: N` is absent from recovery.log).
3. `MtpServer.cpp:122-129` constructor: `ffs_ok` false → `mHandle = new MtpDevHandle(controlFd)`; `MtpDevHandle`'s `unique_fd mFd` now holds that **O_WRONLY fd**.
4. `server->run()` (`MtpServer.cpp:167-182`) → `MtpDevHandle::start()` (`MtpDevHandle.cpp:43-47`):
   `mFd.reset(TEMP_FAILURE_RETRY(open("/dev/mtp_usb", O_RDWR))); if (mFd == -1) return -1;`
   The `open()` is evaluated **while the O_WRONLY fd is still open** in the same process. The `f_mtp` kernel driver allows a single opener (second open rejected with EBUSY) → `-1` → line 169 `MTPE("Failed to start usb driver!\n")` = the `E:[MTP]...` log line.
5. Error path: `mHandle->close()` (the failed `reset()` already closed the old fd), tries `open("/dev/usb-ffs/mtp/ep0")` (ENOENT), installs `MtpDevHandle(-1)`, returns.
   `twmtp_MtpServer::start()` wraps `server->run()` in `while (true) { server->run(); usleep(800000); }`, so 800 ms later the open is retried — now with no fd held — and **succeeds**; the loop then blocks in `mRequest.read(mHandle)` → kernel `mtp_read`.
6. Observed proof: exactly one `E:` line at boot; pid 750 PPID 477 has `wchan=mtp_read` and holds `fd 24 -> /dev/mtp_usb`; kernel thread `[f_mtp]` (pid 478) present; Windows PnP `Joy 4` OK; Shell COM listing + read + write all succeed end-to-end.

**Conclusion:** TWRP 12.1 startup quirk (double open of the single-open `/dev/mtp_usb` before the control fd is released), self-healed by the 800 ms retry loop. It costs ~1.6 s of MTP availability at boot (0.8 s pre-usleep + 0.8 s retry) and the misleading log line, but MTP is **not** broken. `/proc/mounts` having no `mtp` entry is expected and not evidence of a problem.

---

## 6. Fix suggestions (optional — nothing functionally broken)

If the misleading error / startup delay should be removed (TWRP source patch, not applied here):
- In `bootable/recovery/mtp/ffs/MtpDevHandle.cpp` `start()`: release the existing fd **before** opening, e.g. `mFd.reset();` then `mFd.reset(TEMP_FAILURE_RETRY(open(mtp_dev_path, O_RDWR)));` — removes the EBUSY on the first attempt (the 800 ms retry already does effectively this).
- Or in `mtp_MtpServer.cpp`: when `!ffs_ok`, open `mtp_device` with `O_RDWR` instead of `O_WRONLY` and have `MtpDevHandle::start()` reuse an already-valid fd (`if (mFd < 0) mFd.reset(open(...)); return mFd < 0 ? -1 : 0;`); or pass `-1` as controlFd when FFS is unavailable and let `start()` do the single `O_RDWR` open.
- No device-side change is required for MTP to work.

---

## 7. Cleanup

```
# adb shell 'rm -f /sdcard/mtp_test_r331.txt; echo rm_rc=$?; ls -la /sdcard/mtp_test_r331.txt'
rm_rc=0
ls: /sdcard/mtp_test_r331.txt: No such file or directory   (ls_rc=1)

# fresh Shell COM enumeration afterwards:
[check] Shell COM sees 17 top-level items under Internal Storage; 'mtp_test_r331.txt' present = False
```
Local scratch copies removed (`host/settings`, `host/F-Droid.apk`, `roundtrip/mtp_test_r331.txt`, local `mtp_test_r331.txt` deleted; `host/` dir removed). Evidence kept in `agents_out/_r3_mtp/`: `01_enum.ps1/.txt`, `02_rw.ps1/.txt`, `03_roundtrip.ps1/.txt`, `04_cleanup.txt`, `05_read_check.ps1/.txt`.

No tracked files were modified; no reboot, no partition write, no fastboot/twrp command; the only device change was creating and removing `/sdcard/mtp_test_r331.txt`.
