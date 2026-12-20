# r2_61 — KernelSU-like controller for Vsmart Joy 4 (juniper): kernel-level routes and userspace su manager

Date: 2026-12-20. Scope: "head controller like KernelSU" for a locked-bootloader Vsmart Joy 4
(SM6125 / trinket, arm64, Linux 4.14.117-perf+ clang 8.0.12, Android 10 / SDK 29, verified boot
green, SELinux enforcing at boot then set permissive by our temp root, `modules_disabled=0`,
`kptr_restrict=2`).

## TL;DR

| Route | Verdict | Why (one line) |
|---|---|---|
| **A. KernelSU / forks in-kernel (4.14 non-GKI)** | **Blocked while locked; viable after unlock** | All of them need a rebuilt kernel + boot.img flash; bootloader is locked, and no Vsmart juniper kernel source exists publicly. 4.14 *is* supported (KernelSU 0.9.5, KernelSU-Next, SukiSU-Nova, BakaSU) — but only through manual hooks, since this kernel has no kprobes. |
| **B. KernelSU LKM late-load (RMG style)** | **Impossible on this device** | Late-load is a GKI 5.10+ mechanism (KMI-keyed prebuilt `kernelsu.ko`, kprobes/kretprobes, syscall-table slot patching). This kernel is non-GKI 4.14 with `# CONFIG_KPROBES is not set`, `CONFIG_MODVERSIONS=y`, `CONFIG_MODULE_SIG_FORCE=y`. |
| **C. Own LKM via `insmod`/`finit_module`** | **Blocked; only a per-boot text patch could open it (research spike, high effort, not needed)** | `CONFIG_MODULE_SIG_FORCE=y` compiles `sig_enforce = true`; unsigned modules fail `-ENOKEY` before the ELF is even parsed; no sysfs/kcmdline off-switch. A bypass via the exploit's arbitrary physical R/W is *plausible* (patch `mod_verify_sig` + append the signature marker + flush I-cache), but a loadable `.ko` still needs a reconstructed `struct module`/header set. |
| **D. Userspace su manager on `juniper_rootd`** | **Recommended — build now** | The daemon already yields uid 0 + full caps `0x3fffffffff` + SELinux permissive with 4-fd SCM_RIGHTS passing. Extend it with SO_PEERCRED per-uid policy, prompt/allowlist, Magisk-compatible `su` shim, manager socket, and a `/sbin` tmpfs mount (device PATH starts with `/sbin`, dir is empty; mount propagates to zygote/apps). |

---

## 1. Ground truth (all verified this session unless marked)

### 1.1 Kernel config — `root/device/config.gz` (authoritative, 156,165 bytes decompressed)

```
CONFIG_MODULES=y
CONFIG_MODULE_UNLOAD=y
CONFIG_MODULE_FORCE_UNLOAD=y
# CONFIG_MODULE_FORCE_LOAD is not set
CONFIG_MODVERSIONS=y
CONFIG_MODULES_USE_ELF_RELA=y
CONFIG_MODULE_SIG=y
CONFIG_MODULE_SIG_FORCE=y
CONFIG_MODULE_SIG_ALL=y
CONFIG_MODULE_SIG_SHA512=y
CONFIG_MODULE_SIG_HASH="sha512"
CONFIG_MODULE_SIG_KEY="certs/signing_key.pem"
# CONFIG_MODULE_SIG_SHA1/SHA224/SHA256/SHA384 is not set

CONFIG_HAVE_KPROBES=y
CONFIG_HAVE_KRETPROBES=y
CONFIG_UPROBES=y
# CONFIG_KPROBES is not set
CONFIG_FTRACE=y
# CONFIG_FTRACE_SYSCALLS is not set

CONFIG_KALLSYMS=y
CONFIG_KALLSYMS_ALL=y
CONFIG_KALLSYMS_BASE_RELATIVE=y
# CONFIG_TRIM_UNUSED_KSYMS is not set
# CONFIG_UNUSED_SYMBOLS is not set

CONFIG_RANDOMIZE_BASE=y
CONFIG_RANDOMIZE_MODULE_REGION_FULL=y
CONFIG_ARM64_MODULE_CMODEL_LARGE=y
CONFIG_ARM64_MODULE_PLTS=y
CONFIG_ARM64_VA_BITS=39
CONFIG_ARM64_PAGE_SHIFT=12
CONFIG_STRICT_KERNEL_RWX=y
CONFIG_STRICT_MODULE_RWX=y
CONFIG_HARDENED_USERCOPY=y
CONFIG_FORTIFY_SOURCE=y
CONFIG_SLAB_FREELIST_RANDOM=y
CONFIG_SLAB_FREELIST_HARDENED=y
CONFIG_SLABINFO=y
# CONFIG_PANIC_ON_OOPS is not set
CONFIG_SECURITY_PERF_EVENTS_RESTRICT=y

CONFIG_SECURITY_SELINUX=y
CONFIG_SECURITY_SELINUX_DEVELOP=y
# CONFIG_SECURITY_SELINUX_DISABLE is not set
CONFIG_DEFAULT_SECURITY_SELINUX=y
CONFIG_DEFAULT_SECURITY="selinux"
# CONFIG_SECURITY_DMESG_RESTRICT is not set
# CONFIG_STATIC_USERMODEHELPER is not set

CONFIG_UEVENT_HELPER=y
CONFIG_UEVENT_HELPER_PATH=""
CONFIG_FW_LOADER_USER_HELPER=y
CONFIG_FW_LOADER_USER_HELPER_FALLBACK=y

CONFIG_OVERLAY_FS=y
# CONFIG_OVERLAY_FS_REDIRECT_DIR is not set
CONFIG_TMPFS=y
CONFIG_USER_NS is not set
CONFIG_IKCONFIG=y
CONFIG_IKCONFIG_PROC=y
CONFIG_DEBUG_INFO=y            # but vmlinux.elf carries no DWARF; see 1.2

CONFIG_BPF_SYSCALL=y
CONFIG_SECCOMP=y
# CONFIG_JUMP_LABEL is not set
# CONFIG_LTO is not set
# CONFIG_GCC_PLUGINS is not set
# CONFIG_SYSTEM_BLACKLIST_KEYRING is not set
```

Read-together: the only "module signature" knob is compile-time; kprobes do **not** exist; all
symbols are in kallsyms (`KALLSYMS_ALL`), and exported symbols carry fixed CRCs.

