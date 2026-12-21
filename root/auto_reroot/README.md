# `root/auto_reroot/` — Juniper AutoRoot: userspace "semi-permanent root" prototype

Target: Vsmart Joy 4 `juniper` (Qualcomm SM6125, arm64-v8a), stock Android 10 / API 29,
FBE (`ro.crypto.type=file`), verified boot `green`/`locked`.
Status: prototype built on the host; **not installed or tested on the phone yet** (the phone is
stuck in a failed-boot state, adb is unreachable — nothing here touched adb/usb).

Related design work: `agents_out/r2_60_semiperm_root_auto.md` (Option A analysis),
`r2_61_kernelsu_like_controller.md`, `r2_62_web_semiperm_root.md`.
Not duplicated: the immutable-boot wrapper (`root/avb_unlock/`) and R3-60's persistent init wrapper.

## 0. TL;DR

- `com.juniper.autoreroot` (minSdk/targetSdk 29, plain Java, no AndroidX/gradle) is a boot-triggered
  re-root agent: on every boot its `LOCKED_BOOT_COMPLETED` / `BOOT_COMPLETED` receiver starts a
  foreground service that verifies the boot (`boot_id` + daemon sentinel), runs the bundled exploit
  `libjuniper_root_v4.so` from `nativeLibraryDir` as a child process, confirms success with a fresh
  `ping`, retries through an AlarmManager ladder (2 / 5 / 9 min) on failure, runs a 30-minute
  JobScheduler liveness ping, logs to logcat + device-protected files, and shows the last result in
  a one-screen UI.
- **The stock `juniper_root_v4` binary cannot be driven from an app uid.** Two uid gates reject it
  (`cred layout sanity failed` at `vsmart_kgsl_root_v4.c:974`, socket peer check at `:1612`; the
  in-exploit self-check `su --ping` at `:2656` rides on the second gate). A 4-hunk patch
  (`patches/apply_v4_app_patch.py` → `patches/vsmart_kgsl_root_v4_app.patch`, adding
  `launcher_uid`) makes both gates accept the launcher uid; nothing else changes. The patched
  static aarch64 build is shipped as `app/jniLibs/arm64-v8a/libjuniper_root_v4.so`.
- Why it should work under `untrusted_app` on stock API 29: the live policy (`policy.bin`) allows
  `/dev/kgsl-3d0` (`gpu_device`), `execmem`/`fork`/`setrlimit`, self unix sockets (abstract
  `@juniper_rootd`), AF_INET sockets (with `INTERNET`), reading `proc_random` (`boot_id`) and
  `shell_data_file` (the sentinel), and — decisively — `execute execute_no_trans` on
  `apk_data_file`, i.e. on the extracted lib in `nativeLibraryDir` (not on `app_data_file`, where
  `execute_no_trans` is missing for targetSdk 29). See §5 for the full table.
- Toolchain was assembled in WSL Debian (dl.google.com reachable): Google build-tools 29.0.3
  (`aapt2`, `d8`, `zipalign`, `apksigner`) + `platforms/android-29/android.jar` in
  `/root/.cache/auto_reroot_tools`, JDK 11 at `/opt/temurin11`. APK built and signed — §6.

## 1. Reboot-persistence model

Root from v4 lives entirely in RAM: patched `cred` objects, the `selinux_enforcing` flag flipped to
0 through the KGSL PTE window, the uid-0 daemon + standby pair (abstract socket `juniper_rootd`).
A reboot reverts all of it to stock. What *does* survive a reboot is the installed APK in
`/data/app` and Android's boot broadcasts. So the app simply re-runs the same exploit early on
every boot, before the user gets to the launcher.

| Survives reboot | Does not survive reboot |
|---|---|
| the APK (`com.juniper.autoreroot`, signed) | uid-0 daemon + standby, `@juniper_rootd` socket |
| DE-storage state: `state.txt`, `attempts.log`, `last_run.log` | SELinux permissive state, patched creds |
| `/data/local/tmp/juniper_root.creds` (stale; compared by `boot_id`) | any `su` shell |
| `JobScheduler` persisted job registration | — |

Limits that are inherent to the app-launch route (same as the shell-launched v4, see r2_60 A.4):

