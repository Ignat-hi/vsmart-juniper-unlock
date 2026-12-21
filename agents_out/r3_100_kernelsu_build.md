# R3-100 — KernelSU-family integration build (BakaSU v1.0.0, manual hook) on juniper 4.14.117

**Result: SUCCESS — clean full build with KernelSU-family root, RC=0 (227 s), 0 errors.**
`/root/r3_100/src` = `/root/r3_79/src` (ginkgo-q-oss `82e7d595` + touch R3-53 + NFC R3-71, MODULE_SIG_FORCE off)
+ BakaSU **v1.0.0** (`5a0e8dd6`, KSU_VERSION **35341**, UAPI 7) at `KernelSU/`, wired via `drivers/kernelsu` symlink,
`CONFIG_KSU=y` + `CONFIG_KSU_MANUAL_HOOK=y`, 4 manual-hook files edited (exec.c, open.c, stat.c, reboot.c) and 1-line
BakaSU source fixup (`<linux/eventpoll.h>`). `Image.gz` **11,097,179 B sha256
`979e7bca25a346c726f6e9f726de52b3ce5a14a3ec0ab9b026d64d48b0fcc5a0`**, kernelrelease `4.14.117-perf+`,
**269 `ksu_*` symbols** (218 text) + 385 `KernelSU` strings in Image, `module_layout` **`0x28758ded` MATCH**,
ABI gate **match=905 / mismatch=33 / missing=0** with `Module.symvers` **byte-identical** to R3-79/R3-61
(`760391ff…`) — zero ABI delta from KernelSU; 10/10 `.ko` same set, 14/14 `.dtb` byte-identical to R3-79.

Host-only; no adb/phone, no commit/push. `/root/r3_79` untouched (24 changed files, Image.gz `aaaa56b1…`).
WSL `/root/r3_100/out` and `/root/r3_100/src` deleted after export; `/root/r3_100` kept = 17 MB.

---

## 1. Source and integration mode

- Repo: **`https://github.com/Baka-SU/BakaSU`**, full clone (107 MB) checked out at tag **`v1.0.0`** =
  `5a0e8dd6cbfe62690d8060a3c3e98d35fe686eac` (2026-12-19), `git rev-list --count HEAD` = **4641** → Kbuild math
  `30000 + 4641 + 700 = 35341`, matching the released manager `BakaSU_v1.0.0_35341-arm64-v8a-release.apk`.
  (Full history is mandatory: `KernelSU/kernel/Kbuild:64-81` requires `KernelSU/.git` and computes the version from
  the commit count; a shallow clone triggers `git fetch --unshallow` at build time.)
- **Integration mode on 4.14.117: `CONFIG_KSU=y` + `CONFIG_KSU_MANUAL_HOOK=y`** (the only viable BakaSU mode here):
  - `KSU_TRACEPOINT_HOOK` is explicitly GKI 2.0 (5.10+) only in `kernel/Kbuild:166-185` (`$(error TP hooks are
    incompatible with Non-GKI/GKI 1.0 kernels)`);
  - stock juniper config has `# CONFIG_KPROBES is not set` (line 247), so kprobe paths are out;
  - `KSU_SUSFS` requires a kernel-side SUSFS port (not present) — left unset;
  - `KSU_MANUAL_HOOK` supports 3.4+; build-time gate `kernel/tools/manual_hook_check.mk` verified all required hook
    symbols in the tree (build log: `using Manual Hook`, `ksu_handle_execveat/faccessat/stat/newfstat_ret/fstat64_ret/
    sys_reboot found`, `LSM hooks for setuid/init rc`, `input_handler for input hooks`).
- Prereqs already in the R3-79 defconfig: `KALLSYMS_ALL=y` (skips `static_export_check.mk`), `SECURITY_SELINUX=y`,
  `SECCOMP(_FILTER)=y`, `COMPAT=y`, `THREAD_INFO_IN_TASK=y`, `OVERLAY_FS/TMPFS_XATTR/...`, `MODULES=y`.
