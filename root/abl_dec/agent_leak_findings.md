# Agent E — address determinism and information leaks (ABL / XBL / fastboot)

Scope: decide whether the addresses needed by the ABL heap-overflow exploit (ABL image base,
DXE heap objects, USB RX/TX buffers) are knowable — either because XBL/ABL memory layout is
deterministic, or because something readable from fastboot (or from Android with the temp root)
leaks them.

Constraints honoured: no reboot, no block-device writes, no exploit re-run, `juniper_root`
untouched. Device state at time of work: Android (adb), root alive (uid=0, Permissive,
uptime ~22 h, no reboot), so no fastboot command could be executed this round; all fastboot/XBL
claims below are static, plus read-only Android-side probes.

---

## TL;DR

1. **Determinism: yes.** XBL/EDK2 has no ASLR. The boot memory map is a static config table
   embedded in `xbl.elf`; the EDK2 DXE allocator is deterministic (fixed module load order,
   no random input). ABL (a relocatable PE32+ with ImageBase 0) is loaded into that heap by the
   same sequence on every boot of this firmware. So the ABL base and the RX/TX buffer addresses
   are stable per (firmware build, device, boot path) — a **one-time calibration** is enough;
   no per-boot leak is required. The numeric values were **not** derived statically.

2. **No fastboot-visible leak of the ABL load address was found.** ABL itself logs its own
   page-aligned load address and entry address at startup (`LinuxLoader Load Address to debug
   ABL: 0x%llx`, `LinuxLoaderEntry Address: 0x%llx`), but only through the EDK2
   ReportStatusCode path → UART serial console + an in-memory runtime status-code table.
   Neither sink is the fastboot-dumpable region, and neither is readable over fastboot.

3. **The only fastboot memory-dump command is `oem get_bk_log`** (ungated, locked-state OK).
   It dumps 1 MiB raw from fixed PA `0x62000000` (the "WtShareMem" / Linux DT `wt_region`,
   compatible `wt_share_mem`, `no-map`) plus a kernel-log buffer. That region holds the
   XBL-stage BLLG boot log. Static analysis of the BLLG producer shows its text is a boot
   banner + error lines (the one XBL message that prints the DxeCore load address is filtered
   out by the log mask), so the text is unlikely to contain the ABL base. The BLLG header
   itself does hold pointers (buffer pointer at `0x62000008`; kernel-supplied `kern_log`
   pointer/size at `0x62000048`/`0x62000050`) — those leak XBL/kernel addresses, not ABL's,
   and are worth capturing once when a fastboot session is allowed.

4. Nothing else leaked: `getvar all` has no addresses; `vsm get-log` replies "not support yet";
   the ULogDxe `logfs` partition is an empty FAT12 volume; Android has no `/dev/mem`, the
   `wt_region` is `no-map`.

---

## 1. Static memory map (the determinism baseline)

Source: the `[MemoryMap]` block of the xbl_config DeviceConfig, embedded verbatim as text in
`xbl.elf` → `xbl_unpack/abl_unpacked2/004_raw.bin` (offsets 0x14d..0x84c) and duplicated in
`xbl_unpack/xbl_fv.bin` (0x3f189..0x3f8a1). `MaxMemoryRegions = 74`, `Version = 3`.

```
0x40000000, 0x05700000, "Kernel",            Reserv, WRITE_BACK_XN     (kernel/ramdisk load area)
0x45CF0000, 0x00010000, "Boot Info",         BsData, WRITE_BACK_XN
0x45F20000, 0x00020000, "AOP CMD DB",        Reserv
0x46000000, 0x00200000, "SMEM",              Reserv
0x4AB00000, 0x0D200000, "PIL Reserved",      Reserv
0x58900000, 0x02800000, "DXE Heap",          Conv, WRITE_BACK          <-- 40 MiB, only conventional DXE pool
0x5B100000, 0x00A00000, "DBI Dump",          NoHob, MMAP_IO, Conv      (not usable RAM)
0x5BC00000, 0x00400000, "Sched Heap",        BsData
0x5C000000, 0x01000000, "Display Reserved",  Reserv
0x5F800000, 0x00200000, "FV Region",         BsData
0x5FA00000, 0x00200000, "ABOOT FV",          Reserv
0x5FC00000, 0x00300000, "UEFI FD",           BsData
0x5FF00000, 0x0008C000, "SEC Heap",          BsData
0x5FF8C000, 0x00001000, "CPU Vectors",       BsData
0x5FF8D000, 0x00003000, "MMU PageTables",    BsData
0x5FF90000, 0x00040000, "UEFI Stack",        BsData
0x5FFF7000, 0x00008000, "Log Buffer",        RtData
0x5FFFF000, 0x00001000, "Info Blk",          RtData
0x62000000, 0x00100000, "WtShareMem",        Reserv, WRITE_BACK_XN
```

