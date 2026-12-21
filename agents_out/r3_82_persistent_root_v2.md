# R3-82 — persistent-root init wrapper v2 ("head controller") — juniper

Status: COMPLETE (design + host-tested implementation + build). On-device run not
performed: the phone was unavailable (host-only brief, failed-boot state). Test
checklist for when the phone is back is in §5. Residual uncertainty is listed at
the end of §2 and in §5.

New files (nothing tracked was edited; no commit/push):

- `root/avb_unlock/wrapper_v2/wrapper_v2.c` — v2 wrapper source (v1 watcher verbatim + controller)
- `root/avb_unlock/wrapper_v2/build_wrapper_v2.sh` / `build_wrapper_v2.ps1` — build scripts
- `root/avb_unlock/wrapper_v2/wrapper_v2` — compiled static aarch64 binary (46,296 B)
- `agents_out/_r3_82/*` — AOSP 10 sources, policy query scripts `q2.sh`–`q37.sh`, `v2_host_test.c`

## 1. Evidence read

All local; no adb/USB was used this session.

| Source | What it gave |
|---|---|
| `root/avb_unlock/boot_init_wrapper.c` (v1, read in full) | `kmsg()` (retry 2000×1 ms on /dev/kmsg), `read_small()`, `set_ro()` (BLKROSET+BLKROGET), `try_recovery_ro()` (by-name paths, else `/sys/class/block/*/uevent` `PARTNAME=recovery` + `mknod /dev/juniper_recblk`), `watcher()` (30 s loop, then bind-mount no-op over `/system/bin/install-recovery.sh`), `main()` (fork watcher → `execv("/init.real", argv)`). Reused verbatim. |
| Live SELinux policy `agents_out/_r2_60_scratch/policy.bin` (pulled from a running stock Android boot; setools 4.7.1 `sesearch`; this session q36/q37 + earlier q2–q35) | rules quoted below. |
| Device kernel `root/dump/vmlinux.elf` (earlier session: disassembly + source compare) | `selinux_inode_permission` @`0xffffff800842b478`..`0xffffff800842b630` → `avc_has_perm_noaudit(sid, isec->sid, sclass, perms)`, O_RDWR ⇒ FILE__WRITE=4; `selinux_setprocattr` checks PROCESS__SETEXEC on self. |
| AOSP 10 `android-10.0.0_r41` in `agents_out/_r3_82/` (+ WSL `/root/r382_a10/`) | `main.cpp` dispatch (subcontext branch); `subcontext.cpp`/`subcontext.proto` (protocol, 4096-byte buffer, kBufferSize); `builtins.cpp` `do_exec`; `service.cpp` `MakeTemporaryOneshotService` (arg grammar, `command_arg > 4 + NR_SVC_SUPP_GIDS` limit), `ExecStart`, `Start` (fork → `ZapStdio` → `SetProcessAttributes` → `setexeccon` → `ExpandArgsAndExecv`), `ExpandArgsAndExecv` (expand_props on args[1..], `LOG(FATAL)` on failure), `service.h` `NR_SVC_SUPP_GIDS=12`; `mount_namespace.cpp` (bootstrap ns); `init.te`; `util.cpp` `expand_props` ("$$"→"$", single "$" = property, missing → false); `procattr.c` (`setexeccon` → open `/proc/thread-self/attr/exec` O_RDWR, write). |
| Stock `system.img`: `/etc/selinux/plat_file_contexts`, `/init.rc` | labels: `/system/bin/init` `init_exec`, `/data/local/tmp(/.*)?` `shell_data_file`, `/dev/kmsg` `kmsg_device`; init.rc: `service ueventd /system/bin/ueventd` `seclabel u:r:ueventd:s0`; `service console /system/bin/sh` `seclabel u:r:shell:s0`; `service flash_recovery /system/bin/install-recovery.sh` (class main, oneshot); `mkdir /data/local/tmp 0771 shell shell`; `late-init` triggers (`late-fs`, `post-fs-data`, …). |
| `root/exploit/vsmart_kgsl_root_v4.c` | defaults attempts=20, delay_us=10, rounds=2; prints `attempt=`, `RACE_WON`, `ROOT_DAEMON_DETACHED`; rc 0 on success, 3 on `RACE_NOT_WON`, 1 on busy socket; abstract root socket `juniper_rootd`; `/data/local/tmp/juniper_root.creds`, `/data/local/tmp/juniper_root_diag.log`; sets SELinux permissive after success. |
| `agents_out/r2_60_semiperm_root_auto.md` | adb shell = uid 2000, groups `2000(shell),1004,1007,1011,1015,1028,3001,3002,3003,3006,3009,3011`; manual procedure `juniper_root 20 10`; Design B. |
| `agents_out/r3_23_kernel_flash_avb.md` | v1 test: `juniper_boot: BLKROSET recovery=1 ok` in dmesg ~1.5 s uptime; must not pre-create /dev nodes. |