- **Seccomp**: the exploit, the daemon and every `su` child inherit the zygote-installed app
  seccomp-bpf filter (`SECCOMP_RET_TRAP` → SIGSYS). Trapped: `setuid/setgid/setgroups/setreuid/
  setregid` (only `setresuid/setresgid` inside the app's own uid range are allowed), `mount/umount2`,
  `reboot`, `init_module`, `delete_module`, `chroot`, `sethostname/setdomainname`,
  `clock_settime/settimeofday`, `swapon/swapoff`, `adjtimex`, `acct`, `syslog`. So: no remount
  `/system`, no reboot, no kernel modules. File ops, sockets, ioctl, `su -c id` work. (The cred
  patch is a raw memory write, so the filter does not block the exploit itself.)
- **No direct `setenforce`** (neverallow for every domain); SELinux is switched off only by the
  physical PTE write, exactly the path proven in the r2_60 fresh-boot run.
- The app must be launched once after install (otherwise it sits in the Android "stopped state"
  and receives no broadcasts); `adb install` + `am start` does that.
- Debug-signed APK (`CN=Android Debug`), not for distribution.

## 2. File tree

```
root/auto_reroot/
├── README.md                          this file
├── build.ps1                          host: patch → zig cc → WSL APK build
├── patches/
│   ├── apply_v4_app_patch.py          stock v4 → app-capable source (+ unified diff)
│   └── vsmart_kgsl_root_v4_app.patch  4 hunks (launcher_uid)
├── exploit/
│   └── vsmart_kgsl_root_v4_app.c      patched source (102 347 B, sha256 b26a09fc…)
├── app/
│   ├── AndroidManifest.xml
│   ├── res/values/strings.xml
│   ├── src/com/juniper/autoreroot/
│   │   ├── BootReceiver.java          manifest receiver + internal retry/ping targets
│   │   ├── RootBootService.java       foreground service: verification + retry pipeline
│   │   ├── ExploitRunner.java         ProcessBuilder wrapper for the v4 binary
│   │   ├── LivenessJobService.java    30-min persisted JobScheduler job → ping
│   │   ├── MainActivity.java          one-screen status UI (programmatic views)
│   │   └── State.java                 DE-storage state files, sentinel/boot_id readers
│   └── jniLibs/arm64-v8a/libjuniper_root_v4.so   patched static aarch64 ELF (1 418 784 B)
├── tools/
│   ├── fetch_toolchain.sh             WSL: download build-tools 29.0.3 + platform-29
│   └── build_apk.sh                   WSL: aapt2 → javac → d8 → zip → zipalign → apksigner
└── dist/                              build output + evidence
    ├── auto_reroot.apk                signed APK (401 940 B)
    ├── auto_reroot.apk.sha256
    ├── aapt2_badging.txt
    ├── aapt2_manifest_xmltree.txt
    ├── apksigner_verify.txt
    ├── apk_listing.txt
    ├── build_apk.log
    └── fetch_toolchain.log
```

## 3. Runtime flow

### 3.1 Triggers

- `BootReceiver` (manifest, `exported=true`, `directBootAware=true`, priority 1000) listens for
  `android.intent.action.LOCKED_BOOT_COMPLETED` (after boot, before the first unlock — delivered
  because the app, receiver and service are `directBootAware`) and `BOOT_COMPLETED` (after the
  first unlock). Both call `RootBootService.start(ACTION_BOOT, source=intent action)`.
- Internal, explicit (non-exported) actions used by the app itself:
  `ACTION_RETRY` (AlarmManager), `ACTION_PING` (JobScheduler liveness / UI button),
  `ACTION_RUN_NOW` (UI button, mapped to the boot path).
- `BOOT_COMPLETED` is only delivered if the app was launched at least once and is not in the
  stopped state (Android 8+ rule) — open `MainActivity` once after install.
- Android 10 foreground-service start: AOSP 10 `ActiveServices.startServiceLocked` skips the
  background start-mode gate for `startForegroundService()` (`fgRequired=true`); only
  `OP_START_FOREGROUND` (default: allowed) is checked, and `startForeground()` is the first call in
  `onStartCommand` (within the 5 s contract). A normal, non-restricted app receiving the boot
  broadcast is therefore allowed to start the FGS.

### 3.2 `RootBootService.work()` pipeline

1. **Boot identity.** Read `/proc/sys/kernel/random/boot_id`; compare with `boot_id` in
   `state.txt`; on change reset `retry_index=0`, `attempts_boot=0`.
2. **`ACTION_PING`** (`ping` child, 15 s timeout): `PONG uid=0` → record `last_check=PING_OK`
   (+ sentinel boot match in `last_summary`) and stop. Failure → log `PING_FAIL` and **escalate**
   into the boot path (a dead daemon on an already-rooted boot is re-exploited; rate-limited by the
   30 min liveness period).
3. **Fast path.** Pre-ping: daemon alive → `ALREADY_ALIVE` (no exploit run), record `OK`, cancel
   pending retry.
4. **Binary check.** `nativeLibraryDir/libjuniper_root_v4.so` exists and `canExecute()` → else
   `NO_BINARY`.
5. **Exploit.** `libjuniper_root_v4.so 20 10` (attempts=20, delay_us=10), hard timeout 150 s
   (fresh-boot shell run measured ~50 s end-to-end: race won 77.0 s → `ROOT_OK` 126.8 s; the slow
   tail is the SELinux PTE base scan with 0.5 s sleeps). On timeout: `destroy()`, 5 s grace,
   `destroyForcibly()`.
6. **Success** = rc 0 **and** output contains `ROOT_DAEMON_DETACHED` or
   `ROOT_DAEMON_ALREADY_RUNNING` **and** a fresh `ping` returns `PONG uid=0`. Then:
   `last_result=OK`, `last_run.log` written, retry cancelled, notification, attempt log line.
7. **Failure** classification: `TIMEOUT` / `RACE_NOT_WON` (exit 3) /
   `CRED_SANITY_UNPATCHED_BINARY` ("cred layout sanity failed") / `FAIL`. Then the AlarmManager
   retry ladder **2 min → 5 min → 9 min** (max 3 retries per boot, `setExactAndAllowWhileIdle`,
   fallback `setAndAllowWhileIdle` on SecurityException). After the ladder is exhausted
   `retry_index` stays at `MAX_RETRIES`; only the 30-min liveness job re-runs the exploit for that
   boot.
8. **Every** path ends with `scheduleLiveness()` (persisted periodic JobScheduler job, 30 min →
   `LivenessJobService` → `ACTION_PING`), wake-lock release, `stopForeground(true)`, `stopSelf()`.
9. Single-instance guard (`AtomicBoolean RUNNING`): overlapping triggers (LOCKED_BOOT_COMPLETED
   vs BOOT_COMPLETED, alarm while running) are dropped with a log line; the service is
   `START_NOT_STICKY`.
10. The work runs on a worker thread under a `PARTIAL_WAKE_LOCK` (10 min timeout). The ongoing
    notification (channel `autoreroot`, IMPORTANCE_LOW, tapping opens `MainActivity`) shows the
    current step / result.

### 3.3 Child-process handling (`ExploitRunner`)

- `ProcessBuilder(argv)`, `redirectErrorStream(true)`, stdin closed; a daemon reader thread drains
  the merged stdout+stderr (capped at 512 KiB).
- Waits for **process exit**, not pipe EOF (150 s), then `destroy()`/`destroyForcibly()`. The v4
  daemon detaches (`dup2(/dev/null)` on 0/1/2, closes fds 3..255 except its listener), so the pipe
  normally EOFs when the exploit process exits; the wait is on the process to be robust.
- After success `ping` is a *new* child of the app (uid `u0_aNNN`): it connects to abstract
  `@juniper_rootd`, the daemon checks `SO_PEERCRED` — accepted only thanks to the `launcher_uid`
  patch (§4).
- Markers looked up in the output (`lastMarker`, last match wins): `ROOT_OK`,
  `ROOT_DAEMON_DETACHED`, `ROOT_DAEMON_ALREADY_RUNNING`, `SELFCHECK_PING_OK`,
  `SELINUX_PERMISSIVE_CONFIRMED`, `CRED_PATCH_CONFIRMED`, `DAEMON_STAGE=`, `ROOT_STAGE`,
  `RACE_WON`, `RACE_NOT_WON`, `cred layout sanity failed`, `unsupported kernel`, `ROOT_SOCKET_BUSY`,
  `PTE alias window acquisition failed`, `cred patch via PTE window failed`,
  `SELinux physical page-table write failed`, `daemon self-check (su --ping) failed`,
  `root executor did not reach uid 0`, `Reclaim incomplete`.

### 3.4 State, logging, UI

- All files live in **device-protected storage** (`createDeviceProtectedStorageContext()
  .getFilesDir()` → `/data/user_de/0/com.juniper.autoreroot/files/`), so the pre-unlock
  `LOCKED_BOOT_COMPLETED` path can write them:
  - `state.txt` — key=value: `boot_id`, `retry_index`, `attempts_boot`, `attempts_total`,
    `last_result`, `last_time`, `last_exit`, `last_duration_ms`, `last_marker`, `last_summary`,
    `last_binary`, `last_boot_id`, `last_check`, `last_check_result` (atomic write via `.tmp` +
    rename).
  - `attempts.log` — one line per event (`<utc> action=… source=… result=… …`), trimmed to 64 KiB.
  - `last_run.log` — tail (128 KiB) of the last exploit output.
- logcat tag **`JuniperAutoRoot`** (every trigger, start, exit code, duration, retry, result).
- Sentinel `/data/local/tmp/juniper_root.creds` (written 0644 by the uid-0 daemon):
  `phase=daemon uid=0 euid=0 gid=0 egid=0 pid=N boot_id=<uuid>`. `State.sentinelMatchesBoot()`
  requires `phase=daemon` **and** `boot_id=<current boot_id>`; a stale sentinel from the previous
  boot therefore never counts as "rooted". `/data/local/tmp/juniper_root_diag.log` is the
  exploit's own diagnostic log.
- `MainActivity` (programmatic views, no XML layout): boot_id, state boot, last result/time/exit/
  duration/marker/summary, attempts (boot/total/retry), last check, binary path + `[present]`/
  `[MISSING]`, sentinel text + `MATCH`/`no-match` + mtime, buttons **Run now** / **Ping** /
  **Refresh**, and the tails of `attempts.log` (6 000 chars) and `last_run.log` (12 000 chars).
  Refreshes every 1 s while resumed; `onCreate` also (re)schedules the liveness job.

## 4. The exploit patch (`launcher_uid`)

Stock v4 treats a caller uid as trusted only if it is 0 or 2000 (adb shell). Two gates enforce it:

| Site (stock source) | Check | Effect on an app-launched run |
|---|---|---|
| `patch_cred_via_pte_window()` line 974 | `(uid != 2000 && uid != 0)` → `cred layout sanity failed` | exploit aborts before patching the cred |
| `serve_connection()` line 1612 | `(peer.uid != 0 && peer.uid != 2000)` → writes `'D'` | every client request from the app uid is denied |
| self-check, line 2653–2667 (fork → `run_client("su","--ping")`, same uid) | rides on line 1612 | `daemon self-check (su --ping) failed` → abort |

Patch P1 (4 hunks, `patches/vsmart_kgsl_root_v4_app.patch`):

1. add file-scope `static uint32_t launcher_uid = 2000;`
2. in `main()`, right after `setvbuf`: `launcher_uid = (uint32_t)getuid();` (before any fork, so the
   daemon and its standby inherit it);
3. cred sanity: `uid != 0 && uid != 2000 && uid != launcher_uid`;
4. socket peer: `peer.uid != 0 && peer.uid != 2000 && peer.uid != launcher_uid`.

Nothing else changes. When launched from adb shell `launcher_uid == 2000`, i.e. the behaviour is
byte-for-byte the stock behaviour; from the app it accepts exactly the app's own uid (plus 0 and
2000, so an adb shell can still use the app-started daemon, e.g. `/data/local/tmp/juniper_root_v4
ping`).

