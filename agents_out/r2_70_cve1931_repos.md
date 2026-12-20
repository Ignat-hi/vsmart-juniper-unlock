# r2_70 — CVE-2021-1931 public exploit repos: endgame techniques vs. juniper

Status: **host-only research, device not touched** (no adb/fastboot/USB). Repos cloned into
`refs/cve_2021_1931_repos/<name>` (gitignored at `.gitignore:58`). Nothing in the workspace was
modified except this report. 10 repos analyzed (8 requested + 2 extra search hits).

Local juniper facts assumed as given (not re-derived here): locked; ABL build 2020-12-08; live
CVE-2021-1931 phase 1 PASS — after every fastboot reply ABL re-arms a 16 MiB bulk-OUT into a 1 MiB
RX buffer (global `qword_6B378`), giving a host-controlled linear write over
`[X+0x100000, X+0x1000000)` (15 MiB "window", X = RX base); X ≈ 0x9FE51xxx/0x9FE52xxx (low world)
or +0x2A7000 (high world). Window contents: a 16 KiB UsbDeviceDxe control buffer (inert), pool
pages, the 1.5 GiB fastboot download buffer (size 0x5FE03000, allocated first at the top of the
highest conventional block below 4 GiB), leaked per-partition temp buffers (inert). Live Oracle A
(8192 candidates, node at window offset `C = 0x18+0x80·i`, payload index `0x100000+C`, payload
limit 0x200000) missed everywhere; zeroing the first 1 MiB of the window left all 190 getvar nodes
and the command list intact. ABL PE image believed at ~0x58900000 (≈1.2 GB below X, outside the
window).

Legend: **QUOTED** = read from repo code/docs this round; **DERIVED** = arithmetic on local facts,
not a repo quote; **SPECULATION** = untested proposal.

---

## 0. TL;DR

Every public CVE-2021-1931 endgame belongs to one of two families:

* **Family A — overflow reaches the ABL image itself (8 of 9 real repos).** The RX buffer is followed
  within 1–15 MiB by the running LinuxLoader/ABL PE image. Host sends `0x100000` filler bytes, then
  a byte-exact (or truncated, first `0x68C34`/`0x37780`/`0x3F1A0` bytes) copy of the **stock PE**
  with a handful of instruction patches. **No address is needed at all**: the copy lands at the PE's
  own place in RAM. A later fastboot command (`getvar:all`, `flash:unlock_token`, `oem unlock`)
  enters the patched handler. Persistence is via RPMB (unlock flag / bootmode FACTORY) or via a
  signature-check bypass followed by the stock unlock command.
* **Family B — overflow reaches a heap object (`aomsin2526/xperia_5_bl_unlocker_poc` only).** The
  window contains a DXE heap structure (`UFSDxe` RPMB listener protocol pointer). Overwrite that
  pointer to a fake protocol struct planted inside the overflow data → hijack the RPMB callback to
  an existing "bit-clear" gadget in `ClockDxe` → get a 32-bit AND-clear primitive → arbitrary
  write (to pre-0xFF-filled RAM) → forge `FASTBOOT_CMD` nodes and truncate the cmdlist head pointer
  to point at them → run the stock `oem unlock` handler. Requires **absolute addresses** for 5+
  objects; leaks come from a UART log (module bases) and from crash dumps (FAR/PC).

**Juniper matches neither family directly.** The window holds no ABL image (Family A dead), and no
function-pointer-bearing heap object was found in the 1 MiB of window that was probed (Family B not
yet demonstrated). Family B is the only structurally relevant public endgame; its *pattern* (plant a
fake struct in the controlled RX buffer, point a window-resident pointer at it, call an existing
gadget) is transferable in principle. Details and ranked ideas in §11–§12.

---

## 1. j4nn/xperable — the most complete exploit (Sony Xperia, p114 / p118)