### 1.2 `root/dump/vmlinux.elf`

- ELF64 EXEC aarch64, 38,261,930 bytes, entry `0xffffff8009a00538`.
  Sections: `.kernel` PROGBITS `0xffffff8008080000` (off `0x240`, size `0x1a5b418`, WAX),
  `.kernel2` `0xffffff8009d2e930`, `.bss` NOBITS `0xffffff8009ff4200` (size `0x1000000`),
  `.symtab` (off `0x1d20f28`, 111,392 entries, all local/static names present, `st_size=0`),
  `.rela.dyn` (off `0x2229eea`, 101,601 `R_AARCH64_RELATIVE` relocations).
  **The dump is pre-relocation**: ksymtab slots read zero; the real pointers are the
  `r_addend`s in `.rela.dyn` (value at `entry+0`, name pointer at `entry+8`).
- Strings (verified by byte search):
  - vermagic value at file offset `0x118c670`: `4.14.117-perf+ SMP preempt mod_unload modversions aarch64`
  - `/proc/version` text at `0x118025d`: `4.14.117-perf+ (vsmart@VSM-BUILD-SVR23) (clang version 8.0.12 for Android NDK) #1 SMP PREE...`
  - `~Module signature appended~` at `0x156b01c`
  - `module verification failed: signature and/or required key missing - tainting kernel` at `0x156af9d`
  - `module.sig_enforce`: **0 hits** (no cmdline override string exists)
  - embedded X509 cert: subject `Build time autogenerated kernel key` at `0x1a43674`, validity
    `201021135812Z`–`21200927135812Z` (build-time key generated 2020-10-21; not a public/test key);
    no `certs/signing_key.pem` string — the private key is not in the image
- **No kprobes**: zero `register_kprobe`/`unregister_kprobe` symbols; `__kprobes_text_start ==
  __kprobes_text_end == 0xffffff8009133db8`; the only "kprobe" strings belong to BPF
  (`kprobe_prog_ops`/`func_proto`). No `CONFIG_KPROBE_EVENTS`.
- Key symbols (no-KASLR addresses; runtime = + `kaslr_slide`; derived from `.symtab` and `.rela.dyn`):

| symbol | address | notes |
|---|---|---|
| `mod_verify_sig` | `0xffffff8008180708` | local; inlined `module_sig_check` lives in `load_module` |
| `verify_pkcs7_signature` | `0xffffff80081f51d8` | EXPORT_SYMBOL_GPL, CRC `0xba97075f` |
| `load_module` | `0xffffff800817c468` | local |
| `SyS_init_module` / `SyS_finit_module` / `SyS_delete_module` | `0xffffff800817acc8` / `0xffffff800817aeb8` / `0xffffff800817a0f0` | |
| `do_init_module` / `check_version` / `resolve_symbol` | `0xffffff800817fbe8` / `0xffffff800817fdf0` / `0xffffff8008180270` | |
| `module_layout` | `0xffffff800817bcb8` | EXPORT_SYMBOL, CRC `0x28758ded` |
| `kallsyms_lookup_name` | `0xffffff8008180818` | EXPORT_SYMBOL_GPL, CRC `0xe007de41` |
| `kallsyms_on_each_symbol` | `0xffffff8008180968` | EXPORT_SYMBOL_GPL, CRC `0x973b843a` |
| `sys_call_table` / `compat_sys_call_table` | `0xffffff8009202000` / `0xffffff8009205000` | not exported |
| `selinux_enforcing` | `0xffffff800a92c000` | .bss; not exported |
| `modules_disabled` | `0xffffff800a0244c8` | .bss; not exported |
| `modprobe_path` | `0xffffff8009e2e0c8` | not exported |
| `flush_icache_range` | `0xffffff80080a67e8` | **EXPORT_SYMBOL**, CRC `0x05186ca4` |
| `set_memory_rw` / `set_memory_ro` | `0xffffff80080a8fd0` / `0xffffff80080a8ea8` | present, NOT exported |
| `commit_creds` / `prepare_kernel_cred` | `0xffffff80080e5290` / `0xffffff80080e55c8` | CRCs `0xfebda401` / `0x7599da85` |
| `override_creds` / `revert_creds` | `0xffffff80080e5518` / `0xffffff80080e5548` | |
| `init_cred` / `init_task` | `0xffffff8009e2db00` / `0xffffff8009e1c800` | |
| `call_usermodehelper` (+`_setup`/`_exec`) | `0xffffff80080d82d0` (`0xffffff80080d7f50` / `0xffffff80080d8120`) | |
| `__request_module` | `0xffffff80080e7b60` | |
| `do_execve` / `do_execveat_common` / `do_execveat` | `0xffffff80082848b8` / `0xffffff80082848f0` / `0xffffff80082851c0` | hook targets on other kernels |
| `SyS_execve` / `SyS_faccessat` / `SyS_newfstatat` / `SyS_read` / `vfs_read` | `0xffffff8008285230` / `0xffffff8008277448` / `0xffffff8008281b58` / `0xffffff8008279d18` / `0xffffff8008279720` | |
| `printk` | — | EXPORT_SYMBOL, CRC `0x985558a1` |

### 1.3 Export table and `root/dump/Module.symvers.juniper` (artifact, regenerated cleanly)

- On 4.14 arm64, `struct kernel_symbol` is **16 bytes** (`value` u64, `name` ptr u64) — *not* the
  12-byte PREL32 form used by GKI. RMG's `refs/Root-My-Galaxy-Payloads/kernelsu/tools/extract_target_symvers.py`
  assumes 12 bytes and fails on this dump (`ValueError: unaligned kernel_symbol entry for PDE_DATA`).
- Table layout (verified): `__start___ksymtab` `0xffffff80097eb4d8` → `__start___ksymtab_gpl`
  `0xffffff8009805398` = 6636 entries; GPL range up to `0xffffff8009818108` = 4823 entries;
  `__start___kcrctab` `0xffffff8009818108` (6636 × u32), `__start___kcrctab_gpl` `0xffffff800981e8b8`
  (4823 × u32). Total **11,459** exports.
