# R3-92 — `oem get_bk_log` as crash/address oracle for ABL (static analysis)

Scope: static only (host-side; phone untouched). IDA MCP (`abl_pe.efi`, `xblcore_002_te.bin`,
`armcpudxe_005_pe32.bin`, `schandler_036_pe32.bin`, `xbl.elf`) + the captured
`agents_out/fastboot_live/bl_log.bin` (2026-12-20 19:08:34 preflight, **before** any overflow).
ABL addresses below are IDA RVAs (file offset == RVA, imagebase 0; device load base = B_ABL, not
needed for the argument). XBL-core/xbl.elf addresses are device VAs.

## 0. Question
Is `oem get_bk_log` (1 MiB BLLG dump) a usable crash oracle leaking ABL addresses (fault PC / FAR
/ ELR / registers / stack) for a heap-object endgame of the fastboot RX overflow?

## 1. BLLG logging implementation

**ABL does not write the BLLG code or text.** It only *reads* the fixed region at PA `0x62000000`
(`WtShareMem`, 1 MiB, reserved/no-map). In `abl_pe.efi` there are exactly 4 code references to
`0x62000000`:

| addr (RVA) | where | what |
|---|---|---|
| `0x3D2E0` | `oem get_bk_log` handler (`0x3D1C0`, IDA blob `sub_3CCC4`) | `MOV W26,#0x62000000`; magic check `[0x62000000]==0x474C4C42` |
| `0x3A998` | boot path `sub_3A990` | kernel-log checksum/copy (see §2) |
| `0x41048` | `sub_41020` (called from `0x410D4`) | reads `[0x62000000]`, `[0x62000038]`, `[0x62000018..0x38)` (boot/WARM-RESET reason) |
| `0x410E4` | `sub_410D4` = "wt_panic_key_log" | `MOV W20,#0x620F0000` → PKLG region |

No `"BLLG"`/`"Format: Log Type"` string exists in the ABL PE; the writer is on the XBL side:

* **XBL core TE in the FV** (`xbl.elf` PH16 = `xbl_fv.bin`; module `002_te.bin`, IDB imagebase
  `0x5FC01000`; VA = 0x5FC00000 + FV offset):
  * `bllg_log` @ **0x5FC1728C** (FV offset 0x1728C, function 0x5FC1728C–0x5FC17334):
    checks `[0x62000000]==0x474C4C42`; `len=[0x62000004]`; drops the record if
    `(len+add+1)>>7 > 0x7FE` (i.e. **text log ends before 0x62040000**, ~0x3FF80 bytes);
    appends to `ptr=[0x62000008]` (=`0x62000080`), `len += add+1`; sets `[0x6200003C]=1`,
    `[0x62000044]=0`; lazily inits state `dword_5FC3C9D8` from magic+len (**does not reset len**).
  * print chain `0x5FC17B74` (level-gated, 163 call sites) → `0x5FC16FB4` → `0x5FC16DDC`
    (formats `"%a[%8lu] "` when the message ends in `\n`, i.e. appends the µs timestamp) →
    `0x5FC1728C` (bllg_log) + UART.
  * `Sec.c` init @ 0x5FC0D1E4: `UARTLogBufferSize` (cfg; default/at least 0x8000, capped 0x100000),
    logs `"UART Buffer size set to 0x%x "`; allocates a separate UART log buffer (`v22[7]`).
* **XBL loader** (`xbl.elf` PH6/PH8 at VA 0xC22xxxx/0xC27xxxx — NOT in the FV): holds the
  banner strings `"Format: Log Type - Time(microsec) - Message - Optional Info"` /
  `"Log Type: B - Since Boot(Power On Reset),  D - Delta,  S - Statistic"` (file 0x53721/0x537c1
  → VA 0xC277A71/0xC277B11) and references `0x62000000` (file 0x57cd6). This is the LK-style
  boot-logger that writes the header/banner. Its exact per-boot behaviour (does it reset
  `[0x62000004]`?) was **not** resolved — the IDB for `xbl.elf` in IDA only contains the FV
  modules (0x10001000-based), not the loader segments.

