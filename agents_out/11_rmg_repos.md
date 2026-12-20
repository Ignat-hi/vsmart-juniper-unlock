# 11 — Root-My-Galaxy and Root-My-Galaxy-Payloads: repository study

- Date: 2026-12-20
- Host: Windows 11, Git Bash; workspace `C:\Users\Ignat\Downloads\Experiment\vsmart`
- Sources inspected (read-only): `refs\Root-My-Galaxy` and `refs\Root-My-Galaxy-Payloads`
  (cloned from `https://github.com/HyperRamzey/Root-My-Galaxy` and
  `https://github.com/HyperRamzey/Root-My-Galaxy-Payloads`). No file in either clone was
  modified; no adb, no phone access, no subagents.
- Related local documents: `root\exploit\agent_payloads_review.md` (review of the payload repo at
  the same commit `7ab885d`, written against `juniper_root` v2, 1619 lines),
  `root\exploit\agent_app_review.md` (assessment of adopting the auto-root app on Android 10),
  `root\exploit\TEMP_ROOT_v3_NOTES.md`, `root\exploit\v3_run.log`, `root\exploit\v23_run.log`,
  `root\exploit\vsmart_kgsl_root.c` (v3, 2074 lines), `root\abl_dec\agent_exploit_design.md`
  (ABL fastboot overflow design).

---

## 0. TL;DR

- **Root-My-Galaxy** is a Kotlin Android app (package `dev.busung.s25uroot`, versionName `0.2.36`,
  minSdk 33, targetSdk 36, compileSdk 37) that installs a temporary root and KernelSU on
  **Samsung Galaxy Z Fold5 `SM-F946B` only** (Snapdragon 8 Gen 2 / SM8550-AC "Kalama", Android 16
  OneUI 8.x, kernel 5.15.189 / 5.15.194). Other SoC profiles were removed. Its headline feature is
  **auto-root on boot without a PC**: on `BOOT_COMPLETED` it starts its own wireless ADB daemon on
  `adb_wifi_enabled`, connects to `127.0.0.1` with a pre-registered key, and runs the exploit from a
  shell (`uid 2000`) context.
- **Root-My-Galaxy-Payloads** is the native side: target headers with hard-coded kernel symbol
  offsets and BTF-derived struct offsets, the C source of a kernel exploit chain labelled
  **CVE-2026-43499**, a root helper implementing a `su`-style client/server over a Unix socket,
  late-loadable **KernelSU v3.3.1** modules and `ksud` binaries (Samsung KDP/RKP/DEFEX patched),
  and a JSON "live feed" (`support/targets-v3.json`) that the app uses to fetch the right binaries.
- **Exploit chain (as the repo describes it and as its docs claim it is device-verified on GZE5 and
  GZH2)**: shape/reclaim a page-table page (pipe-buffer/SKB/mm_struct reclaim plus the
  "KernelSnitch" futex-collision side channel) -> KASLR slide leak via `tracefs`
  (ftrace `sched_blocked_reason`, event ID 108) or a P0 physical-address fingerprint oracle or the
  futex-collision timing side channel -> kworker/futex-PI/MCAST/pselect stack writes to forge an
  `rb_node` write -> hijack `ashmem_misc.fops` to a fake fops table -> arbitrary
  kernel read/write through `configfs` over the ashmem name blob -> overwrite `modprobe_path` (or a
  static work-queue → `call_usermodehelper_exec_work` cascade, or `core_pattern`) -> run
  `/data/local/tmp/cve-2026-43499-root --umh <uid>` as uid 0 in `u:r:kernel:s0` -> that binary
  starts the su daemon listening at `/data/local/tmp/temp_su.sock` and late-loads KernelSU.
- **Payloads are compiled aarch64 ELF binaries checked into git** (`artifacts/`, `dist/`,
  `kernelsu/`, app `jniLibs/`, `assets/`), built from C sources in `src/` (single target header
  included per build via `-DTARGET_HEADER`). The kernel module and `ksud` are built from KernelSU
  v3.3.1 with a 54 KB Samsung-specific patch; a 4 MB `kernelsu-v3.3.1-src.tar.gz` is in `dist/`.
- **What is directly useful for us**: our v3 (`vsmart_kgsl_root.c`) already adopted the
  `su_daemon.c` wire protocol, peer-uid check, `creds` sentinel with `boot_id`, `setsid` +
  `PR_SET_PDEATHSIG(0)`, durable fsync'd diagnostics and SELinux-permissive confirmation. What is
  still worth borrowing is the **reliability/defensive discipline** (fork/poll-timeout wrapper
  around primitives that can hang, readback-verified restore plus terminal "dirty" latch,
  retry-safe vs dirty failure classification, idempotence gates, CPU pinning + waker against
  scheduler migration/idle, size sprays from `/proc/slabinfo` where readable, environment-tunable
  timing knobs, no-LSM-hook rule for UMH-context code) and a few **oracle designs** (the P0
  fingerprint scan, a userspace prefetch/syscall timing KASLR probe in `native_probe.c`).
  For the ABL unlock work the only substantive item is `docs/oem-unlock-f946b-audit.md`: an IDA
  audit of Samsung's ABL unlock machinery (signed token, TA trustlet, wipe-on-change) that
  corroborates the persistence/wipe traps already flagged in our design, on a different vendor.
- **Caveats**: both clones are single squashed commits (no history), the payload repo commits
  compiled binaries as the "verified bits" (CI says rebuilds are not byte-identical under
  ThinLTO), there is no source target directory for GZH2, `src/offset.h`'s default target header
  does not exist in the tree, the app repo checks in a release keystore, KernelSU is GPL-2.0
  (the repo has the patch, built `.ko`/`ksud` and a KernelSU source tarball, but no Samsung
  kernel tree), and several advanced paths are env-gated and off by default / documented as not
  working.

---

## 1. Repository inventory

### 1.1 Git metadata (verified with `git -C <dir> ...`, bounded)

| | Root-My-Galaxy | Root-My-Galaxy-Payloads |
|---|---|---|
| HEAD | `c563e57cda2bc0536b68edc9d05a612dab80dfea` | `7ab885df067ff81f29b0bfd92eeb3b6d75eae812` |
| Date / subject | 2026-10-20 22:53:12 +0300 — `fix(hzij): apply KernelSU modules and soft reboot after auto-root (0.2.36)` | 2026-10-20 06:59:55 +0300 — `feat(f946b): HZIJ 5.15.194 payload, KDP and live feed` |
| Remote `origin` | `https://github.com/HyperRamzey/Root-My-Galaxy.git` | `https://github.com/HyperRamzey/Root-My-Galaxy-Payloads.git` |
| Branches | `main`, `remotes/origin/HEAD -> origin/main`, `remotes/origin/main` | `main`, `remotes/origin/HEAD -> origin/main`, `remotes/origin/main` |
| Tags | `v0.2.36` | `v1.2.17` |
| Commit count | 1 (`git rev-list --count HEAD` = 1, squashed) | 1 (squashed; docs mention ~120 upstream commits and earlier `17c7040`/`5efc56e` hashes that are not in this clone) |
| Working tree | clean | clean |
| Submodules | none (no `.gitmodules`) | none (no `.gitmodules`) |
| License | Apache-2.0 (`LICENSE`, 11558 B) | Apache-2.0 (`LICENSE`); KernelSU artifacts derive from GPL-2.0 (see §4) |
| Size | app + 5 prebuilt arm64 `.so` + `assets/ksud-hzij` | ~49 MB including artifacts, `.ko`, `ksud`, 4 MB KernelSU source tarball, 1.1 MB PNG |

### 1.2 Root-My-Galaxy file list (recursive; sizes in bytes; large binaries listed by name/size)

```
.github/workflows/ci.yml
.github/workflows/release.yml
.gitignore
LICENSE                                        11558
README.md                                       7490
app/build.gradle.kts                            4349
app/release-v2.keystore                             2674   [checked-in signing keystore]
app/src/main/AndroidManifest.xml                3176
app/src/main/assets/ksud-hzij                5401592   (HZIJ ksud, arm64)
app/src/main/cpp/CMakeLists.txt
app/src/main/cpp/native_probe.c                 9513   (JNI probe: uid, SELinux ctx, tracefs perms, KASLR timing)
app/src/main/jniLibs/arm64-v8a/libcve43499app-f946b-F946BXXU7HZIJ.so   255560
app/src/main/jniLibs/arm64-v8a/libcve43499app.so                        136264   (same size as GZE5 cve-2026-43499-app.so; not hash-compared)
app/src/main/jniLibs/arm64-v8a/libcve43499root-f946b-F946BXXU7HZIJ.so    45352
app/src/main/jniLibs/arm64-v8a/libcve43499root.so                        44520   (same size as GZE5 cve-2026-43499-root; not hash-compared)
app/src/main/jniLibs/arm64-v8a/libdfroot.so                             104952   ("DirtyFrag" chain .so)
app/src/main/res/...                       (drawables, mipmaps, values + values-{fr,ja,ko,pt-rBR,ru,tr,uz,vi,zh-rCN,zh-rTW}/strings.xml)
app/src/main/res/xml/{file_paths.xml,locales_config.xml}
app/src/main/java/dev/busung/s25uroot/*.kt (31 files):
    AdbKeyManager.kt            7878    AdbMdns.kt                 3572    AdbPairing.kt              2734
    AdbPairingClient.kt        10891    AdbPairingService.kt       9458    AppPreferences.kt          8659
    AppUpdater.kt               8167    BootReceiver.kt            9704    DeviceSnapshot.kt          3169
    DirtyFragRunner.kt         15047    ExploitStaging.kt          8366    HzijModuleActivator.kt     5349
    InstallActivity.kt         17107    InstallHistory.kt          3601    InstallViewModel.kt       41886
    KsuManagerUpdater.kt        9493    LiveLog.kt                 1934    LocalAdbClient.kt         28219
    MainActivity.kt           121566    ModuleWaitTracker.kt       1789    NativeProbe.kt              200
    PayloadRepository.kt       13300    RootOnBootProgress.kt      1201    RootOnBootService.kt      43384
    RootStatusProbe.kt          4538    Spake2.kt                 11087    SuProbe.kt                 2629
    SupportManifest.kt          7454    UniversalRoot.kt           5054    WirelessAdbSession.kt      5916
    ui/theme/AppTheme.kt        5227
app/src/test/java/dev/busung/s25uroot/{HzijSelectionTest,InstallApplyLogicTest,ModuleWaitTrackerTest,
    PairingLostClassifierTest,SelectTargetForTest,TargetProfileTest}.kt
app/src/androidTest/java/dev/busung/s25uroot/{ExploitUidTest,PayloadRepositoryTest}.kt
build.gradle.kts, gradle.properties, settings.gradle.kts, gradlew, gradlew.bat, gradle/wrapper/*
```

