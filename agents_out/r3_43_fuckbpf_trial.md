# R3-43 — Trial of `fuck-bpf` (`sixteen-qpr2`) on ginkgo-q-oss 4.14.117 + juniper_defconfig

Date: 2026-12-21 (UTC). Host-only (no adb / phone). Scratch kept: `agents_out/_r3_fuckbpf/`.
WSL scratch `/root/k43` was created and deleted after the run; `/root/k35/src` untouched
(`git status` 0 lines); no tracked file edited; no commit/push.
Related: R3-26 §4 (crDroid 16 build, mention of fuck-bpf), R3-19 (kernel config), R3-37
(juniper_defconfig + build kit), R3-35 (kernel build smoke).

## 0. TL;DR verdict

1. **`fuck-bpf` is 100 % Android userspace/build**: 38 patch files over 10 Android git
   projects; **zero kernel-source patches**. The `kernel/configs/` directory in the set is
   AOSP's `kernel/configs` repository (VINTF kernel-config fragments), not the Linux tree.
   Nothing to apply to the kernel; a pristine kernel copy builds unchanged.
2. **Both repos are identical**: `techyminati/fuck-bpf` and `HyperRamzey/fuck-bpf`, branch
   `sixteen-qpr2`, HEAD `03738dbc3cfd7b0b163e4a1e9a7c0ece39fde999`, tree
   `92f30434fb50825c72ca55f60547d430a2e1cc8c`; `diff -rq --exclude=.git` = 0 lines.
   41 tracked files = 38 `*.patch` + `apply.sh` + `README.md` + `LICENSE` (README badge
   "34 patches" is stale).
3. **`apply.sh --mb`** = `git am -3 <component>/*.patch` in each of the 10 component dirs,
   with `set -e` (stops at the first failing component and leaves that repo mid-`am`).
   Without `--mb` it applies nothing: it only runs `git am --abort; git reset --hard;
   git clean -fd` in every component (destructive). All 38 patch files are CRLF: `git am`
   tolerates it, `git apply` does not (use `tr -d '\r'` copies for `git apply`).
4. **Kernel trial: copy clean, build RC=0 in 164 s**, 0 errors / 41 warnings, target `all`,
   R3-37 toolchain + `juniper_defconfig`, `kernelrelease 4.14.117-perf+`,
   Image.gz sha256 `0f554794…`, trinket dtbs byte-identical to R3-37. No kernel patch
   exists to apply, so the kernel build is the same as the R3-37 baseline.
5. **On real crDroid 16.0 heads the series does NOT apply as-is.** Strict `git am` per
   component: 4/10 clean (frameworks/native 1/1, DnsResolver 1/1, system/apex 1/1,
   system/netd 2/2), 6/10 fail mid-series. Cause: crDroid 16.0 (lineage-23.2 /
   android-16.0.0_r4 / bp4a) already carries much of the same work (init.rc 4.9/4.14 lines,
   libkeyutils + session-keyring workaround in init and vold, NetdUpdatable log-and-return,
   NetBpfLoad ALOGW gates, isAtLeast25Q2()=false, `kernel_config_s_4.14` in matrix 6,
   `p_4.4` + `q_4.9@4.9.141`, and LineageOS `system/bpf` has `ro.bpf.kver_override`).
6. **Still worth integrating selectively** (§5): 21/38 patches apply cleanly once CRLF is
   stripped and the already-present ones are skipped; the rest need a small manual rebase.
7. **Kernel side**: juniper_defconfig already has `BPF_SYSCALL=y`, `CGROUP_BPF=y`,
   `NET_CLS_BPF=y`, `NETFILTER_XT_MATCH_BPF=y`, `HAVE_EBPF_JIT=y`; lacks `BPF_JIT`
   (not set) and `BPF_JIT_ALWAYS_ON`. The relaxed 4.14 fragment (patch 0002) drops
   `USERFAULTFD`, `HAVE_MOVE_PMD`, `HAVE_MOVE_PUD` (all absent/off in ginkgo 4.14) but
   **still requires `CONFIG_BPF_JIT_ALWAYS_ON=y`** (arm64 group); the base config requires
   `CONFIG_BPF_JIT=y`. Both are satisfiable: `BPF_JIT` exists in `net/Kconfig:285`,
   `BPF_JIT_ALWAYS_ON` exists in `init/Kconfig:1486`
   (`depends on BPF_SYSCALL && HAVE_EBPF_JIT && BPF_JIT`). **R3-19's claim that
   `BPF_JIT_ALWAYS_ON` is absent from ginkgo-q-oss Kconfig is wrong.**
