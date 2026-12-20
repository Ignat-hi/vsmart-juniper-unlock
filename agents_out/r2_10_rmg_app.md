# r2_10 — Root-My-Galaxy app: deep technical analysis (round 2)

- Date: 2026-12-20. Host: Windows 11, workspace `C:\Users\Ignat\Downloads\Experiment\vsmart`.
- Target: `refs\Root-My-Galaxy` (https://github.com/HyperRamzey/Root-My-Galaxy), package
  `dev.busung.s25uroot`, versionName `0.2.36` (versionCode 42).
- Method: read-only static audit of all 31 Kotlin files (9,336 lines), `native_probe.c` (288 lines),
  `AndroidManifest.xml`, `app/build.gradle.kts`, `README.md`, tests and resources. No adb, no phone,
  no build, no subagents. The clone was only `git fetch`ed (working tree stayed clean).

---

## 0. Clone state (task step 1)

| item | value |
|---|---|
| `git fetch --all --prune` | OK, no changes |
| local `HEAD` | `c563e57cda2bc0536b68edc9d05a612dab80dfea` |
| `origin/HEAD` -> `origin/main` | `c563e57cda2bc0536b68edc9d05a612dab80dfea` |
| `git log --oneline HEAD..origin/HEAD` | **empty** (nothing new upstream) |
| working tree | clean (`git status --porcelain` empty) |
| history | 1 squashed commit, dated 2026-10-20 22:53:12 +0300, subject `fix(hzij): apply KernelSU modules and soft reboot after auto-root (0.2.36)`; tag `v0.2.36` |
| remote tags | `git ls-remote origin` shows tags from `v0.2.10` upward (not fetched by `--prune`; no code consequence) |

No pull was needed; the repo was not modified.

## 1. What round-1 reviews already covered (not repeated here)

- `root\exploit\agent_app_review.md` (722 lines): Android 10 portability verdict for an auto-root app;
  Design A (app self-executes bundled `libjuniper_root.so` from `nativeLibraryDir`), Design B
  (`persist.adb.tcp.port=5555` + legacy `A_AUTH` RSA), Design C (Termux); manifest/permissions;
  SELinux/seccomp/rlimit ground truth on the Vsmart; the three exploit patches (peer-uid allowlist,
  selinuxfs EACCES, `SPRAY_INITIAL` headroom); AOSP-10 build recipe.
- `root\exploit\agent_app_review_digest.md` (300 lines): digest of app + payloads reviews; su protocol
  5-fd/PTY/set_root_env/liveness deltas; P0-P2 improvement list for `juniper_root` v2; warnings.
- `agents_out\11_rmg_repos.md` (§2-§3): repo inventory, architecture diagram, payload-side
  CVE-2026-43499 chain, feed, KernelSU v3.3.1 late-load, Samsung OEM-unlock audit, R1-R10/C1-C4
  applicability table, §3.6 "what not to port", §6 "no bootloader-unlock material".
- `root\exploit\agent_payloads_review.md` (933 lines): payloads-side (C) review.

**What is new in this report:** a file-by-file Kotlin/native audit with exact `file:line`
references — target selection state machine, payload fetch/integrity/cache/staging/self-heal,
every shell command builder, root-liveness/receipt/soft-reboot mechanics, IPC/state objects, device
file layout, update logic, network endpoint inventory, telemetry (none), safety/rollback/cleanup,
error paths, concrete defects found, a juniper adaptation map, and a verified answer on
KernelSU forks for kernel 4.14 (mid-task instruction).

---

## 2. Build config, dependencies, manifest

**Gradle** (`app/build.gradle.kts`): Android application + Kotlin Compose plugin; `namespace`/
`applicationId` `dev.busung.s25uroot` (7-11); `compileSdk 37`, `minSdk 33`, `targetSdk 36`,
`versionCode 42`, `versionName 0.2.36` (8-15); `abiFilters arm64-v8a` (18-20); CMake 3.22.1 with
`ANDROID_STL=none` (22-25, 69-74); **committed release keystore** `release-v2.keystore` with
passwords in the build file (29-55) — hygiene defect, do not reuse; `isMinifyEnabled = false` (59);
`jniLibs.useLegacyPackaging = true` (82) so `libcve43499*.so` / `libdfroot.so` are extracted to
`nativeLibraryDir`; Java/Kotlin target 21 (76-95).

**Dependencies** (97-118): Compose BOM 2026.05.01, activity-compose 1.13.0, lifecycle 2.10.0,
material3 1.5.0-alpha24, material-kolor 4.1.1, coroutines 1.11.0, BouncyCastle `bcprov`/`bcpkix`/
`bctls` 1.80 (TLS 1.3 + SPAKE2 pairing); JUnit/AndroidX test deps. No analytics, crashlytics or
telemetry SDK.

**Manifest** (`app/src/main/AndroidManifest.xml`):
permissions (4-15): `INTERNET`, `REQUEST_INSTALL_PACKAGES`, `RECEIVE_BOOT_COMPLETED`,
`SCHEDULE_EXACT_ALARM`, `USE_EXACT_ALARM`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_SPECIAL_USE`,
`WAKE_LOCK`, `POST_NOTIFICATIONS`, `WRITE_SECURE_SETTINGS` (granted via `adb install -g`).
`<queries>` `me.weishu.kernelsu` (17-19). `allowBackup=false` (22). `FileProvider`
`${applicationId}.fileprovider` (29-37) exposing only `cache/updates/` (`res/xml/file_paths.xml`).
Activities: `InstallActivity` (not exported, 38-40), `MainActivity` (launcher, 41-48).
`BootReceiver` `directBootAware`, priority 1000, listens `LOCKED_BOOT_COMPLETED` and `BOOT_COMPLETED`
(49-58). Services: `RootOnBootService` and `AdbPairingService`, both `directBootAware`,
`foregroundServiceType="specialUse"` (59-69).

---

## 3. Architecture (text diagram)

```
                         ┌──────────────────────────── UI / state (in-process) ────────────────────────────┐
                         │ MainActivity (Compose, 2821 l)  InstallActivity (426 l)   InstallViewModel (830 l) │
                         │  - Overview/History/Settings    - auto-start install     - install() manual flow    │
                         │  - LiveLog / RootOnBootProgress StateFlows, TargetSelectionSheet, AppUpdater   │
                         └───────────────┬──────────────────────────────────┬──────────────────────────────┘
                                         │ tap Install                      │ BOOT_COMPLETED / alarm rung
                                         ▼                                  ▼
                         ┌─────────────────────────────┐     ┌──────────────────────────────────────────────┐
                         │ InstallViewModel.install()  │     │ BootReceiver (207 l)                         │
                         │  - DeviceSnapshot.current() │     │  gates: autoRootOnBoot, adbPaired,           │
                         │  - PayloadRepository        │     │  isRootLiveThisBoot; schedule 2/5/9 min      │
                         │    .resolveTargetFresh()    │     │  retries FIRST, then startForegroundService  │
                         │  - download() size-verified │     └───────────────┬──────────────────────────────┘
                         │  - executeExploit()         │                     ▼
                         │  - installKernelSu()        │     ┌──────────────────────────────────────────────┐
                         │  - applyModules()/softReboot│     │ RootOnBootService (836 l, FGS)               │
                         └──────────────┬──────────────┘     │  wakelock+STAY_ON+watchdog (20 min)          │
                                        │                     │  - already live? (isRootLiveThisBoot) skip   │
                                        │                     │  - HZIJ? DirtyFragRunner.run() (no ADB)      │
                                        │                     │  - else WirelessAdbSession.open()            │
                                        │                     │      AdbPairing.enableWirelessAdb()          │
                                        │                     │      AdbMdns._adb-tls-connect._tcp -> port   │
                                        │                     │      AdbKeyManager (RSA-2048, TLSv1.3)       │
                                        │                     │      LocalAdbClient.connect() 127.0.0.1      │
                                        │                     │  - shell "su -c id" already-rooted gate      │
                                        │                     │  - display-interactive gate (20 s)           │
                                        │                     │  - resolveTargetFresh -> cacheComplete?      │
                                        │                     │  - ExploitStaging.resolve (tmp vs jniLibs)   │
                                        │                     │  - adb.push x3  / bundled fallback           │
                                        │                     │  - ensureAppForeground -> am start MainActivity│
                                        │                     │  - runStreaming(exploitCmd) watch "exploit completed" │
                                        │                     │  - recovery re-read log via fresh session    │
                                        │                     │  - reboot retry x6 on failure                │
                                        │                     │  - late-load, KsuManagerUpdater, module wait │
                                        │                     │  - batteryWindDown, healFileMarks            │
                                        │                     └───────────────┬──────────────────────────────┘
                                        │                                     │
                                        ▼                                     ▼
       ┌──────────────────────────────────────── LocalAdbClient (639 l) ───────────────────────────────────┐
       │ 24-byte ADB framing; A_CNXN(0x01000000, 256 KiB, "host::features=cmd,shell_v2")                    │
       │ A_AUTH legacy RSA (NID_sha1) | A_STLS -> TLS 1.3 (AdbKeyManager self-signed cert)                   │
       │ reader thread -> LinkedBlockingQueue; write executor + 30 s write timeout; drainStaleMessages       │
       │ shell(): wrap `sh -c '<cmd>; echo __ADB_EXIT__=$?'`; shellStreaming(): OPEN shell:<cmd> raw         │
       │ push(): OPEN sync: -> SEND "path,mode" -> 64 KiB DATA -> DONE -> OKAY/FAIL                          │
       └──────────────────────────────────────────────────────┬─────────────────────────────────────────────┘
                                                              ▼
                 ┌─────────────────────────── device, uid 2000 u:r:shell:s0 ───────────────────────────┐
                 │ /data/local/tmp/cve-2026-43499-root   (helper: su_daemon.c, --run-payload/--late-load)│
                 │ /data/local/tmp/f946b.so              (CVE-2026-43499 exploit .so, dlopen'd)          │
                 │ /data/local/tmp/ksud-<profile>        (KernelSU loader, pushed)                       │
                 │ su daemon socket /data/local/tmp/temp_su.sock (payload-owned, not the app)            │
                 │ /data/local/tmp/.cve43499-modules-done, ksu-keeper.log; /dev/df (HZIJ)               │
                 └──────────────────────────────────────────────────────────────────────────────────────┘
   HZIJ branch (Android 17 / 5.15.194 only): DirtyFragRunner -> UniversalRoot.nativeRunAll -> libdfroot.so
   (IpSecManager CLEAR-ESP page-cache write -> insmod kernelsu.ko -> ksud late-load --allow-shell)
```

---

## 4. Key classes / functions (file:line index)

All paths under `refs/Root-My-Galaxy/app/src/main/java/dev/busung/s25uroot/` unless noted.

| Role | Symbol | Location |
|---|---|---|
| Device fingerprint snapshot | `DeviceSnapshot.current()`; `.firmware` | `DeviceSnapshot.kt:61-77`, `51-58`, `80` |
| Feed schema v3 parse | `SupportManifest.parse` (rejects `schemaVersion != 3`) | `SupportManifest.kt:114-158` |
| Match rules | `TargetProfile.matches/matchesFirmware/firmwareMatchRank` | `SupportManifest.kt:37-92` |
| Auto-selection / firmware 3-state | `PayloadRepository.selectTargetFor`, `effectiveFirmware` | `PayloadRepository.kt:239-244`, `267-273` |
| Feed fetch, commit pin, size gate | `loadTargets`, `resolveTargetFresh`, `downloadArtifact`, `open` | `PayloadRepository.kt:61-71`, `28-52`, `133-169`, `208-219` |
| Work-dir probe & bundled fallback | `ExploitStaging.resolve`, `stagingHealthy`, `bundledHelper/Payload` | `ExploitStaging.kt:76-105`, `41-44`, `57-68` |
| Heal `/data/local/tmp` labels | `healAfterRoot`, `healFileMarks`, `pushWhenStable` | `ExploitStaging.kt:119-126`, `139-167`, `174-194` |
| Boot receiver / retry ladder | `BootReceiver.onReceive`, `scheduleRetry`, `cancelRetryAlarms` | `BootReceiver.kt:36-112`, `115-151`, `160-179`, `197-202` |
| Boot pipeline | `RootOnBootService.onStartCommand`, `runRootOnBoot`, `runRootOnBootLocked` | `RootOnBootService.kt:42-116`, `121-184`, `186-685` |
| Focus gate | `ensureAppForeground` | `RootOnBootService.kt:687-707` |
| Wind-down | `batteryWindDown` | `RootOnBootService.kt:715-728` |
| HZIJ DirtyFrag chain | `DirtyFragRunner.run/stage/setupScript/drive/waitForRoot` | `DirtyFragRunner.kt:111-177`, `206-230`, `232-271`, `278-321`, `186-199` |
| HZIJ kernel module activation + zygote kill | `HzijModuleActivator.apply`, `runSu` | `HzijModuleActivator.kt:40-92`, `94-115` |
| JNI contract | `UniversalRoot.nativeRunAll` | `UniversalRoot.kt:85-95`; `cpp/native_probe.c` |
| ADB wire client | `LocalAdbClient.connect/shell/shellStreaming/push/writeRaw/read` | `LocalAdbClient.kt:69-135`, `215-268`, `285-354`, `359-431`, `488-513`, `515-538` |
| ADB key / TLS cert | `AdbKeyManager.loadOrGenerate/buildSslContext/encodeAdbPublicKey` | `AdbKeyManager.kt:57-76`, `78-125`, `136-155` |
| Wireless debugging | `AdbPairing.enableWirelessAdb`, `AdbMdns`, `AdbPairingClient.start` | `AdbPairing.kt:22-27`, `AdbMdns.kt:16-99`, `AdbPairingClient.kt:62-74` |
| Session facade | `WirelessAdbSession.open/push/runStreaming/readLog` | `WirelessAdbSession.kt:110-130`, `26-33`, `75-86`, `94-95` |
| Root liveness | `RootStatusProbe.isActive/isRootLiveThisBoot/storeBootReceipt`; `SuProbe.isActive` | `RootStatusProbe.kt:16-27`, `51-74`, `79-99`; `SuProbe.kt:28-67` |
| Manual install | `InstallViewModel.install/executeExploit/installKernelSu/applyModules` | `InstallViewModel.kt:213-283`, `338-421`, `423-475`, `482-504`, `520-619` |
| Manager update | `KsuManagerUpdater.ensureInstalled/httpGet` | `KsuManagerUpdater.kt:48-94`, `172-217` |
| App self-update | `AppUpdater.fetchLatestRelease/downloadApk/installApk` | `AppUpdater.kt:32-79`, `102-166`, `168-180` |
| History persistence | `InstallHistoryStore` (AtomicFile, quarantine) | `InstallHistory.kt:24-107` |
| Live log / progress IPC | `LiveLog`, `RootOnBootProgress` | `LiveLog.kt:16-59`, `RootOnBootProgress.kt:11-42` |
| Stall-aware wait | `ModuleWaitTracker.timedOut` | `ModuleWaitTracker.kt:18-43` |
| Prefs (DP/CE dual) | `AppPreferences` (`auto_root_boot`, `auto_apply_modules`, `adb_paired`, `boot_run_failed_token`, `boot_retry_count`) | `AppPreferences.kt:33-219` |
| Native probe | `NativeProbe.run`, `isKernelSuActive`; JNI C | `NativeProbe.kt:1-11`, `cpp/native_probe.c:117-288` |

---

## 5. Exploit delivery chains, step by step

### 5.1 Manual install (`MainActivity`/`InstallActivity` -> `InstallViewModel.install()`)

1. `InstallActivity.onCreate` keeps screen on, calls `consumeInstallRequest` once (UUID request id
   de-dupe, SharedPreferences `commit`) and fires `install(profileId)` (`InstallActivity.kt:70-86`;
   `AppPreferences.kt:184-192`).
2. If HZIJ device (`Build.DISPLAY`/`FINGERPRINT` contains HZIJ) -> `installHzij()` runs DirtyFrag
   directly and returns (`InstallViewModel.kt:227-230`, `290-319`).
3. `WirelessAdbSession.open(app)`: enable `adb_wifi_enabled=1` via `Settings.Global.putInt`
   (`AdbPairing.kt:22-27`), discover `_adb-tls-connect._tcp` port via `NsdManager` (checks address
   is local and port is bound; `AdbMdns.kt:37-92`), connect `127.0.0.1:<port>` and authenticate
   (`WirelessAdbSession.kt:110-130`). `adb.shell("id")` must contain `uid=` (`InstallViewModel.kt:235-239`).
4. `DeviceSnapshot.current()`; `repository.resolveTarget(snapshot[, profileId])` — fresh feed
   fetch (3 attempts, 3 s/6 s backoff), firmware-aware selection, hard gate on manual pick
   (`InstallViewModel.kt:242-252`; `PayloadRepository.kt:28-52`, `82-90`).
5. `repository.download(profile)`: commit-pinned URLs from `support/targets-v3.json`; each artifact
   streamed to `.part`, content-length + running-size + final-size equal to feed `size`, fsync,
   rename; local files chmod `0b100100100` = **0444** (read-only) (`PayloadRepository.kt:104-169`).
6. `ExploitStaging.resolve` probes `touch /data/local/tmp/.rmg-stage-probe && rm ... && echo STAGE_OK`;
   healthy -> `/data/local/tmp/cve-2026-43499-root`, `/data/local/tmp/f946b.so`,
   `/data/local/tmp/f946b.log`; broken -> app's `nativeLibraryDir/libcve43499{root,app}-<profile>.so`
   (falls back to generic names) and `/sdcard/rmg/<profile>-exploit.log` (`ExploitStaging.kt:36-105`).
7. Healthy path: `adb.push(payload, remotePayload, executable=true)` and push helper (payload repo
   `rootHelper` or bundled) — each `push` is raw sync SEND mode 0755 then `chmod 755`; broken path:
   `mkdir -p` log dir and `rm -f` stale log on device (`InstallViewModel.kt:349-366`).
8. Build env + command (`InstallViewModel.kt:370-379`):
   `EXPLOIT_ATTEMPTS=24 RMG_MANAGER_PACKAGE=dev.busung.s25uroot P0_ATTEMPT_TIMEOUT_SEC=45
   EXPLOIT_ATTEMPT_TIMEOUT_SEC=600 [SLIDE_SOURCE=…] [SLIDE_P0_OFFSET=0x…]
   $remoteHelper --run-payload $remotePayload $remoteHelper $remoteLog`.
   `SLIDE_P0_OFFSET` is a per-boot cached KASLR offset parsed from a previous log line matching
   `slide-kaslr-ok.*slide=([0-9a-f]{16})` (aligned 0x10000, <= 0x1f0000, keyed by `boot_id`)
   (`InstallViewModel.kt:690-711`, `818-826`).
9. `adb.runStreaming(exploitCmd)` keeps the `shell:` stream open (`LocalAdbClient.kt:285-354`,
   ulf 15 min overall / 5 min stall, `shouldStop`); output streamed into `LiveLog`-style UI log and
   `InstallHistory`. Source of truth is the marker **`exploit completed`**: if the stream ends
   without it (zygote kill drops ADB), the VM polls the on-device log via `adb.readLog` for up to
   `EXPLOIT_RECOVERY_MS = 300 s` at 10 s intervals (`InstallViewModel.kt:397-419`).
10. `installKernelSu`: heal work dir if fallback was used; push ksud under its feed artifact name +
    `.ksud-stage`; check `grep -i kernelsu /proc/modules`; if absent run `$helper --late-load`
    (same profile helper); `storeInstallReceipt()` (boot_id + verified, `commit`); best-effort
    `KsuManagerUpdater.ensureInstalled`; construct `AdbKeyManager` to ensure the key exists
    (`InstallViewModel.kt:423-475`).
11. Optional `applyModules()` -> `applyModulesViaAdb` (see 5.4).

### 5.2 Auto-root on boot (`BootReceiver` -> `RootOnBootService`)

1. `BootReceiver.onReceive` matches `BOOT_COMPLETED`, `LOCKED_BOOT_COMPLETED` (HZIJ only) or
   `ACTION_RETRY`; checks `autoRootOnBoot`; mirrors the flag to device-protected storage after
   unlock; requires `adbPaired` unless HZIJ; early-exits if `RootStatusProbe.isRootLiveThisBoot`
   (live probe OR per-boot receipt) unless HZIJ auto-apply still pending
   (`BootReceiver.kt:36-84`).
2. **Schedules retries first** (2, 5, 9 min via `setExactAndAllowWhileIdle` when
   `canScheduleExactAlarms`, else `setAlarmClock`), then guarded `startForegroundService`
   (`BootReceiver.kt:88-111`, `115-151`). `cancelRetryAlarms` defuses all rungs on success
   (`BootReceiver.kt:197-202`).
3. `RootOnBootService.onStartCommand`: `startForeground` first (`specialUse` type); rejects
   direct-boot start on non-HZIJ; `RUNNING.compareAndSet(false,true)` single-instance guard; clears
   `LiveLog`; coroutine runs `runRootOnBoot`, classifies TLS pairing-lost errors, sets
   `bootRunFailed` boot-scoped flag, updates `RootOnBootProgress`, posts inbox-style notification;
   `finally` resets `RUNNING` and stops foreground (`RootOnBootService.kt:42-116`).
4. `runRootOnBoot`: `FULL_WAKE_LOCK|ACQUIRE_CAUSES_WAKEUP` for 20 min, saves and sets
   `STAY_ON_WHILE_PLUGGED_IN` (AC|USB|WIRELESS), watchdog thread closes `activeSession` at
   20 min + 60 s; `finally` restores STAY_ON and releases wakelock (`RootOnBootService.kt:121-184`).
5. Already-live gate: `RootStatusProbe.isRootLiveThisBoot` -> reset retry count, maybe HZIJ
   auto-apply, return (`RootOnBootService.kt:225-232`).
6. Open `WirelessAdbSession.open`; wake display; `adb.shell("su -c id")`; if `uid=0` store receipt,
   cancel alarms, wind down, return quietly (`RootOnBootService.kt:271-302`).
7. Display-interactive gate: poll `PowerManager.isInteractive` 20 s, sending KEYCODE_WAKEUP and
   keyevent 82; abort with `check(interactive)` ("suspending SoC" guard) (`RootOnBootService.kt:309-328`).
8. `resolveTargetFresh(DeviceSnapshot.current())`; `cacheComplete()` compares cached file lengths to
   live feed sizes (exploit, rootHelper, ksud by artifact name or legacy `ksud-s25u-kdp`); re-download
   if mismatch; abort if any missing/mismatched (`RootOnBootService.kt:331-372`).
9. `ExploitStaging.resolve`; healthy path pushes exploit + helper + ksud (`.ksud-stage` deliberately
   not pushed); broken path only creates log dir + removes stale SD log (`RootOnBootService.kt:380-401`).
10. Focus gate `ensureAppForeground`: 3 attempts of wake/swipe/dismiss-keyguard/`am start -W -n
    dev.busung.s25uroot/.MainActivity --activity-clear-top` (hard-coded package) and checks own
    process importance or `dumpsys mResumedActivity`; on failure closes session and
    `BootReceiver.scheduleRetry(90 s)` (`RootOnBootService.kt:408-417`, `687-707`).
11. Exploit command (`RootOnBootService.kt:424-463`):
    `RMG_SELF_UPDATE=0 RMG_KSNITCH_REPEAT=64 RMG_KSNITCH_AVERAGE=4
    RMG_MANAGER_PACKAGE=dev.busung.s25uroot RMG_FIRMWARE=<firmware> SLIDE_SOURCE=tracefs
    RMG_PIN_GATE_WAIT_SEC=180 EXPLOIT_ATTEMPTS=3 P0_ATTEMPT_TIMEOUT_SEC=115
    EXPLOIT_ATTEMPT_TIMEOUT_SEC=600 $remoteHelper --run-payload $remoteExploit $remoteHelper $remoteLog`.
12. `adb.runStreaming(exploitCmd, shouldStop={exploitDone})`; sets `exploitDone` on substring
    `exploit completed`; feeds new bytes into `LiveLog` and notification; catches stream exceptions.
    If not done: close session, reconnect every 10 s up to 300 s and check `adb.readLog(remoteLog)`
    for the marker (`RootOnBootService.kt:468-528`).
13. Not done -> `bootRetryCount+1`; if <= `MAX_BOOT_RETRIES` (6): `adb.shell("sync; sleep 2; reboot")`,
    sleep 20 s, return (full device reboot); else throw (`RootOnBootService.kt:529-550`). Success
    resets the counter (551).
14. Late-load: if fallback staging was used, heal/push ksud then `adb.shell("$remoteHelper --late-load")`
    must exit 0 (`RootOnBootService.kt:553-569`).
15. `KsuManagerUpdater.ensureInstalled(adb, this)` best-effort (5.4/6.7).
16. Module-activation wait loop (`RootOnBootService.kt:599-662`): reads
    `/data/local/tmp/.cve43499-modules-done`, `boot_id`, `stat -c '%Y:%s' ksu-keeper.log`; `done`
    starting with current `boot_id` = success; fallback `RootStatusProbe.isActive()` after 120 s
    grace; `ModuleWaitTracker.timedOut` (600 s absolute / 180 s stall on unchanged signature);
    reconnects session on transport failure (>= 30 s gap). Then `cancelRetryAlarms`,
    `storeBootReceipt`, `batteryWindDown` (sleep display if unattended, `adb_wifi_enabled 0`,
    `setprop service.adb.tls.port ""`, close), `check(applied)`, `healFileMarks` best-effort.
    `finally`: close session (`RootOnBootService.kt:663-684`).

### 5.3 HZIJ DirtyFrag branch (Android 17, kernel 5.15.194 only; not for juniper)

- `DirtyFragRunner.isHzijDevice()` = `Build.DISPLAY` contains `HZIJ` or fingerprint contains
  `F946BXXU7HZIJ` (`DirtyFragRunner.kt:72-74`).
- `/dev/df` armed marker: if present and root live -> AlreadyActive; if not live, one retry per
  boot allowed (`consumeArmedRetry`, DP SharedPreferences keyed by boot_id), else Failed
  (`DirtyFragRunner.kt:77-97`, `131-139`).
- `stage()` copies `assets/ksud-hzij` to `/data/user_de/0/dev.busung.s25uroot/ksud` and writes
  `.../s` setup script (paths are compiled into the patched `libdfroot.so` and asserted)
  (`DirtyFragRunner.kt:206-230`; `DAEMON_PATH` 43-44). The script copies to
  `/data/local/tmp/.ksud-stage`, chmod 0755, `cmp -s`, and `exec`s
  `late-load --allow-shell --package-name me.weishu.kernelsu`; log to `/data/local/tmp/dfroot-ksud.log`
  (`DirtyFragRunner.kt:232-271`).
- `drive()`: `IpSecManager.openUdpEncapsulationSocket()`, SPI on 127.0.0.1, random AES-CBC/HMAC-SHA256
  keys, `IpSecTransform.Builder` transport mode -> `UniversalRoot.nativeRunAll(...)` (JNI to
  `libdfroot.so`); closes transform/spi/socket in `finally` (`DirtyFragRunner.kt:278-321`).
- Success is only accepted on live `SuProbe.isActive()` (`su -c id` contains `uid=0`, 3 s timeout,
  polled 2 s up to 60 s) — not on the native return code (code 2 is the normal "daemon became UMH"
  shape) nor `/dev/df` (`DirtyFragRunner.kt:161-199`).
- `HzijModuleActivator.apply`: `su -c` runs `ksud post-fs-data`, `services`, `boot-completed`
  (30 s timeout each, log `/data/local/tmp/rmg-hzij-modules.log`); marks applied boot_id; schedules
  `setsid sh -c 'sleep 2; kill -9 $(pidof zygote64) $(pidof zygote)'` ("soft reboot" = zygote kill)
  (`HzijModuleActivator.kt:54-92`).

### 5.4 Manual module activation / "soft reboot" (`applyModules`, `applyModulesViaAdb`)

- Single-reboot contract: if native done-marker is fresh for this boot and `force=false`, just heal
  file marks and return — avoids a second zygote kill (`InstallViewModel.kt:520-535`).
- Otherwise poll `su -c id` up to 6 x 10 s ("su settle"); then run `setsid sh -c "timeout 30
  /data/adb/ksud post-fs-data > … & echo pfd_bg"` (sleep 12 s), `services` (sleep 5 s),
  `boot-completed` (sleep 3 s), then `for p in $(pidof zygote64) $(pidof zygote); do kill -9 $p; done;
  echo zygote-killed`; session drop after the kill is treated as expected, never FAILED
  (`InstallViewModel.kt:543-589`).
- Fallback if `su` absent: `$helper --apply-modules` (daemon path, permissive only); transport drop
  after zygote kill -> neutral report (`InstallViewModel.kt:592-619`).
- "Soft reboot" is always **kill zygote**, not a kernel/device reboot; kernel and root persist.

---

## 6. Subsystem details

### 6.1 Device detection & target selection

- `DeviceSnapshot.current()`: `Build.MANUFACTURER/MODEL/DEVICE/DISPLAY/FINGERPRINT/VERSION.RELEASE/
  SDK_INT`, `Os.uname()` (release/version/machine), `SUPPORTED_ABIS[0]`, page size (`DeviceSnapshot.kt:61-77`).
- `kernelVersion` = leading digits/dots of `uname.release` (`DeviceSnapshot.kt:21-22`), e.g.
  `5.15.189-android13-8-…` -> `5.15.189`.
- `firmware` = `fingerprint.split('/')[4].substringBefore(':').trim().uppercase()` and must be
  alphanumeric, else null; index 4 is the `build:user` segment (not the last segment
  `user/release-keys`) (`DeviceSnapshot.kt:51-58`, `80`; test `TargetProfileTest.kt:46-68`).
- `TargetProfile`: `models` / `kernelVersions` non-empty; `matches = model (ci) && kernelVersion in
  set && matchesFirmware` (`SupportManifest.kt:11-70`).
- Firmware pin is three-state: absent/empty -> no opinion (pass, rank 0); null device firmware ->
  pass; listed -> hard reject (`SupportManifest.kt:55-59`); single listed firmware = PIN_EXACT (2),
  multi = PIN_ALLOWED (1); unknown = 0 (`84-92`).
- `effectiveFirmware`: the device firmware only counts if *some* feed entry claims it; unclaimed
  builds resolve to null so the gate stays inert (`PayloadRepository.kt:267-273`).
- Selection: `filter(matches)` then `maxByOrNull(firmwareMatchRank)` — ties keep feed order
  (`PayloadRepository.kt:239-244`). Manual pick from the target sheet re-runs `profile.matches(...)`
  on the snapshot, so a wrong-firmware row cannot be staged (`PayloadRepository.kt:82-90`).
- Compatibility warnings in UI: Device / KernelVersion (overridable) / Firmware (not overridable)
  (`MainActivity.kt:310-321`).

### 6.2 Payload fetch, integrity, cache, staging

- Feed location is **commit-pinned**: `GET https://api.github.com/repos/HyperRamzey/Root-My-Galaxy-Payloads/git/ref/heads/main`
  -> `object.sha` (must match `[0-9a-f]{40}`); manifest fetched from
  `https://raw.githubusercontent.com/HyperRamzey/Root-My-Galaxy-Payloads/<sha>/support/targets-v3.json`
  (max 1 MiB); artifact URLs in the manifest must start with `.../main/` and are rewritten to the
  same `<sha>` (`PayloadRepository.kt:61-71`, `171-187`, `275-283`).
- `open()`: 15 s connect / 60 s read, `instanceFollowRedirects = false`, HTTP 200 required, UA
  `S25URoot/<version>` (`PayloadRepository.kt:208-219`).
- Integrity: size only (`contentLengthLong == -1 || == feed.size`; running total <= size; final
  total == size) + fsync + `.part` rename (`PayloadRepository.kt:133-169`). **No hash/signature**
  on payloads or manifest; trust rests on HTTPS + the payloads repo + GitHub API.
- Cache: `filesDir/payloads/<profileId>/cve-2026-43499-app.so`, `cve-2026-43499-root`,
  `ksud-*`; `filesDir/payloads/targets-cache.json` is diagnostics-only — never used for staging
  decisions (comment: stale ksud + fresh exploit crashed KernelSU) (`PayloadRepository.kt:20-27`,
  `92-102`; `RootOnBootService.kt:345-372`).
- Local staged files are chmod **0444** (`0b100100100`); remote mode comes from ADB push (0755)
  (`PayloadRepository.kt:118-119`, `127`; `LocalAdbClient.kt:359` default `0b111101101`; `WirelessAdbSession.kt:26-33`).
- `ExploitStaging` fallback exists because anti-log addons wipe `/data/local/tmp` and relabel it
  `system_data_file`; bundled jniLibs (`apk_data_file`) are shell-executable (`ExploitStaging.kt:6-21`).
- `healAfterRoot` / `healFileMarks`: `su -c 'mkdir -p /data/local/tmp; chown 2000:2000; chmod 0771;
  restorecon -RF /data/local /data/local/tmp || chcon -R u:object_r:shell_data_file:s0 …'` then
  per-entry `ls -Z` straggler fix (`ExploitStaging.kt:119-167`). `pushWhenStable`: up to 6 attempts,
  5 s sleep, re-heal between pushes (`174-194`).

### 6.3 Execution — shell command builders (complete inventory)

| Purpose | Exact command | Location |
|---|---|---|
| work-dir probe | `touch /data/local/tmp/.rmg-stage-probe 2>/dev/null && rm -f … && echo STAGE_OK` | `ExploitStaging.kt:36-38` |
| log dir | `mkdir -p /sdcard/rmg` | `ExploitStaging.kt:108-110` |
| heal work dir | `su -c 'mkdir -p /data/local/tmp; chown 2000:2000 /data/local/tmp; chmod 0771 /data/local/tmp; restorecon -RF /data/local /data/local/tmp || chcon -R u:object_r:shell_data_file:s0 /data/local /data/local/tmp'` | `ExploitStaging.kt:120-123`, `142-143` |
| straggler listing/fix | `ls -Z /data/local/tmp`; `su -c 'chcon u:object_r:shell_data_file:s0 "/data/local/tmp/<name>"'` | `ExploitStaging.kt:146-165` |
| boot: wake / unlock / foreground | `input keyevent KEYCODE_WAKEUP`; `input keyevent 82`; `input swipe 500 2000 500 600 300`; `wm dismiss-keyguard`; `am start -W -n dev.busung.s25uroot/.MainActivity --activity-clear-top`; `dumpsys activity activities \| grep -m1 mResumedActivity` | `RootOnBootService.kt:283,321-322,689-701` |
| boot: already-root probe | `su -c id` | `RootOnBootService.kt:293` |
| boot: stale log | `rm -f '<remoteLog>'` | `RootOnBootService.kt:400` |
| boot: exploit launch | `<env…> $remoteHelper --run-payload $remoteExploit $remoteHelper $remoteLog` | `RootOnBootService.kt:424-463` |
| boot: retry reboot | `sync; sleep 2; reboot` | `RootOnBootService.kt:541` |
| boot: late-load | `$remoteHelper --late-load` | `RootOnBootService.kt:568` |
| boot: module wait probes | `cat /data/local/tmp/.cve43499-modules-done 2>/dev/null`; `cat /proc/sys/kernel/random/boot_id 2>/dev/null`; `stat -c '%Y:%s' /data/local/tmp/ksu-keeper.log 2>/dev/null` | `RootOnBootService.kt:625-633` |
| wind-down | `input keyevent KEYCODE_SLEEP`; `settings put global adb_wifi_enabled 0`; `setprop service.adb.tls.port ""` | `RootOnBootService.kt:723-726` |
| manual: exploit launch | `<env…> $remoteHelper --run-payload $remotePayload $remoteHelper $remoteLog` | `InstallViewModel.kt:370-379` |
| manual: ksu check / helper test | `grep -i kernelsu /proc/modules 2>/dev/null`; `test -x '<path>' && echo RMG_HELPER_OK` | `InstallViewModel.kt:441,449` |
| manual: late-load | `$lateLoadHelper --late-load` | `InstallViewModel.kt:455` |
| manual: ksud stages (detached) | `su -c 'setsid sh -c "timeout 30 /data/adb/ksud post-fs-data > /data/local/tmp/ksud-pfd.log 2>&1 < /dev/null" & echo pfd_bg'` (+ `services`, `boot-completed`) | `InstallViewModel.kt:567-571` |
| manual: zygote kill | `su -c 'for p in $(pidof zygote64) $(pidof zygote); do kill -9 $p 2>/dev/null; done; echo zygote-killed'` | `InstallViewModel.kt:575` |
| manual: daemon apply-modules | `$helper --apply-modules` | `InstallViewModel.kt:599` |
| su settle probe | `su -c id 2>&1` | `InstallViewModel.kt:545` |
| manager version/install | `su -c 'pm path me.weishu.kernelsu 2>/dev/null'`; `su -c 'dumpsys package … \| grep -m1 versionCode'`; `su -c 'pm install -r /data/local/tmp/.rmg-mgr.apk > /data/local/tmp/.rmg-install.log 2>&1; exit $?'` | `KsuManagerUpdater.kt:72-104` |
| legacy cleanup | `su -c 'rm -f /data/adb/.rmg/ksumgr'` | `KsuManagerUpdater.kt:34,112` |
| HZIJ ksud stages + zygote | `/system/bin/timeout 30 /data/adb/ksud post-fs-data\|services\|boot-completed`; `setsid /system/bin/sh -c 'sleep 2; pids="$(pidof zygote64) $(pidof zygote)"; [ -n "$pids" ] && kill -9 $pids 2>/dev/null' &` | `HzijModuleActivator.kt:54-84` |
| HZIJ setup script (root side) | stage copy, `cmp`, `exec "$S" late-load --allow-shell --package-name me.weishu.kernelsu` | `DirtyFragRunner.kt:232-271` |
| su probes | `su -c id` (ProcessBuilder, 3 s waitFor before reading) | `SuProbe.kt:32-54` |
| ADB shell wrapper | `sh -c '<cmd with '\'' escapes>; echo __ADB_EXIT__=$?'` | `LocalAdbClient.kt:223` |
| ADB push | sync `SEND "<path>,493"`, 64 KiB `DATA`, `DONE` | `LocalAdbClient.kt:369-394` |
| dead/legacy | `$helperPath -c "<escaped>"` via `shellAsRoot` (never called; helper path `/data/local/tmp/ksu-helper`) | `WirelessAdbSession.kt:51-61,103` |

### 6.4 How temporary root is achieved and kept

- **Achieved** entirely by the payloads (`--run-payload` dlopens `libcve43499app*.so`, which exploits
  CVE-2026-43499 and uses UMH to start `/data/local/tmp/cve-2026-43499-root --umh <uid>`), producing
  the su daemon on `/data/local/tmp/temp_su.sock` (payload-side, see round-1 reviews). The app is
  only the delivery/transport/orchestration layer.
- **Kept** by late-loading **KernelSU** (GKI 5.15 LKM via `ksud --late-load`, Samsung KDP/RKP/DEFEX
  patched); the native supervisor/keeper then applies modules and writes
  `/data/local/tmp/.cve43499-modules-done` (`<boot_id> <uptime>`). The app waits for that marker
  instead of driving ksud/zygote itself on the boot path (`RootOnBootService.kt:587-662`).
- **Liveness**: `RootStatusProbe.isActive()` = native `/sys/module/kernelsu` or `/proc/modules`
  (via `native_probe.c:254-288`) OR `SuProbe.isActive()` (`su -c id` -> `uid=0`, 3 s timeout,
  weak `contains("uid=0")` check); positives cached in `lastResult`; negative results not cached
  (`RootStatusProbe.kt:16-27`; `SuProbe.kt:28-67`).
- **Boot-scoped receipt**: `install_receipt` prefs (`kernel_boot_id`, `verified`) written both to
  device-protected and credential-protected storage; `isRootLiveThisBoot` checks live probe first,
  then the receipt matching `/proc/sys/kernel/random/boot_id`; `bootRunFailed` token suppresses
  "root active" banner for the rest of a failed boot (`RootStatusProbe.kt:51-99`;
  `AppPreferences.kt:158-174`; `InstallViewModel.kt:71-84`).
- **Reboot**: after a device reboot root is gone; on failure the boot pipeline itself reboots
  (`sync; sleep 2; reboot`) up to `MAX_BOOT_RETRIES = 6` consecutive boots (`boot_retry_count` reset
  on success) (`RootOnBootService.kt:529-551`).
- **Soft reboot**: only `kill -9 zygote/zygote64`; kernel + KernelSU persist
  (`InstallViewModel.kt:575`; `HzijModuleActivator.kt:80-84`).

### 6.5 IPC and state

- In-process only: `LiveLog` (`MutableStateFlow<List<String>>`, 100 entries, ANSI strip, 5 lines in
  the notification inbox; `LiveLog.kt:16-59`), `RootOnBootProgress`
  (`Idle/Running(stage,lastLine,elapsedMs,etaMs)/Done`; `EXPLOIT_ETA_MS = 300 s`;
  `RootOnBootProgress.kt:11-42`), `InstallViewModel.state/history/targetCatalog`
  (StateFlow, `InstallViewModel.kt:50-65`).
- No Binder services, no ContentProvider, no broadcasts except `BootReceiver` actions
  (`dev.busung.s25uroot.action.AUTO_ROOT_RETRY`), no exported components except launcher activity.
  Foreground notification (channel `root_on_boot`, priority low, InboxStyle) is the only
  cross-process status surface. `FileProvider` only serves `cache/updates/update.apk` to the package
  installer (`AppUpdater.kt:168-180`).
- Persistent state: SharedPreferences (`appearance`, `install_receipt`, `p0_cache`, `dirtyfrag_retry`,
  `hzij_modules`, `spoofed_manager` cleaned; DP/CE split via `UserManager.isUserUnlocked`,
  `AppPreferences.kt:33-219`); `filesDir/install-history/<uuid>.json` written with `AtomicFile` +
  fsync, corrupt files renamed `.corrupt` and skipped (`InstallHistory.kt:24-107`).

### 6.6 On-device file layout

```
/data/local/tmp/
  cve-2026-43499-root            staged helper (sync push, 0755)
  f946b.so                       staged exploit payload (0755)
  ksud-<profileId>               staged KernelSU loader
  .ksud-stage                    copy used by late-load
  f946b.log  |  /sdcard/rmg/<profileId>-exploit.log   exploit log (fallback path)
  temp_su.sock, temp_su.creds    payload su daemon + creds sentinel (payload-owned)
  .cve43499-modules-done         "<boot_id> <uptime>" module-apply done marker
  ksu-keeper.log                 keeper progress (mtime:size used as stall signal)
  rmg-hzij-modules.log, dfroot-ksud.log, ksud-pfd/svc/bc.log
  .rmg-mgr.apk, .rmg-install.log temporary manager APK + install log
/data/user_de/0/dev.busung.s25uroot/{ksud,s}  HZIJ staged daemon + setup script
/data/adb/.rmg/ksumgr            legacy (removed best-effort)
/data/adb/ksud                   installed by late-load (payload side)
app filesDir/payloads/<profileId>/{cve-2026-43499-app.so (0444), cve-2026-43499-root, ksud-*}
app filesDir/payloads/targets-cache.json   diagnostics only
app filesDir/install-history/<uuid>.json   AtomicFile history logs
app filesDir/adb_keys/{adb_private.der,adb_public.der}
app cacheDir/updates/update.apk
```

### 6.7 Update logic

- **App self-update** (`AppUpdater.kt`): `GET https://api.github.com/repos/HyperRamzey/Root-My-Galaxy/releases/latest`
  (10 s timeouts, UA `RootMyGalaxy/<ver>`), picks first `.apk` asset, reads `size` and GitHub
  `digest: sha256:…`; numeric X.Y.Z comparison; download to `cacheDir/updates/update.apk` with
  size + SHA-256 gate (deletes on mismatch); install via `ACTION_VIEW` + FileProvider
  (`AppUpdater.kt:32-180`). User taps; no silent install.
- **KernelSU manager** (`KsuManagerUpdater.kt`): `GET https://api.github.com/repos/tiann/KernelSU/releases/latest`,
  picks `.apk`, parses versionCode from `KernelSU_v<ver>_<code>-release.apk`; manual redirects
  limited to `github.com`, `objects.githubusercontent.com`, `release-assets.githubusercontent.com`,
  `raw.githubusercontent.com` (5 hops); max 64 KiB JSON / 128 MiB APK; pushes to
  `/data/local/tmp/.rmg-mgr.apk`, `su -c 'pm install -r …'`, verifies `pm path` + versionCode,
  cleans up in `finally` (`KsuManagerUpdater.kt:48-217`). **No APK signature or hash check** before
  `pm install` (HTTPS + host allowlist only); `pm install -r` enforces update-signature match if a
  manager already exists.
- **Payloads**: no auto-update in app; every boot/install fetches the live commit-pinned feed and
  compares cached file sizes against the live manifest; mismatch -> re-download; feed failure ->
  abort (never stale cache) (`PayloadRepository.kt:28-52`, `RootOnBootService.kt:331-372`).
  The helper itself has an env-gated `RMG_SELF_UPDATE` path (payload side) but the app always sets
  `RMG_SELF_UPDATE=0` on boot (`RootOnBootService.kt:428`).

### 6.8 Network endpoints (complete)

| Endpoint | Method / use | Where |
|---|---|---|
| `https://api.github.com/repos/HyperRamzey/Root-My-Galaxy-Payloads/git/ref/heads/main` | GET commit SHA | `PayloadRepository.kt:275-276` |
| `https://raw.githubusercontent.com/HyperRamzey/Root-My-Galaxy-Payloads/<sha>/support/targets-v3.json` | GET manifest | `PayloadRepository.kt:63,277-280` |
| `https://raw.githubusercontent.com/HyperRamzey/Root-My-Galaxy-Payloads/<sha>/…` | GET exploit / helper / ksud | `PayloadRepository.kt:66-70,184-187` |
| `https://api.github.com/repos/HyperRamzey/Root-My-Galaxy/releases/latest` | GET app update JSON | `AppUpdater.kt:29-34` |
| release asset `browser_download_url` + `https://github.com/HyperRamzey/Root-My-Galaxy/releases/latest` | GET APK / open page | `AppUpdater.kt:50-65,182-184` |
| `https://api.github.com/repos/tiann/KernelSU/releases/latest` | GET manager release | `KsuManagerUpdater.kt:25-26` |
| GitHub release assets (→ allowed GitHub CDN hosts) | GET manager APK | `KsuManagerUpdater.kt:160-217` |
| `https://kernelsu.org/`, `https://github.com/tiann/KernelSU/releases/download/v3.2.5/KernelSU_v3.2.5_32525-release.apk` | UI links only | `MainActivity.kt:337-340` |
| local `127.0.0.1:<mDNS port>` | ADB wire protocol (TLS / legacy RSA) | `WirelessAdbSession.kt:110-130` |

### 6.9 Telemetry

None. No analytics/crash SDK, no `INTERNET` uploads other than GETs above; logging is local
`android.util.Log` and the in-app `LiveLog`/`InstallHistory` JSON. `native_probe.c` collects local
device facts only (uid/SELinux ctx, tracefs/ashmem/slabinfo/pagemap/perf_event_open/bpf/tee
openability, KASLR timing samples) and returns them to the app (`native_probe.c:117-252`).

### 6.10 Safety / rollback / cleanup / retry budgets

- Integrity: commit-pinned feed; no redirects; HTTP 200 only; exact byte-size checks; `.part` +
  fsync + rename; cache never trusted on feed failure; local payload chmod 0444.
- Single-flight: `RootOnBootService.RUNNING` AtomicBoolean set after `startForeground`;
  `InstallViewModel.installJob`/`install()` guard against concurrent installs and against
  re-install when `Installed`; `InstallActivity` BackHandler swallows back while busy.
- Timeouts everywhere: ADB connect 10 s, handshake read 120 s, idle 120 s, write 30 s,
  `shellStreaming` 15 min / stall 5 min, watchdog 20 min + 60 s, `SuProbe` 3 s, `runSu` 110 s/5 s,
  feed 15 s/60 s, update 10-15 s/30-120 s.
- Rollback/restore: `STAY_ON_WHILE_PLUGGED_IN` saved and restored in `finally`; wakelock released;
  `adb_wifi_enabled` switched off and `service.adb.tls.port` cleared on success
  (`RootOnBootService.kt:142-183`, `715-728`).
- Stale-state hygiene: stale exploit log deleted before fallback run; boot-scoped receipts and
  `boot_run_failed_token`; retry counters reset on success; `dirtyfrag_retry` budget per boot;
  HZIJ `applied_boot_id` marker before zygote kill; corrupt history files quarantined; legacy
  spoofed-manager artifacts removed; `healFileMarks` after apply.
- Retry budgets: boot alarm ladder 3 rungs (2/5/9 min) re-armed only on BOOT_COMPLETED;
  exploit reboot retries <= 6 boots; focus-gate abort schedules one 90 s retry; module wait
  600 s absolute / 180 s stall; DirtyFrag armed retry <= 1 per boot; pairing-lost clears
  `adb_paired` so the gate stops silently skipping and shows a re-pair prompt.
- Cleanup gaps: staged `/data/local/tmp/{f946b.so,cve-2026-43499-root,ksud-*}` are not removed
  after success; `restorecon -RF /data/local /data/local/tmp` and `chcon -R` touch the whole
  `/data/local` tree, not just `/data/local/tmp` (`ExploitStaging.kt:120-123`, `142-143`) — broader
  than needed; `chcon -R` would relabel unrelated entries under `/data/local` if any exist.

### 6.11 Error paths (notable)

- **Pairing lost**: TLS 1.3 `certificate_unknown` arrives as a plain `SSLException` on the first read
  after handshake; `isPairingLostError` walks the cause chain (max 8) for `SSLV3_ALERT_CERTIFICATE_UNKNOWN|
  certificate_unknown|certificate unknown`; wrapped as `IOException("ADB_PAIRING_LOST: …")`;
  boot service and VM clear `adbPaired` and show re-pair text (`LocalAdbClient.kt:614-627`;
  `RootOnBootService.kt:76-98`; `InstallViewModel.kt:663-671`).
- **Stream dropped after success**: both boot and install flows re-read the on-device log via a
  fresh session/poll for up to 300 s before declaring failure (zygote kill makes ADB vanish).
- **Stale ADB queue desync**: `drainStaleMessages` (150 ms poll) before every new stream; stray
  `A_OKAY` ignored; `pendingMessage` slot replays a WRTE consumed while hunting for OKAY
  (`LocalAdbClient.kt:182-199`, `241-244`, `396-428`, `433-453`).
- **Frame sanity**: `read()` requires `magic == !command` and `0 <= len <= 256 KiB` before
  allocation (`LocalAdbClient.kt:530-531`).
- **Write wedge**: every ADB write runs on a single-thread executor with 30 s hard deadline; on
  timeout both sockets are closed (`LocalAdbClient.kt:488-513`).
- **Root live but manager unregistered**: `isManagerUnregistered` + `showUnregisteredBanner`
  (DENIED or this-boot receipt) or fresh native done-marker (`InstallViewModel.kt:101-166`, `782-792`).
- **Boot-start denied / alarm**: direct FGS start wrapped in `runCatching`; retries scheduled before
  start; denied retry reschedules next rung (`BootReceiver.kt:86-111`).
- **Module wait reconnect**: errors in the probe round are swallowed; reconnect throttled to 30 s
  (`RootOnBootService.kt:608-641`).

### 6.12 Defects / risks found in the app (new in this round)

1. **Hard-coded package in focus gate**: `am start -W -n dev.busung.s25uroot/.MainActivity` ignores
   `packageName`/`BuildConfig.APPLICATION_ID` (`RootOnBootService.kt:694`). Any fork/rename breaks
   the foreground gate silently (it would always report "not foregrounded").
2. **Broad relabel**: `restorecon -RF /data/local /data/local/tmp` and `chcon -R … /data/local …`
   (`ExploitStaging.kt:120-123`, `142-143`) — relabels the entire `/data/local` tree.
3. **Dead code**: `WirelessAdbSession.shellAsRoot` + `DEFAULT_HELPER_PATH =
   "/data/local/tmp/ksu-helper"` (`WirelessAdbSession.kt:51-61,103`) — never called and references
   a helper path the current payload flow does not stage; `nativeRunAll` doc block mentions a
   `UniversalRootRun.chooseKoTarget` that does not exist.
4. **No signature/hash on payloads or manager APK**: payload authenticity = HTTPS + mutable
   `main` ref resolved over the same HTTPS; manager APK = HTTPS + host allowlist only
   (`PayloadRepository.kt:133-219`; `KsuManagerUpdater.kt:160-217`). App self-update is better
   (GitHub digest SHA-256).
5. **Weak `su` success check**: `output.contains("uid=0")` matches `uid=0` inside e.g.
   `uid=0(root)` or any line containing the substring (`SuProbe.kt:51`).
6. **Native probe KASLR scan** targets fixed base `0xffffffc080000000` (`native_probe.c:99-114`) —
   Samsung/5.15 specific, informational only.
7. **HZIJ app-id coupling**: `DirtyFragRunner` asserts `DAEMON_PATH`/`MODULE_SCRIPT_PATH` under
   `/data/user_de/0/dev.busung.s25uroot/` (`DirtyFragRunner.kt:43-44`, `213-218`); the patched
   `libdfroot.so` and the asset must be rebuilt for any other applicationId.
8. **Committed signing keystore + passwords** (`app/build.gradle.kts:29-55`, already noted in
   `11_rmg_repos.md`).
9. **`enableAppForeground` sends input events** (swipe 500 2000 → 500 600) on every boot attempt —
   on a locked device with PIN this is a no-op; on an unlocked device it scrolls the launcher.
   Deliberate, but worth knowing.
10. **`AppPreferences.autoRootOnBoot` DP/CE dual storage**: if the user toggles while locked (not
    possible) or an upgrade lands with CE only, the mirror runs on `BOOT_COMPLETED` and
    `MainActivity.onCreate` only (`AppPreferences.kt:94-143`; `BootReceiver.kt:50-55`).

---

## 7. Reuse / adaptation for Vsmart Joy 4 (SM6125, arm64, 4.14.117, `juniper_root` v3)

Our state: `root\exploit\vsmart_kgsl_root.c` (v3, 2074 lines) -> KGSL UAF -> task_struct reclaim ->
PTE alias window -> linear-map calibration -> in-place cred patch (keeps `session_keyring`) ->
uid-0 daemon on abstract `@juniper_rootd` (`u:r:shell:s0`, SELinux permissive) -> `juniper_root su
-c` client; RAM-only, lost on reboot; verified 2026-12-20 (`TEMP_ROOT_v3_NOTES.md`). Note the
daemon died once while the phone was not rebooted (`debug_state.md` 15:20) — a liveness/re-arm gap.

### 7.1 Immediately portable design elements (and how they map)

| RMG app piece | What to take for juniper | Notes |
|---|---|---|
| `BootReceiver` + alarm ladder (`BootReceiver.kt:36-202`) | API 29 auto re-root: `BOOT_COMPLETED` -> FGS -> run bundled `libjuniper_root.so`; schedule retries before direct start; `setAlarmClock` works unrestricted on API 29 | Drop `directBootAware`/`LOCKED_BOOT_COMPLETED`, `SCHEDULE_EXACT_ALARM`/`USE_EXACT_ALARM`, `specialUse` FGS type (round-1 digest §4 already lists these) |
| `RootOnBootService` single-instance + watchdog + wakelock (`42-116`, `121-184`) | `AtomicBoolean RUNNING`, `PARTIAL_WAKE_LOCK`, scheduled watchdog that kills/closes the exploit child at a hard deadline, restore in `finally` | `FULL_WAKE_LOCK`/`STAY_ON_WHILE_PLUGGED_IN` is Samsung core_ctl-specific; optional on SM6125 |
| `ExploitStaging` (`36-105`) | App cannot write `/data/local/tmp` while enforcing (CIL 19640), so Design A must execute from `nativeLibraryDir` — same bundled-lib fallback; probe log path writability and fall back to app `filesDir` for logs | The exploit's own diag/creds writes to `/data/local/tmp` succeed after permissive (as v3 does) |
| Stream + log-as-source-of-truth (`RootOnBootService.kt:468-528`; `InstallViewModel.kt:388-419`) | Treat `ROOT_OK`/`ROOT_DAEMON_DETACHED` stdout + `/data/local/tmp/juniper_root.creds` (boot_id) as truth; recover by re-reading the sentinel/diag file if the stream dies | v3 already writes creds sentinel with `boot_id` |
| `RootStatusProbe` receipts (`51-99`) | "root live this boot" = live `juniper_root su --ping` (uid 0) AND sentinel `boot_id == /proc/sys/kernel/random/boot_id`; receipt only as a short-lived fallback | Aligns with digest R4 ("fresh creds AND live socket") |
| `InstallHistory` (`InstallHistory.kt:24-107`) | Per-run JSON log with `boot_id` + result + full exploit log, AtomicFile + fsync, quarantine corrupt | Great for the "daemon died / re-run" forensic loop |
| `LiveLog` / `RootOnBootProgress` (`LiveLog.kt`, `RootOnBootProgress.kt`) | Single StateFlow timeline shared by FGS notification (InboxStyle) and UI; stage names + ETA | Small, dependency-free |
| `ModuleWaitTracker` (`ModuleWaitTracker.kt`) | Stall-aware deadline (progress signal = mtime:size of exploit diag log) for long KGSL/reclaim waits | For us: watch `juniper_root_diag.log` growth |
| `SuProbe` timeout shape (`SuProbe.kt:32-54`) | `waitFor(3 s)` *before* draining stdout, `destroyForcibly`, close stream | Avoids blocking `readText()` on a hung su |
| `healFileMarks` (`ExploitStaging.kt:139-167`) | After root, if `/data/local/tmp/juniper_root.creds`/diag are unreadable by shell, `chcon u:object_r:shell_data_file:s0` them | Our daemon runs in `shell` SID so labels should already be right — verify with `ls -Z` |
| `ModuleWaitTracker`/retry budget (`RootOnBootService.kt:534-550`) | Cap consecutive failed auto-root boots (e.g. 6), reset on success, surface failure in notification | Avoid reboot loops |

### 7.2 Concrete ideas to improve our temp root / UX

1. **App-side health monitor + auto re-arm (addresses the 15:20 daemon death).** A small API-29
   app (Design A: bundled `libjuniper_root.so`, 3 patches from round 1) with a periodic
   `su --ping` probe (e.g. every 60 s while charging / on `USER_PRESENT`, or a JobScheduler job)
   can re-run the exploit binary when the daemon is gone. `juniper_root` is idempotent
   (`ROOT_DAEMON_ALREADY_RUNNING`) and the race wins attempt 1 on fresh boots; re-running is the
   same 2-line recovery we currently do over adb. Store each attempt in an `InstallHistory`-style
   JSON keyed by `boot_id`.
2. **Daemon hardening for "kept alive":** since `juniper_rootd` is a userspace process in RAM,
   LMK/oom or an accidental kill is the only threat (zygote restarts don't touch it, per our v3
   domain `shell`). Cheap win: daemon writes `-1000` to `/proc/self/oom_score_adj`, sets a clear
   `prctl(PR_SET_NAME, "juniper_rootd")`, and maybe a tiny self-re-exec? (No — re-exec needs the
   exploit; keep it simple: app-side watchdog + oom_score_adj.)
3. **Boot-scoped root contract** (from `RootStatusProbe`): consumers (app, scripts) should require
   `boot_id` match on `juniper_root.creds` **plus** a live `su --ping` uid/euid=0 response (v3
   already returns uid/euid; make the app parse the structured 12-byte response instead of text).
   The RMG app demonstrates both failure modes: stale receipt -> false "root active"; absent probe
   -> false "not installed".
4. **Source-of-truth markers** (from stream-drop recovery): have v3 emit a stable final line
   (`ROOT_OK …`) and write a small `juniper_root.state` with `boot_id` + stage, so an app
   supervising the process can adopt an outcome after its own process was killed/restarted
   mid-exploit (the roam exploit takes seconds, but a restart during `spray_tasks` is possible).
5. **Watchdog + wakelock + single-instance** exactly as in `RootOnBootService` (`RUNNING`
   AtomicBoolean, `PARTIAL_WAKE_LOCK(10 min)`, daemon-thread watchdog calling `destroyForcibly()`
   on the child, restore in `finally`) — protects against a wedged KGSL ioctl stuck in D state.
6. **UX**: device card like `DeviceCard` (`MainActivity.kt:1244-1280`) showing model/kernel/
   firmware/page size + the matched profile; expandable live log with stage markers (KGSL race
   attempt / reclaim / PTE window / cred patch / SELinux / daemon); history page with per-run JSON
   logs; boot-scoped "last auto-root: failed/succeeded" banner driven by `boot_run_failed_token`
   pattern.
7. **Payload integrity**: `AppUpdater` already does SHA-256 from GitHub digest; if we ship a
   juniper feed, add SHA-256 to the manifest (size-only like RMG is not enough for an ELF we
   execute as root).
8. **Do not port `exploit` patches blindly**: round-1 P1-P3 were written against `vsmart_kgsl_root.c`
   v2 (1918 lines). v3 is 2074 lines (TEMP_ROOT_v3_NOTES) — re-locate the peer-uid check,
   selinuxfs-confirm block and `SPRAY_INITIAL` in v3 before editing (also digest P0-1..4 still
   unapplied per `11_rmg_repos.md` §3.0).

### 7.3 Not portable / do not copy

- Wireless debugging (`adb_wifi_enabled`, `_adb-tls-connect._tcp` mDNS, TLS 1.3 `A_STLS`, SPAKE2
  pairing `AdbPairingClient`/`Spake2`, dynamic port) — all API 30+; Android 10 adbd has neither.
  (Design B from round 1: `persist.adb.tcp.port=5555` + legacy `A_AUTH` branch, `LocalAdbClient.kt:114-123`.)
- `specialUse` FGS type, `POST_NOTIFICATIONS`, `SCHEDULE_EXACT_ALARM`/`USE_EXACT_ALARM`,
  `LOCKED_BOOT_COMPLETED`/directBootAware, `WRITE_SECURE_SETTINGS`/`adb install -g` — not needed / absent on API 29.
- KernelSU late-load, `ksud`, `.cve43499-modules-done`, `RMG_PIN_GATE_WAIT_SEC`, `core_ctl`
  pin-gate, `RMG_KSNITCH_*`, `SLIDE_SOURCE=tracefs` P0 oracle, `RMG_*` env names — Samsung 5.15 GKI specific.
- DirtyFrag/IpSecManager path — Android 13+ API, kernel 5.15.194 module, HZIJ fingerprint gate.
- `TargetProfile` feed and profile-qualified jniLibs — Fold5-only models/firmware pins.
- Compose/BouncyCastle/Gradle 9.5.1/minSdk 33 app as a build base (no Android SDK on host;
  keep the ~300-line Java app from round 1, optionally with the small StateFlow-free equivalents
  of LiveLog/History).
- Committed release keystore and hard-coded `dev.busung.s25uroot` paths.

---

## 8. KernelSU on kernel 4.14 — forks that do support it (mid-task request)

Question: "if ksu doesn't support this kver, try bakasu\resukisu\other forks that do". Verified
via live fetches (2026-12-20):

- **Upstream KernelSU (`tiann/KernelSU`)**: "Since KernelSU v1.0, we have dropped official support
  for non-GKI devices... backported to 4.14 and earlier"; last supported non-GKI version is
  **v0.9.5**; integration is by adding `kernel/` to the kernel source tree and enabling
  `CONFIG_KSU=y` plus either **kprobe** hooks (`CONFIG_KPROBES`, `CONFIG_KPROBE_EVENTS`) or
  **manual hooks** in `fs/exec.c`, `fs/open.c`, `fs/read_write.c`, `fs/stat.c` (+ input safe-mode,
  `fs/devpts/inode.c`, `path_umount` backport). Source: `kernelsu.org/guide/how-to-integrate-for-non-gki.html`.
- **KernelSU Next (`KernelSU-Next/KernelSU-Next`)**: non-GKI support "from 4.x - 5.4 with LTS
  mode (3.x is experimental)"; kprobe integration (`CONFIG_KSU_KPROBE_HOOKS`) or manual hooks;
  same kernel-source rebuild requirement. Source: `kernelsu-next.github.io/webpage/.../how-to-integrate-for-non-gki.html`.
- **BakaSU (`Baka-SU/BakaSU`, 2.5k stars, GPL-3.0; README: "Formerly known as: ReSukiSU")**:
  supports "non-GKI and GKI 1.0"; "Older kernels (3.4+) are also compatible, but the kernel will
  have to be built manually"; **Manual Hook mode supports Linux 3.4 – 6.18**; SUSFS backport
  requires 4.3+; multi-manager (official KernelSU / KOWSU managers work as manager with a BakaSU
  kernel). Its manual-integrate doc has explicit 4.17- branches (faccessat, setresuid,
  selinux_status_page/policy_rwlock/sel_mutex/`selinux_ops` static-removal) that apply to 4.14.
  Sources: `github.com/Baka-SU/BakaSU`, `bakasu.org/guide/manual-integrate`.
- **ReSukiSU (`resukisu.org`, `ReSukiSU/ReSukiSU`)**: "a more stable fork of SukiSU Ultra",
  "enhanced Non-GKI compatibility, minimal hooks, multi-manager support" (KernelSU/MKSU/RKSU/SukiSU
  Ultra managers). BakaSU's README names ReSukiSU as its former name; both are actively used.
- **Field evidence on 4.14**: XDA thread for Redmi Note 10S (`rosemary`, MT6785, stock
  `4.14.186-perf`, Android 13, non-GKI) publishing an open-source kernel with ReSukiSU/BakaSU +
  SUSFS 2.3.0 — so the 4.14 port is real and maintained, not just theoretical.

**Verdict for juniper (SM6125, 4.14.117-perf+, Android 10):**

1. Official modern KernelSU: no 4.14 support. **BakaSU/ReSukiSU and KernelSU Next do support
   4.14**, but like upstream they are **in-kernel (source-integrated) solutions** that require a
   bootable kernel built from source and flashed via `boot.img`. Juniper is `verifiedbootstate=green`,
   `flash.locked=1`, bootloader unlock unsolved, and the workspace has kernel *dumps*
   (`root\dump\vmlinux.elf`, `kernel.raw`), not kernel source. So none of these can be installed on
   juniper today. The realistic sequence is: finish ABL unlock -> get a Vsmart/Qualcomm SM6125
   (Trinket) 4.14.117 kernel source matching the device defconfig -> integrate BakaSU/ReSukiSU
   manual hooks (or KernelSU Next kprobe) -> rebuild `boot.img` -> flash only after unlock is proven.
2. **Late-load is not an option on 4.14.** RMG's `ksud --late-load` exists only because GKI 5.15
   has a prebuilt matching `kernelsu.ko` (module ABI/vermagic is generic); non-GKI 4.14 has no such
   `.ko` and BakaSU/ReSukiSU/Next do not ship one.
3. **LKM-from-temp-root feasibility (research-grade), from our own `root\dump\vmlinux.elf` scan:**
   - `vermagic` string present: `4.14.117-perf+ SMP preempt mod_unload modversions aarch64`
     -> `CONFIG_MODULES=y`, `CONFIG_MODVERSIONS=y`.
   - `module_layout`, `__kcrctab` (13 hits), `Unknown symbol %s (err %li)`, `init_module` present;
     `module verification failed: signature and/or required key missing - tainting kernel` present
     (the taint-only path of `CONFIG_MODULE_SIG`, i.e. likely not `MODULE_SIG_FORCE`; runtime
     `sig_enforce` still unknown), `modules_disabled` string present (the sysctl may be set to 1 by
     Android init — must be checked on the phone, read-only, before any work).
   - `register_kprobe`/`kprobe_events` strings: **0 hits** -> kprobes likely not built, so a module
     would have to use manual-hook style or `kallsyms_lookup_name` (present) to hook syscalls;
     `CONFIG_MODVERSIONS` means every imported symbol needs a matching CRC (no `Module.symvers`
     in the workspace — would have to be reconstructed from `__kcrctab`/`__kcrctab_gpl` in the
     dump), and BakaSU/ReSukiSU kernel code expects several SELinux internals (`write_op`,
     `selinux_ops`, etc.) to be exported, which they are not on stock juniper.
   - Conclusion: a `.ko` built from the vmlinux dump is a multi-week RE project with a high chance
     of being blocked by `modules_disabled=1`; it is not a shortcut. Keep using `juniper_rootd`
     as the root provider for now; revisit KernelSU-family integration only if/when the bootloader
     is unlocked and a matching kernel source tree is obtained.

---

## 9. Gaps / unverified

- No build or runtime test of the app (no Android SDK on host; round 1 §7.1); everything is static
  reading. Line numbers are from HEAD `c563e57`.
- The payload-side exploit/su-daemon behaviour is taken from round-1 reviews; this report did not
  re-read `refs/Root-My-Galaxy-Payloads`.
- The exact `ShellResult` exit codes of `runSu`/`SuProbe` on Samsung's sucompat are app-side only;
  not verified on a device.
- `modules_disabled`, `CONFIG_MODULE_SIG_FORCE`, `CONFIG_KPROBES` for juniper are inferred from
  strings in `root\dump\vmlinux.elf`; the authoritative source is `/proc/config.gz` or
  `/sys/module/*/sections` on the phone (not touched here).
- KernelSU forks' compatibility with *Android 10 / Linux 4.14.117-perf+* specifically is inferred
  from their documented 3.4+/4.x–5.4 ranges and one 4.14.186-perf community kernel; no juniper
  build exists in this workspace.

## 10. Evidence index (new in this round)

- `refs/Root-My-Galaxy/app/build.gradle.kts:8-118`; `app/src/main/AndroidManifest.xml:4-69`;
  `README.md:27-143`.
- `.../DeviceSnapshot.kt:21-80`; `.../SupportManifest.kt:11-160`; `.../PayloadRepository.kt:19-286`;
  `.../ExploitStaging.kt:22-194`; `.../AppPreferences.kt:33-219`.
- `.../BootReceiver.kt:35-206`; `.../RootOnBootService.kt:37-835`; `.../RootStatusProbe.kt:12-103`;
  `.../SuProbe.kt:18-67`; `.../ModuleWaitTracker.kt:18-43`.
- `.../LocalAdbClient.kt:31-638`; `.../WirelessAdbSession.kt:21-141`; `.../AdbKeyManager.kt:40-168`;
  `.../AdbPairing.kt:15-79`; `.../AdbMdns.kt:16-99`; `.../AdbPairingClient.kt:50-256`;
  `.../AdbPairingService.kt:34-243`.
- `.../DirtyFragRunner.kt:36-322`; `.../UniversalRoot.kt:40-96`; `.../HzijModuleActivator.kt:22-129`.
- `.../InstallViewModel.kt:46-829`; `.../InstallActivity.kt:64-100`; `.../InstallHistory.kt:24-107`;
  `.../LiveLog.kt:16-59`; `.../RootOnBootProgress.kt:27-42`.
- `.../KsuManagerUpdater.kt:22-218`; `.../AppUpdater.kt:25-185`; `.../MainActivity.kt:198-352,
  866-964, 1244-1306`; `.../native_probe.c:16-288`; tests `.../TargetProfileTest.kt`,
  `.../ExploitUidTest.kt`.
- Local: `root/exploit/TEMP_ROOT_v3_NOTES.md`, `root/dump/vmlinux.elf` string scan (vermagic,
  `module_layout`, `__kcrctab`, `module verification failed`, `modules_disabled`, `kallsyms_lookup_name`,
  no `register_kprobe`).
- Web (fetched 2026-12-20): `https://kernelsu.org/guide/how-to-integrate-for-non-gki.html`,
  `https://kernelsu-next.github.io/webpage/pages/how-to-integrate-for-non-gki.html`,
  `https://github.com/Baka-SU/BakaSU`, `https://bakasu.org/guide/install/nongki`,
  `https://bakasu.org/guide/manual-integrate`, `https://resukisu.org/`, plus DDG results for the
  Redmi Note 10S 4.14.186-perf ReSukiSU/BakaSU + SUSFS thread.