Files: `patches/apply_v4_app_patch.py` (string-exact replacement, each hunk must match exactly
once) → `exploit/vsmart_kgsl_root_v4_app.c` (sha256 `b26a09fc99c9aebd9f34ccbc562af9b555852a3e4d6b20767e4678cf5058cd26`)
→ `zig cc -target aarch64-linux-musl -static -O2 -g -Wall -Wextra -lpthread` →
`app/jniLibs/arm64-v8a/libjuniper_root_v4.so` (1 418 784 B, sha256
`4187acd23e7e3c223d8ee09a6d70160d9ba942ee50e9c97fe1c82fac2d89b3ab`; static, no INTERP).
Host-side smoke test under WSL `qemu-aarch64`: `version` → `juniper_root v4 protocol=3`;
`ping` with no daemon → `vsmart root daemon unavailable: Connection refused`.

## 5. SELinux / AVC analysis — why it works under `untrusted_app` on stock API 29

Source: the live policy pulled from the phone (`agents_out/_r2_60_scratch/policy.bin`), queried
with `sesearch -A … policy.bin` (enforcing rules) and the platform CIL
(`plat_sepolicy.cil`); AOSP `android-10.0.0_r1` sources for the OS side.

### 5.1 Domain

`targetSdkVersion=29` puts the app in the API-29 app domain. In this device's policy
`untrusted_app_all = { runas_app untrusted_app untrusted_app_27 untrusted_app_25 }` — there is no
`untrusted_app_29` type (grep of `plat_sepolicy.cil`: no match), so the domain is plain
**`untrusted_app`**. All rules below are for `untrusted_app` unless stated otherwise.