Policy facts (verbatim `sesearch` output on `policy.bin`; `seinfo -t kernel -x` → `type kernel, coredomain, domain, mlstrustedsubject`):

```
type_transition kernel init_exec:process init;
allow kernel init:process { rlimitinh share siginh transition };
allow kernel init_exec:file { execute getattr map open read relabelto };
allow init init_exec:file { entrypoint execute getattr map open read };
allow kernel kernel:process { fork getattr getcap getpgid getsched getsession setcap setpgid setrlimit setsched sigchld sigkill signal signull sigstop };
allow kernel kernel:unix_stream_socket { accept append bind connect connectto create getattr getopt ioctl listen lock map read setattr setopt shutdown write };
allow kernel selinuxfs:dir { getattr ioctl lock open read search };
allow kernel selinuxfs:file { getattr ioctl lock map open read write };
allow kernel rootfs:dir { getattr ioctl lock open read search };
allow domain sysfs:dir search;   allow domain system_file:dir { getattr ioctl lock open read search };
allow kernel capability { sys_boot sys_nice sys_resource };      (no CAP_SYS_ADMIN)
allow kernel usbfs:filesystem mount;                              (only mount allow)
allow kernel media_rw_data_file …; allow kernel sdcard_type:file { read write }; allow kernel vold_data_file:file { read write };
allow init self:process { fork … setexec setfscreate setsockcreate … };
allow init shell:process { rlimitinh siginh transition };
allow init shell_exec:file { execute getattr map open read };
allow shell shell_exec:file { entrypoint execute execute_no_trans getattr ioctl lock map open read };
allow init shell_data_file:dir { create getattr ioctl open read relabelto search setattr };
allow init shell_data_file:file { getattr relabelto };            (no read/execute/write)
allow shell shell_data_file:file { append create execute execute_no_trans … write };
allow init proc:file { getattr ioctl lock map open read };        (no write — see §2 paradox)
(absent) kernel -> shell_data_file;  kernel -> kmsg_device:chr_file;  kernel -> init shell_data_file
```

## 2. Design analysis

### (a) Staying in kernel domain vs transitioning

The wrapper runs as `/init` before the policy is loaded; both forked children keep
SID `kernel` after the policy becomes live. Post-policy the kernel domain is
deliberately poor:

- no `shell_data_file` access (cannot stat/read `/data/local/tmp`), no kmsg write
  (`kmsg_device` not allowed), no mount except `usbfs`, no `CAP_SYS_ADMIN`
  (caps = `sys_boot sys_nice sys_resource`), no `security:setenforce`
  (kernel has only `setcheckreqprot`), no way to reload policy;
- it can: fork (`allow kernel kernel:process fork`), use its own unix sockets
  (full allow on `kernel:unix_stream_socket`), stat `/system/bin/init`
  (`domain system_file:dir search` + `init_exec:file getattr`), and stat
  `/sys/fs/selinux/class/*` (`allow kernel selinuxfs:dir …search`).

So staying in `kernel` cannot deliver anything to the root/exploit path. The only
useful stock exit is the type transition that stock first-stage init itself uses
when it re-execs `/system/bin/init`:

```
type_transition kernel init_exec:process init;
allow kernel init:process { rlimitinh share siginh transition };
allow kernel init_exec:file { execute getattr map open read relabelto };
allow init init_exec:file { entrypoint execute getattr map open read };
```

The controller therefore (1) waits in kernel domain until `/system` is mounted and
the policy is live — probed by `stat("/system/bin/init")` AND
`stat("/sys/fs/selinux/class/file")`; the `class/` directory entries are created
by `sel_make_classes()` at policy load, while reading `/sys/fs/selinux/policy`
is not allowed to kernel; (2) `socketpair(AF_UNIX, SOCK_SEQPACKET)` + `fork`;
(3) the child dup2's its end to fd 9 (CLOEXEC cleared) and `execv`s
`/system/bin/init subcontext u:r:init:s0 9` — the stock init "subcontext" mode
(`main.cpp` → `SubcontextMain`): an init-domain process with the normal
`BuiltinFunctionMap`, a protobuf command loop on fd 9, logging via
`KernelLogger` (init may write `/dev/kmsg`) and `SelabelInitialize()` (init may
read `file_contexts_file`).