`app/build.gradle.kts`: `versionCode = 42`, `versionName = "0.2.36"`, `minSdk = 33`,
`targetSdk = 36`, `compileSdk = 37`, `abiFilters += "arm64-v8a"`. Manifest permissions include
`INTERNET`, `REQUEST_INSTALL_PACKAGES`, `RECEIVE_BOOT_COMPLETED`, `FOREGROUND_SERVICE(_SPECIAL_USE)`,
`WAKE_LOCK`, `POST_NOTIFICATIONS`, `WRITE_SECURE_SETTINGS`; `<queries>` for `me.weishu.kernelsu`.
minSdk 33 is why the earlier `agent_app_review.md` concluded the app itself is not portable to our
Android 10 device and proposed three lighter designs instead.

### 1.3 Root-My-Galaxy-Payloads file list (recursive; sizes in bytes)

```
.clangd, .gitattributes, .gitignore
.github/workflows/ci.yml, .github/workflows/release.yml
LICENSE, Makefile 2782, README.md 10542
artifacts/cve-2026-43499                      98696   (generic "legacy" preload; no matching src target in tree)
artifacts/cve-2026-43499-app.so              121280
artifacts/cve-2026-43499-root                 43344
artifacts/f946b-F946BXXS7GZE5/cve-2026-43499            107336
artifacts/f946b-F946BXXS7GZE5/cve-2026-43499-app.so     136264
artifacts/f946b-F946BXXS7GZE5/cve-2026-43499-root        44520
artifacts/f946b-F946BXXS7GZH2/cve-2026-43499            135784
artifacts/f946b-F946BXXS7GZH2/cve-2026-43499-app.so     245360
artifacts/f946b-F946BXXS7GZH2/cve-2026-43499-root        45352
artifacts/f946b-F946BXXU7HZIJ/cve-2026-43499            200576
artifacts/f946b-F946BXXU7HZIJ/cve-2026-43499-app.so     255560
artifacts/f946b-F946BXXU7HZIJ/cve-2026-43499-root        45352
build_f946b.bat, build_f946b_poison.bat, build_workdir_probe.bat
dist/f946b-F946BXXS7GZE5/ (mirror of the 3 artifacts above)
dist/f946b-F946BXXS7GZH2/ (mirror of the 3 artifacts above)
dist/kernelsu-v3.3.1-src.tar.gz                         4084962   (KernelSU v3.3.1 source, not inspected)
dist/kernelsu/android13-5.15.189_kernelsu-f946b-F946BXXS7GZE5.ko   421824
dist/kernelsu/android13-5.15.189_kernelsu-f946b-F946BXXS7GZH2.ko   421824
dist/kernelsu/ksud-f946b-F946BXXS7GZE5-kdp                       5401520
dist/kernelsu/ksud-f946b-F946BXXS7GZH2-kdp                       5401520
dist/support/targets-v3.json (identical to support/targets-v3.json, md5 cc5f7b305b141266870a20ca5fc182f6)
docs/PORTING.md 19455, docs/REBASE-REBUILD-GUIDE.md 9722, docs/SM-F946B.md 11317,
docs/SM-F946B-vector-notification.png 1142105, docs/f946b-offset-memory.md 10890,
docs/oem-unlock-f946b-audit.md 6998, docs/stability-notes-f946b.md 9282 (non-UTF-8 bytes present)
kernelsu/README.md 7349
kernelsu/android13-5.15.189_kernelsu-f946b-F946BXXS7GZE5.ko       421824
kernelsu/android13-5.15.189_kernelsu-f946b-F946BXXS7GZH2.ko       421824
kernelsu/android13-5.15.194_kernelsu-f946b-F946BXXU7HZIJ.ko       421824
kernelsu/ksud-f946b-F946BXXS7GZE5-kdp                             5401520
kernelsu/ksud-f946b-F946BXXS7GZH2-kdp                             5401520
kernelsu/ksud-f946b-F946BXXU7HZIJ-kdp                             5401592
kernelsu/patches/KernelSU-v3.3.1-samsung-kdp-rkp-defex-ashmem.patch   54479
kernelsu/tools/{audit_module_against_target.py,extract_target_symvers.py}
src/affinity.h 10790, src/common.h 39681, src/core_ctl.h 12468, src/fops.c 52752,
src/futex_pi_v14.c 44352, src/futex_pi_v14.h 10552, src/main.c 42153, src/offset.h 118,
src/pipe.c 182835, src/preload.c 20698, src/root.c 256175, src/slide.c 6466, src/slide_app.c 103222,
src/su_daemon.c 81414, src/util.c 144874, src/workdir_hygiene.h 8704,
src/kernelsnitch/{futex_hash.h 6749, kernelsnitch.h 28295, timeutils.h 602, utils.h 9440}
src/targets/f946b-F946BXXS7GZE5/{target.h 54218, p0_fingerprint.h 7167}
src/targets/f946b-F946BXXU7HZIJ/{target.h 54258, p0_fingerprint.h 28363}
support/{README.md 1514, revive-vector.sh 541, targets-v3.json 5251}
tests/workdir_probe_main.c
tools/{_hzij_btf_check.py,_merge_hzij_target.py,generate_p0_fingerprint.pl,generate_target.py 73564}
```

Notes:
- There is **no `src/targets/f946b-F946BXXS7GZH2/`** directory and CI's matrix builds only
  `f946b-F946BXXS7GZE5` and `f946b-F946BXXU7HZIJ`. The GZH2 binaries are committed and the feed
  references them; the feed notes say GZH2 was produced by `tools/generate_target.py`. So GZH2 is
  not rebuildable with `make TARGET=...` from this tree as checked in.
- `src/offset.h` defaults `TARGET_HEADER` to `"targets/pa3q-S938NKSUACZF1/target.h"`, which does
  not exist in the tree; the Makefile overrides it with
  `-DTARGET_HEADER='"targets/$(TARGET)/target.h"'` (Makefile:12-13, 55). The generic
  `artifacts/cve-2026-43499*` files are stale outputs of that default target.

### 1.4 How the binaries are built (`Makefile`, `docs/REBASE-REBUILD-GUIDE.md`, CI)

- `API ?= 35`, `TARGET ?= f946b-F946BXXS7GZE5`, NDK r30 (`30.0.15729638`), compiler
  `aarch64-linux-android35-clang`.
- Common flags: `-O2 -g0 -Wall -Wextra -march=armv8-a+crc+crypto -mtune=cortex-a715 -flto=thin
  -ffunction-sections -fdata-sections -fomit-frame-pointer -fno-unwind-tables
  -fno-asynchronous-unwind-tables -fvisibility=hidden`, `-flto=thin -Wl,--gc-sections -Wl,-O3`.
- Three outputs per target:
  - `cve-2026-43499` — shared preload `.so` (`-fPIC -shared -pthread -Wl,--no-as-needed -llog ...
    --as-needed`), sources `main.c util.c slide.c fops.c pipe.c root.c preload.c futex_pi_v14.c`.
    The `--no-as-needed -llog` pairing is deliberate (see `stability-notes-f946b.md`: logcat
    mirroring needs liblog, and ThinLTO otherwise dropped it).
  - `cve-2026-43499-app.so` — same sources with `slide_app.c` instead of `slide.c`, plus
    `-DAPP_PAYLOAD=1` and for GZE5/HZIJ `-DSLIDE_STACK_WRITER=1`.
  - `cve-2026-43499-root` — PIE executable (`-fPIE -pie ... -ldl`), single source `su_daemon.c`.
