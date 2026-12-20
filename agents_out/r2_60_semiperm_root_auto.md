# r2_60 — Semi-permanent root: boot-persistent auto re-root (RMG-style) for juniper (Android 10)

Author: r2_60 subagent. Scope: the **boot-time re-root / persistence** half of the user question
("make a semi permanent root as hyperramzey repo does it with auto reinstall and head controller like
kernelsu"). The daemon-side hardening is r2_12's deliverable (`r2_12_temp_root_improve.md`,
`vsmart_kgsl_root_v4.c`); this report only re-triggers from outside.

**Constraint note:** all phone probes in this report are read-only. No property was changed, no
setting touched, no reboot issued by this agent, no exploit run by this agent. During the work the
phone was rebooted by the concurrent r2_12 agent (boot_id `df7201fe…` → `e208bca1…`, uptime 978 s at
probe time) and v4 was re-run on that fresh boot at 17:11 (`/data/local/tmp/v4_freshboot.log`);
that log is used below only as evidence.

---

## 0. TL;DR recommendation

**Recommended: Design B — "ADB-TCP boot service"** (RMG's architecture adapted to Android 10):

1. One-time setup with one temp-root session: append the app's RSA-2048 ADB public key to
   `/data/misc/adb/adb_keys` and `setprop persist.adb.tcp.port 5555`.
2. After every reboot adbd (started by init from `persist.sys.usb.config=adb`) reads
   `persist.adb.tcp.port` and listens on **TCP 0.0.0.0:5555** (AOSP 10 `main.cpp:243-259` →
   `local_init` → `tcp_listen_inaddr_any`). No USB needed.
3. An APK `BootReceiver` (BOOT_COMPLETED) → foreground service → minimal local ADB client
   (legacy `A_AUTH` SHA1withRSA, ported from RMG's `LocalAdbClient.kt`) connects to
   `127.0.0.1:5555`, authenticates with its pre-installed key, opens
   `shell:/data/local/tmp/juniper_root 20 10` → the exploit runs as **uid 2000 `u:r:shell:s0`,
   Seccomp 0** — the exact context every successful run so far used. **No exploit patch needed.**
4. The service then periodically pings the daemon (`shell:/data/local/tmp/juniper_root ping`) and
   re-runs the exploit if the ping fails (daemon-death plug) — with backoff, because each exploit
   run spikes memory and makes LMK kill cached apps (observed in the 17:11 log).
5. Optional fallback (Design A): bundle a patched `libjuniper_root.so` in the APK and exec it from
   `nativeLibraryDir` if the ADB route fails (requires the launcher-uid patch to v4; root shells
   inherit the app seccomp filter — reduced capability).

Why B over A: it uses the **proven shell-domain path** with zero exploit changes, does not inherit
the app's seccomp filter (full root shell: reboot/mount/setuid work), and mirrors RMG. Cost: adbd is
network-exposed on 5555 with RSA auth only (same trust model as USB debugging), and one root setup
step is needed. Design A is the zero-network alternative but is unproven from `untrusted_app`
(race + seccomp + RLIMIT) and needs code changes.

---

## 1. RMG's exact boot-time re-root chain (reference implementation)

Source: `refs/Root-My-Galaxy` (verified by reading; cross-checked with `agents_out/r2_10_rmg_app.md`
§5.2). RMG = `dev.busung.s25uroot`, Samsung Fold5, minSdk 33.

### 1.1 Manifest (`app/src/main/AndroidManifest.xml`)

- Permissions (lines 4–14): `INTERNET`, `REQUEST_INSTALL_PACKAGES`, `RECEIVE_BOOT_COMPLETED`,
  `SCHEDULE_EXACT_ALARM`, `USE_EXACT_ALARM`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_SPECIAL_USE`,
  `WAKE_LOCK`, `POST_NOTIFICATIONS`, `WRITE_SECURE_SETTINGS` (plus package-install/query stuff for
  its updater).
- `BootReceiver` (lines 50–58): `android:directBootAware="true"`, intent-filter `priority="1000"` with
  `LOCKED_BOOT_COMPLETED` and `BOOT_COMPLETED`.
- `RootOnBootService` (lines 60–61): `directBootAware="true"`, FGS (`specialUse` on API 34+).

### 1.2 Trigger ladder (`BootReceiver.kt`)

- Entry: `onReceive` accepts `BOOT_COMPLETED`, `LOCKED_BOOT_COMPLETED`, or internal
  `ACTION_RETRY` = `dev.busung.s25uroot.action.AUTO_ROOT_RETRY` (lines 38–40, 155).
- Starts `context.startForegroundService(serviceIntent)` (line 98); if that did not start, schedules
  an AlarmManager retry (line 107).
- Retry ladder: delays 2 / 5 / 9 min; first `am.setExactAndAllowWhileIdle(RTC_WAKEUP, …)` (lines
  133–134), fallback `am.setAlarmClock(AlarmClockInfo(…), pending)` (line 146 — always-exact and
  allowlist-granting); `MAX_RETRIES = 3` (line 204) for receiver-level retries; cancel-all helper
  lines 198–204. PendingIntent targets the receiver with `ACTION_RETRY` (lines 161–165, 185).

### 1.3 Service pipeline (`RootOnBootService.kt`)

- Single-instance guard: static `AtomicBoolean RUNNING` (lines 58–61, 834); duplicate start ignored.
- FGS notification (lines 732, 791–799); wake lock `PARTIAL_WAKE_LOCK` held `PIPELINE_WAKELOCK_MS`
  (lines 134–139); forces `Settings.Global.STAY_ON_WHILE_PLUGGED_IN` while running and restores it in
  `finally` (lines 145–152, 178).
- Failsafe watchdog executor `"rmg-watchdog"` that force-unwinds a wedged pipeline after the wake
  lock budget (lines 158–173).
- Core flow (lines 270–271): `WirelessAdbSession.open(this)` — on Android 11+ wireless debugging:
  `adb_wifi_enabled=1` (WRITE_SECURE_SETTINGS, `AdbPairing.kt:16`), mDNS `_adb-tls-connect._tcp`
  (`AdbMdns.kt:95`), SPAKE2 pairing (`AdbPairingClient.kt`), TLS 1.3 `A_STLS`; then a `LocalAdbClient`
  connection to the loopback adbd.
- `adb.push(exploit, …)`, `adb.push(rootHelper, …)`, `adb.push(ksud, …)` (lines 388–390),
  `shellStreaming("$remoteHelper --run-payload $remotePayload …")`
  (`InstallViewModel.kt:379`; helper `DirtyFragRunner.kt`), wait for exploit completion, late-load
  KernelSU `ksud` (`DirtyFragRunner.kt:30-31, 258`), module activation (lines 562, 590–610), wind-down.
- Failure: `adb.shell("sync; sleep 2; reboot")` then `Thread.sleep(20_000)` up to
  `MAX_BOOT_RETRIES = 6` (lines 535–548, 812) — "reboot to retry".
- `LocalAdbClient.kt` **legacy auth** (the Android-10-portable part): on `A_AUTH` + `ADB_AUTH_TOKEN`
  it signs the 20-byte token with `SHA1withRSA` (lines 114–117, 455–459) and, if asked, sends
  `ADB_AUTH_RSAPUBLICKEY` (line 120); constants `A_CNXN 0x4e584e43`, `A_AUTH 0x48545541`
  (lines 565–566). Public key is the 524-byte Android `RSAPublicKey` blob base64-encoded
  (`AdbKeyManager.kt`).

### 1.4 What RMG relies on that does not exist on Android 10

Wireless-debugging TLS / SPAKE2 pairing / mDNS / dynamic port (API 30+), `specialUse` FGS type and
runtime `POST_NOTIFICATIONS` (API 34), `SCHEDULE_EXACT_ALARM` permission gate (API 31+). On API 29
`setExactAndAllowWhileIdle`/`setAlarmClock` need no permission, `startForeground(id, notif)` is
enough, and `BOOT_COMPLETED` → `startForegroundService` is allowed. Plain `adbd` over
**`persist.adb.tcp.port`** replaces the whole wireless-debugging stack (section 2.B).

---

## 2. Juniper option analysis (with evidence)

### 2.0 Device facts used below (read-only probes, 2026-12-20 ~17:00–17:45)

```
$ adb shell id
uid=2000(shell) gid=2000(shell) groups=2000(shell),1004(input),1007(log),1011(adb),1015(sdcard_rw),
1028(sdcard_r),3001(net_bt_admin),3002(net_bt),3003(inet),3006(net_bw_stats),3009(readproc),3011(uhid)
context=u:r:shell:s0
$ adb shell getprop | grep -iE 'adb|usb.config|vbmeta|verifiedboot|crypto|debuggable'
[init.svc.adbd]: [running]
[persist.sys.usb.config]: [adb]
[ro.adb.secure]: [1]
[ro.boot.vbmeta.device_state]: [locked]
[ro.boot.verifiedbootstate]: [green]
[ro.crypto.state]: [encrypted]   [ro.crypto.type]: [file]   (FBE)
[ro.debuggable]: [0]             [sys.usb.config]: [mtp,adb]  [sys.usb.configfs]: [1]
$ adb shell getprop persist.adb.tcp.port     -> (empty)
$ adb shell getprop service.adb.tcp.port     -> (empty)
$ adb shell ls -lZ /data/misc/adb
-rw-r----- 1 system shell u:object_r:adb_keys_file:s0  723 2026-12-17 02:55 adb_keys
-rw------- 1 system shell u:object_r:adb_keys_file:s0  828 2026-12-20 17:09 adb_temp_keys.xml
$ adb shell ls -ldZ /data/local/tmp; ls -lZ /data/local/tmp/juniper_root*
drwxrwx--x 3 shell shell u:object_r:shell_data_file:s0 3488 2026-12-20 17:44 /data/local/tmp
   (mode 771: other gets only --x, so an app uid cannot create files there even when permissive)
-rwxr-xr-x 1 shell shell … 1447832 2026-12-20 16:04 juniper_root      (v4, same as juniper_root_v4)
$ adb shell 'ls -lZ /sys/fs/selinux/enforce; cat /proc/self/oom_score_adj'
-rw-r--r-- 1 root root u:object_r:selinuxfs:s0 /sys/fs/selinux/enforce
-1000
$ adb shell cat /proc/self/status | grep -E 'Seccomp|Threads|NoNewPrivs'
Threads: 1   NoNewPrivs: 0   Seccomp: 0          (shell: no seccomp filter)
$ adb shell 'cat /proc/iomem' -> cat: /proc/iomem: Permission denied     (even for shell)
$ adb shell su -c id  (via /data/local/tmp/juniper_root su -c id)
uid=0(root) gid=0(root) groups=0(root),1004(input),…,3011(uhid) context=u:r:shell:s0
```

Static data (pulled via adb shell; read-only): `/sys/fs/selinux/policy` (708 920 B) and
`/system/etc/selinux/plat_sepolicy.cil` (22 256 lines) in `agents_out/_r2_60_scratch/`; live policy
inspected with setools 4.7.1 (`sesearch`, `seinfo`) in WSL Debian. AOSP 10 sources fetched from
android.googlesource.com (`android10-release` branch) into the same scratch dir:
`adbd_main.cpp`, `transport_local.cpp`, `auth.cpp`, `adb_utils.cpp`, `seccomp_policy.cpp`,
`property_service.cpp`.

Current state: a v4 daemon pair is alive from the 17:11 fresh-boot run (pid 21614 active, 21615
standby), `getenforce` = Permissive, `/data/local/tmp/juniper_root.creds`:
`phase=daemon uid=0 euid=0 gid=0 egid=0 pid=21614 boot_id=e208bca1-…`.

---

### 2.A Option A — app launches a bundled native payload as `untrusted_app`

Design: APK ships the exploit as `jniLibs/arm64-v8a/libjuniper_root.so` (`extractNativeLibs=true`,
so it lands under `/data/app/…/lib/arm64/`, label `apk_data_file`), `BootReceiver`/FGS does
`Runtime.exec(nativeLibraryDir + "/libjuniper_root.so")` or forks/execs it. The binary is a
**static ARM aarch64 ELF executable** (`file`: "ELF 64-bit LSB executable, ARM aarch64, statically
linked, with debug_info, not stripped"; no dynamic section), so no linker64 dependency.

#### A.1 Can an `untrusted_app` execute it? — policy says yes

```
$ sesearch -A -s appdomain -t apk_data_file -c file policy.bin
allow appdomain apk_data_file:file { execute execute_no_trans getattr ioctl lock map open read }
$ sesearch -A -s untrusted_app -t app_data_file -c file | grep execute
allow untrusted_app_all app_data_file:file { execute getattr ioctl lock map open read }   # no execute_no_trans!
```
(Executing from the writable app home dir `app_data_file` is blocked for targetSdk≥29 — no
`execute_no_trans`; only `untrusted_app_25/_27` have it. **The payload must live in
`nativeLibraryDir` (`apk_data_file`), not in `filesDir`.** The APK must be targetSdk 29 or the
25/27 rule applies only to legacy targets.)

#### A.2 Can the KGSL exploit work from `untrusted_app`? — SELinux policy analysis

Live policy (enforcing-state rules; `sesearch -A … policy.bin`):

| Access needed by the exploit | Rule in live policy | Verdict |
|---|---|---|
| `/dev/kgsl-3d0` open/ioctl/mmap/read/write | `allow untrusted_app gpu_device:chr_file { append getattr ioctl lock map open read write }` (device is `crw-rw-rw- system system u:object_r:gpu_device:s0`) | allowed |
| fork children (spray), signals, setrlimit | `allow untrusted_app untrusted_app:process { fork … sigchld sigkill signal signull sigstop … setrlimit }` | allowed |
| `execmem` (mprotect PROT_EXEC) | `allow untrusted_app untrusted_app:process execmem` | allowed
| `execmod` | none for untrusted_app (not needed) | n/a |
| abstract unix socket bind/listen/accept + self connect | `allow untrusted_app untrusted_app:unix_stream_socket { accept append bind connect connectto create … listen … }` | allowed |
| AF_INET sockets (socket-holder spray) | `allow untrusted_app port_type:tcp_socket name_bind`; needs the app to hold `android.permission.INTERNET` (paranoid networking / AID_INET) | allowed with manifest perm |
| read `/proc/version` (kernel guard) | untrusted_app has no `proc_version`/`proc` file allows (`allow domain selinuxfs:file getattr` only; no `proc:file` rules for untrusted_app) | **denied** → v4 `check_kernel()` line 489–494: `fd < 0` → returns 0 (proceeds) |
| read `/proc/iomem` (phys kernel base hint) | no allow for untrusted_app (shell fails too: `cat /proc/iomem: Permission denied`) | denied → `phys_kernel_code = 0`; default bases list used — same as the successful fresh-boot shell run |
| write `/sys/fs/selinux/enforce` | `allow untrusted_app selinuxfs` = only `domain selinuxfs:dir search; file getattr` | **open denied** → `selinux_direct = 0` |
| **SELinux off via physical PTE write** | no SELinux check — `/dev/kgsl` mmap + PTE alias window, no caps needed (shell has CapBnd 0xc0, no caps) | **this is the path that actually works (see A.3)** |

Also: the socket-holder/daemon listener is labelled `untrusted_app` (abstract sockets take the
creating SID); self-connect is allowed by the rule above, so even before SELinux goes permissive the
daemon's `@juniper_rootd` socket works from app context.

#### A.3 Important discovery: the `selinuxfs` "direct write" path is dead for everyone; only the PTE write works

The round-1 review assumed the uid-0 child (after the cred patch) flips SELinux by writing
`/sys/fs/selinux/enforce` ("kernel SID"). Two facts say otherwise:

1. v2.3+ patches the cred **in place** (keeps `cred->security`), so the SID never changes (the
   daemon is `u:r:shell:s0` — see `su -c id` output above). There is no init_cred/ kernel-SID switch.
2. Writing `/sys/fs/selinux/enforce` is gated by the SELinux `security:setenforce` permission, and
   this policy **neverallows it for every domain**:

```
$ sesearch -A -c security -p setenforce policy.bin          -> (empty: no allow exists)
plat_sepolicy.cil:6744  (neverallow base_typeattr_167 kernel (security (setenforce)))
plat_sepolicy.cil:21863 (typeattributeset base_typeattr_167 (all))
$ adb shell '… su -c dmesg' | grep setenforce
[...] avc: denied { setenforce } for comm="CORAL10104" scontext=u:r:shell:s0
      tcontext=u:object_r:kernel:s0 tclass=security permissive=0
```
(`CORAL10104` is the v4 selected child at uid 0; the denial was `permissive=0`, i.e. while still
enforcing, during the 17:11 fresh-boot run. `allow shell kernel:security { check_context compute_av }`
only — no setenforce. Even `init` has no allow.)

Consequence: in the fresh-boot run the child's `open(enforce, O_WRONLY)` failed, `selinux_direct`
stayed 0, and the parent fell through to `disable_selinux_via_pagetables()` — which **succeeded**
with the default base list (`phys_kernel_code == 0`, because `/proc/iomem` is unreadable for shell):

```
# /data/local/tmp/v4_freshboot.log (17:11, fresh enforcing boot, launched from adb shell)
RACE_WON attempt=1 delay_us=10
SPRAY_TARGET requested=13600 effective=13425 rlimit_nproc=13681
CRED_PATCH_CONFIRMED cred=0xffffffc0a340b480 uid=0 caps=0x3fffffffff session_keyring=…
ROOT_STAGE uid_result=0 task=0xffffffc04a1e0000 init=0x0 cred=0xffffffc0a340b480 slide=0x0
SELINUX_ENFORCING_CANDIDATE base=0x80080000 bytes=132,198,49,86,122,38,132,230
SELINUX_ENFORCING_CANDIDATE base=0x80000000 bytes=174,159,1,1,20,204,174,159
SELINUX_ENFORCING_CANDIDATE base=0x40080000 bytes=1,0,0,0,1,0,0,0
SELINUX_ENFORCING_WRITE base=0x40080000 new=0 mode=0
SELINUX_PERMISSIVE_CONFIRMED
DAEMON_STAGE=1 errno=0 forked=21614
PONG uid=0 euid=0 version=3
SELFCHECK_PING_OK
ROOT_OK socket=juniper_rootd client=/data/local/tmp/juniper_root su -c id
ROOT_DAEMON_DETACHED
rc=0
```
(`v4` line 1069: `if (mode == '0' || (!read_ok && newval == 0)) disabled = 1;` — even if the
post-write selinuxfs open were denied, the physical readback `newval == 0` confirms. Under
`untrusted_app` the post-write open happens while permissive, so it succeeds and reads `'0'`.)

So **the exploit does not depend on SELinux permissions or capabilities for the SELinux-off step**;
it uses the GPU PTE window only. That part is launch-domain independent.

#### A.4 Remaining blockers specific to `untrusted_app`

1. **Launcher-uid gate (hard blocker, needs patch P1).** `vsmart_kgsl_root_v4.c:1612`:
   `(peer.uid != 0 && peer.uid != 2000)` → `D` denied. The app (uid `u0_aNNN`) could launch the
   exploit, the exploit would root and fork the daemon, but the app's later `su -c …` gets `D`, and
   the daemon self-check (`line 2656: su --ping` from the app uid) fails too. Patch: accept the
   launcher uid — e.g. pass it in argv/env to the exploit at launch (`--client-uid <uid>`), store it
   in `shared`, and allow `peer.uid == launcher_uid` in `serve_connection` (and in the ping check,
   which uses the same socket). ~10 lines.
2. **Seccomp filter inherited by daemon and all root shells (fundamental, cannot be patched).**
   App processes run with `Seccomp: 2` (measured on systemui: `Seccomp 2`, `Threads 54`,
   `NoNewPrivs 0`, `Max processes 13681`, `Max open files 32768`); filters are inherited across
   fork+exec. AOSP 10 `bionic/libc/seccomp/seccomp_policy.cpp`: `Disallow()` = `SECCOMP_RET_TRAP`
   (SIGSYS, process dies); `ValidateSetUidGid()` (lines 186–200) allows only `setresuid/setresgid`
   with arguments inside the app's uid/gid range; the rest of the app blacklist traps
   `setuid/setgid/setgroups/setreuid/setregid`, `mount/umount2`, `reboot`, `init_module`,
   `delete_module`, `chroot`, `sethostname/setdomainname`, `clock_settime/settimeofday`,
   `swapon/swapoff`, `adjtimex`, `acct`, `syslog`. Result: the Design-A root shell **cannot**
   reboot, remount `/system`, insmod, chroot, setuid/setgid to other uids, or set time. File ops,
   sockets, `kill`, `ioctl` (e.g. iptables setsockopt), `su -c id`, FBE data access still work.
3. **DAC on `/data/local/tmp` pre-permissive.** dir `drwxrwx--x shell shell`; app uid lacks write
   and SELinux gives `untrusted_app_all shell_data_file:file { getattr ioctl lock map open read }` +
   `appdomain … { getattr write }` (no create/add_name/execute). So the parent's `jdiag()` and the
   child's `write_creds()` (before permissive) silently fail; once SELinux is permissive the uid-0
   daemon (full caps, CAP_DAC_OVERRIDE) can create/write them. Non-fatal to the exploit.
4. **RLIMIT_NPROC spray headroom** is shared with the app's own threads: measured `rlimit_nproc =
   13681`, fresh-boot shell run used `effective=13425`. An app process with ~20–40 threads leaves a
   similar budget; the race was won at attempt 1 on the fresh boot, but **unverified** from
   `untrusted_app` (and the app itself has more SELinux/audit overhead per fork).
5. **No APK-free way to test app context**: no debuggable package is installed (`dumpsys package`
   shows no `DEBUGGABLE`), `run-as` has nothing to run, `app_process` over adb shell runs in
   `u:r:shell:s0` not `untrusted_app`; and with SELinux currently permissive, runtime denial tests
   would not be meaningful anyway. Verifying A needs a minimal APK and an enforcing reboot.
6. **Stopped-state**: after `am force-stop` (or a fresh install never opened) the app receives no
   BOOT_COMPLETED until launched manually again (same as B).

**Verdict A:** technically possible (policy allows every syscall path; PTE SELinux-off proven from
a non-root, capability-less shell; only P1 is missing) but **unproven end-to-end** and yields a
seccomp-crippled root. Keep as fallback/hybrid.

---

### 2.B Option B — adbd over TCP + BootReceiver/FGS + local ADB client (RECOMMENDED)

#### B.1 Does adbd on this Android 10 build listen on TCP after reboot without USB? — YES (AOSP 10 proof + device binary)

Device: `/system/bin/adbd` (30 232 B, `u:object_r:adbd_exec:s0`; pulled to scratch `adbd.bin`).
`strings` on that binary contains `persist.adb.tcp.port`, `service.adb.tcp.port`, `tcp:%d`,
`using port=%d`, `adbd listening on port` — identical to AOSP 10
`system/core/adb/daemon/main.cpp` (android10-release):

```cpp
/* main.cpp:243-259 */
// If one of these properties is set, also listen on that port.
// If one of the properties isn't set and we couldn't listen on usb, listen on the default port.
std::string prop_port = android::base::GetProperty("service.adb.tcp.port", "");
if (prop_port.empty()) {
    prop_port = android::base::GetProperty("persist.adb.tcp.port", "");
}
int port;
if (sscanf(prop_port.c_str(), "%d", &port) == 1 && port > 0) {
    D("using port=%d", port);
    setup_port(port);
} else if (!is_usb) {
    setup_port(DEFAULT_ADB_LOCAL_TRANSPORT_PORT);
}
```
- `setup_port(port)` → `local_init(port)` → `transport_local.cpp:300-319`: on device (non-goldfish)
  `server_socket_thread(tcp_listen_inaddr_any, port)` → **`network_inaddr_any_server(port)` — binds
  `0.0.0.0`** (all interfaces, not loopback-only), in addition to USB.
- Because `persist.adb.tcp.port` is a `default_prop` and `adbd ∈ coredomain`,
  `adbd ∈ core_property_type` readers can read it:
  `sesearch -A -s adbd -t default_prop policy.bin` → `allow coredomain core_property_type:file { getattr map open read }`;
  `seinfo -a coredomain -x policy.bin` contains `adbd`; `-a core_property_type` contains `default_prop`.
  (Property contexts: `plat_property_contexts:97` `* u:object_r:default_prop:s0`;
  `service.adb.tcp.port` is `shell_prop` line 48; `persist.adb.tcp.port` is not listed anywhere →
  default_prop.)
- adbd is started at every boot without USB: persist props loaded early (`/data/property/persistent_properties`,
  init `load_persist_props`), `persist.sys.usb.config=adb` → `sys.usb.config=adb` → init rc
  (`init.usb.rc` / `init.usb.configfs.rc`: `on property:sys.usb.config=adb && sys.usb.configfs=1 →
  start adbd`) → `init.svc.adbd=running` (observed on the current boot).
- Auth is enforced: `auth.cpp:52 bool auth_required = true;` and `main.cpp:208-215` only relax it
  for `ALLOW_ADBD_NO_AUTH` or unlocked bootloader (`is_device_unlocked()` = `ro.boot.verifiedbootstate
  == "orange"`, main.cpp:61-63). Here `green` + `ro.adb.secure=1` → auth required. After drop
  privileges adbd runs as AID_SHELL with groups incl. AID_INET; `u:r:adbd:s0`; spawned shells are
  uid 2000 `u:r:shell:s0` with **Seccomp 0** (measured).
- Key verification re-reads the file **on every auth** (`auth.cpp:54-99`):
  `static constexpr const char* key_paths[] = { "/adb_keys", "/data/misc/adb/adb_keys", nullptr };`
  each line: `b64_pton(line) == ANDROID_PUBKEY_ENCODED_SIZE` (524-byte Android RSA pubkey struct),
  `android_pubkey_decode`, `RSA_verify(NID_sha1, token, sig)`. So appending the app's key line to
  `/data/misc/adb/adb_keys` takes effect immediately; no restart/prompt needed.
  The phone's `adb_keys` exists: 723 B, 0640 `system shell`, `u:object_r:adb_keys_file:s0`, line 1
  is the host's key (`Ignat@DESKTOP-3S2KROU`), created 02:55 — i.e. this file is the live store.

#### B.2 SELinux for the app's loopback connection

```
$ seinfo -a netdomain -x policy.bin | tr ' \t' '\n\n' | grep -x untrusted_app   -> untrusted_app
$ sesearch -A -s untrusted_app -t port_type -c tcp_socket policy.bin
allow netdomain port_type:tcp_socket name_connect;
allow untrusted_app port_type:tcp_socket name_bind;
$ seinfo -a port_type -x policy.bin   -> attribute port_type; member: port   (single catch-all type)
$ seinfo --portcon policy.bin         -> 0 portcon rules
$ sesearch -A -s adbd -t port_type -c tcp_socket policy.bin
allow adbd port_type:tcp_socket name_bind;   (+ node_type node_bind)
```
No portcon → every TCP port has type `port` ∈ `port_type` → untrusted_app may `connect` to any TCP
port (incl. 127.0.0.1:5555) and adbd may `bind` any port. The app also needs
`android.permission.INTERNET` in the manifest (AID_INET for AF_INET sockets — paranoid networking).

#### B.3 One-time setup (requires one temp-root session; all commands run via the root shell)

```sh
# 0) install APK, open it once (generates app RSA-2048 key, writes its ADB pubkey line to
#    /sdcard/Android/data/<pkg>/files/adb_public_key.txt and shows it; app must not be in stopped state)
# 1) append the app key line to the persistent ADB key store (label preserved by append; file is 0640 system:shell)
/data/local/tmp/juniper_root su -c 'cat /sdcard/Android/data/<pkg>/files/adb_public_key.txt >> /data/misc/adb/adb_keys'
# 2) persistent TCP port (persist.* is written to /data/property/persistent_properties; property_service
#    set is a SELinux default_prop check that only passes while permissive — the temp-root session is)
setprop persist.adb.tcp.port 5555        # run via the root shell (uid 0); any non-5555 port works too
# 3) verify then reboot
getprop persist.adb.tcp.port              # -> 5555
```
Notes: (a) step 2 from the temp-root shell is allowed because the exploit has set SELinux
permissive; in enforcing mode `shell`/`init` only — `sesearch -A -t default_prop -c property_service`
→ `allow init property_type:property_service set` only. (b) Property persistence is unconditional
for `persist.*` once `persistent_properties_loaded` (`property_service.cpp:183`:
`if (persistent_properties_loaded && StartsWith(name, "persist.")) WritePersistentProperty(name, value);`).
(c) Writing into the existing `adb_keys` inode keeps `adb_keys_file` label; if it were missing:
create then `restorecon /data/misc/adb/adb_keys' + `chown system:shell; chmod 0640`.

#### B.4 Boot flow after that

```
boot → init loads /data/property → persist.sys.usb.config=adb → sys.usb.config=adb → start adbd
     → adbd_main: persist.adb.tcp.port=5555 → setup_port(5555) → bind 0.0.0.0:5555
unlock (FBE) → BOOT_COMPLETED → BootReceiver → startForegroundService(RootBootService)
     → connect 127.0.0.1:5555 → A_AUTH token → SHA1withRSA sign (key in filesDir) → CNXN
     → OPEN "shell:/data/local/tmp/juniper_root 20 10" → exploit runs as uid 2000 shell (Seccomp 0)
     → ~50 s (fresh-boot log: start uptime 76.6 s → root ok 126.8 s) → daemon + standby live
     → service schedules liveness ping; on failure re-runs the exploit (rate-limited)
```
(Optional directBootAware + `LOCKED_BOOT_COMPLETED` with the key in device-protected storage would
root before first unlock; adbd already runs pre-unlock. Keep BOOT_COMPLETED as the default.)

#### B.5 Security implications (explicit)

- adbd listens on **all interfaces** (`0.0.0.0:5555`) on every boot, including pre-unlock, on
  Wi-Fi/LAN. Anyone on the network can open TCP 5555 and attempt ADB auth.
- Auth = RSA-2048 signature over a random 20-byte token, whitelist in
  `/data/misc/adb/adb_keys`; `ro.adb.secure=1`, locked bootloader. An unknown host gets a denial
  and triggers the on-device "Allow USB debugging?" prompt via the framework (only visible/actionable
  when unlocked). There is no password/rate-limit beyond RSA; brute force is infeasible, but a
  user who taps "Always allow" on a rogue prompt authorizes it as on USB.
- Anyone with a key in `adb_keys` gets a **uid 2000 shell** (not root) — the same trust as USB adb;
  the app's private key lives in app-private `filesDir` (set `android:allowBackup="false"`).
- "Revoke USB debugging authorizations" (Developer options) or a factory reset clears `adb_keys` →
  the app's key is gone and the boot chain stops working until setup is repeated (service should
  detect and notify). `persist.adb.tcp.port` survives until factory reset; a firmware update that
  wipes /data would clear both.
- Mitigations: use a non-default port; keep the FGS notification visible; retry ping only when
  daemon is dead; do not log the token/key.

#### B.6 Verdict B

Every mechanism is verified on-device or in the exact AOSP 10 sources the phone runs: TCP listener
from `persist.adb.tcp.port` (`main.cpp:243-259`, `transport_local.cpp`), key file re-read
(`auth.cpp:54-99`), SELinux connectivity (`netdomain→port_type name_connect`), init start chain
(persist.sys.usb.config=adb → start adbd), and the exploit launch path (fresh-boot v4 log). No
exploit modification. Root shell is the full `u:r:shell` domain (Seccomp 0, all syscalls).

---

### 2.C Other boot-time triggers evaluated

- **BOOT_COMPLETED vs stopped state (Android 10):** BOOT_COMPLETED is delivered only if the app
  has been launched at least once and is not in the stopped state; `am force-stop` cancels alarms,
  jobs and the boot broadcast until the user opens the app again. On FBE, BOOT_COMPLETED comes only
  after the first unlock. `LOCKED_BOOT_COMPLETED` requires `directBootAware` and DE storage
  (possible, optional).
- **AlarmManager / JobScheduler / WorkManager:** usable as the retry ladder and liveness backstop
  from inside the app/BOOT_COMPLETED; they do not add a new boot trigger (all are cancelled by
  force-stop; on API 29 `setExactAndAllowWhileIdle`/`setAlarmClock`/`setAndAllowWhileIdle` need no
  permission). Android 10 allows `startForegroundService` from a broadcast receiver / alarm.
- **Device admin / accessibility:** only add user-consent surfaces and special lifecycle; not
  needed and not a stronger boot trigger.
- **Init hooks plantable from `/data` (with temp root):** audited `/init.rc`, `/init.usb.rc`,
  `/init.usb.configfs.rc`, vendor `init.msm.usb.configfs.rc`/`init.qcom.usb.rc`,
  `init.vsmlogger.rc`, vendor persist-trigger rc files:
  - **ADB TCP (`persist.adb.tcp.port` + adbd) is the only hook that leads to attacker-chosen code
    execution.** Everything else is a fixed `/system` or `/vendor` binary with fixed args:
    `persist.sys.tcpdump.enable`, `persist.sys.cnss_diag.enable`, `persist.sys.vsmlogger.*`,
    `persist.sys.ril_log.enable`, `persist.sys.qxdm_log.enable` → vsmtcpdump/catch_tcplog/vsmlog/
    vsmkmsg/mdlog/vendor.cnss_diag; `persist.vendor.data.shs_ko_load`/`perf_ko_load` →
    vendor_modprobe fixed modules; `persist.vendor.hvdcp_opti.start` → charger_monitor.
  - `persist.debug.trace=1` → init `mkdir /data/core 0777; write /proc/sys/kernel/core_pattern
    "/data/core/%E.%p.%e"` — core dumps only, no execution.
  - `vendor.debug.camera.connected=*` → `exec shell am startservice -p com.vsmart.vdms.client …` —
    fixed component only.
  - No init `service`/`exec` from `/data`; `/data/adb 0700 root root` exists but unused by this ROM.
- **What persists on `/data` across reboot:** `/data/local/tmp/*` (verified: 01:33/16:04 files survived
  the 16:55 reboot), `/data/misc/adb/adb_keys` + `adb_temp_keys.xml`, `/data/property/persistent_properties`
  (all `persist.*`), `/data/app/<pkg>` (APK + native libs), app CE/DE data. All good anchors.
- **Termux:Boot** is just another BOOT_COMPLETED app; subsumed by B, adds a dependency.

---

### 2.D Daemon-death plug (outside re-triggering)

Facts measured: the shell child is `oom_score_adj -1000` and Seccomp 0
(`cat /proc/self/oom_score_adj` → `-1000`), so the v3 daemon likely inherited -1000 too; LMK was
therefore a weak explanation for the 12 h death — but the ring log wrapped (dmesg starts ~1080 s on
this boot) so the cause stays unproven; r2_12's v4 already adds: explicit `oom_score_adj -1000→-900`
+ standby shadow daemon (diag: `daemon start … oom=-1000->-1000 (rc=0)`, `standby start pid=21615
active=21614`), signal logging, protocol 3 `ping` (returns `PONG uid=0 euid=0 version=3`),
`stop/status/ping/version`, in-process reclaim retry.

Outside re-triggering (this report's addition to the final design):
1. Every liveness tick, via local adbd: `shell:/data/local/tmp/juniper_root ping; echo JUNIPER_RC=$?`
   (works from uid 2000; daemon accepts peer uid 2000). `JUNIPER_RC=0` ⇒ alive.
2. On failure (connection refused / rc ≠ 0): re-run `shell:/data/local/tmp/juniper_root 20 10`.
   Re-running on an already-permissive boot is proven safe (r2_40 run2 at 15:35 on the old boot;
   v4 handles `selinux_direct`/PTE idempotently).
3. **Backoff is mandatory**: the 17:11 fresh-boot dmesg shows the 768 MB pressure + socket/task
   spray made LMK kill cached apps (`gearhead:shared`, setupwizard, keychain, acore) "on behalf of
   juniper_root_v4". So ping only every 30–60 min (AlarmManager `setAndAllowWhileIdle`, survives
   doze; re-arm from receiver), re-exploit at most 1×/30 min and ≤3/hour; stop trying after N
   failures until next boot/alarm.
4. Boot always re-runs the exploit (daemon is ram-only; new boot_id = dead daemon). After
   `su -c …` succeeds once, service shows "root active" and switches to liveness mode.

---

## 3. Ranking

| Option | Feasibility | Effort | Security | Durability / root power | Notes |
|---|---|---|---|---|---|
| **B. adbd-TCP + BootReceiver/FGS + local ADB client** | **High** — every piece verified (AOSP 10 src, policy, fresh-boot log) | Medium: APK + port of `LocalAdbClient`/`AdbKeyManager` (RSA legacy auth) — no exploit change | Medium: adbd on 0.0.0.0:5555 every boot, RSA auth, key in `adb_keys` | **High**: re-root every boot + alarm/ping watchdog; full `u:r:shell` Seccomp 0 shell | RMG architecture on Android 10. Recommended. |
| **A. bundled `libjuniper_root.so` exec from app (`untrusted_app`)** | Medium: policy allows everything; needs P1 launcher-uid patch; race/RLIMIT from app unproven | Medium-High: APK + exploit patch + enforcing-state testing | **High**: no network exposure, no adb keys/props | Medium: re-root at BOOT_COMPLETED, no root setup; but daemon+shells inherit app seccomp (no reboot/mount/setuid/setgroups/insmod…), cannot write /data/local/tmp pre-permissive | Zero-network fallback / hybrid. |
| A+B hybrid (B primary, A fallback inside same APK) | Medium-High | High | Medium | Highest | Do after B works. |
| C. Init / persist-prop hooks | Low standalone — only adbd TCP persists; no other /data exec hook | — | — | — | Subsumed by B. |
| Termux:Boot + script + adb client | High but clumsy | Low-Med | Medium | Same as B with extra app | Subsumed by B. |

---

## 4. Recommended architecture and exact next steps

### 4.1 Components

APK `com.juniper.rootboot` (Kotlin, minSdk 29, targetSdk 29, no AndroidX needed beyond
`core-ktx`; `android:allowBackup="false"`; `extractNativeLibs` irrelevant for B):

- `BootReceiver` (exported, priority 1000): `BOOT_COMPLETED` (+ optional `LOCKED_BOOT_COMPLETED`
  if `directBootAware` and key stored with `createDeviceProtectedStorageContext()`) → 
  `startForegroundService(RootBootService)`; schedules AlarmManager retry ladder (2 / 5 / 9 min,
  `setExactAndAllowWhileIdle`, fallback `setAlarmClock`) and the periodic liveness alarm
  (`setAndAllowWhileIdle`, 30–60 min). Handles internal `ACTION_RETRY`/`ACTION_PING` broadcasts.
- `RootBootService` (FGS): single-instance `AtomicBoolean`; `startForeground(1, notif)`; partial
  wake lock (≤10 min); worker thread with per-attempt timeouts (connect 5 s, auth 10 s, exploit
  read up to 150 s — fresh boot took ~50 s); status notification; `finally` releases lock.
  Pipeline: `AdbTcpClient.connect("127.0.0.1", 5555)` → auth → `shell:/data/local/tmp/juniper_root 20 10`
  → success if output contains `ROOT_DAEMON_DETACHED` (and `SELINUX_PERMISSIVE_CONFIRMED`);
  else retry (≤6 attempts, 15–30 s spacing; then rely on alarm ladder).
- `AdbKeyManager`: generate RSA-2048 (`KeyPairGenerator.getInstance("RSA")`), build the 524-byte
  Android `RSAPublicKey` blob (modulus in 64 little-endian 32-bit words, n0inv, rr = R² mod n,
  little-endian) → base64 + `" juniper@juniper"` comment; store PKCS#8 in `filesDir`; write the line
  to `getExternalFilesDir(null)/adb_public_key.txt`; `signToken` = `Signature("SHA1withRSA")`
  (port RMG `AdbKeyManager.kt` + `LocalAdbClient.kt:455-459` verbatim).
- `AdbTcpClient`: minimal ADB framing: send `A_CNXN(version 0x01000000, maxdata 4096*1024,
  "host::features=shell_v2")`; read packet: on `A_AUTH`/arg0=1 (TOKEN) → sign 20-byte token →
  `A_AUTH`/arg0=2 (SIGNATURE); if still challenged (arg0=3) → not needed (key preinstalled);
  expect `A_CNXN`; then `A_OPEN` local-id `"shell:/data/local/tmp/juniper_root 20 10\0"`; drain
  `A_WRTE`/`A_OKAY` until `A_CLSE`; parse ASCII output. For ping: `"shell:/data/local/tmp/juniper_root ping; echo JUNIPER_RC=$?\0"`
  and require `JUNIPER_RC=0`. For `su -c`: `"shell:/data/local/tmp/juniper_root su -c '<cmd>'\0"`.
  (Simpler than RMG: no TLS/mDNS/SPAKE2 — plain socket to fixed port.)
- `MainActivity`: status, "setup needed" instructions (the two one-time commands + reboot), shows
  pubkey line, a "Test connection now" button, optional "re-check daemon".

### 4.2 Manifest permissions

`RECEIVE_BOOT_COMPLETED`, `INTERNET`, `FOREGROUND_SERVICE`, `WAKE_LOCK`,
(optional `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` — not required on this ROM).

### 4.3 One-time setup script (run once, while a temp-root session is active)

```sh
PKG=com.juniper.rootboot
# 0. adb install -r rootboot.apk ; open app once (key generated)
# 1. append app key (ensure trailing newline in adb_public_key.txt)
/data/local/tmp/juniper_root su -c "cat /sdcard/Android/data/$PKG/files/adb_public_key.txt >> /data/misc/adb/adb_keys"
# 2. persist the TCP port (property_service persists it; SELinux default_prop check passes while permissive)
/data/local/tmp/juniper_root su -c "setprop persist.adb.tcp.port 5555"
# 3. verify
/data/local/tmp/juniper_root su -c "tail -c 120 /data/misc/adb/adb_keys; getprop persist.adb.tcp.port"
# 4. reboot (user, or adb reboot)
```
Copy `/data/local/tmp/juniper_root` (v4) stays in place (persists; chmod 0755 already). Strip debug
info optionally (1.45 MB → smaller).

### 4.4 Verification plan (in order, evidence-producing)

1. **No-reboot client test:** with temp root active, enable the listener now:
   `adb tcpip 5555` (host) or `su -c 'setprop service.adb.tcp.port 5555; stop adbd; start adbd'`;
   then check `adb -s 127.0.0.1:5555`? (host can't reach phone's loopback; use the app's
   "Test connection" button, or from phone shell `/data/local/tmp/juniper_root su -c ...` is not an
   ADB client): expected: app connects, auth via its key, `ping` → `PONG`, rc 0. This validates the
   ADB client + `adb_keys` line before rebooting.
2. **Reboot test:** `adb reboot`; after unlock: `getprop persist.adb.tcp.port` → 5555; from host
   over Wi-Fi `adb connect <phone-wifi-ip>:5555` (host key is line 1 of adb_keys) → `adb -s <ip>:5555 shell id`
   → shell; app notification/`logcat` shows re-root; from host (Wi-Fi adb) run
   `/data/local/tmp/juniper_root su -c id` → uid=0. Evidence: new boot_id, `PONG`, `ROOT_OK`.
3. **Re-trigger test:** `su --shutdown` (or kill daemon 21614/21615); wait for the next liveness
   alarm (or trigger the app's manual check) → ping fails → exploit runs → ping succeeds again.
4. **Enforcing-state check:** boot fresh (enforcing) before the app runs and verify the boot
   service alone (no USB, no adb shell) brings root up; watch `logcat -s RootBoot` + service
   notification + host Wi-Fi `su -c id`.

### 4.5 If Design A fallback is later wanted (hybrid)

- Build v4 with P1: pass launcher uid (`--client-uid %d`) and accept it in `serve_connection`
  (v4:1612) and the ping self-check (line 2656 uses the same socket path).
- Put the patch into `libjuniper_root.so` under `jniLibs/arm64-v8a/`, `extractNativeLibs="true"`,
  exec via `Runtime.exec(new String[]{path, "20", "10"})` from the FGS; expect the daemon/seccomp
  limitations of section A.4; verify on an enforcing boot with a test APK.
- Trigger A only when B's ADB path fails; otherwise leave off.

### 4.6 Known gaps / open risks

- adbd exposure on 5555 is the main security cost; no per-app restriction exists (any key in
  `adb_keys`). Acceptable only because `adb_keys` is already the host-trust root here.
- Revoke-authorizations / factory reset breaks the chain (needs re-setup; app should surface it).
- Exploit duration ~50 s on fresh boot (PTE search loop) → service timeouts and notification.
- Design A race from `untrusted_app` is untested (needs APK + enforcing boot).
- Toolchain: no Android SDK on host per round-1 digest — Gradle 8.7/AGP 8.5.2 cached, or manual
  javac/d8/aapt2/apksigner path; the APK is small (no AndroidX needed if `Activity`/`Service`/
  `BroadcastReceiver`/`Notification.Builder` used directly).

---

## 5. Evidence appendix (raw excerpts)

### 5.1 SELinux (live policy, setools 4.7.1; `cd agents_out/_r2_60_scratch && sesearch … policy.bin`)

```
untrusted_app gpu_device:chr_file: { append getattr ioctl lock map open read write }
untrusted_app:process: { fork … sigchld sigkill signal signull sigstop … setrlimit }  + execmem
untrusted_app untrusted_app:unix_stream_socket: { accept append bind connect connectto create … listen … }
domain selinuxfs:dir search; domain selinuxfs:file getattr;  (untrusted_app: nothing more)
shell selinuxfs:file { append getattr ioctl lock map open read write }        (allow exists, but denied at runtime by security:setenforce — see 5.2)
appdomain apk_data_file:file { execute execute_no_trans getattr ioctl lock map open read }
untrusted_app_all app_data_file:file { execute getattr ioctl lock map open read }   (no execute_no_trans)
appdomain shell_data_file:file { getattr write }; untrusted_app_all shell_data_file:file { getattr ioctl lock map open read }
untrusted_app in netdomain: allow netdomain port_type:tcp_socket name_connect; allow untrusted_app port_type:tcp_socket name_bind
port_type attribute members: 1 (type "port"); portcon rules: 0
adbd: allow adbd port_type:tcp_socket name_bind; adbd in coredomain; default_prop in core_property_type
allow coredomain core_property_type:file { getattr map open read }
allow init property_type:property_service set   (only setter of default_prop)
(neverallow base_typeattr_167 kernel (security (setenforce))); (typeattributeset base_typeattr_167 (all))
```

### 5.2 Kernel audit (via `su -c dmesg`, 17:1x; fresh-boot run's uid-0 child)

```
avc: denied { setenforce } for comm="CORAL10104" scontext=u:r:shell:s0 tcontext=u:object_r:kernel:s0
     tclass=security permissive=0
lowmemorykiller: Killing 'gearhead:shared' (5961) … on behalf of 'juniper_root_v4' (6499)
lowmemorykiller: Killing 'oid.setupwizard' (6018) … / 'ndroid.keychain' (6073) … / 'd.process.acore' (2984)
```

### 5.3 Daemon diag after fresh boot (`/data/local/tmp/juniper_root_diag.log`)

```
[76.598 pid=6499] exploit start pid=6499 round=1/2 attempts=20 delay_us=10
[77.032 pid=6499] race won attempt=1 delay_us=10
[126.834 pid=21614] daemon start pid=21614 ppid=1 uid=0 euid=0 listener=3 oom=-1000->-1000 (rc=0) selinux_enforce=0
[126.836 pid=21615] standby start pid=21615 active=21614
[126.846 pid=6499] root ok round=1
```

### 5.4 AOSP 10 reference lines (fetched sources in `agents_out/_r2_60_scratch/`)

- `adbd_main.cpp` (adb/daemon/main.cpp): 61–63 `is_device_unlocked()` (verifiedbootstate == orange);
  208–215 `auth_required`; 243–259 `service.adb.tcp.port` → `persist.adb.tcp.port` → `setup_port(port)`.
- `transport_local.cpp`: 288–290 `tcp_listen_inaddr_any` = `network_inaddr_any_server`; 300–319
  `local_init` → `server_socket_thread(tcp_listen_inaddr_any, port)` on device.
- `auth.cpp`: 52 `bool auth_required = true;`; 54–99 `adbd_auth_verify` reads `/adb_keys`,
  `/data/misc/adb/adb_keys` per auth; b64 524-byte pubkey; `RSA_verify(NID_sha1, token, sig)`.
- `property_service.cpp`: 129–144 `CheckMacPerms` (`selinux_check_access(..., "property_service", "set")`);
  183–186 persist write for `persist.*`; 415–470 ctl handling; 750–769 `load_persist_props`.
- `seccomp_policy.cpp`: 128 `Disallow` = `SECCOMP_RET_TRAP`; 186–200 `ValidateSetUidGid`
  (`setresuid/setresgid` only inside app uid range); 220–238 `_install_setuidgid_filter`.
- `platform property_contexts`: `* → default_prop` (line 97), `service.adb.tcp.port → shell_prop`
  (line 48), `service.adb.root → shell_prop` (line 47); `persist.adb.tcp.port` absent.

### 5.5 Scratch artifacts (kept for audit)

`agents_out/_r2_60_scratch/`: `policy.bin`, `plat_sepolicy.cil`, `adbd.bin` (phone adbd),
`juniper_root_v4.bin` (phone copy), `adbd_main.cpp`, `transport_local.cpp`, `auth.cpp`,
`adb_utils.cpp`, `seccomp_policy.cpp`, `property_service.cpp`, `main.cpp.b64`, `ls*.json`.