- Wiring (matches BakaSU manual-integrate docs):
  - `KernelSU/` clone at kernel tree root; `drivers/kernelsu -> ../KernelSU/kernel` symlink;
  - `drivers/Kconfig`: `source "drivers/kernelsu/Kconfig"` before `endmenu`;
  - `drivers/Makefile`: `obj-$(CONFIG_KSU) += kernelsu/`.

## 2. Kernel-tree changes (all hardlinks broken before edit)

`r3_100_ksu_kernel_hooks_vs_ginkgo.patch` (5,533 B, sha256 `38ed13cc…`): **7 files, +54 lines, 0 deletions**:
`fs/exec.c` (+13: `ksu_handle_execveat` in `do_execveat_common`, `ksu_handle_post_execveat` at `out_ret:`),
`fs/open.c` (+8: `faccessat`), `fs/stat.c` (+23: `newfstatat`, `fstatat64`, `newfstat` ret, `fstat64` ret),
`kernel/reboot.c` (+6: `SYSCALL_DEFINE4(reboot)`), `drivers/Kconfig` (+2), `drivers/Makefile` (+1),
`drivers/kernelsu` (new symlink `../KernelSU/kernel`). Auto hooks (default y) cover setuid (LSM `task_fix_setuid`),
init.rc (`file_permission`) and input (`vol_detector`), so `kernel/sys.c`, `fs/read_write.c`, `drivers/input/input.c`
need no edits. `path_umount` backport not added; BakaSU's weak fallback (`compat/kernel_compat.c:225`,
`W path_umount` in System.map) is linked.

**BakaSU local fixup** `r3_100_bakasu_v1.0.0_local_fixups.patch` (415 B): `kernel/policy/uid_policy.c` adds
`#include <linux/eventpoll.h>` — in 4.14 `<linux/poll.h>` does not pull `EPOLLIN`/`EPOLLRDNORM` (the only compile
error in the KSU code; it must come after `linux/vmalloc.h`/`fs.h` because 4.14's `include/linux/eventpoll.h` needs
`struct file`/`list_head`/`capable`). Side effect: BakaSU version name embeds `-dirty` → `v1.0.0-5a0e8dd6-dirty`.

Combined patch vs ginkgo `82e7d595`: `r3_100_combined_vs_ginkgo.patch` (380,645 B, 31 files, 5705+/2057−) = R3-79
24 files + these 7; both patches pass `git apply --reverse --check` on the built tree.

## 3. Config

- `/root/r3_100/juniper_defconfig` (156,607 B, sha256 `3386ccbc…`) = R3-79 defconfig (`47ea97eb…`) + 13 KSU lines:
  `CONFIG_KSU=y`, `CONFIG_KSU_MANUAL_HOOK=y`, `# CONFIG_KSU_TRACEPOINT_HOOK is not set`, `# CONFIG_KSU_SUSFS is not
  set`, `CONFIG_KSU_MULTI_MANAGER_SUPPORT=y`, `CONFIG_KSU_MANUAL_HOOK_AUTO_{SETUID,INITRC,INPUT}_HOOK=y`,
  `# CONFIG_KSU_{DEBUG,DISABLE_MANAGER,DISABLE_POLICY} is not set`.
- `olddefconfig` rc=0 → `resolved.config` 156,967 B sha256 `036f4c94…`; delta vs R3-79 resolved
  (`config_delta_vs_r3_79_resolved.diff`, 53 lines) is **only the KSU block** (+7 `CONFIG_KSU*` set, 3 unset).
- Key values: `LOCALVERSION="-perf"`, `MODVERSIONS=y`, `# CONFIG_MODULE_SIG_FORCE is not set`, `KALLSYMS_ALL=y`,
  `# CONFIG_KPROBES is not set`, `CONFIG_COMPAT=y`.

## 4. Build