- `root/dump/Module.symvers.juniper` regenerated directly from the table: value and name read from
  `.rela.dyn` `r_addend` for each 16-byte entry, CRC from the matching kcrctab slot. Statistics:
  11,459 lines, 0 missing relocations, **0 duplicate names**, 1 zero CRC
  (`gsi_write_channel_scratch`). Format is modpost-compatible:
  `0x28758ded<TAB>module_layout<TAB>vmlinux<TAB>EXPORT_SYMBOL<TAB>`.
  Spot checks: `module_layout 0x28758ded`, `commit_creds 0xfebda401`,
  `prepare_kernel_cred 0x7599da85`, `kallsyms_lookup_name 0xe007de41` (GPL),
  `kallsyms_on_each_symbol 0x973b843a` (GPL), `verify_pkcs7_signature 0xba97075f` (GPL),
  `printk 0x985558a1`, `flush_icache_range 0x05186ca4`, `__request_module 0x402b8281`,
  `call_usermodehelper 0xa7eedcc4`, `kernel_read 0x8e2f0687`, `kernel_write 0xca7f68a1`,
  `filp_open 0xf0c04856`, `override_creds 0xaf5927c7`, `revert_creds 0xa5b7c6d3`,
  `vmap 0x41a9df02`, `init_task 0xe9fae33b`.
  Not exported (absent): `set_memory_rw/ro`, `sys_call_table`, `selinux_enforcing`,
  `modprobe_path`, `mod_verify_sig`, `do_execve`, `vfs_read`, `register_kprobe`.

### 1.4 Phone probes (read-only, serial BKG00129482; phone was disconnected at the final check)

- `/proc/sys/kernel/modules_disabled` = `0`; `/proc/sys/kernel/tainted` = `4612` (`0x1204`);
  `kptr_restrict=2`; SELinux permissive after root (`/sys/fs/selinux/enforce` = 0).
- `/proc/modules`: vendor out-of-tree modules are loaded (`wlan`, `aw882xx_dlkm`, `bolero_cdc_dlkm`,
  `wcd937x_dlkm`, `wsa881x_dlkm`, … all `(O)`) — they were signed at vendor build time.
- `/sys/module/module/parameters/` does not exist (no `sig_enforce` parameter).
- No `su` on the device: absent `/system/bin/su`, `/system/xbin/su`, `/sbin/su`, `/su/bin/su`.
- `/sbin`: **exists, empty**, `drwxr-x--- root shell` (on the root fs, date 2009-01-01).
- `/system` and `/vendor`: ro ext4 over dm-verity (dm-4 / dm-6); `/vendor/lib/modules` exists
  (`root:shell 0755`, label `vendor_file`); `/system/lib/modules` absent.
- `/data`: rw f2fs; `/data/adb` exists (`root:root 0700`, `u:object_r:adb_data_file:s0`);
  `/data/local/tmp/juniper_root` (1,447,832 B) present, plus `juniper_root_v4`, `juniper_root.creds`.
- PATH (from init env, as seen by `adb shell`):
  `/sbin:/system/sbin:/product/bin:/apex/com.android.runtime/bin:/system/bin:/system/xbin:/odm/bin:/vendor/bin:/vendor/xbin`
  → **`/sbin` is first**.
- Mount namespaces: `/proc/1/mountinfo` line 1 `29 23 253:4 / / ro,relatime shared:1 - ext4 /dev/block/dm-4 ...`
  (52 lines); `/proc/632/mountinfo` (zygote64) `149 147 253:4 / / ro,relatime master:1 - ext4 ...`
  (50 lines). Zygote — and every app child — is a **slave of init's peer group `shared:1`**;
  our exploit/daemon runs in init's mnt ns (`/proc/self/mountinfo` of an adb shell is identical to
  init's). Mounts made by the daemon therefore propagate into zygote and all apps.
- `/proc/filesystems` includes `overlay`, `fuse`, `tmpfs`.
- Not re-verified: `/proc/kallsyms` visibility under the full-cap (`CAP_SYSLOG`) root daemon
  (`kptr_restrict=2`); an attempt at ~16:48 hit the daemon mid-exploit ("no handshake (timeout;
  exploit still running?)"). r2_20 confirms `/proc/kallsyms` exists and is zeroed for
  unprivileged callers.

---

## 2. Route A — KernelSU-family kernels on 4.14 (non-GKI)

Web-verified 2026-12-20 (sources at the end). Common architecture of all of them:

- **Kernel side**: allowlist + sucompat + manager supercall. Example (tiann/KernelSU):
  `/data/adb/ksu/.allowlist` (magic `0x7f4b5355`, version 4) mirrored into an in-kernel hash
  table; `forbid_system_uid()` = `uid < 2000 && uid != 1000`; the manager uid is always allowed,
  shell uid 2000 optionally (`allow_shell`); per-app profile (`allow_su`, capabilities, SELinux
  domain `u:r:su:s0`, uid/gid 0, full caps, `KSU_NS_INHERITED`, `KSU_APP_PROFILE_PRESERVE_UID 9999`).
  `sucompat` redirects `execve`/`faccessat`/`stat`/`read` of `/system/bin/su` to `/data/adb/ksud`
  (or the su applet) under `override_creds(ksu_cred)`. Manager UAPI v7 uses a supercall
  (`prctl` magic / reboot-syscall hook; `KSU_INSTALL_MAGIC1 0xDEADBEEF`, `MAGIC2 0xCAFEBABE`)
  with ioctls: get_info (LKM/MANAGER/LATE_LOAD/BUNDLED/PREINIT flags), set_sepolicy,
  get/set app_profile, uid_granted_root, get allow list, feature get/set, report events, etc.
- **Install**: patch the kernel **source tree** (add `kernel/`, `CONFIG_KSU=y`), rebuild the
  kernel, repack and flash `boot.img`. Both hook styles need source:
  - *kprobe hooks*: need `CONFIG_KPROBES=y`, `CONFIG_HAVE_KPROBES=y`, `CONFIG_KPROBE_EVENTS=y`
    (`setup.sh` legacy path);
  - *manual hooks*: edits in `fs/exec.c` (`do_execveat_common` → `ksu_handle_execveat` /
    `ksu_handle_execveat_sucompat`), `fs/open.c` (`do_faccessat`/`faccessat` →
    `ksu_handle_faccessat`), `fs/read_write.c` (`vfs_read` → `ksu_handle_vfs_read`),
    `fs/stat.c` (`vfs_statx` / `vfs_fstatat` → `ksu_handle_stat`), `fs/devpts/inode.c`,
    `drivers/input/input.c` (safe mode), optional `path_umount` backport.