- `release.yml` ships the **committed** artifacts byte-for-byte and states explicitly that CI
  rebuilds are NOT byte-identical (ThinLTO) and must never be released ("release == feed ==
  verified bits"). CI's `build-native` job only checks that sources still compile and that the
  optimization flags in the Makefile stay in sync with `build_f946b.bat`.
- `stability-notes-f946b.md` records that `ksud`/Rust code built with `-C target-cpu=cortex-a715`
  emitted SVE instructions and died with SIGILL (exit 132) on a kernel without HWCAP_SVE; the fix
  was `-C target-feature=+crc`. The C payloads use `-mtune=cortex-a715` (scheduling only) with
  `-march=armv8-a+crc+crypto`, which is safe.

---

## 2. Technical summary

### 2.1 What the project is, and for which devices

- Root-My-Galaxy is a one-tap root installer plus an optional "auto-root on boot" service, for
  **`SM-F946B` (Galaxy Z Fold5, Snapdragon 8 Gen 2 / SM8550-AC, "Kalama")** on Samsung's Android 16
  OneUI 8.x builds:
  - `F946BXXS7GZE5`, kernel `5.15.189-android13-8-33404244-abF946BXXS7GZE5` (reference device;
    docs say device-tested over 9+ boots);
  - `F946BXXS7GZH2`, kernel 5.15.189 (device-verified uid 0 per feed notes);
  - `F946BXXU7HZIJ`, kernel `5.15.194` (One UI 9 / Android 17; CVE route documented as pending
    app end-to-end, kernel side verified with the second "DirtyFrag" route).
- The bootloader is locked (binary 7) with no OEM-unlock toggle; the project is explicitly a
  **temporary root that lives for the current boot only** (KernelSU is loaded as a late-load LKM
  and vanishes at reboot; auto-root repeats the exploit at boot).
- The package name (`s25uroot`) is a leftover; the fork is Fold5-only and other SoC profiles were
  removed from the feed (README payload table; `support/targets-v3.json`).

### 2.2 Architecture at a glance

```
                ┌────────────────────────── Root-My-Galaxy (Kotlin app, minSdk 33) ─────────────────────────┐
                │ MainActivity / InstallViewModel   (manual flow, UI, payload download from GitHub raw)      │
                │ RootOnBootService                 (BOOT_COMPLETED -> enable adb_wifi_enabled, connect to     │
                │                                    own adbd 127.0.0.1 with pre-registered key, run payload     │
                │                                    as u:r:shell:s0, retry across boots)                       │
                │ DirtyFragRunner                   (HZIJ only: CVE-2026-43284 IpSec/ESP -> page-cache patch of  │
                │                                    a vendor .so -> insmod -> KernelSU; libdfroot.so)            │
                │ native_probe.c                    (JNI: uid, SELinux context, tracefs access, prefetch/syscall │
                │                                    KASLR timing oracle)                                          │
                └───────────────────────────────────────────────┬────────────────────────────────────────────┘
                                                                │ stages binaries to /data/local/tmp, runs
                                                                ▼
                ┌──────────────────── Root-My-Galaxy-Payloads (C, aarch64 ELF, Android NDK r30) ─────────────┐
                │ cve-2026-43499-root  (su_daemon.c, PIE): --run-payload <exploit.so> <rootHelper> <log>       │
                │     └─ dlopen(exploit.so) in a forked child; follows log; waits for activation done         │
                │ cve-2026-43499 / -app.so (preload .so): CVE-2026-43499 exploit                               │
                │     slide leak -> page reclaim/shaping -> fops hijack -> configfs AAR/ARW ->              │
                │     modprobe_path / static-work UMH / core_pattern -> spawns                          │
                │     /data/local/tmp/cve-2026-43499-root --umh <client uid>  (uid 0, u:r:kernel:s0)       │
                │ su daemon: /data/local/tmp/temp_su.sock  (peer uid 2000)                                 │
                │     direct sh | interactive PTY | --late-load | --apply-modules                          │
                │ KernelSU: ksud-*-kdp late-load via bind-mount over /system/bin/logcat                    │
                │     -> .ko loaded; keeper applies modules via /system/bin/su -c; optional zygote bounce  │
                └────────────────────────────────────────────────────────────────────────────────────────────┘
```

### 2.3 The exploit chain (CVE-2026-43499), stage by stage

The repository labels the exploit "CVE-2026-43499". Stage details, with file references:

1. **Session setup and boot-scoped guards** (`src/main.c`, `src/preload.c`).
   - `run_exploit(argc, argv)` at `main.c:651` parses env knobs and runs the choreography.
   - `exploit_session_lock` (flock, `preload.c:299`+) serialises runs; `rmg_writer_ran_this_boot`
     (boot-scoped writer guard) prevents two exploit writers in the same boot.
   - `wait_for_boot_quiet_window` (`preload.c:228`+) waits the boot allocator out.
   - `rmg_pin_gate_wait(gate_wait_sec, "attempt-start")` at `main.c:683` (default 180 s,
     `README.md:73-124`) makes sure a usable big core is online and stable before pinning;
     `rmg_pin_gate_wait(180, "pre-page")` at `main.c:770`, then `pin_to_core_strict(CORE)`.
   - `set_limit` raises `RLIMIT_NOFILE`/`RLIMIT_NPROC` to the hard limit; `disable_rseq_for_thread`.
2. **KASLR slide leak** (`src/slide.c`, `src/slide_app.c`, `src/targets/*/target.h`).
   - `slide_leak_kernel_base` (`slide.c:194`) with env override `SLIDE_P0_OFFSET` and sources
     `tracefs` / P0 oracle / KernelSnitch.
   - tracefs route: enable ftrace event `sched/sched_blocked_reason` (event ID 108 on these
     kernels), trigger an I/O worker (`slide_tracefs_trigger`, `slide.c:77`: write 16 x 0x40000
     bytes + fsync to `/data/local/tmp/.s23-trace-io-PID`) or vfork, then read the world-readable
     `/sys/kernel/tracing/per_cpu/cpuN/trace_pipe_raw` and parse the raw ftrace page for the
     return address (`worker_thread` caller at `KIMAGE_TEXT_BASE + 0x10db44`, vfork at
     `0x000c8fe4`, `docs/SM-F946B.md:145-168`). `slide_tracefs_parse_page` (`slide.c:19-75`)
     computes `slide = caller - (base + off)`, requires 0x1000 alignment and `slide <= 0x1f0000`.
     Exact hit in the docs' reference run: slide `0x00138000` (`docs/f946b-offset-memory.md`).
   - fallbacks: **P0 physical oracle** (`slide_app.c:2200-2358`): guess physical load base among
     candidates `0x0..0x1f0000` step `0x10000`, and recognise the right kernel page by a known
     content fingerprint (`p0_fingerprint.h`); **virtual base oracle** via the `ashmem_fops`
     pointer minus its known offset (`slide_app.c:2361-2420`); **KernelSnitch** futex-hash
     collision timing (below).
3. **Page reclaim / page-table shaping / KernelSnitch** (`src/kernelsnitch/*.h`, `src/pipe.c`,
   `src/slide_app.c`, `src/common.h`).
   - KernelSnitch (kernelsnitch.h: futex bucket collision timing to find which `mm_struct` slab
     contains our `mm` and which page-table pages we control).
   - Page-table-page shaping using the reclaimed `mm_struct` group and shaped reclaim; SKB
     geometry constants (`SKB_DATA_DELTA -0xe80`, `SKB_SEND_SIZE 0x8e80`, UNIX skb frags) in
     `common.h` and `docs/f946b-offset-memory.md`.
   - Stack writers that place a chosen qword on a kernel stack at a known offset: `pselect`
     fd_set copy (`PSELECT_ROUTE_NFDS 320`, `slide_app.c:756/884/941`), **MCAST**
     `MCAST_JOIN_SOURCE_GROUP` (`slide_mcast_stack_copy`, `slide_app.c:1066`, waiter offset 0x78,
     errno 99 in the successful run), **sigreturn** forged `fpsimd_context` (`slide_sigreturn_*`,
     `slide_app.c:1134-1400`), and the futex-PI v14 route (`src/futex_pi_v14.c`, env
     `FUTEX_TRIGGER`, off by default).
4. **fops hijack -> configfs AAR/ARW** (`src/fops.c`, `src/util.c`, `target.h`).
   - Forge an `rb_node` store via futex-PI/pselect to write the address of a fake fops table into
     `ashmem_misc.fops` (`ASHMEM_MISC_FOPS_OFF 0x02bfcf28` on GZE5 — the `.fops` field inside
     struct miscdevice, not the struct base).
   - The fake fops table mirrors the ashmem fops (owner 0, read/write 0, read_iter =
     `configfs_read_iter 0x005d7420`, write_iter = `configfs_bin_write_iter 0x005d7e48`, ioctl =
     `ashmem_ioctl`, compat_ioctl, mmap, open, release, splice_read = `generic_file_splice_read`,
     show_fdinfo) — audited by `audit_fake_fops_table` (`fops.c:49`).
   - The 128-byte `ASHMEM_SET_NAME` ioctl blob is made to look like a `configfs_buffer`; therefore
     reading/writing the hijacked ashmem fd becomes arbitrary kernel read/write via
     `configfs_read_iter`/`configfs_bin_write_iter` (`try_set_ashmem_name_blob`, `util.c`).
   - Quirk: the slide route clobbers the fake table's `llseek` slot (`fops.c:430`
     `repair_fake_fops_llseek`, `fops.c:491` `restore_slide_boot_id`); KernelSU's `samsung_ashmem`
     repair fixes it at init (GZH2 feed notes, rev 3).
   - `try_cfi_stage` (`fops.c:660`) is the production gate: idempotence check `root_already_live`
     (`fops.c:668-677`), open ashmem, confirm `data_addr(ASHMEM_MISC_FOPS)` points at the fake
     table, audit, scratch read/write proof. `exploit_ok = cfi_stage_done && root_child_done`.
   - A pipe-based physical R/W (`src/pipe.c`: `pipe_phys_read`/`pipe_phys_write`, forging a
     `pipe_buffer` with `anon_pipe_buf_ops`, PAGE offset, `PIPE_BUF_FLAG_CAN_MERGE`, length+1
     re-arm, bounded with `O_NONBLOCK` + poll deadlines, restore + readback verify, terminal latch
     `g_io_restore_failed`) exists but is recorded as unsatisfiable on this firmware
     (`F_SETPIPE_SZ` refused -> 1-slot kmalloc-128 pipe rings); `ROOT_PIPE` is off and the docs
     call it unreachable.
