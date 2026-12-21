# r3_76 — userspace "semi-permanent root" prototype: `root/auto_reroot/` (boot-persistent auto re-root app)

Author: r3_76. Status: **complete** (prototype built on host; device test pending — phone stuck).
Scope: host-only prototype (phone is stuck in failed-boot state; nothing here touched adb/phone).
Inputs: `agents_out/r2_60_semiperm_root_auto.md`, `r2_61_kernelsu_like_controller.md`,
`r2_62_web_semiperm_root.md`, `root/exploit/vsmart_kgsl_root_v4.c` / `juniper_root_v4`,
`agents_out/_r2_60_scratch/policy.bin` (live SELinux policy pulled from the phone).

Not duplicated: the immutable-boot wrapper (`root/avb_unlock/`) and R3-60's persistent init wrapper.

## 0. TL;DR

- Prototype lives in `root/auto_reroot/` — a gradle-less Android app (`com.juniper.autoreroot`,
  minSdk/targetSdk 29) with a `LOCKED_BOOT_COMPLETED` + `BOOT_COMPLETED` receiver that:
  verifies the boot via `/proc/sys/kernel/random/boot_id` + the daemon sentinel, runs the bundled
  exploit from `nativeLibraryDir` as a child process, schedules AlarmManager/JobScheduler retries
  and a periodic liveness ping, logs to logcat + a DE-storage file, and shows the last result in a
  one-screen UI.
- **The stock `juniper_root_v4` binary cannot work from an app uid (`untrusted_app`)**: two uid
  gates reject it (cred sanity check at `vsmart_kgsl_root_v4.c:974`, socket peer check at `:1612`;
  the in-exploit daemon self-check `:2656` rides on the second). A minimal 4-hunk patch
  (`patches/apply_v4_app_patch.py`, `patches/vsmart_kgsl_root_v4_app.patch`, `launcher_uid`) makes
  the gates accept the launcher uid; the patched static aarch64 build is shipped as
  `app/jniLibs/arm64-v8a/libjuniper_root_v4.so`.
- SELinux (live policy, `policy.bin`): `untrusted_app` may open/ioctl `/dev/kgsl-3d0`
  (`gpu_device`), execute `apk_data_file` (`execute execute_no_trans`), use self unix sockets
  (abstract `@juniper_rootd`), AF_INET UDP/TCP sockets (with `INTERNET`), read `proc_random`
  (boot_id) and `shell_data_file` (the sentinel), `fork`/`setrlimit`/`execmem`. `execve` from
  `filesDir` (`app_data_file`) is NOT allowed for targetSdk 29 — hence `nativeLibraryDir`.
- Toolchain: host has JDK 21; WSL Debian reached `dl.google.com` and fetched Google
  build-tools 29.0.3 (`aapt2`, `d8`, `zipalign`, `apksigner`) + platform-29 `android.jar` into
  `/root/.cache/auto_reroot_tools`; JDK 11 at `/opt/temurin11`. APK built and signed — see §4.

## 1. The v4 exploit binary — CLI and runtime model (audited from source)

`root/exploit/vsmart_kgsl_root_v4.c` → `juniper_root_v4` (aarch64 static ELF, no INTERP,
not stripped; sha256 `dd724c64…`). It is a self-contained daemon+standby exploit; the app starts
it as a child process and talks to it only through argv/stdout and its abstract unix socket.

### 1.1 CLI (main, lines 503–549; run_client 2101–2221; run_status 1552–1596)

| argv | behaviour |
|---|---|
| `juniper_root_v4 [attempts] [delay_us]` | exploit mode. defaults attempts=20, delay_us=10; `JUNIPER_ATTEMPTS` / `JUNIPER_DELAY_US` / `JUNIPER_RECLAIM_ROUNDS` (default 2) env overrides; attempts clamped 1..1000, delay_us ≤ 10 000 000 µs, rounds 1..5 |
| `su -c CMD` / `su CMD…` / `su --hex <hex>` | client: sends argv+env+4 fds (stdin/stdout/stderr/cwd) to the daemon over abstract socket `juniper_rootd`; waits for response |
| `ping` (or `su --ping`) | liveness probe; prints `PONG uid=0 euid=0 version=3`, exit 0 iff response status==3 and uid==euid==0 |
| `status` | prints version, boot_id, `selinux_enforce`, daemon alive/unreachable, sentinel excerpt + `sentinel_boot_match`; exit 0 iff ping ok |
| `stop` (or `su --shutdown`) | asks the active daemon to stop (it also stops its standby) |
| `version` | prints `juniper_root v4 protocol=3` — handled **before** `check_kernel()` |