| project | 4.14 support | notes |
|---|---|---|
| **tiann/KernelSU** | last non-GKI release **v0.9.5** (non-GKI dropped from v1.0) | manual hooks or kprobes; `setup.sh ... v0.9.5` |
| **KernelSU-Next** | non-GKI 4.14 and earlier (`setup.sh ... legacy`) | kprobe mode (`CONFIG_KSU_KPROBE_HOOKS`) or manual hooks (`do_execve`, `faccessat`, `sys_read`, `newfstatat`, `kernel/reboot.c` `ksu_handle_sys_reboot`); in-kernel build |
| **SukiSU-Ultra → SukiSU-Nova** | minimum 4.14+; non-GKI 3.0+ manual compile | main line GKI 2.0 5.10+; KPM needs `CONFIG_KALLSYMS`+`KALLSYMS_ALL` and a `set_memory.h` backport for <4.19 |
| **BakaSU** (Baka-SU/BakaSU, ex-ReSukiSU) | manual-hook mode Linux 3.4–6.18 | non-GKI / GKI 1.0; tracepoint syscall redirect only GKI2 5.10+; SUSFS backport 4.3+; manual build |

**Verdict A**: not installable while the bootloader is locked. On *this* kernel the kprobe backend
is impossible (`# CONFIG_KPROBES is not set`), so only manual hooks + source rebuild work — after
unlock, and only with a matching kernel source tree (see §6).

---

## 3. Route B — KernelSU LKM late-load (the RMG mechanism)

How it works (from `KernelSU/userspace/ksud/src/late_load.rs` + RMG
`refs/Root-My-Galaxy-Payloads/kernelsu/`):

- `ksud late-load` — targets **GKI 2.0** (KMI-versioned) kernels. It detects the current KMI
  (`get_current_kmi()`, e.g. `android13-5.15`), pulls the embedded prebuilt
  `<kmi>_kernelsu.ko` asset, and loads it from memory through **`ksuinit::load_module`**, its own
  manual ELF loader (`__versions: 0`, manual relocation) — *not* through the kernel's
  `finit_module`, so the kernel's module signature check is not involved. It then switches to
  init's mount namespace, installs `ksud`, loads sepolicy rules/profiles, etc.
- RMG's build (README + patch): KernelSU v3.3.1, KMI `android13-5.15`, vermagic
  `5.15.189-android13-8-33404244-abF946BXXS7GZE7 SMP preempt mod_unload modversions aarch64`,
  DDK `ghcr.io/ylarod/ddk-min:android13-5.15`, `CONFIG_KSU=m`, Samsung KDP/RKP/DEFEX/ashmem
  compat patch, ksud built SVE-free with `+crc`, plus
  `kernelsu/tools/audit_module_against_target.py`. The patch
  (`KernelSU-v3.3.1-samsung-kdp-rkp-defex-ashmem.patch`, 86 `kprobe` hits) plainly depends on
  kprobes: `#include <linux/kprobes.h>`, `register_kprobe(&defex_enforce_kprobe)`,
  `sel_hide_status_open_pre`, `sel_hide_context_write_pre`, `sel_hide_access_write_pre`, and
  comments about "register address-based kprobes on the original … fallback in
  hook/syscall_hook_manager.c".
- Why it cannot work here:
  1. **No KMI / non-GKI**: this is a 4.14 Qualcomm non-GKI kernel; there is no KMI and no
     KernelSU-side module built for it (the upstream LKM mode only ships GKI 5.10+ artifacts).
  2. **No kprobes**: `# CONFIG_KPROBES is not set`; no `register_kprobe`; zero-length
     `__kprobes_text` range. KernelSU's syscall redirection for LKM (and RMG's Samsung patch)
     rests on kprobes/kretprobes.
  3. **Module ABI mismatch**: the GKI ksymtab uses 12-byte PREL32 `kernel_symbol` entries; this
     kernel uses 16-byte entries; the GKI `struct module` layout and `__versions: 0` manual
     relocation do not apply.
  4. **Module signature**: even if a manual loader were retargeted for 4.14, `MODVERSIONS=y`
     expects per-symbol CRCs (we do have them) and the `struct module` ABI would have to match
     this exact build.

**Verdict B**: impossible on juniper. The RMG payloads are 5.15-only by construction.

---

## 4. Route C — own LKM via `insmod`/`finit_module` from temp-root

### 4.1 Signature enforcement is absolute through the syscall path

From Linux v4.14.117 `kernel/module.c` (fetched; line numbers from that file):

- L276–279:
  ```c
  static bool sig_enforce = IS_ENABLED(CONFIG_MODULE_SIG_FORCE);
  #ifndef CONFIG_MODULE_SIG_FORCE
  module_param(sig_enforce, bool_enable_only, 0644);
  #endif
  ```
  With `CONFIG_MODULE_SIG_FORCE=y`, `sig_enforce` is the compile-time constant `true` and **no
  module parameter exists at all** (hence no `module.sig_enforce` in vmlinux, no
  `/sys/module/module/parameters/` on the phone).
- `load_module()` calls `err = module_sig_check(info, flags); if (err) goto free_copy;` as its
  very first step, before `elf_header_check()`.
- `module_sig_check()` (L2762): starts `err = -ENOKEY`; it only attempts verification when
  `flags == 0` **and** the file ends with the 28-byte `~Module signature appended~\n`
  (`MODULE_SIG_STRING`). It trims the trailer, then calls `mod_verify_sig(mod, &info->len)`.
  If `err == -ENOKEY && !sig_enforce` it would clear the error — dead code here.
  So: missing marker → `-ENOKEY`; non-zero syscall flags (`MODULE_INIT_IGNORE_MODVERSIONS` /
  `_VERMAGIC`) → cannot verify → `-ENOKEY`; malformed trailer or bad signature → `-ENODATA` /
  `-EKEYREJECTED`. `CONFIG_MODULE_FORCE_LOAD` is unset, so the `O_TRUNC` force path is gone too.
- `mod_verify_sig()` parses the 12-byte `struct module_signature` (id_type must be 2 = PKCS#7,
  other fields 0, `sig_len`), then calls
  `verify_pkcs7_signature(mod, modlen, mod + modlen, sig_len, NULL, VERIFYING_MODULE_SIGNATURE, NULL, NULL)`
  against the built-in `system_certificate_list`.