8. **Residual gaps**: (a) minlts — after the set, 4.14 fragments declare
   `minlts="4.14.186"` (s/ and new r/); our kernel is 4.14.117 < 4.14.186, so lower it.
   (b) The `t/android-4.14` fragment (matrix 7, minlts 4.14.336, still requires
   BPF_JIT_ALWAYS_ON, HAVE_MOVE_PMD, USERFAULTFD) is **not touched** by the set.
   (c) matrices 202504 / 202604 reference 6.12 fragments keyed to minlts 6.12.0 —
   untouched. Which fragment is enforced depends on juniper's FCM level (not checked
   here); nothing was boot-tested on the phone.

## 1. Sources and provenance

| item | value |
|---|---|
| upstream | `https://github.com/techyminati/fuck-bpf.git` branch `sixteen-qpr2` |
| fork | `https://github.com/HyperRamzey/fuck-bpf.git` branch `sixteen-qpr2` |
| HEAD (both) | `03738dbc3cfd7b0b163e4a1e9a7c0ece39fde999` 2026-07-30 14:06:03 -0300 "fuck-bpf: Added more bpf patches (#5)" |
| tree (both) | `92f30434fb50825c72ca55f60547d430a2e1cc8c` |
| tracked files | 41 (38 `*.patch` + `apply.sh` + `README.md` + `LICENSE`) |
| upstream vs fork | working trees identical (`diff -rq --exclude=.git` rc=0); only `.git` metadata differs — the fork carries no extra work |
| README | claims 4.14 and 4.19 "boots successfully", 4.4/4.9 untested; usage `./fuck-bpf/apply.sh --mb` from source root |
| line endings | all 38 patches are CRLF |

Clones: `agents_out/_r3_fuckbpf/techyminati-fuck-bpf/`, `agents_out/_r3_fuckbpf/hyperramzey-fuck-bpf/`.
Full inventory: `agents_out/_r3_fuckbpf/patch_list.txt`.

## 2. What the patches change

### 2.1 Key verdict: userspace/build only — 0 kernel-source patches

All 38 patches modify Android platform source in 10 git projects. **No patch touches the
Linux kernel tree, Kconfig, or any defconfig.** `kernel/configs/*.patch` target AOSP's
`kernel/configs` repository (VINTF kernel-config fragments: `<ver>/android-base*.config`,
`android-base-conditional.xml`, `Android.bp` `kernel_config_*` modules), not `kernel/` of
the Linux source. So: nothing to apply in the kernel tree (step 2 = copy + verify clean),
and the kernel build (step 3) is an unmodified baseline.

### 2.2 Patch inventory (38 patches, 10 components)

