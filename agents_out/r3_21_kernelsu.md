# R3-21 — KernelSU on Linux 4.14.117 (juniper / SM6125 trinket) — deep dive

Date: 2026-12-21. Host-only research; no phone access. Scope: KernelSU flavors for non-GKI 4.14, exact manual-hook sites,
manager pairing + prebuilt libs, module mount approach, integration plan for the juniper 4.14.117 kernel.

All evidence is in local scratch under `C:\Users\Ignat\Downloads\Experiment\vsmart\agents_out\_r3_ksu\`:
`ginkgo_414\` (4.14.117 source subset, Xiaomi `ginkgo-q-oss` @ `82e7d59525bd170160d671ea76c5f8721208d857`, the base chosen in `r3_02_sm6125_kernel.md`),
`ksu-tiann\`, `ksu-rsuntk\`, `ksu-next-legacy\`, `ksu-bakasu\`, `ksu-hyperramzey-susfs44\`, `eureka_head\` + `..\_r3_a30s\Eureka-Kernel-R24U` (Eureka 4.4.302 git store),
`_bakasu_manual.txt` (https://bakasu.org/guide/manual-integrate.html), `_ksunext_nongki.md` (KernelSU-Next webpage guide),
`..\_r3_phone\juniper_config.txt` (stock juniper config).
Line numbers in `ginkgo_414` are for the ginkgo-q-oss tree at that commit; the juniper tree itself was not available in this run, so
re-check with grep before applying (numbers should be within a few lines; the function names are authoritative).

## TL;DR — recommendation

1. **Use BakaSU (Baka-SU/BakaSU, formerly ReSukiSU) main, manual-hook mode**, as the kernel-side KernelSU for juniper's 4.14.117.
   It is the actively released non-GKI flavor in 2026 (`v1.0.0` 2026-12-19, `KSU_VERSION` 35341; main `fa2d5e6` → 35348), it supports
   kernels 3.4+ with an explicit manual-hook `choice` (`CONFIG_KSU_MANUAL_HOOK=y`), it **verifies at build time** that every required
   hook symbol exists (`kernel/tools/manual_hook_check.mk`), its LSM auto-hooks (setuid / init.rc / input) work on 4.14, and its
   manager is the released `BakaSU_v1.0.0_35341-arm64-v8a-release.apk` (package `com.resukisu.resukisu`, UAPI 7).
2. Alternative: **KernelSU-Next `legacy` branch** (`CONFIG_KSU_MANUAL_HOOK=y` is the default when `KPROBES=n`; tag `v3.4.0-legacy`
   → KSU_VERSION 33294) with the KernelSU-Next manager APK (`com.rifsxd.ksunext`, v3.4.2_33355). Its Kbuild also auto-adds the
   `path_umount` backport by sed. Slightly less build-time checking; its own docs list the same hook sites.
3. Do **not** use tiann/KernelSU (GKI-only since v1.0, `Kconfig` requires `KPROBES && EXT4_FS`, no manual hook; juniper stock has
   `CONFIG_KPROBES` unset). Use rsuntk/KernelSU (runtime callsite/syscall-table/LSM-slot hooking, no kernel source edits, no released
   manager APK) only as an experiment: it is a 2026-11 one-man snapshot, and jupiter's `STRICT_KERNEL_RWX=y` + unknown Vsmart
   toolchain make text patching and kallsyms-based LSM-slot hijacking a gamble. HyperRamzey's fork (used by Eureka A30s) is the
   older ReSukiSU-generation code (UAPI 4, KSU_VERSION 35171–35173); take its two local patches (system-app manager discovery,
   `KSUD_PATH /system/bin/ksud`) if you preinstall the manager into the ROM, but base the kernel on BakaSU main.
4. Juniper stock config already satisfies the hard prerequisites: `KALLSYMS_ALL=y`, `SECURITY_SELINUX=y`, `SECCOMP=y`, `COMPAT=y`,
   `THREAD_INFO_IN_TASK=y`, `OVERLAY_FS=y`, `TMPFS_XATTR=y`, `TMPFS_POSIX_ACL=y`, `NAMESPACES=y`, `MODULES=y` (see §2.1). No
   SELinux source edits are needed because `KALLSYMS_ALL=y` (the 11 "static symbol export" edits are only for `KALLSYMS_ALL=n`).

---

## 1. KernelSU flavors supporting 4.14 / non-GKI (state 2026-12-21)

### 1.1 Lineage (avoid the name traps)

```
tiann/KernelSU (official; GKI only since v1.0; last non-GKI v0.9.5)
└─ rsuntk/KernelSU        2026-11 snapshot of Backslashxx's KernelSU v3.3.1+; runtime hooking only (no source hooks);
                          repo has `manager/` source but NO releases/tags. Package me.weishu.kernelsu.
backslashxx/KernelSU  ──►  rksuorg/KernelSU (ReSukiSU)  ──►  Baka-SU/BakaSU (renamed; fork repo created 2025-12-19)
                          └─ HyperRamzey/KernelSU, branch derp/susfs-4.4 (Eureka A30s fork of rksuorg; REPO_NAME ReSukiSU; UAPI 4)
KernelSU-Next/KernelSU-Next: branch `legacy` (manual hooks for non-GKI, back to 4.14), main work on `next`/`dev`.
```
"RKSU" in the brief = ReSukiSU (`com.resukisu.resukisu`), the manager generation that shares package name with BakaSU.

### 1.2 Comparison table

| Flavor | Repo / branch as verified | Current version evidence | 4.14 hooking path | Kernel source edits for 4.14 | Manager APK pairing | Verdict for juniper 4.14.117 |
|---|---|---|---|---|---|---|
| **tiann/KernelSU** (official) | main `aa2bf79` 2026-12-19; tag v3.3.2 2026-12-12 | `KernelSU_v3.3.2_32767-release.apk`; UAPI 7 (`uapi/supercall.h:16`); KSU_VERSION = 30000+count | none: `kernel/Kconfig` `depends on KPROBES && EXT4_FS`, kprobes/tracepoint manager, **no manual hook option**; non-GKI dropped at v1.0 (last v0.9.5; archived guide `ksu-rsuntk/website/docs/guide/how-to-integrate-for-non-gki.md:9,34`, tiann issue #1705) | n/a | official `me.weishu.kernelsu` | **No** — needs KPROBES (juniper: `# CONFIG_KPROBES is not set`, config line 246) and GKI assumptions |
| **rsuntk/KernelSU** | master `078583b` 2026-11-24 (unshallowed count 2829); repo created 2026-11-23/24; **no tags, no releases** | `kernel/Makefile:16` `-DKSU_VERSION=32733` (pinned); `:18` `KSU_PACKAGE_NAME := me.weishu.kernelsu`; `:19-20` expected size `0x033b`, hash `c371061b…`; UAPI 6 (`uapi/supercall.h:14`); unity build `kernelsu-y := ksu.o` | **Runtime only, zero source hooks**: `KSU_HACK_ARM64_BRANCH_LINK` (Kconfig default n for built-in; `depends on ARM64 && KALLSYMS`, help "tested 3.10 ~ 4.14 (partially, no do_faccessat)", changelog 261117/261119 wires 4.14 faccessat branches) and/or `KSU_TAMPER_SYSCALL_TABLE` (default n, "verified 3.0 ~ 7.1"); LSM via `security_hook_heads` slot hijack (`KSU_LSM_SECURITY_HOOKS` default y, `kernel/hook/lsm_hooks_list.c`) | none (but enable one of the two hook options) | manager source in repo (`manager/build.gradle.kts` versionCode = 30000+count−92 → **32737** at HEAD; UAPI 6; app id `me.weishu.kernelsu`); no prebuilt APK | **Experiment only** — no released manager; branch-link scanning and RO-text/LSM-slot patching depend on the exact Vsmart compiler output; unproven on this toolchain |
| **KernelSU-Next `legacy`** | `legacy` HEAD `e5f5ec9` 2026-11-09; unshallowed count 3038 → **KSU_VERSION 33327**; tag `v3.4.0-legacy` `8af3d4f` 2026-09-26, count 3005 → **33294** (equals main release v3.4.0_33294) | releases (main): `v3.4.2_33355` 2026-10-13, `v3.4.1_33333`, `v3.4.0_33294`; legacy tags exist (v3.4.0-legacy, v3.2.0-legacy, v3.1.0-legacy, v3.0.1-legacy) but no legacy-tagged APK — one manager serves both | `kernel/Kconfig:44-50` `KSU_MANUAL_HOOK` default y if `!KPROBES`; `:52-73` choice only when `!KSU_MANUAL_HOOK`: `KSU_KPROBES_HOOK` (KRETPROBES && KPROBES && HAVE_SYSCALL_TRACEPOINTS) or `KSU_SYSCALL_TABLE_HOOK` (ARM64/X86_64, "Requires kernel >= 4.17") → on 4.14 only manual | yes: exec.c, open.c, stat.c, read_write.c, reboot.c (+ init.rc hooks vfs_read/newfstat_ret/fstat64_ret/input) — see §2.2; Kbuild also seds `can_umount`/`path_umount` into fs/namespace.c and SELinux `selinux_cred`/`selinux_inode` helpers into `security/selinux/include/objsec.h` | `com.rifsxd.ksunext`, `KernelSU_Next_v3.4.2_33355-release.apk` (manager UAPI 6 == kernel UAPI 6); `KSU_NEXT_MANAGER_SIZE 0x3e6`, hash `79e59011…` (Kbuild:171-178) | **Strong alternative** — mature manual hook, official docs patch (4.14-era), auto `path_umount` backport. Fewer build-time hook checks than BakaSU (only greps `ksu_handle_sys_reboot`, Kbuild:214) |
| **BakaSU** (Baka-SU/BakaSU, formerly ReSukiSU) | main `fa2d5e6` 2026-12-20, count 4648 → **35348**; tag **v1.0.0** `5a0e8dd` 2026-12-19, count 4641 → **35341** | release `BakaSU_v1.0.0_35341-arm64-v8a-release.apk` (11,162,056 B); `kernel/Kbuild:81` KSU_VERSION = 30000+count+700; UAPI 7 (`uapi/supercall.h:24`); manager package `com.resukisu.resukisu` (`manager/build.gradle.kts:54`), manager versionCode 30000+count+700 (`:51`) | `kernel/Kconfig:64-97` choice: `KSU_TRACEPOINT_HOOK` (GKI2 5.10+, default) / **`KSU_MANUAL_HOOK`** (`depends on KSU != m`, "Support for kernel 3.4+") / `KSU_SUSFS` (`depends on THREAD_INFO_IN_TASK && 64BIT`; "SuSFS officially support 5.10+; this KSU driver support 4.3+ on KSU side, kernel side must be done by yourself") | yes: the manual hook set (same sites as KernelSU-Next, verified by `tools/manual_hook_check.mk`); `path_umount` optional (weak `compat/kernel_compat.c:225` fallback) | **BakaSU v1.0.0 APK** (UAPI 7 == kernel 7, `isFullFeatured` true); kernel `kernel/manager/manager_sign.h:8-9` EXPECTED_SIZE_BAKASU `0x377`, hash `d3469712…`; `KSU_MULTI_MANAGER_SUPPORT=y` default (also accepts official `0x33b/c371061b…` and KOWX712 `0x375`) | **Recommended** — most active + newest release + build-time hook verification + auto LSM hooks + docs |
| **HyperRamzey/KernelSU** (Eureka A30s fork, rksuorg base) | branch `derp/susfs-4.4` HEAD `8bd432c` 2026-11-30 count 4473 → **35173**; `f68ffa9` 2026-11-13 → 35172; base `239e1e8` 2026-09-23 → **35171** (Eureka device.mk comment) | `REPO_NAME := ReSukiSU`; UAPI **4**; KSUD_PATH `/system/bin/ksud`; Kconfig adds SUSFS placeholders; HEAD adds NULL check + gnu89 fix | manual hook + SUSFS inline hooks (Eureka 4.4 uses `CONFIG_KSU_SUSFS=y`, defconfig 4616) | same hook sites as Eureka table §2.6 | ReSukiSU/BakaSU `4.2.0-rc3` (35171) `com.resukisu.resukisu` — UAPI 4 manager; BakaSU v1.0.0 (UAPI 7) is **not** full-featured with it | **Reference only** — proves the 4.4/HyperRamzey port works and carries the preinstalled-manager patches; for 4.14 use BakaSU main |