5. **Root** (`src/root.c`, `src/fops.c`, `target.h`).
   - Default: overwrite `modprobe_path` (`MODPROBE_PATH_OFF 0x02ab2bf8` on GZE5) via configfs
     write, then trigger `request_module` from a forked child (`root_mp_fire_triggers`,
     `root.c:913`): AF_ALG socket with unknown salg type (`request_module("algif-%s")`), binfmt
     execve of a `0xff 0xff ...` file, unassigned `socket()` families (`net-pf-%d`), unknown fs
     mount, inet protos. The script `/data/local/tmp/mp` executes
     `/data/local/tmp/cve-2026-43499-root --umh <getuid()> &`.
     `modprobe_path_root_attempt` (`root.c:1965`) does two overlapping 24-byte reads (addr and
     addr-1) cross-validated because the AAR has a non-idempotent first byte, validates the
     `/sbin/modprobe` image, probes linear aliases, repairs a low-by-one write with a duplicated
     path, arms an atexit restore, and verifies success by polling the creds sentinel (uid 0)
     and a `.mp_ran` marker, with separate 20 s / 120 s waits.
   - Alternatives: `install_workqueue_umh_root` (`root.c:2600`), `install_static_work_umh_root`
     (`root.c:3483`, the "GZH2 timer-cascade bridge": a 168-byte CFI-valid stub whose
     `timer_list.function` is the genuine `nfc_llcp_sdreq_timer` (`ADD X2,X0,#0x38` + queue_work)
     and whose `work_struct.func` is `call_usermodehelper_exec_work`;
     `umh_header`/`umh_cascade_stub` at `root.c:19-120`, `_Static_assert(sizeof==168)`),
     `core_pattern` (`ROOT_CPIPE`), and an in-kernel cred patch by walking `init_task.tasks`
     (`root_cred_patch_attempt`, `root.c:1532`) — **default off**: the task slab is not reachable
     through the configfs writer and the attempt panics; the docs and run log show cred patch is
     never used on GZE5.
   - In the successful documented run: tracefs slide `0x00138000`, MCAST stack writer, CFI stage,
     UMH queued (`retval=0 socket=1`), uid 2000 -> 0 in `u:r:kernel:s0`, SELinux Permissive.
6. **Root helper / su daemon** (`src/su_daemon.c`, 2464 lines; standalone, no `common.h`).
   - `umh_main` (`su_daemon.c:1754-1854`): must be euid 0, `argc==3`, `argv[2]` = non-zero numeric
     client uid that becomes `allowed_client_uid` (exit codes 123/124/125/126 on bad args or
     ids); `setresgid/setresuid(0)`; writes the measured-credential sentinel
     `/data/local/tmp/temp_su.creds` (`uid= euid= gid= egid= pid=` from the real getuid/geteuid —
     "measured rather than inferred"; 0644 rather than 0600 so the unprivileged caller can quote
     the contents — fchmod + fsync); then `set_root_env()`, forks and **waits** for
     `run_activation_sequence()` (KernelSU late-load + module apply), appends `activate=<status>`
     to the sentinel, and finally enters `daemon_main()`. The comment at 1805-1826 explains the
     older marker-based handoff to the daemon watcher was abandoned (three failure points); the
     watcher fork is still present in `daemon_main`.
   - `daemon_main` (`su_daemon.c:1678-1752`): ignores SIGPIPE; **filesystem** AF_UNIX socket
     `/data/local/tmp/temp_su.sock` (`BOOTSTRAP_SOCK_PATH`, `su_daemon.c:32`): connect-probe first
     so a second UMH launch exits quietly instead of stealing the first daemon's socket, then
     `unlink`, bind, listen(16), `chmod 0666`. No `setxattr` here — the comment at
     `su_daemon.c:1713-1717` records that the daemon runs on a payload-patched cred inside the
     UMH window and "a policy-touching syscall at this point kills it". Forks `activation_watcher`
     (`su_daemon.c:1270`, poll on `/data/local/tmp/.cve43499-activate`), then loops
     `accept4(SOCK_CLOEXEC)` + fork + `serve_one` (`su_daemon.c:1630`).
   - `serve_one`: `SO_PEERCRED` must be allowed uid (default 2000); sends `'A'`; a client peeking
     with `'H'` gets the hold-fd protocol (`hold_kernel_references`, `su_daemon.c:530`: 3 fds via
     SCM_RIGHTS, ack `'K'`, then binds abstract socket `cve43499_roothold` and retains the
     references); otherwise receives a `su_request` and dispatches `--late-load`, `--apply-modules`,
     interactive PTY, or direct `sh`.
   - Wire protocol (`su_daemon.c:189-420`, 449-484, 1523-1557): `SU_PROTOCOL_MAGIC 0x53553235`,
     version 1, `SU_RESPONSE_MAGIC 0x53555235`, `SU_MAX_ARGC 256`, `SU_MAX_ENVC 512`,
     `SU_MAX_STRING 65536`, `SU_MAX_REQUEST_BYTES` 1 MiB, `SU_PASSED_FDS 5` (stdin, stdout, stderr,
     cwd, io socketpair); length-prefixed argv/envp with per-string and total bounds; 1-byte
     markers `'F'`, `'P'`, `'K'`, `'H'`, `'A'`; tty state (termios + winsize) in the header.
   - `run_interactive` (`su_daemon.c:1469-1521`): fork + setsid + slave pty + tcsetattr +
     TIOCSWINSZ + TIOCSCTTY, pumps both directions, SIGHUP on client gone.
   - `client_main` (`su_daemon.c:1559-1622`): connect, read `'A'`, make socketpair, send fds and
     request, cfmakeraw + pump if interactive, return the child's exit status.
   - `set_root_env` (`su_daemon.c:244-258`): PATH, HOME=/data/local/tmp, USER/LOGNAME=root,
     HOSTNAME from `ro.product.device`.
7. **KernelSU late-load and module activation** (`su_daemon.c:48-184, 688-1306`, `common.h:756-1033`).
   - `kernelsu_late_load_locked` (`su_daemon.c:791-870`): under an flock, `unshare(CLONE_NEWNS)`,
     make mount ns private, bind-mount the `ksud-*-kdp` loader over `/system/bin/logcat`, fork and
     exec `logcat late-load --package-name me.weishu.kernelsu`, wait, then verify with
     `verify_kernelsu_control` (`su_daemon.c:753-780`: KernelSU `reboot(0xDEADBEEF)` /
     `reboot(0xCAFEBABE)` liveness probe + `ioctl(_IOR('K',2,...))` version/flags) and
     `su_probe_active` (`/system/bin/su -c id` -> `uid=0`, 5 s bounded, `su_daemon.c:688-751`).
   - Module activation (`run_activation_sequence`, `su_daemon.c:1152-1268`; watcher 1270-1306;
     `KSU_APPLY_SCRIPT` in `common.h:954-1033` and `su_daemon.c:95-184`): the shell-context keeper
     runs `/system/bin/su -c "sh <apply script>"` after the daemon signals
     `/data/local/tmp/.cve43499-activate`; the script heals the work dir, disables softdog, waits
     for boot_completed (exit 42 with 24 s backoff), copies `ksud` to `/data/adb/ksud`, runs
     `post-fs-data`, `services`, `boot-completed`, revives `vectord`, waits for GPU idle and load
     < 2 (up to 45 s), then kills and restarts zygote (so the new KernelSU manager modules apply),
     grants exemptions via deviceidle/appops/pm/settings, and writes the boot-scoped marker
     `.cve43499-modules-done` containing `<boot_id> <uptime>`.
   - `ksu_active_this_boot` / `ksu_mark_active_this_boot` (`common.h:756-785`): boot-scoped
     markers (public storage `/storage/emulated/0/.cve43499-ksu-<boot_id>` and `/data/local/tmp`).
   - Allocation keeper (`spawn_allocation_keeper`, `main.c:211-453`): after a successful root the
     exploit forks a detached keeper that holds the reclaimed kernel pages ("stability keeper"),
     polls every 5 s and re-runs the apply script until `modules_done_this_boot`.
   - `payload_runner_main` (`su_daemon.c:2289-2450`): `--run-payload <exploit.so> <rootHelper>
     <log>`; forks a session-leader child with `PR_SET_PDEATHSIG 0`, sets
     `CVE43499_ROOT_HELPER` to the realpath of argv[2], `dlopen(argv[2], RTLD_NOW|RTLD_LOCAL)`;
     the parent follows the log file, and on child exit 0 signals activation and waits up to 120 s
     for `[activate] done` in `/data/local/tmp/ksu-activate.log` (modified this boot) or
     `modules_done_this_boot`.
   - Optional self-update (`self_update_artifacts`, `su_daemon.c:2138-2287`): fetch
     `support/targets-v3.json` from `raw.githubusercontent.com/.../main/`, parse a tiny subset of
     JSON by string matching (`rmg_parse_feed`, 2035-2126), download with `/system/bin/curl -fsSL`,
     verify size, rename (3 attempts). Disabled with `RMG_SELF_UPDATE=0`.
   - Work-dir hygiene (`workdir_hygiene.h:52-58, 82-102`, `su_daemon.c:1123-1150`): `mkdir`,
     `chown 2000:2000`, `chmod 0771`, `restorecon -RF /data/local/tmp || chcon
     u:object_r:shell_data_file:s0` (because "KillLogger"-class add-ons `rm -rf /data/local/tmp*`
     and relabel it `system_data_file`); stale-artifact cleanup keyed by boot_id
     (`workdir_hygiene.h:131-205`). `heal_work_dir` in the daemon deliberately does **not** call
     `setxattr(security.selinux)` — the comment explains that a policy-touching syscall kills a
     UMH helper (it runs in kernel-thread context without a normal subject label).