- The embedded certificate is `Build time autogenerated kernel key`, valid 2020-10-21 →
  2120-09-27 — generated by the kernel build from `certs/signing_key.pem`; its private key is not
  in the image.

So `insmod`/`finit_module` of any self-built module fails with `-ENOKEY` even as uid 0 with
SELinux permissive and `modules_disabled=0`.

### 4.2 Would building a module even be possible if the check were bypassed? Largely yes — with work

- **CRCs**: solved. `root/dump/Module.symvers.juniper` has all 11,459 target CRCs (see §1.3);
  values can be hardcoded in `__versions`, including `module_layout = 0x28758ded`.
- **vermagic** to embed: `4.14.117-perf+ SMP preempt mod_unload modversions aarch64`.
- **ELF requirements** (4.14, arm64, `MODVERSIONS=y`, `STRICT_MODULE_RWX`, `ARM64_MODULE_CMODEL_LARGE`,
  `ARM64_MODULE_PLTS`): ET_REL aarch64; `.modinfo` (`vermagic=…`, `license=GPL` for GPL-only
  imports, `name=`, `depends=`); `.gnu.linkonce.this_module` sized exactly `sizeof(struct module)`
  with the `name` field populated; `.text`/`.init.text`/`.exit.text`/`.data`/`.rodata`/`.init.data`;
  a `__versions` section of `struct modversion_info { unsigned long crc; char name[56]; }` for
  every undefined symbol **plus** `module_layout`.
- Loader path: `check_modinfo` (vermagic), `check_version` per symbol, `check_modstruct_version`
  (`module_layout` CRC), `layout_and_allocate`, `move_module`, `resolve_symbol` via kallsyms,
  `apply_relocate_add` with PLT generation, `do_init_module` → `mod->init`.
- **The hard gap is the ABI, not the CRCs**: CONFIG_DEBUG_INFO=y but the dump has no DWARF, and
  there is no kernel source/header tree for this build. `struct module` layout and the config-dependent
  constants for this 4.14.117-perf+ build must be reconstructed (vanilla 4.14.117 headers + this
  config + disassembly of `load_module`/`do_init_module`/`sys_delete_module`; or, better, build a
  same-SoC SM6125 4.14 tree with this `config.gz` and compare genksyms CRCs against
  `Module.symvers.juniper` — a CRC match is a very strong oracle that the header set is right).
  Modules for arm64 are built `-mcmodel=large` (`-fno-pic`), no BTI/PAC (ARMv8.0), target
  `armv8-a`; link with `ld.lld -r`.
- If a module ever loads, it has `kallsyms_lookup_name` (exported GPL) and can therefore reach
  *any* symbol, including non-exported ones (`set_memory_rw`, `sys_call_table`, `selinux_enforcing`).

### 4.3 The one plausible bypass: per-boot text patch via the exploit's own PTE window

`vsmart_kgsl_root_v3.c` already provides the primitives:

- `pte_window_open()` / `pte_window_map(window, gpu, physical)` — redirects a chosen PTE so a
  user VA maps **any physical page** RW; `mprotect` then gives user R/W.
- `patch_cred_via_pte_window()` calibrates `kaslr_slide`, `kimage_voffset`, `memstart_addr`; the
  kernel image physical address is `0x40080000 + slide + (sym − 0xffffff8008080000)` (the code
  already uses this formula to zero `selinux_enforcing`).

Bypass sketch (untested; per boot, done inside the daemon start-up path):

1. Append `~Module signature appended~\n` (28 bytes) to the `.ko` (so `module_sig_check` enters
   the `mod_verify_sig` branch).
2. Through the PTE window, overwrite the first 8 bytes of `mod_verify_sig`
   (`0xffffff8008180708 + slide`) with `mov w0, #0; ret` — bytes
   `00 00 80 52 C0 03 5F D6`. (Alternatively patch `verify_pkcs7_signature`
   (`0xffffff80081f51d8 + slide`) to `mov w0,#1; ret`… but `mod_verify_sig` is cleaner; it makes
   `module_sig_check` return 0 and set `info->sig_ok = true`.)
3. Flush the I-cache for the patched text: arm64 I/D caches are not coherent and 4.14 arm64 has no
   user cacheflush syscall. Trick: temporarily repoint an unused `sys_call_table` slot
   (`0xffffff8009202000 + slide`, writable through the same PTE window) to
   `flush_icache_range` (`0xffffff80080a67e8 + slide`, EXPORT_SYMBOL), invoke that syscall number
   with `(text_start, text_end)` from a child, then restore the slot. (`flush_icache_range` does
   the D-cache clean + I-cache invalidate for kernel VAs; the dirty lines are for the same
   physical page.)
4. `finit_module(fd, "", 0)` from the root daemon: signature check passes; vermagic, `__versions`
   CRCs (`Module.symvers.juniper`) and symbol resolution then proceed normally.
5. Optional restore of the 4 text bytes afterwards (taint is already 4612).

Residual work/risk: everything in §4.2 (first loadable `.ko` is a 2–5 day RE task), plus a
KernelSU-like module on top would have to implement its own hooks **without kprobes** (patch
`sys_call_table` entries and/or `do_execve`/`vfs_read` text using `set_memory_rw` located via
`kallsyms_lookup_name`), and would be re-patched every boot. This is a multi-week, fragile
research project that delivers nothing the userspace daemon cannot already do for su/manager.

**Auto-load at boot** is moot either way: root only exists after the exploit runs, `request_module`
(→ `modprobe_path 0xffffff8009e2e0c8`) ends in the same signature check, and the only module
directory (`/vendor/lib/modules`, ro dm-verity, `vendor_file`) holds vendor-signed `.ko`s only.

**Verdict C**: not a viable route for the controller. Keep `Module.symvers.juniper` and the
text-patch idea documented as a fallback research spike.

---

## 5. Route D — Userspace "KernelSU-like" manager on `juniper_rootd` (recommended)

### 5.1 What exists today (`root/exploit/vsmart_kgsl_root_v3.c`)

- **Daemon** (`run_root_daemon`, L1416): `setsid()`, comm `vsmart_rootd`, ignores SIGPIPE/SIGHUP,
  closes fd 3..255 except listener, forks per connection, reaps children.
