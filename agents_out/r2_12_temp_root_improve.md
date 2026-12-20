# r2_12 — Improving the temporary root: why the daemon died, and v4

Date: 2026-12-20. Scope: source analysis of `root\exploit\vsmart_kgsl_root_v3.c` (snapshot md5
`7ab00ec2b736af105ba9cfbca67a67bd`), live evidence from `agents_out\r2_40_phone_reroot.md` /
`r2_40_run1.log`, `v3_run.log`, `v23_run.log`, `v3_diag_sentinel.log`,
`root\exploit\agent_app_review_digest.md`, `agents_out\12_root_review.md`, and the
Root-My-Galaxy / -Payloads sources. Deliverable: **new `root\exploit\vsmart_kgsl_root_v4.c` +
`root\exploit\juniper_root_v4`**; v3 source and binary untouched; no adb/phone use.

---

## 1. Why did the daemon die? (analysis)

### 1.1 Live evidence (from r2_40, 15:36–15:40, phone NOT rebooted)

* Phone uptime at 15:36 ≈ 50 495 s (~14 h); `boot_id` `df7201fe-…` unchanged since 03:21.
* `/data/local/tmp/juniper_root.creds` still read `phase=daemon … pid=21120 boot_id=df7201fe-…`
  (mtime 03:21); `juniper_root_diag.log` was exactly **170 bytes** ending with
  `daemon start pid=21120 uid=0 listener=3` and **nothing after it** — no `accept errno`,
  no `auth denied`, no `recv_fds failed`. So in ~12 h the daemon never served a single
  connection and logged no error before vanishing.
* `ps` showed no `juniper_*` process; `su -c id` → `Connection refused` (AF_UNIX abstract name
  not bound anymore). `dmesg` ring had wrapped (oldest entry uptime 38 557 s), so no OOM/LMK/kill
  message for 21120 survives.
* Re-running the v3 exploit at 15:36 re-rooted on **attempt 1, same boot, no reboot** → the kernel
  and KGSL state were healthy; the death was not a side effect of a corrupted kernel page.

### 1.2 Source audit of the v3 daemon lifetime

What v3 already does right (checked line by line):

| Property | v3 behaviour | Verdict |
|---|---|---|
| Session / terminal | `setsid()` in `run_root_daemon` (1417); no ctty | OK |
| Signals | `SIGHUP`, `SIGPIPE` ignored (1419-1420); others default | HUP-safe, **no logging** |
| Stdin/out/err | `dup2(/dev/null)` (1427-1429), fds 3..255 closed except listener | OK |
| Parent-death signal | spray child sets `PR_SET_PDEATHSIG=SIGKILL` (1015) but `selected_child` resets it to 0 (1472) before the daemon fork; kernel also clears PDEATHSIG on fork | OK |
| Leftover alarm | spray child `alarm(900)` (1018) is cancelled by `alarm(0)` in `selected_child` (1473) before daemon fork | OK — *not* a 15-min self-kill |
| Process model | accept4 → `fork()` a worker per connection; parent loop only accept4/setsockopt/fork/close/waitpid/jdiag | a malformed request or crash in `serve_connection` can **not** kill the daemon |
| Sockets / fd leaks | listener CLOEXEC, conn closed in parent, worker closes listener | no parent-loop fd leak found |
| Credentials | daemon + workers get normal `prepare_creds()` copies (usage 2, keyring refs balanced) | kill-safe (cred_refcount_analysis §8) |
| SELinux | global permissive; daemon has shell SID with uid 0 | stays permissive until reboot |
| OOM / LMK | **no `oom_score_adj` change** — inherits adb shell's score (uid 0 does not exempt from lmkd/kernel OOM) | **exposed** |
| Signal diagnostics | v3 installs only `SIG_IGN` for HUP/PIPE; default TERM/SEGV/ABRT leave no log; SIGKILL can never be logged | **blind** |
| Redundancy | single process; if it dies nothing restores it (only a manual re-run of the exploit) | **no liveness/auto-restart** |

