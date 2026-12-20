# r2_71 — CVE-2021-1931 (Qualcomm ABL fastboot RX-buffer overflow): public write-ups, exploitation endgames, and what transfers to Vsmart Joy 4 (juniper, SM6125)

Compiled 2026-12-20, host-only web research (no adb / fastboot / USB / reboot was performed).
Question: we already have the bug live on juniper (a 16 MiB bulk-OUT re-arms into the 1 MiB fastboot RX buffer,
repeatable, locked). What endgame technique, if any, did other people publish for going from that overflow to
an unlock — and which of those can survive on juniper, where the memory after the RX buffer is believed inert?

Citation style: every claim carries the URL it came from. Statements that are my own inference are marked
**[SPECULATION]**. "Local ground truth" = facts supplied by the orchestrator (not from the web).

---

## 0. TL;DR for juniper

1. There are exactly **three published endgames** built on this bug, and all three need something *live* in the
   overflow window `[RX+0x100000, RX+0x1000000)`:
   - **(A) Old layout (SDM660, MSM8998, SDM845, SM8250/Meta Quest):** the ABL's own code (`LinuxLoader` PE) sits
     directly after the RX buffer in RAM. Overwrite it with padding + patched stock PE → code execution in ABL.
     No address leak needed — the ABL image is copied byte-for-byte to itself at a fixed offset from the buffer
     start (0x100000, 0x101000, 0x403000, ~0xF45000, ~0x3FA000 depending on device/build).
   - **(B) "Separate heap" layout (SM8150/Sony Xperia 5, 2019+):** ABL is far above 4 GiB and unreachable
     (`usbBufAddr=0xFFC04000, ablAddr=0x1FD5A8000`). Instead the overflow corrupts a **live DXE object in the
     adjacent heap** (`UfsDxe`'s `RPMBListenerParams` → `RPMBProtocol` function pointers), builds a write
     primitive from a `ClockDxe` bit-clear gadget, plants a fake fastboot command list in the buffer, truncates
     the 64-bit `cmdlist` head pointer in LinuxLoader, and calls the real unlock function.
   - **(C) Downgrade + patched-image (Meta Quest):** flash a *vulnerable* firmware build (the fix is the
     edk2 commit below), then the same copy-of-ABL trick with `flash:unlock_token`.
2. **No published technique works when the window is inert.** Every write-up that reaches unlock first lands on
   either executable ABL code or a live pointer-bearing heap object. Local juniper result (8192-candidate Oracle A
   sweep of offsets 0x100000..0x200000 missed; 190 var nodes, 25 command nodes, 48-byte uncached node intact after
   zeroing 1 MiB) says neither is in the window — so (A), (B) and (C) as-published do not transfer.
3. The only transferable *ideas* are the address-discovery tricks, none of which is a leak from fastboot itself:
   position-independent self-locating payloads that report the hit offset through the fastboot FAIL/INFO reply
   (xperable), the crash-oracle brute-force used before addresses were known (Pen Test Partners), and an
   `strncmp` byte-by-byte memory-read oracle built on a hijacked fastboot command list (kaeru-shigure) —
   the last one *requires* a write primitive first.
4. **Nobody leaks addresses via `getvar`.**

---

## 1. The fix: Qualcomm ABL `QcomModulePkg` commit `0727b7b0` and its review record

- Commit URL: https://github.com/tianocore/edk2/commit/0727b7b0d4cafb091397b76f75a3a4f66852a361
  (same object mirrored in Qualcomm ABL forks, e.g.
  https://github.com/QRD-Development/abl/commit/0727b7b0d4cafb091397b76f75a3a4f66852a361).
- Metadata (GitHub API): author **and** committer Mayank Grover `<groverm@codeaurora.org>`,
  2020-11-18T06:35:17Z; parent `f29362071f7af4db6330cb72a3e33a07f30f8cf2` ("libavb : Remove double entry in
  cmdline", Monika Singh, committer field = Gerrit Code Review server — i.e. this is Qualcomm's Gerrit history);
  Change-Id `I16c947412dc805c0ca7e364967c53120a824d3ad`; no GitHub PR is associated with it.
- The patch is one line, in `QcomModulePkg/Library/FastbootLib/FastbootMain.c`:

  ```diff
  -#define USB_BUFF_SIZE 1024 * 1024 * 1
  +#define USB_BUFF_SIZE USB_BUFFER_SIZE
  ```
  Commit subject: "QcomModulePkg: Allocate gRXBuffer size to match requested size".

- Where the number comes from: `QcomModulePkg/Library/FastbootLib/FastbootCmds.h` line 50 (pre-fix):
  `#define USB_BUFFER_SIZE 1024 * 1024 * 16` — i.e. **16 MiB**.
  `FastbootCmds.c`: `GetXfrSize()` returns `USB_BUFFER_SIZE` (16 MiB) unless in `ExpectDataState` and fewer bytes
  remain. `FastbootMain.c` pre-fix: line 205 `Fbd.UsbDeviceProtocol->AllocateTransferBuffer (USB_BUFF_SIZE, &Fbd.gRxBuffer)`
  (1 MiB), while the IN transfer path calls `Send (ENDPOINT_IN, GetXfrSize (), ..., Fbd.gRxBuffer)` (lines 288, 291) —
  so the command-state read of up to 16 MiB lands in a 1 MiB buffer. Sources:
  https://raw.githubusercontent.com/QRD-Development/abl/f29362071f7af4db6330cb72a3e33a07f30f8cf2/QcomModulePkg/Library/FastbootLib/FastbootMain.c ,
  https://raw.githubusercontent.com/QRD-Development/abl/f29362071f7af4db6330cb72a3e33a07f30f8cf2/QcomModulePkg/Library/FastbootLib/FastbootCmds.h ,
  https://raw.githubusercontent.com/QRD-Development/abl/f29362071f7af4db6330cb72a3e33a07f30f8cf2/QcomModulePkg/Library/FastbootLib/FastbootCmds.c

### Review thread

- **No public review thread was found.** The Qualcomm bulletin links the patch at
  `https://source.codeaurora.org/quic/le/abl/tianocore/edk2/commit/?id=0727b7b0…` (dead host, cited in the
  bulletin text, see §2). Attempts that failed: GitHub PR search (none), `edk2.groups.io` search (Monocle
  JS challenge, then HTTP 429 "rate limit"), `lore.kernel.org/edk2-devel` (404), `marc.info` ("No such list"),
  DuckDuckGo queries returning no hits. Note also that today `tianocore/edk2` `master` is **diverged** from this
  commit (GitHub compare: `status: diverged`, `ahead_by: 20483`, `behind_by: 1352`) and has no `QcomModulePkg`
  directory — the commit lives in Qualcomm's ABL edk2 tree and its mirrors, not in tianocore master.
- The only visible comment on the GitHub commit is by `justacalico` (2026-12-13): *"Thanks for breaking quest
  hacking."* (GitHub commit page above.)

---

## 2. Qualcomm July 2021 Security Bulletin and the CVE record

- Bulletin: https://docs.qualcomm.com/product/publicresources/securitybulletin/july-2021-bulletin.html
  (the `qualcomm.com/company/product-security/bulletins/july-2021-bulletin` URL redirects here).
  Published 07/05/2021 (bulletin header: "July 2021 Security Bulletin", "Published: 07/05/2021").
- Row for CVE-2021-1931:
  - Title: "Buffer Copy Without Checking Size of Input in Boot" (CWE-120: "Buffer Copy Without Checking Size of Input ('Classic Buffer Overflow')")
  - Description: *"Possible buffer overflow due to improper validation of buffer length while processing fast boot commands"*
  - Access Vector Local; Security Rating High; CVSS 3.1: **6.7** (`AV:L/AC:L/PR:H/UI:N/S:U/C:H/I:H/A:H`)
  - Date Reported **11/09/2020**; Customer Notified **02/01/2021**; reported by **Christopher Wade of Pen Test Partners**
  - Patch: Qualcomm's ABL edk2 commit link (source.codeaurora.org, dead) — same commit hash as §1.
  - Affected chipsets list includes (non-exhaustive excerpt): **SD665, SD660, SD662, SDM630, SDM636, SDM660, SDM670, SDM710, SDM845, SDM855, QCM6125, QCS6125**, etc.
  - Note: **"SM6125" is not literally in the list**; the SM6125 family appears as **SD665 / QCM6125 / QCS6125**.
- NVD (https://nvd.nist.gov/vuln/detail/CVE-2021-1931 via API `services.nvd.nist.gov/rest/json/cves/2.0?cveId=CVE-2021-1931`):
  published 2021-07-13, last modified 2026-06-17; CVSS v3.1 6.7 (same vector), v2 7.2; CWE-120.
- CVE record (CNA): https://cveawg.mitre.org/api/cve/CVE-2021-1931 — same description and score.

---

## 3. Pen Test Partners / Christopher Wade — the original SDM660 discovery and exploit

Sources:
- Blog: "Breaking the Android bootloader on the Qualcomm Snapdragon 660",
  https://www.pentestpartners.com/security-blog/breaking-the-android-bootloader-on-the-qualcomm-snapdragon-660/
  — by Christopher Wade, **09 Aug 2021** (companion to the DEF CON 29 talk).
- DEF CON 29 slides ("Breaking Secure Bootloaders"):
  https://media.defcon.org/DEF%20CON%2029/DEF%20CON%2029%20presentations/Christopher%20Wade%20-%20Breaking%20Secure%20Bootloaders.pdf
  and video https://www.youtube.com/watch?v=z4gIxdFfJDg
- QPSS 2022 slides: https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/qpss22-christopher-wade.pdf

### Target and mechanism (quotes from the blog)

- Target: "a mid-range phone released in 2017, which used the Qualcomm Snapdragon 660".
- ABL is `abl.img`: an ELF containing a UEFI firmware volume; `uefi-firmware-parser` extracts a PE named
  `LinuxLoader` ("The 'LinuxLoader' file stored within this was a Portable Executable, an executable file
  containing the bootloader code.").
- The trigger was an accident in the upload protocol:
  > "The correct sequence for uploading is as follows: `download:<payload size>` / `<send full payload>` /
  > `flash:<partition>` … However, I attempted the following sequence: `flash:<partition>` / `<send payload>` /
  > … an additional `flash:` command … Running this sequence caused the bootloader to crash after sending the
  > second `flash:` command, with the USB interface no longer receiving commands."
  ("the large payload I had sent being treated as a fastboot command rather than the partition to be uploaded").
- Payload size binary search: "the maximum payload which would not crash the device, which was **0x11bae0**
  (1161952) bytes in size" (values below 1 MiB would fit the buffer; the crash threshold is what revealed
  the distance to live memory).
- No leak: addresses were obtained **by a black-box crash oracle**. Byte-by-byte, they incremented the payload
  one byte past the crash size (0x11bae1) from 0x00 to 0xff and kept the value that did not crash; a boot loop
  (both buttons held with a hair tie) let them automate power-cycling. One night yielded "0x34 bytes of data that
  wouldn't crash the bootloader", which disassembled to plausible ARM64 opcodes.
  > "each 32-bit word was a valid ARM64 opcode"
- Memory layout conclusion:
  > "Further analysis of the addresses in use outlined that the bootloader code was overwritten after **0x101000**
  > bytes, and allowed me to overwrite the entire bootloader with the code I had extracted from the Portable
  > Executable, overwriting the bootloader with itself. This would prevent subsequent crashes and allow me to
  > modify any functionality I required by patching the bootloader itself, including the bootloader unlocking code."
  > "This meant that my bootloader buffer overflow was overwriting the bootloader itself. This also meant that the
  > bootloader was extracted from the EFI filesystem and executed from RAM."
- So: **RX buffer at some unknown base X, ABL code at X + 0x101000** (0x100000 of the 16 MiB buffer is the RX
  buffer itself; the ABL PE starts 0x1000 into the overflow region).
- Unlock step: the bootloader verified the RSA signature from the unlock tool, then unlocked.
  > "The bootloader code was found to verify the RSA signature provided by the unlock tool, and then perform the
  > unlock. I wanted to jump past this verification and go straight to unlocking. I noticed that the bootloader
  > unlock functionality was performed in a Branch and Link instruction … I generated the correct relative address
  > for this … I then patched this into the bootloader for this jump."
  Result: "the phone would restart, erase the userdata partition, and boot into an unlocked state."
- Second SDM660 device (unlock fully disabled by vendor):
  > "by sending a much larger payload the new device did crash. By using the same binary search as before, it was
  > possible to identify that this bootloader was overwritten after **0x403000** bytes, rather than the 0x101000
  > bytes of the first one."
  > "I identified a single branch instruction, which would skip the unlock process if the signature was not
  > verified. Using a single NOP opcode, this branch could be removed and a bootloader unlock could be performed
  > on the device."
- SDM665 negative result:
  - Blog: "attempts to perform a similar attack on the newer device was not effective. As such, I assumed that it
    was only available on SDM660 based devices."
  - DEF CON 29 / QPSS 2022 slide: "**Attempts to replicate the vulnerability on the newer phone, using an SDM665,
    were not effective.**" (qpss22_wade.pdf; the same sentence appears in the DEF CON deck).
- Extra material in the same talk (not needed for juniper but shows the class of endgame): after patching the
  bootloader, a TOCTOU on the `boot` command swaps a signed image for an unsigned one between `LoaderImageAndAuth`
  and `BootLinux`; also "the bootloader was executed from RAM", and limits: "some limited RAM dumping back from
  the device … would not allow for any Cold-boot attacks due to restrictions on what areas of RAM could be
  accessed by the bootloader", and "Qualcomm chips have the ability to encrypt the 'userdata' partition".
- QPSS 2022 also covers a *different* bug (Sahara/Firehose PBL, reset opcode 0x13; "Analysis of Snapdragon 665 and
  730 found that configuration data could be overwritten"; SDM765 not vulnerable) — unrelated to CVE-2021-1931.

**Address acquisition:** none (black-box crash-oracle brute force of the crash boundary). **Memory assumption:**
ABL PE executed from RAM exactly at RX+0x101000 (device 1) / RX+0x403000 (device 2). **Trigger:** malformed
`flash:`-without-`download:` sequence. **Simplicity:** the "payload" was not shellcode — it was the stock PE
itself copied back so execution survives, then one patched branch.

---

## 4. BlackBerry KEY2 (BBF100-6, SDM660) — `stanw47/Blackberry-Key2-Research`, `BotchedRPR/kibo`, `FakeShell/CVE-2021-1931-BBRY-KEY2`

Sources:
- https://github.com/stanw47/Blackberry-Key2-Research (README + `docs/KEY2-unlock-mechanism.md`)
- https://github.com/BotchedRPR/kibo (branch `dev`, created 2026-03-03; `src/exploit.c`, `src/device.c`)
- https://github.com/FakeShell/CVE-2021-1931-BBRY-KEY2 (repo created 2025-05-04; files `main.c`, `160`, `575`)
- XDA thread: https://xdaforums.com/t/unlock-bootloader-blackberry-key2-athena-key2-le-luna.4781022/ (Mar 2026)

### Mechanism and layout (docs quote)

- Container chain: `abl.img` ELF32 → LOAD segment at file 0x3000, vaddr 0x9fa00000, 0x40000 bytes → UEFI FV
  (FFS type 0x0B) → LZMA GUID section `ee4e5898-3914-4259-9d6e-dc7bd79403cf` → nested FV → `LinuxLoader` PE32+
  AArch64 at +0xB8, **827,392 bytes (0xCA000)**, imagebase 0, entry 0x1000, .text VA 0x1000 size 0x95000.
- Attack sequence (doc §3):
  ```
  2. "reboot-bootloader"  → ABL restarts in fastboot
  3. Overflow the fastboot buffer:
     write 0x100000 bytes of zeros        (padding to reach the ABL image)
     write 0x68C34 bytes of patched PE    (overwrites the running ABL image)
  4. Drain the bulk-IN endpoint
  5. "getvar:all"  → the bootmode info handler now executes the injected code:
        mov  w0, #1          ; mode = 1 (FACTORY)
        mov  w1, #0
        bl   switch_bootmode ; persist mode to RPMB
        mov  w0, #2
        b    0x42500         ; reboot to bootloader
  ```
  kibo `exploit.c` for real: send `reboot-bootloader`, read 0x2800 bulk IN, `sendOverflow` =
  `libusb_bulk_transfer(OUT, calloc(1,0x100000), 0x100000)` (1 MiB zeros) then the payload (kibo sends 0x68c38
  bytes; the Windows tool 0x68C34), drain IN, then `getvar:all`.
- **Memory layout assumption:** ABL code begins exactly at **RX + 0x100000**. No absolute address is used
  anywhere: the payload is a byte-exact copy of the stock PE *as it sits in memory* (it is re-uploaded to the same
  location it already occupies) with 9 four-byte instructions patched. Because only the first 0x68C34 bytes are
  re-uploaded and the highest patch site is 0x4180B, "every patched instruction is inside the sent region".
- Patches (docs §4): defuse BbryWipeLib (0x201c bl→mov x0,#0; 0x66d6c sub sp→b #0x1000; 0x66d70 stp→ret);
  boot counter at 0x1f0c (csel 100/0 → `mov w0,#0xffff`, inside `switch_bootmode` 0x1e98); unlock trigger at
  0x417f8..0x41808 inside the **`bootmode` info handler** reached by `getvar:all` enumeration; kibo extras:
  0x41be0 (disable "Flashing unlock is not allowed"), 0x1bc6c (BbryKeys), 0x4d084..0x4d094 (trigger at the
  flash-unlock handler), 0x21bfc (RTAS skip).
- **Trigger:** `getvar:all` (info-var enumeration). **Unlock/persistence:** `switch_bootmode(1,0)` writes mode 1
  (FACTORY) to **RPMB** (persistent across reboots; "RPMB is persistent, so the unlock survives reboot and reflash
  of the OS"); `MODE: PRODUCT → FACTORY`; "The patched ABL only lives in RAM — nothing is written to the `abl`
  partition. The persistence comes from the RPMB boot-mode state the patched code writes."
- `FakeShell/CVE-2021-1931-BBRY-KEY2`: "proof of concept CVE-2021-1931 exploit for the blackberry key2 (le) that
  allows to flash unsigned images temporarily"; ships PE blobs `160` and `575` (both 827,392 bytes) — the same
  full-PE-overwrite approach.
- **Address acquisition:** none needed (relative offset only, image is self-identical). **What is device-specific:**
  the patch offsets are valid only for the exact ABL build (ACQ160 / ACT575 / ACA360), and kibo refuses to run
  unless primary and backup bootchain versions match (KEY2 is A/B).

---

## 5. Sony Xperia (MSM8998 "Yoshino" p114, SDM845 "Tama" p118) — `j4nn/xperable`

Sources:
- https://github.com/j4nn/xperable (GPL-3.0; created 2025-12-16, last push 2026-01-18; default branch `master`;
  `README.rst`, `xperable.c`, `target-p114.c`, `target-p118.c`, `fbusb.c`, `pe-load.cpp`)
- XDA: https://xdaforums.com/t/xz1c-xz1-xzp-xperable-xperia-abl-fastboot-exploit-cve-2021-1931.4771931/ (Yoshino)
  and https://xdaforums.com/t/xz2-xz2c-xz2p-xz3-xperable-xperia-abl-fastboot-exploit-cve-2021-1931.4771932/ (Tama);
  j4nn's how-it-works post in thread 4771931 (#3, Dec 2025).

This is the most complete published "unknown address" toolkit for the bug.

### Mechanism

- Same bug: 1 MiB fastboot RX buffer overflowed by a transfer of up to 16 MiB (DMA). On these devices the ABL
  executable (`LinuxLoader`) sits above the RX buffer in the same heap, so the overflow reaches its code.
- The payload is **position-independent**, sprayed as repeating 0x80-byte blocks; each block uses `bl`, `adr`,
  `sub x2, lr, x2` and `adrp lr, #-0x1000; ldr w1,[lr],#4` to derive its own address and scan the memory it
  landed on for a marker instruction word (`0x97FFEDB3`, i.e. a BL into fastboot's FAIL-response code), so the
  payload can find where it is relative to the code it overwrote and resume/hijack execution.
- Test modes in the README: `-0` crash/hang test; `-2` "try to return buffer offset distance to code hit";
  `-3` Tama variant; `-4`/`-5` full patch; `-6` skip VerifiedBootDxe signature; `-7` fake unlock via
  green→orange kcmdline; `-8` two-kernel boot; `-9` patch level override; `-l` read bootloader log; `-m` list
  XBL UEFI modules with base addresses; `-a/-r/-w/-M` arbitrary RAM read/write; `-P` load PE relocating to addr.
- Once code execution is achieved it patches `fastboot_download_512MB_buffer_ptr` (LinuxLoader+0xFB658 on p114,
  +0x10F768 on p118) to redirect fastboot download data to an arbitrary address → arbitrary read/write of RAM.

### Memory layout numbers (README)

| target | bootloader offset inside transfer | transfer size | LinuxLoader base | usb buffer | distance |
|---|---|---|---|---|---|
| p114 (Yoshino, MSM8998) | 0x30 | 0xF3F880 default, 0xF49880 working (`-4`) | 0x98dbe000 / 0x98dc0000 / 0x98db9000 | 0x97e79000 / 0x97e85000 / 0x97e74000 | 0x00f45000 |
| p118 (Tama, SDM845) | 0x2A7000 | 0x400F90 (`-5`), 0xB40F90 unlocked/randomized (`-3`) | 0x988c1000 / 0x988b9000 | 0x984c7000 / 0x984c5000 | 0x003fa000 / 0x03f7000 |

- README sample lines: `[+] Got LinuxLoader base addr 0x98dc0000 (0xa9ed1111)`;
  `[+] LinuxLoader @ 0x98dc0000 patched successfully (usb buff @ 0x97e85000, distance = 0x00f3b000)`;
  `[+] Starting test5 size = 0x400f90, offset = 0x2a7000, payloadsize = 0xfb000`;
  `[+] Started test5 … Got LinuxLoader base addr 0x988c1000 (0x988f3278)`;
  `[+] test3 succeeded: distance = 0xb23c00, hit from 0x032274, base = 0x988b9000 (offset=0x2a7000 size=0xb40f90)`.
- Sizes are tuned by probing: "Add 0x29d0 to the reported distance and use that size with `-4`".
- Randomization: XDA post #3:
  > "It is also very tricky to predict what exactly the sent data would overwrite due to memory layout randomization
  > … Luckily the randomization is quite weak and seems to fit a time floating range, so it may be very similar
  > with two consecutive reboots. So it is possible to narrow down currently used range with probing payloads that
  > are in form of position independent code. In case of Tama the randomization is improved."
- After unlock the layout changes: "With XZ2 already unlocked the default exploit setup no longer works, it seems
  memory layout is randomized differently. So we need to find new hit offset"; XDA posts #14/#15 note the Tama
  offset changes "in a big way when bootloader unlock status is flipped".
- Sony-specific: on Yoshino the exploit needs the older XFL ("With any newer XFL version the exploit is not able
  to overflow fastboot usb buffer into ABL code region, most likely because of bigger XFL size in all newer
  bootloader versions.").

### How addresses were obtained (the leak trick)

- The payload itself computes LinuxLoader base from its own PC/lr and returns it: it overwrites the response
  hex-length pointer with `base + 0x11111111` (`0xa9ed1111` above) and sends `FAIL<base>/<usb_buff>..`; the host
  checks `rxbuff[0]==0x11` and subtracts 0x11111111. test5 leaks the `exploit_continue` address
  (base+0x28DC8 p114 / base+0x32278 p118).
- **No `getvar` leak.** The leak channel is the fastboot FAIL response that the hijacked code itself sends.

---

## 6. Sony Xperia 5 (SO-01M, SM8150) — the "separate heap" layout: `aomsin2526/xperia_5_bl_unlocker_poc` and kaeru-shigure's issue

Sources:
- https://github.com/aomsin2526/xperia_5_bl_unlocker_poc (created 2026-07-02; `main.c`, `blu_2/`, UART log)
- XDA: https://xdaforums.com/t/xperia-5-so-01m-bootloader-unlock.4802353/ (Sep 2026) and
  https://xdaforums.com/t/looking-for-more-information-about-the-xperia-5-bl-unlocker-poc-cve-2021-1931.4802353/
- Issue + "Another way" (software-only, no UART) by kaeru-shigure, 2026-11-15:
  https://github.com/aomsin2526/xperia_5_bl_unlocker_poc/issues/1 (comments by aomsin2526 the same day)

This is the key write-up for a modern Qualcomm ABL where ABL code is NOT adjacent.

### The layout statement (aomsin2526, XDA thread 4802353, post #2)

> "On old devices like 835/845 will share the same heap: USB Buffer -- other heap stuff -- ABL code. This means
> you can overflow the buffer to modify ABL code. On new devices like 855 and later will have separate heap:
> USB Buffer -- heap1 -- heap2 (very far away..., ABL use this heap) -- ABL code. You can't overflow to ABL
> anymore. Example: usbBufAddr= 0xFFC04000, ablAddr = 0x1FD5A8000. This is too far."

### aomsin2526's endgame (UART-assisted, reboot per read)

- `main.c` constants (SO-01M, fw P42-0BDE): `usbBufAddr=0xFFC04000`; `linuxLoaderBase=0x1FD5A8000`;
  `clockDxeAddr=0x1FFE3E000`; `ufsDxeAddr=0x1FF5EB000`; `ufsDxe_RPMBListenerParams_Offset=0x1b7a8`;
  `OriginalRPMBProtocolAddr=0x1FF604D70`; `RPMBListenerParams_Offset=0x3D6000` (within heap1);
  `RPMBProtocol_Offset=0x23008`; `OurRPMBListenerParams_Offset=0x56000`; `OurRPMBProtocol_Offset=0x46000`;
  `cmdlist_offset=0xB6550`; bufSize ~0x3F9008.
- Step 1: 16 MiB overflow fills `heap1` and reaches a live object:
  > "But luckily one of heap1 content is RPMBListenerParams. it contain pointer of RPMBProtocol that will be called
  > every `oem lock` call. You can reach it with overflow. Inside ClockDxe, it have function that will clear bit at
  > any address (that is not write protected) and with mask you feed to it."
  The `ClockDxe` gadget (from post #2): `LDR X8,[X0,#8]; LDR W9,[X8]; LDR W10,[X0,#0x10]; BIC W11,W9,W10;
  STR W11,[X8]; RET` (offset 0x11B7C).
- Step 2: put a fake `RPMBProtocol` and fake `RPMBListenerParams` inside the USB buffer; the `RPMBProtocol`
  function pointers are the bit-clear gadget → an arbitrary bit-clear/write primitive. `write_primitive_4/8`
  assumes the target is 0xff-filled (uses `~value` masking).
- Step 3: the bit-clear is used to zero the high 32 bits of the 64-bit fastboot `cmdlist` head pointer inside
  LinuxLoader (e.g. `write_primitive_4(h, (linuxLoaderBase + cmdlist_offset + 4), 0x0)`, turning
  `0x1FD77E398` into `0xFD77E398`) so the command walk lands in an attacker-built `FASTBOOT_CMD`
  (`{next, prefix, prefix_len, handle}`) list placed in the USB buffer, with a prefix `"oem unlock"` pointing at
  the real unlock function inside ABL. Then send `oem unlock`.
- Step 4: overflow again to restore the original `RPMBProtocol`.
- Read primitive: `read_primitive_8` — set the pointer so the CPU jumps to the address; the **crash PC value
  equals the 8 bytes at that address** (fault on non-executable page); requires a power cycle each read and a
  serial UART crash log ("PC 0x1FF5F9DE8, FAR 0xFFFFFFFFFF3F9028 …"). `call_primitive` can only call existing
  functions.
- Addresses:
  > "Address is not randomized, but it vary with each model and fw version, so it requires serial UART access to
  > port. Crash log will be a way to obtain address."
  aomsin's comment in issue #1: "My method can't read any address that the value itself pointed to executable
  region, because it rely on fault … PC fault address = 8 bytes value at that address. This means you can't do
  multiple reads in single session, and it requires UART."

### kaeru-shigure's "Another way" (software-only, no UART)

Posted as issue #1 (2026-11-15), full `pwn.c` inline. Firmware: X_BOOT SM8150 LA1.0 P42 (0BDE/0A82/AFB6
byte-identical). Per-boot phases from the code comment:

```
P0  baseline "oem lock"  -> "FAILDevice already locked"
P1  16MB "oem lock" overflow fill:
      - captures the RPMB listener slot ([params+0x23008]) with a fake protocol object living in the USB buffer,
      - the slot object's [+0x20] is ClockDxe's bitclear gadget, which clears bits of the fastboot cmdlist head
        -> the command walk lands in our prepared 64KB "zigzag" zone,
      - zone entries: "oem lock" -> real attestation handler, "oem unlock" -> inner unlock func (bypasses the gate),
        "reboot" -> clean reboots for retry boots.
P2  strncmp memory-read oracle (1 byte per 0x6030 tiny repoint):
      R1 verify UfsDxe base via "ufs " signature, R2 read the params pointer global,
      R3 scan the static ctx array for the RPMB WLUN (LUN 0xC4), R4 read the RPMB UFS context pointer and verify magic.
P3  if the layout is sane: install the fake protocol object with the REAL methods — [+0x20]=sub_341C (read),
    [+0x28]=sub_34F4 (write) — and ctx=k_rpm, then "oem unlock". The unlock goes
    LL:sub_3ECD0 -> sub_29770 -> VBRwDevice -> TZ/QSEECOM -> RPMB framework -> our object -> real UFS RPMB write.
    The command hangs (normal success posture); power-cycle and the bootloader is unlocked persistently.
```

- The **read oracle** (the genuinely new trick): fill one `cmdlist` entry with `prefix_len = 1` and its prefix
  pointer = target address, then brute force the byte 0x01..0xff until the reply differs from "unknown command" —
  if none matches, the byte is 0. aomsin2526's own reply: "Very clever, for read oracle without needing reboot and
  UART part. … By filling a single cmdlist with prefix_len set to 1, set prefix string pointer to target address
  you want to read, then bruteforce from 0x01 to 0xff until it return something different … then you know the
  value of byte at that address. If none matches, that byte is 0."
- Constants: `A_USBBUF=0xFFC04000`, `A_CLOCK=0x1FFE3E000`, `A_UFS=0x1FF5EB000`, `A_LL=0x1FD5A8000`,
  `CLOCK_BITCLEAR=0x11B7C`, `UFS_PARAMS_GLBL=0x1B7A8`, `UFS_CTX_ARRAY=0x1ABF8`, `UFS_SIG_ADDR=0x19D00`,
  `LL_CMDLIST=0xB6550`, `LL_UNLOCKFUNC=0x3ECD0`, `ZONE_LO=0x3FC000`, `ZONE_HI=0x40C000`,
  `TINY=0x6030` (proven-safe post-hijack transfer size), `FILL=0xFF9010` (16 MiB — "the FIRST large fill must go
  the full 16MB — fills stopping in the ~4MB band leave the RPMB path half-broken and the attestation never
  replies ('poison band')"; and "small transfers are safe after hijack; large ones are not").
- Addresses: "These address are static and that is a good thing. But LinuxLoader are not, it sometimes shifted a
  little but rarely do. … usb buffer address must be known first, and UART is only way to know." (comment in
  issue #1). In kaeru's version the UfsDxe base is re-verified at runtime through the oracle (`"ufs "` signature
  at +0x19D00).

**Address acquisition:** UART crash log / published per-firmware constants; runtime verification via the
`strncmp` oracle. **Memory assumption:** heap1 immediately follows the RX buffer and contains
`RPMBListenerParams` (pointer to `RPMBProtocol` vtable) — the overflow reach is `usbBufAddr` up to
`usbBufAddr+0x40C000` and beyond; ABL code at 0x1FD5A8000 is unreachable. **Trigger:** 16 MiB overflow as
`oem lock` payload (also `oem unlock`), then `oem unlock` after the hijack. **Persistence:** the real unlock
handler executes (TZ/QSEECOM → RPMB write) → persistent unlock.

---

## 7. Meta Quest — `darknight1050/quest-bootloader-unlocker`, `quest1-bootloader-unlocker-web`, `starseed12345/QuestStack`

Sources:
- https://github.com/darknight1050/quest-bootloader-unlocker (C#; README, `Patches.cs`, `Program.cs`)
- https://github.com/darknight1050/quest1-bootloader-unlocker-web (`src/lib/abl.ts`, `src/lib/fastboot.ts`,
  `src/data/profiles.ts`, `src/data/versions.json`; web at https://quest1-unlock.skystate.ch/)
- https://github.com/starseed12345/QuestStack (GPLv3, 2026)
- XDA: https://xdaforums.com/t/quest-2-on-v59-has-been-bootloader-unlocked-aswell.4799802/ (not fetched in full)

### Mechanism and layout

- README: works on Quest 1/2 "if still on old version"; the latest vulnerable builds are
  **16476800118700000 (Quest 2)** / **16476800119700000 (Quest 1)**; fixed by edk2 commit `0727b7b0`;
  "patches the signature checks for unlocking the bootloader and then unlocks it".
- `Patches.cs`: `Overflow = 0x100000`, per-build `PatchesVersion(build, file, overflow, patches)`. Examples:
  Quest 1 build 15849800125100000 patch at 0x3767c; Quest 1 16476800119700000 at 0x3777c; Quest 2
  12018400103000000 at 0x3e014; Quest 2 16476800118700000 at 0x3f1a0; Quest 2 9248600200800000 four 4-byte
  edits at 0x3e4c8, 0x3e4dc, 0x3e4fc, 0x3e534.
- `Program.cs`: buffer = `Enumerable.Repeat((byte)0x0C, Overflow + end)`, firmware PE copied at offset
  `Overflow` (0x100000), send buffer, then `flash:unlock_token`; build number read with `oem device-info`.
- `quest1-bootloader-unlocker-web/src/lib/abl.ts`: `OVERFLOW = 0x100000`, `FILLER = 0x0c`; Quest 1 abl.img
  layout ELF32 (EM_ARM), PT_LOAD @0x3000, 0x40000 bytes, **loaded at 0x9fa00000**, FV → LZMA → nested FV →
  LinuxLoader PE32; patch at PE offset 0x3777c: `c9 04 00 54` (`b.ls +0x98`, skip failure path when verification
  succeeds) → `b6 00 00 14` (`b +0x2d8`, makes the jump unconditional); Quest 2 at 0x3f1a0 same instruction.
  Comment: "**Overrunning the receive buffer by exactly this much lands the patched copy where the bootloader
  will execute it.**"
- `fastboot.ts`: raw WebUSB fastboot; `performUnlock` sends the payload then `flash:unlock_token`; notes that
  a failed overflow leaves the command buffer dirty — `reboot-bootloader` (not `reboot-fastboot`) is needed;
  link drop after the unlock token is the expected success signal.
- QuestStack: combines the GhostLock/ionstack root + A/B slot manipulation + CVE-2021-1931. Steps: root via
  GhostLock/ionstack, back up the inactive slot, flash the vulnerable boot firmware (abl + full boot chain:
  xbl, abl, rpm, tz, hyp, devcfg, pmic, cmnlib, cmnlib64, keymaster, ovrtz, modem, boot) to the inactive slot,
  switch slot, reboot fastboot, run CVE-2021-1931 unlock, restore slot, factory reset. Ships
  `binaries/quest1/16476800119700000.zip`, `quest2a12/16476800118700000.zip`, ionstack.
  Quest 1 latest fw 49845030443200410, Quest 2 50670960048600150. XDA 4799802 notes Quest 2 on v59 was
  unlocked, and that v60 set a rollback efuse preventing downgrade.
- **Address acquisition:** none — overflow offset 0x100000 is fixed and the ABL code lands exactly there.
  **Trigger:** `flash:unlock_token` after the overflow. **Unlock/persistence:** the patched signature-check
  branch makes unlock succeed (shot of `oem device-info` unlocked afterwards).

---

## 8. Other sources checked (and negative results)

- GitHub repo search (`gh search repos` "CVE-2021-1931" and related terms): only QuestStack, FakeShell KEY2,
  aomsin2526 Xperia 5, stanw47 KEY2 (plus this workspace's own repo surfaced in web search).
- `gh search commits` for the fix commit shows ~30 forks/mirrors (QRD-Development/abl, QRD8350-Developments/abl,
  edk2-porting/oh-my-abl, etc.) — no discussion threads.
- XDA "fastboot oem commands" (https://xdaforums.com/t/fastboot-oem-commands.4714256/) — oem command list from
  an abl image, not an exploit.
- No 4pda, Reddit, blog, or GitHub issue was found describing a CVE-2021-1931 attempt on **juniper, Vsmart,
  SM6125, SD665 phones, Redmi Note 8 (ginkgo), Moto G8 (rav)**, or any trinket-family device.
- Generic Qualcomm bootloader/ABL analysis posts (e.g. https://blog.inoki.cc/2021/10/18/android-bootloader-analysis-abl-1-en/index.html)
  and `linux-msm/xbltools` describe structure ("It receives some data from sbl1 which includes the address of
  where ABL was loaded. ABL is just a single .efi executable (LinuxLoader.efi …)") — no memory map, no exploit.
- **SM6125/trinket ABL memory map or load address: not found publicly.** Searches (DDG, GitHub) returned only
  generic SM6125 datasheets and unrelated pages. Related public tooling that can produce such a map from firmware
  offline:
  - `xbl_config.elf` embeds the XBL DeviceConfig FDTs; `/soc/memorymap` nodes carry `reg` + `MemLabel`
    (an example dump for SM-S928B: https://github.com/theboringhumane/Root-My-Galaxy-Payloads-SM-S928B/blob/main/evidence/xbl-memorymap.md).
  - `Project-Aloha/XBLConfigReader` extracts xbl_config contents but is documented "only works on SM8450+".
  - Our local ground truth already has the juniper number (ABL PE ~0x58900000 from xbl_config DeviceConfig
    MemoryMap).

---

## 9. Comparison table (published cases)

| Case | SoC | What sits after RX | Offset to code | Address known how | Trigger | Unlock/persistence |
|---|---|---|---|---|---|---|
| PTP device 1 | SDM660 | ABL code | 0x101000 | crash-oracle brute force (no leak) | `flash:` + payload + `flash:` | patched BL to unlock after RSA check; erased userdata |
| PTP device 2 | SDM660 | ABL code | 0x403000 | same | same, larger payload | NOP a branch skipping unlock |
| BlackBerry KEY2 | SDM660 | ABL code | 0x100000 | none needed (copy of stock PE) | `getvar:all` | `switch_bootmode(1,0)` → RPMB FACTORY |
| Sony Yoshino p114 | MSM8998 | ABL code (shared heap) | ~0xF45000 | PIE payload self-locates; FAIL reply leak; probing | fastboot download/16 MiB transfer | patch `fastboot_download_512MB_buffer_ptr`; `oem unlock` |
| Sony Tama p118 | SDM845 | ABL code (shared heap) | ~0x3FA000 | same (offset 0x2A7000 inside transfer) | same | same |
| Xperia 5 SO-01M | SM8150 | heap1 (RPMBListenerParams) then heap2/ABL far | n/a (ABL at 0x1FD5A8000, unreachable) | UART crash log / per-fw constants; `strncmp` oracle | 16 MiB `oem lock` overflow | fake RPMBProtocol + ClockDxe bitclear → fake cmdlist → real unlock func → RPMB |
| Meta Quest 1/2 | Snapdragon 835 (MSM8998) / XR2 (SM8250) | ABL code | 0x100000 | none needed | `flash:unlock_token` | patched signature check → unlocked |

---

## 10. Synthesis

### (a) Does any published technique work when the buffer adjacent to RX is inert (no ABL image / no live objects in window)?

**No.** Every published endgame depends on at least one live object in the window:
- Old layout cases (PTP, KEY2, xperable, Quest) require **executable ABL code** at a known offset from RX
  (0x100000, 0x101000, 0x403000, ~0xF45000, ~0x3FA000). The overflow itself cannot influence what lives there.
- The SM8150 case (aomsin2526, kaeru-shigure) was invented *precisely because* the ABL code moved out of reach;
  it requires the **RPMBListenerParams / RPMBProtocol pointer pair** in the adjacent heap (`heap1`), i.e. a live
  function-pointer graph inside the window, plus known non-randomized addresses (UART / crash log).
- No write-up describes using the overflow to corrupt anything in the 1.5 GiB download buffer (the large
  allocation) or the `UsbDeviceDxe` buffer; those regions contain no pointer that any published exploit used.
- Nothing published treats the RX overflow as a standalone "write-only, no live target" primitive. The only
  things a purely inert window can give: (1) arbitrary bytes in the window, (2) the ability to place a fake
  structure in the RX buffer for a *later* pointer redirect — but every known pointer redirect (cmdlist head,
  RPMBProtocol, download buffer pointer) needs either code execution or a live object first. **[SPECULATION]**
  Any juniper path would have to start by finding such an object or pointer by other means; the public record
  contains none for an inert window.

### (b) Known leak oracle / address-derivation tricks for Qualcomm ABL fastboot?

All the published ones, in decreasing order of power:

1. **PIE self-locating payload + hijacked fastboot FAIL reply (xperable, MSM8998/SDM845).** Position-independent
   repeating blocks compute their own address via `bl`/`adr`/`sub x2, lr, x2` / `adrp lr, #-0x1000; ldr w1,[lr],#4`,
   scan for a marker instruction word in the overwritten code, then overwrite the response hex-length pointer
   with `LinuxLoader_base + 0x11111111` and send `FAIL<base>/<usb_buff>..`; host recovers base by subtraction.
   `-2`/`-3` modes report the "distance" (hit offset) by the same channel. This requires landing *inside* ABL code.
   Sources: README and thread 4771931.
2. **Crash-oracle brute force (Pen Test Partners, 2021).** Send overflow N, then N+1 with a guess byte in
   0x00..0xff; keep the value that does not crash. Automate with a boot loop (button hair tie). Yields the
   overflow boundary 0x101000/0x403000 and the bytes at the boundary (0x34 bytes of ARM64 code) with no leak.
3. **Crash-PC read primitive (aomsin2526).** Redirect a function pointer to the target address; the CPU faults
   fetching the "instruction" and the UART crash log prints PC = the 8 bytes at that address. One read per
   power cycle, needs UART, only for non-executable pages.
4. **`strncmp` command-prefix read oracle (kaeru-shigure).** After a write primitive exists, a fake `cmdlist`
   entry with `prefix_len=1` and prefix pointer = target address turns fastboot's command matcher into a
   one-byte equality test (brute 0x01..0xff; no match = 0x00). No UART, no reboot; e.g. verifies the `"ufs "`
   signature at UfsDxe+0x19D00. **Requires a prior hijack/write primitive.**
5. **Timing/probing of weak randomization (xperable).** "randomization is quite weak and seems to fit a time
   floating range, so it may be very similar with two consecutive reboots"; probing payloads narrow the range;
   Tama is "improved". Unlock-state flip changes the layout in a big way.
6. **Static per-firmware addresses (aomsin2526, kaeru-shigure).** "Address is not randomized, but it vary with
   each model and fw version" — obtained from UART crash logs or published constants; LinuxLoader "sometimes
   shifted a little but rarely do".

**Not found:** any address leak via `getvar` (or any other fastboot variable), any "read memory via download
length" trick, any leak from the fastboot `oem` commands. `getvar:all` is used only as a *trigger* (KEY2) and
`getvar` only for build identification (KEY2: `getvar:bb_bc_version`; Quest: `oem device-info`).

### (c) Documented SM6125/trinket ABL memory map or load address?

**None found publicly** (section 8). What exists in public:
- Qualcomm's July 2021 bulletin lists the family as SD665/QCM6125/QCS6125, not "SM6125".
- The QPSS 2022 slide states an SDM665 replication attempt of the SDM660 overflow "was not effective" — with no
  further detail on why (no layout explanation published).
- Generic method to derive the map offline: parse the FDTs inside `xbl_config.elf` and read
  `/soc/memorymap` (`reg`, `MemLabel`), as demonstrated for another SoC in
  `Root-My-Galaxy-Payloads-SM-S928B/evidence/xbl-memorymap.md`; `linux-msm/xbltools` notes XBL receives the ABL
  load address from SBL1. The local ground truth already has the juniper number (~0x58900000) from that source.
- **[SPECULATION]** The Tama p118 xperable "offset = 0x2a7000" (the offset inside the 16 MiB transfer at which
  the payload must start) is numerically the same as the local high-world RX-base delta (+0x2A7000) — almost
  certainly coincidence; no source links the two.

### (d) Explicit list of what does NOT transfer to juniper, and why

1. **Direct ABL-PE overwrite at RX+0x100000 (KEY2, Quest) / RX+0x101000 / RX+0x403000 (PTP) / RX+~0xF45000
   (Yoshino) / RX+~0x3FA000 (Tama).** Juniper's ABL PE is believed at ~0x58900000, with the 1.5 GiB fastboot
   download buffer and DxeCore pool pages between it and RX; the RX window `[RX+0x100000, RX+0x1000000)` holds
   only inert buffers (local ground truth). The copy-of-stock-PE trick (no addresses needed) only works if the
   PE literally sits there; it does not.
2. **KEY2's RPMB `bootmode` persistence (`switch_bootmode(1,0)` → FACTORY).** It is BlackBerry firmware
   (BbryWipeLib, BlackBerry boot counter, `bootmode` info handler, BlackBerry RTAS/BTAS). Stock Qualcomm ABL
   (QcomModulePkg) has no such factory/unlock boot mode; the unlock state is OEM-provisioned (Vsmart/VSM) and
   the unlock server is dead. Nothing identical to patch exists in juniper's ABL.
3. **Quest's `flash:unlock_token` + patched signature-check branch.** Requires overwriting ABL code with a
   patched copy (which we cannot) and an unlock-token command that is an OEM fastboot command; the patch itself
   is only reachable through the code overwrite.
4. **aomsin2526 / kaeru-shigure's SM8150 chain.** Works only because heap1 (immediately after RX) contains the
   live `RPMBListenerParams` → `RPMBProtocol` pointer that `oem lock` invokes; then uses `ClockDxe` bit-clear
   gadget and `UfsDxe`/LinuxLoader static addresses (non-randomized per fw, obtained via UART/crash logs), the
   LinuxLoader `cmdlist` head pointer (u32 truncation) and the real inner unlock function. On juniper the local
   sweep (8192 candidates, offsets 0x100000..0x200000, zeroing 1 MiB) showed the live var nodes (190), command
   nodes (25) and the 48-byte uncached-allocator node are NOT in the window (above 4 GiB or near 0xFFD59000);
   and no per-firmware static address list exists publicly for SM6125.
5. **xperable's arbitrary read/write and patching endgame.** Its whole chain starts with the PIE payload
   executing from ABL code (marker scan, FAIL-reply leak, then `fastboot_download_512MB_buffer_ptr` patch).
   Without executable code in the window there is no first step; its leak channel also only exists once its
   payload runs.
6. **The `strncmp` byte oracle (kaeru-shigure).** Requires the cmdlist-head write primitive that itself needs
   the live RPMB listener object. It cannot bootstrap from an inert window.
7. **Build-specific offsets, filler bytes/values (0x0C vs 0x00), transfer-size quirks** (xperable needs big USB
   transfers, kernel patch `misc/host-linux-kernel-x86-support-big-usb-transfers.patch`, `usbcore.usbfs_memory_mb=0`;
   xperable's `-b maxsize` chunks may break the exploit; kaeru's first fill must be the full 16 MiB) — these are
   harness details, not blockers by themselves.
8. **Downgrade-to-vulnerable-firmware (QuestStack).** Juniper is A-only (no second slot with an older build),
   and there is no known public pre-fix juniper firmware to switch to. The juniper ABL build date 2020-12-08 is
   *after* the 2020-11-18 fix commit, yet the bug is live there (local, live-verified) — so that ABL build simply
   never carried the fix.

### What DOES transfer (ideas, not ready techniques)

- The **methodology**: find a live pointer-bearing object inside the 16 MiB window; if none, no public path
  exists. The window sweep approach (Oracle A) matches what aomsin2526 did to find `RPMBListenerParams`.
- The **trigger patterns**: malformed `flash:` sequence (PTP), 16 MiB bulk-OUT then `getvar:all` (KEY2 — the
  info-var enumeration path), 16 MiB `oem lock` payload then `oem unlock` (SM8150), `flash:unlock_token` (Quest).
  On juniper the overflow is already live via a 16 MiB bulk-OUT, so trigger variants matter only for which ABL
  handler consumes the corrupted state afterwards.
- The **position-independent self-locating payload** (xperable) is the best public candidate if any executable
  mapping could be reached by the overflow — but local evidence says the window has none.
- The **negative evidence**: the SD665 replication failure (Wade) plus the SM8150 "separate heap" statement
  means nobody has published a successful CVE-2021-1931 unlock on SM665-class hardware or on any layout where
  the window is inert.

---

## 11. Gaps / things not found

- No review thread for commit 0727b7b0 (edk2-devel archive blocked; tianocore master does not contain
  QcomModulePkg; commit sits in Qualcomm ABL mirror history).
- No document specific to SM6125/trinket ABL layout, heap addresses, or fastboot buffer address.
- No juniper/SM6125 CVE-2021-1931 attempt anywhere public.
- XDA thread 4799802 (Quest 2 v59 unlock) was not fetched in full — only its title/statement via search
  ("Quest 2 on v59 has been bootloader unlocked as well … v60 set one rollback efuse … can't downgrade/unlock on
  v60 or higher").
- XDA thread 4771932 (Tama xperable) not read in full; the Tama numbers above come from the README and
  thread 4771931.

---

## 12. Source index

| # | Source | URL | Date |
|---|---|---|---|
| 1 | edk2/Qualcomm ABL fix commit 0727b7b0 | https://github.com/tianocore/edk2/commit/0727b7b0d4cafb091397b76f75a3a4f66852a361 (mirror https://github.com/QRD-Development/abl/commit/0727b7b0d4cafb091397b76f75a3a4f66852a361) | 2020-11-18 |
| 2 | Qualcomm July 2021 bulletin | https://docs.qualcomm.com/product/publicresources/securitybulletin/july-2021-bulletin.html | 2021-07-05 |
| 3 | NVD entry | https://nvd.nist.gov/vuln/detail/CVE-2021-1931 | pub. 2021-07-13 |
| 4 | CVE record | https://cveawg.mitre.org/api/cve/CVE-2021-1931 | — |
| 5 | Pen Test Partners blog | https://www.pentestpartners.com/security-blog/breaking-the-android-bootloader-on-the-qualcomm-snapdragon-660/ | 2021-08-09 |
| 6 | DEF CON 29 slides | https://media.defcon.org/DEF%20CON%2029/DEF%20CON%2029%20presentations/Christopher%20Wade%20-%20Breaking%20Secure%20Bootloaders.pdf | 2021-08 |
| 7 | QPSS 2022 slides | https://www.qualcomm.com/content/dam/qcomm-martech/dm-assets/documents/qpss22-christopher-wade.pdf | 2022 |
| 8 | stanw47 KEY2 research | https://github.com/stanw47/Blackberry-Key2-Research | — |
| 9 | kibo | https://github.com/BotchedRPR/kibo | 2026-03 |
| 10 | FakeShell KEY2 PoC | https://github.com/FakeShell/CVE-2021-1931-BBRY-KEY2 | 2025-05-04 |
| 11 | XDA KEY2 thread | https://xdaforums.com/t/unlock-bootloader-blackberry-key2-athena-key2-le-luna.4781022/ | 2026-03-04 |
| 12 | xperable | https://github.com/j4nn/xperable | 2025-12-16 |
| 13 | XDA xperable threads | https://xdaforums.com/t/xz1c-xz1-xzp-xperable-xperia-abl-fastboot-exploit-cve-2021-1931.4771931/ , https://xdaforums.com/t/xz2-xz2c-xz2p-xz3-xperable-xperia-abl-fastboot-exploit-cve-2021-1931.4771932/ | 2025-12 |
| 14 | aomsin2526 Xperia 5 PoC | https://github.com/aomsin2526/xperia_5_bl_unlocker_poc | 2026-07-02 |
| 15 | XDA Xperia 5 thread | https://xdaforums.com/t/xperia-5-so-01m-bootloader-unlock.4802353/ | 2026-09 |
| 16 | kaeru-shigure issue #1 | https://github.com/aomsin2526/xperia_5_bl_unlocker_poc/issues/1 | 2026-11-15 |
| 17 | darknight1050 Quest unlocker | https://github.com/darknight1050/quest-bootloader-unlocker | — |
| 18 | quest1-bootloader-unlocker-web | https://github.com/darknight1050/quest1-bootloader-unlocker-web | — |
| 19 | QuestStack | https://github.com/starseed12345/QuestStack | 2026 |
| 20 | XDA Quest 2 v59 | https://xdaforums.com/t/quest-2-on-v59-has-been-bootloader-unlocked-aswell.4799802/ | — |
| 21 | xbl_config memorymap example | https://github.com/theboringhumane/Root-My-Galaxy-Payloads-SM-S928B/blob/main/evidence/xbl-memorymap.md | — |
| 22 | XBLConfigReader | https://github.com/Project-Aloha/XBLConfigReader | — |
| 23 | xbltools | https://github.com/linux-msm/xbltools | — |

Scratch copies of most fetched texts (blog text, DEF CON/QPSS text, xperable README, KEY2 doc, issue dump,
Quest sources, aomsin main.c) are under `agents_out/_r2_71_scratch/`.
