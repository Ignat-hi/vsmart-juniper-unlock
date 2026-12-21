# R3-94 — Linux kernel requirements for Android 16 (crDroid 16 / LineageOS 23) on 4.14 arm64 (SM6125/trinket, ginkgo-q-oss baseline)

Replacement for R3-24. Host-only, no adb/phone, no commit/push. Date 2026-12-21.
Scratch: `agents_out/_r3_a16kern/r3_94/` (CDD16 html, api json, fetched raw sources). Read-only inputs used:
`agents_out/_r3_79/resolved.config` (sha256 `8c467c3b…`, = `/root/r3_79/keep/resolved.config` after build),
`agents_out/_r3_79/juniper_defconfig` (`47ea97eb…`), `kernel_juniper/arch/arm64/configs/juniper_defconfig` (`de316be0…`, stock, `MODULE_SIG_FORCE=y`),
`agents_out/_r3_kconfig/{ginkgo_tree_files.txt,linux-src/}` (ginkgo-q-oss @`82e7d595` file list + sparse Kconfig),
`agents_out/_r3_a16kern/` (LOS 23.2/22.2 trinket defconfigs, 3560-commit log window, `web/los232_tree.json`, `web/cgroups_a16.json`, `web/task_profiles_a16.json`, `web/a16_processgroup.cpp`, `web/los232_cgroup.c`).

## TL;DR