Ruled out from source: HUP/SIGPIPE/PDEATHSIG/SIGALRM, adb disconnect, zombie-reap bug, fd leak,
listener mishandling, cred refcount, SELinux re-enforcement, kernel panic (boot_id unchanged).
No crash path exists in the daemon's parent loop, and v3 logs nothing on default-terminating
signals.

### 1.3 Ranked plausible causes

1. **OOM / lmkd SIGKILL (most plausible).** The daemon sat idle ~12 h with the shell's inherited
   `oom_score_adj` (≈0, not −1000); lmkd/kernel OOM picks by score and SIGKILL leaves no trace in
   the 170-byte diag log. Matches: silent death, no log, no reboot, 12 h of phone use.
2. **External `kill`/`killall` of a uid-0 process** (manual cleanup or root command run in another
   session; SIGTERM default-terminates silently, SIGKILL untraceable). Cannot be distinguished
   from (1) without logs — **also matches** every observation.
3. **Silent crash / kernel-side kill of the daemon task** — unlikely: accept loop has no crash
   path, workers are isolated, dmesg shows nothing (ring wrapped), and the next exploit run was
   clean (no bad pages).

Both top causes are addressed by v4: (1) by pinning `oom_score_adj = -1000`, (2) and (3) by a
standby daemon that promotes within ~1 s of the active daemon disappearing, plus signal logging
so the next death is attributable.

---

## 2. Prioritized improvements

### Implemented in v4 (all low-risk, no exploit-timing changes except the opt-out retry)

**P0 — daemon survival & liveness (the dead-daemon fix)**
1. `oom_score_adj = -1000` (fallback −900) written by the daemon at start (CAP_SYS_RESOURCE from
   the patched cred); old/new value logged (`oom=%d->%d rc=%d`). Makes the daemon unkillable by
   lmkd and the kernel OOM killer.
2. **Standby daemon + automatic failover.** The active daemon forks a standby (`vsmart_rootd_sb`)
   that immediately closes its copy of the listener (so the abstract name is freed the instant
   the active one dies) and re-`bind()`s `@juniper_rootd` every 1 s. On promotion it publishes
   itself in the sentinel, forks its own standby and serves. Active daemon runs a
   `poll(1000 ms)` loop that reaps workers, respawns a killed standby, and logs everything.
   Client `connect` retries 50×100 ms = 5 s, so a `su` started during failover succeeds
   transparently. Each fork gets a normal `prepare_creds()` cred copy → killing either is safe.
3. **Signal logging + monotonic timestamps in `jdiag`**: TERM/INT/QUIT/HUP/USR1/USR2 are caught
   (handler only sets a flag). Stop signals are logged (`daemon stopping … signal=15`);
   HUP/USR are logged as ignored; a SIGKILL death is visible as `standby promoted pid=…`.
   Diag lines now start with `[monotonic_s.pid=…]`; daemon chowns the diag log to shell
   (`2000:2000 0644`) so the uid-2000 exploit parent can append stage lines too.
4. **Real liveness probe**: `juniper_ping()` speaks the protocol (`su --ping`) and requires
   `status == JUNIPER_VERSION && uid==0 && euid==0`; `root_daemon_alive()` retries refused
   connects 6×250 ms to ride over standby promotion. Protocol bumped **2 → 3** (ping echoes the
   version; bad header gets `{magic, -EPROTO, 0, 0}` instead of a silent close).
5. **Clean stop**: `juniper_root_v4 stop` → `su --shutdown` → worker SIGTERMs the active daemon,
   which SIGTERMs and waits for its standby, closes the listener and exits
   (`daemon stopping … signal=15` in diag). `kill -9` of one daemon is now survivable by design.
6. **Client UX**: `status` (boot_id, enforce, ping result/version, sentinel + boot_id match),
   `ping`, `version`, `stop` subcommands; `su` prints clear protocol-mismatch / no-response
   messages, handles closed fd 0/1/2, and has a 10 s poll timeout on the handshake.