### 1.3 Notes that matter

* **Version-code math differs per flavor**, which is why manager and kernel numbers are not comparable across flavors:
  tiann `30000+count`; rsuntk pinned `32733`; KernelSU-Next legacy `30000+count+289`; BakaSU / ReSukiSU `30000+count+700`.
* **BakaSU is a fork, not merely a manager**: it is the kernel-side KernelSU project (Baka-SU/BakaSU) that also builds its own manager
  (package `com.resukisu.resukisu`) and userspace (`userspace/ksud`, Rust). The manager is the UI + `libksud.so`; the kernel is the
  `drivers/kernelsu` tree. Docs: `docs/README.md:19` ("Module system based on metamodules").
* **Eureka's README is stale**: the brief cites "rsuntk legacy v3.2.2-10-legacy (KSU 32473)", but the actual Eureka tree contains
  the HyperRamzey fork at UAPI 4 / version 35171 and the device tree comment says `ReSukiSU_v4.2.0-rc3_35171` (see `r3_01_a30s_stack.md:387`).
* tiann archive guide (`ksu-rsuntk/website/docs/guide/how-to-integrate-for-non-gki.md`) still documents the old v0.9.5 manual hooks
  (`vfs_read`/`vfs_statx`/`do_faccessat`); those names are **not** what the 2026 flavors call — see §2.
---

## 2. Exact manual-hook integration for 4.14.117

Two code bases define the 4.14 manual-hook contract:
* **BakaSU main**: `kernel/feature/sucompat.h:18-23`, `kernel/runtime/ksud_integration.c`, `kernel/supercall/supercall.c:123`,
  `kernel/hook/setuid_hook.c:29`, and the build-time gate `kernel/tools/manual_hook_check.mk`.
* **KernelSU-Next legacy**: `kernel/feature/sucompat.h:11-15`, `kernel/core/init.c:29-47`, `kernel/runtime/ksud_integration.c:940`,
  `kernel/supercall/supercall.c:123`, and the webpage guide `_ksunext_nongki.md` (exec.c/open.c/read_write.c/stat.c/reboot.c patches).

Both expect **function calls placed in kernel source by the integrator**; BakaSU additionally supports LSM auto-hooks
(`CONFIG_KSU_MANUAL_HOOK_AUTO_*`, default y) for setuid, init.rc and input, so on 4.14 only 5 files strictly need edits.

### 2.1 Stock juniper config vs prerequisites (evidence: `_r3_phone/juniper_config.txt`)

| Requirement | Stock juniper | Line | Comment |
|---|---|---|---|
| `CONFIG_KALLSYMS=y` + `CONFIG_KALLSYMS_ALL=y` | yes / yes | 201–202 | `KALLSYMS` is `select`ed by BakaSU `Kconfig:3`; `KALLSYMS_ALL=y` means **no** SELinux static-symbol un-static edits (BakaSU `Kbuild:148-149` skips `tools/static_export_check.mk`) and kallsyms sees all symbols (`ginkgo_414/kernel/kallsyms.c:196,210` `kallsyms_lookup_name`, exported GPL). |
| `CONFIG_KPROBES` | **not set** | 246 | Forces the manual-hook path for BakaSU/KernelSU-Next (`default y if !KPROBES`), and rules out tiann official. |
| `CONFIG_SECURITY=y`, `CONFIG_SECURITY_SELINUX=y`, `DEFAULT_SECURITY_SELINUX=y` | yes | 5580, 5592, 5611, 5614 | Needed for LSM auto-hooks and SELinux. `SECURITYFS` is **not set** (line 5582) — irrelevant (selinuxfs is separate). |
| `CONFIG_SECCOMP=y`, `SECCOMP_FILTER=y` | yes | 604, 272 | KSU selects SECCOMP in rsuntk; BakaSU/KSU-Next use `struct seccomp`/`put_seccomp_filter` (4.14 has `put_seccomp_filter`; BakaSU clears TIF_SECCOMP and calls it under siglock in `policy/app_profile.c:99-140`). No seccomp source edit needed. `infra/seccomp_cache.c` is `#if >= 5.10` only. |
| `CONFIG_COMPAT=y` | yes | 665 | Arm32 su / ksud support; hook `fstatat64`/`fstat64` sites. |
| `CONFIG_THREAD_INFO_IN_TASK=y` | yes | 43 | Required only by `KSU_SUSFS` choice; harmless otherwise. |
| `CONFIG_MODULES=y`, `MODVERSIONS=y`, `MODULE_SIG_FORCE=y` | yes | 322, 326, 329 | KSU is built-in; LKM mode only if you sign modules (not needed). |
| `CONFIG_IKCONFIG=y` | yes | 129 | Useful for verifying the built config. |
| `CONFIG_OVERLAY_FS=y`, `TMPFS_XATTR=y`, `TMPFS_POSIX_ACL=y`, `FS_POSIX_ACL=y`, `EXT4_FS=y`, `F2FS_FS=y`, `F2FS_FS_XATTR=y`, `F2FS_FS_SECURITY=y`, `EXT4_FS_SECURITY=y` | yes | 5194, 5233, 5232, 5173, 5146, 5164, 5166, 5168, 5149 | Module mounting via overlayfs metamodule (§4). `OVERLAY_FS_REDIRECT_DIR` (5195) and `OVERLAY_FS_INDEX` (5196) are not set — fine for plain lowerdir/upperdir overlays. |
| `CONFIG_NAMESPACES=y` | yes (NET_NS=y; USER/PID/UTS_NS unset) | 169–173 | Mount namespace (`unshare(CLONE_NEWNS)`) does not need USER_NS. |
| `LOCALVERSION="-perf"`, `DEBUG_INFO=y` | yes | — | Keep for stock vermagic `-perf+` compatibility if loading vendor modules (see R3-02). |

