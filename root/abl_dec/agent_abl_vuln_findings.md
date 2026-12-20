# Agent C — ABL fastboot attack-surface review (memory corruption / logic bugs)

Inputs: `root/firmware/abl_unpacked2/abl_pe.efi` (479232 B, **file offset == RVA == IDA address**), decompiles in `root/abl_dec/`, plus the two XBL drivers that implement the USB protocol ABL calls:
`root/firmware/xbl_unpack/drv/abl_unpacked2/181_pe32.bin` = **UsbDeviceDxe** (installs the protocol ABL locates at `off_6B370`) and `175_pe32.bin` = **UsbfnDwc3Dxe** (the UsbFnIo implementation underneath it). Assumed state: **locked** (`sub_228A8()` = `byte_6A985` == 0), normal fastboot protocol over USB from the host.

---

## 1. PRIMARY FINDING — host-controlled heap overflow in the fastboot receive re-arm (16 MiB OUT transfer into a 1 MiB buffer)

### 1.1 Summary

After every fastboot reply in command mode, `sub_37808` (USB event pump) re-arms the bulk-OUT receive with length **0x1000000 (16 MiB)** into the **1 MiB** buffer `qword_6B378` (`RX`). The USB stack (UsbDeviceDxe → UsbfnDwc3Dxe → DWC3 TRBs) passes that length straight to the controller with no buffer-size check. A host that sends more than 1 MiB in a single OUT transfer gets a linear **heap overflow of up to ~15 MiB** past `qword_6B378`, with fully host-controlled bytes, in the **locked** state, with **no authentication**, **repeatable** after every reply. No VSM signature, no `flash:`, no `erase:` involved — it is triggered by ordinary fastboot traffic.

This is the only genuine memory-corruption bug found in the locked-reachable fastboot surface.

### 1.2 Evidence — ABL side (abl_pe.efi)

**RX/TX buffers are 1 MiB each** — `sub_37AAC` (fastboot init, called from `0x19a0`):

- `0x37d48–0x37d58`: `vtable[4](0x100000, &qword_6B378)` — `UsbDeviceAllocateBuffer` (protocol slot +0x20 = `0x1984` in UsbDeviceDxe), allocates the RX buffer, 0x100000 bytes.
- `0x37d60–0x37d70`: `vtable[4](0x100000, &qword_6B380)` — TX buffer, 0x100000 bytes.

Allocation order inside `sub_37aac`: `sub_39AC8(0)` (line 65: fastboot init — huge download buffer + command-list/getvar nodes) → start controller (`vtable[9]`, line 105) → RX alloc (line 121) → TX alloc (line 134). So the command-list nodes (`qword_72460`) and the download buffer are allocated **before** RX; TX is the allocation immediately after RX.

**The 16 MiB re-arm** — `sub_37808` (0x37808), endpoint event branch:

- event decode (`0x37880–0x378a0`, matches UsbDeviceDxe `0x1608` output layout): `kind=[v2-60]`, `state=[v2-48]`, `epbyte=[v2-44]`, `len=[v2-40]`. `kind==2` and `(epbyte&0xF)==1` required; bit7 of `epbyte` selects direction; branch at `0x3793c` is the **IN-complete** ("UsbDeviceTransferStatusCompleteOK", log string `0x51d0e`) case, `state==1`.
- `0x37970`: `bl sub_3AD5C` → `ldrb w0,[0x72414]` = `byte_72414` (the download-mode flag). `w21 = w0`.
- `0x37980`: `bl sub_381F4` → **`0x381f4–0x38220`**:
  ```
  x8 = &0x72410; x9 = qword_72428 (download size); x10 = qword_72430 (received)
  diff = x9 - x10
  if ((byte_72414 & 1) && ((diff >> 24) == 0)) return diff;
  return 0x1000000;                      // mov w8,#0x1000000 ; csel x0,x9,x8,ne
  ```
