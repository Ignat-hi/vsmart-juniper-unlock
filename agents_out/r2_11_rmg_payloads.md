# r2_11 — Root-My-Galaxy-Payloads: deep technical analysis (round 2)

Target: `C:\Users\Ignat\Downloads\Experiment\vsmart\refs\Root-My-Galaxy-Payloads`
(https://github.com/HyperRamzey/Root-My-Galaxy-Payloads), local HEAD `7ab885d`.
Date: 2026-12-20. Repo read-only, phone not touched.

## 0. Clone state

- `git fetch --all --prune` ran first; `git log --oneline HEAD..origin/HEAD` is empty —
  local HEAD `7ab885d` is `origin/main`. Nothing new, no `pull --ff-only` needed, tree clean.
- The repo is a squashed single-commit snapshot (round-1 caveats still apply: committed binaries
  are device-verified artifacts, not reproducible from the tree; GZH2 has no `src/targets` dir;
  `dist/` lacks an HZIJ subdir; `kernelsu/README.md` says "clean v3.3.0 checkout" while the patch
  and module are v3.3.1).

## 1. What the round-1 reviews already covered (not repeated here)

- `root/exploit/agent_payloads_review.md` — line-level review of `su_daemon.c` vs our
  `juniper_root` v2 channel (A1–A11: wire protocol, PTY, per-connection isolation, listener
  ownership, creds sentinel, diagnostics, child hygiene, supervisor, env knobs, dead code;
  P0–P3 fixes). Concludes the exploit core is untransferable and portable ideas are the
  daemon/channel patterns.
- `agents_out/11_rmg_repos.md` — repo inventory and architecture, stage list of the chain
  (tracefs `sched_blocked_reason` event 108, P0 oracle, KernelSnitch), feed `targets-v3.json`,
  KernelSU late-load, ABL/oem-unlock audit, applicability tables, file:line index.
- `root/exploit/agent_app_review_digest.md` — app-side integration (how the app stages payloads,
  Design A/B/C), Android 10 SELinux deltas, do-not-port list.
- `agents_out/r2_10_rmg_app.md` — round-2 app-side deep dive (sibling report).

This report adds what those did not: the source-level mechanism of the native payloads
(primitive, KASLR oracles, AAR/ARW, root-stage ordering, UMH cascade), the per-payload table, the
build toolchain, prerequisites/limits, and a line-level map onto our `vsmart_kgsl_root_v3.c`
(plus the unbuilt `vsmart_kgsl_root_v4.c`).

Read scope: `main.c`, `common.h`, `fops.c`, `slide.c`, `kernelsnitch/*`, `slide_app.c`
(1–88, 86–546, 680–1105, 1495–1975, 1973–2878), `root.c` (1–145, 225–470, 905–1025,
1530–2318, 3483–3695), `pipe.c` 3645–3980, `util.c` 880–925, 1120–1190, Makefile, 3 bat files,
README, all `docs/*.md`, `kernelsu/README.md`, support/tests/tools listings, CI. `pipe.c`
reclaim (216–1300), `util.c` page-prep (2217–3220) and `su_daemon.c` were read only at entry
point / via round-1.

## 2. Repo map and build toolchain

| area | what is in it |
|---|---|
| `src/*.c` (25.8k lines) | one shared exploit codebase, 3 link configurations: preload `.so` (non-APP), app `.so` (`-DAPP_PAYLOAD=1 -DSLIDE_STACK_WRITER=1`), root helper `su_daemon.c` PIE |
| `src/targets/<fw>/target.h` | per-firmware `#define` profile: feature switches, KSNITCH constants, struct/symbol offsets, P0 fingerprint (`p0_fingerprint.h`) |
| `docs/` | `SM-F946B.md` (offsets + tracefs event id derivation), `f946b-offset-memory.md` (66 verified offsets, run history), `PORTING.md` (how to derive a new target), `stability-notes-f946b.md`, `REBASE-REBUILD-GUIDE.md`, `oem-unlock-f946b-audit.md` |
| `kernelsu/` | 3 `.ko` (421 824 B each, `android13-5.15.189` GZE5/GZH2, `5.15.194` HZIJ), 3 `ksud-*-kdp` (5.4 MB, module stream embedded), Samsung patch (54 KB), `tools/audit_module_against_target.py`, `tools/extract_target_symvers.py`, `README.md` |
| `dist/`, `artifacts/` | release copies: top-level `cve-2026-43499` (98 696 B), `cve-2026-43499-app.so` (121 280 B), `cve-2026-43499-root` (43 344 B); per-firmware dirs; `dist/kernelsu/`; `dist/kernelsu-v3.3.1-src.tar.gz`(4 MB); `dist/support/targets-v3.json` |
| `support/` | `targets-v3.json` (schemaVersion 3; entries bootstrap-selfupdate, GZE5, GZH2, HZIJ; raw.githubusercontent URLs + sizes validated by app), `revive-vector.sh` (re-spawns the Vector daemon `vectord` after a zygote bounce), README |
| `tests/`, `tools/` | `workdir_probe_main.c` + `build_workdir_probe.bat`; `generate_target.py` (73 KB target-header generator), `generate_p0_fingerprint.pl`, `_hzij_btf_check.py`, `_merge_hzij_target.py` |
| `.github/workflows/` | `ci.yml` (builds GZE5 + HZIJ, greps Makefile for the optimisation-flag set, asserts aarch64 ELF), `release.yml` |

Build (Makefile, NDK r30 `30.0.15729638`, API 35, `aarch64-linux-android35-clang`):

- Common: `-O2 -g0 -Wall -Wextra -march=armv8-a+crc+crypto -mtune=cortex-a715 -flto=thin
  -ffunction-sections -fdata-sections -fomit-frame-pointer -fno-unwind-tables
  -fvisibility=hidden`, link `-flto=thin -Wl,--gc-sections -Wl,-O3`.
- `cve-2026-43499` and `cve-2026-43499-app.so`: `-fPIC -shared -pthread -Wl,--no-as-needed -llog
  -Wl,--as-needed`; app adds `-DAPP_PAYLOAD=1 -DSLIDE_STACK_WRITER=1` (the second only for
  GZE5/HZIJ, Makefile:8–10).
- `cve-2026-43499-root`: `-fPIE -pie` from `su_daemon.c` only, `-ldl` (it `dlopen`s the payload
  under `--run-payload`, su_daemon.c:2441).
- `build_f946b.bat` / `build_f946b_poison.bat` / `build_workdir_probe.bat` hard-code the author's
  NDK path `C:\Users\admin\AppData\Local\Android\Sdk\ndk\30.0.15729638`; the poison bat adds
  `-DFUTEX_POISON_PROBE=1` into `build\f946b-poison` (a diagnostic build that deliberately
  corrupts the payload; never deployed).
- KernelSU side: Rust `ksud` must be SVE-free (`-C target-feature=+crc`, no `target-cpu` —
  but `-march=armv8-a+crc+crypto -mtune=cortex-a715` in C is tune-only), `.ko` built against
  the exact KMI with `__versions: 0` and manual relocation; `kernelsu/README.md` documents the
  checks (`audit_module_against_target.py`, `extract_target_symvers.py`).

Targets: only Galaxy Z Fold5 SM-F946B (SM8550-AC "Kalama", arm64, 4 KB pages):
GZE5 (`5.15.189-android13-8-33404244-abF946BXXS7GZE5`, Android 16, verified end-to-end),
GZH2 (`5.15.189`, Android 16, artifacts only, no source target dir), HZIJ (`5.15.194`,
Android 17; profile + KSU exist, app auto-root e2e "remaining gate"). `src/offset.h` defaults to
a third device (`pa3q-S938NKSUACZF1`) that no longer exists in `src/targets` — stale default.

## 3. Per-payload table

| artifact | built from | runs in / loaded by | technique | target | prerequisites |
|---|---|---|---|---|---|
| `cve-2026-43499` (98 696 B, non-APP preload `.so`) | `main.c util.c slide.c fops.c pipe.c root.c preload.c futex_pi_v14.c` | uid-2000 shell domain; `dlopen` by `cve-2026-43499-root --run-payload` (or app "preload" path) | tracefs-only slide (`slide.c`), pselect word-shift-3 stack writer, CFI ladder → `ashmem_misc.fops` hijack → configfs AAR/ARW → root via UMH (`modprobe_path`, else static-work cascade) | GZE5 (+GZH2 artifacts) | tracefs readable/writable by caller; exact target.h offsets; MCAST not used in this build |
| `cve-2026-43499-app.so` (121 280 B, `APP_PAYLOAD=1`) | same + `slide_app.c`, `-DSLIDE_STACK_WRITER=1` | app process (app domain), stale-state-free relaunch guarded by boot_id marker (`preload.c:79–130`) | tracefs slide → P0 physical oracle (KernelSnitch + controlled mm reclaim + `MCAST_JOIN_SOURCE_GROUP` stack writer at `MCAST_WAITER_OFF` 0x78 GZE5 / 0x68 HZIJ) → fops hijack → configfs AAR/ARW → root; keeper script late-loads KernelSU | GZE5, HZIJ | app-domain tracefs access OR KernelSnitch path; `APP_PHYS_P0_ORACLE=1`, BTF offsets, CFI-clang-compatible fake ops, `CVE43499_ROOT_HELPER` env |
| `cve-2026-43499-root` (43 344 B, PIE) | `su_daemon.c` | uid-2000 via adb/`--run-payload`; uid-0 `u:r:kernel:s0` as UMH `/data/local/tmp/... --umh <uid>` | runner + root daemon (`/data/local/tmp/temp_su.sock`, uid-2000 peers) + activation: creds sentinel, KernelSU late-load via `ksud-*-kdp`, module apply | GZE5/GZH2/HZIJ | helper path must be executable; `ksud` + `.ko` assets staged in `/data/local/tmp`; UMH `path`/`argv` in kernel `.data` |
| `kernelsu/android13-5.15.*_kernelsu-*.ko` | KernelSU v3.3.1 (0c0fdb96, 32680, UAPI 5) + Samsung patch | late-loaded into live kernel by `ksud-*-kdp` | LKM with Samsung KDP/RKP/DEFEX compat; kprobes (RKP blocks syscall-table writes) | exact vermagic per firmware | KDP/RKP/DEFEX patch, `__versions: 0`, manual relocation, KMI match; not ABI-stable across 5.15.189 vs 5.15.194 |
| `kernelsu/ksud-*-kdp` (5.4 MB) | Rust ksud + embedded `.ko` stream | shell or root (`--late-load`) | embeds `<kmi>_kernelsu.ko`, late-loads under exact vermagic; "crown-patched" cert hash to accept the mainline manager | per firmware | SVE-free build; cert hash tied to the manager APK |
| `support/targets-v3.json` | feed | app | boot-target selection, payload URLs + sizes | GZE5/GZH2/HZIJ/bootstrap | schemaVersion 3 |
| `support/revive-vector.sh` | shell | root/keeper after zygote bounce | restarts `org.matrix.vector.daemon.VectorDaemon` | GZE5 modules | runs only after root + KSU modules |
| poison build (`build_f946b_poison.bat`) | `-DFUTEX_POISON_PROBE=1`, `futex_pi_v14.c` | never deployed | diagnostic for the v14 futex-PI route | — | — |
| `tests/workdir_probe_main.c` | `build_workdir_probe.bat` | test | probes `/data/local/tmp` hygiene/addons | — | — |

## 4. Mechanism end to end (GZE5, as the code actually runs)

### 4.1 Choreography (`main.c`)

1. Boot-allocator quiet window / helper gate; `rmg_pin_gate_wait()` (default 180 s) waits for a
   legal perf-core placement (SM8550 core_ctl/WALT); waker crew + `affinity.h` keep tasks off
   halted cores during the sensitive phases. A boot-scoped marker (boot_id in
   `/data/local/tmp/.cve43499-writer-ran`, `preload.c:79–130`) refuses a second stack-writer run
   in the same boot because the futex/pipe state is dirty afterwards.
2. KASLR slide: tracefs first (`slide_leak_kernel_base` → `slide_tracefs_leak_kernel_base`), else
   P0 physical oracle, else the boot_id/nfulnl logger route, else a forced offset.
3. fops route: `app_trigger_fops_slide_route()` → `try_cfi_stage()` (fops.c): build
   `fake_fops`/`fake_task`/`fake_lock` in the reclaimed page, fire the stack writer (cfi_step
   ladder with coarse/fine delays `APP_FOPS_ROUTE_COARSE_DELAY_USEC` /
   `APP_FOPS_ROUTE_FINE_DELAY_TICKS`), which stores the `fake_fops` pointer into
   `ashmem_misc.fops` (`ASHMEM_MISC_FOPS_OFF 0x02bfcf28` = `ashmem_misc + 0x10`). A side effect
   is `fake_fops->llseek` being clobbered with the old `ashmem_misc.fops`; `audit_fake_fops_table`
   accepts `noop_llseek` / clobber / `ashmem_llseek`, and KSU's `samsung_ashmem` repairs it.
4. With the hijacked fops, `/dev/ashmem` becomes a configfs-style AAR/ARW: `read_iter =
   configfs_read_iter`, `write_iter = configfs_bin_write_iter`; the 128-byte ashmem name blob is
   shaped as `struct configfs_buffer` (0x80 B BTF).
5. Root stage, `install_child_root(fd)` (fops.c:532), in order:
   `ROOT_PIPE` (opt-in; measured unsatisfiable: `F_SETPIPE_SZ` refused 0/25 520 → 1-slot
   kmalloc-128 rings; the 784-byte walk rebooted on hardened usercopy) →
   `ROOT_CP` cred patch (opt-in; task slab unreachable, panics) → `ROOT_CPIPE` core_pattern
   (opt-in) → `modprobe_path_root_attempt()` (default) → `install_static_work_stage()` /
   `install_static_work_umh_root()` (pure-.data timer→work→UMH cascade, runs when modprobe is
   AVC-denied from `u:r:shell:s0`) → `ROOT_LEGACY` → `install_android_root()` (workqueue/PTY
   heap reads; panics; default off).
6. The helper the UMH runs (`cve-2026-43499-root --umh <uid>`) is uid 0 in
   `u:r:kernel:s0`: writes the creds sentinel, starts the su daemon, late-loads KernelSU, then
   the shell-context keeper runs `ksud post-fs-data/services/boot-completed`, optionally bounces
   zygote, revives `vectord`, writes the boot-scoped done marker, exempts the manager app.
7. A "keeper" process pins the reclaimed pages alive (`spawn_allocation_keeper`): the kernel stays
   dirty; killing the keeper frees the forged objects.

Stability: `rmg_diag()` writes an fsync'd durable log; `RMG_DEBUG_LOGCAT=1` mirrors every line
to logcat tag `RMG_EXPLOIT` (last line before a panic is the failure point, since the on-disk
tail is lost); return codes 0 ok / 2 race lost (retryable) / 1 dirty. Success attempts are
retried through a ladder (`EXPLOIT_ATTEMPTS`, pin-gate); the documented run succeeded with
tracefs slide `0x00138000` after two retries (docs/f946b-offset-memory.md).

### 4.2 The write primitive ("CVE-2026-43499" as implemented)

The repo contains no advisory or root-cause write-up; the label is its own and README calls it
"pipe-based" (historical — the pipe stage is now default-off). What the code actually does:

- Futex-PI waiter choreography (`slide_app.c:1495–1748`): a waiter thread holds PI futex A and
  calls `FUTEX_WAIT_REQUEUE_PI` on futex B targeting PI futex C with a 50 ms timeout; an owner
  thread locks C then blocks on A; the main thread calls `FUTEX_CMP_REQUEUE_PI` on B→C and gets
  `EDEADLK` ("deadlock-accepted"). The waiter then unlocks A (owner acquires it) and its
  `rt_mutex_waiter` — still reachable from the futex's PI waiter tree — sits in its kernel-stack
  frame. A consumer thread calls `sched_setattr()` on the waiter's tid from another CPU to
  trigger the PI chain walk at the right moment (with wchan/pselect-age guards, pinning and
  `cntvct_el0` fine delays).
- Stack-reuse writer: the waiter then performs a syscall that copies a user buffer onto the
  same kernel-stack slot, re-shaping the stale waiter:
  - `pselect6` fd_set copy at `SLIDE_PSELECT_WORD_SHIFT 3` (`PSELECT_ROUTE_NFDS 320`), or
  - `setsockopt(MCAST_JOIN_SOURCE_GROUP)` 0x108-byte `group_source_req` stack stamp
    (`MCAST_WAITER_OFF 0x78` GZE5 / `0x68` HZIJ; `-DSLIDE_STACK_WRITER=1` production build), or
  - `rt_sigreturn` forged `fpsimd_context` (`SIGRETURN_SVE_WAITER_OFF 0x28`).
- The 10–14 overwritten qwords are a forged `rt_mutex_waiter`/`rb_node`: `tree.parent`,
  `tree.right`, `tree.left`, `pi_tree.parent/right/left`, `task`, `lock`, `wake_state|prio`,
  `deadline`, `ww_ctx` (`prepare_slide_pselect_fdsets`, `slide_build_fake_waiter`,
  `put_fake_waiter`). The futex/rb-tree code then performs its store through those links,
  writing the forged pointer into the target address. Production mode is the "PI right child
  only" shape (`APP_PRODUCTION_STACK_PI_RIGHT_ONLY`): parent = `fake_fops`,
  target = `data_addr(ASHMEM_MISC_FOPS)`.
- A second, default-off route (`futex_pi_v14.c`, `FUTEX_TRIGGER`, `slide_set_store_target()`)
  reuses the same choreography to aim the store at `modprobe_path` directly; poison build only.

### 4.3 KASLR / kernel base discovery (four independent routes)

1. **tracefs ftrace caller leak** (`slide_app.c:86–537`; preload `slide.c`): requires
   `/sys/kernel/tracing` write access. Enables `sched/sched_blocked_reason`, checks its runtime
   event id equals `SLIDE_TRACEFS_EVENT_ID` (108 on GZE5; derived from `__start_ftrace_events`
   section index + Android dynamic event base 20), clears `trace`, triggers vfork (96×) and a
   4 MB write/fsync/unlink, stops tracing, reads every `per_cpu/cpuN/trace_pipe_raw` page and
   parses the ftrace page format (commit header, type_len/time_delta records, `event_id` at
   record+0, `caller` qword at record+16). Candidate slides = caller − (KIMAGE_TEXT_BASE +
   caller offset) for `worker_thread`'s idle-schedule return (`0x0010db44`) and vfork
   (`0x000c8fe4`), 32 KiB-granular, ≤ `slide_max_offset` 0x3f8000; exactly one candidate must
   collect hits (hit histogram, gate `candidate_count == 1`); trace/event state is restored and
   checked in every exit path. `slide_commit_stext()` validates the base alignment and range.
2. **P0 physical oracle** (`slide_app.c:1973–2360`, `pipe.c:3647–3980`): used when tracefs is
   unavailable or the slide is wrong. `prepare_p0_pipe_oracle()` fills `PIPE_RECLAIM` pipes with
   marker pages (`RMG-P0-PIPE`); the stack writer's forged rb-tree write is aimed at
   `struct page` candidates (`p0_gate_page_struct`, `p0_probe_page_struct`, computed from
   `P0_PAGE_OFFSET 0xffffff8000000000` + candidate physical slide); `verify_p0_pipe_oracle_gate`
   tees/reads the pipe pages and requires exactly one gate hit and zero changed pages (otherwise
   the kernel state is dirty → `-1`); `scan_p0_pipe_oracle()` reads the now-aliased page and
   scores 8 qwords at fixed offsets 0x000–0xe00 against `p0_fingerprints[]` (32 rows, slide
   0x000000–0x1f0000 step 0x10000, generated from the raw Image by
   `tools/generate_p0_fingerprint.pl`): requires `changed == 1`, `best >= 2` and
   `best > second`; `restore_p0_oracle_pages` zeroes `STRUCT_PAGE_COMPOUND_HEAD_OFF` via the
   configfs AAR/AW and verifies the readback. Fresh-session variants
   (`APP_REQUIRE_FRESH_P0_SESSION`, `APP_PHYS_VIRTUAL_BASE_ORACLE`) exist in `common.h` but are
   not enabled by the GZE5/HZIJ target.h.
3. **Virtual base pointer oracle** (`pipe.c:3904–3933`): with the AAR established, reads the
   qword at `data_addr(ASHMEM_MISC_FOPS)` from the aliased page — the live `ashmem_fops`
   pointer — base = pointer − `ASHMEM_FOPS_OFF` (a `.data` pointer leak needing no timing
   oracle once any AAR exists).
4. **boot_id / nfulnl_logger route** (non-P0 build, `slide_app.c:756–882, 1763–1816`): the
   pselect stack writer overwrites the `random_table` `boot_id` data pointer with
   `SLIDE_NFULNL_LOGGER_OBJECT + slide_p0_offset`, then reading `/proc/sys/kernel/random/boot_id`
   returns the first 8 bytes of `nfulnl_logger` (its `.name` pointer) as hex; stext = leaked −
   `SLIDE_NFULNL_LOGGER_NAME` offset. Also used as a write-window probe in the CFI ladder.

`data_addr()`/`text_addr()` (`util.c:1131–1179`): `text_addr(x) = kaslr_base + (x −
KIMAGE_TEXT_BASE)`; `data_direct_addr(x) = PAGE_OFFSET + (x − KIMAGE_TEXT_BASE)` (linear alias,
no slide term because `memstart_addr` cancels: `kimg_linear_alias`); `data_addr()` switches from
the linear form to the image form once `data_addr_canonical` is set by the fops slide route —
several run-time bugs in the source comments are exactly this distinction.

### 4.4 KernelSnitch (futex hash timing side channel)

`src/kernelsnitch/kernelsnitch.h`, `futex_hash.h`, `timeutils.h`, `utils.h`.

- Private futex key = `(mm pointer, uaddr, offset)`; the bucket index is a jhash2 over the key
  (same hash the kernel uses). Two user futexes collide iff their keys hash to the same bucket.
- `__increase()` piles waiters into one bucket (4096+ threads) to stretch the chain;
  `__measure()` times a futex op with `cntvct_el0`; a colliding user address makes the chain
  longer (threshold ×5 baseline, `KERNELSNITCH_THRESHOLD_MULT`), confirmed by majority vote
  over `SLIDE_KSNITCH_REPEAT_MEASUREMENT` 64 × `AVERAGE` 8.
- `kernelsnitch_find_collisions()` finds `KSNITCH_COLLISIONS 4` mutually colliding user
  addresses; `kernelsnitch_bruteforce()` then scans candidate `mm_struct` pointers over the
  direct map with `MM_STRUCT_SZ 0x400`, slab order `MM_ORDER 3` (0x2000), computing
  `futex_hash(candidate_mm, addr)` for each colliding address and requiring all to match —
  yielding the caller's own `mm_struct` kernel address.
- Use in the payload: `collect_controlled_mm_group()` (`util.c:1780`) uses the leaked
  `mm_struct` to reclaim/drain the mm slab and establish a known-address user-controlled page
  (the "bank" holding `fake_fops`, `fake_task`, `fake_lock`, `fake_w0`, the forged waiter)
  whose kernel address is trustworthy enough to be a `struct page *`/rb-node target. No
  `/proc/kallsyms`, no prefetch, no perf — pure futex timing; needs `sched_setattr` uclamp,
  CPU pinning (`affinity.h`) and an MTE-free/u-tagged layout (MTE off on these devices;
  `KERNELSNITCH_MTE_ENABLED 0`).

### 4.5 fops hijack → configfs AAR/ARW → pipe

- `fake_fops` is a copy of the real ashmem `file_operations` with `read_iter =
  configfs_read_iter`, `write_iter = configfs_bin_write_iter`; the store via the rb-node write
  replaces `ashmem_misc.fops` (`ashmem_misc+0x10`).
- Each `ashmem` fd's 128-byte name blob (or an overlapping kernel object) is shaped as
  `struct configfs_buffer`: `page` (kernel pointer to the target page), `offset`/`count`.
  `configfs_read_once(fd, addr, buf, len)` / `configfs_write_once(fd, addr, buf, len)` then read
  or write a kernel address through pread/pwrite on the ashmem fd. The address → page-pointer
  ladder tries several window lengths; a target whose chosen `page` pointer contains a zero byte
  can fail for that length (retry ladder in `configfs_read_once`).
- Limits measured on GZH2/GZE5 and encoded in comments: hardened usercopy only allows small
  (8-byte) reads; writes to kernel-image `.data` work; a linear-map READ (0xffffff80…) panics
  (only image 0xffffffc0… and vmemmap 0xfffffffe… are serviceable); the RX `.text` segment is
  not reachable (probe `root_cp_probe_text_write`, env `ROOT_TW`); AAR self-writes are no-ops;
  the ashmem-name blob is not idempotent (read twice, cross-validate); the configfs AAR has a
  per-run call budget (~3500 reads; the static-work scan burns 2880 if it does not use the
  cached candidate offsets in `root.c:3686–3697`).
- `install_pipe_physrw` (opt-in `ROOT_PIPE`): `F_SETPIPE_SZ` refused, 1-slot kmalloc-128 rings;
  the deterministic pipe walk (`PIPE_WALK_*`, 784-byte read) rebooted. The P0 pipe oracle
  (4.3.2) is a different, bounded use of pipes.

### 4.6 Root stage details

- **modprobe_path** (`root.c:1965–2495`): read 24 bytes at `text_addr(MODPROBE_PATH)` and
  require `/sbin/modprobe` (exact or the one-byte-dropped "noprefix" shape — the AAR's byte-0
  unreliability); never read via the linear alias (panics); write the new path through the
  linear alias and verify through the image alias; repair a landed-one-byte-low write by
  rewriting 25 bytes at `addr−1`; trigger battery in a child (`root_mp_fire_triggers`):
  `AF_ALG` bind with unregistered `salg_type` (`request_module("algif-%s")`), 4-byte `0xff`
  binfmt exec (`binfmt-%04x`), unknown inet protocols, 22 unassigned `net-pf-%d` families,
  unknown fs mount; wait for marker (20 s) and creds (120 s) with clock-derived deadlines;
  restore the original path on every exit. Blocked by SELinux for `u:r:shell:s0`
  (`security_kernel_module_request` AVC-denies; binfmt exec returns ENOEXEC after the denied
  `request_module`) — hence the default is effectively "plant, fail, fall through".
  SELinux flip: `selinux_state.enforcing` is `__randomize_layout` and behind
  `CONFIG_SECURITY_SELINUX_DEVELOP`; the old `SELINUX_ENFORCING_OFF` constant is not a valid
  global (reads 0), so the flip is env-gated (`ROOT_MP_SELINUX_OFF`), requires the byte to read
  exactly 1, arms an `atexit` restore before writing, and requires a readback of 0.
- **core_pattern** (`root.c:744–866`, `ROOT_CPIPE=1`): writes the `core_pattern` pipe command,
  triggers a crash, kworker runs it with `init_cred`; prefers this to modprobe because it does
  not pass `security_kernel_module_request`. Opt-in because it persists until reboot.
- **static-work UMH cascade** (`root.c:3483–4500`, `install_static_work_stage`): pure `.data`
  forge, the route the app's flows can reach without `ROOT_LEGACY`. Builds 3 self-contained
  168-byte `struct umh_cascade_stub` payloads in a clean `.data` scratch span (path strings,
  argv `--umh`, uid) plus an empty completion; scans the .data window (0x2a73000–…) in 224-byte
  chunks for a static `work_struct` that is off-queue (or soft-tail fallback), then forges it:
  timer at +0–56 with `function = nfc_llcp_sdreq_timer` (a genuine `void (*)(struct timer_list*)`
  — CFI-clean; its compiled body does `from_timer()` + `queue_work(system_wq, &stub->work)`),
  work at +56–104 with `func = call_usermodehelper_exec_work`, subprocess_info tail at +104
  (`complete`, `path`, `argv`, `envp`, `wait=0`, `init=cleanup=0`). When the owner's timer fires,
  `expire_timers()` detaches the forged timer via `timer->entry.next` and calls the callback; a
  real kworker then runs `call_usermodehelper_exec_async` → `prepare_kernel_cred(current)` (root,
  sleepable) → `commit_creds` → `kernel_execve` of the helper. The detach clobbers stub+0/+8
  (LIST_POISON2/NULL) by design; a restore of the original object is attempted after.
- **legacy** (`install_workqueue_umh_root`, `install_pty_umh_root`, `install_android_root`;
  `ROOT_LEGACY=1`): chase `system_unbound_wq`/pty ops via AAR; the first heap pointer read
  (`0xffffff80…`) panics, so default-off.

### 4.7 What "KDP" is here (KernelSU side)

- **KDP = Samsung Kernel Data Protection** (vendor hypervisor/LSM-like integrity layer). The
  patch (`kernelsu/patches/KernelSU-v3.3.1-samsung-kdp-rkp-defex-ashmem.patch`, 16 files,
  ~1026+/59−) adds `kernel/compat/samsung_kdp.c` and replaces direct cred refcount access with
  `kdp_usecount_inc_not_zero()` / `kdp_usecount_dec_and_test()`, adds `prepare_ro_creds()` and
  `kdp_assign_pgd()` (KDP-protected creds/page tables), `samsung_ashmem.c` (repairs the
  `ashmem` `llseek` clobbered by the exploit), and DEFEX cred-tuple sync.
- **RKP = Real-time Kernel Protection** — blocks writes to the syscall table, so KernelSU hooks
  fall back to kprobes / a kretprobe on `__arm64_sys_setresuid` instead of patching
  `sys_call_table`.
- **DEFEX** — Samsung "DEFect EXploitation" LSM; the patch keeps the task's `cred` tuple in
  sync with its DEFEX state when KernelSU swaps creds.
- Late-load: the `.ko` has `__versions: 0`, manual relocation, exact vermagic; `ksud-*-kdp`
  embeds the module stream; KSU version 32680 (v3.3.1), UAPI 5; ksud is SVE-free (`SIGILL` on
  v8.0-only/tuned code — actually `-mtune` is safe, `target-cpu`/SVE is not).
- After root: keeper repairs `/data/adb/ksud`, runs ksud stages, waits for
  `sys.boot_completed`, bounces zygote only if all stages passed, revives Vector (hence
  `support/revive-vector.sh`), writes the boot-scoped done marker, exempts the manager app from
  Samsung background management.

## 5. Prerequisites and limits (why a target is hard)

- Firmware-pinned constants: tracefs event id 108 + worker/vfork caller offsets; 66+ BTF-derived
  structure offsets (task_struct 0x1200: cred 0x798, real_cred 0x790, tasks 0x4d0 (unproven),
  pid 0x5d8, files 0x7d8; rt_mutex_waiter 0x58; configfs_buffer 0x80; pipe inode/buffer; kmem
  cache 0x108); symbol offsets (`INIT_TASK 0x2c05080`, `ASHMEM_MISC_FOPS 0x2bfcf28`,
  `MODPROBE_PATH 0x2ab2bf8`, `SELINUX_ENFORCING 0x2d8e5c0`, etc.); physical load base
  `P0_KERNEL_PHYS_LOAD 0x80080000`, `P0_PAGE_OFFSET 0xffffff8000000000`; 32-row P0 fingerprint.
- Kernel config implied: arm64 4 KB pages, `CONFIG_CFI_CLANG=y` (all indirect calls CFI-checked:
  fake ops must use genuine function types, e.g. `nfc_llcp_sdreq_timer`), Samsung KDP/RKP/DEFEX,
  ashmem + configfs, futex PI (obviously), hardened usercopy, `CONFIG_DEBUG_INFO_BTF` needed
  at porting time, no KASAN, `memstart_addr`/`kimage_voffset` symbols not stripped from the
  Image, `random_table boot_id` writable .data, `nfnetlink_log` built-in (nfulnl_logger), `nfc`
  llcp built-in (sdreq timer), `call_usermodehelper_exec_work` exported (not static).
- Runtime prerequisites: uid-2000 shell or app domain; tracefs read/write (for route 1) or the
  KernelSnitch timing channel; `sched_setattr`; ability to spawn 10k+ threads (KernelSnitch,
  controlled mm reclaim); a reclaimed/forged page at a known kernel address; SELinux policy that
  lets the UMH exec the helper path; a helper binary in `/data/local/tmp`; for app flows, the
  app must survive its own zygote bounce.
- Fragility: every stage is timing-sensitive (stack writer window 2–3 s, delays in ticks,
  pin gate, boot allocator); a missed window leaves the kernel dirty (boot-scoped latch);
  a wrong read (linear-map read, `.text` read/write, foreign task_struct read) is an immediate
  panic, which is why so much of `root.c` is default-off and comment-documented measurement.

## 6. Portability to Vsmart Joy 4 "juniper" and our temp root v3

Our target: SM6125 trinket, arm64, 4.14.117-perf+ (clang 8.0.12), Android 10/API 29, 4 KB pages,
`CONFIG_FTRACE=y`/`CONFIG_TRACEPOINTS=y`, `CONFIG_MODULE_SIG_FORCE=y` +
`CONFIG_MODULE_SIG_ALL`, `CONFIG_KPROBES` off, `/proc/kallsyms` zeroed (`kptr_restrict=2`),
tracefs mounted at `/sys/kernel/debug/tracing` (device_tree_extracted/partitions/proc_mounts.txt),
`CONFIG_CFI_CLANG` not present on 4.14/QCOM clang 8. v3 (`root/exploit/vsmart_kgsl_root_v3.c`,
2074 lines) already reaches root: KGSL UAF race → `task_struct` reclaim (comm `CORAL…`,
`sched_class` pointer for KASLR, `cred` pointer, `own_task`) → PTE alias window
(`pte_window_open`/`pte_window_map`) → calibrate `kimage_voffset`/`memstart_addr` from the
kernel image physical page (0x40080000 + slide) → map cred physical page → in-place cred patch
(uid/gid 0, full caps, `usage` and all pointers kept, including `session_keyring`) → selected
child swaps SELinux permissive directly (`/sys/fs/selinux/enforce`, confirmed) or via
page-table write of `selinux_enforcing` → daemon on abstract socket `juniper_rootd` (su
protocol v2: 4 passed fds, SO_PEERCRED uid 0/2000, magic 0x4a523235, creds sentinel with
boot_id). `vsmart_kgsl_root_v4.c` (2112 lines, modified 2026-12-20 15:48, **not built, not
deployed**) adds: racer-thread start timeout, mmap-spray bookkeeping, SELinux base-loop
continue-on-lookalike, jdiag timestamp+pid+O_NOFOLLOW, ping/version handshake v3, more base
checks, `--shutdown` mentioned in the comment but not implemented (grep finds no handler).

(GZE5 tracefs constants: event id 108, worker caller 0x0010db44, vfork caller 0x000c8fe4;
HZIJ: 108, 0x0010dc80, 0x000c90a0.)

| item | RMG payload | juniper / v3 | verdict |
|---|---|---|---|
| Core exploit (futex-PI stack writer, configfs AAR/ARW, UMH) | 5.15 Samsung-specific | KGSL UAF + PTE window | **not transferable** (different kernel/bug/api; RMG's own offsets and CFI fake ops are 5.15) |
| Kernel-base discovery | tracefs `sched_blocked_reason` caller; P0 fingerprint oracle; ashmem_fops virtual quo; KernelSnitch | v3 gets slide from `sched_class − FAIR_SCHED_CLASS_NOKASLR` on the reclaimed task; cross-checked by `kimage_voffset`/`memstart_addr` plausibility | ideas transferable; v3's method is sufficient and simpler because it already has a task_struct read |
| `sched_blocked_reason` tracepoint | event id 108, worker caller 0x10db44 | **exists in juniper's vmlinux**: `event_sched_blocked_reason`, `trace_event_raw_event_sched_blocked_reason`, `__tracepoint_sched_blocked_reason`, print_fmt all present (4.14.117 QCOM backport) | structurally possible; needs event id/format/caller offsets re-derived from `root/dump/vmlinux.elf`; tracefs write as shell is likely denied (SELinux) and we already have root by the time we are uid 0 → only useful as an early pre-root KASLR oracle, and v3 does not need one |
| Physical fingerprint oracle | `p0_fingerprint.h` 32×8 qwords at page offsets 0x000–0xe00, scan via aliased pipe page | We have `root/dump/vmlinux.elf` (symtab) and the PTE window maps arbitrary physical pages; **no** fingerprint check is done on the mapped "kernel image phys page" (only voffset/memstart plausibility + 2 MB alignment) | **transferable and worth adding**: fingerprint the physical page at 0x40080000+slide against known vmlinux bytes (e.g. `linux_banner`/`init_uts_ns`/page at `KIMAGE_VOFFSET_NOKASLR & PAGE_MASK`) before writing creds or `selinux_enforcing`; turns "plausibility" into proof and guards a wrong slide from writing a random physical page |
| KernelSnitch (mm_struct leak) | needed to place the reclaimed "bank" page at a known address | v3 does not need it: the task/cred addresses come from the reclaimed task_struct itself | not needed; concept (timing side channel) noted only |
| write primitive to kernel .data | rb-node store via stack writer; then configfs AAR/ARW | PTE window is a **direct physical read/write** (stronger: no usercopy fences, no image-vs-linear split, no read budget) | v3 strictly stronger; RMG's AAR caveats (hardened usercopy, linear reader panics, text not writable) do not apply |
| SELinux permissive | write `selinux_state.enforcing` guessed offset; disabled by default (RANDSTRUCT; offset invalid); env-gated, read-1-only, atexit restore | v3 writes `selinux_enforcing` symbol page with a 64-byte pattern check (`1,0,0,0,1,0,0,0`) and confirms via `/sys/fs/selinux/enforce`; v4 retries remaining bases on lookalike | v3 is better; borrow RMG's **arm-restore-before-write + readback** discipline (v4 already skips lookalike bases) |
| cred patching | `ROOT_CP`: walks `init_task.tasks`, reads foreign task_struct via configfs (panics: "task slab unreachable"), writes `init_task.cred` pointer; default off; never keeps keyrings | v3 in-place patch of the thread's own cred, keys kept, readback-verified (`CRED_PATCH_CONFIRMED`, `session_keyring=…`) | v3 is the correct design; RMG's failure confirms in-place is the only safe variant on hardened targets |
| Root grant | UMH helper (modprobe_path → static-work timer cascade) → root daemon + KernelSU late-load | v3: selected child becomes uid 0 → forks daemon; no UMH needed | not needed; KernelSU LKM is not loadable on juniper (`MODULE_SIG_FORCE=y`), KDP/RKP/DEFEX do not exist on 4.14 QCOM |
| Idempotence / boot scoping | `root_creds_live()` (uid==0 + mtime ≥ btime), `root_daemon_live()` = fresh creds && socket answers, `root_already_live()`; boot_id writer marker in `preload.c` | v3: `prepare_root_socket()` → `root_daemon_alive()` (connect + 'A' byte) → `ROOT_DAEMON_ALREADY_RUNNING`; `write_creds()` stamps boot_id + pid; `run_root_daemon` writes it **after** uid 0 | **transferable**: gate re-runs on BOTH fresh-boot creds and a live socket; currently v3's alive check relies only on the socket (fine because abstract socket dies at reboot) but the creds file has no liveness check; add boot_id match |
| Retry classification / dirty latch | return codes 0 ok / 2 retryable / 1 dirty; `cfi_dirty_seen` terminal latch; boot-scoped `.cve43499-writer-ran`; never retry after writer ran | v3: `RACE_NOT_WON` rc=1, attempts loop; no notion of a "dirty" kernel after a PTE window opened or a partial patch | **transferable**: latch "dirty" the moment a PTE window is opened/modified or any physical write is attempted; later runs in the same boot (fresh boot_id) refuse or at least stay read-only; stamp a boot_id marker under /data/local/tmp |
| Readback-verified restore | `root_restore64`, `restore_p0_oracle_pages` (compound_head before/after), `root_mp_selinux_atexit` | `pte_window_close` rewrites `candidate->original` blindly; `disable_selinux_via_pagetables` closes the window inside | **transferable**: read back the PTE qword after restore and compare; on mismatch mark dirty and stop |
| Diagnostics | fsync'd `rmg_diag`, `durable_log_checkpoint`, logcat mirror, env knobs for every wait, explicit stage markers | v3 `jdiag` (v4: monotonic ms + pid; O_NOFOLLOW); sentinel line; stdout stage prints | minor: add boot_id + attempt number to diag lines; add env knobs for timeouts (pin/sleep) like RMG |
| Stability machinery | pin gate, waker crew, affinity/core_ctl (SM8550 WALT), boot-allocator quiet window, allocation keeper, keeper script | v3: 768 MB pressure, 13 600 task spray, 12 000×2 MB mmap spray, 1 s between attempts, `SIGPIPE/SIGHUP` ignore; no pinning/quiet-window | not directly portable; the general lesson (delay ladder + no-retry-after-dirty + keeper) applies |
| Helper/su protocol | su_daemon (reviewed round-1) | v3 daemon in-binary; v4 adds ping echo version/negative EPROTO/`--shutdown` (partially) | finish v4 protocol bits (handshake + shutdown) |
| KernelSU/KDP/ksud/zygote/Vector | all Samsung 5.15 | N/A on juniper | not transferable |

## 7. Concrete improvement ideas for juniper v3 (ranked)

1. **Physical-page fingerprint before any write (highest value).**
   In `patch_cred_via_pte_window()` (v3:809) after mapping `image_phys = 0x40080000 + slide`
   (and the `selinux_enforcing` base loop), verify 2–4 known qwords from `root/dump/vmlinux.elf`
   at the mapped physical page (e.g. the `KIMAGE_VOFFSET_NOKASLR` page's other words, or the
   `linux_banner` string page at its known physical offset) before trusting the mapping. Today a
   wrong slide only fails later via plausible-values checks; on a mismatch v3 would map and write
   an arbitrary physical page (`cred_mem`, `selinux_enforcing`). RMG's P0 fingerprint oracle is
   the same idea; ours can be static per-firmware (we have the exact vmlinux with symbols).
   Cost: ~15 lines, no behavioural change on the happy path.
2. **Dirty latch + boot_id marker.**
   Record boot_id (`/proc/sys/kernel/random/boot_id`) at start; write a marker
   `/data/local/tmp/.juniper_writer-ran` (or use the diag) when `pte_window_open()` succeeds or
   the first `pte_window_map()` write happens. Later invocations in the same boot detect the
   marker (boot_id equal) and refuse the destructive path (or at minimum skip the exploit and
   report `DIRTY_BOOT`). Mirrors RMG's boot-scoped writer guard + `cfi_dirty_seen` and prevents
   repeating the observed "second run in same boot is unsafe" class of failure.
3. **Readback-verified PTE restore + terminal latch.**
   `pte_window_close()` (v3:797) should `gpu_read64(candidate->gpu_va + 8)` after restoring and
   compare with `candidate->original`; if it differs set `dirty=1`, print `PTE_RESTORE_MISMATCH`
   and avoid further writes (RMG's `root_restore64` / `restore_p0_oracle_pages`).
4. **Split retryable vs terminal exit codes.**
   `RACE_NOT_WON` → exit 2 (retryable); a dirty-kernel abort or fingerprint mismatch after a write
   → exit 1 (stop; do not loop). Let the caller (`vsmart` scripts) honour it. Mirrors RMG
   0/2/1.
5. **Idempotence gate using sentinel boot_id + live socket + protocol ping.**
   `prepare_root_socket()` currently treats "socket answers 'A'" as alive; add: parse
   `juniper_root.creds` (`phase=daemon … uid=0 boot_id=<same>`), require uid==0 and matching
   boot_id; v4's ping (version echo in status, negative `-EPROTO` on bad header) makes the check
   conclusive. Finish the v4 `--shutdown` (comment is there, handler is not) so the daemon can
   be restarted cleanly.
6. **Move SELinux handling to the calibrated base.**
   `disable_selinux_via_pagetables()` (v3:909) tries 15 `default_bases` + a hint and compares a
   64-byte pattern; once `patch_cred_via_pte_window` has verified the image page and
   `kimage_voffset`, pass the verified phys base and drop the guessing (v4 already continues
   past lookalikes). Keep the `/sys/fs/selinux/enforce` confirmation and the direct
   `selinux_direct` path; note that on juniper the direct path already returns '0', so the
   page-table fallback is only for when the shell write is denied.
7. **Tracefs `sched_blocked_reason` as an optional pre-root KASLR cross-check (only if
   needed later).**
   The tracepoint exists in juniper's vmlinux; tracefs is mounted at `/sys/kernel/debug/tracing`.
   To use it one would derive: event id (runtime `/sys/kernel/debug/tracing/events/sched/
   sched_blocked_reason/id`), the raw field offset of `caller` in the 4.14 `sched_blocked_reason`
   entry, and a stable caller return address inside a triggered path (worker idle-schedule or
   vfork). Caveat: writing tracefs as `u:r:shell:s0` on Android 10 is likely denied; this is
   only useful as an independent check while already permissive/root, i.e. not needed by v3.
   Leave as a documented fallback, not a dependency.
8. **Diag/log hardening (v4 has part).**
   Prefix `jdiag` with boot_id (first line) and attempt index; write a `boot=` line at start;
   keep fsync on stage lines only (RMG's `durable_log_checkpoint`); mirror to logcat is not
   needed on juniper (no SAM loader), but `log -t` requires root anyway.
9. **Static destination sha/size check for v4 handshake** (optional): daemon `--ping` returns
   version; client refuses to talk to a version mismatch (v3 had `EPROTO` errno 71 failure
   when mixing binaries — v4's ping solves it).

Do **not** port: the futex-PI stack writer, `ashmem_misc.fops`/configfs AAR, KernelSnitch,
UMH/modprobe/core_pattern/static-work cascades, KernelSU late-load/ksud/zygote-keeper. They are
5.15-Samsung-specific and unnecessary for juniper: v3's PTE window is a stronger primitive and
v3 already has in-place cred patch + daemon + permissive.

## 8. Caveats / unverified

- The vulnerability's root cause is not documented in the repo (no advisory); 4.2 is derived
  from the code and comments only. I did not verify the "CVE-2026-43499" id against any external
  database.
- `pipe.c` reclaim internals (216–1300) and `util.c` page-prep (2217–3220) were not read in
  full; the P0 oracle description relies on the functions at pipe.c:3647–3980 and the
  comments/diag strings, not on a line-by-line audit of the mm-group reclaim.
- `src/futex_pi_v14.c` (1056 lines) was not audited beyond its interface (poison probe /
  `FUTEX_TRIGGER` additive route).
- juniper tracefs permission for shell/app was not tested (phone untouched); the tracepoint's
  presence in `root/dump/vmlinux.elf` is verified by string/symbol presence only.
- `vsmart_kgsl_root_v4.c` is source-only (no `juniper_root_v4` binary); the report treats v3 as
  the deployed state.

## 9. Key file index (payload repo)

- `Makefile:1–89`; `build_f946b.bat`, `build_f946b_poison.bat`, `build_workdir_probe.bat`.
- `src/main.c` (choreography, `durable_log_checkpoint` at :29), `src/common.h` (env knobs,
  `KSU_APPLY_SCRIPT`, markers).
- `src/slide_app.c:86–537` tracefs, `:756–890` pselect fdsets/word shift, `:910–1105`
  waiter build/MCAST, `:1125–1414` sigreturn, `:1495–1748` consumer/waiter/owner, `:1763–1816`
  boot_id leak, `:1878–1975` trigger write, `:2200–2420` physical/virtual base, `:2652–2878`
  commit + `slide_leak_kernel_base`.
- `src/fops.c:532` `install_child_root`, `try_cfi_stage` (~974–1126), `audit_fake_fops_table`,
  `repair_fake_fops_llseek`.
- `src/root.c:19–145` UMH structs, `:402–465` live gates, `:744–866` core_pattern, `:913–1022`
  triggers, `:1965–2495` modprobe_path, `:3483–4500` static-work cascade, `:4749–5360` legacy.
- `src/pipe.c:3647–3980` P0 oracle; `src/util.c:886–925` KernelSnitch setup, `:1131–1180`
  address helpers, `:1780` controlled mm group; `src/kernelsnitch/*.h`.
- `src/targets/f946b-F946BXXS7GZE5/target.h` (feature switches :60–99, constants :101–190,
  symbol offsets :469–622, fingerprint header :185), `.../f946b-F946BXXU7HZIJ/target.h`.
- `docs/SM-F946B.md`, `docs/f946b-offset-memory.md`, `docs/PORTING.md` (pselect word shift
  :340–360), `docs/stability-notes-f946b.md`, `docs/REBASE-REBUILD-GUIDE.md`.
- `kernelsu/README.md`, `kernelsu/patches/KernelSU-v3.3.1-samsung-kdp-rkp-defex-ashmem.patch`,
  `kernelsu/tools/*.py`.
- Our side: `root/exploit/vsmart_kgsl_root_v3.c` (`pte_window_open` :765, `patch_cred_via_pte_window`
  :809, `disable_selinux_via_pagetables` :909, `run_exploit` :1667, daemon :1306–1459,
  `selected_child` :1461), `vsmart_kgsl_root_v4.c` (unbuilt), `TEMP_ROOT_v3_NOTES.md`.