| component (= repo path) | repo @ crDroid 16.0 | # | files touched | effect |
|---|---|---|---|---|
| `frameworks/native` | `crdroidandroid/android_frameworks_native` @16.0 | 1 | `libs/gui/BLASTBufferQueue.cpp` | `epoll_pwait2` → `epoll_wait` fallback on < 5.11 kernels |
| `hardware/interfaces` | `crdroidandroid/android_hardware_interfaces` @16.0 | 2 | `compatibility_matrices/Android.bp` | 0001 add `kernel_config_s_4.14` to matrix 6; 0002 add `p_4.4`, `q_4.9`, `r_4.14`, `r_4.19` to matrix 5 and `q_4.9` to matrix 6 |
| `kernel/configs` | `crdroidandroid/android_kernel_configs` @16.0 | 8 | `s/android-4.14/*`, `s/android-4.19/*`, `q/android-4.9/*`, `p/android-4.4/*`, `r/android-4.14/*`, `r/android-4.19/*`, root `Android.bp` | lower minlts (4.19 4.19.325→4.19.191→4.19.127; 4.14 4.14.336→4.14.186; 4.9 4.9.165→4.9.141); drop `HAVE_MOVE_PMD`, `HAVE_MOVE_PUD`, `USERFAULTFD` (+ `SONY_FF`, `TRACE_GPU_MEM`) from 4.14/4.19 base fragments; restore `q/4.9`, `p/4.4`; add `r/4.14` + `r/4.19` fragments and module defs |
| `packages/modules/Connectivity` | `crdroidandroid/android_packages_modules_Connectivity` @16.0 | 14 | `BpfHandler.cpp`, `ClatCoordinator` JNI, `NetdUpdatable.cpp`, `BpfNetMapsUtils.java`, `NetworkStatsService.java`, `BpfNetMaps.java`, `PermissionMonitor.java`, `BpfMap.h`, `NetBpfLoad.cpp`, `NetworkStackBpfNetMaps.java`, `BpfNetworkStats.cpp`, `NetworkStatsService.cpp` (jni), `Tethering.java`, `netbpfload*.rc` | BPF load failures non-fatal; null guards; qtaguid stats fallback; CLAT skip on pre-5.10; relax kver gates; `isAtLeast25Q2()` false; Tethering VPN toggle; eBPF firewall fallback; drop `reboot_on_failure` from netbpfload*.rc |
| `packages/modules/DnsResolver` | `platform/packages/modules/DnsResolver` @android-16.0.0_r4 | 1 | `DnsProxyListener.cpp` | `abort()` → `return nullptr` when DnsHelper init fails |
| `system/apex` | `platform/system/apex` @android-16.0.0_r4 | 1 | `apexd/apexd_loop.cpp` | disable O_DIRECT on ≤ 4.19 |
| `system/bpf` | `LineageOS/android_system_bpf` @lineage-23.2 | 4 | `loader/bpfloader.rs`, `loader/include/libbpf_android.h`, `loader/Loader.cpp` | hardcode kver 5.10.209 (0001); drop `__noreturn` (0002); `sleep(20); exit(121);` → `return;` (0003); critical `panic!` → `error!` (0004) |
| `system/core` | `crdroidandroid/android_system_core` @16.0 | 4 | `rootdir/init.rc`, `libprocessgroup/setup/cgroup_map_write.cpp`, `init/{Android.bp,builtins.cpp,fscrypt_init_extensions.cpp,.h,init.cpp}`, `init/fuzzer/Android.bp`, `libkeyutils/*` (new) | restore 4.9/4.14 bootreceiver lines; cgroup setup warn-not-fail; session-keyring workaround; restore libkeyutils |
| `system/netd` | `LineageOS/android_system_netd` @lineage-23.2 | 2 | `server/Controllers.cpp`, `server/main.cpp` | comment out `exit(1)` on cgroup/bpf setup failure |
| `system/vold` | `crdroidandroid/android_system_vold` @16.0 | 1 | `Android.bp`, `FsCrypt.cpp`, `KeyUtil.cpp`, `KeyUtil.h` | libkeyutils + session-keyring workaround + `drop_caches_if_needed` |

Totals: 1+2+8+14+1+1+4+4+2+1 = 38. Manifest source lines for the 10 repos are saved in
`agents_out/_r3_fuckbpf/manifest/{default,lineage,crdroid}.xml`.

### 2.3 Defects inside the patch set

- `kernel/configs`: two patches named `0007-*` both create `r/android-4.14` + `r/android-4.19`
  (add/add conflict — the second always fails). `0007-added-missing-dependecies-kernel-4.14-4.19.patch`
  is the superset (minlts 4.14.186 / 4.19.127; also adds 2 blank lines to root `Android.bp`);
  `0007-Revert-Remove-old-Android-R-kernel-configs.patch` (minlts 4.14.180 / 4.19.110) is
  superseded — use 0007-added only.
- `system/bpf` 0001 injects `return Ok(kver(5, 10, 209));` followed by a stray `}` (the hunk
  has no opening brace) — would not compile as-is. It also fails to apply because
  LineageOS-derived `system/bpf` already has the `ro.bpf.kver_override` property hook at
  `loader/bpfloader.rs:429-432`; use that property instead of the patch.
- Overlapping Connectivity patches (0001/0010, 0004/0007/0013, 0002/0009, 0005/0006): some
  are reverts of commits whose context changed; the tree after skip-apply still needs a
  build test.