`check_kernel()` (487–501): opens `/proc/version`; if unreadable → proceeds; if readable and not
`4.14.117-perf` → exit 2.

### 1.2 Exploit mode flow (main loop 552–630, run_exploit 2231–2720)

1. `prepare_root_socket()`: ping the daemon; if alive → print `ROOT_DAEMON_ALREADY_RUNNING` and
   **exit 0** (idempotent re-run). Else bind the abstract socket (name `juniper_rootd`), -3 if busy.
2. Print `pid=… round=1/2 attempts=20 delay_us=10`, `attempt=<n>` per KGSL race attempt
   (1 s spacing), `RACE_WON attempt=N` or `RACE_NOT_WON` (exit 3).
3. `run_exploit`: 768 MB memory pressure (`MEMORY_PRESSURE_START/DONE`), fork spray
   `SPRAY_TARGET requested=13600 effective=<min(13600, rlimit_nproc-256)>`, `tasks_created=<n>`,
   plus one socket-holder child (`setsid` + `setrlimit(NOFILE,16384)` + 16384 `AF_INET` UDP
   sockets — needs `AID_INET`, i.e. the app's `INTERNET` permission).
4. Reclaim a sprayed `task_struct` page via the KGSL UAF, find the selected task
   (`TASK_FOUND …`), PTE alias window (`PTE_ALIAS_FOUND`), linear-map calibration
   (`LINEAR_MAP_CALIBRATION kimage_voffset=… memstart_addr=…`), cred page mapping
   (`CRED_DUMP …`, `CRED_PATCH_CONFIRMED cred=… uid=0 caps=0x3fffffffff …`).
5. SELinux off: child tries `/sys/fs/selinux/enforce` (`selinux_direct` — always denied while
   enforcing, neverallow `setenforce`); parent falls back to the physical PTE write
   (`SELINUX_ENFORCING_CANDIDATE base=…`, `SELINUX_ENFORCING_WRITE …`,
   `SELINUX_PERMISSIVE_CONFIRMED`).
6. Stage 4 releases the forked daemon (`DAEMON_STAGE=1 errno=0 forked=<pid>`), self-check runs
   `su --ping` from the same uid that started the exploit (`SELFCHECK_PING_OK`), then
   `ROOT_OK socket=juniper_rootd client=… su -c id`, `ROOT_DAEMON_DETACHED`, **exit 0**.
7. Daemon (`run_root_daemon`, 1926–1967): `oom_score_adj` −1000 (fallback −900), sentinel
   `/data/local/tmp/juniper_root.creds` (`phase=daemon uid=0 euid=0 gid=0 egid=0 pid=N
   boot_id=<uuid>`), diag `/data/local/tmp/juniper_root_diag.log`, standby shadow daemon that
   re-binds the abstract name ~1 s after the active dies.

### 1.3 Measured timing (r2_60 fresh-boot log, adb shell launcher)
start uptime 76.6 s → race won 77.0 s → daemon 126.8 s → `ROOT_OK` 126.8 s ⇒ **~50 s** end-to-end
(the slow part is the SELinux PTE-write base scan with 0.5 s sleeps per candidate base). The app
therefore allows 150 s for the child before declaring a timeout.

## 2. Can v4 run as `untrusted_app`? — not unpatched; 3 gates, one patch

Three places in `vsmart_kgsl_root_v4.c` hard-code the trusted launcher uid set `{0, 2000}`:

| Site | Stock check | What happens when the app (uid `u0_aNNN`) launches it |
|---|---|---|
| `patch_cred_via_pte_window()` L974 | `(uid != 2000 && uid != 0)` → `cred layout sanity failed` | exploit aborts **before** the cred patch |
| `serve_connection()` L1612 | `peer.uid != 0 && peer.uid != 2000` → reply `'D'` | every client call from the app uid denied |
| in-exploit self-check L2653–2667 (`fork` → `run_client("su","--ping")`, same uid) | rides on L1612 | `daemon self-check (su --ping) failed` → abort after the daemon is forked |

Everything else in v4 is launch-domain independent: the KGSL UAF/PTE window, the cred patch, the
SELinux-off PTE write (both proven from uid 2000 with no caps — r2_60 fresh-boot run), the daemon
and standby. So the missing piece is only "accept the launcher uid".

**Patch P1** (`patches/apply_v4_app_patch.py`, 4 string-exact hunks → `patches/vsmart_kgsl_root_v4_app.patch`,
source `exploit/vsmart_kgsl_root_v4_app.c`):

```c
+static uint32_t launcher_uid = 2000;            /* file scope, inherited across fork */
+    launcher_uid = (uint32_t)getuid();           /* in main(), right after setvbuf */
-    if (usage == 0 || usage > 0x100000ULL || (uid != 2000 && uid != 0) || ...
+    if (usage == 0 || usage > 0x100000ULL ||
+        (uid != 0 && uid != 2000 && uid != launcher_uid) || ...
-        peer_length != sizeof(peer) || (peer.uid != 0 && peer.uid != 2000)) {
+        peer_length != sizeof(peer) ||
+        (peer.uid != 0 && peer.uid != 2000 && peer.uid != launcher_uid)) {
```

Under adb shell `launcher_uid == 2000` → identical to stock; from the app the daemon accepts the
app uid plus 0/2000 (so adb shell can still ping/drive the app-started daemon).

Built: `zig cc -target aarch64-linux-musl -static -O2 -g -Wall -Wextra -lpthread` →
`root/auto_reroot/app/jniLibs/arm64-v8a/libjuniper_root_v4.so` (1 418 784 B, sha256
`4187acd2…`); `qemu-aarch64` smoke: `version` → `juniper_root v4 protocol=3`; `ping` → `vsmart
root daemon unavailable: Connection refused`.

### 2.1 SELinux / AVC verdict (live policy `policy.bin`, `sesearch -A`)

Domain: targetSdk 29 → `untrusted_app` (this policy has `untrusted_app_all = {runas_app untrusted_app
untrusted_app_27 untrusted_app_25}`, no `untrusted_app_29` type).

| Need (pre-permissive race phase) | Rule | Verdict |
|---|---|---|
| `/dev/kgsl-3d0` open/ioctl/mmap/rw | `allow untrusted_app gpu_device:chr_file { append getattr ioctl lock map open read write }` | allowed |
| fork spray, signals, setrlimit, setsched | `allow untrusted_app untrusted_app:process { execmem fork … setrlimit setsched … }` | allowed |
| execmem (PROT_EXEC lifted pages) | same (`execmem`) | allowed |
| 16384 AF_INET UDP sockets (socket holder) | `allow untrusted_app untrusted_app:udp_socket { … create … }` + `INTERNET` (AID_INET) | allowed with manifest perm |
| abstract `@juniper_rootd` unix socket | `allow untrusted_app untrusted_app:unix_stream_socket { accept append bind connect connectto create … listen … }` | allowed |
| own state/logs | `allow untrusted_app app_data_file:file { append create getattr ioctl lock map open read rename setattr unlink write }` | allowed |
| read `boot_id` | `genfscon proc /sys/kernel/random → proc_random`; `allow domain proc_random:file { … open read }` | allowed |
| read sentinel `/data/local/tmp/juniper_root.creds` | `untrusted_app_all shell_data_file:dir { … open read search }` + `file { getattr ioctl lock map open read }` | allowed (read-only) |
| write `/data/local/tmp` pre-permissive | only `appdomain shell_data_file:file { getattr write }`, no create; dir 0771 | denied, non-fatal (works after permissive, uid 0 + CAP_DAC_OVERRIDE) |
| `/proc/version` | no allow | open fails → `check_kernel()` proceeds |
| `/proc/iomem` | no allow | `phys_kernel_code=0` → default base list (same as shell run) |
| `/sys/fs/selinux/enforce` open | `domain selinuxfs:file getattr` only; neverallow `untrusted_app_all selinuxfs … open` | denied for all domains → PTE physical write path (proven) |
| exec payload from `filesDir` | `untrusted_app_all app_data_file:file { execute … }` — no `execute_no_trans` | **denied** → must use `nativeLibraryDir` |
| exec payload from `nativeLibraryDir` | `allow appdomain apk_data_file:file { execute execute_no_trans … }` + `dir { … search }`; AOSP 10 `NativeLibraryHelper.java:296` and `NativeLibraryHelper.cpp:276-280` chmod the lib dir and each lib 0755 | **allowed** (`extractNativeLibs=true`) |

Seccomp: app filter inherited (SECCOMP_RET_TRAP): all v4 syscalls are on the AOSP 10 allowlist;
trapped = setuid family (outside own range), mount/umount2, reboot, init_module/delete_module,
chroot, sethostname/setdomainname, clock_settime/settimeofday, swap*, adjtimex, acct, syslog → a
"no remount/reboot/insmod" root. FBE: expected shared init session keyring → verify on device.
Post-permissive the daemon keeps context `u:r:untrusted_app:s0` (cred->security untouched), uid 0,
kernel permissive — cosmetic. Full table: `root/auto_reroot/README.md` §5.

## 3. The app (`root/auto_reroot/app`, package `com.juniper.autoreroot`, minSdk/targetSdk 29)

Gradle-less: `AndroidManifest.xml` + `res/values/strings.xml` + 6 Java files, no AndroidX.
Manifest: `extractNativeLibs=true`, `directBootAware=true`, permissions RECEIVE_BOOT_COMPLETED,
INTERNET, FOREGROUND_SERVICE, WAKE_LOCK; `BootReceiver` exported with priority 1000 for
`LOCKED_BOOT_COMPLETED` + `BOOT_COMPLETED`; `RootBootService` (exported=false),
`LivenessJobService` (`BIND_JOB_SERVICE`), `MainActivity` (launcher, singleTop).

| File | Role |
|---|---|
| `BootReceiver.java` | maps the two boot broadcasts → `RootBootService.start(ACTION_BOOT, source)`; internal explicit actions `ACTION_RETRY`, `ACTION_PING`, `ACTION_RUN_NOW` |
| `RootBootService.java` | foreground service; worker thread under PARTIAL_WAKE_LOCK (10 min); AtomicBoolean single-instance; `work()` pipeline (below); AlarmManager retry ladder 2/5/9 min (setExactAndAllowWhileIdle, fallback setAndAllowWhileIdle) via PendingIntent→BootReceiver; persisted 30-min JobScheduler liveness; ongoing notification (channel `autoreroot`, IMPORTANCE_LOW) |
| `ExploitRunner.java` | ProcessBuilder wrapper: merged stdout/stderr, stdin closed, reader thread (512 KiB cap), waits for **process exit** (not EOF) with timeout (ping 15 s, exploit 150 s), destroy→destroyForcibly; `exploit()` = `libjuniper_root_v4.so 20 10`; `exploitOk` = rc 0 + `ROOT_DAEMON_DETACHED` or `ROOT_DAEMON_ALREADY_RUNNING`; `pingOk` = rc 0 + `PONG uid=0`; `lastMarker` scans the marker list |
| `LivenessJobService.java` | JobService → `RootBootService.start(ACTION_PING, "liveness-job")`, returns false |
| `MainActivity.java` | programmatic one-screen UI: status block + Run now / Ping / Refresh + tails of attempts.log and last_run.log; 1 s refresh; schedules liveness on create |
| `State.java` | DE-storage (`createDeviceProtectedStorageContext().getFilesDir()`) files: `state.txt` (k=v, atomic), `attempts.log` (64 KiB trim), `last_run.log` (128 KiB tail); `readBootId()` from `/proc/sys/kernel/random/boot_id`; `readSentinel()` from `/data/local/tmp/juniper_root.creds`; `sentinelMatchesBoot()` = contains `phase=daemon` **and** `boot_id=<current>`; logcat tag `JuniperAutoRoot` |

`work(action, source)` (RootBootService): read boot_id; if state boot_id differs → reset
`retry_index`/`attempts_boot`; `ACTION_PING` → `ping`: OK → `last_check=PING_OK` and stop, fail →
escalate; else pre-ping → alive → `ALREADY_ALIVE` (cancel retry, record OK); else binary check
(`canExecute`) → `NO_BINARY`; else run exploit → success = `exploitOk && pingOk` → `last_result=OK`,
`last_run.log`, cancel retry, notify; otherwise classify `TIMEOUT` / `RACE_NOT_WON` (exit 3) /
`CRED_SANITY_UNPATCHED_BINARY` / `FAIL` → if `retry_index < 3` schedule next delay
(2/5/9 min) and store `retry_index+1`; else ladder exhausted (retry_index stays 3, liveness job
re-runs). Every path: `scheduleLiveness()`, wakelock release, `stopForeground(true)`, `stopSelf()`;
`attempts.log` line + logcat line per event.

## 4. Build system + APK evidence

- `root/auto_reroot/build.ps1` (host, pwsh 7): (1) `python -I -X utf8 patches/apply_v4_app_patch.py`;
  (2) zig cc (static aarch64) → `app/jniLibs/arm64-v8a/libjuniper_root_v4.so`; (3) WSL
  `bash tools/build_apk.sh`.
- `tools/fetch_toolchain.sh` (WSL): `build-tools_r29.0.3-linux.zip` + `platform-29_r05.zip` from
  dl.google.com → `/root/.cache/auto_reroot_tools/{build-tools/29.0.3,platforms/android-29}`.
- `tools/build_apk.sh`: aapt2 compile/link → javac (`/opt/temurin11`, `-source 8 -target 8
  -bootclasspath android.jar`) → d8 `--release --min-api 29` → zip classes.dex + lib onto base APK
  → `zipalign -f -p 4` → `apksigner sign` (debug keystore `/root/.cache/auto_reroot_tools/debug.keystore`,
  RSA 2048, alias androiddebugkey, pass android, `--min-sdk-version 29 --v1-signing-enabled true
  --v2-signing-enabled true`) → evidence files. Ran end-to-end twice.

Evidence (`root/auto_reroot/dist/`):

- `auto_reroot.apk` — **401 940 bytes**, sha256 **`4d10c9d180a3d27511b5432412c5e261b22cda2d4b5c3c667a44df42e1acd056`**
  (`dist/auto_reroot.apk.sha256`). Note: sha changes on rebuild (zip timestamps / zig debug info).
- `aapt2_badging.txt`: `package: name='com.juniper.autoreroot' … compileSdkVersion='29'`,
  `sdkVersion:'29'`, `targetSdkVersion:'29'`; permissions RECEIVE_BOOT_COMPLETED, INTERNET,
  FOREGROUND_SERVICE, WAKE_LOCK; `application-label:'Juniper AutoRoot'`; `launchable-activity:
  name='com.juniper.autoreroot.MainActivity'`; `native-code: 'arm64-v8a'`.
- `apksigner_verify.txt`: **Verifies**; v1 false, v2 false, **v3 true**; signer `CN=Android Debug,
  O=Android, C=US`, cert sha256 `f1d8c413…`. (minSdk 29 default verify; with `--min-sdk-version 23`
  forced, v1/v2/v3 all verify true. API 29 accepts v3.)
- `apk_listing.txt`: AndroidManifest.xml 3700, resources.arsc 568, classes.dex 29792,
  lib/arm64-v8a/libjuniper_root_v4.so 1418784, META-INF/{MANIFEST.MF,ANDROIDD.SF,ANDROIDD.RSA}.
- `aapt2_manifest_xmltree.txt`: extractNativeLibs=true, directBootAware=true on
  application/receiver/services, receiver actions LOCKED_BOOT_COMPLETED + BOOT_COMPLETED.
- Cross-checks on the shipped APK: embedded lib sha256 `4187acd2…` == zig output; dex strings
  contain `libjuniper_root_v4.so`, `ROOT_DAEMON_DETACHED`, `ROOT_OK`, `SELFCHECK_PING_OK`,
  `PONG uid=0`, `LOCKED_BOOT_COMPLETED`, action names.
- Hashes: stock source `a275551d…`; patched source `b26a09fc…`; patch `3e7a1c7e…`; script
  `c0ffc283…`; lib `4187acd2…`; APK `4d10c9d1…`; stock binary `dd724c64…`.

## 5. Install (blocked on the phone)

adb is unreachable now (phone stuck in failed-boot state) — nothing was installed or run on it.

```bash
adb install -r C:/Users/Ignat/Downloads/Experiment/vsmart/root/auto_reroot/dist/auto_reroot.apk
adb shell am start -n com.juniper.autoreroot/.MainActivity    # clears stopped state; schedules liveness job
adb shell ls -lZ /data/app/com.juniper.autoreroot-*/lib/arm64/libjuniper_root_v4.so   # 0755 … apk_data_file
```

Must open the app once after install (Android stopped-state rule → otherwise no boot broadcasts).
adb shell (uid 2000) can still drive the app-started daemon afterwards
(`/data/local/tmp/juniper_root_v4 ping|status|su -c id`).

## 6. Device test checklist (full version in `root/auto_reroot/README.md` §8)

1. Install + open: UI shows `binary [present]`, `sentinel (missing)`.
2. `ls -lZ /data/app/com.juniper.autoreroot-*/lib/arm64/` → 0755 `apk_data_file`.
3. `adb logcat -c; adb reboot`; after reconnect `adb logcat -d -s JuniperAutoRoot` →
   `BootReceiver action=…LOCKED_BOOT_COMPLETED`, `running exploit`, `exec … exit=0`,
   `ROOT_DAEMON_DETACHED` (check whether it happened before first unlock).
4. After ~1–3 min: UI `last result OK`, `sentinel boot MATCH`; `getenforce` = Permissive;
   `cat /data/local/tmp/juniper_root.creds` → phase=daemon uid=0 boot_id=<current>;
   `juniper_root_v4 ping` → `PONG uid=0 euid=0 version=3`; `su -c id` → uid=0,
   `context=u:r:untrusted_app:s0`.
5. `BOOT_COMPLETED` arrives → fast path `ALREADY_ALIVE` (attempts_total unchanged).
6. boot_id guard: state boot_id == `/proc/sys/kernel/random/boot_id`; after next reboot stale
   sentinel is `no-match` until the new daemon rewrites it.
7. Retry ladder: `dumpsys alarm | grep -A4 autoreroot` shows RETRY at +2 min (then +5/+9);
   attempts.log has `retry=1/3 delay_s=120`.
8. Liveness: `dumpsys jobscheduler | grep -A8 com.juniper.autoreroot` → job 2001 periodic 1800000;
   kill daemon (`stop`) → within 30 min PING_FAIL → re-exploit → OK.
9. `dmesg | grep avc` → only expected denials (§2.1), scontext `u:r:untrusted_app:s0`.
10. UI: Ping → `last check PING_OK`; Run now while alive → ALREADY_ALIVE; Refresh.
11. Seccomp ceiling: `su -c 'id; reboot'` → id works, reboot killed by SIGSYS.
12. `am force-stop` → reboot → no attempt (stopped state); reopen → works again.
13. No boot hang / crash loop; FGS stopped after work; no am_proc_died storm.

## 7. Open risks / unverified (need the device)

- R1 pre-unlock (`LOCKED_BOOT_COMPLETED`) run: 768 MB memory pressure this early in boot is
  unproven; knob `RootBootService.RUN_ON_LOCKED_BOOT=false` (rebuild) falls back to BOOT_COMPLETED.
- R2 RLIMIT_NPROC headroom inside an app process (spray self-scales to min(13600, rlimit-256)).
- R3 FBE/fscrypt keyring visibility from an app-forked uid-0 daemon (expected shared init session
  keyring).
- R4 OEM restriction on FGS start from LOCKED_BOOT_COMPLETED (AOSP 10 allows it: `fgRequired`
  bypasses the background start-mode gate, only OP_START_FOREGROUND is checked).
- R5 signature: default `apksigner verify` at the APK's minSdk 29 reports v3 true (v1/v2 false:
  for minSdk ≥ 28 the newer scheme supersedes); forcing `--min-sdk-version 23` verifies
  v1 + v2 + v3 all true. API 29 accepts v3.
- R6 APK sha is per-build (not bit-reproducible).

## 8. Deliverables

- `root/auto_reroot/README.md` — architecture, runtime flow, AVC analysis, build, install, test
  checklist, risks.
- `root/auto_reroot/build.ps1`, `tools/fetch_toolchain.sh`, `tools/build_apk.sh`.
- `root/auto_reroot/patches/{apply_v4_app_patch.py, vsmart_kgsl_root_v4_app.patch}`,
  `exploit/vsmart_kgsl_root_v4_app.c`.
- `root/auto_reroot/app/{AndroidManifest.xml, res/values/strings.xml, src/com/juniper/autoreroot/*.java,
  jniLibs/arm64-v8a/libjuniper_root_v4.so}`.
- `root/auto_reroot/dist/auto_reroot.apk` (401 940 B, sha256 `4d10c9d1…`) + evidence files.