Why the socketpair survives SELinux: the socketpair's `sk_security->sid` is the
creating process's SID = `SECINITSID_KERNEL`; the kernel's `sock_has_perm()`
returns 0 immediately when `sksec->sid == SECINITSID_KERNEL`, so both the
kernel-domain parent and the init-domain child may `send`/`recv` on it
(subcontext.cpp uses recv/send, not read/write).

The controller then sends one hand-encoded `SubcontextCommand`:

```
SubcontextCommand { oneof command { ExecuteCommand execute_command = 1; } }
ExecuteCommand    { repeated string args = 1; }
args = ["exec", "u:r:shell:s0", "2000", "2000", <11 supp gids>, "--",
        "/system/bin/sh", "-c", <script>]
```

`exec` is the stock builtin `do_exec` → `Service::MakeTemporaryOneshotService`
(grammar `exec [SECLABEL [UID [GID]*] --] COMMAND ARGS...`; `--` at index 15 →
`command_arg = 16 ≤ 4 + NR_SVC_SUPP_GIDS (12)`; 11 supplementary gids ≤ 12) →
`Service::ExecStart()` → `Start()`: fork, `ZapStdio()` (opens /dev/null on 0-2
only), `setgid(2000)`, `setgroups(11)`, `setuid(2000)`,
`setexeccon("u:r:shell:s0")` (`allow init self:process setexec`;
transition rules `allow init shell:process { … transition }`,
`allow init shell_exec:file execute`, `allow shell shell_exec:file entrypoint` —
all present), then `execv("/system/bin/sh", {"-c", script})`. The service
inherits the caller's mount namespace (bootstrap ns, the one the wrapper lives
in — `namespace_flags=0`, no unshare), so it sees `/system` and, once mounted,
`/data`. The reply `success=true` means fork/Start returned; the shell child is
asynchronous. The controller closes its socket end, the subcontext process sees
EOF and exits; the shell is reparented to init.

Alternative considered and rejected: writing `0` to `/sys/fs/selinux/enforce`
from kernel domain — not allowed (`allow kernel security:… setcheckreqprot` only,
no `setenforce`), and even then only permissive, not a transition.

### (b) Serving root requests to uid 0 and apps

- What the v2 boot path adds is exactly the manual r2_60 procedure, automated:
  a **uid 2000 / `u:r:shell:s0`** process (identical to an adb shell) that runs
  `/data/local/tmp/juniper_root` once per boot. The exploit then does its KGSL
  race, installs root creds, sets SELinux permissive and detaches the root
  daemon on the abstract unix socket `juniper_rootd` and the standard `su`
  entry. The wrapper does not change how requests are served afterwards.
- `adb root` is not possible on this stock user build (`ro.debuggable=0`,
  `ro.adb.secure=1`; adbd is `u:r:adbd:s0` AID_SHELL); the wrapper does not
  touch adbd. (r2_60 Design B: after root, start adbd on TCP 5555 from the
  daemon — unrelated to v2.)
- **Apps (`untrusted_app`) cannot talk to anything v2 creates**: the only new
  IPC is the kernel-SID socketpair (no path, unreachable, ends closed) and the
  transient init-domain subcontext process that exists only while the controller
  is alive. Even a deliberate init-domain unix server would only be connectable
  by domains with `allow X init:unix_stream_socket connectto` — shell has it,
  `untrusted_app` has none. Inode-wise `/data/local/tmp` is `0771 shell shell`:
  apps cannot write or traverse it; the log is created 0600 by uid 2000 (shell).
  Apps get root only via the same route as before (the exploit's root daemon if
  it is exposed to them — not part of this wrapper).
- uid 0 requests: after the exploit, `su` from the root daemon answers; before
  that, nothing in v2 runs as root except the stock init domain code paths
  (subcontext init, `setuid(2000)` child). The boot shell is deliberately uid
  2000 so the exploit runs with the same credentials it was tested with
  (it opens `/dev/kgsl-3d0` as shell, writes `/data/local/tmp/*`).

### (c) Re-launching the KGSL exploit at each boot