### 2.4 apply.sh mechanics

```bash
# with --mb  : per component dir:  git am $LOCALDIR/$mb/*.patch -3   (set -e -> stops on first conflict)
# without    : per component dir:  git am --abort; git reset --hard; git clean -fd   (applies nothing!)
```
Note the inverted flag: `--mb` is what applies patches. Because of `set -e`, on crDroid 16.0
it dies at the 2nd component (`hardware/interfaces`) and leaves it in an `am` conflict state.

## 3. Kernel trial (steps 2 + 3)

- Copy: `cp -a /root/k35/src /root/k43/src` (clean, no hardlink, 30 s). `git status` 0 lines,
  `git diff --stat` 0 lines, HEAD `82e7d59525bd170160d671ea76c5f8721208d857` — **no kernel
  patches to apply** (verified by scanning all 38 patch headers: no path outside the 10
  Android components).
- Build: R3-37 kit (`kernel_juniper/build_kernel_juniper.sh`), `O=/root/k43/out`,
  `juniper_defconfig` (sha256 `de316be01fc60c277b03cbc637b9c08df636557f2b361193ba834cd3579b8f48`),
  clang r416183b 12.0.5 + aarch64 GCC 4.9, target `all` (Image.gz + modules + dtbs), jobs=20.
  Log: `agents_out/_r3_fuckbpf/build.log`, rc: `build.rc` (`0`).
- Result: **RC=0, 164 s, 0 errors, 41 warnings**; `kernelrelease: 4.14.117-perf+`;
  banner `Linux version 4.14.117-perf+ (root@DESKTOP-3S2KROU) (Android (7284624, based on
  r416183b) clang version 12.0.5…) #1 SMP PREEMPT Mon Dec 21 08:03:33 +05 2026`.
- Artifacts (`kernel_build_artifacts.txt`): `Image.gz` 11,020,891 B sha256
  `0f554794a09ebf4420e39328e67dbcfb830c53f39fc5771ce111f132860cdfbf`; `Image` 30,843,392 B
  sha256 `f4ba2172714fd6ee550ed3e8d44d80ba8abf58f0d6428325e860c9cea803cbac`; `vmlinux`
  269,815,176 B sha256 `2d4f6d9661d609d0e16cd35da60145cf53962aea279666a7c6201f1271640caa`;
  10 `.ko`; 14 `.dtb`. Trinket dtbs identical to R3-37: `trinket-qrd.dtb` `427fc56b…`,
  `trinket-idp.dtb` `5ff9b4ca…` (full list in the artifacts file).

## 4. Apply trial on crDroid 16.0 component heads

Shallow (`--depth 1`) clones of the 10 component repos at the refs the crDroid 16.0 manifest
maps them to (kept only in the trial, deleted with `/root/k43`):

| component | remote / ref | head |
|---|---|---|
| frameworks/native | crdroidandroid @16.0 | 1abb906 |
| hardware/interfaces | crdroidandroid @16.0 | e777732 |
| kernel/configs | crdroidandroid @16.0 | 3431cff |
| packages/modules/Connectivity | crdroidandroid @16.0 | 6abc5cd |
| packages/modules/DnsResolver | platform @android-16.0.0_r4 | 278cc34 |
| system/apex | platform @android-16.0.0_r4 | 97548ed |
| system/bpf | LineageOS @lineage-23.2 | 6c5f4f8 |
| system/core | crdroidandroid @16.0 | 7138b8b |
| system/netd | LineageOS @lineage-23.2 | 796eaca |
| system/vold | crdroidandroid @16.0 | fc2193f |

### 4.1 Strict `git am` (what apply.sh --mb does; CRLF patches) — `apply_results.log`

| component | patches | result |
|---|---|---|
| frameworks/native | 1 | 1/1 OK |
| hardware/interfaces | 2 | 0/2 — 0001 fails `compatibility_matrices/Android.bp:99` |
| kernel/configs | 8 | 2/8 — 0001, 0002 OK; 0003 fails (`q/android-4.9` already exists in index) |
| packages/modules/Connectivity | 14 | 2/14 — 0001, 0002 OK; 0003 fails `bpf/netd/NetdUpdatable.cpp:31` |
| packages/modules/DnsResolver | 1 | 1/1 OK |
| system/apex | 1 | 1/1 OK |
| system/bpf | 4 | 0/4 — 0001 fails `loader/bpfloader.rs:426` |
| system/core | 4 | 0/4 — 0001 fails `rootdir/init.rc:682` |
| system/netd | 2 | 2/2 OK |
| system/vold | 1 | 0/1 — fails `Android.bp:63`, `FsCrypt.cpp:49`, `KeyUtil.cpp:28`, `KeyUtil.h:43` |