8. **Stability machinery** (`affinity.h`, `core_ctl.h`, `util.c`, `main.c`).
   - Affinity: SM8550 topology (cpu0-2 A510, cpu3-6 A715, cpu7 X3) is probed by trial pinning
     (`affinity_cpu_usable`, `affinity.h:57-74`) because the prime core returns EINVAL; fallback
     from cpufreq; env overrides `RMG_NO_AFFINITY`, `RMG_CONSUMER_CORE`, `RMG_TIMING_CORE`,
     `RMG_WAITER_CORE` (`affinity_detect`, `affinity.h:76-264`).
   - `core_ctl.h:221-330`: parses Samsung's `core_ctl` global state ("Paused"/"Not preferred"),
     ranks candidates by capacity, then max freq, then lowest cpu; fail-open if unreadable.
     Rationale in the header: cpu5/cpu6 are flipped by core_ctl and CPU theft during the
     choreography caused ~50 % panics.
   - Waker crew (`rmg_waker_start/relocate/stop`, `util.c:417-490`) keeps a core awake during the
     choreography; `RMG_PIN_GATE_WAIT_SEC` default 180.
   - Diagnostics: `rmg_diag()` writes its own fsync'd file; `RMG_DEBUG_LOGCAT=1` mirrors every
     message to logcat tag `RMG_EXPLOIT` (`rmg_pr_out`, `kernelsnitch/utils.h`; `README.md:55-59`)
     so the failure point of a panic is visible in the last logcat line; `durable_log_checkpoint`
     (`main.c:33`) writes stage checkpoints.
   - `run_exploit` returns 0 success, **2 = race lost, safe to retry**, **1 = dirty, unsafe to
     retry** (`main.c:1080-1092`).
9. **App-side "DirtyFrag" route (HZIJ only)** (`DirtyFragRunner.kt`, `UniversalRoot.kt`,
   prebuilt `libdfroot.so`; `UniversalRoot.kt` comments name `app/src/main/cpp/dfroot/` and
   upstream `https://github.com/diabl0w/DFRoot`, but that source directory is not tracked in this
   tree — only the CMake file, `native_probe.c` and the `.so` are).
   - A second chain labelled CVE-2026-43284 that runs from the ordinary app process (no shell
     step): an unprivileged `IpSecManager` transform (UDP-encap socket, SPI loopback, AES-CBC key,
     HMAC-SHA256 ICV) makes the kernel decrypt ESP packets into the page cache of vendor files the
     native side splices; the module bytes are patched into that file's page cache and `insmod`
     loads them from the named path; the shellcode then runs `ksud ... late-load --allow-shell
     --package-name me.weishu.kernelsu` (foreground late-load; backgrounded late-load dies;
     requires the staged file to be readable `-r`, not executable `-x`, because of app_data_file
     SELinux).
   - Retry budget: one same-boot retry via device-protected SharedPreferences keyed by boot_id
     (`consumeArmedRetry`); success is only accepted on a live `su` probe (`SuProbe.isActive`,
     every 2 s up to 60 s), not on the native return code or a `/dev/df` marker.
   - `UniversalRoot.kt` documents the JNI contract: public (not `internal`, because Kotlin mangles
     `internal` names) `nativeRunAll(reporter, koTarget, encapPort, spi, aesCbcKey, hmacKey,
     icvLen, senderPort, packageName)`; `koTarget` chosen from `/vendor/lib64/libbinderdebug.so`,
     `libstagefrighthw.so`, `libstagefright_aidl_bufferpool2.so`; `packageName` travels through the
     module so KernelSU-Next/KernelSU variants can be served.
10. **`native_probe.c`** (`app/src/main/cpp/native_probe.c`): JNI probe returning uid/euid/gid/egid,
    SELinux context (from `/proc/self/attr/current`), page size, whether `/sys/kernel/tracing/...`
    control/event files are openable; plus `append_kaslr_timing_probe` (lines 99-114): a pure
    userspace KASLR oracle — prefetch timing (`prfm pldl1keep` in a 1024-iteration loop around
    `mrs cntvct_el0` + `dsb sy/isb`) and syscall-register timing (`svc #0` with the candidate
    address in x0 and SYS_getpid in x8), 32 iterations per candidate, 128 samples sorted and the
    lowest 16 averaged, scanning `0xffffffc080000000 + off`, off in `0..0x1f0000` step `0x10000`.
11. **Auto-root on boot** (`README.md:73-124`, `RootOnBootService.kt`, `BootReceiver.kt`,
    `LocalAdbClient.kt`, `AdbKeyManager.kt`, `Spake2.kt`): BOOT_COMPLETED -> foreground service
    with wake lock `rmg:RootOnBoot` -> `Settings.Global.adb_wifi_enabled = 1` (WRITE_SECURE_SETTINGS
    is gone after reboot, so this uses the wireless-debugging daemon's real property/service path
    per the app code) -> connects to the phone's own adbd on 127.0.0.1 with a pre-registered key
    (RSA; `LocalAdbClient.kt`, plus SPAKE2 pairing support for the Android 11+ pairing UI) ->
    stages payloads to `/data/local/tmp` -> runs the exploit in `u:r:shell:s0` with env
    `SLIDE_SOURCE=tracefs`, `RMG_PIN_GATE_WAIT_SEC=180`, `EXPLOIT_ATTEMPTS=3`,
    `P0_ATTEMPT_TIMEOUT_SEC=115`, `EXPLOIT_ATTEMPT_TIMEOUT_SEC=600` -> on failure schedules reboot
    retry up to 6 boots x 3 attempts; on success the root daemon late-loads KernelSU, the keeper
    applies modules, restarts zygote only when all stages succeed, writes a boot-scoped done
    marker, and the service soft-reboots (~5 s) after a module-apply tap.
    `RootStatusProbe` (`RootStatusProbe.kt:51-99`) gates the pipeline with `isRootLiveThisBoot`:
    live probe OR a per-boot "install_receipt" (boot_id + verified) in device-protected prefs,
    because early-boot probes race ksud late-load.

### 2.4 Supported payloads and the feed

`support/targets-v3.json` (schemaVersion 3) has four entries:
- `bootstrap-selfupdate-f946b-F946BXXS7GZE5` (models `SM-F9999`, kernel 5.15.189) — a mirror
  entry so pre-fix self-update clients fetch the Fold5 binaries;
- `f946b-F946BXXS7GZE5` (SM-F946B, 5.15.189, firmware `F946BXXS7GZE5`);
- `f946b-F946BXXS7GZH2` (SM-F946B, 5.15.189, firmware `F946BXXS7GZH2`, plus GZE5) with detailed
  notes on the timer-cascade bridge, repeat-entry idempotence (fresh creds AND live socket),
  KSU llseek repair and env-gated dormant v14/poison paths;
- `f946b-F946BXXU7HZIJ` (SM-F946B, 5.15.194).
All entries have `slideSource: "tracefs"`.

### 2.5 KernelSU integration (`kernelsu/README.md`, feed notes)

- KernelSU v3.3.1 commit `0c0fdb960178fa12d80d6cbcfdcb6ad8be6a865d` (KSU_VERSION 32680, UAPI 5),
  built per target (vermagic `abF946BXXS7GZE5` / `GZH2` / `HZIJ`), 421824 B `.ko`, `ksud-*-kdp`.
- Why Samsung needs a patch: stock KernelSU crashes or is rejected on these devices —
  KDP-protected cred refcount, RKP syscall table write protection, DEFEX task cred tuple checks,
  late-load path `/data/adb/ksud`, and an `ashmem` llseek repair hook (`samsung_ashmem`).
  Patch: `kernelsu/patches/KernelSU-v3.3.1-samsung-kdp-rkp-defex-ashmem.patch` (54479 B,
  16 files, 1026+/59- per `REBASE-REBUILD-GUIDE.md:63`). Versioned artifacts for 5.15.189 and
  5.15.194 only; "all other targets removed 2026-08-29 due to SVE codegen".