- **Transport**: abstract AF_UNIX SOCK_STREAM `\0juniper_rootd`.
- **Auth** (`serve_connection`, L1306): `getsockopt(SO_PEERCRED)`; **only `peer.uid == 0 ||
  peer.uid == 2000`** is accepted (else writes `'D'`, logs `jdiag("auth denied uid=%u")`);
  accepted → writes `'A'`.
- **Request**: 4 fds via `SCM_RIGHTS` (stdin, stdout, stderr, cwd dir fd), then
  `struct jreq_header { magic=0x4a523235, version=2, argc, envc, interactive }`, then argv and envp
  vectors (u32 length + bytes, NUL-terminated). `--ping` returns
  `jresp_header { magic=0x4a523236, status, uid, euid }`.
- **Execution**: if `argv[1]` does not start with `-`, argv[1..] is space-joined into one `sh -c`
  script; otherwise `execv("/system/bin/sh", argv)` with `argv[0]="sh"`. So `juniper_root su -c CMD`
  (client strips the leading `su`, L476) arrives as `["su","-c",CMD]` → runs `sh -c CMD`. Child
  does `dup2` of the passed fds, `fchdir(cwd)`, uses the caller's `environ` (then `set_root_env()`)
  and waits; the exit status goes back in `jresp_header.status`.
- Client: `juniper_root --hex <hex>` wraps the decoded text as `su -c`; `juniper_root --ping`;
  connect retry 100×100 ms.
- Daemon context: uid 0, full caps `0x3fffffffff` (init user ns), SELinux permissive, **init's
  mount namespace**. Its cred keeps the fscrypt keyring/security blob (v3 patches the cred in
  place), so it can access `/data`.
- **Gaps for a "controller"**: all-or-nothing auth (shell uid 2000 gets root with no prompt);
  no per-app allowlist/prompt; no persistence; no logging of commands; no `su` CLI options beyond
  `-c`; no `su` on `PATH`; no manager API.

### 5.2 Reference protocols (what to copy)

- **Magisk**: `su` is an applet of the multi-call `magisk` binary; the client connects to
  `magiskd`, sends `SuRequest {target_uid, target_pid, keep_env, drop_cap, command, context, gids}`
  over a Unix socket; the daemon identifies the caller by `SO_PEERCRED` (uid/pid), looks up the
  policy (`su/db.rs`: `SELECT policy, logging, notification FROM policies WHERE uid=? AND
  (until=0 OR until>strftime('%s','now'))`), caches `get_su_info(uid)` for ~3 s, and on an unknown
  uid calls `notify_app` (runs `app_process … content call --uri content://<pkg>.provider …` to
  raise the Manager prompt). `SuPolicy` values: `QUERY=0`, `DENY=1`, `ALLOW=2`, `RESTRICT=3`;
  policy is per-uid, optional expiry (`until`), logging and notification flags, multiuser
  (owner-only / owner-managed), and stale entries are pruned. `su` options (Magisk `su.cpp`):
  `-s/--shell`, `-i/--interactive`, `-g/-G` groups, `-Z/--context`, `-t/--target PID`,
  `-d/--drop-cap`, `-m/-p/--preserve-environment`, `-M/--mount-master`, `-v/-V`, `-h`. On allow the
  daemon forks, writes an ack, `exec_root_shell(client_fd, pid, req, mnt_ns)`, and returns the exit
  code; on deny it writes the policy string. Magisk installs its applets as symlinks (`su ->
  ./magisk`, `supolicy -> ./magiskpolicy`) inside its tmp/magic-mount directory that is on `PATH`
  (on Android ≤10 this is `/sbin`).
- **KernelSU**: the allowlist lives at `/data/adb/ksu/.allowlist` (binary, magic `0x7f4b5355`,
  version 4) and is loaded into a kernel hash table; `sucompat` makes `/system/bin/su` "exist"
  for allowed uids and never for others.

### 5.3 Design for juniper (`juniper_rootd` v4)

**1) Policy engine (daemon side).**
- Store: `/data/adb/juniper/policy.json` (dir `0700 root:root`, file `0600`; `adb_data_file` label;
  SELinux permissive; the daemon's cred has the fscrypt keys). Atomic write (tmp + rename).
  Schema per uid: `policy` (`query|deny|allow|restrict`), `until` (epoch, 0 = forever), `logging`,
  `notification`, optional `note`; global: `shell_policy`, `manager_uid(s)`, `manager_pkg`.
- Request handling (`request_root(peer_uid, peer_pid, argv)`):
  - uid 0 → allow;
  - manager uid → only management verbs, never a root shell unless also allowed;
  - shell uid 2000 → configurable, default allow (matches KernelSU `allow_shell` / Magisk shell;
    needed for adb and for our own scripts);
  - system uids: follow KernelSU's `forbid_system_uid` idea — deny `uid < 2000 && uid != 1000`
    (except 0 and the shell choice above) so no system service gets root by accident;
  - any other uid (app uids 10xxx, isolated 99xxx, work-profile 11xxxx, etc.): look up the record.
    `allow` → run; `deny` → refuse; missing/`query` → **prompt**: publish the pending request
    (uid, pid, comm from `/proc/<pid>/comm`, cmd) to the manager channel, wait up to N seconds
    (e.g. 30) for an answer; allow-once / allow-forever / deny; timeout = deny; persist if
    "forever". Cache the last decision for a few seconds to coalesce bursts.
  - Log every request (ts, uid, pid, comm, argc, first bytes of cmd, decision, exit) to
    `/data/adb/juniper/logs/su.log` (append, size-capped).
- **Important boundary**: this allowlist gates *apps that have no other path to root*. An app or
  shell that can execute the exploit binary (`/data/local/tmp/juniper_root`) can obtain root
  independently of the policy. Keep the exploit binary in a root-only directory once the daemon is
  up (e.g. `/data/adb/juniper/bin/`), and keep `/data/local/tmp` out of app reach (its default
  `0771 shell:shell` already blocks untrusted_app; verify on this device). Also note uid 2000 can
  re-run the exploit if the binary stays reachable to shell — that is inherent to the exploit
  design, not to the controller.

**2) Manager channel.**
- Second abstract socket `\0juniper_manager` (same binary, separate listener served with
  `poll()` or a second process), accepting only the configured manager uid (0 and shell for
  `juniperctl` too, so policy can be administered from adb before any app exists).