Cross-check from the running Android kernel with temp root (read-only):
`/proc/device-tree/reserved-memory/wt_region@62000000`: `reg = <0x62000000 0x100000>`,
`compatible = "wt_share_mem"`, `no-map`; `ramoops@62100000` (`reg = <0x62100000 0x100000>`)
sits right after it; `__symbols__/wt_share_mem` points at it.

Consequences:
- All DXE module images/pools (including the 1 MiB USB RX/TX buffers) come out of the
  **DXE Heap** `0x58900000..0x5B100000`. Nothing in the map is randomized.
- ABL itself (`abl_pe.efi`, 0x75000 bytes in `abl_unpacked2/`) is a PE32+ AArch64 image with
  `ImageBase = 0`, `.reloc` present, loaded by QcomBds' ABL-FV (`ProcessFvLoading` →
  `LoadImage`/`StartImage`) after its LZMA GUID section is decompressed → it runs from an
  allocated buffer, i.e. its base is one of the DXE heap allocations, not the FV address.

## 2. Is anything randomized? (no)

- EDK2 DxeCore has no ASLR. Module load order is the FV file order; allocations happen in a
  fixed sequence from the fixed GCD map above. There is no time/random/canary-driven address
  selection in the ABL loading path.
- The RAM partition table (SMEM) is fixed per device; the config table is compile-time text.
- (Linux KASLR is a separate matter: ABL writes a `kaslr-seed` into `/chosen`; it does not
  affect XBL/ABL addresses.)
- **Caveat:** this report does not compute the concrete numbers. Doing so would mean
  simulating DxeCore's allocation sequence (modules loaded before ABL + ABL image 0x75000 +
  the pool allocations at fastboot entry). The deterministic-address claim is structural, not
  measured: no runtime observation was possible without a reboot.

## 3. Where ABL prints its own runtime address — and where it does not go

`abl_pe.efi` entry code (≈0x14c8–0x1528, IDA base 0 == RVA):

- gates: `sub_286C4` → `(byte_43D58 >> 1) & 1`; `sub_1B0C` → `sub_286F0(0x400000)` →
  `(dword_43D5C & 0x400000) != 0`. In this image `byte_43D58 = 0x2F`,
  `dword_43D5C = 0xFFFFFFFF` → both true (file offsets 0x43D58 / 0x43D5C).
- `adrp x8,#0x1000; add x8,x8,#0x470; and x2,x8,#0xFFFFFFFFFFFFF000` =
  page-aligned runtime address of the image → logged as `LinuxLoader Load Address to debug
  ABL: 0x%llx` (fmt @0x43dae, w0=0x400000) via `sub_2824C`.
- `LinuxLoaderEntry Address: 0x%llx` (fmt @0x43ddd) with x2 = exact runtime address of
  `sub_1470` (0x1470 relocated).

Where `sub_2824C` ends up (traced through IDA):

- `sub_2824C` → `sub_40DD8` → `sub_40C78`: EDK2
  `IntelFrameworkModulePkg/Library/DxeReportStatusCodeLibFramework/ReportStatusCodeLib.c`
  (path string and assert strings are in the binary). `sub_40DD8` builds the status-code
  packet (extended data = formatted text) and calls the **status-code runtime protocol**
  (GUID bytes `28b8b2d2-2608-a748-b3df-983c006024f0` at 0x55F30; present in every module
  because ReportStatusCodeLib is linked into each).