- The repository contains the `.ko` and `ksud` binaries plus the patch and a source tarball
  (`dist/kernelsu-v3.3.1-src.tar.gz`), not a full kernel-module source tree.

### 2.6 Samsung OEM-unlock audit (`docs/oem-unlock-f946b-audit.md`, read-only, IDA)

- Files: ABL `linuxloader` PE, Samsung's `IsUnlocked`/`SetUnlocked`, a neutered policy stub
  `sub_CC260`, `sub_DA090 BLInitToken` requiring an `"ENG"` magic token, a steady token at
  `@20480` of length `0x11000`, a TA trustlet (`BLEmProcess`) filling the mode bitmap, and the
  `devinfo+0xD` sync block that forces a userdata wipe on change.
- Verdict (lines 83-95): every route ends at a TA-signed token, Samsung signatures, or a policy
  stub; **no on-device injection point** for unlock mode 3; writing the sync block risks a hard
  brick and is "not attempted, not recommended". Follow-up (97-109) exhausts the remaining
  surfaces. This is an audit of a different vendor than ours, useful only as a model of what an
  unlock-persistence path can look like.

---

## 3. Applicability to our project

Our current state (for context): `root\exploit\vsmart_kgsl_root.c` (v3, 2074 lines) targets
Vsmart Joy 4 "juniper", Qualcomm SM6125, Android 10 / API 29, kernel 4.14.117-perf. KGSL GPU UAF
-> reclaim `task_struct` page -> find CPU page-table page via the GPU mapping -> PTE alias window
-> calibrate the linear map via `kimage_voffset`/`memstart_addr` -> in-place cred patch (keeping
every pointer including `session_keyring`) -> uid-0 daemon on abstract socket `juniper_rootd`
(`setsid`, `PR_SET_PDEATHSIG(0)`, SELinux permissive via `/sys/fs/selinux/enforce` and/or the
page-table path) -> `su` client. v3 is verified working (`v3_run.log`: `ROOT_OK`,
`CRED_PATCH_CONFIRMED`, `SELINUX_PERMISSIVE_CONFIRMED`, `ROOT_DAEMON_DETACHED`).

### 3.0 Already adopted from this repo in v2/v3 (do not double-count)

- The su wire protocol shaped after `su_daemon.c` (`vsmart_kgsl_root.c:104-115`: magic
  `0x4a523235`/`0x4a523236`, version 2, argc 256, envc 512, max string 65536, max request 1 MiB,
  `JUNIPER_PASSED_FDS 4`), SCM_RIGHTS fd passing (`1115-1171`), bounded vector recv (`1185-1209`),
  `SO_PEERCRED` allowlist uid 0/2000 (`1309-1310`), creds sentinel with `boot_id` and fsync
  (`1232-1255`), `jdiag` append+fsync (`1067-1085`), `setsid`/`PR_SET_PDEATHSIG(0)` daemon detach
  (`1417`, `1472`), daemon liveness probe and idempotent `ROOT_DAEMON_ALREADY_RUNNING`
  (`1257-1294`, `495-500`), per-boot SELinux confirmation (`1484-1495`, `1968-2036`).
- `agent_payloads_review.md` (v2 review, same commit `7ab885d`) already ranked the broader
  A1-A11 / P0-P3 list; `agent_app_review.md` already evaluated the auto-root app for Android 10
  (Design A: app self-executes bundled exploit via `nativeLibraryDir`; Design B: local adbd TCP
  with legacy RSA auth; Design C: Termux; plus the three patches Android 10 would need: peer-uid
  allowlist, parent selinuxfs EACCES, `SPRAY_INITIAL 13600` near `RLIMIT_NPROC 13681`).
- The items below are the ones still relevant to v3 as it stands and to the ABL unlock work.

### 3.1 Temp root — reliability and diagnostics

| # | Idea (source) | Why it fits us | Concrete adaptation |
|---|---|---|---|
| R1 | **Fork/clone probe child with poll + kill deadline around a primitive that can hang or fault** — `umh_read64` (`root.c:225-304`) forks, polls 4 s, kills the child; tries two sources and reports which (`H`/`C`/`x`). | Our PTE window reads/writes are raw userland loads/stores through a corrupted PTE. A wrong PFN or unmapped physical page becomes a synchronous external abort or SIGSEGV that kills the whole exploit after the race is already won (we saw crashes in earlier RAMOOPs logs). | Wrap each risky window dereference in a `clone(CLONE_VM)` child (own stack, no `CLONE_THREAD`) or `fork` after the window is mapped; parent `waitpid` with a 1-4 s deadline, kills on timeout, and classifies exit status. Keep the parent's mm intact so cleanup still runs. The child inherits the window mapping, so the dereference itself is identical. |
| R2 | **Retry-safety classification** — `run_exploit` returns 0 / 2 (race lost, safe to retry) / 1 (dirty, do not retry) (`main.c:1080-1092`). | Our `main()` retries only the KGSL race (`attempt()` loop, `vsmart_kgsl_root.c:508-524`); once the race is won, any later failure ends with rc 1. Some failures (memory-pressure allocation, `gpu_setup`, self-test, spray `< 100`) happen before any kernel state is modified and are safe to retry; others (after `pte_window_open`/GPU writes) are dirty. | Give `run_exploit` an out-parameter or three-valued return: "clean failure before first kernel write" -> retry the race loop; "dirty" -> stop and report. This is especially useful if the race is cheap but the choreography fails early. |
| R3 | **Readback-verified restore + terminal latch** — `root_restore64` (`root.c:321-331`), pipe-buffer restore verified by readback+memcmp with a `g_io_restore_failed` latch (`pipe.c:1486-1651`), `.text` write probe that writes back the same bytes ("safe-first", `root.c:1943+`). | Our `pte_window_close` (`765-802`) rewrites the candidate PTE slot to its original value through the GPU. If that restore silently fails, the process's page tables stay corrupted and any retry reuses a broken state. | After restoring PTE slot 1, read back the PTE page through the GPU and compare with `original`; on mismatch set a terminal flag and never retry another candidate in this process. Similarly verify the `mprotect`/`msync` side effects of `pte_window_open/map`. |
| R4 | **Idempotence gate on fresh credentials AND live socket** — GZH2 feed notes rev 2/rev 4: "fresh creds AND live socket; creds alone may outlive their daemon"; `try_cfi_stage` `root_already_live` gate (`fops.c:668-677`); `prepare_root_socket` returns `-2` when alive (`vsmart_kgsl_root.c:1279-1280`). | We already check the socket at start (`495-500`) and write `boot_id` into the sentinel (`1232-1255`). The remaining gap is a reader that treats the sentinel alone as root; the RMG rev-4 note is direct evidence that a creds file can outlive its daemon. | Have any "is rooted" consumer require both: sentinel `boot_id == current boot_id` AND a live `A` handshake on `juniper_rootd`. Treat a stale sentinel as "no root" and clean it. |
| R5 | **Boot-scoped runtime artifacts and stale cleanup** — `ksu_*_this_boot` markers keyed by `/proc/sys/kernel/random/boot_id` (`common.h:756-785`, `816-887`), `rmg_unlink_boot_scoped_marker` / `rmg_cleanup_stale_runtime_artifacts` (`workdir_hygiene.h:131-205`). | We have `/data/local/tmp/juniper_root.creds`, `juniper_root_diag.log`, and kernel files at `/data/local/tmp` that survive reboot. | At startup, if the sentinel's `boot_id` differs from the current one, unlink it and the diag file (or rotate diag by boot_id); leave no stale state that could confuse a later run. |
| R6 | **CPU pinning gate + waker against migration/idle** — `rmg_pin_gate_wait` (`util.c:353`), `rmg_waker_start/relocate/stop` (`util.c:417-490`), `affinity_detect` (`affinity.h:76-264`), `core_ctl.h:221-330`; env overrides `RMG_NO_AFFINITY`, `RMG_CONSUMER_CORE`, `RMG_TIMING_CORE`, `RMG_WAITER_CORE`. | Our exploit has no `sched_setaffinity` anywhere (grep confirms). The KGSL race is timing-sensitive; on SM6125 (4x Kryo 260 Gold/A73-class + 4x Silver/A53-class) migrations between clusters and deep idle during the 20-attempt loop can only add variance. We are also already in the exploit as uid 2000, so pinning is allowed without CAP_SYS_NICE. | Pin the exploit process to one big core after the race (and optionally during the race), keep a busy spinner thread on another core so the big cluster does not idle-gate, and expose the core choice via env (`JUNIPER_CORE`, `JUNIPER_NO_AFFINITY`). Read the available cores from `/sys/devices/system/cpu/cpu*/cpufreq/cpuinfo_max_freq` rather than hard-coding SM8550 topology. |
| R7 | **Env-tunable timing knobs for on-device diagnosis without rebuild** — `FUTEX_TRIGGER`, `SLIDE_ONLY`, `P0_ONLY`, `ROOT_CP`, `ROOT_CPIPE`, `ROOT_LEGACY`, `ROOT_TW`, `ROOT_PIPE`, `EXPLOIT_ATTEMPTS`, `P0_ATTEMPT_TIMEOUT_SEC`, `EXPLOIT_ATTEMPT_TIMEOUT_SEC`, `SLIDE_SOURCE`, `RMG_DEBUG_LOGCAT`, `RMG_SELF_UPDATE` (`README.md:55-59, 83-106`; `main.c:651-1093`). | We already have `JUNIPER_ATTEMPTS` and `JUNIPER_DELAY_US` (`478-481`). Earlier chicken-and-egg debugging (e.g. which base the `SELINUX_ENFORCING_CANDIDATE` probe tried in `v23_run.log`) is faster with knobs. | Add `JUNIPER_SKIP=<phase>` / `JUNIPER_ONLY=<phase>` style early-exit knobs for the post-race stages, and a `JUNIPER_DIAG_LOGCAT=1` mirror that also writes to logcat (Android 10 shell may write to logd via `/dev/socket/logdw`; if not available, no harm). |
| R8 | **Size the spray from measured slab state, with backoff for lagging counters** — `/proc/slabinfo` reasoning in `common.h:182-203` (`PIPE_DRAIN_SLABS 15`, `PIPE_RECLAIM_SLABS 40`, "kmalloc-1k 205 free objects, need > free count"); `slabinfo_read` / `wait_for_slab_drop` (`pipe.c:759-860`, with the comment that counters lag behind the per-node reclaim list drained by a workqueue, so a single read after close is a coin flip); `slab_cache_guard` (`pipe.c:1796-2034`); "slabinfo backoff" in the GZH2 note. | Our v3 uses fixed `MMAP_SPRAY_COUNT 12000`, `SPRAY_INITIAL 13600`, `SPRAY_MAX 20000` (`vsmart_kgsl_root.c:93-102`) tuned once for this device. `/proc/slabinfo` is likely root-only on Android 10 for uid 2000, so this is conditional. | If `/proc/slabinfo` is readable in our shell context, use the free-object count for `task_struct`/`mm_struct`/page-table caches to compute the spray target (with the "wait for the count to move" polling pattern), and fall back to the fixed constants when unreadable. If it is not readable, record that and skip. |
| R9 | **Work-dir hygiene and the "no LSM-hook syscalls in UMH context" rule** — `workdir_hygiene.h:52-58, 82-102` (restorecon/chcon to `shell_data_file`); `su_daemon.c:1123-1150` comment explaining why `setxattr(security.selinux)` is omitted in the UMH path; `rmg_diagnose_work_dir` (`104-123`). | Our daemon runs in its own normal task context (not UMH), so the `setxattr` restriction does not apply to it. But if we ever add a `call_usermodehelper`-style stage (ironically, the path RMG uses), any policy-hook syscall (`setxattr` on `security.*`) there must be avoided. | Keep the rule documented next to `juniper_rootd` if a UMH stage is ever added. For work-dir artifacts, chmod/chown in the shell context is enough on Android 10 `/data/local/tmp`. |
| R10 | **Supervisor pattern for the runner** — `payload_runner_main` (`su_daemon.c:2289-2450`): fork session-leader child, `PR_SET_PDEATHSIG 0`, follow its log file with 100 ms poll and `waitpid(WNOHANG)`, drain after exit; bounded 120 s wait for the activation-done marker. | Our daemon parent exits after the fork (`ROOT_DAEMON_DETACHED`); the phone-side runner is adb shell. If we ever build the "auto re-root" app for Android 10 (Design A in `agent_app_review.md`), this is the runner shape to reuse. | Reuse the log-follow + bounded-marker-wait shape in the Android 10 app's native runner. |