- `0x37988`: `cmp w21,#1; b.ne 0x37a84` — in command mode (`byte_72414 == 0`) it takes the fallback:
  - `0x37a84–0x37a8c`: `x2 = qword_6B378` (the 1 MiB RX buffer);
  - `0x37a90`: `mov w0,#1` → endpoint 1, direction bit7 = 0 (OUT / host→device);
  - `0x37a94`: `mov x1,x20` — `x20` = result of `sub_381F4` = **0x1000000**;
  - `0x37a98`: `blr x25` — `x25 = vtable[2]` (protocol slot +0x10, UsbDeviceDxe `0x1578` = UsbDeviceSend).

For contrast, the only other receive arm (connect / `0x37808` line 46: `vtable[2](1, 511, qword_6B378)`) uses 511 bytes. So the 16 MiB value is the generic "max transfer" constant (UsbFnIo's `GetMaxTransferSize` is 0xFFFFF8, see below), mistakenly used as the receive size for a 0x100000-byte buffer.

**Download mode is not affected**: when `byte_72414 == 1`, `v18 = sub_3AD4C()` = `qword_72448` (the big download buffer, size `qword_72458` ≤ 0x30000000) and `sub_381F4` returns `min(remaining, 16 MiB)` (or 16 MiB). That path stays inside its buffer. The bug is the **command-mode** branch where the arm length becomes 16 MiB but the buffer stays `qword_6B378`.

### 1.3 Evidence — XBL side (no clamp before DMA)

**UsbDeviceDxe (`181_pe32.bin`)** — protocol interface struct at `0xa0c8`: `{u32 0x10000001; fn0@+0x08=0x1424; fn1@+0x10=0x1578; fn2@+0x18=0x1608; fn3@+0x20=0x1984; fn4@+0x28=0x1a04; fn5@+0x30=0x1a60; fn6@+0x38=0x1b34; fn7@+0x40=0x1b90; fn8@+0x48=0x1bf4}`. This matches ABL's slots: `vtable[2]`(+0x10)=`0x1578` Send, `vtable[3]`(+0x18)=`0x1608` GetEvent, `vtable[4]`(+0x20)=`0x1984` AllocateBuffer.

`0x1578` (UsbDeviceSend/SendTransfer):
```
1590: and  w20, w0, #0xf        ; endpoint index
1598: ubfx w2, w0, #7, #1       ; direction = bit7
15a4: ldr  x10, [x9, #0x50]     ; UsbFnIo vtable +0x50 = UsbfnTransfer
15ac: str  x1, [sp, #8]         ; length (arg2), stored, untouched
15b0: mov  w1, w20
15b4: blr  x10                  ; (UsbFnIo, ep, dir, &length, buffer)
```
No bounds check exists here and the API has no buffer-size parameter at all.

**UsbfnDwc3Dxe (`175_pe32.bin`)**:

- `UsbfnTransfer` = `0x317c` (string xref at `0x31c4`): validates only `dir<=1`, `ep<=0xF`, non-null `&len`, non-null buffer (`0x3198–0x31bc`); reads `x3 = [&len]` (`0x322c`); tail-calls `0x5c58` with `(inst, ep, dir, len, buf, buf)` at `0x3298–0x32b4`.
- `0x5c58` (UsbfnDwcTransfer): for non-control endpoints builds the URB (`0x5db0–0x5dc4`): `[urb+0x448] = len` (= 0x1000000), `[urb+0x10] = buf` (= qword_6B378); optional packet-alignment padding only adds bytes (`0x5d4c–0x5d70`); calls `0x56fc` (`0x5e1c–0x5e30`) → `DwcPrepareURB` `0x9464`.
- `DwcPrepareURB` (`0x9464`): the **only** check on length is at `0x94dc–0x9504`: for `dir==0` and type `w4==1` (the path used from `0x5e1c`: `mov w4,#1`), it errors only if `len % maxpkt != 0` (`0x9578` string `0x13678`: "total transaction length[%d] not a multiple of the maximum packet size[%d] on phys ep[%d]"). `0x1000000` is a multiple of 512/1024 → **the check passes**. No cap against the buffer size (impossible: the API never supplies one).
- `0x56fc` → `0x9464` → `0x95a8` → `0x9ccc` (DWC TRB builder). The builder splits a transfer into TRBs of at most `0xFFFFFF` bytes: `0x9894: sub w3,w3,w4` (remaining), `0x989c: cmp w3,w14` with `0x9830: mov w14,#0xffffff`, `0x98a0: csel w3,w3,w14,lo`; loop at `0x992c–0x9a04`. Total programmed = the full length (16 MiB, or 16 MiB + one max-packet pad if the alignment flag byte `[inst+ep*2+dir+0xd1]` is set).
- The driver's own advertised max transfer size is `0xFFFFF8` (`0x32c0`, also initialised per-endpoint at `0x165c`), so ABL's `0x1000000` exceeds the driver's `GetMaxTransferSize` by 8 — and **nothing in the driver rejects it** (no comparison against 0xfffff8 anywhere in `175_pe32.bin`).

Net effect: the DWC3 controller is given a TRB chain pointing at `qword_6B378` with a 16 MiB total length. Bulk-OUT data from the host is DMA'd straight into that buffer until the length is consumed or the host sends a short packet. There is no bounce buffer or len-vs-allocation check anywhere in either driver.

### 1.4 Trigger and repeatability (locked state)

1. Device at fastboot prompt (locked is fine).
2. Send any ordinary fastboot command whose reply completes on the host (e.g. `getvar:version`), read the reply.
3. On the reply's IN completion, `sub_37808` `0x37a90` re-arms OUT with `x1 = 0x1000000` into `qword_6B378`.
4. Host sends **one** bulk-OUT transfer of N bytes, `0x100000 < N <= 0x1000000` (e.g. 2 MiB), then terminates it (short/zero-length packet; the bulk transfer completes with the actual length). The controller writes all N bytes starting at `qword_6B378` → overflow of `N - 0x100000` bytes past the 1 MiB buffer (up to 15 MiB).
5. The OUT-complete event runs `sub_393D0(len, qword_6B378)` → command mode → `sub_395D0(len, buf)` parses the first bytes as a command (host can put a benign string there; if `len>64` a NUL is written at `buf[64]` — `0x3961c–0x39628`) → reply → IN completion → step 3 arms 16 MiB again. **Unlimited repeats**, and every reply re-arms the 16 MiB request.

Constraints: only normal fastboot protocol framing (bulk OUT to ep1) is needed; no fastboot host tool is even required — raw USB bulk transfers suffice.

### 1.5 What the overflow overwrites (static reasoning; heap layout not provable statically)

- The buffer is a 4 KiB-aligned **page allocation** of 256 pages (UsbfnDwc3 aligned alloc: `0x3300` → `0xf32c` → `0xf2dc` → `0xefc4`, size rounded up to pages and align clamped to 0x1000). RX then TX are allocated back-to-back with no intervening allocation → **TX (`qword_6B380`) is the most likely immediate neighbour** at `RX+0x100000`. Overwriting TX is harmless: the fastboot code rewrites TX via CopyMem before every send.
- Beyond TX (`RX+0x200000 … RX+0x1000000`) the content is unknown at static-analysis time: the big download buffer and the command-list nodes were allocated *before* RX; after TX the remaining window is whatever the page/pool allocator placed or left there (free pages, later small-pool allocations such as `EFI_EVENT` objects from `gBS->CreateEvent` — e.g. the download-complete timer event `sub_3E954` with callback `sub_3AFE4`, or deferral events calling `sub_3B054` — these contain a `NotifyFunction` pointer + `NotifyContext`).
- Consequence: the overflow gives **control of up to 15 MiB of heap content at an offset relative to RX**, but static analysis cannot name the victim object or its distance. Exploitation needs the runtime layout (or heap grooming) plus the ABL image base (PE relocated by the loading environment; not fixed by the file).

---

## 2. Exploit sketch (toward `sub_22A08(0,1)` / setting `byte_6A985`)

Goal: set the unlock field `byte_6A985` = `unk_6A978 + 0x0D` and persist it via `sub_17E98(1)` (VB R/W device).

**Persistence already reachable unauthenticated (no memory corruption needed)** — confirmed here and consistent with agent A:
- `oem enable-charger-screen` (`0x3cc1c`) → `sub_228F8(1)` (`bl` at `0x3cc48`); `oem disable-charger-screen` (`0x3cc70`) → `sub_228F8(0)` (`bl` at `0x3cc9c`); `oem off-mode-charge 0|1` (`0x3ccc4`, `bl sub_228f8` at `0x3cdb0`, `sub_03CCC4.c:156`) → `sub_228F8(v1)`.
- `sub_228F8` (`0x228f8–0x2292c`): operates on struct base `0x6A978`; compares `[0x6A978+0xF]` (`byte_6A987`, charger-screen field) with the new byte; **only if it differs** does it store the byte and call `sub_17E98(1)` (`0x22924–0x2292c`).
- `sub_17E98` (`0x17e98`): `LocateProtocol(qword_55FC0)` → VB protocol → calls `vtable+8` (the VB write/commit) with the device-info image. `sub_22A08` (`0x22a08`) uses the same two calls after setting `byte_6A985` / `byte_6A986`.
- Therefore if `byte_6A985` is 1 in memory, issuing `oem enable-charger-screen` (choosing the toggle whose target value differs from the current `byte_6A987`, e.g. enable when the field is 0) forces a `sub_17E98(1)` write that persists the whole `0x6A978` block, including the modified unlock byte.

**Primitive needed from the overflow**: an in-memory write of 1 to `0x6A985` (or a call of `sub_22A08(0,1)`, which does the byte write + `sub_17E98(1)` itself).

**Caller ABI constraint (important)**: the fastboot dispatch (`sub_395D0`, `0x398bc–0x398c0`) calls a handler as `handler(a2 + node->offset, qword_72448, (u32)qword_72430)` — `X0` = pointer into the RX buffer, `X1` = download buffer pointer, `W2` = received count. Both `sub_22A08` (`v3 = a1`, int → low 32 bits) and `sub_3AAC4` require `W0 ∈ {0,1}`; a pointer into the RX buffer never has low-32-bits 0/1. `sub_3AAC4` additionally requires a live VSM session (`sub_3F468` → `sub_403E0()==1`) before it reaches `sub_22A08`, so it is not usable as a hijack target without a session. Hence a raw "overwrite node->handler with sub_22A08" only works if the RX buffer address is known (to pick `offset` = `-RX mod 2^32` and a name string to match — note `sub_2A56C` stops at NUL so `offset` may exceed the command length) or with a gadget that loads `W0=0,W1=1`.

**Ranked exploit routes after the overflow**:

- **(A) Heap-object hijack inside the 15 MiB window** — if a runtime-allocated `EFI_EVENT` (or other structure with a function pointer) lies in `[RX+0x100000, RX+0x1000000]`: overwrite `NotifyFunction`. The EDK2 timer/notify call delivers `(Event, NotifyContext)` in `X0,X1`; `NotifyContext` is fully attacker-controlled (8 bytes in the same object), `X0` is the event pointer. `sub_22A08`/`sub_3AAC4` cannot be reached directly from that ABI (W0 constraint), so the target would be a gadget that loads `W0,W1` from `X1`/constants, or a function whose own code writes the unlock state. Preferred trigger object: the download-complete timer event created by `sub_3E954` in the `sub_393D0` finish path (exists only transiently, 10 ms) or any event created after the buffers. Feasibility depends entirely on the heap layout after TX (unknown statically).
- **(B) Allocator-metadata write-what-where** — corrupt EDK2 pool/page allocator metadata that happens to sit in the free pages following TX (pool free-list links/headers are written into the pages themselves in DxeCore), then use the next `gBS->AllocatePool` (e.g. the 16-byte deferral node `sub_1D14(16)`, or any runtime pool allocation) to obtain an arbitrary write of a chosen pointer/value; aim it at `0x6A985` (value 1). Requires knowing the image base and the allocator state; no static confirmation possible.
- **(C) Command-node hijack via the dispatch** — the 25 table nodes are allocated in `sub_39AC8` before RX, so they are not in the overflow window under the observed allocation order; only consider if garbage collection/reuse puts them there. If achieved: set `node->name` to a known in-image string equal to the command, `node->offset` to the desired shift, `node->handler` to the target, and send that command; blocked on the same `W0 ∈ {0,1}` problem for `sub_22A08`/`sub_3AAC4` as above.
- **(D) Direct call of `sub_22A08(0,1)`** if any hijack yields controlled `X0` with low 32 bits 0/1 and `X1` byte 1 — then no separate persistence step is needed (`sub_22A08` calls `sub_17E98(1)` itself and also sets `byte_6A986` in the later branch).

Nothing in this chain is VSM-authenticated until `sub_3AAC4`'s session check; the overflow path does not go through `sub_3AAC4` at all.

---

## 3. Secondary observations and negative results

### 3.1 Auth gate — semantics correct, no mismatch bypass

- `sub_2A56C` = EDK2 `AsciiStrnCmp` clone (assert string shows `MdePkg/Library/BaseLib/String.c:1467–1471`, Pcd maximum length check): compares up to Length bytes, stops at NUL, returns 0 on match.
- `sub_3B0A0(cmd, list)` (`ln_3b0a0.c`): iterates `off_5BE50` `{char **strs; int count}` pairs; compares `sub_2A56C(cmd, str, strlen(str))` (length via `sub_3E694`). **Prefix match**.
- Lists (from `off_5BE50` pairs): 0 = `{"erase:", "set_active", "flashing get_unlock_ability"}` always denied; 1 = `{"flash:"}` denied when locked (`sub_228A8()==0`); 2 = `{"flashing unlock", "flashing lock"}` always denied.
- Dispatch (`sub_395D0` `0x3988c–0x398c0`) uses the same `sub_2A56C(cmd, node->name, node->len)` with `node->len = strlen(name)` stored at registration. The deny strings equal the handler names (`erase:`, `flash:`, `set_active`), so a command cannot match a handler while dodging its deny entry.
- Reachable locked: all `vsm *` handlers except the `disable-verity` stub, all `oem *`, `continue`, `reboot*`, `getvar:`, `download:`. Denied: `flash:`, `erase:`, `set_active`, `flashing unlock`, `flashing lock`.

### 3.2 Handlers reviewed — no other memory-safety bug found

- **`download:`** (`0x3d920–0x3dab0`): size parsed by `loc_2A924` (EDK2 `StrHexToUint64S` semantics, overflow-checked); accepts only `size != 0 && size <= qword_72458` (`0x3d9a0–0x3d9ac`); reply "DATA" built with `AsciiStrnCpyS` (9-byte bound) after `CopyMem(...,13)` into TX `qword_6B380`, sent with `vtable[2](0x81,13,txbuf)` at `0x3dac0–0x3dac8`; sets `qword_72430=0`, `byte_72414=1`.
- **Data receiver `sub_393D0`** (`0x393d0`): `received += min(size-received, len)` (`0x3943c–0x3945c`); the finish branch aligns size to block size (`sub_E658`) and only `SetMem`s if `qword_72458 > aligned`; the partial branch re-arms at `a2 + received` with `sub_381F4()` = `min(remaining,16 MiB)`. Download maths stay within the download buffer; safe. (The 16 MiB constant only hurts in command mode, where the destination is the 1 MiB RX buffer.)
- **getvar** (`0x3d680–0x3d924`): "all" builds 64-byte buffers via `AsciiStrnCpyS`/`AsciiStrnCatS` (`sub_291CC`/`sub_295B4`, bounded); named lookup via `sub_2A47C` (`strcmp`) over `qword_72470`; `partition-` path rejects `strlen(name) >= 0x24` (`0x3d7xx`), uses a 16-byte stack struct. No overflow.
- **oem select-display-panel** (`0x3ce34`): two 0x100-byte stack buffers, `AsciiStrnCatS` bounded to 0x100; `:`/space parsing. **oem off-mode-charge** (`0x3ccc4`): `"0"`/`"1"` parse then `sub_228F8`. **oem device-info** (`0x3d1c0`), **get_bk_log** (`0x3d2a4`, fixed 0x62000000 dump, magic "BLLG"): no host-controlled sizes.
- **vsm getinfo / get-session / get-session-status / get-log** (`0x3ed50/0x3ef20/0x3f3e0/0x3f500`), **vsm disable-verity** (`0x3f4f4`, stub "not support yet"): no host-controlled length/copies found.
- **vsm unlock / lock** (`0x3f520` / `0x3fd68`): require `VsmVerifySession` (`sub_3F5F0`) == 0; then `sub_3AAC4(type,1,strstr(arg,"force")!=NULL)`, which itself requires session state `sub_403E0()==1` (`sub_3F468`). `sub_3F5F0` requires `len >= 0x101` and a 75-byte header ("vbl", 0x68, session id/hash/challenge matching `unk_73804/unk_73825/dword_73848`) before the AVB verify call. **vsm erase** (`0x3fe38`): locked path calls `sub_3F5F0`; unlocked path calls the `erase:` handler `loc_38814`.
- **NUL write in `sub_395D0`** (`0x3961c–0x39628`): `STRB WZR,[buf + min(len,64)]`; `buf` ≥ 1 MiB → harmless.
- **Flash-in-progress deferral** (`0x39694–0x39710`, only when `byte_72416==1`, i.e. after an unlocked `flash:`): allocates a 16-byte node `{min(len,64), buf}` via `sub_1D14`; `gBS->CreateEvent(EVT_TIMER|EVT_NOTIFY_SIGNAL = 0x80000200, TPL 8, sub_3B054, node, &ev)` (`0x396c8`, a normal 5-arg CreateEvent — not anomalous) and `SetTimer(ev, 2, 100000)`; on expiry `sub_3B054` cancels/closes the event, calls `sub_395D0(*node, node[1])` and frees the node. Not reachable while locked.

### 3.3 Unauthenticated persistence path (state write only)

`oem enable-charger-screen` / `oem disable-charger-screen` / `oem off-mode-charge 0|1` → `sub_228F8` → `sub_17E98(1)` writes the `0x6A978` device-info block to the VB device. By itself it only toggles `[0x6A978+0xF]` (`byte_6A987`). It becomes the **persistence step** for the unlock byte `byte_6A985` (`0x6A978+0x0D`) once memory corruption sets that byte in memory (or once `sub_22A08(0,1)` is invoked).

---

## 4. Protections assessment

| Protection | Present? | Evidence |
|---|---|---|
| Stack canary | **Yes** | `qword_571A8` saved at `[frame-8]` in every function using the manual stack (`sub_1370`), checked at exit, failure → `sub_D774` (__stack_chk_fail). Irrelevant to the heap overflow. |
| Safe-string library with asserts | **Yes** | EDK2 `AsciiStrnCpyS`/`AsciiStrnCatS`/`AsciiStrnCmp` (`sub_291CC`/`sub_295B4`/`sub_2A56C`), assert wrappers with file/line (e.g. `sub_2AB8C("AsciiStrLen",1412)`, String.c:1467–1471). |
| Heap bounds / cookies | **No** | The USB receive API carries `(length, buffer)` with no buffer size; the fastboot code passes 0x1000000 for a 0x100000 allocation. |
| Pointer authentication / CFI | None seen | No PAC instructions in ABL; no CFI on indirect `BLR` (dispatch `0x398c0`, vtable calls). |
| ASLR / load address | PE is relocatable; base chosen by the loader | Image base not fixed by the file; determinism unknown without runtime observation. |
| MMU / DMA protection | Buffers are normal DMA-able memory | RX/TX are ordinary pool/page allocations; no IOMMU/restricted-DMA path in the fastboot code. |

---

## 5. Ranked verdict

1. **[HIGH — only real memory-corruption finding] Command-mode receive re-arm overflow.** `sub_37808` `0x3793c–0x37a98` + `sub_381F4` `0x381f4–0x38220`: 0x1000000-byte OUT request into the 0x100000-byte `qword_6B378`. Locked-reachable without auth, triggered by ordinary fastboot traffic, repeatable, fully host-controlled content, up to ~15 MiB linear overflow, no check in ABL or XBL (UsbDeviceDxe `0x1578`, UsbfnDwc3Dxe `0x317c`/`0x5c58`/`0x9464`/`0x9ccc`). Exploitability is conditional on heap adjacency to a useful pointer object (immediate neighbour is TX, useless) and on knowing heap/image addresses — the remaining unknowns are runtime layout facts, not open questions about the bug.
2. **[INFO] Unauthenticated device-info persistence trigger** (`sub_228F8` via `oem enable-charger-screen`/`oem off-mode-charge` → `sub_17E98(1)`). Not a bug alone; it is the final step that makes an in-memory `byte_6A985 = 1` (or a `sub_22A08(0,1)` call) survive reboot.
3. **[INFO] Auth-gate prefix matching** — same `AsciiStrnCmp` matcher and identical strings for deny lists and dispatch; no bypass found.
4. **[NONE] Other locked-reachable parsers** — download arithmetic, getvar, oem handlers and VSM stubs reviewed; no overflow or logic bug found.

---

## 6. Address quick reference

| Item | Address |
|---|---|
| USB event pump (16 MiB re-arm) | `sub_37808`, IN-complete `0x3793c–0x37998`, fallback `0x37a84–0x37a98` |
| Re-arm length helper | `sub_381F4` `0x381f4–0x38220` (returns 0x1000000 unless download flag) |
| Download-flag / download-buffer getters | `sub_3AD5C` → `byte_72414`; `sub_3AD4C` → `qword_72448` |
| RX / TX buffer allocation | `sub_37aac` `0x37d48–0x37d58` (qword_6B378, 0x100000), `0x37d60–0x37d70` (qword_6B380, 0x100000) |
| `byte_72414` / `qword_72428` / `qword_72430` / `qword_72448` / `qword_72458` | 0x72414 / 0x72428 / 0x72430 / 0x72448 / 0x72458 |
| Command list head / getvar list head | `qword_72460` / `qword_72470` (node: next, name@+8, len@+0x10, handler@+0x18) |
| Fastboot dispatch / auth gate | `sub_395D0` `0x3988c–0x398c0`, `sub_3B0A0`, `sub_2A56C` |
| Download finish (`sub_393D0`) | `0x393d0`, finish branch `0x39484–0x394d0` |
| Download command handler | `sub_3D680` `0x3d920–0x3dab0` (reply `vtable[2](0x81,13,txbuf)` at `0x3dac0–0x3dac8`) |
| Unlock setters | `sub_22A08(a1∈{0,1}, a2)` (`byte_6A985`/`byte_6A986` + `sub_17E98(1)`); `sub_3AAC4` (session-gated) |
| Device-info struct / fields | `unk_6A978` base: `+0x0D` byte_6A985 unlock, `+0x0E` byte_6A986 critical, `+0x0F` byte_6A987 charger-screen |
| Persist routine | `sub_17E98` (`0x17e98`); VB protocol locate GUID `qword_55FC0` |
| Unauthenticated persist triggers | `sub_228F8` (`0x228f8`), called from `0x3cc1c` (enable-charger-screen, call `0x3cc48`), `0x3cc70` (disable, call `0x3cc9c`), `sub_3CCC4` (off-mode-charge, call at `0x3cdb0`) |
| XBL UsbDeviceDxe protocol struct / Send / GetEvent / AllocBuffer | `181_pe32.bin` `0xa0c8` / `0x1578` / `0x1608` / `0x1984` |
| XBL UsbfnDwc3Dxe Transfer / TransferImpl / PrepareURB / TRB builder | `175_pe32.bin` `0x317c` / `0x5c58` / `0x9464` / `0x9ccc` (chunk cap `0x9830`/`0x989c–0x98a0`) |