- JSON line protocol: `list`, `get <uid>`, `set <uid> <policy> [--until …] [--log/--no-log]`,
  `revoke <uid>`, `pending` (and `subscribe` to stream prompt requests), `answer <id> allow|deny
  [--forever]`, `set-shell allow|deny`, `set-manager <uid>`, `logs [n]`, `status` (pid, boot_id,
  uptime, counts).
- v1 manager UI = CLI `juniperctl` (a mode of the same static multi-call binary). v2 = small
  API-29 app that binds the manager socket (`LocalSocket` with abstract namespace) or exposes a
  `ContentProvider` and is woken via `app_process … content call` like Magisk. The "allowlist /
  superuser list" screen reads `list` and answers `pending`.

**3) `su` shim (Magisk-compatible multi-call binary, static aarch64 via zig).**
- One binary, dispatched on `argv[0]`: `su`, `juniperctl`, `juniper_root`(optional). Static musl
  (no bionic dependency), ~50–100 KB.
- `su` options: `-c CMD [args]` (run `sh -c CMD`), `-s` (shell), `-i` (interactive login),
  `-g/-G GID/LIST`, `-Z CONTEXT` (accepted; with SELinux permissive it is cosmetic),
  `-t PID` (accepted; reserved), `-d` (drop caps; accepted/ignored in v1), `-m/-p`
  (preserve environment), `-M` (mount-master; accepted), `-v/-V`, `-h/--help`. With no args:
  interactive `/system/bin/sh`.
- Behaviour: open `@juniper_rootd`, send the 4 fds (stdin/stdout/stderr + cwd) and
  `["su", opts…]` — the daemon identifies the caller by `SO_PEERCRED` (the shim's real uid/pid).
  Handle reply bytes: `'A'` → wait for `jresp_header` and exit with its status; `'D'` → print
  `su: permission denied` and exit 1; `'P'` (pending prompt) → optionally print "waiting for
  approval…" when interactive, then read the final response.
- Because the daemon runs `/system/bin/sh` for the allowed caller, no setuid bit and no SELinux
  domain transition is needed (permissive).

**4) Exposing `su` on `PATH` — the `/sbin` tmpfs trick.**
- Facts: device `PATH` starts with `/sbin`; `/sbin` exists and is empty; the daemon is in init's
  mount ns whose peer group `shared:1` has zygote as a slave (`master:1`), so mounts the daemon
  makes appear in zygote and all app processes.
- On daemon start (after SELinux is off, before accepting requests):
  `mount("tmpfs", "/sbin", "tmpfs", MS_NOSUID|MS_NODEV, "mode=755")`, then write the static
  multi-call binary as `/sbin/su` (mode 0755) and symlink `/sbin/juniperctl`. Copy (not bind from
  `/data/adb`, which is 0700 root) — or bind-mount the file; a copy is simpler and ~100 KB.
- Result: `adb shell su -c id` and any app's `Runtime.exec("su")` find `/sbin/su` via PATH; the
  call lands on the daemon, SO_PEERCRED reports the *app's* uid, and the policy/prompt decides.
- Caveats:
  - The mount lives only while the daemon lives (it dies with reboot/daemon death); the
    re-exploit path restores it every boot. Do not unmount `/sbin` on daemon exit (process is
    killed → mount stays until reboot, harmless).
  - SELinux permissive hides labeling issues; if SELinux were ever enforcing, the tmpfs file
    would need a `system_file`/`su_exec` xattr (setxattr `security.selinux`) and a policy.
  - `/sbin` in init's namespace is used by init itself; it is empty today, so shadowing it is
    safe (Magisk did the same on Android ≤10).
- **Fallback for callers that hard-code `/system/bin/su`** (e.g. some root apps): only possible
  by synthesizing the path. Options: overlayfs on `/system/bin` (`CONFIG_OVERLAY_FS=y`; lowerdir
  `/system/bin`, upperdir/workdir on tmpfs or `/data`, add `su` in upper). It propagates to apps
  the same way; must be tested for side effects (overlay on a dm-verity lower is fine; permissive
  SELinux). A tmpfs mirror of `/system/bin` is the cruder alternative. Recommend deferring until a
  concrete app requires it; `/sbin/su` covers PATH-based `su`.
- Also note that `/system/bin/su` currently does not exist, so nothing conflicts; apps that probe
  `which su` / `su --version` will find `/sbin/su`.

**5) Semi-permanence hookup.**
- After each successful exploit, before/at daemon start: `mkdir -p /data/adb/juniper/{logs,bin}`,
  write defaults if absent, mount `/sbin` tmpfs + install shim, start the manager listener, load
  policy, write `status` (`boot_id` from `/proc/sys/kernel/random/boot_id`, pid, timestamp).
- The per-boot re-exploit (app/BootReceiver or whatever the other half lands on) must run before
  the user needs root; the controller adds no new persistence requirement beyond that.

**6) What this cannot do (vs KernelSU/Magisk)** — be explicit in any UI/docs:
- No kernel-level enforcement: any root process (or anything that can run the exploit) can edit
  `/data/adb/juniper/policy.json`, kill the daemon, or bypass the policy.
- No `sucompat`: cannot make `/system/bin/su` exist only for allowed uids; if `/sbin/su` is on
  PATH, every app sees the file (denied ones get "permission denied").
- No per-call mount namespace isolation / mounting modules / fs hiding / process hiding; no
  SELinux domain switch (`-Z` is cosmetic under permissive); no per-app capability profiles in v1
  (could be added: the daemon child can `setgroups`/`setgid`/`capset`/`prctl(PR_SET_KEEPCAPS)` or
  simply keep full root for `allow`).
- "RESTRICT" policy can only mean "run with reduced env / no LOGIN env" in v1.

---

## 6. Vsmart Joy 4 kernel source availability

- GitHub org **`vsmart-src`**: 13 repos, all forks, last updated 2020-07-16 — `joy-1`
  (branch `joy-1_1.x`), `joy-1-Plus`, `active-1`, `active-1-Plus`, `aquaris-C`, `aquaris-X2`,
  `aquaris-X2-Pro`, plus `wlan_module_qcom_vsmart`, `qca-wifi-host-cmn_vsmart`, `fw-api_vsmart`,
  `qca-wifi-host-cmn`, `fw-api`, `wlan_module_qcom`. **No Joy 4 / juniper / SM6125 repo.**