**P1 — re-run robustness, diagnostics, hygiene**
7. **In-process reclaim retry**: `main` retries `attempt()` + full `run_exploit()` up to
   `JUNIPER_RECLAIM_ROUNDS` rounds (default 2, env-overridable; `=1` = v3 behaviour) when the
   failure is specifically `Reclaim incomplete`; listener/null fd are re-prepared per round and
   all GPU/spray state is fully released between rounds. Prints `RECLAIM_RETRY next_round=N`
   and distinct exit code 3 for `RACE_NOT_WON`.
8. **Failure-path cleanup**: `shared->abort` flag; selected child waits 60 s instead of 10 s
   (parent `pte_window_open` worst case is >12 s) and exits immediately on abort; on any failure
   the parent aborts, SIGTERMs the daemon child if forked, kills/reaps the selected child if it
   is no longer in `slots[]`, so an immediate re-run can always rebind the socket.
9. **RLIMIT_NPROC-aware spray**: computes effective target = `min(SPRAY_INITIAL, rlimit-256)`,
   logs `SPRAY_TARGET requested=… effective=… rlimit_nproc=…` and warns when the fork spray is
   capped by the per-uid (2000) process limit.
10. **End-to-end self-check before `ROOT_OK`**: forks the real client path `su --ping`; requires
    exit 0 / uid=euid=0 / version 3, prints `PONG …` + `SELFCHECK_PING_OK`.
11. **Runtime kernel guard**: refuses (exit 2) unless `/proc/version` contains `4.14.117-perf`
    (proceeds if unreadable); clamps `attempts` to 1..1000 and `delay_us` ≤ 10 s; bounded racer
    start-up spin.
12. **SELinux confirmation fallback**: if the parent cannot read `/sys/fs/selinux/enforce`, trust
    the uid-0 child's own write+readback (`selinux_direct == 1`); the physical write path now
    bounds the 64-byte probe window, checks `read() == 1`, and keeps trying other bases when the
    pattern match did not actually flip enforce.
13. **Daemon worker hygiene**: `unsetenv` of `LD_PRELOAD/LD_LIBRARY_PATH/LD_DEBUG/LD_ASSUME_KERNEL/
    MALLOC_*` before exec (client env can no longer inject into the uid-0 shell); `SIGPIPE`/`SIGHUP`
    reset to `SIG_DFL` for the exec'd shell (and worker default signals restored); `recv_fds`
    closes any installed fds on every error path, requires exact cmsg length and no extra cmsgs;
    `struct ucred peer = {0}`; `O_NOFOLLOW` on diag/creds opens.
14. **Small fixes from the round-1 review**: 8-byte heap over-read in the vestigial UDP scan fixed
    (`off + 0xa8`); `create_mmap_spray()` records a slot before mapping it (cleanup of partial
    slots); `gpu_setup()` failure now goes through `gpu_cleanup()`; selected-child error message
    is no longer overwritten.

### Proposed, NOT implemented (P2/P3, for later)
* PTY/interactive mode (`su_daemon.c` openpty + 5th io fd) and tty-aware `set_root_env`.
* Accept a launcher-uid (app) besides 0/2000; app self-exec design from the digest.
* Keyring/FBE self-check write in the selected child; structured exit codes; exploit-phase
  checkpoints written from root context (parent `jdiag` is DAC-limited until the daemon chowns).
* Total request deadline via `poll()`, SO_SNDTIMEO, worker concurrency cap (64).
* Delete ~300 lines of unreachable v1/v2 code; batch GPU page reads for a faster scan;
  diag log rotation; watchdog heartbeat file (not needed with standby).
* Auto-root wrapper after reboot (no persistence today — root is RAM-only).

### What was taken from Root-My-Galaxy / -Payloads
* Liveness/version handshake and probe-before-bind idempotency (`daemon_main`),
  `--status/--version` style operator UX, boot-scoped creds sentinel freshness (we already had
  `boot_id`, now surfaced by `status`), supervisor/session-detach pattern (`payload_runner_main`
  SIGHUP/setsid) — extended here with OOM pinning, standby failover, signal accounting.