The `-3` retry in the log fails on the shallow clones with "sha1 information is lacking …
could not build fake ancestor" — an artifact of `--depth 1` (preimage blobs absent), not a
verdict on full repos; in a full repo `git am -3` would attempt a 3-way merge.

### 4.2 LF-normalised per-patch apply with skip — `apply_sequence_skip.log`

| component | OK | failed |
|---|---|---|
| frameworks/native | 1/1 (0001) | — |
| hardware/interfaces | 0/2 | 0001, 0002 |
| kernel/configs | 4/8 (0001, 0002, 0005, 0007-added) | 0003, 0004, 0006, 0007-Revert |
| packages/modules/Connectivity | 8/14 (0001, 0002, 0004, 0005, 0006, 0008, 0009, 0014) | 0003, 0007, 0010, 0011, 0012, 0013 |
| packages/modules/DnsResolver | 1/1 | — |
| system/apex | 1/1 | — |
| system/bpf | 3/4 (0002, 0003, 0004) | 0001 |
| system/core | 1/4 (0002) | 0001, 0003, 0004 |
| system/netd | 2/2 | — |
| system/vold | 0/1 | 0001 |

Total: **21 / 38 apply cleanly after CRLF strip + skip**.

### 4.3 What crDroid 16.0 already has (read from the component heads)

- `system/core/rootdir/init.rc:687-690`: `on late-fs && property:ro.kernel.version=4.9` and
  `=4.14` → `setprop bootreceiver.enable 0` (patch 0001 redundant).
- `system/core`: `libkeyutils/` exists, `init/Android.bp:208` links libkeyutils,
  `init/fscrypt_init_extensions.cpp:45,49` keyctl calls, `init/init.cpp:1095`
  `keyctl_get_keyring_ID` (0003, 0004 redundant).
- `system/vold`: `Android.bp:64` libkeyutils, `KeyUtil.cpp:78,106` `isFsKeyringSupported`,
  `FsCrypt.cpp:705` `drop_caches_if_needed` (0001 redundant).
- `Connectivity`: `bpf/netd/NetdUpdatable.cpp` already logs + returns 0 (0003 redundant);
  `bpf/loader/NetBpfLoad.cpp:1607-1632` gates already `ALOGW` (0010 partly redundant);
  `BpfNetMaps.java:476-478` `isAtLeast25Q2()` returns false (0011 redundant).
- `system/bpf`: `loader/bpfloader.rs:429-432` has `ro.bpf.kver_override` (LineageOS);
  `libbpf_android.h:22` still `__noreturn`; `Loader.cpp:691-693` still
  `sleep(20); exit(121);`; `bpfloader.rs:648-651` still `panic!` on critical — so 0002–0004
  are still useful.
- `hardware/interfaces/compatibility_matrices/Android.bp` (saved as
  `crdroid16_hw_compat_matrices_Android.bp`): matrix 5 = `p_4.4`, `q_4.9`, `r_5.4`
  (missing `r_4.14`, `r_4.19`); matrix 6 and 6.android17 = `s_4.14`, `s_4.19`, `s_5.4`,
  `s_5.10` (already has `s_4.14`; `q_4.9` not listed); matrix 7 = `t_4.14/4.19/5.4/5.10/5.15`;
  matrix 8 = u; 202404 = v; 202504 = `b_6.12`; 202604 = `c_6.12`.
- `kernel/configs`: `p/4.4` (4.4.302), `q/4.9` (4.9.141), `r/` = 5.4 only (no r/4.14 or
  r/4.19), `s/4.14` 4.14.336, `s/4.19` 4.19.325, `t/4.14` 4.14.336, `b/6.12` + `c/6.12`
  6.12.0. Files saved: `crdroid16_s_4.14_android-base.{config,}`,
  `crdroid16_s_4.14_android-base-conditional.xml`, `crdroid16_t_4.14_android-base-conditional.xml`.