### 5.2 What the exploit needs *before* SELinux is switched off (race phase)

| Access | Rule in live policy | Verdict |
|---|---|---|
| open/ioctl/mmap/read/write `/dev/kgsl-3d0` (`crw-rw-rw- system system u:object_r:gpu_device:s0`) | `allow untrusted_app gpu_device:chr_file { append getattr ioctl lock map open read write }` | allowed |
| fork spray, signals, `setrlimit`, `setsched` | `allow untrusted_app untrusted_app:process { execmem fork getattr getcap getpgid getsched getsession ptrace setcap setpgid setrlimit setsched sigchld sigkill signal signull sigstop }` | allowed |
| `execmem` (PROT_EXEC on lifted pages for the mmap spray) | same rule (`execmem`) | allowed |
| AF_INET UDP socket holder (16384 sockets, `setsid` + `setrlimit(NOFILE, 16384)`) | `allow untrusted_app untrusted_app:udp_socket { append bind connect create getattr getopt ioctl lock map read setattr setopt shutdown write }`; needs `AID_INET` → the app holds `android.permission.INTERNET` | allowed |
| abstract unix socket `@juniper_rootd` (bind/listen/accept + self connect) | `allow untrusted_app untrusted_app:unix_stream_socket { accept append bind connect connectto create getattr getopt ioctl listen lock map read setattr setopt shutdown write }` | allowed |
| app's own state/log files | `allow untrusted_app app_data_file:file { append create getattr ioctl lock map open read rename setattr unlink write }` | allowed |
| read `/proc/sys/kernel/random/boot_id` | `genfscon proc /sys/kernel/random → proc_random`; `allow domain proc_random:file { getattr ioctl lock map open read }` | allowed |
| read `/data/local/tmp/juniper_root.creds` | dir 0771 `shell_data_file`; `allow untrusted_app_all shell_data_file:dir { getattr ioctl lock open read search }` + `… shell_data_file:file { getattr ioctl lock map open read }` | allowed (read-only) |
| write `/data/local/tmp/...` before permissive (`jdiag()`, early sentinel) | only `allow appdomain shell_data_file:file { getattr write }` — no `create`; DAC dir 0771 denies write too | denied → non-fatal (succeeds after permissive with uid 0 + CAP_DAC_OVERRIDE) |
| read `/proc/version` (kernel guard) | no allow (`sesearch` empty) | open fails → `check_kernel()` treats unreadable as OK (proceeds, line 487–501) |
| read `/proc/iomem` (phys kernel base hint) | no allow | `phys_kernel_code = 0` → default base list, same as the successful fresh-boot shell run |
| open `/sys/fs/selinux/enforce` (direct `setenforce`) | `allow domain selinuxfs:file getattr` only; `neverallow untrusted_app_all selinuxfs (file (ioctl read write … open))` | denied for *every* domain → the exploit falls back to the physical PTE write (the path proven in r2_60) |