- `gh search repos "vsmart juniper"` → only `Ignat-hi/vsmart-juniper-unlock` (ours) and
  `THE-Neutron/vsmart_juniper_dump` — the latter is a firmware dump (branch
  `juniper_open-user-10-QKQ1.200603.001-V441A_OPN_U_A3_201022-release-keys`), not source.
- `gh search repos "vsmart kernel"` → `thinhx2/msm-4.9` "Vsmart kernel leaked source": branches
  are VSM_V320/V330 (QM215), V420 (SDM450), V430 (SDM632, SailfishOS), 2018 platforms, kernel
  4.9 — **not SM6125**, not usable.
- Public web: no Vingroup/VinSmart juniper GPL kernel release found (Vsmart wound down May 2021).
- **Post-unlock base**: `LineageOS/android_kernel_xiaomi_sm6125` (SM6125 "trinket" family, 4.14;
  branches `lineage-17.1` … `lineage-24.0`, actively maintained) or the CodeAurora `msm-4.14`
  trinket baseline, configured from `root/device/config.gz` and validated against
  `vmlinux.elf` symbols and `Module.symvers.juniper` CRCs. Vsmart-specific drivers would need
  porting, but this is the realistic path for a KernelSU-family integration after unlock.

---

## 7. Recommended architecture and next steps

1. **Now (locked bootloader): build the userspace controller v1 (Route D)** on top of
   `vsmart_kgsl_root_v3.c` — this is the "KernelSU-like head controller" that is actually
   achievable today:
   - daemon: policy store + prompt cache + manager socket + logging;
   - `serve_connection`: replace `peer.uid == 0 || peer.uid == 2000` with `policy_check(uid, pid)`;
   - multi-call static aarch64 binary `su` / `juniperctl` (Magisk-compatible `su` flags);
   - on daemon start: `/data/adb/juniper` init, `/sbin` tmpfs mount + shim install.
   Effort: a few hundred lines of C in the daemon + ~200–300 lines for the shim/ctl; no new
   exploit work. Test: `adb shell su -c id` → uid=0 via the shim (not the old direct client);
   prompt flow via an installed test app uid; deny path; reboot → re-exploit → mount restored.
2. **Semi-permanence**: pair the daemon's start-up hook with the auto-reinstall half of the
   project (app/BootReceiver re-runs the exploit after boot); the controller's whole state lives
   in `/data/adb/juniper` and is re-applied on every daemon start.
3. **Optional research spike (days, off the critical path)**: (a) verify the `mod_verify_sig`
   text-patch + marker + `flush_icache_range` syscall-slot trick with a minimal test `.ko`;
   (b) reconstruct a 4.14.117-perf+ header set validated by genksyms CRC equality against
   `Module.symvers.juniper`. Only pursue if kernel-level hiding/sucompat is later required while
   still locked.
4. **After bootloader unlock**: obtain/port a 4.14 SM6125 tree (LineageOS 17.1/18.1 sm6125 base +
   juniper config), integrate KernelSU-Next / BakaSU / SukiSU-Nova manual hooks (kprobes are off
   in this config) or KernelSU 0.9.5 manual hooks, rebuild `boot.img`, and use that fork's
   Manager app as the head controller; keep the userspace controller as a fallback.

---

## 8. Artifacts, corrections, open items

- Artifact: `C:\Users\Ignat\Downloads\Experiment\vsmart\root\dump\Module.symvers.juniper` —
  11,459 exact CRCs regenerated from the export table via `.rela.dyn` + kcrctab (unique names;
  6636 `EXPORT_SYMBOL` + 4823 `EXPORT_SYMBOL_GPL`; 1 zero CRC `gsi_write_channel_scratch`).
  Usable as a fake `Module.symvers` for modpost. Replaces the failed run of RMG's GKI-only
  `extract_target_symvers.py` (12-byte assumption).
- Corrections to earlier round-2 notes: `CONFIG_MODULE_SIG_FORCE=y` (not merely `MODULE_SIG=y`),
  `# CONFIG_KPROBES is not set` (confirmed in config + symbols), `modules_disabled=0` (confirmed),
  no juniper kernel source publicly, KernelSU LKM late-load impossible here.
- Open (not verified): `/proc/kallsyms` under full-cap root; the text-patch bypass is a design
  only; exact `struct module` size for this build; phone disconnected at last check.
- Mid-task note: the phone (serial BKG00129482) dropped off adb during the final probe batch, so
  the last PATH/mount probe from an earlier check is quoted (no device state was changed).

## Sources

Local: `root/device/config.gz`; `root/dump/vmlinux.elf`, `root/dump/Module.symvers.juniper`;
`root/exploit/vsmart_kgsl_root_v3.c`; `root/dump/dump_config.txt`; `debug_state.md`;
`agents_out/r2_10_rmg_app.md`, `r2_11_rmg_payloads.md`, `r2_20_kernel_ida.md`,
`r2_50_integration_digest.md`; `refs/Root-My-Galaxy-Payloads/kernelsu/README.md`,
`tools/extract_target_symvers.py`, `patches/KernelSU-v3.3.1-samsung-kdp-rkp-defex-ashmem.patch`.

Web (fetched 2026-12-20): kernelsu.org "How to integrate KernelSU for non-GKI" and installation
guide; kernelsu-next.github.io non-GKI page; github.com/SukiSU-Nova/SukiSU-Nova;
github.com/Baka-SU/BakaSU; github.com/tiann/KernelSU (`kernel/policy/allowlist.c`,
`kernel/feature/sucompat.c`, `uapi/supercall.h`, `userspace/ksud/src/late_load.rs`);
github.com/topjohnwu/Magisk (`native/src/core/su/su.cpp`, `su/daemon.rs`, `su/connect.rs`,
`su/db.rs`, `app/.../su/SuPolicy.kt`, `native/src/init/mount.cpp`, `native/src/core/applets.cpp`,
`native/src/core/module.rs`); gregkh/linux v4.14.117 `kernel/module.c`, `kernel/module_signing.c`;
GitHub API: vsmart-src org repos, thinhx2/msm-4.9, THE-Neutron/vsmart_juniper_dump,
LineageOS/android_kernel_xiaomi_sm6125, Baka-SU/BakaSU, SukiSU-Nova/SukiSU-Nova.