* From the review digests: `--ping` version echo, negative `-EPROTO` reply, worker signal reset,
  `LD_*` scrub (RMG itself has this hole), fd-cleanup in `recv_fds`, poll+reap loop.
* Not ported (deliberately): KernelSU late-load, CVE-2026-43499 core, Samsung-specific
  WALT/core_ctl, self-update feed, `'H'` hold-refs op, working-dir `setxattr` hygiene.

---

## 3. v4 change list (file: `root\exploit\vsmart_kgsl_root_v4.c`, 2 728 lines)

New/changed symbols: `juniper_ping`, `root_daemon_alive` (retrying ping), `bind_root_listener`,
`prepare_root_socket` (returns −2 alive, −3 name busy), `read_small_file`, `run_status`,
`daemon_signal_handler`/`install_daemon_signals`/`reset_daemon_signals_to_default`,
`read_oom_score_adj`/`write_oom_score_adj`, `spawn_standby`, `root_daemon_serve`,
`run_root_daemon` (rewritten), `check_kernel`, `cmsg_next`/`close_cmsg_fds`, `recv_fds` (hardened),
`serve_connection` (`--shutdown`, version ping, bad-header reply, env scrub, signal reset),
`run_client` (poll handshake, closed-fd fix, protocol messages, PONG), `selected_child` (60 s +
abort + error guard), `run_exploit` (5th arg `reclaim_incomplete`, NPROC spray, SELinux fallback,
self-check, abort/kill cleanup), `main` (subcommands, kernel guard, arg clamps, retry rounds).

Unchanged: the KGSL race, UAF/task spray mechanics (except target computation), PTE-alias window,
in-place cred patch (offsets/pointers/refcount rationale), SELinux physical write, task/cred
layout constants, abstract socket name, `su` protocol framing (version now 3), creds sentinel
format (`phase=… uid=… euid=… pid=… boot_id=…`).

---

## 4. Build evidence

Command (from `C:\Users\Ignat\Downloads\Experiment\vsmart\root\exploit`, zig 0.14.1):

```
..\tools\zig-x86_64-windows-0.14.1\zig.exe cc -target aarch64-linux-musl -static -O2 -g \
    -Wall -Wextra -o juniper_root_v4 vsmart_kgsl_root_v4.c -lpthread
```

Result: **exit 0, zero diagnostics** (first attempt had 2 errors — missing `jdiag` forward
declaration — and 2 `-Wsign-compare` warnings caused by musl's `CMSG_NXTHDR` macro; fixed by the
forward declaration and a manual `cmsg_next()` helper; final build is warning-free).

```
-rw-r--r-- 1 Ignat 197121 1447832 Dec 20 16:04 juniper_root_v4
juniper_root_v4: ELF 64-bit LSB executable, ARM aarch64, version 1 (SYSV), statically linked, with debug_info, not stripped
md5: vsmart_kgsl_root_v3.c  7ab00ec2b736af105ba9cfbca67a67bd  (unchanged, v3 untouched)
md5: vsmart_kgsl_root_v4.c  7f51752968f4132278f2c3cf8ea83171
md5: juniper_root_v4        d9f011945ee5d6b6ae679a8a5639d8d4
```

Not executed on hardware by this agent (no adb/phone access by task rule); the phone agent/main
must run the plan below.

---

## 5. Phone test plan (for the phone agent / main)

Assumes current live state per `r2_40_phone_reroot.md`: old **v3** daemon pid 15323 is running
(no standby), `/data/local/tmp/juniper_root` = v3. Use `MSYS_NO_PATHCONV=1` with adb.