## 5. Integration verdict for crDroid 16 (A16 QPR2) on a 4.14.117 kernel

### 5.1 Per-component: what to apply in a crDroid 16.0 tree

Do not run `apply.sh --mb` (fails at hardware/interfaces with set -e). Apply by hand:

| component | apply | already present / skip | manual rebase |
|---|---|---|---|
| frameworks/native | 0001 | — | — |
| packages/modules/DnsResolver | 0001 | — | — |
| system/apex | 0001 | — | — |
| system/netd | 0001, 0002 | — | — |
| system/bpf | 0002, 0003, 0004 | 0001 (use `ro.bpf.kver_override`, e.g. `setprop ro.bpf.kver_override 5.10.209` in an init rc, rather than the broken patch) | — |
| system/core | 0002 | 0001, 0003, 0004 | — |
| system/vold | — | 0001 | — |
| kernel/configs | 0001, 0002, 0005, 0007-added (skip 0003, 0004, 0006, 0007-Revert) | q/4.9 already at 4.9.141; p/4.4 exists | lower 4.14 minlts to ≤ 4.14.117 in `s/android-4.14` and new `r/android-4.14`; optionally mirror the 0002 relaxations into `t/android-4.14` (matrix 7) if the device FCM level is 7 |
| hardware/interfaces | — | 0001 already in | add `kernel_config_r_4.14`, `kernel_config_r_4.19` to matrix 5 and `kernel_config_q_4.9` to matrix 6 (+ 6.android17 if desired) in `compatibility_matrices/Android.bp` |
| packages/modules/Connectivity | 0001, 0002, 0004, 0005, 0006, 0008, 0009, 0014 | 0003, 0011 | 0007 (non-working BPF maps, 7 files), 0012 (Tethering VPN), 0013 (eBPF firewall fallback, 2 files); 0010 partly present — check the remaining hunks |

Patch application note: `git am` with the CRLF patches works for the clean-list entries;
for `git apply` or for editing, use `tr -d '\r' < patch`.

### 5.2 Kernel-side requirements (cross-check R3-19)

juniper_defconfig (`kernel_juniper/arch/arm64/configs/juniper_defconfig`):
`CONFIG_BPF_SYSCALL=y` (l.216), `CONFIG_CGROUP_BPF=y` (165), `CONFIG_NET_CLS_BPF=y` (1152),
`CONFIG_NETFILTER_XT_MATCH_BPF=y` (937), `CONFIG_BPF=y` (194), `CONFIG_BPF_EVENTS=y` (5470),
`CONFIG_HAVE_EBPF_JIT=y` (1296), `CONFIG_MODULES=y` (323);
`# CONFIG_USERFAULTFD is not set` (220), `# CONFIG_NET_ACT_BPF is not set` (1175),
`# CONFIG_BPF_JIT is not set` (1208). `BPF_JIT_ALWAYS_ON` is not in the defconfig.

Requirements from the patched `s/android-4.14` fragment (patch 0002 applied) vs our defconfig:
- base config (`android-base.config`): `CONFIG_BPF_JIT=y` required — have n; `CONFIG_BPF_SYSCALL=y`,
  `CONFIG_CGROUP_BPF=y`, `CONFIG_NETFILTER_XT_MATCH_BPF=y`, `CONFIG_NET_CLS_BPF=y` — OK.
- arm64 conditional group: `CONFIG_BPF_JIT_ALWAYS_ON=y` required — absent.
- Removed by patch 0002 (so no longer required): `CONFIG_HAVE_MOVE_PMD`, `CONFIG_HAVE_MOVE_PUD`
  (never existed in 4.14 Kconfig), `CONFIG_USERFAULTFD` (off in our defconfig),
  `CONFIG_SONY_FF`, `CONFIG_TRACE_GPU_MEM`.