Config lines to add for BakaSU manual hook (juniper defconfig):
```
CONFIG_KSU=y
CONFIG_KSU_MANUAL_HOOK=y
# CONFIG_KSU_TRACEPOINT_HOOK is not set
# auto hooks stay default y: KSU_MANUAL_HOOK_AUTO_SETUID_HOOK / AUTO_INITRC_HOOK / AUTO_INPUT_HOOK
CONFIG_KSU_MULTI_MANAGER_SUPPORT=y
```
(`KSU_MANUAL_HOOK` is a choice member, so the `is not set` line for the tracepoint choice is optional but explicit.)

### 2.2 Hook table for 4.14.117 (`ginkgo_414/`, 4.14.117)

Insertion points verified in the downloaded 4.14.117 files. "BakaSU check" = the symbol must literally appear in that file or
`manual_hook_check.mk` errors.

| # | Hook symbol (signature) | File:line (4.14.117) | Where exactly | Required by BakaSU | Required by KSU-Next legacy |
|---|---|---|---|---|---|
| 1 | `int ksu_handle_execveat(int *fd, struct filename **filename_ptr, void *argv, void *envp, int *flags)` | `fs/exec.c:1694` `do_execveat_common()`, locals end `int retval;` at 1703, `if (IS_ERR(filename))` at 1705 | call `ksu_handle_execveat(&fd, &filename, &argv, &envp, &flags);` right after `int retval;` (before the `IS_ERR` check) | **yes** (`exec.c`) | **yes** (guide puts it in `do_execve` + `compat_do_execve`; `core/init.c:39` defines it, takes `void *argv/envp`) |
| 2 | `int ksu_handle_post_execveat(int *fd, struct filename **filename_ptr, void *argv, void *envp, int *flags, int *retval)` | `fs/exec.c:1836` `out_ret:`; `putname(filename);` 1837; `return retval;` 1838 | call `ksu_handle_post_execveat(&fd, &filename, &argv, &envp, &flags, &retval);` at `out_ret:` before `putname` | recommended by BakaSU doc (3.14+ pattern); not grepped. If absent, BakaSU sets `KSU_COMPAT_NO_POST_EXECVE_HOOK` (`tools/kernel_compat.mk:306-308`) and uses LSM `bprm_committed_creds` instead (less info, `feature/sucompat.c:372`) | guide does not list it (legacy has no post hook in its 4.14 guide) |
| 3 | `int ksu_handle_faccessat(int *dfd, const char __user **filename_user, int *mode, int *__unused_flags)` | `fs/open.c:362` `SYSCALL_DEFINE3(faccessat, …)`; `unsigned int lookup_flags = LOOKUP_FOLLOW;` at 370; `if (mode & ~S_IRWXO)` at 372 | call `ksu_handle_faccessat(&dfd, &filename, &mode, NULL);` after line 370 | **yes** (`open.c`) | **yes** (guide `open.c` patch) |
| 4 | `int ksu_handle_stat(int *dfd, const char __user **filename_user, int *flags)` | `fs/stat.c:358` `SYSCALL_DEFINE4(newfstatat,…)` (`int error;` 362, `vfs_fstatat` 364) and `fs/stat.c:502` `SYSCALL_DEFINE4(fstatat64,…)` (`int error;` 506, `vfs_fstatat` 508) | call `ksu_handle_stat(&dfd, &filename, &flag);` after `int error;` in **both** | **yes** (grep `stat.c`; doc requires both newfstatat and fstatat64 for 32-bit su) | **yes** (guide hooks `newfstatat` only; add `fstatat64` for arm32) |
| 5 | `void ksu_handle_newfstat_ret(unsigned int *fd, struct stat __user **statbuf_ptr)` | `fs/stat.c:371` `SYSCALL_DEFINE2(newfstat,…)`; `error = cp_new_stat(&stat, statbuf);` 377; `return error;` 379 | call after 377, before `return error;` | **yes** (grep `stat.c`) | yes in code (`runtime/ksud_integration.c:1016`, returns `void`); guide doesn't list it but the init.rc size patch needs it |
| 6 | `void ksu_handle_fstat64_ret(unsigned long *fd, struct stat64 __user **statbuf_ptr)` | `fs/stat.c:491` `SYSCALL_DEFINE2(fstat64,…)`; `error = cp_new_stat64(&stat, statbuf);` 497; `return error;` 499 | call after 497, before `return error;` | **yes** (grep `stat.c`; 32-bit) | yes in code (`ksud_integration.c:1025`); needed for arm32 init.rc |
| 7 | `int ksu_handle_sys_reboot(int magic1, int magic2, unsigned int cmd, void __user **arg)` | `kernel/reboot.c:280` `SYSCALL_DEFINE4(reboot,…)`; `int ret = 0;` 285; `if (!ns_capable(…)` 288 | call `ksu_handle_sys_reboot(magic1, magic2, cmd, &arg);` after 285 | **yes** (grep `kernel/reboot.c`) | **yes** (guide; Kbuild:214 even greps it) |
| 8 | `int ksu_handle_setresuid(uid_t ruid, uid_t euid, uid_t suid)` | `kernel/sys.c:592` `SYSCALL_DEFINE3(setresuid,…)`; `kuid_t kruid, keuid, ksuid;` 598; `make_kuid` 600 | call `(void)ksu_handle_setresuid(ruid, euid, suid);` after 598 | only if `CONFIG_KSU_MANUAL_HOOK_AUTO_SETUID_HOOK=n` (default y → LSM `task_fix_setuid` at `hook/lsm_hooks.c:19-29` calls `ksu_handle_setuid(new_uid, old_uid)`) | not required: legacy uses LSM `task_fix_setuid` (`hook/lsm_hooks.c:112`) |
| 9 | `int ksu_handle_sys_read(unsigned int fd, char __user **buf_ptr, size_t *count_ptr)` | `fs/read_write.c:570` `SYSCALL_DEFINE3(read,…)`; `ssize_t ret = -EBADF;` 573 | call guarded by `if (unlikely(ksu_init_rc_hook)) ksu_handle_sys_read(fd, &buf, &count);` after 573 | only if `AUTO_INITRC_HOOK=n` (default y → LSM `file_permission` at `hook/lsm_hooks.c:37-60` calls `ksu_handle_initrc(file)`) | yes in code (`ksud_integration.c:620`; newer legacy also has `ksu_handle_vfs_read(struct file**, char __user**, size_t*, loff_t**)` at `:940` for manual vfs_read hook — "working dummies for manual hooks") |
| 10 | `int ksu_handle_input_handle_event(unsigned int *type, unsigned int *code, int *value)` | `drivers/input/input.c:429` `input_event()`; `unsigned long flags;` 432; `if (is_event_supported(...))` 434 | call `if (unlikely(ksu_input_hook)) ksu_handle_input_handle_event(&type, &code, &value);` after 432 | only if `AUTO_INPUT_HOOK=n` (default y → `vol_detector_init()` registers an input_handler in `ksud_integration.c:830-925`, called from `ksu_ksud_init`) | yes in code (`ksud_integration.c:651`); guide doesn't mention it |
| 11 | `path_umount` backport | `fs/namespace.c`: insert before `static bool is_mnt_ns_file` at **1818** (`do_umount` 1579; `SYSCALL_DEFINE2(umount)` 1741) | add `can_umount()` + `path_umount()` (below) | **optional**: BakaSU ships weak fallback `__weak int path_umount()` at `compat/kernel_compat.c:225-242` (d_path + `ksu_sys_umount` via `set_fs(KERNEL_DS)`; macro `compat/kernel_compat.h:146`), strong symbol wins if present | **automatic**: Kbuild seds `can_umount` and `path_umount` into `fs/namespace.c` before `/^static bool is_mnt_ns_file/` (`kernel/Kbuild` ~216-260) |

Hook details:
* `ksu_handle_stat` / `ksu_handle_faccessat` prototype **depends on `CONFIG_KSU_SUSFS`**: with SUSFS they take `struct filename **`;
  without SUSFS (our manual-hook build) they take `const char __user **` (`ksu-bakasu/kernel/feature/sucompat.h:18-23`). Eureka's
  SUSFS build uses the `struct filename **` variant (`eureka_head/fs/stat.c:195,252`, `fs/open.c:347,443`).
* `ksu_handle_sys_read` BakaSU signature at `kernel/runtime/ksud_integration.c` (grep): 4.14 uses the 4.19- doc form
  `ksu_handle_sys_read(fd, &buf, &count)`; kernel main has `ksu_handle_sys_read_fd(fd)` only in no-AUTO path.