**0. Stage the binary**
```
adb push root/exploit/juniper_root_v4 /data/local/tmp/juniper_root_v4
adb shell 'chmod 755 /data/local/tmp/juniper_root_v4'
```
**1. Protocol-mismatch guard (optional, while v3 daemon still alive)**
`/data/local/tmp/juniper_root_v4` → expect exit 1 with
`ROOT_SOCKET_BUSY socket=juniper_rootd: an unresponsive or older daemon holds the name …`
(do not expect v4 client ↔ v3 daemon to work; protocol 3 vs 2).
**2. Stop the old v3 daemon (it has no `--shutdown`)**
`/data/local/tmp/juniper_root su -c 'kill -9 15323'` (or the pid in `juniper_root.creds`).
Verify `su -c id` fails and `ps -A | grep vsmart_rootd` is empty.
**3. Run v4 exploit**
`adb shell 'cd /data/local/tmp && ./juniper_root_v4; echo rc=$?'` (optional `20 10`;
`JUNIPER_RECLAIM_ROUNDS=1` restores single-round v3 behaviour).
Expect in order: `pid=… round=1/2 attempts=20 delay_us=10`, `attempt=1`,
`RACE_WON …`, `MEMORY_PRESSURE_*`, `SPRAY_TARGET requested=13600 effective=13600
rlimit_nproc=13681`, `UAF_FREED spraying_tasks=…`, `tasks_created=…`, `GPU_WRITE_SELFTEST_PASS`,
`TASK_FOUND …`, `PT_CANDIDATE=0 …`, `PTE_ALIAS_FOUND …`, `LINEAR_MAP_CALIBRATION …`,
`CRED_PATCH_CONFIRMED …`, `ROOT_STAGE uid_result=0 …`, `SELINUX_PERMISSIVE_CONFIRMED`,
`PRE_CLEANUP_DAEMON_STAGE=0 forked=<dpid>`, `DAEMON_STAGE=1 …`,
`PONG uid=0 euid=0 version=3`, `SELFCHECK_PING_OK`, `ROOT_OK …`, `ROOT_DAEMON_DETACHED`, `rc=0`.
**4. Daemon state checks**
```
adb shell 'cat /data/local/tmp/juniper_root.creds; tail -n 20 /data/local/tmp/juniper_root_diag.log'
adb shell 'ps -A -o PID,PPID,USER,NAME | grep vsmart_rootd'
```
Expect: sentinel `phase=daemon … pid=<A> boot_id=…`; diag `[.. pid=<A>] daemon start pid=<A>
ppid=… oom=<old>->-1000 (rc=0) selinux_enforce=0` and `[.. pid=<B>] standby start pid=<B>
active=<A>`; two processes: `vsmart_rootd` (pid A) and `vsmart_rootd_sb` (pid B, ppid=A), both
uid 0. Check `/proc/<A>/oom_score_adj` and `/proc/<B>/oom_score_adj` are `-1000`
(`su -c 'cat /proc/<A>/oom_score_adj /proc/<B>/oom_score_adj'`). If `oom_after` is not −1000,
record it — that is the top risk signal.
**5. Client regression suite**
```
juniper_root_v4 status            # daemon=alive status=3 uid=0 euid=0 version_ok=1, boot match 1
juniper_root_v4 ping              # PONG uid=0 euid=0 version=3, rc 0
juniper_root_v4 su -c 'id; getenforce'        # uid=0(root), Permissive
juniper_root_v4 su -c 'echo r4_ok > /data/local/tmp/r4_root_ok && cat /data/local/tmp/r4_root_ok'
juniper_root_v4 su -c 'echo out; echo err >&2; exit 7'; echo rc=$?      # out/err, rc=7
echo hi | juniper_root_v4 su -c cat                                       # hi
cd /data/local && /data/local/tmp/juniper_root_v4 su -c pwd               # /data/local
FOO=bar juniper_root_v4 su -c 'echo $FOO'                                 # bar
juniper_root_v4 su --hex 6563686f206869                                  # hi
juniper_root_v4 su -c id 2>&-                                            # works (closed stderr)
LD_PRELOAD=/data/local/tmp/nope.so juniper_root_v4 su -c 'echo $LD_PRELOAD'   # empty, no linker error
juniper_root_v4 su -c 'yes | head -1'                                    # y, exits cleanly
cd /data/local/tmp && ./juniper_root_v4; echo rc=$?                      # ALREADY_RUNNING, rc=0
```
**6. Failover test (the new survival behaviour)**
Read active pid A from the sentinel, then:
```
adb shell '/data/local/tmp/juniper_root_v4 su -c "kill -9 <A>" ; /data/local/tmp/juniper_root_v4 su -c id ; echo rc=$?'
```
Expect: `su -c id` still returns uid=0 (client retries up to 5 s; standby promotes ≤ ~1.2 s);
`juniper_root_v4 status` shows `daemon=alive` and sentinel `pid=<B>` (the promoted standby);
diag log contains `standby promoted pid=<B>`, a fresh `standby start pid=<C> active=<B>`;
`ps` again shows two `vsmart_rootd*` processes, oom_score_adj −1000.
Check dmesg WARN/oops count unchanged across the kill (cred-copy exit is refcount-safe;
baseline before v4 run per r2_40 was 3 KGSL WARNs from the 15:36 run).
**7. Clean shutdown + re-root**
```
juniper_root_v4 stop; echo rc=$?      # rc=0
adb shell 'ps -A | grep vsmart_rootd' # empty (both gone)
adb shell 'juniper_root_v4 su -c id'  # "vsmart root daemon unavailable: Connection refused" after ~5 s
tail -n 5 /data/local/tmp/juniper_root_diag.log   # "shutdown requested …" + "daemon stopping … signal=15"
```
Then either leave root stopped (run v3/v4 again later) or re-run `./juniper_root_v4` to re-root
(expect first attempt, full log as in step 3).
**8. Reclaim retry (only on a boot where round 1 reports `Reclaim incomplete`)**
Run with `JUNIPER_RECLAIM_ROUNDS=2`; expect `RECLAIM_RETRY next_round=2` and a second full
race+scan. Watch dmesg WARN/oops count; if KGSL does not tolerate a second race in one boot,
run with `JUNIPER_RECLAIM_ROUNDS=1` (v3 semantics) and record that for the notes.
**9. Cleanup / rollback**
`juniper_root_v4 stop` stops both daemons; `/data/local/tmp/juniper_root` (v3) is untouched;
to go back to v3: run it (attempt 1) after v4 has stopped. All v4 logs/sentinel/binary are in
`/data/local/tmp` (RAM-only, gone on reboot).