### 3.2 Temp root — cred handling and SELinux

| # | Idea (source) | Applicability |
|---|---|---|
| C1 | **Two-window cross-validated reads for a flaky AAR** — `modprobe_path_root_attempt` reads 24 bytes at `addr` and at `addr-1` and cross-checks (`root.c:1965-2448`); low-by-one repair by rewriting at `addr-1` with the duplicated path. | Our PTE window reads are hardware-exact (plain loads after the PTE redirect), so the read itself is reliable; the risky part is the redirect. Apply the same idea at the PTE-slot level: confirm the alias by reading a known signature from two slots (we already compare two sprayed PTEs in `find_pte_alias`), and never trust a single window read as a success criterion. |
| C2 | **Invariant-checked cred target and never swap pointers** — RMG's `root_cred_patch_attempt` (`root.c:1532-1920`) walks `init_task.tasks`, checks `usage == 2`, `prio == 120`, `comm == "swapper/0"`, `init_cred` signatures before acting; our own v3 does the better thing: in-place patch of the selected task's own cred (`vsmart_kgsl_root.c:809-907`, sanity on `usage`/`uid`/`session_keyring`/`user_ns`, readback verify, keeps `usage`, full caps, keeps pointers) so `session_keyring` (fscrypt) survives. | Nothing to port; our approach is strictly better than RMG's blocked cred patch (which is default-off and panics on GZE5 because the task slab is unreachable). Do not port their `init_task` walk. |
| C3 | **SELinux permissive flip via the primitive is optional and verified by `/sys/fs/selinux/enforce` readback** — `ROOT_MP_SELINUX_OFF` opt-in (`root.c:1965-2448`), `selinux_enforcing_boot`/`selinux_state.enforcing` offsets documented as RANDSTRUCT-uncertain (`docs/SM-F946B.md:42-131`, `docs/f946b-offset-memory.md`). | We already read back `/sys/fs/selinux/enforce` and print `SELINUX_PERMISSIVE_CONFIRMED` (`vsmart_kgsl_root.c:1958-1974, 2017-2036`). RMG's lesson is to treat the enforcing location as unknown until confirmed and to make the flip opt-in: keep our behavior of attempting the direct `/sys/fs/selinux/enforce` write first and only falling back to the page-table base probe (our `disable_selinux_via_pagetables`, `909-971`). |
| C4 | **The file mode/ownership of the credential sentinel** — `umh_main` writes `temp_su.creds` with `fchmod 0644` + fsync (`su_daemon.c:1754-1854`); `mark_modules_done` chowns 2000:2000 mode 0644 (`su_daemon.c:1066-1091`). | Ours is already 0644 + fsync (`1246-1253`). Nothing new. |

### 3.3 Temp root — post-exploitation / KernelSU / app (mostly N/A)

- KernelSU late-load, KDP/RKP/DEFEX patches, module activation, zygote bounce, `vectord`,
  manager exemptions: **Samsung-only**; our device has no KernelSU and a temporary uid-0 daemon is
  the product (`v3` has no persistence). Do not port.
- The allocation keeper (`main.c:211-453`) exists to keep the reclaimed kernel pages alive after
  root; our root does not depend on a surviving reclaimed page (the cred patch is in-place), so it
  is not needed.
- The hold-fds protocol (`su_daemon.c:502-563`, abstract socket `cve43499_roothold`) exists so
  user-space can pin kernel objects for the exploit's lifetime; we have no equivalent need.
- Auto-root-on-boot app: already assessed in `agent_app_review.md`; RMG's app itself requires
  Android 13 (minSdk 33) and Samsung wireless-debugging specifics.

### 3.4 Client protocol deltas still worth considering

Our v2/v3 protocol is a subset of `su_daemon.c` (`JUNIPER_PASSED_FDS 4`: stdin, stdout, stderr,
cwd; RMG passes 5 with an io socketpair used for the PTY pump). Remaining deltas:
- **Interactive PTY mode** (`su_daemon.c:1351-1521`, `1469-1521`): fork + setsid + slave pty +
  termios + `TIOCSWINSZ` + `TIOCSCTTY`, bidirectional pump with SIGHUP on client loss. Only worth
  adding if an interactive shell on the phone is wanted; our `su -c` and stdin piping cover scripted
  use.
- **Tty state capture** (`su_tty_state` in the request header, `client_send_request`
  `su_daemon.c:1523-1557`): only relevant with PTY mode.
- **`--late-load` / `--apply-modules` control commands** (`serve_one`, `su_daemon.c:1630-1676`):
  KernelSU-specific.
- **`set_root_env`** (`su_daemon.c:244-258`): ours sets PATH/HOME/USER/LOGNAME/HOSTNAME/ANDROID_*;
  RMG additionally sets `HOME=/data/local/tmp`, identical. No change needed.

### 3.5 For the ABL unlock work (`root\abl_dec\agent_exploit_design.md`)

The repos contain no ABL code; the applicability is methodological:

1. **`docs/oem-unlock-f946b-audit.md` as a cautionary model of unlock persistence.**
   Samsung's ABL gates unlock on a TA-signed token (`BLInitToken` requires an `"ENG"` magic token,
   `@20480` len `0x11000`), fills its mode bitmap in a trustlet (`BLEmProcess`), has a neutered
   policy stub (`sub_CC260`), and a `devinfo+0xD` sync block that forces a userdata wipe when the
   unlock state changes. Their verdict: no on-device injection point; writing the block is
   destructive. Our design's own "boot-time re-init persistence trap" (§4.4) and "what a wrong
   guess costs" (§2.7) are the same class of hazard on a different vendor: before writing
   `byte_6A985`, verify by static analysis that (a) there is no signed-token re-derivation or
   checksum over the device-info block at boot that would detect or revert the edit, and (b) there
   is no "unlock state changed -> wipe" branch like Samsung's sync block. The audit's method
   (enumerate every setter of the unlock byte, every consumer of the token, identify neutered
   stubs) is directly reusable as a checklist for the Vsmart ABL functions we have already
   identified.
