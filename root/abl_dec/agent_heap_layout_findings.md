# Agent D — Heap layout around RX/TX and the overflow window map `[RX+0x100000, RX+0x1000000]`

Task: determine what `UsbDeviceAllocateBuffer` does and where the 1 MiB RX/TX buffers come from, enumerate what is allocated around them (UsbfnDwc3Dxe, UsbDeviceDxe, ABL fastboot init), and deliver a concrete map of candidate objects inside the 15 MiB overflow window above RX with their layouts and the most promising victim. Static analysis only (no reboot, no writes, no exploit re-run); runtime-derived numbers come only from the already-captured `fastboot_getvar_all.txt`.

---

## 0. TL;DR

* RX = 1 MiB, TX = 1 MiB, both are `UsbFnAllocateTransferBuffer` → `UsbfnDwc3Dxe`'s **UncachedMemoryAllocationLib** (`sub_F32C` → `sub_EFC4`): `gBS->AllocatePages(AllocateMaxAddress, EfiBootServicesData, pages, MaxAddress=0xFFFFFFFF)` → DxeCore's `FindFreePagesI` picks the **highest-addressed fitting EfiConventionalMemory block below 4 GiB**, top-down, 4 KiB aligned.
* The live UEFI memory map at fastboot-init time has a largest conventional block of exactly **0x7FD59000** (derived, uniquely, from the device's own `max-download-size:804263936` + the code; §4). The fastboot **download buffer** (0x5FE03000 = 1.5 GiB) is allocated from the top of that block *before* RX.
* Between the download buffer and RX, exactly **one** other uncached allocation happens: UsbDeviceDxe's **16 KiB control-transfer buffer** (`qword_A330`, `DevSmInitialize` → `UsbFnAllocateTransferBuffer(0x4000)`, called inside `UsbDeviceStartEx` at `sub_37AAC` line 105, before RX at line 121).
* Everything else allocated in that interval is **pool** (`gBS->AllocatePool`): ~190 fastboot variable nodes (24 B each), UsbDeviceDxe descriptor blobs (pool), leaked filesystem-superblock buffers, and the 48-byte uncached-allocator bookkeeping node for the control buffer. Whether these pool pages land in the window or above 4 GiB depends on one unresolved fact (does DxeCore's GCD contain conventional RAM above 4 GiB?).
* **Window map, two variants** (X = RX base):
  * **Case A (pool above 4 GiB)** — window = 16 KiB control buffer (`X+0x100000`) + first 14.98 MiB of the download buffer. Nothing in it is a control object; the control buffer is *never read* (only freed). → no useful victim in the window.
  * **Case B (pool below 4 GiB)** — window = 1 pool page holding the control buffer's unseen 48-byte allocator node (`X+0x100000`), then the control buffer (16 KiB), then P′ bytes of pool pages (fastboot var-node list + superblock buffers + descriptors), then the download buffer. → the pool pages are the interesting targets: the fastboot variable list nodes (arbitrary NUL-terminated read via `getvar all`), and the uncached-allocator node page (allocator-metadata corruption → potential pointer forge on the next uncached alloc/free).
* **No function pointers and no EFI_EVENT objects are in the window in either case.** In particular the `EFI_EVENT.NotifyFunction` idea (agent C route A) cannot hit anything here: every event created before fastboot init lives in pool allocated *before* the download buffer (i.e. at higher addresses than the download buffer, far outside the 15 MiB window), and post-RX pool/uncached allocations go *below* TX, not above RX.
* Confidence: allocator mechanics and allocation order are proven from code; the numerical placement of the block top (0xFFD59000 vs 0x100000000) and case A/B are **not** statically provable from the binaries alone.

---

## 1. `UsbDeviceAllocateBuffer` (UsbDeviceDxe 0x1984) and the RX/TX buffers

Interface: `off_6B370` → UsbDevice protocol interface at UsbDeviceDxe RVA `0xa0c8` (offsets): `+0x10` Send `0x1578`, `+0x18` GetEvent `0x1608`, `+0x20` **AllocateBuffer `0x1984`**, `+0x28` FreeBuffer `0x1a04`, `+0x48` StartEx `0x1bf4`.

```
sub_1984(UsbDeviceAllocateBuffer, size, &out):
    v4 = off_A3D0            ; UsbFnIo protocol interface (UsbfnDwc3Dxe instance + 8)
    v4[12](v4, size, out)    ; = *(v4+0x60) = *(instance+104) = UsbfnAllocateTransferBuffer = sub_3300
```

`UsbfnDwc3Dxe` (`175_pe32.bin`):

```
sub_3300(this, size, &out):  *out = sub_F32C(size, 1024)
sub_F32C(size, align):       align <= 0x1000 -> align = 0x1000; pages = ceil(size/4096)
                             return sub_EFC4(4 /*EfiBootServicesData*/, pages, align)
sub_EFC4(type=4, pages, align):
    ; walks free list off_18410 (nodes: +0 base, +8 aligned ptr, +16 pages, +24 dword type,
    ;   +28 byte used, +32/+40 LIST_ENTRY) - empty at fastboot time, so:
    v20 = 0xFFFFFFFF
    gBS->AllocatePages(1 /*AllocateMaxAddress*/, 4, pages, &v20)   ; off_18440[5], gBS+0x28
      (retry with 0 /*AllocateAnyPages*/ only if that fails)
    gDS SetMemoryAttributes(Ex) ... ; sub_E420 ; sub_FCA0
    node = sub_CFE8(48)  (= gBS->AllocatePool(type 4, 48))   ; NOTE: AFTER the pages
    node[0]=v20; node[1]=(v20+align-1)&~(align-1); node[2]=pages; node[3]=4; used=1; insert list
    return node[1]
sub_F344(ptr):  walks list, finds node with node[1]==ptr, sets used=0, qword_18788 += pages<<12
```

DxeCore allocation policy (`002_pe32.bin`, gBS at `0x244b8`, AllocatePages `0xFD30` → `sub_1091C`, `sub_1082C`, `sub_106B4`):

* `sub_106B4(MaxAddress, MinAddress, NoPages, ..., Alignment=0x1000, flag)`: returns 0 if `MaxAddress < 0xFFF`; walks GCD descriptors (list `off_25340`) with type 7 (EfiConventionalMemory); of all fits picks the one with the **largest ending address** (`v20 = (min(desc.End, MaxAddress_aligned) + 1) & -0x1000 − 1`); returns `v20 + 1 − size`.
* `sub_1082C(MaxAddress, pages, memtype)`:
  1. per-memtype preferred range only if `mMemoryTypeStatistics[memtype].MaximumAddress <= MaxAddress` — the stats are zero: the `gEfiMemoryTypeInformationGuid` HOB (GUID `9f04194c-3741-d34d-9c10-8b97a83ffdfa`, `unk_240C8`) has no producer anywhere in XBL (only occurrence is inside DxeCore), so stats stay 0 and `sub_106B4(0, …)` immediately returns 0. Step 1 never fires.
  2. soft ceiling `qword_25298` (init `-1`): for MaxAddress=0xFFFFFFFF this is skipped (`-1 > 0xFFFFFFFF` as unsigned); for MaxAddress=`-1` (AllocateAnyPages, i.e. **gBS->AllocatePool**) it runs `sub_106B4(MaxAddress=-1…)` → **top-most conventional memory anywhere**.
  3. general `sub_106B4(MaxAddress, …)`.
* Therefore:
  * uncached buffers (RX, TX, control buffer, download buffer, event buffer, EP rings) = AllocateMaxAddress 0xFFFFFFFF = **top of the highest conventional block below 4 GiB**, descending;
  * pool allocations (`gBS->AllocatePool`) = AllocateAnyPages = **top of all conventional memory**, descending (above 4 GiB if GCD has conventional RAM there).

RX/TX allocation sites: ABL `sub_37AAC` (ln_37aac.c):

* line 105: `UsbDeviceStartEx(&qword_6B388)` (`off_6B370[9]`)
* line 121: `(*off_6B370 + 4)(0x100000, &qword_6B378)` → RX (`sub_1984(0x100000)` → `sub_EFC4(4, 256, 0x1000)`)
* line 134: `(…)(0x100000, &qword_6B380)` → TX (same, 256 pages)
* then `sub_1D5C8` (menu), then the event loop (`sub_37808`).

The overflow itself (round 2): in command mode `byte_72414==0`, on IN-complete `sub_37808` re-arms bulk-OUT with `sub_381F4()` = 0x1000000 into `qword_6B378` (RX) — 16 MiB into a 1 MiB buffer. Window = RX bytes `[0x100000, 0x1000000)`.

---

## 2. Allocation chronology between the download buffer and RX

`sub_39AC8` (fastboot init, called from `sub_37AAC` line 65):

1. `sub_3A990`: optional wt-region check; only if the checksum at `0x62000000` matches does it call `UsbDeviceAllocateBuffer(MEMORY[0x62000048], &qword_6B408)` (a **different** uncached buffer, placed at the top before anything below it; irrelevant to the window — the download buffer is 1.5 GiB tall so nothing allocated before it is within 16 MiB of RX).
2. `GetMemoryMap` → `sub_1D14(size+4096)` (pool buffer) → `GetMemoryMap` → scan type-7 descriptors for the largest `NumberOfPages` → `qword_72458 = (max_pages << 12) = S`; pool buffer freed (`sub_1D3C`) at line 232 (before the download buffer).
3. Loop (lines 290-325): `qword_72458 = round_up_page((3*S)>>2)`, fail if `< 64 MiB` (`v25>>26==0`), clamp at `0x60000000`; `sub_3E9EC()` = thunk calling `*((UsbDevice iface)+0x20)` = `UsbDeviceAllocateBuffer(qword_72458, &buf)`; on failure shrink 25 % and retry. **This is the fastboot download buffer** (`qword_72440`/`qword_72448` = base, `qword_72450` = end, `qword_72428/72458/72480` = logical max-download-size after the shift).
4. line 326: `SetMem(buf, qword_72458, 0)`.
5. line 334: `qword_72458 = qword_72458 >> (sub_E2E8()!=2)` — `sub_E2E8` is the storage-type probe (strings "UFS"/"EMMC"/"NAND": UFS→1, EMMC→0, NAND→2, other→2/3). This device is UFS ⇒ returns 1 ⇒ **shift by 1**; the allocation is twice the advertised `max-download-size`.
6. lines 368-751: publish variables via `sub_3DB08(name,value)` → `sub_1D14(24)` = AllocateZeroPool(24): 4 vars, then partition loop (85 partitions: `partition-size:<n>`, `partition-type:<n>`), each partition also does `sub_1D14(sector_size)` superblock temp buffers (line 509, **never freed** in this function), FRP read buffer `sub_1D14(sector)` (line 697, freed at 709), then remaining vars. Total = 190 entries (matches the 190 `(bootloader) …` lines of `fastboot_getvar_all.txt`; `getvar all` walks exactly `qword_72470`, `sub_3B120` at 0x3bff8).
7. Back in `sub_37AAC`: `sub_37F38` (GetVariable reads), then line 105 `UsbDeviceStartEx` (`sub_1BF4`):
   * `off_A3D0[15]` StopController (`sub_33D0`→`sub_604C`; controller not yet running, no alloc),
   * `off_A3D0[14]` nop (`sub_33C8`),
   * `sub_3B58` UsbDevDescInitDescriptorsEx → pool only: `sub_4570(18)` = `sub_453C(4,18)` → `sub_44FC` → `gBS->AllocatePool(type 4, size)`; plus `sub_3F84/sub_3848/sub_3980/sub_3AA4` (pool),
   * **`sub_1FB8` DevSmInitialize**: `qword_A338 = 0x4000`; `(*(iface+96))(iface, 0x4000, &qword_A330)` = **`UsbFnAllocateTransferBuffer(0x4000)` → 16 KiB control-transfer buffer**; `qword_A300 = iface`; callbacks `off_A128[0](&off_A118, 6)`,
   * `off_A3D0[18]` ConfigureEnableEndpointsEx (`sub_25D4`): `sub_604C`, `sub_8430` (ValidateDeviceInfo, pure validation, no alloc), `sub_6030` (flags) — **no allocation**.
8. line 121: RX (256 pages), line 134: TX (256 pages).

After RX/TX (all go *below* TX, never into the window): first `UsbDeviceGetEvent` → `sub_1608` calls `off_A3D0[9]` = `sub_2F5C` → `UsbfnDwcCorePoll` `sub_6384` → `sub_618C(1)` → `sub_37A8` UsbfnDwcCoreInitImpl: event buffer `sub_F32C(0x1000,0x1000)` (uncached, 1 page), EP0 rings `sub_F32C(0x50,0x10)` ×2 dirs (uncached, 1 page each; node `sub_CFE8(24*v6)`), `sub_8D6C` pool structs; later SET_CONFIGURATION → `sub_2478` → `sub_7F28` UpdateDeviceInfo (uncached descriptor buffer) + `sub_4278` per-endpoint rings `sub_F32C(0x50,0x10)` (uncached, below TX).

---

## 3. What the uncached allocator does to the layout (and the node-page subtlety)

* `sub_EFC4` allocates the **pages first**, then the **48-byte pool node** (and inserts it). The node page is therefore allocated *after* (i.e. at a lower address than) the buffer pages, in the pool region.
* For the control buffer this matters: its node page is allocated **after** the control buffer pages, and is the last pool allocation before RX. See case B in §5.
* No uncached buffer is ever freed before RX (free list empty), so there is no reuse that could disturb the descending order. `sub_F344` only clears `used` and adjusts a counter; it matches nodes by the `aligned ptr` field.

---

## 4. Derived numbers (from the device's own `max-download-size`)

`fastboot_getvar_all.txt`: `max-download-size:804263936` = `0x2FF01800`.

* UFS ⇒ `sub_E2E8()!=2` ⇒ shift 1 ⇒ the buffer size requested in the loop was `0x2FF01800 << 1 = 0x5FE03000`.
* `round_up_page((3*S)>>2) = 0x5FE03000` has the **unique** page-aligned solution `S = 0x7FD59000` (= 2045.3 MiB = largest `EfiConventionalMemory` descriptor in the live UEFI memory map at that moment; the 64 MiB minimum check passes, the 0x60000000 cap was not hit, and the number is not `0x30000000`/`0x24000000` so there was no clamp and no retry).
* `0x7FD59000 = 2 GiB − 0x2A7000`; the block must end at `0xFFD59000` or `0x100000000` (only the two ways a 2 GiB-sized block under 4 GiB fits the DT banks `[0x80000000,0xC0000000)` + `[0xC0000000,0x140000000)`). It cannot be the 40 MiB `"DXE Heap"` row of the xbl_config DeviceConfig `[MemoryMap]` table quoted in `agent_leak_findings.md`: that table lists no row above 0x62100000, and a 40 MiB-only conventional map would make `sub_39AC8` abort with `"ERROR: Allocation fail for minimim buffer for fastboot"` (its `<64 MiB` check) — yet fastboot works and reports 768 MiB. So DxeCore's live GCD conventional memory is not (only) that table; it must include the SBL/DT System-RAM ranges.
* Download buffer (requested 0x5FE03000) took the top of that block:
  * block `[0x80000000, 0xFFD59000)` → download buffer `[0x9FF56000, 0xFFD59000)`;
  * block `[0x802A7000, 0x100000000)` → download buffer `[0xA01FD000, 0x100000000)` (add 0x2A7000 to every address below).
  The report uses the first variant as the anchor; the second is a constant +0x2A7000 shift and changes nothing structurally.

---

## 5. Window map — `[X+0x100000, X+0x1000000)` where X = RX base

### Case A — pool allocations land above 4 GiB (high memory is EfiConventionalMemory)

```
X = RX base = 0x9FF42000   (anchor; alt. 0xA00F9000)
X+0x000000 .. X+0x100000   RX, 1 MiB (the fuzzed buffer)
X+0x100000 .. X+0x1004000  UsbDeviceDxe control-transfer buffer, 0x4000 (qword_A330)
X+0x1004000 .. X+0x1000000 fastboot download buffer bytes 0 .. 0xEFC000 (14.98 MiB of it)
```
(Numeric anchor: control buffer `[0x9FF52000, 0x9FF56000)`, download buffer `[0x9FF56000, 0xFFD59000)`, TX `[0x9FE42000, 0x9FF42000)`.)

### Case B — pool allocations land below 4 GiB (same region, top-down, interleaved in time)

```
X+0x000000 .. X+0x100000   RX
X+0x100000 .. X+0x101000   EDK2 pool page holding the 48-byte uncached-allocator node of the
                           control buffer  (node: +0 base, +8 aligned ptr, +16 pages, +24 type,
                           +28 used, +32/+40 LIST_ENTRY)  [allocated AFTER the 0x4000 pages]
X+0x101000 .. X+0x105000   control-transfer buffer, 0x4000 (qword_A330)
X+0x105000 .. X+0x105000+P' pool pages allocated between the download-buffer alloc and the
                           control-buffer alloc: ~190 fastboot var nodes (24 B each -> 1 page
                           each, see §6.3), leaked filesystem superblock buffers (1-2 pages
                           per fs probe: unknown count, up to ~2 per partition), UsbDeviceDxe
                           descriptor pool blobs.  P' is roughly 0xBE000 .. 0x280000.
X+0x105000+P' .. X+0x1000000  first (0xEFB000 - P') bytes of the fastboot download buffer
```
In case B the block top is `0xFFD59000` = `0x100000000 − 0x2A7000`, and the 0x2A7000 is consistent with early DxeCore pool allocations carved from the top (which would itself *prove* case B, since with high memory conventional those early allocations would have gone above 4 GiB instead).

---

## 6. Candidate objects inside the window — layouts and usefulness

### 6.1 UsbDeviceDxe control-transfer buffer (`qword_A330`, 0x4000 at the start of the window in case A, at +0x1000 in case B)

* Allocated once in `DevSmInitialize` (`sub_1FB8`) via `UsbFnAllocateTransferBuffer(0x4000)`; size global `qword_A338 = 0x4000`.
* **Never read or written as data.** IDA xrefs to `qword_A330`: `0x1fdc` (store of the returned pointer inside `sub_1FB8`) and `0x20a8`/`0x20e4`, both in `sub_2094` (`DevSmCleanup`: `sub_1E04(qword_A300, &byte_A320)` abort-control-transfer, then `(*(qword_A300+104))(qword_A300, qword_A330)` = FreeTransferBuffer). `sub_2094` is only reached from `sub_1FB8`'s failure path; it does not run in normal operation.
* The EP0 data path uses other buffers (pool payloads from `sub_4570(8)`, descriptor blobs, etc.).
* **Verdict: inert.** Overwriting its contents has no effect. `FreeTransferBuffer` looks up the node by the pointer value held in the global, not from the buffer contents.

### 6.2 Pool page with the uncached-allocator node (case B only, at `X+0x100000`)

* Page layout: EDK2 `POOL_HEAD` at page start, then the 48-byte node allocated by `sub_CFE8(48)` inside `sub_EFC4` right after the 4 control-buffer pages were allocated (`sub_CFE8(48)` = `gBS->AllocatePool(4,48)`; page-granular).
* Node fields consumed later:
  * `+0` base, `+8` aligned ptr returned to callers (for 4 KiB alignment equals base), `+16` pages (4), `+24` dword type (4), `+28` byte used (1), `+32/+40` LIST_ENTRY in `off_18410` (head in UsbfnDwc3Dxe data).
  * `sub_F344(ptr)` (free): walks `off_18410` by `next`, compares `node[1] == ptr`, sets `used=0`, `qword_18788 += pages<<12`.
  * `sub_EFC4` (alloc): walks the same list; for nodes with `used==0 && type==4 && (aligned & (align-1))==0`: exact `pages==requested` → returns `node[1]`; otherwise best-fit larger.
* What an overwrite could do (requires case B and a known address): set `used=0` on this or a forged node so the next uncached allocation (e.g. SET_CONFIGURATION path `sub_7F28` descriptor buffer `sub_F32C(len+18,0x400)` or `sub_4278` EP rings `sub_F32C(0x50,0x10)`) reuses it and returns `node[0]`/`node[1]` as the transfer buffer → the driver then writes descriptors/TRBs there (candidate arbitrary-write, but the fake pointer must be a valid writable address and the list must remain walkable). Also the freed-node path and the LIST_ENTRY pointers are classic unlink-style targets, but `sub_F344` never removes nodes (no unlink write), and list insertion only happens for a freshly allocated node (`sub_C978`), so the write primitive is weaker than a textbook unlink: the realistic effect is returning an attacker-chosen pointer from a future `sub_F32C`.
* The uncached node list head and `qword_18788` live in UsbfnDwc3Dxe's `.data`, not in the window.
* **Verdict: interesting but conditional; complex; needs leak of RX base.**

### 6.3 Fastboot variable list nodes (case B only, in the pool pages between control buffer and download buffer)

* `sub_3DB08(name,value)`: `n = sub_1D14(24)` (AllocateZeroPool(24), one pool page each); `n->next = qword_72470; qword_72470 = n; n->name = name; n->value = value;` → node layout `{ +0 next; +8 name char*; +16 value char*; }`.
* List head `qword_72470` (ABL `.data`). Reader: the huge fastboot dispatcher `sub_3B120` (`getvar` handlers): `getvar all` walks `qword_72470` starting at 0x3bff8: for each node it compares `node[1]` (name) with "has-slot" etc. and formats `name:value` into the response (which goes out via the TX buffer — `sub_37808` Send path). `sub_399B0` walks the list at shutdown.
* 190 nodes exist at runtime (170 partition-type/size + 20 misc, matching the 190 lines in `fastboot_getvar_all.txt`); all are allocated **after** the download buffer (first `sub_3DB08` is line 368, buffer alloc is line 308), so in case B they are in-window.
* Overwrite effect: attacker controls `next`, `name` and `value` pointers of any node(s) they can reach.
  * `getvar all` (or `getvar <name>`) then reads the string(s) at these pointers and sends them back: **arbitrary NUL-terminated read oracle** if the attacker supplies a valid address (needs agent E's address knowledge; a bad pointer → data abort → reset).
  * Keeping `name` intact and only rewriting `value` gives a clean leak of an arbitrary address without disturbing the walk.
  * Rewriting the `unlocked` node's value string to `"yes"` does **not** change the real lock state (the lock byte is `unk_6A978`+0xD = `byte_6A985` in ABL `.bss`); it only affects how `getvar` reports it.
* **Verdict: the most promising in-window victim in case B** — a clean arbitrary-read primitive feeding the address problem, with no write needed to ABL code pointers.

### 6.4 Fastboot download buffer (in the window in both cases; 16 KiB + P' from the window base)

* 0x5FE03000 bytes, base `qword_72440`/`qword_72448`, end `qword_72450`, logical size `qword_72428/72458/72480` = 0x2FF01800, zeroed by SetMem.
* Holds `download:` image data; written by the OUT handler when `byte_72414==1` (`qword_72448`), consumed by `flash`/`boot`/etc. as raw data. Contains no pointers or bookkeeping read by code; the progress pointers/counters are ABL globals.
* **Verdict: not a victim.** Scribbling over it is equivalent to uploading chosen data, which the attacker can already do with `fastboot download`.

---

## 7. Victim ranking

1. **Case B: fastboot variable-node pool pages (arbitrary read via `getvar all`)** — direct value: leaks memory contents once an address is known/guessed; can be used to verify layouts/leak further pointers. Layout `{next,name,value}` is trivial; requires only that pool is below 4 GiB and that pool pages fall inside `[X+0x105000, X+0x1000000)`.
2. **Case B: uncached-allocator node page at `X+0x100000`** — potential pointer-return primitive on the next uncached alloc (SET_CONFIGURATION etc.), but needs a valid fake address and careful list invariants; harder than (1).
3. **Case A: nothing.** The 16 KiB control buffer is dead memory; the then-adjacent download buffer is plain staging data. Under case A this overflow has no exploitable object inside the 15 MiB window at all — an exploit would have to rely on colliding with allocations placed there later/other primitives.

Not present in the window in any case:
* any function-pointer table or EFI_EVENT (events/protocols/instances are pool objects allocated before the download buffer → above it, unreachable from RX within 16 MiB);
* ABL/UsbDeviceDxe/UsbfnDwc3Dxe globals (`qword_6B378`, `qword_A330`, `qword_72470`, …) — all in module `.data/.bss`, not adjacent to the heap buffers;
* UsbfnDwc3Dxe per-instance structure, EP rings, event buffer, URB nodes — instance was allocated at driver load before fastboot; event buffer/rings allocated after RX/TX sit **below TX**, not above RX; the 32 URB nodes (pool, 1120 B each) were allocated at driver load (before the download buffer).

---

## 8. Uncertainties (static analysis cannot prove the runtime layout)

1. **Case A vs case B** — whether DxeCore's GCD contains EfiConventionalMemory above 4 GiB. Decisive for whether any pool page is in the window.
   * Evidence for case B: the block size 0x7FD59000 = 2 GiB − 0x2A7000 looks like early DXE pool allocations carved top-down from `[0x80000000, 0x100000000)` (that also fits the DeviceConfig table not listing any DDR above 0x62100000).
   * Evidence for case A: on many QCOM 4 GB phones the UEFI memory map does expose conventional RAM above 4 GiB; then early pool allocations would live there and the 0x2A7000 hole must be a fixed reservation.
   * Also open: block top is `0xFFD59000` or `0x100000000` (constant +0x2A7000 shift of the whole window).
2. **P′** — exact number of pool pages between the control buffer and the download buffer in case B (var nodes 190 pages are certain if pool is there; the leaked superblock temp allocations depend on the registered filesystem handlers and partition count; descriptor pools add a handful).
3. Whether `sub_3A990`'s wt-region checksum matches (would add one more uncached allocation above the download buffer; does not affect the window).
4. Not checked: the exact runtime behaviour of pool mod: whether `sub_1D14`'s AllocateZeroPool really maps to page-granular EDK2 pool (it does per DxeCore's Pool.c design; each 24 B alloc consumes ≥1 page).

How to settle on the device (when a reboot/fastboot session is permitted): any leak of a heap pointer (or a calibration crash address) tells the block top immediately; the predicted RX is `0x9FF42000`/`0xA00F9000` in case A or `(0x9FF56000 − P′ − 0x14000 − 0x100000)` in case B. A `getvar all` test after an overflow that only pokes the pool region (offset `X+0x105000..`) tells whether nodes are there.

---

## 9. Evidence index

* `root/abl_dec/ln_37aac.c` — fastboot entry order (`sub_39AC8` → `sub_37F38` → StartEx line 105 → RX 121 → TX 134).
* `root/abl_dec/ln_37808.c` — event pump; re-arm with `sub_381F4()`=0x1000000 into `qword_6B378` (command mode).
* `root/abl_dec/sub_039AC8.c` — memory-map scan (195-232), download-buffer alloc loop (290-325), SetMem (326), shift (334), var publishing (368-751), superblock temp allocs (509, never freed), FRP alloc/free (697/709).
* `root/abl_dec/sub_00E2E8.c` — storage probe (UFS=1, EMMC=0, NAND=2).
* ABL `sub_3DB08` (24-byte var node `{next,name,value}`), `sub_3B120` (getvar/all walker at 0x3bff8), `sub_399B0`, `sub_1D14/sub_1D3C` (pool).
* UsbDeviceDxe (`181_pe32.bin`, IDA `8042a7d6e07f`): `sub_1984` AllocateBuffer, `sub_1A04` FreeBuffer, `sub_1BF4` UsbDeviceStartEx, `sub_1FB8` DevSmInitialize, `sub_2094` cleanup, `sub_3B58` descriptors, `sub_4570/sub_453C/sub_44FC` pool helper, `sub_1608` GetEvent, `sub_1D00` IssueXfer; xrefs: `qword_A330` only at 0x1fdc/0x20a8/0x20e4; only `sub_1984` and `sub_1FB8` call `UsbFnAllocateTransferBuffer` (`iface+96`).
* UsbfnDwc3Dxe (`175_pe32.bin`, IDA `b0fc5f469d98`): `sub_3300/sub_3384/sub_317C/sub_32B8`, `sub_F32C`, `sub_EFC4`, `sub_F344`, `sub_F37C`, `sub_CFE8`, `sub_37A8`, `sub_4278`, `sub_7F28`, `sub_8D6C`, `sub_618C`, `sub_25D4`, `sub_8430`, `sub_6030`, `sub_604C`, `sub_154C`.
* DxeCore (`002_pe32.bin`, IDA `716b73618e8b`): gBS `0x244b8`, `sub_FD30`, `sub_1091C`, `sub_1082C`, `sub_106B4`, `sub_EFB4` AllocatePool, `sub_E1A0` (memory-type info HOB absent), `qword_25298=-1`, `mMemoryTypeStatistics` at `qword_24F98`.
* `fastboot_getvar_all.txt` — `max-download-size:804263936`, 190 variables, partition list.
* `root/abl_dec/agent_leak_findings.md` — xbl_config DeviceConfig `[MemoryMap]` text (see §4 caveat: 40 MiB "DXE Heap Conv" cannot be the whole live conventional map).