Every boot: kernel → `/init` (wrapper) → controller waits for policy → init
subcontext → exec service (uid 2000, shell) → `/system/bin/sh -c <script>`.
The script: closes the inherited fd 9 (`exec 9>&-`), waits up to 1800 s for
`/data/local/tmp` to exist and then up to another 1800 s for an executable
`/data/local/tmp/juniper_root` (also `_v4`, `_v3` tried), logs `head_v2 start
uid=… g=… ctx=…`, then runs the exploit once with default arguments
(attempts=20, delay_us=10, rounds=2) and logs `head_v2: rc=…`.

- Fresh-boot window: the shell starts right after policy load (a few seconds
  after boot) and runs as soon as `/data/local/tmp` and the binary are visible
  (post-fs-data creates the dir; it is on the device-encrypted part of /data,
  visible before unlock), i.e. before the UI/GPU consumers touch KGSL. The
  exploit's own 20 attempts with 1 s spacing absorb `/dev/kgsl-3d0` not yet
  existing.
- No same-boot re-run: one invocation per boot (the exploit internally does
  rounds=2 for reclaim retry). If it loses the race (`RACE_NOT_WON`, rc 3) the
  next chance is the next boot.
- The exploit is NOT run "as root" — there is no root yet; it is run as the
  shell user it was built for, and it is the exploit that obtains root.

### (d) install-recovery / OTA suppression beyond BLKROSET

- The v1 watcher is kept unchanged: BLKROSET(1) on the recovery block device
  (by-name, else sysfs `PARTNAME=recovery` + mknod `/dev/juniper_recblk`),
  verified by BLKROGET, retried 30 s; logged `BLKROSET recovery=1 ok` (v1 test).
  Since the block device is read-only at the block layer, `install-recovery.sh`
  (applypatch) fails to write the stock recovery image regardless of its
  domain; `flash_recovery` is a oneshot main-class service in init.rc.
- v1's fallback (bind-mount no-op over `/system/bin/install-recovery.sh` from
  kernel domain) can never succeed under enforcing: kernel has no
  `CAP_SYS_ADMIN` and only `usbfs:filesystem mount`. Kept as-is (harmless,
  fails silently) for v1 parity.
- Nothing was added beyond BLKROSET. In init domain a mount would be possible
  in principle, but not needed: BLKROSET already covers both the OTA
  (applypatch to recovery) and the stock recovery image replacement, and it is
  re-applied every boot before `flash_recovery` runs. `/system` is dm-verity
  (AVB) read-only, so its scripts cannot be edited anyway.

### (e) Making `/system/bin/su` or bind mounts persist

Not achievable and not attempted:
- `/system` is AVB/dm-verity protected, mounted read-only; no persistent write.
- A bind mount does not survive reboot unless recreated each boot; the boot
  shell is shell domain (no mount capability), and the init-domain subcontext
  only runs the builtins we send it (we send only `exec`).
- SELinux has no `su` domain (AOSP `su_exec` type exists, transition is
  userdebug-only; stock policy has no `su` allow for apps/shell). A setuid-root
  binary would also be blocked by SELinux domain checks.
- "Persistence" is therefore: re-run the exploit + root daemon each boot (this
  is what v2 automates); the exploit's own artifacts
  (`juniper_root.creds`, `juniper_root_diag.log`) live on `/data/local/tmp`
  and survive reboots.

### (f) Play Integrity hiding

Skipped: not trivial (testkey-signed boot, permissive SELinux and a root
daemon are all detectable); outside the wrapper.

### The `allow init proc:file write` paradox (recorded, unresolved)

The live policy has `allow init proc:file { getattr ioctl lock map open read }`
and **no write**, yet AOSP 10's `setexeccon()` opens `/proc/thread-self/attr/exec`
O_RDWR (`procattr.c`) and stock `Service::Start()` calls it for every
`seclabel` service (ueventd is critical, the device boots). AOSP 10 sepolicy also
removed the old API-26/27 `allow init proc:file w_file_perms` while keeping
`allow init self:process setexec` — so the write is expected to pass in the
stock environment. The subcontext `exec` builtin performs the *identical* call
path (`Service::Start` → `SetProcessAttributes` → `setexeccon` → `execv`) as
the stock seclabel'd services, so we rely on the empirical stock behaviour.
Kernel-side hooks were verified in `vmlinux.elf` (`selinux_setprocattr` checks
`PROCESS__SETEXEC` on self; inode permission check is the generic
`avc_has_perm_noaudit`). If `setexeccon` nevertheless failed, the forked
service child would `PLOG(FATAL)` after the reply was already `success=true`:
the boot is unaffected (the subcontext process is our own child), and the
symptom is simply an absent `/data/local/tmp/juniper_head_v2.log` plus dmesg
lines `cannot setexeccon`/`cannot execve` (see §5).