* URL: https://github.com/j4nn/xperable
* HEAD: `0bf7060` — 2026-01-17 22:29 +0100 ("fix segfault bug that could happen in rare fail code
  path of test5")
* Language: C + C++ (libusb; PE relocator in `pe-load.cpp`)
* Targets: Sony Xperia p114 (SO-01M, Xperia 5) and p118 (SO-02M? Xperia 5? — both SM8150-era),
  `getvar:version-bootloader` string selects target (`xperable.c:126-145 set_xperable_target`).
* Per-target constants (`target-p114.c:8-13`): `p114_offset = 0x30`, `p114_size = 0xf3f880`,
  `p114_test3_hitadj = -0x97ffedb3LL + 0x28E64LL - 4LL`, `p114_stage1_cont = 0x28DC8`,
  `p114_test4_cmd = "flash:fb"`. p118 (`target-p118.c:8-13`): `p118_offset = 0x2a7000`,
  `p118_size = 0x400f90`, `p118_test3_hitadj = -0x97ffecddLL + 0x322D8LL - 4LL`,
  `p118_stage1_cont = 0x32278`, `p118_test4_cmd = "flash:fb"`.

### Technique

**Two-stage exploit; addresses are leaked, not assumed.**

Stage 1 = **self-locating spray** that needs no addresses. `p114_setup_test2` puts a 0x80-byte
self-contained AArch64 block every 0x80 bytes; each block computes its own address from `LR`
(`bl/adr/sub`), and scans a page for a magic instruction word `0x97ffedb3` (p114;
`target-p114.c:11`) / `0x97ffecdd` (p118; `target-p118.c:106` comment: *"code 'DD EC FF 97' at
0x322D8 to return fastboot fail response"*) — a `bl` inside the "return fastboot FAIL response"
path. The sprayed code then **crafts the fastboot response string in the command buffer** to make
ABL echo back data it computed:

* `test2` (`xperable.c:296-355`): builds `"vxyz%06x-"` (`xperable.c:340`), matches it against the
  response after the first `'-'` (`xperable.c:338`), and prints
  `"distance = 0x%06x + 0x%02x (offset was 0x%02x)"` (`xperable.c:345-346`) — a probe for the
  distance between the USB buffer and the LinuxLoader image.
* `test3` (`xperable.c:357-413`): parses **two u64s after `':'`** in a FAIL response
  (`xperable.c:397-401`): `addr = *(u64*)(p+1) + test3_hitadj; base = *(u64*)(p+1+8) - 0x97ffecdd
  - 0x322D8;` → prints `"distance … hit from … base = 0x%06x"`. The sprayed code placed those two
  absolute addresses into the string; this leaks **LinuxLoader base**.

Stage 2 = **patch the running ABL**, then use it. `test4` (`xperable.c:416-496`):
`load_pe(fname, txbuff, ..., 0, &payloadsize)`; `setup_test4` writes `payloadsize`,
`stage1_cont` and the offset of the global `fastboot_download_512MB_buffer_ptr` (`0xFB658` on p114,
`target-p114.c:137`; `0x10F768` on p118, `target-p118.c:211`) into the spray at `+0x74/+0x78/+0x7c`.
Host sends `download:%08x` with `payloadsize+16` and transfers `size` bytes (overflows into the
image). The patched stage-1 code writes `x15 = base + 0x11111111` and stores it (`stp x15,x12,[x19]`)
so the reply's `rxbuff[0] == 0x11`; host then recovers the **LinuxLoader base**:
`if (rxbuff[0] == 0x11) { addr = *(uint32_t *)&rxbuff[0] - 0x11111111; add_module_addr("LinuxLoader", addr); }`
(`xperable.c:453-457`). Then `load_pe(fname, txbuff, ..., addr, NULL)` **relocates** the stock PE to
`addr` (rebuilds it at the real load address), `target->patch_abl(txbuff, abl_patch_ext)` patches
it, and the host sends the payload again (via `fbusb_bufcmd` after a `"download:"` prefix), then
`strcpy(txbuff, "flash:fb")` and `sscanf(rxbuff, "%x/%x", &addr, &offset)` to read the
**LinuxLoader base + USB buffer base** (leak is emitted by the patched code; `"flash:fb"` is the
trigger; `p114_setup_test4` / comment at `target-p114.c:178` `p114_patch_abl`).

**What `p114_patch_abl` (`target-p114.c:178-407`) installs** (equivalent in
`p118_patch_abl`, `target-p118.c:343+`):

* Restores the original `fastboot_download_512MB_buffer_ptr` after pointing it at **LinuxLoader base**
  (`target-p114.c:194-199` comment: *"restore original value of fastboot_download_512MB_buffer_ptr
  stored previously into usb command buffer +0x11 (x19 now points after flash: cmd, i.e. 0x06+0x0b=0x11)"*)
  → the `download:` handler now writes into ABL code memory → **arbitrary write into the ABL image**.
* Patches `erase:` to accept `erase:0xHEXADDR` / `erase:0XHEXADDR` ("write/upload-mode read"),
  giving **arbitrary R/W** (`abl_set_addr` at `xperable.c:610`, `abl_mem_rw` at `xperable.c:659`;
  `p114_patch_abl` l.234-256). This is how later tests read/write any address.
* Patches the **`oem unlock`** handler (`target-p114.c:220-232`): reads the char after `oem unlock `
  (`'X'`→0, `'Y'`→1), writes the state byte at `struct+13`:
  `adrp x1,#0xa6000; add x1,x1,#0xb78; strb w2,[x1,#13]` (0xF3B78 on p114; 0x107CD8 on p118,
  `target-p118.c:404`), then `mov w2,#0x998; mov w0,#1; bl #-0x35d18` — comment:
  *"commit the changes to rpmb"* (`target-p114.c:228-230`), then `b #0x154`.
  So on p114, `oem unlock X` / `oem unlock Y` directly sets (locked/unlocked) and persists.
* `test6` patches `VerifiedBootDxe` (read module base from the log, `get_module_addr(dev,
  "VerifiedBootDxe", &addr)` at `xperable.c:917`, patch `vbcode+0x25FC` `b` to skip image
  verification, `target-p114.c:411-415`); `test7` forces orange (`mov x3,#1`); `test8` two kernels
  (README l.173-204).
* `abl_read_logbuf` (`xperable.c:770`): reads `LOGBUF_ADDR 0x9FFF7000`, `LOGBUF_SIZE 0x8000`
  (`xperable.c:154-155`) via the `erase:` R/W primitive and parses lines `" - 0x... [ n] NAME.efi"`
  into `modules[]`; `get_module_addr` (`xperable.c:842`) looks one up. **Module base addresses come
  from the ABL log, not from a leak.**

### How addresses are obtained

1. Stage-1 spray needs none (LR-relative self-location; magic scan for the FAIL path).
2. `test2` (brute offset, response-string echo) / `test3` (u64 echo → distance + LinuxLoader base)
   / `test4` (`0x11111111` marker → LinuxLoader base).
3. All later module bases (VerifiedBootDxe etc.) from the in-RAM ABL log at fixed 0x9FFF7000.

### Window contents

RX/USB buffer is followed by the LinuxLoader image (p114: distance ~0xf45000; p118: ~0x3fa000;
README example `test4` output "LinuxLoader @ 0x98dc0000 patched successfully (usb buff @
0x97e85000, distance = 0x00f3b000)", l.230). Filler is 0x30 bytes of the send prefix (offset = 0x30
on p114; the first 0x30/0x2a7000 bytes are the "download:..." command and filler).

### Trigger / finalization

Trigger = a normal fastboot command (`flash:fb`) after the patched copy is in place; then `oem
unlock Y` writes the state byte and calls the stock "commit to RPMB" function. Persistence = RPMB
via ABL's own VB state call (`mov w2,#0x998; mov w0,#1; bl`).

### Assumptions that would NOT hold on juniper

* That LinuxLoader sits within 15 MiB above the RX buffer at a quasi-fixed distance — juniper's ABL
  is at ~0x58900000, ~1.2 GB below X.
* That the overflow can overwrite the ABL image code, and that the image bytes in RAM equal the
  stock PE (the copy replaces it).
* That the fastboot response buffer/echo path can be hijacked by the spray (needs the spray to
  actually execute inside ABL — lives in the image).
* That an ABL log at a fixed address (0x9FFF7000) is readable by the `erase:` primitive.
* The p114/p118 offsets, magic words, buffer-ptr globals, state-struct offsets: all build-specific.

---

## 2. darknight1050/quest-bootloader-unlocker (Oculus Quest 1/2)

* URL: https://github.com/darknight1050/quest-bootloader-unlocker
* HEAD: `8dd7a25` — 2026-11-20 18:09 +0100
* Language: C# (.NET, LibUsbDotNet); VID 0x2833, PID 0x81.
* `Patches.cs:13-61`: per-build patch tables. Quest 2 build `16476800118700000`:
  `0x3f1a0 ← b6 00 00 14` (one instruction: `c9 04 00 54` = `b.ls +0x98` → `b6 00 00 14` = `b +0x2d8`,
  unconditional verification bypass). Quest 1 `16476800119700000`: `0x3777c ← b6 00 00 14`; Quest 1
  `15849800125100000`: `0x3767c ← b6 00 00 14`; Quest 2 `12018400103000000`: `0x3e014 ← b6 00 00 14`;
  Quest 2 `9248600200800000`: 4 edits at `0x3e4c8..0x3e534` (`21`, `b`, `mov x8`, `mov x9`).
  All with `Overflow = 0x100000`.
* `Program.cs:64-84`: builds `buffer = Enumerable.Repeat((byte)0x0C, Overflow + end).ToArray()`
  (0x0C filler), `File.ReadAllBytes(pe)`, `ApplyTo(ref firmware)` (bytes patched into the PE copy),
  `Array.Copy(firmware, 0, buffer, Overflow, end)`, then **single bulk write** `device.Write(buffer)`;
  `Thread.Sleep(100); device.ReadS();` then `device.WriteS("flash:unlock_token")`; `ReadS()`.
  `test` mode (`Program.cs:124`): 0x0C × (0x100000+0xFFFFF).
* `FastbootUsbDevice.cs:68-75`: `_writeEndpoint.Write(buffer, 10000, out bytesWritten)` (one
  transfer, EP 0x01).

**How addresses are obtained:** none. The payload is the stock LinuxLoader PE (extracted from the
build's `abl` image, file `q2_*.pe`/`q1_*.pe` referenced by name; no .pe tracked) placed at the
offset where the bootloader already executes it. Min overflow = 0x100000.

**Window contents:** RX buffer directly followed by the LinuxLoader PE image in RAM at +0x100000.

**Trigger:** `flash:unlock_token` after the write. **Finalization:** the patched verification branch
makes the stock `flash:unlock_token` unlock path succeed; persistence is the normal fastboot unlock
(RPMB/device state via ABL's own unlock flow).

**Juniper-breaking assumptions:** LinuxLoader at RX+0x100000 (same +0x100000 filler as Key2);
byte-exact stock PE present in RAM; `flash:unlock_token` exists in ABL.

---

## 3. darknight1050/quest1-bootloader-unlocker-web (WebUSB, Quest 1)

* URL: https://github.com/darknight1050/quest1-bootloader-unlocker-web
* HEAD: `7f34276` — 2026-09-17 21:28 +0200
* Language: TypeScript + Vite (WebUSB), plus `binaries/` (bootctl_shim, ionstack) and slot
  backup/downgrade helper scripts (`src/lib/flow.ts`, 1652 lines).
* `src/lib/abl.ts:34-37`: `OVERFLOW = 0x100000`, `FILLER = 0x0c`. `abl.ts:68-82`:
  `PATCH_16476800119700000 = [{offset: 0x3777c, expect: [0xc9,0x04,0x00,0x54], replace:
  [0xb6,0x00,0x00,0x14]}]` with the comment: *"`c9 04 00 54` is `b.ls +0x98`, the branch that skips
  past the failure path when verification succeeds. Replacing it with `b6 00 00 14` (`b +0x2d8`)
  makes that jump unconditional, so verification never fails. This one edit is the whole unlock
  patch."* Same for Quest 2 at 0x3f1a0 (`abl.ts:85-99`).
* `abl.ts` docstring l.1-19: extraction chain `abl.img` → ELF32 PT_LOAD@0x3000 → FV → LZMA → inner
  FV → LinuxLoader PE32. `applyPatch` validates `expect` bytes before writing.
* `buildUnlockPayload` (`abl.ts:360-372`): `new Uint8Array(OVERFLOW + end).fill(FILLER);
  payload.set(patchedPe.subarray(0, end), OVERFLOW)` — comment: *"Overrunning the receive buffer by
  exactly this much lands the patched copy where the bootloader will execute it."*
* `src/lib/fastboot.ts:198-210`: `writeRaw(data, …, chunkSize = 16*1024)` → loop of
  `device.transferOut(outEndpoint, chunk)`; `performUnlock` (`fastboot.ts:625-685`): `writeRaw`,
  `readPacketOrTimeout(3000)`, `device.command("flash:unlock_token")`. State read via
  `getvar:unlocked` + `oem device-info` (`fastboot.ts:574-618`); reboot via `reboot-bootloader`;
  `oem reset-rollback-indexes` (`fastboot.ts:525-551`).
* `flow.ts` (README procedure 1-13): rolls back the inactive slot's boot chain to a vulnerable
  build first, then unlock, verify (`Device unlocked: true`), restore slot.

**Addresses:** none (same family-A trick). **Window:** LinuxLoader PE at +0x100000.
**Trigger:** `flash:unlock_token`. **Finalization:** stock unlock path; verify then `oem
reset-rollback-indexes`.

**Juniper-breaking assumptions:** same as §2, plus the whole "downgrade inactive slot to a
vulnerable ABL" pre-step is unnecessary on juniper (our ABL is already vulnerable) and unavailable
(VSM server dead, no signed firmware).

---

## 4. starseed12345/QuestStack (Quest 1/2 unlock app)

* URL: https://github.com/starseed12345/QuestStack
* HEAD: `7f943f8` — 2026-08-28 14:08 +0200
* Language: C# (desktop app) + bundled `GhostLock`/ionstack root + A/B slot workflow.
* `BootloaderUnlocker.cs:7`: `OverflowSize = 0x100000`. `BootloaderUnlocker.cs:9-22`:
  `PatchProfiles` for build `15849800125100000` (offset `0x3767c`) and `16476800119700000`
  (`0x3777c`), `ExpectedBytes: [0xc9,0x04,0x00,0x54]`, `PatchBytes: [0xb6,0x00,0x00,0x14]`.
* `BootloaderUnlocker.cs:174-176` (`BuildPayload`): `Enumerable.Repeat((byte)0x0c, OverflowSize +
  loaderBytesNeeded)`, `Array.Copy(loaderContainer, peOffset, payload, OverflowSize,
  loaderBytesNeeded)`, then patch bytes at `OverflowSize + profile.PatchOffset`.
  `FindLinuxLoaderPe` (`BootloaderUnlocker.cs:187-204`): scans for `'MZ'` whose `+PatchOffset`
  matches expected/patched bytes. `loaderBytesNeeded = profile.PatchOffset + patchLen`.
* Unlock sequence (`BootloaderUnlocker.cs:24-117`): `device.ClearReadBuffer()`, `device.Write(payload)`
  → `ReadResponse(2000)` → `ClearReadBuffer()` → `WriteCommand("flash:unlock_token")` →
  `ReadResponse(5000)` → poll `Device unlocked` == `"true"` via `GetDeviceInfo` (`WaitForUnlockedState`).
* `FastbootUsbDevice.cs:61-91`: `_writer.Write(data, 10_000, out transferred)` single write,
  requires `transferred == Length`; VID 0x2833 PID 0x81.
* README: full 1-17 workflow: detect, verify, GhostLock/ionstack root, backup inactive slot, flash
  vulnerable boot firmware to the inactive slot, switch slot, reboot fastboot, CVE-2021-1931
  unlock, verify, restore slot, factory reset. Supports Quest1 `49845030443200410`, Quest2
  `50670960048600150`.

**Addresses:** none. **Window:** LinuxLoader PE at +0x100000. **Trigger:** `flash:unlock_token`.
**Finalization:** stock unlock, verified via fastboot; persistence is the normal unlock state.

**Juniper-breaking assumptions:** same as §2/§3; slot downgrade path irrelevant/unavailable.

---

## 5. BotchedRPR/kibo — BlackBerry KEY2 (SDM660) tools

* URL: https://github.com/BotchedRPR/kibo
* HEAD: `bbed4e9` — 2026-03-14 11:18 +0100
* Language: C (libusb). BB VID 0x0FCA, KEY2 PID 0x8040.
* `src/exploit.c:14-84` patch tables (big-endian opcode values, `apply_patch` at `src/exploit.c:143`
  writes bytes MSB-first):
  * `defuse_wipelib` (`:14-20`): `{0x201c, 0x000080d2}` "bl FactoryWipe -> b 0x1f04";
    `{0x66d6c, 0xa568fe17}` "b #0x1000"; `{0x66d70, 0xc0035fd6}` "ret".
  * `unlock` (`:22-41`): `{0x1f0c, 0xe0ff9f52}` "csel 100 or 0 -> mov w0,#0xffff" (boots counter
    0xffff = Expiry Disabled); `{0x0041be0, 0x06000014}` disable "Flashing unlock is not allowed";
    `{0x417f8, 0xdffdff17}` trigger; `{0x1bc6c, 0x930400b5}` "Disable BbryKeys";
    `{0x4d084,0x20008052}` `mov w0,#1`; `{0x4d088,0x01008052}` `mov w1,#0`;
    `{0x4d08c,0x83d3fe97}` `bl switch_bootmode`; `{0x4d090,0x40008052}` `mov w0,#2`;
    `{0x4d094,0x1bd5ff97}` `bl 0x42500` (reboot).
  * `unlock_le` (`:43-57`): `{0x1f0c, 0xe0ff9f52}`; `{0x417f8, 0x20008052}`; `{0x417fc, 0x01008052}`;
    `{0x41800, 0xa601ff97}` `bl switch_bootmode`; `{0x41804, 0x40008052}`; `{0x41808, 0x3e030014}`.
  * `lock` (`:59-70`) same trigger with `mov w0,#2`; `rtas` (`:72-76`) `{0x21bfc, 0x15008052}`.
* `sendOverflow` (`src/exploit.c:179-202`): `calloc(1, 0x100000)` zeros,
  `libusb_bulk_transfer(dev, FB_BULK_OUT_ENDPOINT, zero_buf, 0x100000, &transferred, 100)`.
* `doGenericExploitPath` (`src/exploit.c:204-253`): `msleep(500)`; bulk-in 0x2800; `sendOverflow`;
  `libusb_bulk_transfer(dev, FB_BULK_OUT_ENDPOINT, loader, 0x68c38, &tsfd, 3000)` ("Sending payload");
  `msleep(500)`; bulk-in 0x2800; if trigger: bulk-out `"getvar:all"` (`cmd_len = strlen`,
  `:209, 242-250`).
* `do_unlock` (`src/exploit.c:329-387`): load LinuxLoader from `ldr/acq160.exe` / `act575.exe` /
  `aca360.exe` (`include/kibo/exploit.h` RELATIVE_* names; stock 0xCA000 PE), apply patches,
  `doGenericExploitPath(dev, src.data, true)` → "Confirm unlock on your device, and enjoy!".
* `src/main.c:151-174`: before exploiting: `reboot-bootloader` (`prepare_for_exploit`), wait for
  reconnect — *"Rebooting device to clear the fastboot buffer..."*.
* `src/device.c:124-138`: `device_supports_kibo` requires `bcVer == bcVer_alt` (A/B both same
  bootchain) except ACA360.

**Addresses:** none (stock PE + instruction patches; patch sites all < 0x68C34 so the truncated
0x68C34-byte copy covers them: doc §2, see stanw47). **Window:** LinuxLoader image at +0x100000.
**Trigger:** `getvar:all` (hits the patched `bootmode` info handler → `switch_bootmode(1,0)`).
**Finalization:** `switch_bootmode(1,0)` writes **bootmode 1 (FACTORY)** to RPMB and reboots
(`bl 0x42500`); boot-counter patched to 0xffff; `BbryWipeLib` defused.

**Juniper-breaking assumptions:** LinuxLoader at +0x100000; `getvar:all` hits the patched handler;
switch_bootmode/bootmode semantics are BlackBerry-specific (juniper's answer is the state block
`0x6A978`/byte `0x6A985` + `RWDeviceState`, not bootmode → see r2_21).

---

## 6. stanw47/Blackberry-Key2-Research — documentation only (verifies kibo + Windows tool)

* URL: https://github.com/stanw47/Blackberry-Key2-Research
* HEAD: `a890fbf` — 2026-12-18 19:15 -0500
* Language: docs (Markdown), JSON devmap, IL disassembly (`exploit/key2-unlock/il.txt`,
  `il.res`); no payload binaries tracked.
* `docs/KEY2-unlock-mechanism.md:13-31` TL;DR: (1) length-unvalidated fastboot write (CWE-120),
  ~1.5 MB over bulk; (2) *"The overflow target is the ABL's own code in RAM. The attacker sends
  1 MB of zeros as padding, then a byte-exact copy of the stock ABL PE image with 9 instructions
  patched"*; (3) reached only when host sends `getvar:all`; `bootmode` info handler calls
  `switch_bootmode(1, 0)` → persists boot mode 1 (FACTORY) to RPMB and reboots; (4) BbryWipeLib
  defused, "Boots Remaining" counter 0xffff; (5) `MODE: PRODUCT → FACTORY`.
* PE facts (`KEY2-unlock-mechanism.md:95-101`): stock ABL PE 827392 B (0xCA000), ImageBase 0, file
  offset == RVA, entry 0x1000, `.text VA 0x1000 size 0x95000`, `.data VA 0x96000 size 0x33000`,
  `.reloc VA 0xc9000 size 0x1000`; *"Because only the first 0x68C34 bytes are re-uploaded, and the
  maximum patch site is 0x4180B, every patched instruction is inside the sent region."*
  Pentest Partners: min overflow size 0x11bae0.
* Attack sequence (`:108-135`): `oem info` / `getvar:bb_bc_version` → `reboot-bootloader` →
  write 0x100000 zeros → write 0x68C34 patched PE → drain bulk-IN → `getvar:all` → `mov w0,#1;
  mov w1,#0; bl switch_bootmode; mov w0,#2; b 0x42500`.
* Patch table with original words (`:170-184`): 0x201c `0xd2800000`→`0xd2800000`? (mov x0,#0),
  0x1f0c `0x529fffe0` (mov w0,#0xffff), 0x66d6c `0x17fe68a5`→b, 0x66d70 `0xd65f03c0`, 0x417f8
  `0x52800020`/`0x52800040`, 0x417fc `0x52800001`, 0x41800 `0x97ff01a6`, 0x41804 `0x52800040`,
  0x41808 `0x1400033e`.
* `docs/KEY2-unlock-tool-re.md:121-148` (§5): exact Windows `BlackBerryBootUnlock.exe` sequence
  via IL: `getvar:bb_bc_version` → `reboot-bootloader` → `LoadPEFile 0xCA000` → malloc 0x68C34 +
  copy first 0x68C34 → 9 dword patches → malloc 0x100000 zero padding → write `"0"` 1 byte (tool
  quirk) → read 0x2800 → write 0x100000 zeros → write 0x68C34 patched PE → sleep 500 → read
  0x2800 → `getvar:all` trigger.
* `:203-216` §5: switch_bootmode writes mode via RPMB ("bootmode from rpmb"), mode 1 =
  factory/unlocked; patched ABL lives only in RAM; persistence comes from the RPMB state.
  `:` §7: A/B slots must both be ACQ160.

**Addresses:** none. **Window:** ABL image at +0x100000. **Trigger:** `getvar:all`.
**Finalization:** RPMB bootmode=1 + boot counter 0xffff; wipe lib defused.

**Juniper-breaking assumptions:** same as kibo.

---

## 7. FakeShell/CVE-2021-1931-BBRY-KEY2 — "temporary unsigned flashing" PoC

* URL: https://github.com/FakeShell/CVE-2021-1931-BBRY-KEY2
* HEAD: `cc0e5e5` — 2025-05-04 10:06 -0400
* Language: C (libusb); `main.c`, `160`, `575` (two PE32+ EFI ARM64 LinuxLoader payload files
  tracked in-repo).
* `main.c:104-178`: detect via `oem info` segments (Active BC Version=ACT575/ACQ160/ACI448/ACV942)
  to select `160` or `575`.
* `patch_firmware` (`main.c:180-283`): `malloc(0x68C34); fread(p, 1, 0x68C34, f)`; then 15 byte
  patches (`main.c:204-251`):
  `p[267564..267571]` = 0x4152C: `1f 20 03 d5` nop + `+4: 38 00 ff 17` b;
  `7352..7355` = 0x1CB8 `08 00 80 52` (mov w8,#0);
  `7512..7515` = 0x1D58 `13 00 80 d2` (mov x19,#0);
  `428904` = 0x68B68 `16 00 00 14` (b);
  `429104` = 0x68C30 `18 00 00 14` (b);
  `18560` = 0x4880 `23 00 00 14` (b);
  `7608` = 0x1DB8 `00 00 80 52` (mov w0,#0);
  `18872` = 0x49B8 `00 00 80 52`;
  `79892` = 0x13814 `00 28 38 91` (add x0,x0,#0xe0a);
  `6824` = 0x1AA8 `40 00 80 52` (mov w0,#2);
  `138236` = 0x21BFC `15 00 80 52` (mov w21,#0, rtas skip).
  These bypass signature checks so unsigned images can be flashed; **no unlock**.
* Upload (`main.c:253-277`): `sleep(1); write_to_adu(h,"0",1); sleep(1); collect_response;
  write_to_adu(h, zero_block, 0x100000); write_to_adu(h, p, 0x68C34); sleep(1); collect_response`.
  No trigger command.
* `write_to_adu` = raw `libusb_bulk_transfer` on the fastboot OUT endpoint.

**Addresses:** none. **Window:** PE image at +0x100000. **Trigger:** none (all patches take effect
for subsequent fastboot commands in the same session).
**Finalization:** none — in-RAM only; reboot loses it.

**Juniper-breaking assumptions:** LinuxLoader at +0x100000; the patched PE is executed after the
overflow; the specific sites are Key2-build-specific.

---

## 8. aomsin2526/xperia_5_bl_unlocker_poc — **the only heap-object-layout exploit**

* URL: https://github.com/aomsin2526/xperia_5_bl_unlocker_poc
* HEAD: `3dbe318` — 2026-11-17 12:33 +0700 (also `blu_2/blu_2.cpp`, slightly newer loop range)
* Language: C (libusb) + C++ (MSVC) variant. Target: Sony Xperia 5 Docomo SO-01M P42, SM8150.
* README: *"Can't use as is, since memory address maybe different for each device / archival
  purposes"*. `xperia_5_bl_unlock_success_uart_log.txt` contains the proof-of-success UART log
  ("Handling Cmd: oem unlock / Reading 325 bytes from RPMB, OK / VB: RWDeviceState: Succeed using
  rpmb!") and the module-load lines `" - 0x1FFE3E000 [ 2032] ClockDxe.efi"`,
  `" - 0x1FF5EB000 [ 2039] UFSDxe.efi"`, `" - 0x1FD5A8000 [ 2565] LinuxLoader.efi"`.

### Fixed absolute addresses (all hard-coded)

`main.c:132-152`:

| symbol | value |
|---|---|
| `clockDxeAddr` | `0x1FFE3E000` |
| `clockDxe_BitclearPrimitive_Offset` | `0x11B7C` |
| `ufsDxeAddr` | `0x1FF5EB000` |
| `ufsDxe_RPMBListenerParams_Offset` | `0x1b7a8` |
| `usbBufAddr` | `0xFFC04000` |
| `OriginalRPMBProtocolAddr` | `0x1FF604D70` |
| `RPMBListenerParams_Offset` (rel. usbBufAddr) | `0x3D6000` |
| `RPMBProtocol_Offset` (rel. listener params) | `0x23008` |
| `OurRPMBListenerParams_Offset` / `OurRPMBProtocol_Offset` | `0x56000` / `0x46000` |

⇒ listener-params struct at 0xFFC04000+0x3D6000 = 0xFFFDA000; its protocol-pointer field at
`+0x23008` = **0xFFFFD008** (the qword the code calls "X0"); `0xFFFDA000 → 0xFFC5A000` comment
(`main.c:172-174`: *"so that it can be part of usb buffer, no more cache problems"*).

### The primitive

* `init_primitive` (`main.c:154-187`): `bufSize = 0x3F9008 + 40` (≈4.16 MiB, one bulk write);
  zero-fill; at `off = 0x3D6000+0x23008 = 0x3F9008`:
  `+0 = usbBufAddr+off` (self-pointer 0xFFFFD008), `+8 = ufsDxeAddr+0x1b7a8` (0x1FF6067A8),
  `+16 = 0x380000` (u32), `+32 = clockDxeAddr+0x11B7C` (0x1FFE4FB7C);
  `sprintf(buf, "oem lock"); write_to_adu(h, buf, bufSize);` → the overflowing buffer both
  performs the fastboot `oem lock` command and clobbers the protocol pointer so the RPMB handler
  dereferences the fake protocol object laid out starting at the pointer field itself. The
  callback lands in a ClockDxe function used as a **bit-clear** gadget (`*(u32*)addr &= ~mask`).
* `bitclear_primitive_4` (`main.c:215-252`): `bufSize = 0xf0001`; writes at
  `off = OurRPMBListenerParams_Offset+RPMBProtocol_Offset = 0x79008`: `usbBufAddr+OurRPMBProtocol_Offset`
  (0xFFC4A000); fake protocol at `usbBuf+0x46000`: `+8 = addr`, `+16 = mask`, `+32 = clockDxe
  bitclear`. Sends `"oem lock"` with the 0xf0001 buffer.
  `write_primitive_4(addr,value) = bitclear_primitive_4(addr, ~value)` (`main.c:327-332`);
  `write_primitive_8` = two dword writes (`:334-336`); comment *"assumes that all original bytes at
  addr is 0xff filled!"* (`:325-326`).
* `restore` (`main.c:189-213`): puts `OriginalRPMBProtocolAddr` back at `0x79008`, sends
  `"oem lock"` 0xf0001.
* `read_primitive_8` (`main.c:254-288`): writes `addr-32` at the pointer field and crashes — *"only
  work on non-code segment, when crashed, PC address on crash log is a value"*. `main.c:338-367`
  holds the raw crash dump that revealed the offsets (`PC at 0x1FF5F9DE8, FAR 0xFFFFFFFFFF3F9028
  … X0 FFFFFFFFFF3F9008 … X19 FFFDA000 … X8 23008`) and the derivation comments
  `RPMBListenerParams_Offset = (0x3F9008 - RPMBProtocol_Offset)`, `usbBufAddr = (0xFFFDA000 -
  RPMBListenerParams_Offset)`; `get_RPMBListenerParams_RPMBProtocol_Offset` (`:369-390`) brute-probes
  a 0xff0001 buffer of qwords `0xffffffffff000000|offset` to locate via crash.
* `call_primitive` (`main.c:290-323`): fake protocol with `+32 = addr` → calls any address.

### The endgame (`main.c:450-490`)

* `linuxLoaderBase = 0x1FD5A8000`; `cmdlist_offset = 0xB6550` (*"last cmdlist pointer"*;
  `cmdlist = 0x1FD77E398 or 0x1FD77EA18 or 0x1FD77E018`, `:454`);
  `oemunlockStr_offset = 0x97aed`; `unlockFunc_offset = 0x3ecd0`.
* Forge `FASTBOOT_CMD` nodes (`typedef {next; prefix; prefix_len; handler}` at `:459-464`) at
  **0xFD77D018..0xFD77FA00 step 32** (`:473-479`): `next=0`, `prefix=LinuxLoader+0x97aed` ("oem unlock"
  string), `prefix_len=strlen("oem unlock")`, `handler=LinuxLoader+0x3ecd0`. Comment `:471`:
  *"these region is 0xff filled, so we can write any value we want here"* (the bit-clear primitive
  only clears bits; an 0xFF-filled region can be shaped into any 64-bit value).
* **Truncate the cmdlist head pointer** (`:481-483`): `write_primitive_4(h, linuxLoaderBase +
  cmdlist_offset + 4, 0x0)` — *"set high part of cmdlist pointer to 0: 0x1FD77E398 -> 0xFD77E398"*
  → the stock list now starts at the forged nodes in low RAM.
* `restore(h)`; then host sends `fastboot oem unlock` (*"it will hang, but after next boot it will
  be unlocked"*, `:487-489`). UART log confirms stock `oem unlock` handler runs and RPMB state
  succeeds.

**How addresses are obtained:** hard-coded, from the UART boot log (module base lines) and from
crash dumps (fault PC/FAR). No leak primitive in the exploit itself — the proto builds worked
because the author had deterministic addresses on his device.

**Window contents:** the 16 MiB fastboot/USB buffer region starting at 0xFFC04000; at +0x3D6000
(0xFFFDA000) sits a **UFSDxe heap object** (RPMB listener params with a protocol function-pointer
field at +0x23008 = 0xFFFFD008), i.e. **heap objects, not the ABL image**; plus the whole
0xFF-filled low RAM 0xFD77xxxx used as forged-node storage and `LinuxLoader+0xB6550` (cmdlist) as
the target of the truncation write.

**Trigger:** `oem lock` (each primitive call); final `oem unlock`.

**Finalization/persistence:** stock `oem unlock` handler (LinuxLoader+0x3ecd0) runs the official
unlock → RPMB (`Reading 325 bytes from RPMB, OK / VB: RWDeviceState: Succeed using rpmb!`).

**Juniper-breaking assumptions:**
* Fixed addresses for `usbBufAddr`, `ClockDxe`, `UFSDxe`, `LinuxLoader` (+ offsets inside them).
* A heap object with a callback pointer inside the overflow reach (0x3F9008 offset ≈ 4.16 MiB;
  juniper overflow only reaches 15 MiB and we saw no such object in the swept 1 MiB).
* An `oem lock` command that reaches a call site using the corrupted protocol pointer.
* `ClockDxe` has that exact bit-clear gadget at +0x11B7C.
* A 0xFF-filled low-RAM region at 0xFD77xxxx where forged nodes can be written with the
  bit-clear-only primitive; and a cmdlist head pointer whose high dword can be zeroed to land in it.
* `oem unlock` handler at LinuxLoader+0x3ecd0.

---

## 9. Extra search hits

### ss2552/xperable
* URL: https://github.com/ss2552/xperable — HEAD `c7a1ef1` — 2026-07-03 22:32:27 +0900 — C.
* Single file `xperable_getvar:all.c` (colon in name breaks Windows checkout; extracted with
  `git show` to `ss2552_xperable/xperable_getvar_all.c`).
* Content: only a `getvar:all` dumper over libusb (VID 0x0fce PID 0x0dde, EP 0x81/0x01, maxsize
  16 MiB), prints filtered vars. **No exploit, no offsets.** Not useful beyond confirming the
  Sony fastboot interface IDs.

### markutell/Maybe-xperable-
* URL: https://github.com/markutell/Maybe-xperable- — HEAD `698eb26` — 2026-11-16 16:23 +0700 — C
  (fork of xperable with a WIP target; 106 MB incl. `LinuxLoader-so51a.pe`, `abl_so51a.elf`).
* `target-so51a.c`: new target Sony Xperia 1 II SO-51A:
  `uint64_t so51a_usbbuf_offset = 0x34384; // Dari log UART crash`,
  `uint64_t so51a_rpmb_offset = 0x1b7a8; // Tebakan awal (kita tuning nanti)`; stub
  `so51a_setup_payload` writes those at `buff+i+0x78/0x7c` in the same 0x80-stride spray as p114.
  No patch_abl yet. `find_code.py` uses pefile+capstone to locate the `download:` handler
  (ADRP+ADD to 0x89000+0x618 = 0x89618 in the SO-51A LinuxLoader).
* **Relevant nugget:** the new target's USB-buffer offset was found **from a UART crash log**
  (same crash-oracle method as aomsin2526).

---

## 10. Cross-cutting analysis

### 10.1 The two layout families and where the repos sit

| repo | overflow target | filler/offset | payload | address needed? | trigger | persist |
|---|---|---|---|---|---|---|
| j4nn/xperable | LinuxLoader PE in RAM (p114 +0xf45000, p118 +0x3fa000) | 0x30 (p114) / 0x2a7000 (p118) | relocated PE + patch_abl | **leaked** (test2/3/4) | `flash:fb` / `erase:` | stock VB state call → RPMB |
| darknight quest unlocker | LinuxLoader PE at +0x100000 | 0x0C × 0x100000 | stock PE + 1–4 insns | no | `flash:unlock_token` | stock unlock (RPMB) |
| darknight quest1-web | same | same | same | no | `flash:unlock_token` | stock unlock; verify; reset-rollback-indexes |
| QuestStack | same | same | same | no | `flash:unlock_token` | stock unlock |
| kibo | LinuxLoader PE at +0x100000 | 0x00 × 0x100000 | first 0x68C38 of PE + patches | no | `getvar:all` | `switch_bootmode(1,0)` → RPMB bootmode FACTORY; counter 0xffff |
| stanw47 (docs) | same | same | first 0x68C34 of PE | no | `getvar:all` | same |
| FakeShell | LinuxLoader PE at +0x100000 | 0x00 × 0x100000 | first 0x68C34 of PE + 15 byte patches | no | (none) | none (temporary) |
| aomsin2526 | **heap: UFSDxe RPMB listener protocol ptr at usbBuf+0x3F9008 (0xFFFFD008)** | 0x00 × … up to 0x3F9028 | fake protocol struct in same buffer | **yes, hard-coded** (from UART log + crash) | `oem lock` × N; `oem unlock` | stock `oem unlock` → RPMB |

Family A = 8 repos (7 requested + stanw47 docs). Family B = 1 repo (aomsin2526, plus its C++
clone `blu_2`).

### 10.2 How addresses are obtained (all mechanisms seen)

1. **Not at all** — Family A: the payload is a copy of the stock PE, written at its own RAM
   location; all patches are offsets inside the PE (no absolute address appears in the payload,
   except relocations handled by `load_pe` at the known base).
2. **Response-string echo / leak** — xperable test2 (`"vxyz%06x-"` substring check in the FAIL
   text), test3 (two raw u64 after `:`), test4 (`rxbuff[0]==0x11` + `addr = u32 - 0x11111111`).
3. **ABL log parse** — xperable reads 0x8000 at fixed `0x9FFF7000` and parses
   `" - 0x… [ n] NAME.efi"` to get module bases.
   **Juniper note (DERIVED from local capture):** ABL's log is readable unauthenticated via
   `oem get_bk_log`; the captured `agents_out/fastboot_live/bl_log.bin` contains the *same* line
   format: `[  648178] \x00 - 0x05FC01000 [  641] Sec.efi` (in the 1 MiB dump this is the only
   module-address line; no LinuxLoader.efi line present).
4. **UART boot log** — aomsin2526: module bases (`ClockDxe.efi`, `UFSDxe.efi`, `LinuxLoader.efi`)
   printed at load.
5. **Crash log oracle** — aomsin2526 `read_primitive_8` / `get_RPMBListenerParams_RPMBProtocol_Offset`
   (fault PC/FAR in a crash dump; "PC address on crash log is a value"); markutell so51a_usbbuf_offset
   "Dari log UART crash". Mechanically: set a pointer to a bad candidate, crash, read the fault
   address from the log, reboot, repeat.

### 10.3 Trigger sequences seen

* Family A: after the overflow transfer, a plain fastboot command is the trigger:
  `getvar:all` (kibo, stanw47; hits bootmode info handler), `flash:unlock_token` (Quest tools),
  `flash:fb` (xperable test4), `oem unlock` (aomsin, against forged node).
* Several tools drain the bulk-IN endpoint before/after the write (`kibo` reads 0x2800 before and
  after; xperable sends the download length cmd + buf; FakeShell sends `"0"` and reads).
* kibo does a `reboot-bootloader` first to clear fastboot buffer state ("Rebooting device to clear
  the fastboot buffer").
* Quest tools write in a single bulk transfer (LibUsbDotNet) or 16 KiB WebUSB chunks; xperable
  uses one `fbusb_bufcmd` of `size` bytes; aomsin one libusb bulk transfer per call with timeout 3 s.

### 10.4 Unlock finalization and persistence — three patterns

1. **State byte + stock persist call** (xperable): patch `oem unlock` handler → write state byte at
   `struct+13` → `mov w2,#0x998; mov w0,#1; bl <commit to rpmb>` (`target-p114.c:228-230`).
2. **Bootmode FACTORY via switch_bootmode** (kibo / stanw47 / FakeShell-style): patch the
   `bootmode` info handler to `mov w0,#1; mov w1,#0; bl switch_bootmode; mov w0,#2; b 0x42500` →
   RPMB bootmode=1 + reboot; boots counter 0xffff; wipe lib defused.
3. **Bypass the check, let the stock unlock run** (Quest family): flip the verification branch →
   stock `flash:unlock_token` persists the unlock. aomsin2526's endgame is also of this kind: it
   only invokes the stock `oem unlock` handler (`LinuxLoader+0x3ecd0`).
   In every case **persistence comes from ABL's own RPMB code**; none writes raw RPMB or devinfo
   from the host.

---

## 11. What would NOT hold on juniper (summary)

Given the local facts: window = control buffer + pool pages + start of the 1.5 GiB download buffer;
ABL image ~0x58900000 (about 1.2 GB below X); no command/getvar node in the swept part of the
window.

* **Family A is dead on juniper.** All of darknight (both), QuestStack, kibo, stanw47, FakeShell
  and xperable's main path assume the LinuxLoader PE is in the window at a fixed offset
  (+0x100000, +0xf45000, +0x3fa000). Juniper's ABL image is ~0x47500000 below X.
* **xperable's leak tricks assume the sprayed code executes inside LinuxLoader** (it is placed by
  overflowing the image) — not available when the image is out of reach.
* **aomsin2526 assumes** (i) a UFSDxe RPMB listener protocol pointer at `usbBuf+0x3F9008`, (ii)
  `oem lock` uses it, (iii) a ClockDxe bit-clear gadget at a fixed address, (iv) a 0xFF-filled
  region below 4 GiB, (v) fixed module bases. On juniper: no such object was seen in the swept
  window; `usbBufAddr`/module bases are not known (and the ABL log excerpt we have lists only
  Sec.efi); the cmdlist head pointer lives near B_ABL (~0x589xxxxx) and zeroing its high dword
  would point at the low 32 bits of that same place (~0x5xxxxxxx), not at the window X
  (~0x9FE5xxxx) or the download buffer (~0xA01FD000) — truncation would only land in the window
  if a pointer's low 32 bits happened to equal an in-window address.
* **Reboot-to-bootloader/clear-buffer pre-step** (kibo) is harmless and generic, but not an
  endgame.
* **Slot-downgrade workflows** (QuestStack, quest-web) are Quest-specific: juniper's ABL is
  already vulnerable and no signed older ABL is flashable (VSM dead).

**Juniper-derived window map (DERIVED, arithmetic only).** With download-buffer top =
0x100000000 and size 0x5FE03000 → base 0xA01FD000:
* low world X≈0x9FE52000: payload index 0x3AB000 = download-buffer base, i.e. window offsets
  (relative to W = X+0x100000): [0x0000,0x4000) 16 KiB control buf; [0x4000,0x2AB000) pool gap
  (0x2A7000 = 2.64 MiB); [0x2AB000,0xF00000) download buffer (0xC55000 B).
  **Oracle A's 8192 candidates covered W offsets 0x18..0x100000 only → pool gap 0x100000..0x2AB000
  (≈1.7 MiB, ~13653 stride-0x80 candidates) is UNSWEPT.**
* high world X≈0xA00F9000: download-buffer base = W+0x4000 → [0x0000,0x4000) control buf,
  [0x4000,0xF00000) download buffer; no pool gap.
(If the top is not 0x100000000 these numbers shift; the exact buffer base was not re-read here.)

---

## 12. Heap-object layout: does any repo deal with it?

**Yes — one: aomsin2526/xperia_5_bl_unlocker_poc (Sony Xperia 5 SO-01M, SM8150).** Its RX/USB
buffer is followed by DXE heap structures; the overflow (up to 0x3F9008 ≈ 4.16 MiB) reaches a
`UFSDxe` RPMB listener-params object and overwrites a function-pointer field (`+0x23008`, at
0xFFFFD008) with a pointer to a fake protocol struct planted in the same overflow buffer. The
fake struct's callback slot points at a ClockDxe "bit-clear" routine; the RPMB path invoked by
`oem lock` calls it with attacker-chosen `addr`/`mask`, giving `*(u32*)addr &= ~mask`. Calls are
chained into arbitrary writes into a 0xFF-filled low-RAM region, where forged `FASTBOOT_CMD` nodes
are written; the cmdlist head pointer's high dword is zeroed (truncated) and the stock
`oem unlock` handler is reached via the forged node. Everything else (8 repos) assumes the RX
buffer is followed by the ABL image and does not deal with heap objects.

---

## 13. Ranked ideas that could transfer to juniper (given the inert-ish window)

Ranked by (chance of working on juniper) × (cost). "Window" offsets are relative to W = X+0x100000.

1. **aomsin2526's pattern adapted: hunt for a function-pointer-bearing heap object in the unswept
   pool gap, plant a fake struct in the overflow buffer, hijack a callback.**
   - Concretely: the low-world pool gap's unswept part is W+0x100000..W+0x2AB000 (DERIVED, §11).
     Oracle A only proved "no command/getvar node" (stride 0x80, len=0 match) there; it says
     nothing about UFSDxe/UsbDeviceDxe/RPMB/clock-style objects with function pointers.
   - The aomsin generic trick: if any pointer in a window object can be made to point into the RX
     buffer (address X, known to within ~2 pages in low world and +0x2A7000 in high world), plant a
     fake object there. **(SPECULATION)** no such object has been identified yet; one probe class
     is a scan for candidate pointer fields whose value looks like X+const (would need a read
     oracle we do not have yet).
   - First concrete experiment: extend an Oracle-A-like probe across W+0x100000..0x2AB000 (the
     command-list head node may not be there, but a crash/FAR oracle could reveal whether any
     pointer-bearing object is dereferenced during `getvar`/`oem` handling).
2. **Crash-log oracle (aomsin2526 `read_primitive_8`, markutell SO-51A)** — use a fault (FAR/PC)
   reported in ABL's log as an address oracle. On juniper the log is readable *after reboot* via
   the unauthenticated `oem get_bk_log` (already captured: text + BLLG binary records). **(SPECULATION)**
   whether juniper's log records the fault PC/FAR like the Sony UART crash dump is untested. If it
   does, every bad pointer guess becomes a measurable oracle (e.g. X band, module bases, heap
   object offsets), the same way aomsin2526 derived `RPMBListenerParams_Offset` and `usbBufAddr`.
3. **Log-based module-base leak without any primitive.** The captured juniper log contains the Sony
   format line `" - 0x05FC01000 [  641] Sec.efi"` (xperable parses exactly this from LOGBUF at a
   fixed address). A full `oem get_bk_log` dump may list `LinuxLoader.efi`/`UFSDxe.efi`/`ClockDxe.efi`
   bases — free absolute addresses if present. **(SPECULATION)** only `Sec.efi` is present in the
   1 MiB dump we have (the dump is partly overwritten/garbled); try to obtain the whole log /
   later log (e.g. fresh `oem get_bk_log` right after fastboot starts, or repeat after a command).
4. **xperable's response-echo leak mechanics** (test2 `"vxyz%06x-"` substring check, test3 u64
   after `:`, test4 `0x11111111` marker) — only usable if some overflow-reachable data is echoed in
   a fastboot reply. On juniper the overflow data is inert so far; keep as a template for any
   future write primitive: craft the reply string through the command buffer, read back an address.
5. **aomsin2526's "write into 0xFF-filled region + truncate pointer" endgame shape.** If a
   set-bits/clear-bits primitive is ever obtained, low RAM is not necessarily 0xFF on juniper, but
   the 1.5 GiB download buffer is zero/staging and inside/below 4 GiB; a cmdlist pointer whose low
   dword points into the window would be the analogue of the 0x1FD77E398→0xFD77E398 truncation.
   Requires a write primitive and a pointer target; **(SPECULATION)** low dwords of juniper's
   pointers (~0x589xxxxx / 0x6Bxxxx) do not currently coincide with X (~0x9FE5xxxx).
6. **kibo's normalization step**: send `reboot-bootloader` before the overflow to get a clean
   fastboot session/state; then 0x100000 filler + payload, drain IN, then trigger. Use the same
   chunking discipline (single bulk write of exact length works on Quest; 16 KiB chunks on WebUSB).
   Pure hygiene, no endgame.
7. **Persistence recipe to copy when code execution is reached**: public repos all end by calling
   ABL's own persist routine with an unlocked constant rather than writing RPMB directly
   (xperable `mov w2,#0x998; mov w0,#1; bl <commit>`; kibo `switch_bootmode(1,0)`; Quest
   `flash:unlock_token`). The juniper analogue already exists locally in r2_21: `handler =
   B_ABL+0x22A84` → `sub_17E98(1, 0x6A978, 0x998)` (same call as official unlock). This is the
   finalization step for any juniper exploit; only the delivery differs.
8. **Build fingerprint gating** (`getvar:version-bootloader` / `getvar:all` build number, xperable
   `set_xperable_target`, darknight `Patches.cs` per-build tables, QuestStack `PatchProfiles`):
   every repo gates patches on the exact firmware version and validates original bytes
   (`expect` bytes in quest-web, `ExpectedBytes` in QuestStack). Juniper build 2020-12-08 is
   fixed; do the same if patches are ever created.
9. **Not transferable:** all Family-A direct PE copies (image out of window); Quest slot-downgrade
   workflows; FakeShell "temporary unsigned flash" (needs PE in window); kibo/stanw47 bootmode
   constants (BlackBerry-specific); xperable test6/7/8 (needs `erase:` arbitrary R/W first).

---

## Appendix — HEAD commit / date / language (as recorded by `git log -1` in each clone)

| repo | HEAD | date | language |
|---|---|---|---|
| j4nn/xperable | 0bf7060 | 2026-01-17 22:29 +0100 | C, C++ |
| darknight1050/quest-bootloader-unlocker | 8dd7a25 | 2026-11-20 18:09 +0100 | C# (.NET) |
| darknight1050/quest1-bootloader-unlocker-web | 7f34276 | 2026-09-17 21:28 +0200 | TypeScript |
| starseed12345/QuestStack | 7f943f8 | 2026-08-28 14:08 +0200 | C# |
| BotchedRPR/kibo | bbed4e9 | 2026-03-14 11:18 +0100 | C |
| stanw47/Blackberry-Key2-Research | a890fbf | 2026-12-18 19:15 -0500 | docs / JSON / IL |
| FakeShell/CVE-2021-1931-BBRY-KEY2 | cc0e5e5 | 2025-05-04 10:06 -0400 | C |
| aomsin2526/xperia_5_bl_unlocker_poc | 3dbe318 | 2026-11-17 12:33 +0700 | C, C++ |
| ss2552/xperable (extra) | c7a1ef1 | 2026-07-03 22:32:27 +0900 | C (dumper only) |
| markutell/Maybe-xperable- (extra, WIP) | 698eb26 | 2026-11-16 16:23 +0700 | C |

Local path root for all: `C:/Users/Ignat/Downloads/Experiment/vsmart/refs/cve_2021_1931_repos/`.