* `ksu_handle_execveat` for KernelSU-Next legacy: it takes `void *argv, void *envp` (casts to `struct user_arg_ptr *` internally,
  `core/init.c:29-47`); call from `do_execve()` and `compat_do_execve()` as in `_ksunext_nongki.md` or from `do_execveat_common`
  (4.14's `do_execveat_common` has `struct user_arg_ptr argv/envp` params, same shape). Legacy also wants `ksu_handle_vfs_read` in
  `vfs_read` if you want init.rc proxy without kprobes.
* `ksu_handle_sys_read` in BakaSU's `manual_hook_check.mk` expects the string in **`fs/read_write.c`** — if you hook `vfs_read`
  instead, the check still looks in read_write.c (it would fail); either keep the syscall-level hook (doc form, 4.19-) or put the
  string in a comment/call in that file.

### 2.3 Automatic LSM hooks on 4.14 (no kernel source edits)

BakaSU built-in path (`LINUX_VERSION_CODE >= 4.2`, `hook/lsm_hooks.c:110-140`): `struct security_hook_list ksu_hooks[]` with
`LSM_HOOK_INIT` entries; registration via `security_add_hooks(ksu_hooks, ARRAY_SIZE(ksu_hooks), "ksu")` for >= 4.11 (4.14 has this
3-arg form). `kernelsu_init()` is a `device_initcall`, which runs before `.data..ro_after_init` is made read-only, so appending to
the LSM hook list works on 4.14. Entries:
* `inode_rename` → `ksu_handle_rename(old_dentry, new_dentry)` (throne tracker; watches `/system/packages.list` rename)
* `task_fix_setuid` → `ksu_handle_setuid(new_uid, old_uid)` when `CONFIG_KSU_MANUAL_HOOK_AUTO_SETUID_HOOK=y` (default) — replaces
  manual `ksu_handle_setresuid` in `kernel/sys.c`
* `file_permission` → `ksu_handle_initrc(file)` when `CONFIG_KSU_MANUAL_HOOK_AUTO_INITRC_HOOK=y` (default) — replaces manual
  `ksu_handle_sys_read` in `fs/read_write.c`
* `bprm_committed_creds` → `ksu_handle_post_execve_common(NULL,NULL,NULL,NULL,NULL,NULL)` when `KSU_COMPAT_NO_POST_EXECVE_HOOK`
* `key_permission` → `ksu_handle_key_permission` (for `init_session_keyring`; predates 4.10 but harmless)
On kernels < 4.2 (Eureka 4.4 is 4.4) BakaSU instead hijacks `selinux_ops`; not applicable to 4.14.
KernelSU-Next legacy registers only `inode_rename`, `task_fix_setuid` → `ksu_handle_setresuid`, `inode_permission` (devpts stub,
commented), and `key_permission` (only < 4.10 or HISI/allowlist workaround) — `hook/lsm_hooks.c:141-170`.
### 2.4 Backports / compatibility items (4.14.117)

| Item | Needed? | Evidence / site |
|---|---|---|
| **`path_umount`** (`can_umount` + `path_umount`, dput + mntput_no_expire) | Optional for BakaSU (weak fallback), auto for KernelSU-Next legacy | Backport body identical to `_bakasu_manual.txt`/legacy Kbuild sed, inserts before `fs/namespace.c:1818` (`is_mnt_ns_file`). Eureka's copy: `eureka_head/fs/namespace.c:2344` (`can_umount`), `:2363` (`path_umount`), decl in `include/linux/mount.h:79`. Neither BakaSU (`feature/kernel_umount.c:51` local extern) nor KSU-Next legacy (`feature/kernel_umount.c:50`) needs the header decl. |
| **`override_creds` / `revert_creds`** | No patch: exported GPL in 4.14 | `ginkgo_414/include/linux/cred.h:160-161`; used by BakaSU `feature/kernel_umount.c:83,130`, `feature/sucompat.c:251`, etc. |
| **task_work** (`task_work_add`) | No patch: 4.14 has `task_work_add`/`init_task_work` | Used for deferred umount (`kernel_umount.c` `umount_tw`, `TWA_RESUME` compat in BakaSU/KSU-Next `compat/kernel_compat.h`; KSU-Next `feature/kernel_umount.c:170`). |
| **seccomp filter** | No source patch | `put_seccomp_filter` exists in 4.14; BakaSU `policy/app_profile.c:99-140` (`disable_seccomp()`: clears `TIF_SECCOMP`, `current->seccomp.mode=0`, `put_seccomp_filter(current)` under `sighand->siglock`); `KSU_OPTIONAL_SECCOMP_FILTER_RELEASE`/`_CNT` in `tools/kernel_compat.mk`; BakaSU `infra/seccomp_cache.c` is `#if >= 5.10` only. KernelSU-Next legacy Kbuild seds `struct seccomp` for `filter_count` only on kernels that have that field (compat). |
| **SELinux static-symbol exports** (`write_op`, `sel_handle_status_ops`, `selinux_status_page`/`selinux_status_lock`, `security_dump_masked_av`, `context_struct_compute_av`, `inode_doinit_with_dentry`, `selinux_inode_setxattr`, `latest_granting`, `policy_rwlock`, `sel_mutex`, `selinux_ops`) | **Not needed** with `KALLSYMS_ALL=y` | In 4.14 these exist static at `security/selinux/selinuxfs.c:55,239,713`; `ss/status.c:38-39`; `ss/services.c:90,102,475,635`; `hooks.c:250,1506,3202,6437`. BakaSU only checks them when `KALLSYMS_ALL != y` (`Kbuild:148-149` → `tools/static_export_check.mk`). |
| **SELinux 4.14 API shape** | No patch for BakaSU; KSU-Next legacy auto-seds helpers | 4.14 has **no `struct selinux_state`**: globals + `current_sid()` at `security/selinux/include/objsec.h:45`; `avc_has_perm(ssid,tsid,tclass,requested,avd)` at `avc.c:1138`. KSU-Next legacy Kbuild seds `security/selinux/include/objsec.h` to add `selinux_inode()`/`selinux_cred()` inline helpers and rewrites `selinuxfs.c`/`xfrm.c` uses. BakaSU detects via `tools/kernel_compat.mk` (`KSU_COMPAT_HAS_CURRENT_SID`, `KSU_COMPAT_HAS_SELINUX_STATE`, `KSU_COMPAT_HAS_EXPORTED_POLICY_RWLOCK`). |
| **SELinux `check_nnp_nosuid`** (allow `init → u:r:su:s0 / u:r:ksu:s0` under NNP/nosuid) | Eureka-only patch; not required by BakaSU checks; add only if ksud exec from init is denied | Eureka `eureka_head/security/selinux/hooks.c:2270-2303`; 4.14 has `check_nnp_nosuid` at `ginkgo_414/security/selinux/hooks.c:2358` (called 2443/2458). BakaSU *rejects* the older `is_ksu_transition` hook (`manual_hook_check.mk:17`). |
| **devpts hook** (`ksu_handle_devpts`) | Not needed | Old tiann v0.9.5 guide only (archived in rsuntk docs); absent from BakaSU/KSU-Next manual-hook docs; KSU-Next's `inode_permission` devpts stub is commented (`hook/lsm_hooks.c:121-126`). |
| **`__put_task_struct` / `prctl`** | Not needed | Not referenced by BakaSU or KernelSU-Next legacy manual paths (those were v0.9.x-era source hooks; prctl is handled via supercall now). |
| **Kprobes / rethook** | Not needed, not available | `# CONFIG_KPROBES is not set` (stock 246). |
| **STRICT_KERNEL_RWX / MODULE_SIG_FORCE** | No KSU-side patch | Built-in (`=y`) KSU doesn't care; BakaSU symbols resolved via kallsyms (`KALLSYMS_ALL=y`). Don't build KSU as a module with `MODULE_SIG_FORCE=y` unless you sign it. |
| **KSU DTB / cmdline** | None | BakaSU/KSU-Next need no cmdline flag; safe-mode is volume-down via input handler / `vol_detector`. |

Minimal `path_umount` backport to insert at `fs/namespace.c` before line 1818 (matches KSU-Next Kbuild sed):
```c
static int can_umount(const struct path *path, int flags)
{
	struct mount *mnt = real_mount(path->mnt);
	if (flags & ~(MNT_FORCE | MNT_DETACH | MNT_EXPIRE | UMOUNT_NOFOLLOW))
		return -EINVAL;
	if (!may_mount())
		return -EPERM;
	if (path->dentry != path->mnt->mnt_root)
		return -EINVAL;
	if (!check_mnt(mnt))
		return -EINVAL;
	if (mnt->mnt.mnt_flags & MNT_LOCKED)
		return -EINVAL;
	if (flags & MNT_FORCE && !capable(CAP_SYS_ADMIN))
		return -EPERM;
	return 0;
}
int path_umount(struct path *path, int flags)
{
	struct mount *mnt = real_mount(path->mnt);
	int ret;
	ret = can_umount(path, flags);
	if (!ret)
		ret = do_umount(mnt, flags);
	dput(path->dentry);
	mntput_no_expire(mnt);
	return ret;
}
```
(`do_umount` at 4.14 is `fs/namespace.c:1579`, 2-arg; `is_mnt_ns_file` 1818 — the sed inserts before it.)

### 2.5 What "rsuntk/KernelSU legacy patch" really is

rsuntk/KernelSU (master `078583b`) contains **no kernel-source hook patch** and no `.patch` files (`find` only finds
`kernel/hook/lsm_hooks_manual.c`, `lsm_hooks_ultralegacy.c`). Its `website/docs/guide/how-to-integrate-for-non-gki.md` is the
archived tiann v0.9.5 guide (kprobe or manual hooks into `vfs_read`/`vfs_statx`/`do_faccessat`, `path_umount` backport, devpts);
that text is outdated for the 2026 code. Its current 4.14 support is purely runtime:
* `KSU_HACK_ARM64_BRANCH_LINK=y` (Kconfig default n for `KSU=y`) — scans kernel text for `b`/`bl` at call sites of
  `sys_execve`/`sys_execveat`/`sys_faccessat`/`sys_newfstatat`/`sys_newfstat`/`sys_reboot`, rewrites the branch to KSU stubs
  (`hook/branch_link_hook_arm64.c`; changelog: "3.10 ~ 4.14 (partially, no do_faccessat)" → 261117 wires
  `sys_faccessat->getname_flags` for < 4.17; 261119 `user_path_at_empty`/`user_path_at` branches). Needs `ARM64 && KALLSYMS`.
* `KSU_TAMPER_SYSCALL_TABLE=y` (default n) — replaces sys_call_table entries; help says "Verified on 3.0 ~ 7.1"; unhooks itself
  if the table patch succeeds.
* `KSU_LSM_SECURITY_HOOKS=y` (default y) — LSM via `security_hook_heads` slot hijack + kallsyms (`hook/lsm_hooks_list.c`:
  `task_fix_setuid`, `inode_rename`, `file_permission`, `bprm_set_creds` <4.14, `setprocattr`, `inode_setxattr`).
If you test this flavor on juniper: add `CONFIG_KSU=y`, `CONFIG_KSU_HACK_ARM64_BRANCH_LINK=y` (or tamper), keep LSM default; no
kernel file edits. Risk: depends on compiler-generated call sites, and `STRICT_KERNEL_RWX=y` + text patching path must work on this
Vsmart 4.14 build; no released manager (build `manager/` from the same repo, UAPI 6).

### 2.6 Eureka 4.4.302 reference (what the working A30s port actually does)

Extracted in `eureka_head/` from HyperRamzey/Eureka-Kernel-R24U (branch rom-crdroid16); hook symbols are the same BakaSU/ReSukiSU
manual names (`CONFIG_KSU_SUSFS=y` inline-hook mode, SUSFS v2.3.0):

| Hook | Eureka 4.4.302 site |
|---|---|
| `ksu_handle_execveat` | `fs/exec.c:1828` extern, `:1845` call inside `do_execveat_common`; `out_ret:` at 2008 |
| `ksu_handle_faccessat` | `fs/open.c:347` extern (SUSFS `struct filename **`), `:367` extern (plain `const char __user **`), calls `:443` (SUSFS, via getname/filename_lookup), `:445`, retry `:546` |
| `ksu_handle_sys_read` | `fs/read_write.c:572` extern, `:582` call in `SYSCALL_DEFINE3(read)` |
| `ksu_handle_stat` | `fs/stat.c:195/201` externs, calls `:252` (SUSFS) / `:254` (plain) / `:286` (retry) |
| `ksu_handle_sys_reboot` | `kernel/reboot.c:294` extern, `:305` call |
| `ksu_handle_setresuid` | `kernel/sys.c:673` extern, `:704` call |
| `ksu_handle_input_handle_event` | `drivers/input/input.c:386` extern, `:395` call in `input_event` |
| `can_umount` / `path_umount` | `fs/namespace.c:2344`, `:2363`; decl `include/linux/mount.h:79`; `is_mnt_ns_file` 2441 |
| Makefiles | `fs/Makefile:16` `obj-$(CONFIG_KSU_SUSFS) += susfs.o`; `drivers/Makefile:226` `obj-$(CONFIG_KSU) += kernelsu/` |
| arch Kconfig | `arch/arm64/Kconfig:113` selects `THREAD_INFO_IN_TASK` |
| defconfig | `arch/arm64/configs/full/exynos7885-a30s_defconfig:4606` `CONFIG_KSU=y`, `:4616` `CONFIG_KSU_SUSFS=y`, `:4617-4629` SUSFS options, `:4630` `# CONFIG_KSU_DEBUG is not set` |

Note Eureka's `CONFIG_KSU_SUSFS=y` (not `CONFIG_KSU_MANUAL_HOOK=y`): its hooks are the SUSFS-inline-hook variants (struct filename
based stat/faccessat); for a plain juniper build **without SUSFS** use `CONFIG_KSU_MANUAL_HOOK=y` and the `const char __user **`
variants of hooks 3 and 4 in §2.2.
---