- Provider: `RscRtDxe` = `xbl_unpack/drv/abl_unpacked2/033_pe32.bin`.
- Handlers: `SCHandlerRtDxe` = `036_pe32.bin` (module name strings `StatusCodeHandlerRuntimeDxe.c`,
  `SerialStatusCodeWorker.c`, `MemoryStatusCodeWorker.c`; PE numbers are UI index − 1):
  - **SerialStatusCodeWorker** (`sub_1780`): formats the message; `sub_314C` calls
    `off_6150->vtable[2]` → serial/console output (UART).
  - **MemoryStatusCodeWorker**: `sub_19D4` allocates `mRtMemoryStatusCodeTable` with
    `AllocateRuntimePool(131084)` (0x2000C; via `sub_3380` → `sub_3340(6, …)`), handler
    `sub_14E8` → `sub_36B8(0, &qword_6128)`.
- **Neither sink is `0x62000000`.** The ABL load-address lines therefore do **not** appear in
  the `oem get_bk_log` dump, and the memory status-code table is not reachable from fastboot.

## 4. `oem get_bk_log` — the only memory-dump surface (ungated, locked-state OK)

Command table at 0x540a0.. (name ptr → handler): `"oem get_bk_log"` @0x52943 → `sub_3D2A4`
(reported ungated by agent A). Behaviour (hexrays of the `sub_3CCC4` blob):

1. `MEMORY[0x62000000]` must be `0x474C4C42` (`"BLLG"`), else reply `"magic not match."`.
2. Uploads `bl_log.bin`: first a 64-byte header (`sub_41640(… "UPLOAD_DATA_%08x_%a", 0x100000,
   "bl_log.bin")`), then `0x100000` bytes raw from `0x62000000` in 0x8000 chunks.
3. Checksum: `0x55AA55AA + [0x62000048] + [0x6200004C] + [0x62000050] == [0x62000054]`
   (loop over u32 at 0x62000048..0x62000050; seed 1437226410 = 0x55AA55AA), else reply
   `"kernel addr not correct."`.
4. If OK: uploads `kern_log.bin` of length `[0x62000050]` from the ABL copy buffer
   `qword_6B408` (that buffer is filled on the boot path by `sub_3A990`:
   `gBS->CopyMem(qword_6B408, [0x62000048], [0x62000050])` — i.e. +0x48 is a pointer and
   +0x50 a size **written by the kernel side**, ABL only reads them).

Producer of the BLLG log (the LK-style XBL core inside `xbl_fv.bin`, which is the first 2 MiB
of the "UEFI FD" @0x5FC00000; the blob is linked as file-offset == address):

- `bllg_log` @0x1728c: struct at `0x62000000`:
  - `+0x00` magic `"BLLG"` (0x474C4C42; checked at `[0x61FFFFFC]` in the writer code =
    `[0x62000000]`)
  - `+0x04` u32 length (must stay `< 0x100000`: `len>>20 == 0`)
  - `+0x08` u64 **pointer to the text buffer**
  - `+0x3C` = 1, `+0x44` = 0 after init
  - copies text to `ptr + length` and bumps `+0x04`.
  - `+0x48/+0x4C/+0x50/+0x54` (the ABL-checked kernel fields) are not written by this code.
- print chain: `0x17b74` (level-gated) → `0x16fb4` → `0x16ddc` → `0x1728c`.
  - gate: `[0x2f950] & level != 0` with mask word `0x80000400`; then BLLG append if
    `level & 0x80000402 != 0`. I.e. only levels carrying bit `0x400` or `0x80000000`
    (error/always) reach the log.
  - Scan of all 160 `bl 0x17b74` call sites in the blob: ~100 use level `0x80000000`
    (error/assert lines, e.g. `ASSERT_EFI_ERROR (Status = %r)`), the rest are boot-banner
    lines (`UEFI Ver : %a`, `Retail : TRUE`, `Boot Device : UFS`, `UART Buffer size set to
    0x%x`, …) whose level could not be resolved statically.
  - **`"Loading DxeCore at 0x%10p EntryPoint=0x%10p"` (string @0x2f9c7, code @0x1307c) is
    called with level 0x44 → `0x44 & 0x80000400 == 0` → filtered out; it is never printed.**
  - No other passing message contains a success-path pointer value; address-bearing messages
    found (exception dumps `PC at 0x%lX …`, `ArmConfigureMmu: The MaxAddress …`) are
    failure-only.
- Therefore the expected `bl_log.bin` content = boot banner + error lines; **no ABL base**.
  The dump does include the header: `+0x08` is an XBL memory pointer (buffer), and
  `+0x48/+0x50` are a kernel-supplied pointer/size. Those are real address leaks (XBL/kernel),
  not ABL's.