- Env R3-79 `env_clang12_android.sh` (clang-r416183b, `CLANG_TRIPLE=aarch64-linux-gnu-`,
  `CROSS_COMPILE=aarch64-linux-android-`). Clean rebuild: `rm -rf out`, `out/.config` = juniper_defconfig,
  `olddefconfig` (rc=0), then
  `make -j20 O=/root/r3_100/out ARCH=arm64 CC="$CC" CLANG_TRIPLE="$CLANG_TRIPLE" CROSS_COMPILE="$CROSS_COMPILE" HOSTCFLAGS="$HOSTCFLAGS" all`
  → **exit 0**, `2026-12-21T09:38:40Z → 09:42:27Z` (**227 s**, fresh `O=`), `build.log` 485 lines,
  **0 error lines**, **41 clang `warning:` = exact R3-79 baseline**, 174 dtc `Warning (` lines = R3-79 baseline,
  **0 warnings mentioning ksu/kernelsu/bakasu**. KSU build log lines: `BakaSU version code: 35341`,
  `version name: v1.0.0-5a0e8dd6-dirty`, `Supported Managers: KernelSU Official, KOWSU, BakaSU`,
  `KERNEL_VERSION: 4.14`, `KERNEL_TYPE: Non-GKI`, `using Manual Hook`.
- First attempt (partial `drivers/kernelsu/` compile + full `make`) failed only on the `EPOLLIN` fixup; after the
  fixup the incremental build was rc=0 (72 s, `build_incremental.log`), then the clean rebuild above was made for
  the final artifacts.

## 5. Verification (from `/root/r3_100/out`, before cleanup; `evidence_wsl.txt`)

| artifact | bytes | sha256 |
|---|---:|---|
| `arch/arm64/boot/Image.gz` | **11,097,179** | **`979e7bca25a346c726f6e9f726de52b3ce5a14a3ec0ab9b026d64d48b0fcc5a0`** |
| `arch/arm64/boot/Image` | 30,845,440 | `6868aa46508ca477816b08c45813c795d13f7763afab2a4894e266822d915434` (= `zcat Image.gz`) |
| `vmlinux` (deleted) | 274,055,760 | `ace94f5918808bb8239e10a931420365a852f759649d29e3d7c2c148fa385285` |
| `System.map` | 4,789,239 | `8f585cfdc170d5efcbd6ffc5ed2ec976e697b9e699ae905b2a8c576657e44473` |
| `Module.symvers` | 632,137 | `760391ff9a763c18ccdfa414edfe065240ac4ec543337f6985a033a6dba2f541` (= R3-79/R3-61) |

- `gzip -t` OK; `zcat Image.gz | sha256sum` = Image sha; `file Image`: ARM64 boot executable Image, LE, 4K pages;
  kernelrelease `4.14.117-perf+`; banner: `Linux version 4.14.117-perf+ (root@DESKTOP-3S2KROU) (Android (7284624,
  based on r416183b) clang version 12.0.5) #1 SMP PREEMPT Mon Dec 21 14:41:51 +05 2026`.
- **KernelSU symbols** (`System.map`): **269 `ksu_*` entries, 218 in text** (T/t), 4 `kernelsu*`. Key: `kernelsu_init`,
  `__initcall_kernelsu_init6`, `ksu_supercalls_init`, `ksu_supercall_handle_ioctl`, `ksu_lsm_hook_built_in_init`,
  `ksu_hooks`, `ksu_handle_execveat`, `ksu_handle_post_execveat`, `ksu_handle_faccessat`, `ksu_handle_stat`,
  `ksu_handle_newfstat_ret`, `ksu_handle_fstat64_ret`, `ksu_handle_sys_reboot`, `ksu_handle_setuid` /
  `ksu_handle_setresuid`, `ksu_handle_initrc`, `ksu_handle_umount`, `ksu_handle_devpts`, `ksu_ksud_init`,
  `ksu_throne_tracker_init`, `ksu_selinux_hide_handle_*`, `ksu_sulog_is_enabled`, `kernelsu_exit`; `W path_umount`
  (BakaSU weak fallback).
- **Strings in Image**: `KernelSU` 385, `kernelsu` 6, `ksud` 12, `/data/adb/ksud` 8, `u:r:ksu:s0` 5, `v1.0.0` 1,
  `5a0e8dd6` 1 (full version name `v1.0.0-5a0e8dd6-dirty`), `ksu_handle_execveat` 1 (kallsyms), init.rc injection
  lines `exec u:r:ksu:s0 root -- /data/adb/ksud post-fs-data|services|boot-completed` present, init path
  `/system/etc/init/hw/init.rc`. `BakaSU` literal 0, `35341` string 0 (version is an int returned by supercall;
  manager identity is APK signature, not name). `ksu_handlers` 0 (no symbol of that name in BakaSU v1.0.0;
  supercall handler is `ksu_supercall_handle_ioctl`).