Expected, harmless AVC denials from an app-launched run (logged, `permissive=0`): `{ open }`
`selinuxfs:file`, `{ read }` `proc_version:file`, `{ read }` `proc_iomem:file`, `{ write }`
`shell_data_file:file`, `{ append }` etc. None is fatal.

### 5.3 Executing the payload from `nativeLibraryDir`

- `allow appdomain apk_data_file:file { execute execute_no_trans getattr ioctl lock map open read }`
  and `allow appdomain apk_data_file:dir { getattr ioctl lock open read search }` — the extracted
  native library (`/data/app/…/lib/arm64/libjuniper_root_v4.so`) is labelled `apk_data_file`.
- `app_data_file` (filesDir / DE dir): `allow untrusted_app_all app_data_file:file { execute
  getattr ioctl lock map open read }` — `execute` **without** `execute_no_trans`; a transition to
  another domain would be needed and none exists. So `filesDir` cannot be exec'd (targetSdk 29).
- `android:extractNativeLibs="true"` → PackageManager extracts the lib to `nativeLibraryDir`.
  AOSP 10 `NativeLibraryHelper.java:296` chmods the lib dir `0755`; `com_android_internal_content_
  NativeLibraryHelper.cpp:276-280` chmods every copied lib `0755` ("Set the mode to 755"). The app
  uid can therefore exec it (DAC + the SELinux rule above) with `ProcessBuilder`, no `Runtime.exec`
  shell, no `run-as`, no root.
- The file is a static aarch64 ELF (no interpreter, no `linker64` dependency).

### 5.4 After the PTE write: permissive

- `disable_selinux_via_pagetables()` rewrites the `selinux_enforcing` variable in the kernel
  image through the KGSL PTE alias window — a raw memory write, no SELinux permission needed; the
  same code path that succeeded from the (capability-less, uid-2000) adb shell in the r2_60
  fresh-boot run (default base list, `SELINUX_PERMISSIVE_CONFIRMED`).
- Once permissive, every later operation of the daemon (sentinel/diag writes to
  `/data/local/tmp`, `oom_score_adj` −1000 → −900, `/proc/self/...`) is unconstrained — AVC
  denials are only logged.
- The cred patch keeps `cred->security`, so the daemon's SELinux context stays
  **`u:r:untrusted_app:s0`** (shell-launched: `u:r:shell:s0`); `su -c id` will show that context
  with `uid=0(root) … caps=0x3fffffffff` while the kernel is permissive. Cosmetic.
- The app's later `ping`/`su` connections come from `untrusted_app` to a socket created by
  `untrusted_app` — allowed by the self `unix_stream_socket` rule above anyway (and all of it
  happens after permissive).

### 5.5 Seccomp (the real ceiling)