Status: **not captured at runtime** (device is in Android; reaching fastboot needs a reboot,
forbidden this round). When a reboot is allowed: `fastboot oem get_bk_log` and look at
`[0x62000000..0x62000060]` and any `0x…` strings.

## 5. Other leak surfaces checked — all negative

| Surface | Result |
|---|---|
| `fastboot getvar all` (captured: `fastboot_getvar_all.txt`) | no addresses; only sizes, serialno, secure:yes, unlocked:no, partition list |
| `oem device-info` (0x3d1c0) | state only |
| `vsm get-log` (0x3f4f4) | replies `"not support yet"` |
| `vsm getinfo` (0x3cb98) / `get-session*` | session/state only (see `agent_vsm_auth_findings.md`) |
| `ULogDxe` (099_pe32.bin) → `LOGFS:\` | partition `logfs` = `/dev/block/sde46`, 8 MiB; read-only dump via root: FAT12 (bps=4096, spc=1, rsv=1, nf=2, rootent=512, tot=1280, spf=1), root contains only the `LOGFS` volume label, **no files**; only first 16 KB non-zero → ULogDxe persisted nothing |
| `logdump`/`rawdump` partitions | present (64 MiB each), crash-dump partitions; not written on a healthy boot |
| pstore | only `console-ramoops-0` (kernel console of previous boot, text, somewhat garbled by RAM retention); no bootloader data |
| Android /dev/mem, /dev/kmem | do not exist |
| wt_region from Android | `no-map` reserved memory — not mapped in Linux; no driver interface found (debugfs lists nothing matching) |
| "Log Buffer" @0x5FFF7000 (0x8000, RtData) | no literal (LE u64) and no adrp reference found in ABL or any XBL module; not exposed via fastboot |
| ABL "kern_log" buffer `qword_6B408` | ABL-side copy of the kernel log; only reachable via the `oem get_bk_log` checksum path |

## 6. Blind / partial-overwrite feasibility (assume no leak)

- The overflow is host-paced: the 16 MiB bulk-OUT can be terminated early, so the attacker
  chooses the exact overwrite length — a **partial overwrite** (low 1–3 bytes of the first
  pointer after the chosen offset, high bytes left intact) is possible without knowing the
  base. Useful only if a pointer inside the window shares its high bytes with an attacker
  target in the same region; not established statically.
- Everything in agent C's exploit routes (A heap-object hijack via `EFI_EVENT.NotifyFunction`,
  B allocator-metadata write-what-where, D direct `sub_22A08(0,1)`) needs **absolute**
  addresses for the payload (ABL gadget addresses, fake-structure pointers, target `0x6A985`).
  With determinism those can be fixed constants after one calibration.
- Wrong guesses fault in ABL → device resets → retry. Nothing is written to flash by the
  overflow itself, so retries do not consume persistent state (risk is limited to reboot loops
  while iterating).
- Heap grooming via fastboot commands (e.g. `download:` sizes) is available to shape what sits
  after TX, but that is orthogonal to address knowledge.

## 7. Verdict

- **Address determinism holds** (no ASLR in XBL/EDK2; static memory map; deterministic
  allocator). A one-time calibration of ABL base + heap layout is a valid path; the numbers
  are not derivable from the files alone without simulating DxeCore's allocation order.
- **No usable fastboot leak of the ABL base was confirmed.** `oem get_bk_log` is the only
  dump surface; static analysis says its text is banner/error lines (the DxeCore-address line
  is level-filtered), while its header carries XBL/kernel pointers. Capture it once when a
  fastboot session is allowed.
- If a leak is still desired after that: the remaining options are (a) the BLLG header pointer
  +0x08 / kernel fields +0x48..+0x54 (to be seen in the dump), or (b) empirical calibration
  from a controlled ABL fault/reset.

### Files written this round
- `root/abl_dec/agent_leak_findings.md` (this report)
- `root/abl_dec/logfs_full.bin` (8 MiB read-only dump of `/dev/block/sde46`, for the record;
  contains only a FAT12 boot sector + `LOGFS` label)
- `root/abl_dec/logfs_head.bin` (first 1 MiB of the same)
- device temp files: `/dev/logfs_head.bin`, `/dev/logfs_full.bin` (tmpfs, not block devices)
