# r2_20 — IDA reverse engineering of the dumped phone kernels (A3 vs A5)

Date: 2026-12-20. Scope: static RE with IDA Pro 9.5 (MCP `idalib` workers) of the two dumped
kernels and their raw twins, cross-checked against `root\exploit\vsmart_kgsl_root_v3.c` and
`root\exploit\v3_run.log`. No phone/adb access, nothing committed, no files modified outside
this report.

IDA instances used (all `set_current=false`, other agents' databases left untouched):

| instance_id | file | what |
|---|---|---|
| `be5244fa3e98` | `root\dump\vmlinux.elf` | A3 build (38,261,930 B) |
| `44ec3dc36386` | `root\firmware\vmlinux_a5.elf` | **A5 build — the phone's kernel** (38,262,185 B) |

Both were closed at the end (`close_database`, `final_lease=true`); opening them created the
IDB caches `root\dump\vmlinux.elf.i64` (~338 MB) and `root\firmware\vmlinux_a5.elf.i64`
(~339 MB) — delete if disk space is needed.

---

## 0. TL;DR

* **The phone runs A5** (`V441E_RUS_U_A5_201208`, `root\firmware\boot.img` →
  `boot_kernel.bin` → `boot_kernel.raw` → `vmlinux_a5.elf`). `root\dump\vmlinux.elf` /
  `kernel.raw` / `kernel.bin` are the **A3** open build (`V441A_OPN_U_A3_201022`) and are *not*
  byte-equal to A5 (different build, 46,927 symbols shifted).
* Both kernels are **Linux 4.14.117-perf+**, aarch64, clang 8.0.12, same config
  (IKCONFIG blobs identical, sha256 `d3118ee9…`).
* Link-time `_text` = `0xffffff8008080000` in both; Image raw offset 0 = `_text` (first bytes
  `MZ` = EFI stub header). `text_offset=0x80000` is the load offset from RAM start → physical
  `_text` = `0x40080000`. Entry `0xffffff8009a00538`.
* IDA: imagebase `0xffffff8008080000`; **A3 56,303 funcs / 181,015 names**; **A5 56,340 funcs /
  181,050 names**; `.symtab` 111,392 (A3) / 111,397 (A5) entries, 57,418 / 57,423 FUNC, 53,974
  OBJECT. Every name the exploit needs resolves.
* **All hard-coded exploit constants match A5.** The only A3-vs-A5 difference among them is
  `kimage_voffset` / `memstart_addr` (A5 `…097dc0a8` / `…097dc098`, A3 `…097dbf48` /
  `…097dbf38`, delta **0x160**); the exploit's values are the A5 ones.
* Cred layout and task_struct offsets in the exploit are confirmed from IDA
  (`commit_creds`, `prepare_kernel_cred`, `sched_fork`, `__set_task_comm`, `.rela.dyn`).
* KGSL: `kgsl_ioctl_helper` dispatches `kgsl_ioctl_funcs[nr]` (nr = low 8 bits of cmd, 16-byte
  rows, fn at +8, size in bits 16..29); all 8 ioctl numbers/sizes/directions and all struct
  sizes used by the exploit match the handler table.
* Live boot in `v3_run.log` had **virtual KASLR slide 0** (`sched_class == fair_sched_class`
  link VA) and `memstart_addr=0x40000000`, giving `kimage_voffset=0xffffff7fc8000000`
  (= `0xffffff8008080000 − 0x40080000`) — consistent with the kernel reading no
  `/chosen/kaslr-seed`. See §8 for the caveat in the exploit's `image_phys = 0x40080000 + slide`.

---

## 1. Identification of the dump files

### 1.1 Hashes / sizes

| file | size | md5 | sha256 | meaning |
|---|---|---|---|---|
| `root\dump\vmlinux.elf` | 38,261,930 | `2bd314f0e7d7350c0f30157207b95d0e` | `92763f03f4c555aae714232676b4afbb2fb2682828ac89739f68cde9bee232cf` | ELF reconstructed from A3 Image |
| `root\firmware\vmlinux_a5.elf` | 38,262,185 | `cd183d5df3d7a6e25b326df25de95f48` | `db9623d0f9d3e9be141131762e8709135301466019e9cf0c3bea778adce37903` | ELF reconstructed from A5 Image |
| `root\dump\kernel.raw` | 32,981,504 | `8b67f59be0bce0923a616324e97b5581` | `6b80e645c069f73e2b49596cc99c9cc4651f50ebbe564958cc2c2b33a0ca399c` | A3 ARM64 **Image** (not a memory dump) |
| `root\dump\kernel.bin` | 11,396,501 | `945bd2ec15e78d098a61de433047e70a` | `bf69719df57240e9a7b932e330ea3710588fb733e0acaa2ef2e9b3b962333588` | gzip(`kernel.raw`) — decompresses bit-exact |
| `root\firmware\boot_kernel.raw` | 32,981,504 | `7297b3190e56914fa007b623d53a2b92` | `e1eb1fccbf3b06649cfda8ffbaa46fb8d80a533a8a39b830984ae397120731ea` | A5 ARM64 **Image** |
| `root\firmware\boot_kernel.bin` | 11,394,799 | `525691d0652e3148804cdcca5475ccc2` | `d5c73d254f0236f21d81117724fe5533738f1c1d76d4c881621b10c018ca8767` | gzip(`boot_kernel.raw`); byte-identical to the kernel payload inside `boot.img` (offset 4096) |
| `root\firmware\boot.img` | 67,108,864 | `9d7260b09434b013b8a4f919559131c6` | `0b8dd5aae0ae76c7ac8736cec0c6b6ad654b5cfec76b7f49887f1fc116c61ea6` | Android boot image v2 (header id `4d06b5b2…`) |
| `root\dump\dump_config.txt` | 156,165 | `e344a37114e7316c0a592267873b3554` | `d3118ee9c8f5a6a0fb4590f14a863beb485b9afeea2d17eb3d4d00a15b7160b4` | IKCONFIG text |
| `root\dump\device_config.txt` | 156,165 | `e344a37114e7316c0a592267873b3554` | `d3118ee9c8f5a6a0fb4590f14a863beb485b9afeea2d17eb3d4d00a15b7160b4` | identical copy of `dump_config.txt` |

Verdicts:

* `vmlinux.elf` and `vmlinux_a5.elf` are **different builds**, not two copies of one kernel
  (sizes differ, symtab/strtab sizes differ; kernel versions below).
* `kernel.raw` / `boot_kernel.raw` are **not memory dumps** — they are the ARM64 `Image`
  payloads. `kernel.bin` / `boot_kernel.bin` are gzip of them (Android `Image.gz`).
* The config blob embedded in both raw Images (IKCFG_ST at `0x118c940`, IKCFG_ED at `0x11951ef`,
  156,165 B decompressed, sha256 `d3118ee9…`) is **identical to `dump_config.txt` and
  `device_config.txt`** — the A3 and A5 configs are the same.

### 1.2 Version strings (found in the raw Images)

* A3, `root\dump\kernel.raw` @ `0x118000f`:
  `Linux version 4.14.117-perf+ (vsmart@VSM-BUILD-SVR23) (clang version 8.0.12 for Android NDK) #1 SMP PREEMPT Wed Oct 21 21:00:51 +07 2020`
* A5, `root\firmware\boot_kernel.raw` @ `0x118000f`:
  `Linux version 4.14.117-perf+ (vsmart@vsm-build-svr09-pp) (clang version 8.0.12 for Android NDK) #1 SMP PREEMPT Tue Dec 8 18:34:52 +07 2020`

Phone ground truth (`agents_out\25_phone_facts.md`, `device_tree_extracted\hardware\proc_version.txt`,
`root\exploit\v3_run.log`): the phone reports the **A5** string (`vsm-build-svr09-pp`,
Dec 8 2020). Therefore **`vmlinux_a5.elf` is the phone-accurate kernel**; `root\dump\*` is A3.

### 1.3 ARM64 Image header (both raw Images)

| field | value |
|---|---|
| code0 / code1 @0x00 | `0x91005a4d` / `0x1465ffff` (`4d 5a 00 91 ff ff 65 14` = "MZ…", EFI stub) |
| text_offset @0x08 | `0x80000` (load offset from RAM start) |
| image_size @0x10 | `0x28b4000` (spans `_text`..`_end` ≈ `0xffffff800a934000`, includes .bss) |
| flags @0x18 | `0xa` (4K pages, little-endian) |
| magic @0x38 | `ARMd` |

The raw file itself is 0x1f74200 bytes (initialised part only; ELF `.kernel` + `.kernel2`).

### 1.4 ELF layout (both ELFs; section headers at file off 64)

| sec | VA | file off | size |
|---|---|---|---|
| `.kernel` | `0xffffff8008080000` | `0x240` | `0x1a5b418` (== raw[0:0x1a5b418], starts `4d 5a 00 91 …`) |
| `.kernel2` | `0xffffff8009d2e930` | `0x1a5b658` | `0x2c58d0` |
| `.bss` (NOBITS) | `0xffffff8009ff4200` | — | `0x1000000` |
| `.symtab` | — | `0x1d20f28` | `0x28cb00` (A3) / `0x28cb78` (A5) |
| `.strtab` | — | `0x1fada28` (A3) / `0x1fadaa0` (A5) | `0x27c487` / `0x27c50e` |
| `.shstrtab` | — | `0x2229eaf` (A3) / `0x2229fae` (A5) | `0x3b` |
| `.rela.dyn` | — | `0x2229eea` (A3) / `0x2229fe9` (A5) | `0x253518` = 101,601 × `R_AARCH64_RELATIVE` (type 1027) |

`e_type=2`, `e_machine=183`, `e_entry=0xffffff8009a00538`, 3 PT_LOAD, phoff 38261762 (A3) /
38262017 (A5). Note: ELF content is the **unrelocated** image (pointer slots are 0 in the
sections; the real pointer values live as addends in `.rela.dyn`). Raw offset = VA − `_text`
(0xffffff8008080000) — use that, not the ELF file offset, when reading `.kernel2` addresses.

### 1.5 `boot.img` (v2)

* magic `ANDROID!`, header_version 2, page_size 4096, os_version `0x1400014c` (Android 10),
  header id `4d06b5b279dcdfd50dfb249fc2bcc07803428a60000000000000000000000000`.
* kernel_size `11394799`, kernel payload at file offset 4096 (== `boot_kernel.bin`),
  kernel_addr field `0x8000` (legacy, unused), ramdisk_size `809598`, ramdisk_addr `0x1000000`,
  second_addr `0xf00000`, tags_addr `0x100`.
* cmdline: `console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0
  androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000
  msm_rtb.filter=0x237 service_locator.enable=1 swiotlb=1 earlycon=msm_geni_serial,0x4a90000
  loop.max_part=7 cgroup.memory=nokmem,nosocket buildvariant=user` (no `nokaslr`).
* ramdisk at file offset 11,399,168, gzip → 1,894,400 B newc cpio with only 9 entries:
  `adb_ga.prop`, `fstab.qcom`, `init` (1,887,216 B), and empty dirs (`apex`, `debug_ramdisk`,
  `dev`, `mnt`, `proc`, `sys`). No `init.rc` and no sysctl settings in the ramdisk.

---

## 2. IDA sessions and symbol coverage

| | A3 `root\dump\vmlinux.elf` | A5 `root\firmware\vmlinux_a5.elf` |
|---|---|---|
| instance_id | `be5244fa3e98` | `44ec3dc36386` |
| imagebase | `0xffffff8008080000` | `0xffffff8008080000` |
| auto-analysis | `auto_is_ok=True` | `auto_is_ok=True` |
| functions | **56,303** | **56,340** |
| IDA names | 181,015 | 181,050 |
| `.symtab` entries (all named) | 111,392 | 111,397 |
| symtab FUNC / OBJECT | 57,418 / 53,974 | 57,423 / 53,974 |
| global / weak symbols | 27,541 / 198 | 27,541 / 198 |

Segments (identical both): `.kernel 0xffffff8008080000–0xffffff8009adb418`,
`.kernel2 0xffffff8009d2e930–0xffffff8009ff4200`, `.bss 0xffffff8009ff4200–0xffffff800aff4200`,
`abs 0xffffff800aff4200–0xffffff800aff4208`.

**Do the symbols include everything needed? Yes.** Every kernel name the exploit's offsets
derive from, and every KGSL handler, resolves in both IDAs (`idc.get_name_ea_simple`), e.g.
`_text`, `kimage_voffset`, `memstart_addr`, `selinux_enforcing`, `init_cred`, `init_task`,
`prepare_kernel_cred`, `commit_creds`, `root_user`, `init_user_ns`, `init_groups`, `udp_prot`,
`fair_sched_class`, `kallsyms_lookup_name`, `kgsl_ioctl*`. (`_stext` is present in `.symtab` at
`0xffffff8008081000` in both, but IDA did not import a name for it — lookup returns MISSING; it
is not used by the exploit.)

A3 vs A5 symbol drift: 46,927 symbols have different values. Of 56,365 common FUNC symbols,
36,930 are identical; the rest are mostly whole-function size deltas (e.g. +8520 ×5250,
+4424 ×3099, −3768 ×2314, +328 ×1794, +16712 ×1787, +4216 ×1703, −3976 ×1183, +120 ×859,
+12616 ×716, +16640 ×447, +20736 ×101). Unique to A3: 7 names (six `e843419@…` + one
`smblib_init.__key.227`); unique to A5: 12 (eleven `e843419@…` + `smblib_init.__key.233`).

---

## 3. Symbol / offset map (VA, link-time; A3 vs A5)

All values identical in A3 and A5 unless a column is filled in.

| symbol | A3 | A5 (phone) |
|---|---|---|
| `_text` | `0xffffff8008080000` | same |
| `_stext` | `0xffffff8008081000` (symtab) | same |
| `_etext` | `0xffffff800aff4200` | same |
| `__start_rodata` / `__end_rodata` | `0xffffff8009200000` / `0xffffff8009861000` | same |
| **`kimage_voffset`** | **`0xffffff80097dbf48`** | **`0xffffff80097dc0a8`** |
| **`memstart_addr`** | **`0xffffff80097dbf38`** | **`0xffffff80097dc098`** |
| `selinux_enforcing` (.bss) | `0xffffff800a92c000` | same |
| `selinux_enabled` | `0xffffff8009e74700` | same |
| `init_cred` | `0xffffff8009e2db00` | same |
| `init_task` | `0xffffff8009e1c800` | same |
| `prepare_kernel_cred` | `0xffffff80080e55c8` | same |
| `commit_creds` | `0xffffff80080e5290` | same |
| `override_creds` / `revert_creds` | `0xffffff80080e5518` / `0xffffff80080e5548` | same |
| `init_user_ns` | `0xffffff8009e2c3f8` | same |
| `init_groups` | `0xffffff8009e2daf8` | same |
| `root_user` | `0xffffff8009e2c5b0` | same |
| `udp_prot` | `0xffffff8009f9c978` | same |
| `fair_sched_class` | `0xffffff8009209a00` | same |
| `cred_jar` | `0xffffff8009ff9b00` | same |
| `init_nsproxy` | `0xffffff8009e2d990` | same |
| `init_fs` / `init_mm` / `init_pid_ns` | `0xffffff8009e56f60` / `0xffffff8009e50638` / `0xffffff8009e2cff8` | same |
| `kallsyms_lookup_name` (exported, `__ksymtab` @ `0xffffff800980d958`) | `0xffffff8008180818` | same |
| `kallsyms_open` / `kallsyms_operations` / `kallsyms_op` | `0xffffff80081811a0` / `0xffffff800920c630` / `0xffffff800920c720` | same |
| `kptr_restrict` | `0xffffff8009e1c320` | same |
| `dmesg_restrict` | `0xffffff8009ffe530` | same |
| `modules_disabled` | `0xffffff800a0244c8` | same |
| `modprobe_path` | `0xffffff8009e2e0c8` | same |
| `core_pattern` | `0xffffff8009e5a010` | same |
| `poweroff_cmd` / `pm_power_off` | `0xffffff8009e2dbd8` / `0xffffff8009ff80b0` | same |
| `__set_task_comm` / `__get_task_comm` | `0xffffff8008283768` / `0xffffff8008283710` | same |
| `stext` / `__primary_switched` | `0xffffff8009a00000` / `0xffffff8009a00190` | same |
| `__primary_switch` / `__relocate_kernel` / `__enable_mmu` | `0xffffff800913a2a8` / `0xffffff800913a260` / `0xffffff800913a1e8` | same |
| `kaslr_early_init` | `0xffffff8009a073d8` | same |
| `memstart_offset_seed` | `0xffffff8009abc3ac` | same |
| `kaslr_imem_addr` | `0xffffff800a8f9ed0` | same |

Static content notes (A5): `kimage_voffset` is 0 and `memstart_addr` is `-1`
(`0xffffffffffffffff`) in the unrelocated Image; both are written at boot (§8).
`selinux_enforcing` lives in `.bss` (zero-filled at boot, valid fixed offset
`selinux_enforcing - _text = 0x28ac000`).

`init_cred` static contents (ELF `.kernel2`, file off `0x1b5a828`, identical in raw Image):

| off | value | meaning |
|---|---|---|
| 0x00 | `0x0000000000000004` | usage=4, uid=0 |
| 0x08–0x20 | 0 | gid, suid, sgid, euid, egid, fsuid, fsgid, securebits |
| 0x28 | 0 | cap_inheritable |
| 0x30 / 0x38 / 0x40 | `0x0000003fffffffff` | cap_permitted / cap_effective / cap_bset |
| 0x48–0x78 | 0 | cap_ambient, jit_keyring, session/process/thread keyring, rka, security |
| 0x80 | reloc → `0xffffff8009e2c5b0` (`root_user`) | `user` |
| 0x88 | reloc → `0xffffff8009e2c3f8` (`init_user_ns`) | `user_ns` |
| 0x90 | reloc → `0xffffff8009e2daf8` (`init_groups`) | `group_info` |
| 0x98 / 0xa0 | 0 | `rcu` |

(The three pointers are `.rela.dyn` R_AARCH64_RELATIVE addends at `init_cred+0x80/0x88/0x90`,
verified directly. Size `0xa8` = 168, from `memcpy(..., 168)` in `prepare_kernel_cred`.)

---

## 4. Cred and task_struct layout — IDA evidence

### 4.1 `commit_creds` @ `0xffffff80080e5290` (A5 decompile excerpts)

```
StatusReg = _ReadStatusReg(SP_EL0);                   // current = SP_EL0 (THREAD_INFO_IN_TASK)
_X21 = *(_QWORD *)(StatusReg + 2064);                 // 0x810 = current->real_cred
if ( *(_QWORD *)(StatusReg + 2072) != _X21 ) __break; // 0x818 = current->cred
... compares cred fields at +0x14/+0x18/+0x1c/+0x20 (euid/egid/fsuid/fsgid), +0x30 (cap_permitted),
    +0x80 (user), +0x88 (user_ns) ...
atomic_store(_X20, StatusReg + 2064);                 // real_cred = new
atomic_store(_X20, StatusReg + 2072);                 // cred = new
call_rcu(_X21 + 152, put_cred_rcu);                   // +0x98 = cred->rcu
```

`0x810`/`0x818` and `+0x98` (rcu) confirmed. `prepare_kernel_cred` @ `0xffffff80080e55c8`:
`kmem_cache_alloc(cred_jar, 20971712)`, source `current->real_cred` (`*(a1+2064)`) or
`&init_cred`; `_memcpy(new, old, 168)`; `security_prepare_creds(new, old, …)`; zeroes
`+0x58..+0x70` and `+0x78`; sets byte `+0x50 = 1`; refs `user`/`group_info`.

### 4.2 `init_task` relocations (`.rela.dyn`, type 1027)

| r_offset | addend |
|---|---|
| `init_task+0x810` | `0xffffff8009e2db00` (`init_cred`) — real_cred |
| `init_task+0x818` | `0xffffff8009e2db00` (`init_cred`) — cred |
| `init_task+0x568` | `0xffffff8009e1cd68` (self: tasks list) |
| `init_task+0x688` | `0xffffff8009e1ce88` (self: children) |
| `init_task+0x718` | `0xffffff8009e1cf18` (self: thread_group) |

`init_task+0x820` bytes = `73 77 61 70 70 65 72 00` = `"swapper"` → comm = 0x820.
`sched_fork` @ `0xffffff80080f31b4`: `STR X8, [X19,#0xB8]` with `X8 = fair_sched_class`
(`ADRP … fair_sched_class` at `0x80f3198`) → `sched_class = 0xb8`.

Exploit offsets vs IDA:

| exploit define | value | evidence |
|---|---|---|
| `TASKS_OFFSET` | 0x568 | init_task reloc |
| `CHILDREN_OFFSET` | 0x688 | init_task reloc |
| `THREAD_GROUP_OFFSET` | 0x718 | init_task reloc |
| `REAL_CRED_OFFSET` / `CRED_OFFSET` | 0x810 | commit_creds (+2064), init_task reloc |
| `SUBJECTIVE_CRED_OFFSET` | 0x818 | commit_creds (+2072), init_task reloc |
| `COMM_OFFSET` | 0x820 | `__set_task_comm` strlcpy to `a1+2080`; "swapper" |
| `SCHED_CLASS_OFFSET` | 0xb8 | sched_fork `STR X8,[X19,#0xB8]`; live match in v3_run.log |
| `ADDR_LIMIT_OFFSET` | 0x40 | live match (task addr_limit == `USER_DS` 0x7fffffffff in v3_run.log) |

Cred offsets in the exploit (0x00 uid/usage, 0x08 gid/suid, 0x10 sgid/euid, 0x18 egid/fsuid,
0x20 fsgid/securebits, 0x28 cap_inh, 0x30 cap_perm, 0x38 cap_eff, 0x40 cap_bset, 0x48 cap_amb,
0x58 session_keyring, 0x78 security, `CRED_FULL_CAPS 0x3fffffffff`) all match the IDA evidence
above (usage@0, caps@0x28..0x48, session_keyring@0x58) and `init_cred`'s cap mask.

---

## 5. KGSL driver map (A5; values identical in A3)

### 5.1 Objects and fops

| symbol | VA |
|---|---|
| `kgsl_driver` | `0xffffff8009ed4208` |
| `kgsl_fops` (file_operations) | `0xffffff800928f660` |
| `kgsl_gpumem_vm_ops` | `0xffffff800928f750` |
| `kgsl_ioctl_funcs` | `0xffffff800928fb80` |
| `kgsl_compat_ioctl_funcs` | `0xffffff8009291050` |

`kgsl_fops` relocations: `+0x10 kgsl_read 0xffffff800877b038`; `+0x48 kgsl_ioctl
0xffffff8008785910`; `+0x50 kgsl_compat_ioctl 0xffffff80087a09f0`; `+0x58 kgsl_mmap
0xffffff800877b090`; `+0x60 kgsl_open 0xffffff800877b370`; `+0x70 kgsl_release
0xffffff800877b728`; `+0x98 kgsl_get_unmapped_area 0xffffff800877ba40`.
`kgsl_gpumem_vm_ops`: `+0x00 vm_open 0xffffff800877bfa0`; `+0x08 vm_close 0xffffff800877bff0`;
`+0x20 vm_fault 0xffffff800877c030`.

### 5.2 ioctl dispatch

* `kgsl_ioctl` @ `0xffffff8008785910`: `kgsl_ioctl_helper(fd_file, cmd, arg, kgsl_ioctl_funcs,
  0x56)`; on −515 falls back to the device's own ops at `*(dev+1064)+192/+200`.
* `kgsl_ioctl_helper` @ `0xffffff80087857c0` (decompile excerpt):

```
if ( (unsigned __int8)a2 >= a5 ) return -515;          // nr = cmd & 0xff; max 0x56 entries
v6 = a4 + 16LL * (unsigned __int8)a2;                  // 16-byte rows: {u32 cmd; u32 pad; fn}
v9 = *(fn **)(v6 + 8); if (!v9) return -515;
v12 = HIWORD(*(_DWORD *)v10) & 0x3FFF;                 // size = (cmd >> 16) & 0x3fff
if (v12 < 0x81) { kgsl_ioctl_copy_in(); v7(...); kgsl_ioctl_copy_out(); }
else return -22;                                       // >128-byte payloads rejected
```

* Table pointers are 0 in the file and resolved via `.rela.dyn` R_AARCH64_RELATIVE (unsigned
  addends). Index = low byte of cmd. Relevant entries (nr, cmd, size, dir, handler):

| nr | cmd | size | dir | handler |
|---|---|---|---|---|
| 0x02 | `0xc0180902` | 0x18 | 3 | `kgsl_ioctl_device_getproperty` `0xffffff8008774438` |
| 0x07 | `0x400c0907` | 0x0c | 1 | `kgsl_ioctl_device_waittimestamp_ctxtid` `0xffffff8008774ae0` |
| 0x10 | `0xc0200910` | 0x20 | 3 | `kgsl_ioctl_rb_issueibcmds` `0xffffff8008774e08` |
| **0x13** | **`0xc0080913`** | **0x08** | 3 | **`kgsl_ioctl_drawctxt_create` `0xffffff80087758a0`** |
| **0x14** | **`0x40040914`** | **0x04** | 1 | **`kgsl_ioctl_drawctxt_destroy` `0xffffff80087759e0`** |
| **0x15** | **`0xc0300915`** | **0x30** | 3 | **`kgsl_ioctl_map_user_mem` `0xffffff8008777018`** |
| **0x16** | **`0xc00c0916`** | **0x0c** | 3 | **`kgsl_ioctl_cmdstream_readtimestamp_ctxtid` `0xffffff8008775678`** |
| 0x17 | `0x40180917` | 0x18 | 1 | `kgsl_ioctl_cmdstream_freememontimestamp_ctxtid` `0xffffff8008776328` |
| 0x20 | `0xc0180920` | 0x18 | 3 | `kgsl_ioctl_map_user_mem` (second, smaller struct) `0xffffff8008777018` |
| 0x21 | — | — | — | `kgsl_ioctl_sharedmem_free` `0xffffff8008775ce8` |
| 0x24 | — | — | — | `kgsl_ioctl_sharedmem_flush_cache` `0xffffff8008777938` |
| 0x2f | — | — | — | `kgsl_ioctl_gpumem_alloc` `0xffffff80087780a8` |
| 0x32 | — | — | — | `kgsl_ioctl_device_setproperty` `0xffffff8008774a90` |
| 0x33 | — | — | — | `kgsl_ioctl_timestamp_event` `0xffffff8008779f38` |
| 0x34 | — | — | — | `kgsl_ioctl_gpumem_alloc_id` `0xffffff8008778130` |
| 0x35 | — | — | — | `kgsl_ioctl_gpumem_free_id` `0xffffff8008775d50` |
| 0x36 | — | — | — | `kgsl_ioctl_gpumem_get_info` `0xffffff8008778218` |
| 0x37 | — | — | — | `kgsl_ioctl_gpumem_sync_cache` `0xffffff80087774d0` |
| 0x3c | — | — | — | `kgsl_ioctl_gpumem_sync_cache_bulk` `0xffffff80087776c8` |
| 0x3d | — | — | — | `kgsl_ioctl_submit_commands` `0xffffff8008775070` |
| 0x40/41/42/43 | — | — | — | syncsource create/destroy/create_fence/signal_fence `0xffffff800879fe30` / `0xffffff80087a0040` / `0xffffff80087a0150` / `0xffffff80087a0388` |
| **0x45** | **`0xc0300945`** | **0x30** | 3 | **`kgsl_ioctl_gpuobj_alloc` `0xffffff8008777ec0`** |
| **0x46** | **`0x40200946`** | **0x20** | 1 | **`kgsl_ioctl_gpuobj_free` `0xffffff8008775db8`** |
| **0x47** | **`0xc0300947`** | **0x30** | 3 | **`kgsl_ioctl_gpuobj_info` `0xffffff8008779d48`** |
| 0x48 | — | — | — | `kgsl_ioctl_gpuobj_import` `0xffffff8008776680` |
| 0x49 | — | — | — | `kgsl_ioctl_gpuobj_sync` `0xffffff80087779a8` |
| **0x4a** | **`0xc040094a`** | **0x40** | 3 | **`kgsl_ioctl_gpu_command` `0xffffff8008775368`** |
| 0x4c | — | — | — | `kgsl_ioctl_gpuobj_set_info` `0xffffff8008779e38` |
| 0x50–0x55 | — | — | — | sparse phys/virt alloc/free/bind/gpu_sparse_command `0xffffff8008778320`, `0xffffff8008778778`, `0xffffff8008778988`, `0xffffff8008778be0`, `0xffffff8008778df0`, `0xffffff8008779968` |

**Exploit ioctl encoding check** (`vsmart_kgsl_root_v3.c:199-207`, structs at 124-197):
`_IOWR(0x09, nr, struct)` produces `cmd` with `size<<16 | type<<8 | nr` and dir 3; `_IOW` dir 1.
Sizes: `kgsl_gpuobj_alloc` 0x30, `kgsl_gpuobj_free` 0x20, `kgsl_map_user_mem` 0x30,
`kgsl_drawctxt_create` 0x08, `kgsl_drawctxt_destroy` 0x04,
`kgsl_cmdstream_readtimestamp_ctxtid` 0x0c, `kgsl_gpuobj_info` 0x30, `kgsl_gpu_command` 0x40
— **all 8 match the table exactly.**

### 5.3 Handler behaviour relevant to the race (decompiles)

* `kgsl_ioctl_map_user_mem`: allocates the entry with
  `kmem_cache_alloc_trace(qword_FFFFFF800A028BF8, 21004480, 312)` (312-byte `kgsl_mem_entry`;
  `0xffffff800a028bf8` = `kmalloc_caches[0][9]`, i.e. generic **kmalloc-512**); calls
  `kgsl_memdesc_init`; rejects unsupported memtype with −95/−22; memtype 2
  (`KGSL_USER_MEM_TYPE_ADDR`) → `kgsl_setup_useraddr()`.
* `kgsl_get_unmapped_area` → `get_mmap_entry(dev_priv, &entry, pgoff, len)`; handles
  `KGSL_MEMFLAGS_USE_CPU_MAP 0x10000000`, `kgsl_mmu_svm_range`, `get_unmapped_area`, min_addr.
* `kgsl_ioctl_gpuobj_alloc`: `gpumem_alloc_entry(priv, size=*(a3), flags=*(a3+8))`,
  `copy_metadata(entry, *(a3+40), *(a3+36))`; writes back `*(a3)=entry+56`,
  `*(a3+8)=entry+104`, `*(a3+24)=aligned size`, `*(a3+32)=*(entry+176)` (the id);
  drops the entry ref (`__ldxr`/`__stlxr` refcount at entry+0, `kgsl_mem_entry_destroy` at 0).
* `kgsl_ioctl_gpuobj_info`: id taken from `a3+40`; `kgsl_sharedmem_find_id_flags(priv, id, 0)`;
  writes `out+40 = *(entry+176)`, `out+0 = *(entry+40)`, `out+8 = *(entry+104)`,
  `out+16 = *(entry+56)`, `out+24 = aligned(...)`, `out+32 = *(entry+32)`, then decrements the
  ref and destroys at 0.
* `kgsl_ioctl_gpuobj_free`: `kgsl_sharedmem_find_id_flags(priv, id=*(a3+16), 0)`;
  `if ((*(_BYTE*)a3 & 1) == 0) gpumem_free_entry(entry)` (flags bit0 clear = immediate free;
  the exploit passes flags=0).
* `kgsl_ioctl_gpu_command`: `raw_read_lock(dev+2616)`, `radix_tree_lookup(dev+2592, ctxt_id)`,
  `kgsl_drawobj_sync_create`/`_cmd_create`, `add_cmdlist`, `add_memlist`, `kgsl_drawobj_destroy`,
  `kgsl_context_destroy`.
* Other helpers: `kgsl_mem_entry_destroy 0xffffff8008773130`, `kgsl_mem_entry_detach_process
  0xffffff8008773320`, `kgsl_mem_entry_attach_process 0xffffff8008776c20`,
  `kgsl_sharedmem_find 0xffffff8008774238`, `kgsl_sharedmem_find_id_flags 0xffffff8008774368`,
  `kgsl_sharedmem_find_id 0xffffff8008774420`, `gpumem_free_entry 0xffffff8008775af0`,
  `gpumem_free_entry_on_timestamp 0xffffff80087764b8`, `get_mmap_entry 0xffffff800877bdb8`,
  `kgsl_sharedmem_alloc_contig 0xffffff8008786298`, `kgsl_sharedmem_page_alloc_user
  0xffffff80087864b0`, `kgsl_sharedmem_free 0xffffff8008786f90`, `kgsl_page_alloc_vmfault
  0xffffff8008787af8`, `kgsl_contiguous_vmfault 0xffffff8008787e70`, `kgsl_context_init
  0xffffff8008773598`, `kgsl_context_destroy 0xffffff8008773ac8`.

Exploit sequence (`vsmart_kgsl_root_v3.c:362-459`): UAF 0x10004000 at GPU VA 0x7001ff000,
overlap 0x7000 at 0x7001fe000, placeholder 0x10000 at 0x710204000, bogus MAP_USER_MEM at
0x700204000 with `WRAP_SIZE 0xffffffffffefd000`, memtype 2, flags 0x10000000 (`USE_CPU_MAP`);
win = overlap mmap ENODEV (19) + bogus ioctl ENOMEM (12); then `GPUOBJ_FREE` (flags 0) of the
UAF object, spray 13600 task_structs, scan 65540 GPU pages. All of this hits the functions
listed above; the free path (`gpumem_free_entry`) is the one that drops the backing pages.

---

## 6. Kernel config / mitigations (from `root\dump\dump_config.txt`, identical A3/A5)

Extraction: IKCFG_ST `0x118c940` … IKCFG_ED `0x11951ef` in both raw Images → gzip → 156,165 B
== `dump_config.txt` == `device_config.txt` (sha256 `d3118ee9…`). Key lines verbatim:

* Kernel: `CONFIG_ARM64=y`, `CONFIG_ARM64_VA_BITS=39`, `CONFIG_ARM64_PAGE_SHIFT=12`,
  `CONFIG_PGTABLE_LEVELS=3`, `CONFIG_THREAD_INFO_IN_TASK=y`, `CONFIG_LOCALVERSION="-perf"`,
  `CONFIG_DEBUG_INFO=y` (no DWARF left in the Image), `CONFIG_IKCONFIG=y`,
  `CONFIG_IKCONFIG_PROC=y`, `CONFIG_KALLSYMS=y`, `CONFIG_KALLSYMS_ALL=y`,
  `CONFIG_KALLSYMS_BASE_RELATIVE=y`, `CONFIG_RANDOMIZE_BASE=y`,
  `CONFIG_RANDOMIZE_MODULE_REGION_FULL=y`, `CONFIG_BUILD_ARM64_KERNEL_COMPRESSION_GZIP=y`.
* Hardening: `CONFIG_STRICT_KERNEL_RWX=y`, `CONFIG_VMAP_STACK=y`, `CONFIG_UNMAP_KERNEL_AT_EL0=y`,
  `CONFIG_ARM64_SW_TTBR0_PAN=y`, `CONFIG_ARM64_UAO=y`, `# CONFIG_ARM64_PAN is not set`,
  `CONFIG_SLUB=y`, `CONFIG_SLUB_DEBUG=y`, `CONFIG_SLAB_MERGE_DEFAULT=y`,
  `CONFIG_SLAB_FREELIST_RANDOM=y`, `CONFIG_SLAB_FREELIST_HARDENED=y`, `CONFIG_HARDENED_USERCOPY=y`,
  `# CONFIG_HARDENED_USERCOPY_PAGESPAN is not set`, `CONFIG_FORTIFY_SOURCE=y`,
  `CONFIG_CC_STACKPROTECTOR_STRONG=y`.
* Not set: `REFCOUNT_FULL`, `DEBUG_CREDENTIALS`, `KASAN`, `PANIC_ON_OOPS` (`PANIC_TIMEOUT=5`),
  `BUG_ON_DATA_CORRUPTION`, `USER_NS`, `PAGE_POISONING`; `CONFIG_KEYS=y`.
* Modules: `CONFIG_MODULE_SIG=y`, `CONFIG_MODULE_SIG_FORCE=y`, `CONFIG_MODULE_SIG_HASH="sha512"`,
  `CONFIG_MODVERSIONS=y`.
* LSM: `CONFIG_SECURITY_SELINUX=y`, `CONFIG_SECURITY_SELINUX_DEVELOP=y`,
  `# CONFIG_SECURITY_SELINUX_DISABLE is not set`, `CONFIG_DEFAULT_SECURITY_SELINUX=y`,
  `# CONFIG_SECURITY_DMESG_RESTRICT is not set`.
* Attack-surface: `# CONFIG_DEVMEM is not set`, `# CONFIG_PROC_KCORE is not set`,
  `# CONFIG_KEXEC is not set`, `# CONFIG_HIBERNATION is not set`, `CONFIG_BPF_SYSCALL=y`,
  `CONFIG_QCOM_KGSL=y`, `CONFIG_QCOM_KGSL_IOMMU=y`, `CONFIG_ION=y`.

---

## 7. Mismatches vs `root\exploit\vsmart_kgsl_root_v3.c`

Every hard-coded address/offset in the exploit was checked against both kernels:

| exploit constant | exploit value | A5 | A3 | verdict |
|---|---|---|---|---|
| `INIT_TASK_NOKASLR` | `0xffffff8009e1c800` | same | same | OK |
| `INIT_CRED_NOKASLR` | `0xffffff8009e2db00` | same | same | OK |
| `ROOT_USER_NOKASLR` | `0xffffff8009e2c5b0` | same | same | OK |
| `INIT_USER_NS_NOKASLR` | `0xffffff8009e2c3f8` | same | same | OK |
| `INIT_GROUPS_NOKASLR` | `0xffffff8009e2daf8` | same | same | OK |
| `UDP_PROT_NOKASLR` | `0xffffff8009f9c978` | same | same | OK |
| `FAIR_SCHED_CLASS_NOKASLR` | `0xffffff8009209a00` | same | same | OK |
| `SELINUX_ENFORCING_NOKASLR` | `0xffffff800a92c000` | same | same | OK |
| `KERNEL_BASE_VA` (= `_text`) | `0xffffff8008080000` | same | same | OK |
| `LINEAR_MAP_PAGE_OFFSET` (= PAGE_OFFSET) | `0xffffffc000000000` | same | same | OK |
| **`MEMSTART_ADDR_NOKASLR`** | **`0xffffff80097dc098`** | **match** | `0xffffff80097dbf38` (**−0x160**) | **A5-only** |
| **`KIMAGE_VOFFSET_NOKASLR`** | **`0xffffff80097dc0a8`** | **match** | `0xffffff80097dbf48` (**−0x160**) | **A5-only** |
| `CRED_*` offsets, `CRED_FULL_CAPS 0x3fffffffff` | — | match (`init_cred`, `commit_creds`) | same | OK |
| task offsets 0x568/0x688/0x718/0x810/0x818/0x820/0xb8 | — | match | same | OK |

Flags:

1. **A3 vs A5 (the real trap).** `root\dump\vmlinux.elf` is A3; the phone runs A5. The two
   `nokaslr` data symbols moved by 0x160 bytes between builds (all other exploit constants
   stayed put). `MEMSTART_ADDR_NOKASLR`/`KIMAGE_VOFFSET_NOKASLR` are A5 values; if anyone
   re-derives them from `root\dump\vmlinux.elf` (A3), the calibration reads the wrong addresses.
   In A3's image the qwords at the A5 addresses `0x97dc098`/`0x97dc0a8` read
   `0x20000000000fd3` (invalid) — calibration would fail.
2. **`KERNEL_PHYS_TEXT 0x80080000`** (line 92) is defined but never used (grep: one hit only;
   code uses `image_phys = 0x40080000 + kaslr_slide`). Its value is wrong for this phone
   anyway: with RAM start 0x40000000 and Image `text_offset=0x80000`, physical `_text` is
   **0x40080000**, not 0x80080000.
3. **`image_phys = 0x40080000 + kaslr_slide`** (line 811): `kaslr_slide` is the *virtual*
   slide measured from `sched_class − FAIR_SCHED_CLASS_NOKASLR`. The kernel's virtual offset
   comes from the DT `/chosen/kaslr-seed` (`kaslr_early_init`), while the physical load address
   is whatever the bootloader passed in `x0` and is not derived from that offset
   (`kimage_voffset = kimage_vaddr − x0` in `__primary_switched`). The one observed boot had
   slide 0 and physical `_text` 0x40080000, so the formula worked; on a boot with a nonzero
   virtual slide it would read the wrong physical page and the calibration check at line 842
   would reject it (clean failure, not a crash). Not a present-day bug because this phone's
   bootloader evidently supplies no/zero `kaslr-seed` (§8).
4. Minor: the exploit's `struct kgsl_gpuobj_info` field names don't match the driver's write
   order 1:1 (driver: out+0 ← entry+40, out+8 ← entry+104, out+16 ← entry+56, out+32 ←
   entry+32, out+40 ← entry+176=id), but the exploit only consumes `.id` at offset 32 — which
   is the driver's `id` — and the 0x30 size matches. Functionally fine.
5. `USER_DS 0x7fffffffff` in the exploit is not a kernel symbol; it is the runtime task
   addr_limit value and the live TASK_FOUND in `v3_run.log` confirms it matched.

No other mismatch found: exploit ioctl cmd words, struct sizes, cred layout, task offsets all
match A5 (and A3).

---

## 8. KASLR and boot-time runtime values

### 8.1 `__primary_switched` (`0xffffff8009a00190`, head code) — disasm excerpt

```
ffffff8009a001c4  ADRP X4, #kimage_vaddr@PAGE
ffffff8009a001c8  LDR  X4, [X4,#kimage_vaddr@PAGEOFF]
ffffff8009a001cc  SUB  X4, X4, X0                  ; kimage_voffset = kimage_vaddr - x0(phys)
ffffff8009a001d0  ADRP X5, #kimage_voffset@PAGE
ffffff8009a001d4  STR  X4, [X5,#kimage_voffset@PAGEOFF]
...
ffffff8009a001f8  TST  X23, #0xFFFFFFFFFFE00000
ffffff8009a001fc  B.NE loc_FFFFFF8009A00218
ffffff8009a00200  MOV  X0, X21                     ; x21 = fdt phys
ffffff8009a00204  BL   kaslr_early_init
ffffff8009a00208  CBZ  X0, loc_FFFFFF8009A00218    ; no offset -> start_kernel
ffffff8009a0020c  ORR  X23, X23, X0                ; else re-enter with new virtual base
ffffff8009a00210  LDP  X29, X30, [SP+0x10+var_10],#0x10
ffffff8009a00214  RET
ffffff8009a00224  B    start_kernel
```

### 8.2 `kaslr_early_init` (`0xffffff8009a073d8`) — key decompile lines

```
v7 = fdt_path_offset(fdt, "/chosen");  v8 = fdt_getprop(fdt, v7, "kaslr-seed", &len);
if (HIDWORD(v20) != 8) return 0;
v9 = *v8; *v8 = 0;                                 // reads then zeroes the DT property
if (v9 == 0) return 0;
... strstr(bootargs, "nokaslr") ...
v15 = __builtin_bswap64(v9);
v16 = v15 & 0x1FFFE00000;                          // 2 MiB-aligned virtual offset
v17 = (((u64)text + v16) ^ ((u64)qword_FFFFFF800A934000 + v16)) >> 30 == 0;   // same 1 GiB block?
module_alloc_base = (((0x3EAFFF0000 * (v15 & 0x1FFFFF)) >> 21) - 0x7FF8000000) & ~0xFFF;
v19 = v15 & 0x1FC0000000;                          // else 1 GiB-aligned offset
v6 = v17 ? v16 : v19;
*(u16 *)memstart_offset_seed = HIWORD(v15);
return v6;
```

(`qword_FFFFFF800A934000` = `_end`, matching header `image_size = 0x28b4000`.)

### 8.3 `arm64_memblock_init` (`0xffffff8009a07a08`) — memstart randomization

```
ffffff8009a07cf4  ADRP X8, #memstart_offset_seed@PAGE
ffffff8009a07cf8  LDRH W8, [X8,#memstart_offset_seed@PAGEOFF]
ffffff8009a07cfc  CBZ  X8, loc_FFFFFF8009A07D2C          ; seed 0 -> memstart_addr stays DRAM start
ffffff8009a07d00  SUB  X9, X0, X19                        ; DRAM start - bootloader_memory_limit
ffffff8009a07d04  MOV  X10, #0x4000000000
ffffff8009a07d08  ADD  X9, X9, X10
ffffff8009a07d0c  LSR  X9, X9, #0x1E                      ; number of 1 GiB slots
ffffff8009a07d14  MUL  X8, X9, X8
ffffff8009a07d18  LDR  X9, [X22,#memstart_addr@PAGEOFF]
ffffff8009a07d1c  LSL  X8, X8, #0xE
ffffff8009a07d20  AND  X8, X8, #0xFFFFFFFFC0000000
ffffff8009a07d24  SUB  X8, X9, X8
ffffff8009a07d28  STR  X8, [X22,#memstart_addr@PAGEOFF]
```

(decompile: `memstart_addr -= ((v31 * *(unsigned __int16 *)memstart_offset_seed) << 14) &
0xFFFFFFFFC0000000LL;` — memstart_addr is randomized *downward* by whole GiB slots.)

### 8.4 Interpreted observed boot (`root\exploit\v3_run.log`)

* `TASK_FOUND … slide=0x0` — the exploit derived `slide = sched_class − FAIR_SCHED_CLASS_NOKASLR`
  = 0, i.e. the kernel's **virtual** address is the link-time address (no virtual slide).
* `LINEAR_MAP_CALIBRATION kimage_voffset=0xffffff7fc8000000 memstart_addr=0x40000000`.

Check: `0xffffff8008080000 − 0x40080000 = 0xffffff7fc8000000` ✓ (VA `_text` = link, PA `_text` =
0x40080000 = RAM start 0x40000000 + text_offset 0x80000). `memstart_addr = 0x40000000` = DRAM
start (no memstart randomization). So this boot passed **no/zero `/chosen/kaslr-seed`**: KASLR
was effectively off despite `CONFIG_RANDOMIZE_BASE=y`. (The kernel also zeroes the DT property
after reading it.)

Credential physical mapping check: `cred_va 0xffffffc046b8bb40` →
`(0x46b8bb40 + 0x40000000) & ~0xfff = 0x86b8b000`, exactly `CRED_PHYS` in the log; linear-map
base `0xffffffc000000000` confirmed.

---

## 9. Notes for unlock/bootloader research and temp-root improvement

* **Build binding**: everything kernel-side must be keyed to `vmlinux_a5.elf`; `root\dump\*` is
  A3. File hash table is §1.1.
* **Boot image layout**: `boot.img` v2, gzip kernel == `boot_kernel.bin` (size 11,394,799),
  `text_offset=0x80000`, `image_size=0x28b4000`, load address RAM start 0x40000000 → physical
  `_text` 0x40080000. This is the exact payload the bootloader verifies/loads (AVB is outside
  the kernel). `CONFIG_BUILD_ARM64_KERNEL_COMPRESSION_GZIP=y`.
* **KASLR is seed-driven and was absent on the phone**: `kaslr_early_init` reads the 8-byte
  `/chosen/kaslr-seed`, zeroes it, honours `nokaslr`; encodes a virtual offset (2 MiB aligned
  within the same 1 GiB block of `_text`/`_end`, else 1 GiB aligned), and stores the top 16
  seed bits into `memstart_offset_seed` used by `arm64_memblock_init` to slide `memstart_addr`
  down in 1 GiB steps. Observed boot: slide 0, `memstart_addr = 0x40000000`. Therefore link-time
  VAs are directly usable after boot on this device; if a future bootloader starts supplying a
  seed, VAs shift and `memstart_addr` may drop below 0x40000000 (the exploit reads
  `memstart_addr` at runtime, so it adapts to that part; the `image_phys` formula is the weak
  point, §7 item 3).
* **Symbol exposure**: `KALLSYMS_ALL=y` means names of data symbols (`selinux_enforcing`,
  `init_cred`, …) exist in the kernel's kallsyms; `kallsyms_lookup_name` is exported
  (`__ksymtab` `0xffffff800980d958`, code `0xffffff8008180818`). `/proc/kallsyms` exists
  (`kallsyms_open 0xffffff80081811a0`, `kallsyms_op 0xffffff800920c720`), and its `s_show`
  prints values through `%pK` → `restricted_pointer` (`0xffffff800912bca8`), which with
  `kptr_restrict=2` prints zeros (phone fact: `kptr_restrict=2`, `debug_state.md:35`;
  `/proc/kallsyms` zeroed per `root\qsee\agent_pa_findings.md:124`). In-kernel value lookups do
  not depend on this.
* `kptr_restrict` @ `0xffffff8009e1c320` (11 xrefs incl. `restricted_pointer`, cma/iommu debugfs);
  `dmesg_restrict` @ `0xffffff8009ffe530` (xrefs `devkmsg_open 0xffffff800813dc60`,
  `do_syslog 0xffffff800813dec4`; kernel default 0 since `SECURITY_DMESG_RESTRICT` is unset).
* No `/dev/mem`, no `/proc/kcore`, no kexec, no hibernation, module signature forced
  (`MODULE_SIG_FORCE`), `modules_disabled` symbol at `0xffffff800a0244c8`.
* Classic arbitrary-write targets if a kernel write primitive is ever available:
  `selinux_enforcing` (`.bss`, `_text+0x28ac000`, writable; live-verified permissive in
  v3_run.log), `modprobe_path` `0xffffff8009e2e0c8`, `core_pattern` `0xffffff8009e5a010`,
  `poweroff_cmd` `0xffffff8009e2dbd8`, `pm_power_off` `0xffffff8009ff80b0`.
  SELinux is development-mode (`SECURITY_SELINUX_DEVELOP=y`), `sel_read_enforce`/`sel_write_enforce`
  xrefs at `0xffffff8008432ab8…0xffffff8008432c80`; `selinux_enabled` at `0xffffff8009e74700`.
* `CONFIG_USER_NS` unset, no `CONFIG_KASAN`, `REFCOUNT_FULL`/`DEBUG_CREDENTIALS` unset — the
  v3 in-place cred patch (keep `usage`, keep `session_keyring`) is sound on this kernel;
  `CRED_FULL_CAPS` matches `init_cred`'s bset (`0x3fffffffff`).
* Temp-root improvement hint from the map: the only two build-dependent data addresses the
  exploit relies on are `kimage_voffset`/`memstart_addr`; any re-run against a future firmware
  must re-derive them from the matching `vmlinux_*.elf`/Image. A more robust calibration would
  not add the virtual slide to `image_phys` (use `0x40080000` fixed unless the bootloader is
  known to shift the physical load), and could validate `kimage_voffset` by checking
  `kimage_voffset + 0x40080000 == runtime _text VA`.

---

## 10. Evidence snippets (raw IDA output)

`kgsl_ioctl_helper` (A5 `0xffffff80087857c0`) and `kgsl_ioctl` (`0xffffff8008785910`) —
quoted in §5.2. `kgsl_ioctl_gpuobj_alloc` (`0xffffff8008777ec0`) — quoted in §5.3.
`commit_creds` / `prepare_kernel_cred` excerpts — §4.1. `sched_fork` `0xffffff80080f31b4`:
`STR X8, [X19,#0xB8]` after `ADRP X10, #fair_sched_class@PAGE`. `__set_task_comm`: `strlcpy(a1
+ 2080, …)` → comm 0x820.

`restricted_pointer` (`0xffffff800912bca8`) decompile excerpt:

```
if ( kptr_restrict == 0 ) return number(a1, a2, a3, a4: v7);
if ( kptr_restrict != 1 ) { LABEL_12: a3 = 0; return number(a1, a2, a3, a4: v7); }   // kptr_restrict=2 -> 0
... (kptr_restrict == 1: cap check on SP_EL0 cred; else string(a1,a2,"(ptrval)")? path) ...
```

`s_show` (`0xffffff8008181278`) prints `"%pK %c %s\n"` with the symbol value from iter+16 (so
`%pK` → `restricted_pointer` decides masking).

`kaslr_early_init` / `arm64_memblock_init` / `__primary_switched` excerpts — §8.

IDA counts: A3 `len(Functions())=56303, len(Names())=181015, auto_is_ok=True`; A5
`56340 / 181050, auto_is_ok=True`; imagebase `0xffffff8008080000`.

---

## 11. Method

* File checks/hashes/ELF/Image/IKCONFIG/ramdisk parsing: Python 3.13 (`python -I -X utf8`),
  bounded; IDA via `mcp__ida__*` on the two instances above.
* All cross-checks were done twice where possible (raw Image vs ELF content, `.rela.dyn` vs
  decompile, static vs live `v3_run.log`).
* Database state: both instances closed after writing this report (`final_lease=true`); the
  `.i64` caches `root\dump\vmlinux.elf.i64` and `root\firmware\vmlinux_a5.elf.i64` remain on
  disk. Other instances seen in `list_databases` (`keymaster.bin`, `abl_pe.efi`, `vb_dxe.efi`)
  belong to other agents and were not modified.