2. **Structured address-free oracles.** RMG's P0 physical oracle (`slide_app.c:2200-2358`) plays
   the same role as our calibration oracles A/B/C: guess an unknown base among a small candidate
   set, then confirm with a content fingerprint (`p0_fingerprint.h`, hashed/known bytes from the
   vmlinux) rather than a crash-prone read. If any of our ABL oracles can be re-expressed as
   "write a candidate pointer, observe a non-destructive side effect (error code / returned
   bytes / timing), compare against a known-content fingerprint", it reduces the number of shots
   that risk a wrong-pointer crash.
3. **Timing/prefetch oracle in `native_probe.c:99-114`** is a reminder that a cached-vs-uncached
   or prefetch timing difference can resolve a base address from a totally unprivileged context.
   In fastboot there is no `cntvct_el0`/prefetch primitive available to the host, so this is not
   directly usable; note it only as a design idea if a post-boot component is ever involved.
4. **Per-boot retry budget in device-protected storage** (`DirtyFragRunner.kt`,
   `consumeArmedRetry` keyed by box_id) is a pattern for a phone-side "one attempt per boot"
   guard if an unlock step ever runs from an app.

### 3.6 What NOT to port

- All hard-coded Fold5 offsets (`target.h`, `p0_fingerprint.h`, event ID 108, worker caller
  `0x10db44`, `nfc_llcp_sdreq_timer` offset, `MODPROBE_PATH_OFF`, etc.) and the SM8550
  affinity/core_ctl tables.
- The KernelSU KDP/RKP/DEFEX patch and Samsung `samsung_ashmem` repair.
- The Samsung ABL unlock route (audit concluded it is a dead end; do not write their devinfo
  sync block).
- The app: minSdk 33, wireless-debugging pairing, Samsung zygote/vectord flows, the checked-in
  `release-v2.keystore` (never reuse it).
- Env-gated / documented-broken paths: `ROOT_CP` cred patch (default off, panics), `ROOT_PIPE`
  (F_SETPIPE_SZ refused), `FUTEX_TRIGGER` (v14 not wired live), legacy workqueue route.
- Any `setxattr(security.selinux)` from a UMH-context process (`su_daemon.c:1123-1150`).

---

## 4. Caveats

1. **Squashed history.** Both clones have exactly one commit; `git log`/`git blame` beyond that is
   impossible. The payload README references earlier commits (`17c7040`, `5efc56e`) and "~120
   commits" that are not in this clone, so claims about what changed when cannot be verified here.
2. **Future-dated metadata.** Commit dates are 2026-10-20, the "CVE-2026-43499" / "CVE-2026-43284"
   numbers are the repo's own labels (not checked against any CVE database), and the device
   claims ("device-verified", "9+ boots") are the authors' statements as recorded in
   `README.md`/`docs/`/feed notes — not independently verified by this study.
3. **Binaries, not sources, are the shipped objects.** `artifacts/`, `dist/`, `kernelsu/`, app
   `jniLibs/` and `assets/ksud-hzij` are committed ELF blobs. `release.yml` says rebuilds are not
   byte-identical (ThinLTO) and the committed blobs are the verified bits. The generic
   `artifacts/cve-2026-43499*` files (98696/121280/43344) do not correspond to any `src/targets`
   directory in this tree; `src/offset.h`'s default target (`pa3q-S938NKSUACZF1`) is absent.
4. **GZH2 has no source target directory** in this tree (only GZE5 and HZIJ under
   `src/targets/`), and CI builds only GZE5 and HZIJ; GZH2 binaries/feed entry exist but are not
   rebuildable with `make TARGET=...` as checked in. The GZH2 `.ko` is 421824 B, same size as
   GZE5's, while its ksud differs.
5. **License split.** Top-level LICENSEs are Apache-2.0. KernelSU is GPL-2.0; the repo ships the
   patch, built `.ko`s and `ksud` binaries and a KernelSU source tarball
   (`dist/kernelsu-v3.3.1-src.tar.gz`) but not the target kernel source the module builds against,
   so redistribution of the `.ko`s would carry GPL obligations. Our own `vsmart_kgsl_root.c:104`
   already carries an Apache-2.0 attribution comment for the protocol shape.
6. **Checked-in signing keystore.** `app/release-v2.keystore` (2674 B) is committed. Do not reuse
   it for anything of ours; note it as a hygiene defect of the upstream repo.
7. **Non-UTF-8 doc.** `docs/stability-notes-f946b.md` contains non-UTF-8 bytes; it was only read,
   never edited.
8. **Unproven / dormant paths.** `ROOT_CP`, `ROOT_PIPE`, `FUTEX_TRIGGER`, `ROOT_LEGACY`,
   `ROOT_TW`, `FUTEX_TRIGGER` are env-gated and described as dormant; the HZIJ app route is
   documented as "e2e pending". Treat the docs' claims about these as unverified. The
   `oem-unlock-f946b-audit.md` verdict is "not attempted, not recommended".
9. **Payload repo is not our codebase.** It is a third-party, single-maintainer repository with
   device-specific hard-coded kernel offsets that would break on any other firmware; only ideas and
   patterns should be borrowed, not tables.
10. **No phone or adb was used in this study.** Everything above is from repository contents and
    our own local project files; no live claims were re-verified.

---

## 5. Quick reference: file:line index

| Topic | Location |
|---|---|
| Su wire protocol constants / header / fds / vectors | `Root-My-Galaxy-Payloads/src/su_daemon.c:189-197, 244-258, 326-420, 449-484, 1523-1557` |
| UMH entry, creds sentinel | `su_daemon.c:1754-1854` |
| Daemon main, serve_one, peer uid, hold-fds, PTY | `su_daemon.c:1624-1676, 1678-1752, 530-563, 1469-1521` |
| KernelSU late-load, verify, su probe, activation, apply script | `su_daemon.c:48-184, 688-780, 791-870, 952-1004, 1030-1091, 1152-1268, 1270-1306` |
| Payload runner (`--run-payload`) | `su_daemon.c:2289-2450` |
| Self-update / feed parser | `su_daemon.c:2035-2126, 2138-2287` |
| Exploit entry, keeper, retry codes | `main.c:33, 211-453, 651-1093` (pin gate 683/770; page 780; return codes 1080-1092) |
| KASLR tracefs leak | `slide.c:8-124 (trigger 77), 126-192, 194-216` |
| P0 / virtual / timing oracles | `slide_app.c:2200-2420`, `native_probe.c:99-114`, `kernelsnitch/kernelsnitch.h` |
| Stack writers (pselect/MCAST/sigreturn) | `slide_app.c:756-1400` |
| fops audit, llseek repair, install_child_root, CFI stage | `fops.c:49-167, 430-531, 532-659, 660-1126` |
| AAR/ARW helpers, fork+timeout read, restore verify | `root.c:146-200, 225-331` |
| modprobe_path attempt, triggers, script | `root.c:565-575, 913-1022, 1965-2448` |
| Static-work UMH cascade (CFI-valid 168-byte stub) | `root.c:19-120, 3483+` |
| Cred patch (default off) | `root.c:1532-1920` |
| Pipe physrw + restore latch | `pipe.c:1486-1651` |
| KernelSnitch, alloc/slab helpers | `pipe.c:126-140, 759-860, 1796-2034`; `kernelsnitch/*.h` |
| Boot-scoped markers, apply script, KSU liveness | `common.h:182-203, 361, 756-785, 795-887, 903-932, 954-1033` |
| Affinity, pin gate, waker, logging | `affinity.h`, `core_ctl.h:221-330`, `util.c:353, 417-490`, `kernelsnitch/utils.h:144-245` |
| Work-dir hygiene | `workdir_hygiene.h:52-58, 60-68, 82-102, 131-205`; `su_daemon.c:1123-1150` |
| Build flags, outputs | `Makefile:1-89`; `.github/workflows/release.yml` |
| Target offsets / struct offsets | `src/targets/f946b-F946BXXS7GZE5/target.h`; `docs/SM-F946B.md:42-131`; `docs/f946b-offset-memory.md` |
| Device notes, stability notes | `docs/SM-F946B.md`, `docs/stability-notes-f946b.md` |
| OEM-unlock audit | `docs/oem-unlock-f946b-audit.md:22-109` |
| Feed | `support/targets-v3.json` |
| KernelSU notes / patch | `kernelsu/README.md`, `kernelsu/patches/KernelSU-v3.3.1-samsung-kdp-rkp-defex-ashmem.patch` |
| App auto-root, probes, DirtyFrag, native probe | `app/src/main/java/dev/busung/s25uroot/{RootOnBootService,RootStatusProbe,SuProbe,DirtyFragRunner,UniversalRoot,LocalAdbClient}.kt`; `app/src/main/cpp/native_probe.c` |
| Our v3 counterpart | `root/exploit/vsmart_kgsl_root.c:104-115, 466-530, 744-971, 1067-1472, 1667-2074` |
| Our prior reviews | `root/exploit/agent_payloads_review.md`, `root/exploit/agent_app_review.md` |
| Our ABL design | `root/abl_dec/agent_exploit_design.md` (§2.5 oracles, §2.7 wrong-guess cost, §4.4 re-init trap) |