- **ABI gate** (`agents_out/_r3_100/symvers_gate.txt`, `compare_symvers.py` rc=1 as expected):
  totals stock 11459 / new 11485 / common 11430 / match 10560 / mismatch 870; only_in_stock 29 / only_in_new 55;
  **`module_layout` 0x28758ded = stock MATCH**; **critical (938): match=905 mismatch=33 missing=0**.
  `Module.symvers` is **byte-identical to R3-79** → gate output `diff` vs `_r3_79/symvers_gate.txt` = **empty**
  (same 33 known icnss/ipa/arm_iommu/DMA symbols from R3-55, untouched). KernelSU adds **zero exports**
  (`grep ksu Module.symvers` = 0 hits). `CONFIG_MODULE_SIG_FORCE` not set (same policy as R3-61/R3-79).
- **Modules**: 10 `.ko`, same set/names as R3-79, all `vermagic=4.14.117-perf+ SMP preempt mod_unload modversions
  aarch64`, sig=0. Sizes +16…+352 B vs R3-79 (debug path `/root/r3_100/src` is 1 char longer than `/root/r3_79/src`).
- **DTBs**: 14, all sha256 **byte-identical to R3-79** (normalized diff empty).
- **r3_79 integrity**: 24 changed files, `Image.gz` `aaaa56b1…`, `Module.symvers` `760391ff…` unchanged.

## 6. Manager pairing, Android 16 userspace risks

- **Manager app**: use **`BakaSU_v1.0.0_35341-arm64-v8a-release.apk`** (package `com.resukisu.resukisu`, UAPI 7,
  versionCode 35341) — kernel version 35341 == manager versionCode → `isFullFeatured`. Kernel checks the APK v2
  signing block: `EXPECTED_SIZE_BAKASU 0x377` / `d3469712…`; **a rebuilt/re-signed APK will not be recognised**.
  `KSU_MULTI_MANAGER_SUPPORT=y` also accepts official KernelSU (`0x33b`/`c371061b…`) and KOWSU (`0x375`/`484fcba6…`)
  signatures, but full-featured needs equal UAPI (official v3.3.2 is UAPI 7), so the BakaSU v1.0.0 APK is the
  validated pairing; ksud path is `/data/adb/ksud`, manager installs it via `ksud install`.
- **Risks on Android 16 userspace (untested — no phone/adb)**:
  - A16 first-stage init / `/system/etc/init/hw/init.rc` layout: kernel injects `exec u:r:ksu:s0 root -- /data/adb/ksud …`
    when it sees init.rc reads via the `file_permission` LSM hook (auto initrc hook). If A16 reads init.rc from a
    different path or before `/data` exists, `ksud` may never start (symptom: root works only after manual manager
    open / no `/data/adb/ksud` daemons; check `dmesg | grep -i ksu` for `read init.rc … rc_count`).
  - SELinux: `u:r:ksu:s0` policy is applied by ksud (`sepolicy`); A16 neverallow/policy-load changes could deny it.
  - Manager must be sideloaded (`/data/app/.../base.apk`) or preinstalled like Eureka (needs HyperRamzey's
    system-app tracker + `KSUD_PATH=/system/bin/ksud` patches, not in v1.0.0).
  - `path_umount` is only the weak `ksu_sys_umount` fallback (no `fs/namespace.c` backport); module unmount for
    unprivileged apps may misbehave — add the R3-21 §2.4 `can_umount`/`path_umount` backport if `try_umount` fails.
  - No SUSFS/KPROBES; A16 detection of root is trivial (no hiding). Overlay metamodule requires `/data/adb` and
    `overlayfs` (present in stock config).
  - Stock vendor `.ko` load tainted `'E'` (MODULE_SIG_FORCE off); vermagic/modversions unchanged.

## 7. Next steps