## 3. Manager APK pairing + `kernelsu-libs/arm64` prebuilt

### 3.1 How a manager is recognised and paired (kernel side → manager side)

1. **APK signature (v2)**: the kernel hashes the manager APK's signing block and compares `(size, sha256)` to constants.
   * BakaSU `kernel/manager/manager_sign.h:5-14` + `kernel/manager/apk_sign.c:37-45`: official tiann `0x033b` /
     `c371061b19d8c7d7d6133c6a9bafe198fa944e50c1b31c9d8daa8d7f1fc2d2d6`, BakaSU `0x377` /
     `d3469712b6214462764a1d8d3e5cbe1d6819a0b629791b9f4101867821f1df64`, KOWX712 `0x375` / `484fcba6e6c4…`; custom overrides
     via make vars `KSU_EXPECTED_SIZE` / `KSU_EXPECTED_HASH` → `-DEXPECTED_SIZE/-DEXPECTED_HASH` (`kernel/Kbuild:230-237`).
     **A rebuilt/resigned manager APK will not be recognised.**
   * tiann/rsuntk: `0x033b` / `c371061b…` (`ksu-rsuntk/kernel/Makefile:19-20`); KernelSU-Next: `0x3e6` /
     `79e590113c4c…` (`ksu-next-legacy/kernel/Kbuild:171-178`).
2. **Package name**: kernel searches the manager APK on `/data/app/` (BakaSU `kernel/manager/throne_tracker.c:143,379` looks for
   `base.apk`; package name is checked through the signature, not a hardcoded name unless `KSU_MANAGER_PACKAGE` is defined).
   Manager app ids: BakaSU/ReSukiSU `com.resukisu.resukisu` (`manager/build.gradle.kts:54`); KernelSU-Next `com.rifsxd.ksunext`
   (`manager/app/build.gradle.kts:26`); tiann/rsuntk `me.weishu.kernelsu`.
3. **Version + UAPI**: manager queries the supercall `cmd.version` → `ksuVersion`, `uapi_version` (`uapi/supercall.h`
   `KERNEL_SU_UAPI_VERSION`), `KSU_VERSION_FULL`. Checks:
   * tiann: `MINIMAL_SUPPORTED_KERNEL = 32513`, `requiresNewKernel = managerUAPIVersion > kernelUAPIVersion`,
     `requiresNewManager = managerUAPIVersion < kernelUAPIVersion`, `isFullFeatured = isManager && kernelUAPIVersion == managerUAPIVersion && rootAvailable()`
     (`_tiann_Natives.kt:27,129-131`; `_tiann_HomeViewModel.kt:87-88`).
   * BakaSU: `MINIMAL_SUPPORTED_KERNEL = 35002` (deprecated lower bound), `isFullFeatured = isManager && kernelUAPIVersion == managerUAPIVersion`
     (`manager/common/src/main/java/org/bakasu/bakasu/Natives.kt:33,209`); Home page shows "require manager version"/"require kernel
     version" banners when UAPI differs.
   * KernelSU-Next: same UAPI equality rule (UAPI 6); manager from main/dev works with legacy kernel because both share UAPI 6.

### 3.2 Pairing matrix (as of 2026-12-21)