To satisfy these: set `CONFIG_BPF_JIT=y` (net/Kconfig:285, `depends on HAVE_CBPF_JIT ||
HAVE_EBPF_JIT`, `MODULES`, `!CFI` — satisfied: `HAVE_EBPF_JIT=y`, `MODULES=y`) and then
`CONFIG_BPF_JIT_ALWAYS_ON=y` (init/Kconfig:1486, `depends on BPF_SYSCALL && HAVE_EBPF_JIT &&
BPF_JIT`). **This contradicts R3-19** ("BPF_JIT_ALWAYS_ON not in ginkgo-q-oss Kconfig at all,
needs backport") — the symbol is present; only the defconfig option needs enabling.
(Enabling it was not build-tested here: the kernel trial used the unmodified defconfig.)

Other mismatches between the (post-0002) s/android-4.14 base config and juniper_defconfig
(not addressed by fuck-bpf; whether they are enforced depends on the device FCM level and
the VINTF kernel-config check): `ANDROID_BINDERFS`, `FS_VERITY`,
`FS_VERITY_BUILTIN_SIGNATURES` (absent from ginkgo 4.14 Kconfig per R3-19),
`CRYPTO_CHACHA20POLY1305`, `DEBUG_LIST`, `DM_SNAPSHOT`, `INPUT_JOYSTICK`, `JOYSTICK_XPAD`,
`PSI`, `STATIC_USERMODEHELPER`, `UTS_NS`, `VETH`, `XFRM_MIGRATE`, `ARM64_PAN`,
`EXT4_FS_POSIX_ACL`; and required-off but on: `ANDROID_LOW_MEMORY_KILLER`,
`MODULE_FORCE_UNLOAD`, `RT_GROUP_SCHED`.

### 5.3 minlts and the other 4.14 fragments

- `minlts` = minimum LTS required in `android-base-conditional.xml`; the framework
  compatibility matrix compares kernel version + kernel config at boot and in VTS.
- After the set: `s/android-4.14` and new `r/android-4.14` say `minlts="4.14.186"`; our
  kernel is 4.14.117 → below the requirement. Lower to ≤ 4.14.117 (or build a ≥ 4.14.186
  base). 4.19 goes to 4.19.127, 4.9 to 4.9.141.
- `t/android-4.14` (used by matrix 7) is untouched: minlts 4.14.336, still requires
  `BPF_JIT_ALWAYS_ON`, `HAVE_MOVE_PMD`, `USERFAULTFD` and `SONY_FF` / `TRACE_GPU_MEM` in base.
- Matrices `202504` / `202604` reference `kernel_config_b_6.12` / `kernel_config_c_6.12`
  (minlts 6.12.0, require BPF_JIT, BPF_JIT_ALWAYS_ON, BPF_SYSCALL, CGROUP_BPF, USERFAULTFD)
  — not touched by the set; only relevant if juniper's FCM level is 202504/202604 (inference,
  not verified).

## 6. Residual risks / not verified

- No boot test on the phone (host-only task); boot behaviour of the selectively applied
  crDroid 16.0 tree is unknown.
- `git am -3` on full (non-shallow) repos was not exercised; the shallow-clone `-3` failure
  is an artifact.
- Whether the VINTF kernel-config check is fatal at boot on this device/FCM level was not
  measured; the fragment analysis above is static.
- The 21 cleanly-applied patches still need an Android build to prove compilation (e.g.
  Connectivity 0008 re-adds qtaguid code, 0013/0007 are large rebase candidates).

## 7. Artifacts (`agents_out/_r3_fuckbpf/`)

- `techyminati-fuck-bpf/`, `hyperramzey-fuck-bpf/` — clones (HEAD `03738dbc…`)
- `patch_list.txt` — 38 patches with subject, files, +/- lines
- `apply_results.log` — strict `git am` + `-3` retry per component
- `apply_sequence_skip.log` — LF per-patch apply with skip (21/38)
- `clone.log` — component heads
- `build.log`, `build.rc`, `kernel_build_artifacts.txt` — kernel build (RC=0, 164 s, hashes)
- `manifest/{default,lineage,crdroid}.xml` — manifest snapshot of the 10 components
- `crdroid16_hw_compat_matrices_Android.bp` — crDroid 16.0 matrix config (kernel_configs state)
- `crdroid16_s_4.14_android-base.config`, `crdroid16_s_4.14_android-base-conditional.xml`,
  `crdroid16_t_4.14_android-base-conditional.xml` — fragments used for the defconfig diff