1. When phone returns: flash `Image.gz` with stock juniper DTB/DTBO (no juniper DTS in tree, same as R3-79);
   `dmesg | grep -iE 'kernelsu|ksu|bakasu'` (expect `BakaSU version code: 35341`, `KernelSU: … init.rc`, supercall init).
2. Sideload `BakaSU_v1.0.0_35341-arm64-v8a-release.apk`; open once; expect kernel 35341 / UAPI 7 / working;
   `su -c id` → uid 0; verify `/data/adb/ksud`, `/data/adb/ksu/bin`, `/proc/modules` untouched.
3. If init.rc hook misses on A16, check `rc_count` log and consider manual `ksu_handle_sys_read` in `fs/read_write.c`
   (`KSU_MANUAL_HOOK_AUTO_INITRC_HOOK=n`) or `KSU_COMPAT_NO_POST_EXECVE_HOOK` LSM path.
4. If app module-unmount fails, add the R3-21 §2.4 `can_umount`/`path_umount` backport to `fs/namespace.c`.
5. Optional later: SUSFS kernel-side port (Eureka 4.4 reference), preinstalled manager (Eureka patches).

## 8. Exports — `agents_out/_r3_100/`

`Image.gz` (`979e7bca…`), `System.map` (`8f585cfd…`), `Module.symvers` (`760391ff…`), `resolved.config`
(`036f4c94…`), `juniper_defconfig` (`3386ccbc…`), `kernel.release`, `r3_100_ksu_kernel_hooks_vs_ginkgo.patch`
(`38ed13cc…`), `r3_100_combined_vs_ginkgo.patch` (`e1c14526…`), `r3_100_bakasu_v1.0.0_local_fixups.patch`
(`7290a895…`), `config_delta_vs_r3_79_resolved.diff`, `symvers_gate.txt`, `build.log`, `build_incremental.log`,
`olddefconfig.log`, `evidence_wsl.txt`, `build.{sh,start,end,rc}`, `env_clang12_android.sh`, `sha256sums.txt`.
WSL kept: `/root/r3_100/{keep,logs,build.sh,env_clang12_android.sh,juniper_defconfig}` (17 MB); `out/` (2.3 GB) and
`src/` deleted.

## 9. Reproduction (WSL Debian root)

```bash
mkdir -p /root/r3_100/{logs,keep}
cp -al /root/r3_79/src /root/r3_100/src
rm -rf /root/r3_100/src/.git && cp -a /root/r3_79/src/.git /root/r3_100/src/.git
cd /root/r3_100/src
for f in fs/exec.c fs/open.c fs/stat.c kernel/reboot.c drivers/Kconfig drivers/Makefile; do
  cp --remove-destination /root/r3_79/src/$f $f; done
git clone https://github.com/Baka-SU/BakaSU KernelSU && git -C KernelSU checkout v1.0.0   # full clone, 4641 commits
ln -s ../KernelSU/kernel drivers/kernelsu
git apply /path/r3_100_ksu_kernel_hooks_vs_ginkgo.patch      # note: patch includes the symlink; omit ln above if applied
git -C KernelSU apply /path/r3_100_bakasu_v1.0.0_local_fixups.patch
cp /root/r3_79/juniper_defconfig /root/r3_100/juniper_defconfig
cat /path/juniper_defconfig_delta_vs_r3_79.diff | ...        # or append the 13 KSU lines (see §3)
mkdir -p /root/r3_100/out && cp /root/r3_100/juniper_defconfig /root/r3_100/out/.config
source /root/r3_79/env_clang12_android.sh && export LC_ALL=C LANG=C
make O=/root/r3_100/out ARCH=arm64 CC="$CC" CLANG_TRIPLE="$CLANG_TRIPLE" CROSS_COMPILE="$CROSS_COMPILE" HOSTCFLAGS="$HOSTCFLAGS" olddefconfig
make -j20 O=/root/r3_100/out ARCH=arm64 CC="$CC" CLANG_TRIPLE="$CLANG_TRIPLE" CROSS_COMPILE="$CROSS_COMPILE" HOSTCFLAGS="$HOSTCFLAGS" all
# Windows: python -I -X utf8 agents_out/_r3_modabi/compare_symvers.py agents_out/_r3_100/Module.symvers
```