| Kernel (source + version) | Kernel UAPI | Matching manager APK | Manager UAPI | Notes |
|---|---|---|---|---|
| **BakaSU main** `fa2d5e6` → KSU_VERSION **35348**; tag **v1.0.0** → **35341** | 7 | **`BakaSU_v1.0.0_35341-arm64-v8a-release.apk`** (11,162,056 B, `com.resukisu.resukisu`) | 7 | full-featured. Any BakaSU/ReSukiSU manager with versionCode ≥ 35002 and UAPI 7 pairs; newer manager than kernel is fine (kernel 35348 > 35341 OK). If you install the APK as a normal `/data/app` app the stock BakaSU kernel (`KSUD_PATH=/data/adb/ksud`, `/data/app/*/base.apk` search) is enough; system-app preinstall needs the HyperRamzey patches (§3.4) |
| **KernelSU-Next legacy** `e5f5ec9` → **33327**; tag `v3.4.0-legacy` → **33294** | 6 | **`KernelSU_Next_v3.4.2_33355-release.apk`** (or `v3.4.0_33294`, `v3.4.1_33333`), package `com.rifsxd.ksunext` | 6 | kernel version code equals main release at same commit count (legacy offset +289 = manager versionCode) |
| **HyperRamzey fork** `derp/susfs-4.4` `8bd432c` → **35173**; `f68ffa9` → 35172; base → **35171** | 4 | ReSukiSU/BakaSU **`4.2.0-rc3` (35171)** `com.resukisu.resukisu` (as Eureka device tree uses) — a UAPI-4 manager | 4 | Do **not** mix with BakaSU v1.0.0 APK (UAPI 7): `isFullFeatured` false; manager will show a version banner |
| **rsuntk/KernelSU** `078583b` → pinned **32733** | 6 | Build `manager/` from the same repo (versionCode 30000+count−92 = **32737**, UAPI 6, app id `me.weishu.kernelsu`); no release APK exists. Official tiann `v3.3.2_32767` (UAPI 7) or `v3.3.1_32680` (UAPI 5) pair only with a mismatch banner | 6 | manager signature expected is official `0x33b/c371061b…` so a self-built rsuntk manager (signed with a test key) would need the hash constants changed to your cert |
| tiann official (not applicable to 4.14) | 7 | `KernelSU_v3.3.2_32767-release.apk` | 7 | — |

### 3.3 What `prebuilt/kernelsu-libs/arm64` is, and how it is generated

Eureka's device tree keeps `prebuilt/kernelsu-libs/arm64/*.so` (5 files: `libadbroot.so`, `libandroidx.graphics.path.so`,
`libdatastore_shared_counter.so`, `libkernelsu.so`, `libksud.so`) plus the manager APK, wired by `android_app_import` and copies
(`r3_01_a30s_stack.md:111,169-180,498-499`). Where each piece comes from in BakaSU:

* **`libkernelsu.so`** — the manager's JNI bridge (supercall client), built by CMake from
  `manager/common/src/main/cpp/{jni.c,ksu.c,legacy.c}` (+ static zstd); `manager/common/src/main/cpp/CMakeLists.txt:20-25`
  `add_library(kernelsu SHARED jni.c ksu.c legacy.c)`.
* **`libadbroot.so`** — built by the same CMake (`CMakeLists.txt:40` `add_library(adbroot SHARED adbroot.cc)`).
* **`libksud.so`** — the **Rust `ksud` binary** (`userspace/ksud`), built for 4 ABI triples
  (`aarch64-linux-android`, `armv7-linux-androideabi`, `x86_64-linux-android`, `riscv64-linux-android`) by `.github/workflows/ksud.yml`
  / `build-manager.yml:88-137`, and packed into the APK as **`lib/<abi>/libksud.so`** by `repack_apk_multi.py`/`repack_apk.py:286`
  (`lib_path = f"lib/{arch}/libksud.so"`). `manager/common/src/main/jniLibs/.gitignore` is literally `libksud.so`, i.e. the
  checked-in jniLibs dir is empty; the APK is assembled by the release workflow (`repack_apk_multi.py … -a arm64-v8a …`).
  The `libksud.so` name is only a packaging trick (APK `lib/` may hold only `.so`); at runtime the manager executes it
  from `nativeLibraryDir` (`DynamicManagerRepository.kt:38`, `magic…/AppZygotePreload.java:20`) and runs `ksud install`, which
  copies `/proc/self/exe` to `/data/adb/ksud` (`userspace/ksud/src/android/utils.rs:234-245`, `defs.rs:29` `DAEMON_LINK_PATH`) and
  extracts assets to `/data/adb/ksu/bin`.
* **`libandroidx.graphics.path.so`, `libdatastore_shared_counter.so`** — Jetpack/AndroidX JNI libs pulled in by the manager's
  dependencies (they exist only inside the APK `lib/arm64-v8a/`).
* The kernel's `KSUD_PATH` is what init is made to exec: BakaSU default `/data/adb/ksud` (`kernel/runtime/ksud.h:8`); the kernel
  injects init.rc lines `exec u:r:ksu:s0 root -- /data/adb/ksud post-fs-data|services|boot-completed`
  (`kernel/runtime/ksud_integration.c:61-73`). HyperRamzey's fork changed `KSUD_PATH` to `/system/bin/ksud` so a ROM-shipped
  `libksud.so` works without `/data` (`ksu-hyperramzey-susfs44` commit `f68ffa9`, `kernel/runtime/ksud.h` diff).

So for the juniper ROM the prebuilt `kernelsu-libs/arm64` is **just the manager APK's `lib/arm64-v8a/` directory extracted**; the
only file with special handling is `libksud.so` (copy to `/system/bin/ksud`, mode 00755, and kernel `KSUD_PATH` must point there if
you rely on it; otherwise let the manager install `/data/adb/ksud` itself).

### 3.4 Preinstalled system-app manager: what Eureka changed (port to BakaSU main if needed)

HyperRamzey `f68ffa9` (2026-11-13, "derp: crown a system-app manager and carry the old SuSFS config surface"):
* `kernel/manager/apk_sign.c`, `kernel/manager/throne_tracker.c`: adds `<pkg>.apk` filename fallback (the ROM ships
  `/system/app/KernelSU/com.resukisu.resukisu.apk` — no `/data/app/<pkg>-<hash>/base.apk`), accepts any `*.apk` in an explicitly
  added root and searches six preinstalled app roots; signature check in `is_manager_apk()` unchanged.
* `kernel/runtime/ksud.h`: `KSUD_PATH "/system/bin/ksud"` instead of `/data/adb/ksud`.
* `kernel/Kconfig`: SUSFS compatibility placeholders (`KSU_SUSFS_SUS_KSTAT_STATICALLY`, `KSU_SUSFS_AUTO_ADD_*`).
BakaSU main **does not** have these (its `throne_tracker.c:143,379` still looks for `base.apk` under `/data/app`, `ksud.h:8`
`/data/adb/ksud`). Options:
(a) simplest: install the BakaSU manager APK as a normal user app (it lives in `/data/app/.../base.apk`, recognised by signature),
let it run `ksud install` → `/data/adb/ksud`; nothing to patch in the kernel beyond `CONFIG_KSU_MANUAL_HOOK`;
(b) preinstall into the ROM like Eureka: cherry-pick the `f68ffa9` hunks onto BakaSU main and copy the five libs to
`/system/app/KernelSU/lib/arm64/` + `libksud.so` → `/system/bin/ksud` with `fs_config.cpp` 00755 (the Eureka `android_app_import`
flags: `presigned:true`, `preprocessed:true`, `skip_preprocessed_apk_checks:true`, `enforce_uses_libs:false`,
`dex_preopt:{enabled:false}`, `filename` = package name — see `r3_01_a30s_stack.md:169-180`).

### 3.5 Device-tree / build flags summary

* Kernel side needs **no** device-tree macro; only Kconfig options (§2.1) and the hook patches. `KSU_MANAGER_PACKAGE`/`EXPECTED_SIZE`/
  `EXPECTED_HASH` make variables are optional (custom signed manager) and are passed as `ccflags-y` (`Kbuild` ~276-300).
* Manager side: no special macro for `/data/app` install. For AOSP/Lineage preinstall: use the `android_app_import` block with
  the flags above, plus `PRODUCT_PACKAGES += KernelSU` (or the module name you chose) and the fs_config 00755 entry for the
  binary copied to `/system/bin/ksud`.
* If you build the manager yourself (not needed for BakaSU: release APK exists): `cd manager && ./gradlew :app:assembleRelease`
  needs a keystore whose v2 cert hash you put into `EXPECTED_*` (or set `KSU_EXPECTED_SIZE/HASH` ccflags), because the kernel
  matches the cert, not the package name.
---

## 4. Root + module mounting on 4.14 (overlayfs / metamodule, SUSFS optional)

### 4.1 How KernelSU mounts modules on 4.14 (no KPROBES, no overlay in kernel)

* KernelSU never mounts modules itself. `ksud` (userspace, `/data/adb/ksud`) executes module `/data/adb/modules/<id>/*.sh` and,
  for each module with `metamodule=1` in `module.prop`, runs its `metamount.sh` (`userspace/ksud/src/init_event.rs:139-163`).
* The **metamodule** is the supported "magic mount" replacement for the GKI-only kernel overlay driver. Reference:
  `KernelSU-Modules-Repo/meta-overlayfs` (`_meta_overlayfs_README.md`): a module installed at `/data/adb/modules/meta-overlayfs`
  with a symlink `/data/adb/metamodule`, whose `metamount.sh` mounts a single **kernel overlayfs** over `/system` (and `/vendor`,
  `/product`, `/system_ext`, `/odm` if present) using:
  * lowerdir = the real partition(s), plus `/data/adb/modules/<id>/system` overlay layers (one per module, modules listed in
    `modules.txt` order),
  * upperdir/workdir = a tmpfs (`/data/adb/metamodule/mnt` — dual-directory design, "mirror/ext4" layouts) or optionally
    `/data/adb/modules/.rw` on disk,
  * whiteouts are char devices 0:0, opaque dirs via `trusted.overlay.opaque` — hence the xattr requirements below.