1. **LineageOS already runs Android 16 (and 17) on this exact 4.14 SM6125 kernel**: `LineageOS/android_kernel_xiaomi_sm6125` has branches `lineage-22.2, 23.0, 23.1, 23.2, 24.0`; the `lineage-23.2` Makefile is **4.14.357-openela** (OpenELA continues 4.14 LTS). `ginkgo` (Redmi Note 8/8T) is an official LOS device: `download.lineageos.org/api/v2/devices/ginkgo` returns `versions:["24.0"]`, XDA has an official LOS 23.2 (Android 16) thread for ginkgo/willow.
2. **crDroid has no 16.x for ginkgo**: `crDroidAndroid/android_device_xiaomi_ginkgo` branches stop at `15.0` (also `15.0-29.05.2025`); `crDroidAndroid/android_kernel_xiaomi_sm6125` has only `15.0`; `crDroidAndroid/android_kernel_xiaomi_ginkgo` tops at `15.0`. crDroid 16 on juniper/ginkgo therefore means building crDroid 16 on top of the LOS 23.x device+kernel trees (or porting crDroid's frameworks on top).
3. **Other 4.14 SoCs mostly stopped at Android 15**: LineageOS kernel repos for sdm660, msm8998 and sdm845 top out at `lineage-22.2`. Only SM8150 (4.14, `sm8150/lineage-20` merged into sm6125's branch) and SM6125 continue to LOS 23.x/24.0. So SM6125's official LOS 23.x 4.14 kernel is the **reference working solution** and its diff vs ginkgo-q-oss is the de-facto "Android 16 on 4.14" patch set.
4. **What is truly needed to boot Android 16 userspace** on our config: AOSP's Android 16 `cgroups.json` uses cgroup v1 (blkio, cpu, cpuset) **plus cgroup v2 freezer (required) and cgroup v2 memory (optional, NeedsActivation)**; `processgroup.cpp` uses **`cgroup.kill`** when present (falls back to scanning `cgroup.procs`); task profiles touch `cpu.uclamp.*`, `cgroup.freeze`, `*.pressure`. On 4.14.117 ginkgo: cgroup v1 stack + per-cgroup PSI files (`io/memory/cpu.pressure`) are **in source but `CONFIG_PSI` is not set**; **cgroup v2 freezer** (upstream 5.2) is **absent**; `cgroup.kill` (5.14) absent; uclamp absent (LOS 23.2 defconfig also leaves UCLAMP off).
5. **Feature gaps in ginkgo-q-oss 4.14.117 vs LOS 23.2 (4.14.357) defconfig**: missing sources → `ANDROID_BINDERFS`, `FS_VERITY(+BUILTIN_SIGNATURES)`, `INCREMENTAL_FS` (incfs), `EROFS_FS`, `BLK_INLINE_ENCRYPTION(+FALLBACK)`, fscrypt v2 (`fs/crypto/{hkdf,keyring,keysetup,keysetup_v1,inline_crypt}.c`), `USERFAULTFD` (Kconfig exists, off), `BPF_JIT`/`BPF_JIT_ALWAYS_ON` (Kconfig exists, off), `KFENCE` (debug, optional). Present in ginkgo source and only needing config: `PSI` (+ per-cgroup pressure), `BPF_SYSCALL`/`CGROUP_BPF` (already y), `BPF_JIT` (off → on), `USERFAULTFD` (off → on), `CRYPTO_LZ4` (off → on).
6. **Already fine (no change)**: binder IPC `binder,hwbinder,vndbinder`, ashmem, ION, dm-verity(+FEC), dm-default-key, fscrypt v1 + Qualcomm ICE (`EXT4_FS_ICE_ENCRYPTION`, `F2FS_FS_ENCRYPTION`, `SCSI_UFS_QCOM_ICE`), overlayfs, FUSE, quota, SELinux, seccomp filter, cgroup v1 (cpu/cpuset/memcg/blkio/freezer), `SCHED_WALT` + `SCHED_TUNE` + `DEFAULT_USE_ENERGY_AWARE`, schedutil.
7. **Bottom line**: keep the juniper plan (ginkgo-q-oss 4.14.117 + vendor drivers, `MODULE_SIG_FORCE=n`, vermagic `4.14.117-perf+`), but pull the Android-16 feature backports from `LineageOS/android_kernel_xiaomi_sm6125` `lineage-23.2` — minimum set for a bootable Android 16 userspace: **CONFIG_PSI=y, BPF_JIT(+ALWAYS_ON), cgroup v2 freezer backport, binderfs backport, fs-verity, fscrypt v2 + blk-crypto (or explicit agreement to stay on fscrypt v1), incfs, EROFS, USERFAULTFD**. If feasible, **use the LOS lineage-23.2 tree (4.14.357-openela) as the base and port juniper drivers onto it** — it already carries all of this (fewer and better-tested changes than hand-porting ~10 subsystems into 4.14.117).

---

## 1. Android 15/16 kernel requirements (official AOSP sources + Android 16 userspace artifacts)

### 1.1 What AOSP documents say (fetched 2026-12-21)

| Area | Requirement / fact | Source |
|---|---|---|
| cgroups | Android 10+ uses cgroup abstraction + task profiles (`cgroups.json`, `task_profiles.json`, `SetTaskProfiles`). `cgroups.json` has `Cgroups` (v1) and `Cgroups2` sections; Android 12+ allows `Optional: true` controllers. | https://source.android.com/docs/core/perf/cgroups |
| eBPF | eBPF programs at `/system/etc/bpf/` loaded at boot via `bpf(2)`; program types: kprobe, tracepoint, skfilter, schedcls, `cgroupskb`/`cgroupsock` (run on socket creation in a cgroup). | https://source.android.com/docs/core/architecture/kernel/bpf |
| BPF config | Required/expected: `CONFIG_BPF_SYSCALL`, `CONFIG_BPF_JIT`, `CONFIG_HAVE_EBPF_JIT`, `CONFIG_BPF_EVENTS`, `CONFIG_CGROUP_BPF`, `CONFIG_BPF_JIT_ALWAYS_ON`, `CONFIG_BPF_UNPRIV_DEFAULT_OFF`, `CONFIG_NET_CLS_BPF`, `CONFIG_NET_ACT_BPF`, `CONFIG_DEBUG_INFO_BTF`, `CONFIG_BPF_LSM`; kprobes/uprobes/tracepoints. | https://android.googlesource.com/platform/external/bcc/+/HEAD/docs/kernel_config.md |
| Filesystems | Android requires **fscrypt** (file-based encryption) and **fsverity** (file-based authentication); patch-supported FS: ext4, f2fs, fuse, incfs, vfat, EROFS, exfat (5.10+); **sdcardfs deprecated — only supported in kernel 4.14 and earlier**; supported VFS incl. **overlayfs**, tmpfs, procfs, sysfs, debugfs, tracefs. | https://source.android.com/docs/core/architecture/android-kernel-file-system-support |
| EROFS | Read-only compressed FS, **introduced in Linux 4.19**; optional unless system/vendor images are built as `erofs` (`BOARD_*IMAGE_FILE_SYSTEM_TYPE := erofs`). | https://source.android.com/docs/core/architecture/kernel/erofs |
| incfs | Incremental FS (streaming installs / `adb install --incremental`). | https://source.android.com/docs/core/architecture/kernel/incfs |
| modules | android-base.config covers loadable-module options; non-GKI vendor kernels keep their own signing policy (GKI/KMI not applicable to a 4.14 vendor kernel). | https://source.android.com/docs/core/architecture/kernel/loadable-kernel-modules ; .../kernel/android-common |
| kernel/configs 4.14 | Both ginkgo-q-oss and LOS 23.2 ship `kernel/configs/android-base-arm64.cfg` (5 lines: `ARMV8_DEPRECATED, CP15_BARRIER_EMULATION, SETEND_EMULATION, SWP_EMULATION` — all y in our config) and `android-fetch-configs.sh` = `curl …/kernel/configs/+archive/master/android-4.14.tar.gz`. Identical in both trees. | tree files (gh api) |
| Android 16 CDD | No explicit minimum kernel version in the CDD (68 "kernel" sentences: memory sizing, GPU `gpu_work_period` tracepoint, keystore isolation). Kernel-version expectations come from GKI/launch rules, not the CDD. | https://source.android.com/docs/compatibility/16/android-16-cdd |
| 16 KB pages | Android 15+ adds optional 16 KB page-size support (new arm64 targets); Android 16 adds a developer toggle/backcompat. A 4 KB-page 4.14 arm64 kernel remains valid. | https://developer.android.com/guide/practices/page-sizes ; .../16kb-page-size/16kb |

### 1.2 What Android 16 userspace actually asks the kernel for (AOSP files captured in `agents_out/_r3_a16kern/web/`)

- `cgroups_a16.json`: cgroup **v1** `blkio` `/dev/blkio`, `cpu` `/dev/cpuctl`, `cpuset` `/dev/cpuset`; cgroup **v2** at `/sys/fs/cgroup` with controllers **`freezer` (required, path ".")** and **`memory` (path ".", `NeedsActivation: true`, `MaxActivationDepth: 3`, `Optional: true`)**.
- `task_profiles_a16.json`: 17 attributes — `cpuset` files (`background/cpus`, `top-app/cpus`, …), **v1 `memory.*`** files (`memory.limit_in_bytes`, `memory.swappiness`, `memory.pressure_level`, `cgroup.event_control`), **`cpu.uclamp.min/max/latency_sensitive`**, **v2 freezer `cgroup.freeze`**, `cgroup2` `cgroup.procs`.
- `a16_processgroup.cpp`: kills via `CGROUPV2_HIERARCHY_NAME` path + **`PROCESSGROUP_CGROUP_KILL_FILE "cgroup.kill"`** when that file exists ("cgroup.kill is not on the root cgroup, so check a non-root cgroup…"), otherwise iterates `cgroup.procs` and signals each PID; `ConvertUidPidToPath(..., v2_path)` for v2.
- `los232_cgroup.c` (LOS 23.2, 4.14.357): exposes `cgroup.type`, **`cgroup.freeze`** (line 4809), **`io.pressure` / `memory.pressure` / `cpu.pressure`** (4816/4824/4832), `include <linux/psi.h>`, `psi_trigger_create/poll` — i.e. per-cgroup PSI on cgroup v2.
- `ginkgo kernel/cgroup/cgroup.c` (4.14.117 raw): already has `#ifdef CONFIG_PSI` blocks with **`io.pressure`, `memory.pressure`, `cpu.pressure`** (lines 4534/4542/4550) and `psi_show(...)`/`psi_trigger_*` (lines 3339-3405) — Xiaomi's 4.14.117 already backported per-cgroup PSI; it is simply **not enabled** (`# CONFIG_PSI is not set`). No `cgroup.freeze`, no `cgroup.kill`.

### 1.3 Requirement → status on our candidate kernel (ginkgo-q-oss 4.14.117 + `resolved.config` r3_79)

| Requirement | Why Android 16 needs it | Source / Kconfig in ginkgo-q-oss | `resolved.config` (r3_79) | Verdict |
|---|---|---|---|---|
| cgroup v1 + task profiles | cpuset/cpu/blkio scheduling | `kernel/cgroup/*` | `CGROUPS=y, CPUSETS=y, CGROUP_SCHED=y, FAIR/RT_GROUP_SCHED=y, MEMCG=y, MEMCG_SWAP=y, BLK_CGROUP=y, CGROUP_CPUACCT=y, CGROUP_FREEZER=y, CGROUP_BPF=y, CFQ_GROUP_IOSCHED=y` | OK |
| cgroup v2 freezer (`cgroup.freeze`) | A16 `cgroups.json` required v2 controller; app freezing (CachedAppOptimizer) | **absent** (upstream 5.2; LOS 23.2 backport `3a42bdce1db0 "BACKPORT: cgroup: cgroup v2 freezer"` + `959b27e6d920` rename → `legacy_freezer.c`) | n/a | **missing → backport** |
| cgroup v2 memory controller | optional in A16 cgroups.json; memory pressure/limits | 4.14 has v2 memory controller code in `kernel/cgroup/cgroup.c` (4.5+) | `MEMCG=y` | present, optional |
| `cgroup.kill` | fast SIGKILL of a process group | absent (5.14); A16 falls back to `cgroup.procs` loop | n/a | optional |
| PSI | lmkd, pressure stall monitors (`*.pressure` triggers) | `kernel/sched/psi.c`, `include/linux/psi.h`, `init/Kconfig:487 config PSI`; per-cgroup psi in `cgroup.c` | **`# CONFIG_PSI is not set`** | **enable `CONFIG_PSI=y`** (LOS 23.2 has it y) |
| uclamp (`cpu.uclamp.*`) | task profile attrs (optional attrs) | not in 4.14.117 | absent | not required (LOS 23.2 defconfig also off) |
| eBPF | netd/BPF loader, `time_in_state`, cgroup socket filters | `kernel/bpf/{syscall,verifier,cgroup,arraymap,hashtab,helpers,stackmap,devmap}.c`; Kconfig `BPF_SYSCALL`, `CGROUP_BPF`, `BPF_JIT_ALWAYS_ON` exist | `BPF_SYSCALL=y, CGROUP_BPF=y, NET_CLS_BPF=y, BPF_EVENTS=y, HAVE_EBPF_JIT=y`; **`BPF_JIT` not set** | enable **`BPF_JIT=y` (+`BPF_JIT_ALWAYS_ON=y`)**; no eBPF backport needed for basic netd (4.14.117 has enough; LOS 23.2 additionally backported ringbuf/bpf_iter/btf/trampoline/LSM for newer programs) |
| binder IPC | all IPC | `drivers/android/binder.c` | `ANDROID_BINDER_IPC=y`, `ANDROID_BINDER_DEVICES="binder,hwbinder,vndbinder"` | OK |
| binderfs | dynamic binder devices (`/dev/binderfs`, new libbinder/init paths) | **absent** (`binderfs.c` 5.0) | absent | **backport** (LOS 23.2: `ANDROID_BINDERFS=y`) |
| ashmem | legacy shared memory | `drivers/staging/android/ashmem.c` | `ASHMEM=y` | OK (LOS 23.2 still y) |
| ION / dma-buf heaps | graphics buffers | `drivers/staging/android/ion/*` | `ION=y` (+msm heaps via DT) | OK (LOS 23.2 still `ION=y`, no dma-buf heaps) |
| fscrypt v1 + ICE | FBE on ext4/f2fs, metadata encryption | `fs/crypto/{bio,crypto,fname,keyinfo,policy,hooks,fscrypt_ice}.c`; `dm-default-key.c`; `EXT4_FS_ICE_ENCRYPTION`, `SCSI_UFS_QCOM_ICE`, `MMC_SDHCI_MSM_ICE` | `FS_ENCRYPTION=y, EXT4_FS_ENCRYPTION=y, EXT4_FS_ICE_ENCRYPTION=y, F2FS_FS_ENCRYPTION=y, DM_DEFAULT_KEY=y` | OK (v1) |
| fscrypt v2 / inline crypt | v2 policies, hardware-wrapped keys (A16 `FsCrypt.cpp`/`libfscrypt`) | **absent** (`fs/crypto/{hkdf,inline_crypt,keyring,keysetup,keysetup_v1}.c`, `block/blk-crypto*.c`) | absent | **backport** (LOS 23.2: `BLK_INLINE_ENCRYPTION=y`, `_FALLBACK=y`, `FS_ENCRYPTION_INLINE_CRYPT=y`) or decide to stay v1 |
| fs-verity | APK/fs verification | **absent** (`fs/verity/`) | absent | **backport** (LOS 23.2: `FS_VERITY=y`, `FS_VERITY_BUILTIN_SIGNATURES=y`) |
| incfs | incremental installs | **absent** (`fs/incfs/`) | absent | **backport** (LOS 23.2: `INCREMENTAL_FS=y`) |
| EROFS | erofs images | **absent** | absent | optional; backport if system/vendor built erofs (LOS 23.2 perf: `EROFS_FS=y`) |
| overlayfs | remount/GSI/overlay | `fs/overlayfs/` (11 files) | `OVERLAY_FS=y` (`REDIRECT_DIR`/`INDEX` off) | OK; enable redirect/index if overlay remount needs them |
| FUSE | /sdcard emulation (sdcardfs replaced) | `fs/fuse/*` (no `passthrough.c`) | `FUSE_FS=y`; `SDCARD_FS=y` also on | OK; FUSE passthrough backport optional/perf |
| dm-verity / AVB | verified boot | `dm-verity-avb.c`, `dm-bow.c`, `dm-default-key.c` | `DM_VERITY=y, DM_VERITY_FEC=y, DM_BOW`/`DM_VERITY_AVB` absent | OK (AVB in boot, not kernel) |
| quota | disk quotas | `fs/quota` | `QUOTA=y, QUOTA_NETLINK_INTERFACE=y` | OK |
| seccomp | app sandbox | `CONFIG_SECCOMP` | `SECCOMP=y, SECCOMP_FILTER=y` | OK |
| SELinux | mandatory MAC | `security/selinux` (51 files; policycaps incl. `nnp_nosuid_transition`, `always_check_network`, `extended_socket_class`, `cgroup_seclabel` as in LOS 23.2) | `SECURITY_SELINUX=y`, `DEFAULT_SECURITY_SELINUX`, `SECURITY_PERF_EVENTS_RESTRICT=y` | OK for 4.14-class sepolicy; LOS 23.2 has ~10 SELinux backports (anonymous inode class, genfs/kernfs xattr order, runtime-disable) — take if policy needs them |
| namespaces | mount/pid/user ns | `NAMESPACES=y, NET_NS=y` | `UTS_NS/PID_NS/USER_NS` not set | OK (LOS 23.2 also leaves PID_NS off, no USER_NS) |
| module signing | vendor `.ko` load | — | `MODULE_SIG=y, MODULE_SIG_FORCE=n, MODVERSIONS=y` | keep FORCE off (stock differs: repo `juniper_defconfig` has FORCE=y) |
| KFENCE / SCS / LTO / WIREGUARD | hardening only (LOS 23.2 perf adds them in 23.x) | absent in 4.14.117 | off | optional, not needed to boot |
| memfd | memfd_create | in `mm/shmem.c` (`SYSCALL_DEFINE2(memfd_create)` line 3726), unconditional since 3.17; no `CONFIG_MEMFD_CREATE` in 4.14 Kconfig (also absent from LOS 23.2 defconfig) | n/a | OK |
| pidfd / clone3 | newer bionic/ART | 4.14 lacks pidfd/clone3; LOS 23.2 backported (`clone3` 11 commits, `pidfd` 3, `arm64: Implement copy_thread_tls`) | absent | optional; take from LOS if bionic needs them |

---

## 2. Real-world: Android 16 on 4.14 / SM6125 / ginkgo

### 2.1 LineageOS — official Android 16+ on this exact 4.14 SM6125 kernel

- `gh api repos/LineageOS/android_kernel_xiaomi_sm6125/branches` → `lineage-17.1, 18.1, 19.1, 22.2, 23.0, 23.1, 23.2, 24.0`.
  `LineageOS/android_device_xiaomi_ginkgo` and `…_sm6125-common` → `lineage-17.1, 18.1, 19.1, 20, 22.2, 23.0, 23.1, 23.2, 24.0`.
- Kernel `Makefile` (gh api contents): `lineage-23.2` = **4.14.357-openela**; `lineage-22.2` = 4.14.356-openela-rc1; `MiCode/Xiaomi_Kernel_OpenSource@ginkgo-q-oss` = **4.14.117**. LOS tree `.elts/meta/` lists 4.14.337/338 → the branch is rebased on OpenELA 4.14 LTS, not on 4.14.117.
- LOS tree JSON (`los232_tree.json`, commit `77d2912bc00e…`, 2026-09-19 "Merge remote-tracking branch 'sm8150/lineage-20' into lineage-23.2", 74 094 entries, truncated) contains the Android-16 backports **in-tree**:
  `kernel/sched/psi.c` + per-cgroup psi in `kernel/cgroup/cgroup.c` (`io/memory/cpu.pressure`, `cgroup.freeze`); `kernel/cgroup/{cgroup.c,cgroup-v1.c,freezer.c,legacy_freezer.c,namespace.c,pids.c,rdma.c,cpuset.c}`;
  `kernel/bpf/{cgroup,ringbuf,bpf_iter,bpf_lsm,local_storage,btf,trampoline,struct_ops,…}.c` (57 entries);
  `drivers/android/{binder.c,binderfs.c}`; `fs/verity/*` (11 files incl. `signature.c`); `fs/incfs/*` (13); `fs/erofs/*` (21);
  `fs/crypto/{hkdf.c,inline_crypt.c,keyring.c,keysetup.c,keysetup_v1.c,policy.c,…}` (v2 fscrypt) + `block/blk-crypto.c` + `blk-crypto-fallback.c`;
  `fs/fuse/passthrough.c`; `fs/overlayfs/*` (11 files, same set as ginkgo); `drivers/staging/android/{ashmem.c,ion/*,lowmemorykiller.c}`;
  `drivers/md/{dm-default-key.c,dm-verity-avb.c,dm-bow.c}`; `mm/kfence/*`; `lib/stackdepot.c`; `security/selinux/*` (52 files); no `drivers/dma-buf/heaps`, no `mm/memfd.c`.
- `lineage-23.2__trinket-perf_defconfig` (716 lines, pulled in `_r3_a16kern/`) — key values:
  `PSI=y, CGROUPS=y, MEMCG=y, MEMCG_SWAP=y, BLK_CGROUP=y, CGROUP_SCHED=y, CGROUP_FREEZER=y, CPUSETS=y, CGROUP_CPUACCT=y, CGROUP_BPF=y, SCHED_WALT=y, SCHED_TUNE=y, DEFAULT_USE_ENERGY_AWARE=y, NAMESPACES=y, # CONFIG_PID_NS is not set` (no USER_NS, no CGROUP_PIDS, no CGROUP_DEVICE);
  `BPF_SYSCALL=y, BPF_JIT_ALWAYS_ON=y, USERFAULTFD=y, IKHEADERS=y, ANDROID_BINDER_IPC=y, ANDROID_BINDERFS=y, ASHMEM=y, ION=y`;
  `DM_DEFAULT_KEY=y, DM_VERITY=y, DM_VERITY_FEC=y, BLK_INLINE_ENCRYPTION=y, BLK_INLINE_ENCRYPTION_FALLBACK=y, F2FS_FS_ENCRYPTION=y, FS_ENCRYPTION_INLINE_CRYPT=y, FS_VERITY=y, FS_VERITY_BUILTIN_SIGNATURES=y, QUOTA=y, QUOTA_NETLINK_INTERFACE=y, FUSE_FS=y, OVERLAY_FS=y, EROFS_FS=y (+PCPU_KTHREAD, …_HIPRI), INCREMENTAL_FS=y, CRYPTO_LZ4=y`;
  hardening: `KFENCE=y (sample 500, 63 objects), SHADOW_CALL_STACK=y, LTO_CLANG=y, MODULE_SIG_FORCE=y`.
  LOS 22.2 → 23.2 perf defconfig diff (only): `+LTO_CLANG, +SHADOW_CALL_STACK, +EROFS_FS(+2 PCPU opts), +KFENCE(+params), +WIREGUARD, +HIDRAW, +CRYPTO_SHA1`, `MODULE_SIG_SHA512→SHA256`, `-ARM64_CRYPTO`, `-RD_LZ4 not set`. → **the move 22.2→23.2 on 4.14 added no new Android-16-blocking feature**; the heavy backports were already in the sm8150/lineage-20 merge stream.
- Commit-log window `commits_23.2.txt` (3560 commits, 2026-09-19 back to ~2025): prefixes `UPSTREAM: 2282, BACKPORT: 591, FROMGIT: 33, ANDROID: 17`; keyword hits `bpf 1582, cgroup 105, userfaultfd 61, kfence 37, selinux 31, binder 17, clone3 11, pidfd 3, freezer 3`. Named examples: `3a42bdce1db0 BACKPORT: cgroup: cgroup v2 freezer`, `959b27e6d920 UPSTREAM: cgroup: rename freezer.c into legacy_freezer.c`, `a434b7e4d1e5 UPSTREAM: cgroup: add tracing points for cgroup v2 freezer`, `9d237be07ea3 BACKPORT: kernel/sched/psi.c: expose pressure metrics on root cgroup`, `c4d3b3ec180e arm64: configs: vendor: enable CONFIG_EROFS_FS=y`, `d0e8ec39ab80 …high priority kthreads for erofs`, `8e75cd4b578f …Enable CONFIG_SHADOW_CALL_STACK`, KFENCE backport series (37 commits), `d05a02bda12f UPSTREAM: arm64: Implement copy_thread_tls`, `eb8eff544d75 UPSTREAM: clone3: validate stack arguments`, `BACKPORT: selinux: teach SELinux about anonymous inodes`, `ANDROID: dm-bow: Protect Ranges fetched and erased from the RB tree`.
- Official device status: `https://download.lineageos.org/api/v2/devices/ginkgo` → `{"dependencies":[…,"android_kernel_xiaomi_sm6125"],"model":"ginkgo","name":"Redmi Note 8 / 8T","oem":"Xiaomi","versions":["24.0"]}`; download page snippet: `lineage-24.-20261209-nightly-ginkgo-signed.zip` (Android 17, Dec 2026). XDA: "[GENERAL] [SHARED] [ROM] [16] [OFFICIAL] LineageOS 23.2 for Xiaomi Redmi Note 8/8T [ginkgo/willow]". So ginkgo went 22.2 → 23.x → 24.0 on the same 4.14 kernel.

### 2.2 crDroid — no Android 16 for ginkgo/sm6125

- `crDroidAndroid/android_device_xiaomi_ginkgo` branches: `10.0, 11.0, 12.0, 12.1, 13.0, 14.0, 15.0-29.05.2025, 15.0` (repo updated 2026-11-17 — 15.0 still maintained, no `16.0`).
- `crDroidAndroid/android_kernel_xiaomi_sm6125` branches: `15.0` only (updated 2025-05-29). `crDroidAndroid/android_kernel_xiaomi_ginkgo` branches: `12.0 … 15.0` (description "4.14.y | EklerKernel", updated 2025-09-24).
- Consequence: crDroid 16 for juniper must be assembled from **LOS 23.x device trees (ginkgo + sm6125-common) + LOS 23.x kernel** with crDroid 16 framework/vendor patches on top; there is no ready crDroid-16 ginkgo device tree to copy.

### 2.3 Other 4.14 devices on Android 16 (GitHub branch checks)

| Repo | Top branch | Android |
|---|---|---|
| LineageOS/android_kernel_xiaomi_sdm660 | lineage-22.2 | 15 (stopped) |
| LineageOS/android_kernel_xiaomi_msm8998 | lineage-22.2 | 15 (stopped) |
| LineageOS/android_kernel_xiaomi_sdm845 | lineage-22.2 | 15 (stopped) |
| LineageOS/android_kernel_xiaomi_sm6125 | lineage-23.2 / lineage-24.0 | 16 / 17 |
| Qualcomm SM8150 4.14 (`sm8150/lineage-20` merged into sm6125 lineage-23.2) | runs LOS 23.2 unofficially | e.g. XDA Mi 9 (cepheus) LOS 23.2: "Kernel: 4.14.356-openela-rc1-perf"; LG G8 (alphaplus) "LineageOS 23.2 Kernel 4.14" |

→ Conclusion: **SM6125 + SM8150 are the only 4.14 platforms with a maintained Android 16 kernel**, and both are the same 4.14.35x-openela code base with the `lineage-20` backport pile. The ginkgo/sm6125 `lineage-23.2` tree is therefore the canonical source for every backport we need.

---

## 3. Mapping Android 16 requirements onto Linux 4.14.117 (ginkgo-q-oss) — exact deltas

Baseline checked: `agents_out/_r3_kconfig/ginkgo_tree_files.txt` (65 523 files of `ginkgo-q-oss@82e7d595`), sparse `linux-src/` Kconfig, and `agents_out/_r3_79/resolved.config` (our built config, sha256 `8c467c3b…`; identical key values to repo `kernel_juniper/arch/arm64/configs/juniper_defconfig` except `MODULE_SIG_FORCE=n` in R3-79 vs `=y` in repo).

### 3.1 Already in the ginkgo-q-oss 4.14.117 source tree (source present; `resolved.config` value)

- `kernel/sched/psi.c`, `include/linux/psi.h`, `init/Kconfig:487 config PSI` (+ `PSI_DEFAULT_DISABLED:506`); per-cgroup `io.pressure / memory.pressure / cpu.pressure` already in `kernel/cgroup/cgroup.c` (lines 4534/4542/4550, `psi_show` 3339-3405) → **`CONFIG_PSI` is the only thing missing (`# CONFIG_PSI is not set`)**. Yes — PSI source *is* in ginkgo-q-oss (confirms R3-19).
- `kernel/bpf/cgroup.c` + `BPF_SYSCALL=y`, `CGROUP_BPF=y`, `NET_CLS_BPF=y`, `BPF_EVENTS=y`, `HAVE_EBPF_JIT=y`; Kconfig `BPF_JIT_ALWAYS_ON` exists (`init/Kconfig:1486`); **`BPF_JIT` off → enable**.
- `kernel/cgroup/{cgroup.c,cgroup-v1.c,cpuset.c,pids.c,rdma.c,freezer.c,namespace.c}`, `kernel/sched/{core.c,fair.c (PELT),cpufreq_schedutil.c,core_ctl.c}`, `SCHED_WALT=y`, `SCHED_TUNE=y`, `DEFAULT_USE_ENERGY_AWARE=y`, `CPU_FREQ_GOV_SCHEDUTIL=y`.
- `drivers/android/binder.c` (no binderfs), `drivers/staging/android/{ashmem.c,ion/*}` (`ASHMEM=y, ION=y`), `drivers/dma-buf/dma-buf.c` (no heaps).
- `fs/overlayfs/*` (11 files), `fs/fuse/*` (no passthrough), `fs/crypto/*` v1 (`bio,crypto,fname,keyinfo,policy,hooks,fscrypt_ice`), `EXT4_FS_ICE_ENCRYPTION=y`, `SCSI_UFS_QCOM_ICE=y`, `MMC_SDHCI_MSM_ICE=y`, `F2FS_FS_ENCRYPTION=y`, `DM_DEFAULT_KEY=y`, `DM_VERITY=y(+FEC)`, `dm-verity-avb.c`, `dm-bow.c`.
- `fs/quota` (`QUOTA=y`, `QUOTA_NETLINK_INTERFACE=y`), `security/selinux` (51 files), `SECURITY_SELINUX=y`, `SECCOMP=y/SECCOMP_FILTER=y`, `USERFAULTFD` Kconfig exists (`# CONFIG_USERFAULTFD is not set`).
- `mm/shmem.c` implements `memfd_create` unconditionally (line 3726) — 4.14 has no `CONFIG_MEMFD_CREATE`.
- `kernel/power/process.c`, `kernel/freezer.c`, `lib/stackdepot.c`, `block/blk-integrity.c`.

### 3.2 Absent from ginkgo-q-oss 4.14.117 (need backport from LOS `lineage-23.2` / 4.14.357-openela or upstream)

| Feature | Upstream origin | LOS 23.2 state | Effort | Boot-blocker for A16? |
|---|---|---|---|---|
| cgroup v2 freezer (`cgroup.freeze`, `freezer.c` + `legacy_freezer.c`) | 5.2 | backported (`3a42bdce1db0`) | M (~1 file + cgroup.c hunk) | **yes in practice** (A16 `cgroups.json` requires v2 freezer; without it init/framework cgroup setup for freezer fails or falls back) |
| binderfs (`drivers/android/binderfs.c`) | 5.0 | `ANDROID_BINDERFS=y` | S–M | likely (new libbinder/init expect it; LOS enables it) |
| fs-verity (`fs/verity/*` 11 files + `FS_VERITY_BUILTIN_SIGNATURES`) | 5.4 (4.19 base) | `FS_VERITY=y`, signatures y | M | recommended (APK verification); AOSP names fsverity as required |
| incfs (`fs/incfs/*` 13 files) | 5.0 | `INCREMENTAL_FS=y` | M | no (only incremental installs) |
| EROFS (`fs/erofs/*` 21 files) | 4.19 | `EROFS_FS=y` (perf) | M–L | no unless images are erofs |
| blk-crypto + fscrypt v2 (`block/blk-crypto*.c`, `fs/crypto/{hkdf,inline_crypt,keyring,keysetup,keysetup_v1}.c`) | 5.1/5.4 | `BLK_INLINE_ENCRYPTION=y`, `FS_ENCRYPTION_INLINE_CRYPT=y` | **L** (rewrites `fs/crypto` policy/keyring; touches ext4/f2fs) | depends on whether A16 vold insists on v2 policy; v1 FBE still works with `fileencryption=…:v1` — decide explicitly |
| `BPF_JIT_ALWAYS_ON`, `IKHEADERS`, `USERFAULTFD=y`, `CRYPTO_LZ4=y`, `BPF_JIT=y` | mixed | y | XS (config only; `mm/userfaultfd.c`, `include/linux/userfaultfd_k.h` and `init/Kconfig:1522 config USERFAULTFD` are all present in ginkgo; `net/Kconfig:285 config BPF_JIT`) | recommended |
| KFENCE, SHADOW_CALL_STACK, LTO_CLANG, WIREGUARD, HIDRAW | 5.x | y in LOS 23.2 perf (only since 23.x) | L (toolchain clang-12) | no |
| SELinux backports (anonymous inode class, genfs/kernfs xattr order, runtime disable deprecation, …) | 5.x | ~10 commits in window | S–M | only if A16 sepolicy needs them |
| clone3 / pidfd / `copy_thread_tls` | 5.1–5.3 | backported (11+3+ commits) | M | only if newer bionic/ART requires them |
| FUSE passthrough (`fs/fuse/passthrough.c`) | 5.16/6.x | backported | M | no (perf) |
| cgroup.kill | 5.14 | not in cgroup.c (grep 0) | S | no (userspace falls back) |

Note: verified `mm/userfaultfd.c`, `include/linux/userfaultfd_k.h` present in `ginkgo_tree_files.txt`; `CONFIG_USERFAULTFD` at `init/Kconfig:1522`; `CONFIG_BPF_JIT` at `net/Kconfig:285`.

### 3.3 Config delta our `resolved.config` → LOS 23.2 `trinket-perf_defconfig` (Android-16 relevant only)

Enable: `PSI`, `BPF_JIT`, `BPF_JIT_ALWAYS_ON`, `USERFAULTFD`, `CRYPTO_LZ4` (already present in tree) — plus after backports: `ANDROID_BINDERFS`, `FS_VERITY`, `FS_VERITY_BUILTIN_SIGNATURES`, `INCREMENTAL_FS`, `BLK_INLINE_ENCRYPTION`, `BLK_INLINE_ENCRYPTION_FALLBACK`, `FS_ENCRYPTION_INLINE_CRYPT`, optionally `EROFS_FS`.
Keep as-is: everything in §1.3 marked OK. Keep `MODULE_SIG_FORCE=n`, `LOCALVERSION="-perf"`, `MODVERSIONS=y` (R3-61/R3-79 policy; stock vendor `.ko` must still load).
LOS 23.2 also keeps `ASHMEM=y`, `ION=y`, `SDCARD_FS=y` (still built, though deprecated), `PID_NS` off, no `USER_NS`, no `CGROUP_PIDS`, no `CGROUP_DEVICE`, no dma-buf heaps → these are **not** Android-16 requirements on 4.14.

---

## 4. Risks and prioritized recommendations

### 4.1 Priority list (juniper, ginkgo-q-oss 4.14.117 as base)

| Prio | Change | Type | Why / risk |
|---|---|---|---|
| **P0** | `CONFIG_PSI=y` | config only | Per-cgroup pressure files already in ginkgo source; lmkd/`*.pressure` triggers needed. Zero-risk compile. |
| **P0** | cgroup v2 freezer backport (`BACKPORT: cgroup: cgroup v2 freezer` + `rename freezer.c→legacy_freezer.c` + tracing points from LOS 23.2) | source (S–M) | A16 `cgroups.json` lists `freezer` under `Cgroups2` (required); framework freezing via `cgroup.freeze`. Without it init logs controller-mount failures and app freezing breaks. |
| **P0** | binderfs backport (`drivers/android/binderfs.c` + Kconfig/Makefile + `ANDROID_BINDERFS=y`) | source (S–M) | LOS 23.2 enables it; newer libbinder/init paths use `/dev/binderfs`. Low risk (additive). |
| **P0** | Decide FBE story: (a) backport fscrypt v2 + blk-crypto (`fs/crypto/{hkdf,inline_crypt,keyring,keysetup,keysetup_v1}.c`, `block/blk-crypto*.c`, `FS_ENCRYPTION_INLINE_CRYPT`, `BLK_INLINE_ENCRYPTION(+FALLBACK)`), or (b) stay fscrypt v1 + Qualcomm ICE (`EXT4_FS_ICE_ENCRYPTION=y` already) and make sure the A16 fstab/vold uses v1 (`fileencryption=aes-256-xts:aes-256-cts:v1` / `…:v1` ICE flags) | source L (a) / config+userspace (b) | (a) is the biggest single backport (touches fs/crypto policy + ext4/f2fs); (b) works on stock Android 10 layout but is a gamble against Android 16 vold/FsCrypt defaults — test with `FsCrypt.cpp`/`libfscrypt` from A16 (`web/a16_FsCrypt.cpp`, `web/a16_libfscrypt.cpp`). |
| **P1** | `CONFIG_BPF_JIT=y`, `CONFIG_BPF_JIT_ALWAYS_ON=y`, `CONFIG_USERFAULTFD=y` (`mm/userfaultfd.c` present), `CONFIG_CRYPTO_LZ4=y` | config only | BPF JIT for eBPF programs (AOSP bcc doc); userfaultfd + lz4 used by LOS 23.2 defconfig. |
| **P1** | fs-verity backport (`fs/verity/*`, `FS_VERITY=y`, `FS_VERITY_BUILTIN_SIGNATURES=y`) | source M | AOSP file-system-support page names fsverity as mandatory for production FS; APK/fs verification. |
| **P1** | incfs backport (`fs/incfs/*`, `INCREMENTAL_FS=y`) | source M | incremental installs (`adb install --incremental`, Play streaming). Can be `=m` to shrink risk. |
| **P2** | EROFS backport (`fs/erofs/*`, `EROFS_FS=y`) | source M–L | only needed if system/vendor/product are built as erofs; LOS perf enables it. |
| **P2** | SELinux backports from LOS 23.2 window (anonymous inode class, genfs/kernfs xattr ordering, runtime-disable) | source S–M each | only if A16 sepolicy fails to load / denials. |
| **P2** | clone3/pidfd/`copy_thread_tls` backports | source M | only if newer bionic/ART needs them; LOS has them. |
| **P3** | KFENCE, SHADOW_CALL_STACK, LTO_CLANG, WIREGUARD, FUSE passthrough, `OVERLAY_FS_REDIRECT_DIR/INDEX` | source/config | debug/perf only; not boot blockers; LTO/SCS need clang-12 toolchain (we build with clang-r416183b = clang 12.0.5, so possible but not needed). |

### 4.2 Strategy risks

1. **Track A (ginkgo-q-oss 4.14.117 + cherry-picked backports) vs Track B (LOS `lineage-23.2` 4.14.357-openela as base + juniper drivers)**. Track B is the only *proven* Android-16-on-4.14 base (official ginkgo LOS 23.x builds) and already contains every backport above plus 8 000+ upstream/backport commits; its `trinket-perf_defconfig` is the tested config. Track A keeps Xiaomi's vendor code (touch/NFC/fingerprint/UFS ICE/WALT) untouched and module ABI closer to stock, but then we own ~10 subsystem backports (cgroup v2 freezer, binderfs, fs-verity, incfs, erofs, fscrypt v2/blk-crypto, selinux, clone3…) from a 4.14.357 tree onto 4.14.117 — conflicts and untested interactions are likely. **Recommendation: at minimum mirror LOS 23.2's config and backport list; strongly consider Track B** (or a hybrid: LOS tree + ginkgo-q-oss juniper driver patches from R3-53/R3-71).
2. **Module signing / vermagic**: keep `MODULE_SIG_FORCE=n`, `LOCALVERSION="-perf"` + auto `+`, `MODVERSIONS=y` (R3-61/R3-79) so stock vendor `.ko` still load (tainted `'E'`); any backport touching exported symbols changes CRCs (R3-79 already tracks 33 known mismatches).
3. **cgroup v2 vs v1 mix**: A16's `cgroups.json` mounts v1 blkio/cpu/cpuset and v2 freezer(/memory). Our 4.14.117 has cgroup v1 controllers; enabling cgroup v2 freezer backport must not break v1 memcg/cpuset (LOS did both: `freezer.c` v2 + `legacy_freezer.c` v1). `CONFIG_CGROUP_FREEZER` stays for v1.
4. **fscrypt v2**: A16 `FsCrypt.cpp`/`libfscrypt` handle v1 and v2 policies; v2 (`fscrypt_policy_v2`, HKDF, blk-crypto) is what LOS backported. If staying v1, verify vold sets v1 policy on userdata (fstab `fileencryption=…:v1`) and metadata encryption via `dm-default-key` (already y in both).
5. **Performance/hardening gaps are not blockers**: uclamp (`cpu.uclamp.*` in A16 task_profiles) is off in LOS 23.2 too (perf profiles just fail/no-op); KFENCE/SCS/LTO absent on our side is fine.
6. **crDroid 16**: no crDroid-16 ginkgo tree exists → build from LOS 23.x trees (device_xiaomi_ginkgo + device_xiaomi_sm6125-common + kernel_xiaomi_sm6125 lineage-23.2) + crDroid 16 patches; expect crDroid-specific sepolicy/vendor diffs to be the next friction (out of scope here; R3-25/R3-26 cover Android16-on-vendor and build system).

---

## Sources (fetched 2026-12-21)

- AOSP cgroup abstraction layer: https://source.android.com/docs/core/perf/cgroups
- AOSP file system support: https://source.android.com/docs/core/architecture/android-kernel-file-system-support
- AOSP EROFS: https://source.android.com/docs/core/architecture/kernel/erofs
- AOSP eBPF: https://source.android.com/docs/core/architecture/kernel/bpf
- BPF kernel config doc: https://android.googlesource.com/platform/external/bcc/+/HEAD/docs/kernel_config.md
- AOSP Android common kernels: https://source.android.com/docs/core/architecture/kernel/android-common
- AOSP loadable kernel modules: https://source.android.com/docs/core/architecture/kernel/loadable-kernel-modules
- Android 16 CDD: https://source.android.com/docs/compatibility/16/android-16-cdd (local copy `_r3_a16kern/r3_94/cdd16.html`; no kernel-version requirement found)
- 16 KB page size: https://developer.android.com/guide/practices/page-sizes ; https://source.android.com/docs/core/architecture/16kb-page-size/16kb
- LineageOS kernel sm6125 branches + Makefile (4.14.357-openela): gh api `repos/LineageOS/android_kernel_xiaomi_sm6125` (`lineage-23.2`, `lineage-22.2`), tree `77d2912bc00e…`
- LineageOS device trees ginkgo / sm6125-common branches: gh api
- LineageOS ginkgo download API: https://download.lineageos.org/api/v2/devices/ginkgo
- LineageOS wiki ginkgo: https://wiki.lineageos.org/devices/ginkgo/
- XDA official LOS 23.2 ginkgo thread: https://xdaforums.com/tags/ginkgo/ (search result "[GENERAL] [SHARED] [ROM] [16] [OFFICIAL] LineageOS 23.2 for Xiaomi Redmi Note 8/8T [ginkgo/willow]")
- crDroid repos: gh api `repos/crDroidAndroid/android_device_xiaomi_ginkgo/branches`, `repos/crDroidAndroid/android_kernel_xiaomi_sm6125/branches`, `repos/crDroidAndroid/android_kernel_xiaomi_ginkgo/branches`
- Other 4.14 LOS kernels: gh api `LineageOS/android_kernel_xiaomi_{sdm660,msm8998,sdm845}/branches` (top = lineage-22.2)
- XDA Mi 9 cepheus LOS 23.2 (4.14.356-openela-rc1-perf): https://xdaforums.com/t/share-lineageos-23-2-qpr2-unofficial-for-xiaomi-mi-9-cepheus.4778182/
- XDA LG G8 alphaplus LOS 23.2 kernel 4.14: https://xdaforums.com/t/kernel-4-14-ksu-susfs-lineageos-23-2-kernel-for-lg-g8-alphaplus.4798755/
- Local: `agents_out/_r3_79/resolved.config`, `agents_out/_r3_79/juniper_defconfig`, `kernel_juniper/arch/arm64/configs/juniper_defconfig`, `agents_out/_r3_kconfig/{ginkgo_tree_files.txt,linux-src/}`, `agents_out/_r3_a16kern/{lineage-23.2__trinket-perf_defconfig,lineage-22.2__trinket-perf_defconfig,commits_23.2.txt}`, `agents_out/_r3_a16kern/web/{los232_tree.json,los232_cgroup.c,cgroups_a16.json,task_profiles_a16.json,a16_processgroup.cpp}`, raw `ginkgo-q-oss` `kernel/cgroup/cgroup.c`, `mm/shmem.c`, `security/selinux/ss/{services,policydb}.c`; raw LOS 23.2 `security/selinux/ss/{services,policydb}.c`.

Report by R3-94 (replacement for R3-24). Host-only, no phone, no commit/push.