**How ABL's own messages reach BLLG (empirical):** the captured text contains ABL fastboot lines
(e.g. `"Fastboot: Initializing...\r\n[ 2094290] "` at 0x1DED, `"Fastboot: Processing commands"`
at 0x1E91, ABL's `"kernel addr not correct."` at 0x1E14). Chain (static):
ABL `sub_2824C` = *PeiDxeDebugLibReportStatusCode/DebugLib.c* → `sub_40DD8` → status-code runtime
protocol → `RscRtDxe` (033) → `SCHandlerRtDxe` (036) `SerialStatusCodeWorker` → **SerialPort
protocol GUID `bc ea da be 70 5e 66 4d 97 33 21 3d 07 2b 9d 04`**
({BEDAEABC-5E70-4D66-9733-213D072B9D04}) → provider = **XBL core TE** (installs it at
`0x5FC16710`, locate at `0x5FC28A24`, interface struct at `0x5FC3C248`, table `0x5FC35300`) →
XBL print chain → `bllg_log` → `0x62000000`. (The GUID is in `036_pe32.bin` at 0x6068, ref.
0x3FB0; `ArmCpuDxe` locates the same GUID via `sub_7E30` → `unk_B068`, interface +0x18, write fn
at +0x10, `sub_5E0C`.)

## 2. Log regions / IDs; what `oem get_bk_log` returns exactly

`oem get_bk_log` → handler **0x3D1C0** (command table @0x54180..0x54210, 16-byte entries
{handler u64, name ptr u64}; name `oem get_bk_log` @0x52943; `vsm get-log` → 0x3F4F4 → replies
`"not support yet"`, no log read).

Handler sequence (matches the live capture in `agents_out/fastboot_live/bklog_raw.log`):
1. `*(u32*)0x62000000 == 0x474C4C42` ("BLLG") else reply `"magic not match."`.
2. Upload header `"UPLOAD_DATA_%08x_%a"` with **0x100000**, `"bl_log.bin"` → 64-byte
   `UPLOAD_DATA_00100000_bl_log.bin`; then `for (i=0; i>>20==0; i+=0x8000)` sends 0x8000-byte
   chunks from `0x62000000+i` → **always exactly 1 MiB, no bounds input, no gating**.
3. Checksum: `0x55AA55AA + u32[0x62000048] + u32[0x6200004C] + u32[0x62000050] == u32[0x62000054]`
   (seed 1437226410 = 0x55AA55AA confirmed). Mismatch → `"kernel addr not correct."` (observed
   live; captured header has 0xef5ddf67/0xb7b7ff3e/0xfbfdffff/0x7fffbf6e → sum 0xF8BE344E ≠
   0x7FFFBF6E, so no kernel log was attached in fastboot). Same check at boot in `sub_3A990`
   (prints `"kernel addr not correct."` at t=2094332 µs right after fastboot init; if OK:
   `CopyMem(qword_6B408, [0x62000048], [0x62000050])`, gBS+0x160).
4. If OK: uploads `kern_log.bin`, size `[0x62000050]`, from ABL buffer `0x6B408`.

Captured 1 MiB layout (`bl_log.bin`):
* `0x00000–0x0007F` header: `BLLG` | len `0x1F69` (8041) | ptr `0x62000080` | `0x620F0000` at +0x10
  | zeros | +0x38 = 0 | +0x3C = 1 | +0x48..+0x54 = kernel ptr/size/cksum (garbage in fastboot).
* `0x00080–0x01FE9` text log, record = `"\r\n[ <µs>] \x00<message>"`; banner + `S - ...` stats +
  ALL stages' messages (XBL, DXE drivers, ABL fastboot), µs timestamps 648178 … 1287219394.
* `0x40000–0xF0000` a **second BLLG-like block** (magic `0x474C4CC2` at 0x40000, len 0x2577,
  ptr 0x62000000/0x620F… ), content = a partially corrupted copy of the same log text; writer not
  identified (likely the "UART log buffer" / shadow copy). Not produced by the code above.
* `0xF0000–0x100000` **PKLG** ("wt_panic_key_log", magic `0x474C4B50` at 0xF0000, 64 KiB), no
  strings inside.

PKLG is checked/cleared only in `sub_410D4` ("wt_panic_key_log"), called solely from `0x19F40`
inside the **Linux boot** cmdline builder (`" androidboot.bootreason="`): reads BLLG header
`[0x62000038]=="INIT"/0` → `"WARM-RESET"` else `[0x62000018..]`; if PKLG magic matches wipes
`0x620F0004..0x620F000C`, `0x620F000C..0x620F0020`, `0x620F0020..0x62100000` (keeps magic);
else logs `"wt_panic_key_log magic not match.."`. Because fastboot mode never runs the Linux-boot
path, PKLG is **not** wiped and is still readable via `oem get_bk_log` at offset 0xF0000.

## 3. Exception vectors & handlers — what happens on a fault inside ABL

* **ABL installs no vector table** (no `MSR VBAR_ELx` anywhere; only generic SCTLR/DAIF helpers at
  0x2B33C–0x2B6xx). `0x5FF8C000` ("CPU Vectors" in the XBL memory map, 0x1000) is not referenced
  by ABL.
* **ArmCpuDxe** (`005_pe32.bin`, FV; also in xbl_fv) contains EDK2 ArmPkg `ArmExceptionLib` +
  `DefaultExceptionHandler` (strings at 0x8BC8/0xA682; constant `0x5FF8C000` present once) —
  i.e. the EDK2 vector table at `0x5FF8C000` with the default AArch64 sync handler.
  * handler `sub_76D0` prints, via `sub_2518` (AsciiSPrint/format) and `sub_5E0C` (the SerialPort
    protocol → XBL core serial → **bllg_log**):
    `"\n\n%a Exception at 0x%016lx\n"` (type from table `off_AC40`, PC),
    `"PC 0x%012lx (0x%012lx+0x%08x) [ 0] %a\n"` (**PC + module base + offset + module name**),
    `X0..X30`, `V0..V31`,
    `"\n  SP 0x%016lx  ELR 0x%016lx  SPSR 0x%08lx  FPSR 0x%08lx\n"`,
    `"\n ESR 0x%08lx          FAR 0x%016lx\n"`, `"\n ESR : EC 0x%02x  IL 0x%x  ISS 0x%08x\n"`,
    the fault-class string(s) (`"Data abort"`, `"Instruction abort"`, …), `"Stack dump:"` and
    8×(4 qword) stack rows (`"%c %013lx: %016lx %016lx %016lx %016lx"`).
  * then it **does not reset**: it hits `sub_261C("DefaultExceptionHandler.c", 0x127,
    "((BOOLEAN)(0==1))")` → `B .` dead loop (recursive fault → `"Recursive exception occurred
    while dumping the CPU state"` + dead loop `sub_7418`).
  * `sub_5DCC`/`sub_7E30` in ArmCpuDxe locate the **same SerialPort GUID**
    (bytes at `0xB068` = `bceadabe705e664d9733213d072b9d04`) → interface+0x18, write fn at +0x10.
* XBL core's own LK-style exception handler also exists in `002_te.bin` (strings: `"iframe %p:"`,
  `X0..X30/PC/SP/SPSR`, `"data fault: @ %llX PC at 0x%llX, FAR 0x%llX, iss 0x%X (DFSC 0x%lX)"`,
  `"unhandled synchronous exception"`, `"MMU Fault, Table walk for : 0x%llX"`, `"recovery
  attempted for : %llu us"`) — active only while the XBL core's own vectors are in VBAR; not the
  state during ABL (ArmCpuDxe's vectors are). Its output would go through the same logging chain.

**Answer to (3):** a Data Abort from a corrupted pointer in ABL is caught by the EDK2
DefaultExceptionHandler, which formats full state (PC/ELR/FAR/ESR/SPSR/SP/X0–X30/stack + module
base+name for PC) and pushes it through the SerialPort protocol → XBL core print → **BLLG text**
(the same sink empirically proven for ABL's `Fastboot: …` lines) — and then hangs in a dead loop
(no reset, no register store to IMEM/SMEM by the handler itself).

## 4. Remote-reachable crash/reset paths; state surviving reset

* Fault in ABL (any corrupted pointer dereferenced by a fastboot command — e.g. a corrupt
  cmdlist/getvar node) → EDK2 handler dump → BLLG text → dead loop. Watchdog: boot log has
  `"HW Wdog Setting from PCD : Disabled"` ([1219514]); ABL also has
  `"Fastboot: Couldn't disable watchdog timer: %r"`; FV has `QcomWDogDxe`/`WatchdogTimer`. So no
  automatic WDT reset is expected → device hangs until a manual long-power-press (PON).
* Surviving the reset: the BLLG buffer is plain DDR (`WtShareMem`, reserved/no-map). `bllg_log`
  keeps `len` if magic valid, so a warm reset that does not re-init DDR would preserve the text;
  but the XBL loader's boot banner path runs at every boot and whether it resets `len` at boot is
  **not resolved** — this decides whether the crash text is readable *after* the reboot.
* PON/reset reason lives in PMIC PON regs (read by ABL `sub_4129C`, mapped through table
  `0x5C138`) — no addresses. PKLG is a 64 KiB "panic key log" region readable in the same dump
  (offset 0xF0000) and wiped only on the Linux-boot path — content is not documented in ABL code
  beyond magic/wipe; no writer found in ABL/XBL FV, so not a known fault-register sink.
* No evidence of any fault-register (PC/FAR) persist to IMEM/SMEM, and no qcom "dump download
  mode" path in ABL/XBL FV strings examined (`dump` strings are unrelated). The EDK2 handler
  prints only; the status-code memory table (SCHandlerRtDxe MemoryStatusCodeWorker,
  0x2000C-byte pool) is separate and not fastboot-readable.

## 5. Verdict + confirming experiment (when phone recovers)

**Verdict: conditionally feasible, not yet proven (static chain is strong; two links untested).**
The oracle shape is: fault in ABL → EDK2 DefaultExceptionHandler → serial protocol → XBL
`bllg_log` → 1 MiB `oem get_bk_log` text → gives **PC, module base of the faulting PC (ABL
LinuxLoader module), ELR, FAR, SP, X0–X30, ESR, stack**. That is strictly more than aomsin2526's
UART crash dump. Blocking unknowns: (a) runtime proof that the ArmCpuDxe handler's output really
lands in BLLG (very likely — identical SerialPort protocol path as the already-observed ABL
DebugPrint lines); (b) whether the text survives the reset until `oem get_bk_log` can be issued
(loader banner/len re-init question); (c) the dead loop means the reset is manual/PON (DDR
content may be lost). Also the endgame still needs a fault *reachable from the overflow* (a
pointer you can corrupt to a chosen address to make the fault PC/FAR leak useful).

**Confirming experiment (do NOT run while phone is unavailable):**
1. Boot to fastboot; `oem get_bk_log` → save `pre.bin` (baseline: `len` at +4 = L0, text at 0x80).
2. Cause a *controlled*, non-destructive ABL fault reachable remotely — e.g. the simplest known
   trigger: send a fastboot command that dereferences a corrupted node, or use a bad
   `getvar:`/`oem` argument that is known to fault; record the device behaviour (hang vs reset).
3. Power-cycle (long-press); boot to fastboot again; `oem get_bk_log` → save `post.bin`.
4. Compare: search `post.bin` text for `"Exception at 0x"`, `" ESR 0x"`, `"Stack dump:"`; check
   whether `pre.bin` text is still present / `len` grew (warm vs cold). If the dump appears →
   oracle works: PC/ELR/FAR/module base are readable after reset; test the *no-reset* variant by
   checking whether any shell command remains alive after the fault (expected: dead loop).
5. If the text is wiped on boot: try the same with a warm reset path (e.g. a reset triggered
   without PON) and check `len` persistence — if the loader resets it every boot, the oracle is
   dead for post-reboot reads (only UART would remain, unavailable here).

## Evidence index
- `root/firmware/abl_unpacked2/abl_pe.efi` (IDA DB): cmd table 0x54080–0x54210; `oem get_bk_log`
  handler 0x3D1C0 (blob 0x3CCC4): 0x3D2E0 magic, 0x3D394 seed; boot copy `sub_3A990`; `sub_41020`
  @0x41048; `sub_410D4` @0x410E4; `sub_2824C` DebugLib→ReportStatusCode; no VBAR.
- `root/firmware/xbl_unpack/abl_unpacked2/002_te.bin` (IDA DB base 0x5FC01000): `bllg_log`
  0x5FC1728C; print chain 0x5FC17B74/0x5FC16FB4/0x5FC16DDC; serial GUID 0x5FC35240, install
  0x5FC16710, locate 0x5FC28A24; Sec.c 0x5FC0D1E4.
- `agents_out/_r3_56/armcpudxe_005_pe32.bin` (IDA DB): DefaultExceptionHandler 0x76D0; strings
  0xA0CD..0xA6xx; serial locate 0x5DCC/0x7E30, GUID @0xB068; dead loop 0x7418/0x7CCC.
- `agents_out/_r3_56/schandler_036_pe32.bin` (IDA DB): serial GUID @0x6068, ref 0x3FB0.
- `root/firmware/xbl.elf`: PH16 (0x79D00) = xbl_fv.bin; loader banner strings at PH8 file
  0x53721/0x537c1; 0x62000000 refs at file 0x57cd6 etc.
- `agents_out/fastboot_live/bl_log.bin`, `bklog_raw.log`: live capture (pre-overflow) — header,
  text, 0x40000 shadow block, PKLG at 0xF0000, checksum failure.
- Prior: `root/abl_dec/agent_leak_findings.md` §4 (BLLG producer), `debug_state.md` ledger,
  `agents_out/r2_70_cve1931_repos.md` §10.2/§11, `r2_71_cve1931_writeups.md` (aomsin crash oracle).