Host-tested but device-unverified: the whole exchange (wire format, 4096-byte
limit, arg layout, expand_props escaping — see §3/§4), the readiness probe,
timing, and the script under mksh.

## 3. Implementation

Files under `root/avb_unlock/wrapper_v2/`:

| File | Purpose |
|---|---|
| `wrapper_v2.c` | v2 wrapper: v1 watcher verbatim + controller |
| `build_wrapper_v2.sh` / `build_wrapper_v2.ps1` | run zig 0.14.1 `cc`, then print size, sha256, `file` |
| `wrapper_v2` | built binary (see §4) |

`wrapper_v2.c` structure (top to bottom):

1. **v1 block, verbatim from `boot_init_wrapper.c`**: `kmsg()` (prefix
   `juniper_boot:`, retry 2000×1 ms), `read_small()`, `set_ro()` (BLKROSET +
   BLKROGET), `try_recovery_ro()` (by-name paths, then `/sys/class/block/*/uevent`
   `PARTNAME=recovery`, mknod `/dev/juniper_recblk`, BLKROSET),
   `watcher()` (30 s BLKROSET loop → log; then 30 s wait for
   `/system/bin/install-recovery.sh` → write `/debug_ramdisk/.juniper_noop.sh`
   and `MS_BIND` over it, log result, `_exit(0)`).
2. **`kmsg_once()`** — single non-blocking best-effort kmsg write (already
   prefixed with `juniper_boot:` internally); after policy load the kernel
   domain has no kmsg write permission, so it silently fails (one AVC denial
   at most).