* `ksud` itself is started by init lines injected into `/init.rc`/`init.<hw>.rc` by the kernel at `kallsyms_lookup_name`-found
  `init_rc` (`kernel/runtime/ksud_integration.c:61-73`): `exec u:r:ksu:s0 root -- /data/adb/ksud post-fs-data|services|boot-completed`.
  `ksu` SELinux domain (`sepolicy/rules.c`, `ksu.rc`) and the `ksud` binaries are installed by the manager (`ksud install`).
* Unmount for unprivileged apps: the kernel's `try_umount`/`ksu_handle_umount` (called from `ksu_handle_setresuid` on uid
  transitions) calls `path_umount(path, flags)` — requires the 4.14 backport (§2.4) or BakaSU's weak fallback
  `compat/kernel_compat.c:225-242` (use the backport; the fallback is a `do_umount`-based shim). With `CONFIG_KSU_SUSFS` the
  kernel umount path is skipped (`kernel_umount.c` guards `#ifndef CONFIG_KSU_SUSFS`).
* Requirements in the **stock juniper config** — all present already (`juniper_config.txt`): `OVERLAY_FS=y` (5194),
  `TMPFS_XATTR=y` (5233), `TMPFS_POSIX_ACL=y` (5232), `FS_POSIX_ACL=y` (5173), `F2FS_FS_XATTR=y` (5166), `F2FS_FS_SECURITY=y` (5168),
  `F2FS_FS_POSIX_ACL=y` (5167), `EXT4_FS_SECURITY=y` (5149), `NAMESPACES=y` (169), `CONFIGFS_FS=y` (5237).
  `OVERLAY_FS_REDIRECT_DIR` and `OVERLAY_FS_INDEX` are **unset** (5195-5196) and 4.14 lacks metacopy anyway: plain overlayfs
  works; modules relying on redirect_dir (e.g. some "remove a directory then add files under it" layouts) must avoid directory
  renames/removals or use whiteouts only. `USER_NS` is not needed (metamount runs as root).
* If `CONFIG_KSU_MANUAL_HOOK=y` and no SUSFS, nothing else is needed for modules.

### 4.2 SUSFS (optional; only if hiding is required)

* KernelSU's kernel-side SUSFS is a third-party patch (`simonpunk/susfs4ksu`, only maintained up to 5.10+ upstream); Eureka
  ported it to 4.4.302 (SUSFS v2.3.0, `include/linux/susfs.h:12-13`), 20 files touched. On 4.14 you must supply the kernel-side
  port yourself (e.g. from Eureka's 4.4 port or fnxln's `ginkgo-susfs` v2.1.0 per r3_02) **and** the KernelSU-side Kconfig/hook
  support (BakaSU has `CONFIG_KSU_SUSFS` in Kconfig:64-97, default n, `depends on THREAD_INFO_IN_TASK && 64BIT`; stock juniper
  has `THREAD_INFO_IN_TASK=y` line 43 so it satisfies the dependency).
* With `CONFIG_KSU_SUSFS=y`, BakaSU switches the hook contract: stat/faccessat/execveat hooks take `struct filename **`
  (`sucompat.h:18-23`) and `tools/inline_hook_check.mk` requires inline hooks present in the kernel source:
  `ksu_handle_setresuid` (sys.c), `ksu_handle_execveat` (exec.c), `ksu_handle_faccessat` (open.c), `ksu_handle_sys_read`
  (read_write.c), `ksu_handle_stat` + `ksu_handle_vfs_fstat` (stat.c), `ksu_handle_sys_reboot` (reboot.c),
  `ksu_handle_input_handle_event` (input.c). It rejects old names `ksu_vfs_read_hook`, `ksu_input_hook`, `ksu_execveat_hook`,
  `ksu_init_rc_hook`. The SUSFS kernel side itself must also call `ksu_selinux_hide_running` / `ksu_install_su_fd` hooks
  (`susfs_compat.mk` checks them).
* SUSFS options set by Eureka deviate from upstream 5.10 defaults; treat its defconfig lines 4617-4629 as a template only after
  the kernel-side port is in place. Recommendation for juniper first boot: **no SUSFS** (`CONFIG_KSU_MANUAL_HOOK=y`, all
  KSU_SUSFS options unset). It is purely anti-detection; root/modules work without it.

---

## 5. Step-by-step integration plan for the juniper 4.14.117 kernel

Base: Xiaomi `ginkgo-q-oss` @ `82e7d59525bd170160d671ea76c5f8721208d857` (4.14.117, matches stock), Track A (stock ABI).

| # | Step | Command / edit | Check |
|---|---|---|---|
| 1 | Fetch BakaSU as submodule `KernelSU` | `git submodule add https://github.com/Baka-SU/BakaSU KernelSU` then `cd KernelSU && git checkout v1.0.0` (pin! main `fa2d5e6` is 7 commits newer) | `KernelSU/kernel/Kbuild`, `KernelSU/kernel/Kconfig` exist. Note Kbuild:64-72 requires `KernelSU/../.git` to exist — a real submodule satisfies it; a plain tarball copy fails |
| 2 | Wire into Kbuild | `ln -s ../KernelSU/kernel drivers/kernelsu`; in `drivers/Makefile` append `obj-$(CONFIG_KSU) += kernelsu/`; in `drivers/Kconfig` add `source "drivers/kernelsu/Kconfig"` just before `endmenu` (line 224) | `make ... drivers/kernelsu/` resolves |
| 3 | Add defconfig options (below) | append to `arch/arm64/configs/<juniper>_defconfig` | `scripts/kconfig/merge_config.sh` or manual edit |
| 4 | Apply manual hooks (§2.2) | 9 edits: `fs/exec.c` (2 hooks at do_execveat_common), `fs/open.c` (faccessat), `fs/stat.c` (newfstatat + newfstat + fstat64/fstatat64 ret), `fs/read_write.c` (vfs_read), `kernel/reboot.c` (reboot), `kernel/sys.c` (setresuid), `drivers/input/input.c` (input_handle_event), plus `fs/namespace.c` (`path_umount`) | run `make ...` and read `KernelSU/kernel/` auto check output; `tools/manual_hook_check.mk` prints missing symbol errors at build |
| 5 | Backport `path_umount` (§2.4) and add declarations | `fs/namespace.c` + prototype in `include/linux/mount.h` | compile |
| 6 | (optional) framework: `KSU_HACK_ARM64_BRANCH_LINK=n`, `KSU_LSM_SECURITY_HOOKS=y` (defaults in BakaSU) | — | — |
| 7 | Build the kernel | standard `build.sh` flow for the Xiaomi 4.14 tree | `vmlinux`, `Image.gz-dtb` |
| 8 | Manager | install `BakaSU_v1.0.0_35341-arm64-v8a-release.apk` as a normal app via `adb install`; open it once → grants root, installs `/data/adb/ksud`, `/data/adb/ksu/bin` | Manager home: kernel `35341`/`35348`, UAPI 7, "working"; `su -c id` → uid 0 |
| 9 | Modules test | install a metamodule (meta-overlayfs) + a trivial module | after reboot `grep -E 'overlay|metamodule' /proc/mounts`, module file visible to apps, hidden from umounted apps |
| 10 | (later) SUSFS / preinstall manager | §4.2 / §3.4 | — |

### 5.1 Defconfig additions

```
CONFIG_KSU=y
CONFIG_KSU_MANUAL_HOOK=y
# CONFIG_KSU_SUSFS is not set
# CONFIG_KSU_KPROBES_HOOK is not set
# CONFIG_KSU_SYSCALL_TABLE_HOOK is not set
CONFIG_KSU_AUTO_SETUID=y        # default y; keeps kernel/sys.c hook optional
CONFIG_KSU_AUTO_INITRC=y        # default y; keeps fs/read_write.c hook optional
CONFIG_KSU_AUTO_INPUT=y         # default y; keeps drivers/input/input.c hook optional
CONFIG_KSU_MULTI_MANAGER_SUPPORT=y
# CONFIG_KSU_DEBUG is not set
```

(`CONFIG_KSU_KPROBES_HOOK` / `KSU_SYSCALL_TABLE_HOOK` are only visible under `KPROBES` / `>=4.17` respectively — set them off for
documentation only; Kconfig choice: `KSU_MANUAL_HOOK` is selected automatically when `!KPROBES` if nothing else is set, but
keeping it explicit is safer.) Stock config already satisfies: `KALLSYMS_ALL=y` (202), `KALLSYMS_BASE_RELATIVE=y` (204),
`MODULES=y` (322), `SECCOMP=y` (604), `SECCOMP_FILTER=y` (272), `COMPAT=y` (665), `SECURITY_SELINUX=y`,
`DEFAULT_SECURITY="selinux"`. `KPROBES` is unset (246) — so tiann/rsuntk runtime hooking (which depends on kprobe fallback or
syscall-table patching) is not applicable as designed.