Zygote installs an app seccomp-bpf filter (`SECCOMP_RET_TRAP` → SIGSYS); it is inherited across
`fork`+`execve` into the exploit, the daemon and all `su` children. Checked against the AOSP 10
bionic app allowlist (`SYSCALLS.TXT` minus `SECCOMP_BLACKLIST_APP.TXT`/`COMMON.TXT`): the syscalls
v4 uses (`open/read/write/close/ioctl/mmap/mprotect/msync/munmap/fork/clone/wait4/execve/setsid/
setrlimit/prctl/socket/connect/bind/listen/accept/poll/dup2/…`) are in the allowlist. Trapped:
the setuid family (except `setresuid/setresgid` within the app's own uid range), `mount/umount2`,
`reboot`, `init_module/delete_module`, `chroot`, `sethostname/setdomainname`, `clock_settime/
settimeofday`, `swapon/swapoff`, `adjtimex`, `acct`, `syslog`. Consequence: a "no remount, no
reboot, no insmod" root shell — still full uid-0 file/network/ioctl power in a permissive kernel.

### 5.6 FBE / fscrypt keyring

`ro.crypto.type=file`. AOSP 10 init joins the session keyring (`keyctl_get_keyring_ID(
KEY_SPEC_SESSION_KEYRING, 1)`, `init.cpp:638`), vold adds the logon keys to the named `fscrypt`
keyring inside it, and all init descendants (zygote → apps, adbd → shell) inherit that session
keyring. The app-launched daemon is forked from an app process, so it should see the same
`fscrypt` keys and read CE data as uid 0 (v4 also keeps the session keyring across the cred patch
— `CRED_PATCH_CONFIRMED … session_keyring=…`). **Verify on device** (checklist §8).

## 6. Build

No gradle, no Android Studio, no SDK manager. The build was assembled in WSL Debian:

- Host: Windows 11 + PowerShell 7; Python 3.13 at `C:\Program Files\Python313`; zig 0.14.1 already
  in the repo (`root/tools/zig-x86_64-windows-0.14.1/zig.exe`).
- WSL Debian: `bash`, `zip`, `unzip`, `curl`, JDK 11 at `/opt/temurin11` (else `JAVA_HOME`/`javac`
  from PATH); network access to `dl.google.com` on the first run.
- `tools/fetch_toolchain.sh` downloads `build-tools_r29.0.3-linux.zip` (53.8 MB) and
  `platform-29_r05.zip` (78.3 MB) into `/root/.cache/auto_reroot_tools/` →
  `build-tools/29.0.3/{aapt2,d8,zipalign,apksigner}` and `platforms/android-29/android.jar`.
- Debug keystore: generated once with `keytool` at
  `/root/.cache/auto_reroot_tools/debug.keystore` (RSA 2048, alias `androiddebugkey`, store/key
  pass `android`, `CN=Android Debug,O=Android,C=US`).

### 6.1 One command (host)

```powershell
pwsh -File root/auto_reroot/build.ps1
```

1. `python -I -X utf8 patches/apply_v4_app_patch.py` → `exploit/vsmart_kgsl_root_v4_app.c` + patch;
2. `zig cc -target aarch64-linux-musl -static -O2 -g -Wall -Wextra -o app/jniLibs/arm64-v8a/libjuniper_root_v4.so exploit/vsmart_kgsl_root_v4_app.c -lpthread`;
3. `wsl.exe -d Debian -u root -- bash /mnt/<drive>/.../tools/build_apk.sh`.

Only step 3 runs in WSL; it can also be run alone:

```bash
MSYS_NO_PATHCONV=1 wsl.exe -d Debian -u root -- bash /mnt/c/Users/Ignat/Downloads/Experiment/vsmart/root/auto_reroot/tools/build_apk.sh
```

### 6.2 `tools/build_apk.sh` stages

`aapt2 compile res/` → `aapt2 link` (`-I android.jar --manifest --java gen --min-sdk-version 29
--target-sdk-version 29`) → `javac -encoding UTF-8 -source 8 -target 8 -bootclasspath android.jar`
→ `d8 --release --min-api 29 --lib android.jar` → `zip` of `classes.dex` +
`lib/arm64-v8a/libjuniper_root_v4.so` onto the base APK → `zipalign -f -p 4` → `apksigner sign`
(`--ks debug.keystore --ks-pass pass:android --key-pass pass:android --ks-key-alias androiddebugkey
--min-sdk-version 29 --v1-signing-enabled true --v2-signing-enabled true`) → evidence files in
`dist/` (`apksigner_verify.txt`, `aapt2_badging.txt`, `aapt2_manifest_xmltree.txt`,
`auto_reroot.apk.sha256`, `apk_listing.txt`).

### 6.3 Artefacts + evidence (`dist/`)

- **`dist/auto_reroot.apk`** — 401 940 bytes, sha256
  `4d10c9d180a3d27511b5432412c5e261b22cda2d4b5c3c667a44df42e1acd056`
  (`dist/auto_reroot.apk.sha256`). Re-running the build changes the sha (zip entry timestamps, and
  zig debug info across zig rebuilds) — the hash identifies the file as shipped in `dist/`.
- `aapt2 dump badging` (excerpt): `package: name='com.juniper.autoreroot' … compileSdkVersion='29'`,
  `sdkVersion:'29'`, `targetSdkVersion:'29'`; permissions `RECEIVE_BOOT_COMPLETED`, `INTERNET`,
  `FOREGROUND_SERVICE`, `WAKE_LOCK`; `application-label:'Juniper AutoRoot'`;
  `launchable-activity: name='com.juniper.autoreroot.MainActivity'`; `native-code: 'arm64-v8a'`.
- `aapt2 dump xmltree`: `extractNativeLibs=true`, `directBootAware=true` on application, receiver
  (actions `LOCKED_BOOT_COMPLETED`, `BOOT_COMPLETED`), services; `LivenessJobService` has
  `BIND_JOB_SERVICE`.
- `apksigner verify --verbose --print-certs` (default min-sdk = APK minSdk 29): **Verifies**;
  v1 false, v2 false, **v3 true**; signer `CN=Android Debug, O=Android, C=US`, cert SHA-256
  `f1d8c413dd4f0acac48531381547f21b386bd1eac331325a57553efa55ddb25f`.
  With `--min-sdk-version 23` forced, all three schemes verify **true** (v1 JAR, v2, v3) — the
  APK also carries valid older signatures; on API 29 the v3 signature is the one that applies
  (APK Signature Scheme v3 exists since Android 9).
- Zip listing: `AndroidManifest.xml` 3 700, `resources.arsc` 568, `classes.dex` 29 792,
  `lib/arm64-v8a/libjuniper_root_v4.so` 1 418 784, `META-INF/{MANIFEST.MF,ANDROIDD.SF,ANDROIDD.RSA}`.
- Cross-checks done on the shipped APK: the embedded `libjuniper_root_v4.so` sha256 equals the
  zig build (`4187acd2…`); `classes.dex` strings contain `libjuniper_root_v4.so`,
  `ROOT_DAEMON_DETACHED`, `ROOT_OK`, `SELFCHECK_PING_OK`, `PONG uid=0`, the autoreroot action
  names and `LOCKED_BOOT_COMPLETED`.

## 7. Install (for when the phone is reachable again)

> **adb is currently unreachable** — the phone is stuck in a failed-boot state (see the recovery
> notes in `agents_out/`). Do not run these commands until the phone boots again; the APK is
> host-only for now.

```bash
ADB=/c/Users/Ignat/Downloads/fffffffdf/platform-tools/adb.exe   # or `adb` on PATH
$ADB install -r C:/Users/Ignat/Downloads/Experiment/vsmart/root/auto_reroot/dist/auto_reroot.apk
$ADB shell am start -n com.juniper.autoreroot/.MainActivity     # clears the stopped state (needed for boot broadcasts)
$ADB shell ls -lZ /data/app/com.juniper.autoreroot-*/lib/arm64/libjuniper_root_v4.so   # expect 0755 … apk_data_file
$ADB shell dumpsys package com.juniper.autoreroot | grep -E 'versionName|userId|stopped|targetSdk'
```

Notes:
- The app is debug-signed; `adb install` accepts it. If the phone is enforcing and USB debugging
  is authorized, no further setup is needed.
- Opening `MainActivity` once is mandatory (Android stopped-state rule). It also schedules the
  persisted liveness job.
- Alternative without adb: copy the APK to the phone and install from a file manager (then tap
  the app icon once).
- The existing `/data/local/tmp/juniper_root_v4` (stock binary) is untouched; the app carries its
  own patched copy in `nativeLibraryDir`. An adb shell (uid 2000) can still drive the daemon the
  app started: `/data/local/tmp/juniper_root_v4 ping`, `status`, `su -c id`.

## 8. Device test checklist (later)

Preconditions: phone booted to Android 10 stock, adb authorized, `adb logcat -c` before the
reboot.

1. **Install + first open.** `adb install -r dist/auto_reroot.apk`; `am start -n
   com.juniper.autoreroot/.MainActivity`. UI: `binary … [present]`, `sentinel (missing)` (or a
   stale sentinel with `no-match`), `last result —`.
2. **Extracted lib.** `adb shell ls -lZ /data/app/com.juniper.autoreroot-*/lib/arm64/` → the
   `.so` is mode 0755, label `u:object_r:apk_data_file:s0`; `adb shell getprop` check
   `targetSdkVersion 29`.
3. **Fresh enforcing boot, pre-unlock path.** `adb reboot`; after adb reconnects
   (`adb wait-for-device`), `adb logcat -d -s JuniperAutoRoot` → look for
   `BootReceiver action=android.intent.action.LOCKED_BOOT_COMPLETED`, `running exploit`,
   `exec … exit=0`, `ROOT_DAEMON_DETACHED`. Confirm whether the pre-unlock attempt happened
   before `sys.user.0.ce_available=true` (timestamps in `attempts.log`, UI).
4. **Result after boot.** Wait ~1–3 min; UI shows `last result OK`, `last marker ROOT_OK`/…,
   `sentinel boot MATCH`; `adb shell getenforce` → `Permissive`;
   `adb shell cat /data/local/tmp/juniper_root.creds` → `phase=daemon uid=0 … boot_id=<current>`;
   `adb shell /data/local/tmp/juniper_root_v4 ping` → `PONG uid=0 euid=0 version=3`;
   `adb shell /data/local/tmp/juniper_root_v4 su -c id` → `uid=0(root) … context=u:r:untrusted_app:s0`.
5. **Post-unlock confirmation.** `adb logcat -d -s JuniperAutoRoot` → second
   `BootReceiver action=android.intent.action.BOOT_COMPLETED` → fast path `ALREADY_ALIVE` (no
   second exploit run; `attempts_total` must not jump).
6. **Boot_id guard.** `state.txt`/UI: `boot_id` equals `adb shell cat
   /proc/sys/kernel/random/boot_id`; after another reboot `retry_index` resets and the sentinel
   from the previous boot reports `no-match` until the new daemon rewrites it.
7. **Retry ladder.** To force it: after a boot where the exploit is slow/fails (or temporarily
   rename the lib is NOT possible once installed — instead stop the daemon and press Ping → it
   escalates only in the ping branch; for the failure ladder watch a natural failed boot).
   `adb shell dumpsys alarm | grep -A4 autoreroot` → one `com.juniper.autoreroot.action.RETRY`
   RTC_WAKEUP alarm at +2 min (then +5, +9); `attempts.log` shows `retry=1/3 delay_s=120` etc.
8. **Liveness job.** `adb shell dumpsys jobscheduler | grep -A8 com.juniper.autoreroot` → job
   2001 periodic 1800000 ms, persisted. Kill the daemon
   (`adb shell /data/local/tmp/juniper_root_v4 stop`, wait ≤30 min, or `adb shell cmd jobscheduler
   run com.juniper.autoreroot 2001` on API 29 if available) → `ACTION_PING` → `PING_FAIL` →
   escalate → `result=OK`, new daemon.
9. **AVC log.** `adb shell dmesg | grep -E 'avc:.*(untrusted_app|juniper)'` (and
   `adb logcat -b events | grep avc`) → only the expected denials of §5.2 before permissive; note
   the `scontext=u:r:untrusted_app:s0` lines to confirm the domain.
10. **UI buttons.** *Ping* → `last check PING_OK` within ~15 s; *Run now* while root is alive →
    `ALREADY_ALIVE`; *Refresh* updates.
11. **Seccomp ceiling (expected failure).** `adb shell /data/local/tmp/juniper_root_v4 su -c
    'id; reboot'` → `id` prints uid=0, `reboot` dies by SIGSYS (trap) — documents the limit.
12. **Stopped state.** `adb shell am force-stop com.juniper.autoreroot`; `adb reboot` → no
    attempt (no broadcast to a stopped app). Re-open MainActivity → next boot works again.
13. **Regressions.** No crash loop / boot hang; `adb shell dumpsys activity services
    com.juniper.autoreroot` empty after the run (FGS stopped); memory pressure did not kill
    system_server/zygote (watch `adb logcat -b events | grep am_proc_died` around the run).

## 9. Open risks / unverified on device

- **Pre-unlock timing (R1).** `LOCKED_BOOT_COMPLETED` fires before the first unlock; the KGSL
  device and the fork spray should be available, but the 768 MB memory pressure very early in
  boot is unproven and could upset LMK. Knob: `RootBootService.RUN_ON_LOCKED_BOOT = false`
  (rebuild) skips the pre-unlock attempt and relies on `BOOT_COMPLETED`.
- **RLIMIT_NPROC headroom (R2).** The spray scales itself (`effective = min(13600,
  rlimit_nproc-256)`); the app process has its own threads, so the effective spray is a bit
  smaller than in the shell run (13425). The race was won on attempt 1 from shell; unverified from
  the app.
- **FBE/fscrypt keyring (R3).** Expected shared via init's session keyring (§5.6); verify with
  `su -c ls /data/data/...` after unlock.
- **FGS start from LOCKED_BOOT_COMPLETED (R4).** Android 10 allows `startForegroundService()`
  regardless of background state (only `OP_START_FOREGROUND` is checked); if this ROM adds an OEM
  restriction the pre-unlock attempt is silently dropped — `BOOT_COMPLETED` still covers the boot.
- **`su -c` output/exit status plumbing**, command environment, and /data/local/tmp diag file are
  stock v4 behaviour (proven from shell).
- **Signature scheme**: v3-only per default verify at minSdk 29; API 29 accepts it (all three
  schemes also verify with `--min-sdk-version 23`).
- **Non-reproducible APK sha** (zip timestamps / zig debug info): the sha in §6.3 is for the
  `dist/auto_reroot.apk` as shipped.