3. **Protobuf encoder** — `v2_varint_len()`, `v2_put_varint()`,
   `v2_build_exec(args, nargs, out, cap)`: `0x0A <len> [0x0A <len> <bytes>]*` =
   `SubcontextCommand.execute_command.args[]`. Returns -1 if > cap (uses
   `V2_MSG_MAX = 4096`, init's `kBufferSize`).
4. **Protobuf reply decoder** — `v2_pb_varint()`, `v2_pb_skip()` (wire types
   0/1/2/5), `v2_parse_failure()` (Failure: field 1 string, field 2 varint),
   `v2_parse_reply()`: field 1 wt 0 → `success`; field 2 wt 2 → `failure`
   (+`error_string` capped at 159 chars, `error_errno`); any other field
   (e.g. field 4 `properties_to_set`) is skipped.
5. **Readiness** — `v2_ready()`: `stat("/system/bin/init")` exists + any x bit,
   and `stat("/sys/fs/selinux/class/file")` exists. `v2_wait_ready(120000)`:
   20 ms poll loop, up to 120 s.
6. **`kV2Script[]`** — the shell script, with every literal `$` written `$$`
   (see "expand_props" below); **`kV2Gids[]`** — the 11 adb-shell supplementary
   gids `1004 1007 1011 1015 1028 3001 3002 3003 3006 3009 3011`.
7. **`v2_subcontext_once()`** — one exchange:
   - `socketpair(AF_UNIX, SOCK_SEQPACKET | SOCK_CLOEXEC, 0, sv)`, `fork()`.
     - child: `close(sv[0])`; if `sv[1] != 9` → `dup2(sv[1], 9)` + close;
       `fcntl(9, F_SETFD, 0)`; `execv("/system/bin/init", {"/system/bin/init",
       "subcontext", "u:r:init:s0", "9", NULL})`; on failure `_exit(127)`.
     - parent: `close(sv[1])`; build the 19 args in a `char *av[24]`:
       `0 "exec"`, `1 "u:r:shell:s0"`, `2 "2000"`, `3 "2000"`,
       `4..14 kV2Gids`, `15 "--"`, `16 "/system/bin/sh"`, `17 "-c"`,
       `18 kV2Script`; `v2_build_exec()`; `send(..., MSG_NOSIGNAL)`;
       `poll(sv[0], POLLIN, 15000)`; `recv()` into a 4096-byte buffer;
       `v2_parse_reply()`; `kmsg_once("v2: subcontext reply success=true" |
       "v2: subcontext reply failure errno=N: …")`; `close(sv[0])`.
     - returns 1 (reply.success), 0 (reply.failure), -1 (no/invalid reply).
8. **`controller()`** — `kmsg("v2 controller start")`; `v2_wait_ready(120 s)`
   (fail → `kmsg_once("v2: system+policy not ready after 120s, giving up")`,
   `_exit(0)`); `kmsg_once("v2: system+policy ready, sending subcontext exec")`;
   up to 2 attempts of `v2_subcontext_once()` (retry only when -1 = no reply,
   with 500 ms pause); if rc != 1 → `kmsg_once("v2: subcontext exec not accepted")`;
   `_exit(0)`.
9. **`main()`** — `fork()` → `watcher()`; `fork()` → `controller()`;
   `execv("/init.real", argv)`; `execl("/init.real", "/init", NULL)`;
   `kmsg("exec /init.real FAILED")`; pause loop. (v1 main + one extra fork.)

Constants: `V2_FD 9` (single digit so mksh can `exec 9>&-`), `V2_MSG_MAX 4096`,
`V2_REPLY_TIMEOUT_MS 15000`, `V2_READY_TIMEOUT_MS 120000`.

### Arg layout vs init's parser

`Service::MakeTemporaryOneshotService` (service.cpp:1275): finds `--` at index
15 → `command_arg = 16`; check `command_arg > 4 + NR_SVC_SUPP_GIDS` → `16 > 16`
false (NR_SVC_SUPP_GIDS = 12, service.h:60). `seclabel = args[1]` (command_arg
> 2), `uid = args[2]` (command_arg > 3), `gid = args[3]`, `nr_supp_gids =
command_arg - 1 - 4 = 11` (≤ 12), command = args[16..]. `name` = `exec 1
(/system/bin/sh -c <script>)`; flags `SVC_ONESHOT | SVC_TEMPORARY`,
`namespace_flags = 0`, `is_updatable()` false (no `updatable` flag parsed).

### The `$$` escaping in `kV2Script` (mandatory)

`Service::Start()` child calls `ExpandArgsAndExecv(args_, …)` (service.cpp:190):
for `i = 1..n-1` it runs `expand_props(args[i], &expanded_args[i])` and
`LOG(FATAL)`s if it returns false. AOSP 10 `util.cpp::expand_props` accepts
`$x.y` and `${x.y}`; `$$` becomes a literal `$`; any other single `$` is taken
as a property name (the whole rest of the string for the legacy form),
`GetProperty("")` → empty → returns false → the service child aborts before
`execv`. So every literal `$` in the shell script is written `$$` in
`kV2Script`; `expand_props` collapses each `$$` to `$`. The expansion was
simulated against the real constant (see §4): 773-byte `kV2Script` → 749-byte
script, byte-identical to the intended shell text (no `${` anywhere).

Expanded script (one line; what `/system/bin/sh -c` receives):

```
exec 2>/dev/null; exec 9>&-; PATH=/system/bin:/system/xbin:/vendor/bin; export PATH; L=/data/local/tmp/juniper_head_v2.log; i=0; while [ ! -d /data/local/tmp ] && [ $i -lt 1800 ]; do sleep 1; i=$((i+1)); done; echo "head_v2 start uid=$(id -u) g=$(id -G) ctx=$(cat /proc/self/attr/current 2>/dev/null) t=$(date)" >> $L; B=; i=0; while [ $i -lt 1800 ]; do for b in /data/local/tmp/juniper_root /data/local/tmp/juniper_root_v4 /data/local/tmp/juniper_root_v3; do if [ -x "$b" ]; then B=$b; break; fi; done; [ -n "$B" ] && break; sleep 1; i=$((i+1)); done; if [ -z "$B" ]; then echo "head_v2: exploit binary not found t=$(date)" >> $L; exit 1; fi; echo "head_v2: running $B t=$(date)" >> $L; "$B" >> $L 2>&1; echo "head_v2: rc=$? bin=$B t=$(date)" >> $L
```

Notes: `exec 2>/dev/null` then `exec 9>&-` close the inherited fd 9 (the shell
otherwise holds the subcontext socket open; `ZapStdio` only touches 0-2, so fd
9 is inherited by the shell child and must be closed by the script); the
subcontext process then sees EOF when the controller closes its end and exits.
Output goes to `/data/local/tmp/juniper_head_v2.log` (created by the shell,
0600, uid 2000). Waits: 1800 s for `/data/local/tmp` + 1800 s for the binary.

### /dev nodes

`wrapper_v2.c` creates no /dev node before/while stock init runs: no `mknod`
except v1's `/dev/juniper_recblk` (only reached in the watcher when the sysfs
`PARTNAME=recovery` branch is used, identical to tested v1); it only opens
`/dev/kmsg` (created by init.real). This preserves the FirstStageMain
`CHECKCALL(mknod)` rule (EEXIST → LOG(FATAL)).