### 5.2 Risks / gotchas

* **Line drift**: the line numbers in §2.2 are for ginkgo-q-oss 4.14.117. Juniper's vendor tree is the same major version
  but may carry Xiaomi ODM patches (`fs/exec.c`, `fs/stat.c` are lightly touched); locate by **function name**, not by line.
  If an insertion point does not match, stop — do not guess.
* **Hook signature mismatch**: non-SUSFS build uses `const char __user **filename` variants for `ksu_handle_execveat`,
  `ksu_handle_faccessat`, `ksu_handle_stat`; with SUSFS the first arg is `struct filename **` (§2.2). Build errors in
  `ksu_handle_*` prototype mismatch mean the defconfig and source are inconsistent.
* **`kallsyms_lookup_name` is not exported** on 4.14 (`kernel/kallsyms.c:210` is `EXPORT_SYMBOL_GPL`, for modules only), so
  KernelSU **must be built-in**: `CONFIG_KSU=y`, never `=m` (the manual-hook choice itself is `depends on KSU != m`). As built-in
  code BakaSU calls `kallsyms_lookup_name()` directly (`infra/symbol_resolver.c:80`, inside `find_kernel_symbol_exact`) and
  additionally builds its batch resolver on `kallsyms_on_each_symbol` when the kernel has it (`symbol_resolver.c:46-51`);
  `ksu_init_symbol_resolver()` is called from `core/init.c:236`. No kprobe and no kallsyms export are needed in manual-hook mode.
* **vermagic / MODVERSIONS / module CRC**: adding KernelSU changes some structs? It keeps `MODVERSIONS` CRCs for untouched
  exports intact; changing `struct cred`/`struct task_struct` is not done by KernelSU. Existing vendor `.ko` modules keep loading
  as long as `vermagic` (`4.14.117-perf+ SMP preempt mod_unload modversions aarch64`) is unchanged; keep `LOCALVERSION="-perf"`
  and the same config fragment.
* **`STRICT_KERNEL_RWX` / `ro_after_init`**: LSM hook registration runs from `device_initcall` (after `ro_after_init`), using
  `security_add_hooks` — fine on arm64 4.14 (hooks list is writable). Don't try to patch live syscall table with write-protect.
* **SELinux**: `CONFIG_KSU` adds its own `ksu` domain via `sepolicy` (embedded in `ksud`, applied at boot by `ksud` when
  `SECURITY_SELINUX_DEVELOP` is on — stock juniper has `CONFIG_SECURITY_SELINUX_DEVELOP=y` line 5595, `SELINUX_DISABLE` unset).
  If policy load fails, root still works but `su` domain transitions may be permissive; check `dmesg | grep -i ksu`.
* **Overlay**: stock overlayfs has no `redirect_dir`/`index`; metamodules that rely on them misbehave. Path-based "magic mount"
  (magic-mount module) is an alternative to meta-overlayfs but is deprecated in favour of metamodule.
* **Manager pairing**: after flashing, the very first manager attach must happen before `throne_tracker` finds the APK; if the
  app is sideloaded *after* boot, KernelSU's throne tracker scans `/data/app` on package add broadcasts via the manager itself
  (`ksud check-manager`), works normally. For no-GMS/ROM builds check `dmesg` for `KernelSU: manager is ... / signature mismatch`.
* **SUFS not default**: do not enable `CONFIG_KSU_SUSFS` without the kernel-side port; the build-time `inline_hook_check` will
  fail otherwise.
* **Submodule/git check**: `Kbuild:64-68` does `test -e $(KSU_SRC)/../.git` where `KSU_SRC` is the realpath of
  `KernelSU/kernel`; if `KernelSU/.git` does not exist the build stops with `$(error You should use ... as a git submodule
  instead of copying code directly)`. A `git submodule add` (`.git` file) or a normal clone at `KernelSU/` both pass; a plain
  tarball copy fails. `Kbuild:73-78`: if `KernelSU/.git/shallow` exists it tries `git fetch --unshallow`, and the version code
  is `30000 + $(git rev-list --count HEAD) + 700` — a shallow or truncated history gives a wrong version number (that is why
  the report pins the full count 4641 → 35341 for tag `v1.0.0`; if your checkout is shallow, the build may try to fetch, which
  needs network on the build host).

### 5.3 Verification checklist (host-build + device)

1. Build log: no `manual_hook_check` errors; `KernelSU/kernel/` compiled (`drivers/kernelsu/ksu.o` etc. present in `vmlinux`).
2. `nm vmlinux | grep ksu_` shows the supercall and hook symbols.
3. Boot: `dmesg | grep -iE 'kernelsu|ksu|bakasu'` shows version init line.
4. Manager: kernel version `35341`/`35348`, UAPI `7`, status "working".
5. `adb shell su -c id` → `uid=0(root)`; `ksud --version`.
6. Module mount: `/data/adb/metamodule` symlink, overlay in `/proc/mounts`, `/system` file from module visible to apps,
   hidden from `am`/app process after `try_umount`.

---

## Appendix A — Evidence index (all paths relative to `agents_out\_r3_ksu\`)

| Evidence | Source |
|---|---|
| BakaSU source snapshot | `ksu-bakasu\` (main `fa2d5e6`, count 4648; tag `v1.0.0` `5a0e8dd`, count 4641) |
| BakaSU Kconfig/Kbuild numbers | `ksu-bakasu\kernel\Kconfig:44-97,109-133`; `ksu-bakasu\kernel\Kbuild:64-81,148-193,214` |
| BakaSU hook declarations | `ksu-bakasu\kernel\include\linux\sucompat.h:18-23` |
| BakaSU compat/umount | `ksu-bakasu\kernel\compat\kernel_compat.c:225-242`, `kernel_compat.h:146` |
| BakaSU manager pairing | `ksu-bakasu\manager\manager_sign.h:6-14`, `apk_sign.c:37-45`, `Natives.kt:33,209`, `build.gradle.kts:51,54` |
| BakaSU ksud | `ksu-bakasu\userspace\ksud\src\init_event.rs:39-165`, `android\utils.rs:234-245`, `repack_apk.py:286` |
| KernelSU-Next legacy | `ksu-next-legacy\` (HEAD `e5f5ec9`, count 3038; tag `v3.4.0-legacy` `8af3d4f`, count 3005) |
| KernelSU-Next Kconfig/Kbuild | `ksu-next-legacy\kernel\Kconfig:44-73`, `Kbuild:171-178,214` |
| rsuntk | `ksu-rsuntk\` (`078583b`, count 2829; `kernel\Makefile:16-20`) |
| HyperRamzey fork | `ksu-hyperramzey-susfs44\` (`8bd432c`; `f68ffa9`; `239e1e8`), `kernel\runtime\ksud.h` |
| tiann | `_tiann_Natives.kt`, `_tiann_HomeViewModel.kt`, `_tiann_HomeUtils.kt` (UAPI per tag queried from GitHub raw) |
| 4.14.117 hook sites | `ginkgo_414\` (fs/exec.c, fs/open.c, fs/stat.c, fs/read_write.c, kernel/reboot.c, kernel/sys.c, drivers/input/input.c, fs/namespace.c, include/linux/cred.h, include/linux/fs.h, fs/namei.c, kernel/kallsyms.c, security/selinux/*, drivers/Makefile, drivers/Kconfig, fs/Makefile) |
| Eureka 4.4.302 | `eureka_head\` (table in §2.6) |
| Juniper stock config | `_r3_phone\juniper_config.txt` |
| Metamodule docs | `_meta_overlayfs_README.md`, `_ksu_metamodule.html` |
| r3_01 / r3_02 cross-refs | `agents_out\r3_01_a30s_stack.md:111,169-180,498-499`; `agents_out\r3_02_*.md` |

## Appendix B — Scratch inventory and cleanup

Created in this task under `agents_out\_r3_ksu\`: `ksu-bakasu\`, `ksu-rsuntk\`, `ksu-next-legacy\`, `ksu-hyperramzey-susfs44\`
(git checkouts, unshallowed), `ginkgo_414\` (4.14.117 subset), `eureka_head\` (Eureka tree subset), `_tiann_*.kt`,
`_bakasu_manual.txt`, `_ksunext_nongki.md`, `_ksu_metamodule.html`, `_meta_overlayfs_README.md`, `report_part1..5.md`.
No large downloads (>200 MB) were made in this session; the git checkouts are a few hundred MB total and can be deleted with
`rm -rf agents_out/_r3_ksu/ksu-* ginkgo_414 eureka_head` once the report is consumed. The final report is the single file
`agents_out\r3_21_kernelsu.md`.