---

## 6. Risks

1. **Reclaim retry default = 2** is the only change that alters exploit-kernel interaction: it
   runs a second KGSL race + UAF + spray on the same boot **only after a first-round reclaim
   failure**, where v3 would have stopped and told the user to reboot. Worst case: extra KGSL
   io-pgtable WARNs, a kernel oops/reboot, or a second failed round. Mitigation:
   `JUNIPER_RECLAIM_ROUNDS=1` restores v3 exactly; verify on phone (test 8) and lower the
   default if KGSL is unhappy.
2. **Standby = two uid-0 daemon processes** until `stop`/reboot. If the oom pin failed (no
   CAP_SYS_RESOURCE, or vendor kernel refuses −1000), LMK could kill both (standby respawn or
   promotion logs in diag; check `oom=%d->%d` in test 4). RAM cost ≈ two ~1 MB static binaries.
3. **Protocol bump 2 → 3** breaks v4-client ↔ v3-daemon and vice versa (deliberate clear error
   `ROOT_SOCKET_BUSY` / mismatch), so the old v3 daemon must be stopped before v4 (test 2).
   Scripts parsing diag lines must accept the new `[seconds.millis pid=N] ` prefix; the sentinel
   format is unchanged.
4. **`--shutdown` authority**: any uid 0/2000 local process can stop the daemon pair (same
   authority that `su` already grants — a root shell could `kill` it anyway). `stop` is clean;
   `kill -9` of one daemon is now survived by a promoted standby rather than ending root.
5. **Self-check ping failure** after `DAEMON_STAGE=1` kills the daemon pair (SIGTERM) and returns
   failure; a retry round does not run for this failure kind (only for `Reclaim incomplete`).
6. Selected-child wait raised 10 s → 60 s: on a parent failure it is killed/reaped via the new
   abort flag + cleanup path, so no long-lived orphan is expected; verify with a forced failure
   if time permits.