### Host-side test

`agents_out/_r3_82/v2_host_test.c` includes `wrapper_v2.c` with `main` renamed
and checks (gcc 16.2 in WSL Debian):
- encode layout of a small `exec` command (tag/length/arg sequence, total
  length = header + inner);
- reply parsing: `success` (08 01), `failure` with string + errno, a
  `properties_to_set` field skipped before success, truncated varint → not
  parsed;
- the real 19-arg message: `len=901` ≤ 4096; `--` at 15, `command_arg=16`,
  `supp_gids=11`, args[16]="/system/bin/sh", args[17]="-c";
- `expand_props_lite(kV2Script)` (same walk as util.cpp for non-`${` strings):
  773 → 749 bytes, `strcmp` equal to the intended script; the un-doubled
  script fails expansion (sanity: escaping is required);
- the expanded script passes `sh -n` (dash). mksh is not installed in WSL;
  the script uses POSIX/mksh-compatible syntax only (single-digit fd `9`).

## 4. Build evidence

Command (from the repo root, via `sh root/avb_unlock/wrapper_v2/build_wrapper_v2.sh`;
same line as the v1 README build):

```
root/tools/zig-x86_64-windows-0.14.1/zig.exe cc -target aarch64-linux-musl \
    -static -Os -s -Wall -Wextra -o wrapper_v2 wrapper_v2.c
```

zig 0.14.1 exited 0 with **no warnings**; script output:

```
-rw-r--r-- 1 Ignat 197121 46296 Dec 21 18:42 wrapper_v2
b3270b5c0d9fce509c1c8546628180c34bec82e99055a80dd49219957fec8507 *wrapper_v2
wrapper_v2: ELF 64-bit LSB executable, ARM aarch64, version 1 (SYSV), statically linked, stripped
```

- `root/avb_unlock/wrapper_v2/wrapper_v2`: **46,296 bytes**, sha256
  `b3270b5c0d9fce509c1c8546628180c34bec82e99055a80dd49219957fec8507`.
- (v1 reference: `init_wrapper` 40,896 B sha256
  `ec7b4f0ee408ccbc4b48dd3a408fd184aea4fa60ffff68327646d95dbb47999`; `blkroset`
  25,976 B; `boot_new.img` 12,750,848 B sha256
  `8c5962951651d35fc481d9c521f4337d9d23aded2bf2e1e90d7b706d5371358d`;
  `vbmeta_new.img` 65,536 B sha256 `d4f0e03a…`.)

Host test (WSL Debian, gcc 16.2.0):

```
$ gcc -Wall -Wextra -o /root/r382_a10/v2_host_test .../agents_out/_r3_82/v2_host_test.c
gcc_rc=0
$ /root/r382_a10/v2_host_test
full exec message: nargs=19 len=901 (init limit 4096)
command_arg=16 (limit 4+12=16) supp_gids=11
kV2Script=773 bytes -> expanded=749 bytes, expected=749 bytes
wrote /root/r382_a10/v2_expanded.sh
ALL OK
test_rc=0
$ sh -n /root/r382_a10/v2_expanded.sh
shn_rc=0            (750-byte file: expanded script + \n)
```

(The only host-gcc warning is the pre-existing v1 `snprintf` truncation note in
`try_recovery_ro` under `-Wformat-truncation`; the zig aarch64 build is clean.)

Not built: no new boot.img / vbmeta (per brief). When needed:
`python -I -X utf8 root/avb_unlock/build_boot_vbmeta.py --boot-stock boot_stock.img
--vbmeta-stock refs/backup/vbmeta.img --wrapper root/avb_unlock/wrapper_v2/wrapper_v2
--key root/avb_unlock/testkey_rsa4096.pem --out-dir out`.

## 5. Risks / rollback / test checklist

### Risks and soft-brick paths

1. **/dev pre-creation** — stock `FirstStageMain()` `CHECKCALL`s `mknod()` and
   `LOG(FATAL)`s on `EEXIST`. wrapper_v2 pre-creates nothing; the only `mknod`
   is v1's `/dev/juniper_recblk` in the watcher fallback (unchanged, tested).
2. **Watcher unchanged** — BLKROSET on recovery stays the v1 working barrier
   (`juniper_boot: BLKROSET recovery=1 ok` in the v1 test).
3. **Controller is isolated** — a forked child of PID 1 before the exec of
   `/init.real`; any failure (120 s readiness timeout, socketpair/fork/exec,
   send, 15 s poll timeout) ends only in `controller()` calling `_exit(0)`.
   PID 1 does not wait for it; stock first-stage/second-stage boot does not
   depend on it. Worst case = v1 behaviour only.
4. **Subcontext process** — an init-domain child of the controller, alive only
   while the socket is open; after `close(sv[0])` it sees EOF and returns from
   `SubcontextMain`. It is not in init's ServiceList (no restart loop).
5. **Boot shell** — uid 2000 `u:r:shell:s0`, runs at most until its waits end
   (30–60 min) and then exits; it runs the tested v4 binary with defaults
   (20 attempts, 10 µs delay, 2 rounds). On success the exploit sets SELinux
   permissive and detaches `juniper_rootd` — the same end state as the manual
   r2_60 procedure, only earlier (before unlock). No unlock, no wipe, no
   automatic reboot on failure (rc 3 is logged).
6. **AVC noise** — after policy load `kmsg_once` in kernel domain is denied
   (one `avc: denied { open } … scontext=u:r:kernel … kmsg_device` line,
   harmless). Only one `kmsg` line "v2 controller start" is pre-policy.
7. **Untested on device** — the exchange, the transition, `setexeccon` in
   init domain (paradox above), timing, mksh behaviour. Failure detection:
   missing `/data/local/tmp/juniper_head_v2.log` + dmesg lines (checklist).

### Rollback

- `boot_new.img` (12,750,848 B, sha256
  `8c5962951651d35fc481d9c521f4337d9d23aded2bf2e1e90d7b706d5371358d`) stays on
  `/data/local/tmp` and is the rollback image (v1 wrapper). Flash it back to
  the boot partition via fastboot/TWRP when the phone is accessible.
- Rebuild path: `build_boot_vbmeta.py … --wrapper init_wrapper` (sha
  `ec7b4f0e…`) → boot_new.img; `vbmeta_new.img` sha `d4f0e03a…`.
- The only persistent changes are the boot/vbmeta partitions; `/data` is
  untouched by the wrapper (the exploit writes its own files as before).

### Test checklist (when the phone is back)

0. Preconditions: phone reachable via adb; `adb shell ls -l
   /data/local/tmp/juniper_root` exists; boot_new.img present on the device.
1. Build the v2 boot image on the host with `build_boot_vbmeta.py --wrapper
   root/avb_unlock/wrapper_v2/wrapper_v2` (see §4); flash boot + vbmeta via
   fastboot (or TWRP).
2. Boot; `adb shell dmesg | grep -E 'juniper_boot|SVC_EXEC|subcontext|avc.*denied'`
   — expect `juniper_boot: BLKROSET recovery=1 ok`, `juniper_boot: v2
   controller start`, `init: SVC_EXEC service 'exec 1 (…)` … `(uid 2000 gid
   2000+11 context u:r:shell:s0) started; waiting…`; optionally one kernel→
   kmsg_device `avc: denied`.
3. `adb shell cat /data/local/tmp/juniper_head_v2.log` — expect `head_v2 start
   uid=2000 g=2000 1004 1007 1011 1015 1028 3001 3002 3003 3006 3009 3011
   ctx=u:r:shell:s0 t=…`, `head_v2: running /data/local/tmp/juniper_root t=…`,
   exploit output (`pid=… round=1/2 … RACE_WON … ROOT_DAEMON_DETACHED`),
   `head_v2: rc=0 bin=… t=…`.
4. `adb shell getenforce` → `Permissive`; `adb shell /data/local/tmp/juniper_root
   status`; su check (`… juniper_root su -c id` → uid=0);
   `/data/local/tmp/juniper_root_diag.log`.
5. Recovery protection: recovery partition hash still equals the TWRP image;
   `adb shell dmesg | grep -i install-recovery`.
6. Reboot ×3, repeat 2–4 → relaunch happens on every boot.
7. Diagnostics if no root / no log: `dmesg` for `cannot expand` ($$ escaping
   regression), `cannot setexeccon` / `cannot execve` (the paradox would show
   here, in the service child), absence of `SVC_EXEC service 'exec` (reply was
   a failure or the subcontext never ran), `juniper_boot: v2: subcontext reply
   failure errno=…` (best effort), `v2: system+policy not ready after 120s`.
8. On any boot failure: power off, enter fastboot/TWRP, flash boot_new.img
   (sha `8c596295…`) → back to v1.
