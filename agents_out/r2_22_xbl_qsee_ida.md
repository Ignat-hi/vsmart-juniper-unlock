# r2_22 — XBL / QSEE boot-state, devinfo and charger-path IDA analysis

Agent: r2_22 (secondary IDA RE around ABL: XBL, QSEE/keymaster TA, devinfo, secure-boot state, charger screen).
Method: static-only. IDA Pro 9.5 via MCP (`vb_dxe.efi` instance closed after use; `keymaster.bin` instance
`f802fc138d40` closed at end), capstone scans with Python 3.13. No phone access, no writes, no reboots.

Files read first: `AGENTS.md`, `debug_state.md`, `root/xbl_dec/agent_bootpath_findings.md` (+ `sub_00156C.c`,
`dis_156C.txt`, `sub_001C24.c`, `sub_001D64.c`, `sub_244C.c`, `sub_00288C.c`, `sub_002A28.c`, `sub_0038C0.c`,
`sub_00391C.c`, `sub_0037F0.c`), `root/abl_dec/agent_exploit_design.md`, `agent_vsm_auth_findings.md`,
`agent_abl_vuln_findings.md`, `sub_022A08.c`, `sub_022F28.c`, `sub_017E98.c`, `sub_018730.c`, `sub_03CCC4.c`,
`root/qsee/agent_ta_findings.md`, `agent_pa_findings.md`.

---

## TL;DR (what is new in this report)

1. **The keymaster TA dispatch table starts at vaddr `0x31628` (file `0x34628`), 63 entries of 16 bytes
   `{u32 cmd, u32 flags, u64 handler}`** — not at file `0x34728` (that is entry #16 = `0x200`). Agent 1's survey
   missed the first 16 entries: the Android Keymaster HAL command family `0x107..0x118`
   (GENERATE_KEY 0x108, IMPORT_KEY 0x10b, EXPORT_KEY 0x10c, DELETE_KEY 0x10d, **DELETE_ALL_KEYS 0x10e**,
   BEGIN/UPDATE/FINISH/ABORT 0x10f/0x111/0x112/0x113, UPGRADE 0x114, ATTEST 0x115, **CONFIGURE 0x116**,
   IMPORT_WRAPPED_KEY 0x117, VERIFY_AUTHORIZATION 0x118). Full table below.
2. **Exact dispatcher gate decoded** (TA `sub_824`, 0xa5c..0xa9c): flag bit0 (`flags&1`) → reject `-0x40`
   iff `dword_31A7C >= 2 && byte_32104 == 0`; flag bit8 (`flags&0x100`) → lazy storage init
   (`qsee_query_rpmb_enablement` + `qsee_stor_device_init` + open BTMK/22KG) if `byte_32209 == 0`.
   `dword_31A7C` = hal_major_version, written **only** by cmd `0x207` SET_VERSION (handler `0x6d0`, one-shot
   `byte_32108`); `byte_32104` is set by the CONFIGURE path (`0x116` → `0xb114` → `sub_21CDC`).
3. **In fastboot the HAL version stays 0** (no SET_VERSION from XBL or ABL: a MOVZ-immediate scan of all XBL
   drivers + ABL finds no keymaster-context `0x207`; only vb_dxe, TzDxe and ABL even contain the string
   "keymaster"; vb_dxe itself sends 0x202/0x203/0x204/0x10e (+ROT/boot-state)). Therefore the `b0` gate for
   `0x10E` (XBL Reset_State) **passes in fastboot**, i.e. `sub_18730()` → `sub_1C24` → keymaster 0x10E is not
   rejected for version reasons. (Static conclusion; not executed on the phone.)
4. **0x10E does not erase the device-state slot**: `0x10E` → `0x2050` → `sub_FC1C` zeroes BTMK sub-range
   index 2 = sectors 16..39 (`0x3000` = 12288 bytes, `km_delete_all_keys_rpmb`) + `sub_EBBC` clears 16 key
   slots. `0x202/0x203` use BTMK sub-range **index 0** (sectors 0..7, `0x1000`; call sites `0xb828`/`0xbabc`,
   `W0 = 0`). So DELETE_ALL_KEYS and the device-state blob live in disjoint RPMB ranges — unlock survives it.
5. **XBL VB `DeviceInit` (0x14a4) and `VerifyImage` (0x244c) are dead code on this platform**: the VB protocol
   GUID appears only in vb_dxe itself (`xbl_inner.bin` @0x86724) and in ABL's 4 wrappers
   (0x2164, 0x17ee4, 0x18670, 0x187a8 → sub_17E98 RWDeviceState, sub_18630 Is_Device_Secure, sub_18730
   Reset_State, + Send_Milestone via slot +0x20 at 0x2cdc). The "unlocked ⇒ dword_E158=1 ⇒ VerifyImage
   returns 0" bypass is unreachable.
6. **`fastboot continue` calls LoadImageAndAuth** (handler 0x3d4a8 → 0x3d4f0 → `sub_1E6C`), which ends in the
   `0x204` milestone call → blows sw-fuse #1 → kills 0x202/0x203 for the rest of the boot. The exploit must
   never issue `continue` before persisting.
7. **Charger-screen flag `byte_6A987`** is read only through `sub_228D8` (callers: `sub_13B4` boot decision,
   `sub_21670` FindBootableSlot, `sub_39AC8` getvar, `sub_3D680` getvar, `sub_3CCC4` handler). No
   verification/lock-state effect: off-mode charge only feeds ` androidboot.mode=charger`
   (appended in `sub_196B8` at 0x19d54 / 0x1a8f0). No state confusion found.

---

## 1. Boot-state map

### 1.1 XBL VerifiedBootDxe (`root/firmware/xbl_unpack/vb_dxe.efi` = 018_pe32.bin, 65536 B)

Protocol GUID `{8e5eff91-21b6-47d3-af2b-c15a01e020ec}` (vb_dxe 0xe0a8; ABL qword_55FC0). Interface table at
0xe160: version word `0x10002`, then method pointers:

| slot | fn | role |
|---|---|---|
| +0x08 | 0x156C | RWDeviceState(proto, op, buf, len): op0 read / op1 write of the 0x998 device-info blob |
| +0x10 | 0x14A4 | DeviceInit(ptr2bytes) — **no callers** |
| +0x18 | 0x1F88 | (SendROT family) |
| +0x20 | 0x1A80 | Send_Milestone → keymaster 0x204, then SIP 0x2000801 set_fuse(22) |
| +0x28 | 0x244C | VerifyImage — **no callers** |
| +0x30 | 0x1C24 | Reset_State → keymaster **0x10E** (req 4 B, rsp 4 B) |
| +0x38 | 0x23E8 | Is_Device_Secure → sub_38C0: `sec = (S & 0x67) == 0x40` |
| +0x40 | 0x26EC | (unused by ABL) |
| +0x48 | 0x2754 | GetCertFingerPrint |

Security state `S` = SCM SIP syscall `0x2000404` (XBL `sub_37F0`; needs status==0 and cnt==1).
`need_rpmb = (S & 0x47) == 0x40` (`sub_391C`), `secure = (S & 0x67) == 0x40` (`sub_38C0`).
This device is `secure:yes` ⇒ Class A ⇒ RWDeviceState always uses keymaster 0x202 (read) / 0x203 (write);
devinfo-partition branches (`sub_288C` / `sub_2A28`, wide L"devinfo" → sde39) are unreachable, and sde39 is
all-zero anyway. `sub_288C`=`memcpy_s(dst, len, part, part_size)` with len=0x998 ≤ part_size=4096: no parser
overflow; `sub_2A28` would overflow only if len > part_size (never: ABL passes 0x998).

Dead-API detail (why it cannot be used): `sub_14A4(ptr)`: `word_E1E0 = *(u16*)ptr; if (ptr[0] != 0)
{ dword_E158 = 1; "Device is unlocked! Skipping..." } ; byte_E1F0 = 1`. `sub_244C`: `if (dword_E158 == 1)
return 0;` else AVB with states green=0 / orange=1 / yellow=2 / red=3 and digest at image+44 → dword_E1F8.
Nothing in XBL or ABL calls either method (GUID xref check), so `dword_E158` stays 0 and the VB verify always
runs the real check. (Also note XBL's VB VerifyImage is not the Android AVB at all; ABL does AVB itself.)

`sub_1D64` (SendROT/SendBootState tail) sends keymaster 0x201/0x208 and then Is_Device_Secure; the only
sw-fuse-relevant commands actually seen from vb_dxe are 0x202/0x203/0x204/0x10E (MOVZ immediates at
0x178c, 0x1830, 0x19a8, 0x1b70, 0x1d00).

### 1.2 ABL device-info block and the unlock flag

`unk_6A978` (0x998 B), magic `"ANDROID-BOOT!"` at +0x00..+0x0C:

| offset | addr | field |
|---|---|---|
| +0x0D | 0x6A985 | `byte_6A985` unlock flag (getter `sub_228A8`, 0x228a8) |
| +0x0E | 0x6A986 | `byte_6A986` critical flag (getter `sub_228B8`) |
| +0x0F | 0x6A987 | `byte_6A987` charger-screen flag (getter `sub_228D8`, setter `sub_228F8`) |
| +0x90 | 0x6AA08 | `byte_6AA08` (getter `sub_228C8`) |
| +0x94 | ... | user-key len + 2048 B user key + 0x100-byte array |

- Init: `LinuxLoaderEntry` (`sub_1470`) always calls `sub_22F28` at 0x1558 (before fastboot / normal branch).
  `sub_22F28` reads via `sub_17E98(0)` (VB RWDeviceState op0). Magic mismatch → re-init: write magic,
  `byte_6A985 = byte_6A986 = (Is_Device_Secure() == 0)`, `byte_6A987 = 0`, `byte_6AA08 = 1`, persist
  `sub_17E98(1)`. On this locked device that is 0.
- Readers of `byte_6A985` (`sub_228A8` callers): `sub_1E6C` (LoadImageAndAuth, 0x20c0 and 0x2b30), `sub_B248`
  (AVB `read_is_device_unlocked`, call 0xb254 → feeds libavb `device_state`), `sub_1D5C8`, `sub_384F4`,
  `sub_38D38`, `sub_395D0`, `sub_39AC8` (getvar `unlocked`), `sub_3AAC4` (VSM auth gate), `sub_3B120`,
  `sub_3CCC4`, `sub_3F5F0` (VSM verify session), `sub_22450`.
- Writers of `byte_6A985`: only `sub_22A08` (0x22a8c/0x22a9c/0x22c3c/0x22c4c) and `sub_22F28` (0x23060).
- `sub_22A08(a1, a2)` (exact control flow from `sub_022A08.c`): `a1==0` → unlock field, `a1==1` → critical
  field. If `field != a2`: set field = a2, `sub_17E98(1)` (persist via VB RWDeviceState op1 → keymaster
  0x202+0x203). Then `v13 = sub_18730()` (Reset_State → 0x10E). **If `v13 != 0`: it sets
  `byte_6A985 = (a2 == 0)` (i.e. reverts to the opposite of the request; for unlock a2=1 → 0) and persists
  again.** If `v13 == 0`: clears 1088 B, builds `"recovery\n--wipe_data\n--reason=MasterClearConfirm\n--locale=en_US\n"`
  and writes the BCB (sub_291CC / sub_E2E8 / sub_17FA8 / loc_184A0), returns success.
  ⇒ The unlock write is only final if Reset_State (0x10E) returns 0.
- `sub_228F8(v)` (charger flag): only if `byte_6A987 != v` does it store and call `sub_17E98(1)`; if equal, no
  write. Called by `oem enable-charger-screen` (0x3cc48), `oem disable-charger-screen` (0x3cc9c),
  `oem off-mode-charge` (sub_3CCC4 → 0x3cdb0).
- AVB state strings appended by ABL (`androidboot.verifiedbootstate=` at 0x443e6 in sub_1E6C; state chosen at
  0x3070-0x30a8: orange=1 if flag, else green=0 if ok, else yellow=2; `androidboot.vbmeta.device_state`
  at 0x45c34; `androidboot.keymaster=1` at 0x4441a; verity cmdline via GetLEVerityCmdLine).

Fastboot command table (ABL 0x540f0..; `{name_ptr, handler}` pairs): `vsm unlock`→0x3f520, `vsm lock`→0x3fd68,
`vsm disable-verity`→0x3f4f4, `vsm get-log`→0x3f500, `vsm erase`→0x3fe38, `oem enable-charger-screen`→0x3cc1c,
`oem disable-charger-screen`→0x3cc70, `oem off-mode-charge`→0x3ccc4, `oem select-display-panel`→0x3ce34,
`oem device-info`→0x3d1c0, `oem get_bk_log`→0x3d2a4, **`continue`→0x3d4a8** (→0x3d4f0 `sub_1E6C`, then
`byte_6B406=1`, `sub_F7B8`), `reboot`→0x3d558 etc., `getvar:`→0x3d680, `download:`→0x3d920.

### 1.3 Boot-mode / charger path

- `sub_1370` → `sub_13B4`: `if (*(u8*)(v0-12) != 0 && sub_228D8() != 0) return 0; else return (byte_5C1BC==0)
  & (byte_5C1B8==0)`. Called from `sub_21670` (`FindBootableSlot`, 0x218a4) to decide the slot/boot path.
- `sub_196B8` (cmdline builder) appends ` androidboot.mode=charger` (0x4c3eb) at 0x19d54 and 0x1a8f0 with log
  "Device will boot into off mode charging".
- `oem off-mode-charge 0|1` → `sub_228F8(v)` only. `byte_6A987` xrefs: 0x22908/0x22920 (sub_228F8), 0x228e0
  (sub_228D8), 0x2304c (sub_22F28 init) — no other direct reader.
- No verification change on the charger path was found: normal boot still goes through `sub_1E6C`
  (LoadImageAndAuth at 0x190c in sub_1470); the only other `sub_1E6C` caller is `continue` (0x3d4f0).

### 1.4 Trust-chain gaps (this device)

- XBL never parses/writes devinfo partition under Class A (RWDeviceState → keymaster RPMB only).
- The RAM block `0x6A978` is the single source of truth; persisting it is unauthenticated in fastboot via the
  charger-screen toggle (`sub_228F8` → `sub_17E98(1)`); it depends only on the block still holding the magic.
- sw-fuse #1 lifecycle: blown only by keymaster `0x204` (milestone) that `sub_1E6C` sends at the end of every
  successful LoadImageAndAuth; fastboot never calls `sub_1E6C` (except `continue`) ⇒ 0x202/0x203 work there.

---

## 2. QSEE keymaster TA (`root/device/keymaster.bin`, vaddr = file − 0x3000)

### 2.1 Dispatch table (63 entries, 16 B each, at 0x31628; terminator 0xdeaddead at 0x31a18)

Format `{u32 cmd, u32 flags, u64 handler}`; flags: bit0 = HAL gate (b0), bit8 = storage-init gate (b1).

```
idx cmd      flags  b0 b1 handler     | idx cmd      flags  b0 b1 handler
 0 0x0107  0x0      0  0  0           | 32 0x0212  0x0   0 0 0xc154
 1 0x0108  0x1      1  0  0xe54       | 33 0x0213  0x0   0 0 0xc3b8
 2 0x0109  0x1      1  0  0xfb0       | 34 0x0214  0x0   0 0 0xdb7c
 3 0x010b  0x1      1  0  0x10b8      | 35 0x0215  0x0   0 0 0xc4b0
 4 0x010c  0x1      1  0  0x1268      | 36 0x1001  0x100 0 1 0x9598
 5 0x010d  0x1      1  0  0x1f68      | 37 0x1002  0x100 0 1 0xa3d8
 6 0x010e  0x1      1  0  0x2050      | 38 0x1003  0x100 0 1 0xaa44
 7 0x010f  0x1      1  0  0x1498      | 39 0x1004  0x100 0 1 0xabc0
 8 0x0111  0x1      1  0  0x16cc      | 40 0x1501  0x100 0 1 0xa260
 9 0x0112  0x1      1  0  0x1a94      | 41 0x1502  0x100 0 1 0xaa3c
10 0x0113  0x1      1  0  0x1e18      | 42 0x1503  0x100 0 1 0xaabc
11 0x0114  0x1      1  0  0x27130     | 43 0x1504  0x100 0 1 0xac18
12 0x0115  0x1      1  0  0xc4c0      | 44 0x0508  0x101 1 1 0x162f0
13 0x0116  0x0      0  0  0xb114      | 45 0x0509  0x101 1 1 0x162e8
14 0x0117  0x101    1  1  0x1bfdc     | 46 0x050b  0x101 1 1 0x162f0
15 0x0118  0x0      0  0  0x1ef64     | 47 0x050c  0x101 1 1 0x162e8
16 0x0200  0x100    0  1  0x5e4       | 48 0x050d  0x101 1 1 0x162e8
17 0x0201  0x0      0  0  0xbb54      | 49 0x050e  0x101 1 1 0x162e8
18 0x0202  0x100    0  1  0xb62c      | 50 0x050f  0x101 1 1 0x16c4
19 0x0203  0x100    0  1  0xb8c0      | 51 0x0511  0x101 1 1 0x1a8c
20 0x0204  0x0      0  0  0xbe3c      | 52 0x0512  0x101 1 1 0x1e10
21 0x0205  0x0      0  0  0xbe90      | 53 0x0513  0x101 1 1 0x1f60
22 0x0207  0x100    0  1  0x6d0       | 54 0x0514  0x101 1 1 0x162e8
23 0x0208  0x0      0  0  0xb2f0      | 55 0x0515  0x101 1 1 0xc4b8
24 0x020a  0x100    0  1  0xd7b8      | 56 0x0517  0x101 1 1 0x162f0
25 0x020b  0x100    0  1  0xda84      | 57 0x0702  0x101 1 1 0xdb74
26 0x020c  0x100    0  1  0xda30      | 58 0x0703  0x101 1 1 0xd7b0
27 0x020d  0x0      0  0  0x162f8     | 59 0x0704  0x101 1 1 0xda7c
28 0x020e  0x0      0  0  0x1e76c     | 60 0x0705  0x101 1 1 0xda28
29 0x020f  0x0      0  0  0x1e92c     | 61 0x0706  0x0   0 0 0x1e904
30 0x0210  0x0      0  0  0x1ec4c     | 62 0x0707  0x0   0 0 0x1ec24
31 0x0211  0x0      0  0  0xbd44      | 63 0xdeaddead ...
```

### 2.2 Dispatcher (sub_824 = km_tz_app_cmd_handler) exact gates

```
0xa5c ldrb w10,[x26]        ; entry.flags bit0 (b0)
0xa60 cbz  w10, 0xa80
0xa64 adrp x11, dword_31A7C ; hal_major_version
0xa68 adrp x12, byte_32104  ; "configured" flag
0xa6c ldr  w8,[x11] ; 0xa70 ldrb w11,[x12]
0xa74 cmp  w8,#2
0xa78 ccmp w11,#0,#0,cs    ; if w8>=2 then flags = (w11-0) else 0
0xa7c b.eq 0xad8           ; reject -> w25 = -0x40 (0xFFFFFFC0), log line 0x101
0xa80 ldrb w12,[x26,#1]    ; flags bit8 (b1)
0xa84 cbz  w12, 0xa9c
0xa88..0xa98: if byte_32209 == 0 -> 0xb0c: qsee_query_rpmb_enablement; on ok
   qsee_stor_device_init + open BTMK (0x28 sectors) / 22KG (0x18), byte_32208 = 1, byte_32209 = 1
0xa9c ldur x8,[x26,#4]     ; handler (u64)
0xaa0 cbz  x8, 0xafc -> return 0 if handler==0
0xaa4..0xab4 blr x8(req, len, ...)
```

- `dword_31A7C` (initial 0) written only by handler `0x6d0` (cmd 0x207 SET_VERSION): copies 5 u32 from
  req+4..req+24 to `0x31A84, 0x31A88, 0x31A7C, 0x31A80, 0x31A78`, sets one-shot `byte_32108=1`; returns
  "already set" if called again.
- `byte_32104` written only in `sub_21CDC` (CONFIGURE deserializer, called from 0xb114 / cmd 0x116).
- So in a normal Android boot the Keymaster HAL calls 0x207 (hal_major_version=4) and 0x116 ⇒ `byte_32104=1`
  ⇒ every `b0` gated command becomes callable from HLOS (given a channel to the TA). In fastboot neither has
  happened in this boot: version=0 ⇒ the gate does not reject even if `byte_32104 == 0`.

### 2.3 Device-state vs DELETE_ALL_KEYS (why unlock survives Reset_State)

- handlers 0x202 (`0xb62c`) / 0x203 (`0xb8c0`): after `km_check_is_sw_fuse_blown(1)` (0xfab8; −15 if blown),
  storage-ready check (`byte_32208`), `km_register_shared_buffer(addr, 0x1000)` (`sub_EC94`), they call
  `sub_F848`/`sub_F980` with **index 0**, `len 0x1000`, offset 0 (`0xb828` rd, `0xbabc` wr; `W0` is 0 on
  the success path) ⇒ BTMK sub-range 0 = sectors 0..7 (W_rd/W_wr table at 0x2cd74 = {8, 8, 24} sectors).
- handler 0x10E → `0x2050` → `sub_FC1C`: `sub_28AF0(buf,0,0x3000)`; `sub_F980(2, buf, 0x3000, 0)` ⇒ zeroes
  BTMK sub-range **2** (sectors 16..39, 0x3000 B, log "km_delete_all_keys_rpmb"); then `sub_EBBC` clears the
  16 key-slot entries at 0x31B00/0x31D00. Sub-range 0 is untouched ⇒ the persisted device-state blob (and
  the unlock byte) remains after DELETE_ALL_KEYS.
- sw-fuse gate (`bl 0xfab8`) call sites: 0xbb8c (0x201), 0xb674 (0x202), 0xb908 (0x203), 0xb320 (0x208),
  0xbd74 (0x211) — only those five. 0x204 (`0xbe3c`) is the only `qsee_blow_sw_fuse(1)` caller.

### 2.4 New TZ attack surface (not in agent_ta_findings.md)

Entries 0..15 (Keymaster HAL 3/4 API) were not surveyed before. All 0x1xx except 0x107/0x116/0x118 carry
b0 (configure+version gate), 0x117 also b1. Parse-heavy candidates: 0x116 CONFIGURE (`0xb114` → `sub_21CDC`,
also sets `byte_32104`), 0x114 UPGRADE (`0x27130`), 0x115 ATTEST (`0xc4c0`), 0x117 IMPORT_WRAPPED_KEY
(`0x1bfdc`), 0x118 VERIFY_AUTHORIZATION (`0x1ef64`), 0x10b IMPORT_KEY (`0x10b8`), 0x10c EXPORT_KEY
(`0x1268`), 0x10f BEGIN (`0x1498`), 0x111 UPDATE (`0x16cc`), 0x112 FINISH (`0x1a94`).
Also entries 44..60 (0x5xx / 0x7xx) are the Keymaster 4 "operation" commands (b0=1, b1=1).
No handler in 0..15 was found to write the device-state slot or BTMK without the sw-fuse gate (0x10E only
touches sub-range 2). Audit of these parsers for memory-safety bugs is left as future work: a TZ bug there
would be the only plausible way to reach the sw-fuse-gated device-state write from Android.

---

## 3. Candidate unlock paths — feasibility

### P1 (main path, unchanged): ABL fastboot overflow → RAM `byte_6A985 = 1` → persist via charger toggle

Chain: corrupt RAM (ABL fastboot bulk-OUT overflow, other agent) so `byte_6A985 = 1` with magic
`ANDROID-BOOT!` intact → `oem off-mode-charge <v>` (or enable/disable-charger-screen) with `v != byte_6A987`
→ `sub_228F8` → `sub_17E98(1)` → VB RWDeviceState op1 → keymaster 0x202 read + 0x203 write → BTMK
sub-range 0 → next boot `sub_22F28` reads unlock=1.

Facts newly pinned down that affect this path:
- `sub_228F8` writes only when the requested charger value differs from the current `byte_6A987`; if equal it
  is a no-op (no persist). After a normal boot `byte_6A987` is 0 (init) unless previously toggled; pick
  `oem off-mode-charge 1` (or enable-charger-screen) accordingly, or read `getvar charger-screen-enabled`.
- The persistence is unauthenticated and is not gated by the VSM session (`sub_3AAC4`) — only `sub_22A08`
  (unlock/critical) is.
- **Do not call `fastboot continue`** (0x3d4a8 → LoadImageAndAuth) or boot the image before persisting:
  `sub_1E6C` sends 0x204 → blows sw-fuse #1 → from then on 0x202/0x203 return −15 in this boot.
- If the exploit instead calls `sub_22A08(0,1)` directly: after the persist it calls Reset_State (0x10E).
  Static gate analysis says it succeeds in fastboot (hal_major_version=0, gate at 0xa74 only rejects when
  ≥2 && !configured) and then wipes BCB. If it returned nonzero, `sub_22A08` would set `byte_6A985 = 0`,
  persist, and the unlock is reversed (and after a milestone blow a retry of 0x203 would fail → −15).
- The endgame (writing `byte_6A985` in RAM without destroying the magic at 0x6A978..0x6A984) is still the
  open problem (agent_exploit_design.md §3.4); nothing in XBL/QSEE found here closes it.

### P2: XBL VB DeviceInit / VerifyImage bypass (ORANGE/dword_E158)
Dead code — no callers; GUID only referenced by vb_dxe's own table and ABL's 4 wrappers. Not usable.

### P3: devinfo partition (sde39) write
No effect: Class A (`secure:yes`) ⇒ RWDeviceState never touches sde39. Only TZ can change `(S & 0x47)`.

### P4: charger / off-mode state confusion
No lock/verify state change: `byte_6A987` only reaches `sub_13B4` (boot decision) and the cmdline
`androidboot.mode=charger`; `byte_6A987` has no other direct xrefs; charger mode still calls LoadImageAndAuth
on normal boot. No bug found.

### P5: QSEE TA 0x1xx command family
New surface (see 2.4). No unlocked-state write reachable; a memory-safety bug in a 0x1xx parser is the only
route it offers, and would need a separate audit (not attempted here beyond table + gate mapping).

### P6: TZ / SCM security state `S` (0x2000404)
Only TZ computes it; the handler in `tz.mbn` was not analysed (file extracted at
`root/firmware/ota_tz/tz.mbn`, 2,002,944 B, ELF aarch64; not opened in IDA). XBL side masks verified:
`need_rpmb (S&0x47)==0x40`, `secure (S&0x67)==0x40`.

---

## 4. Extracted-but-not-analysed artefacts (for follow-up)

- `root/firmware/ota_tz/tz.mbn` (+ `uefi_sec.mbn`, `km4.mbn`, `xbl_config.elf`) — extracted from update.zip
  by this agent; tz.mbn not opened.
- XBL charger drivers (`157_pe32` ChargerExDxe, `160_pe32` QcomChargerDxeLA, `163_pe32` UsbPwrCtrlDxe,
  `193_pe32` QcomBds, `199_pe32` QcomChargerApp) — only string-level check; no unlock-relevant path expected
  because ABL controls the boot decision and all lock state lives in ABL/XBL VB.
- The 0x1xx keymaster handlers (2.4) — gate model + table only, no parser audit.

## 5. Evidence index (addresses)

| item | where |
|---|---|
| VB protocol table (version 0x10002) | vb_dxe 0xe160; GUID 0xe0a8 |
| ABL VB wrappers | 0x17ee4 (RWDeviceState), 0x18670 (Is_Device_Secure), 0x187a8 (Reset_State), 0x2164 (setup) |
| ABL VB call sites | RWDeviceState `sub_17E98`; Send_Milestone 0x2cdc (`sub_1E6C` l.1205); Reset_State `sub_18730` |
| XBL DeviceInit/VerifyImage | vb_dxe 0x14a4 / 0x244c; no callers |
| XBL Reset_State 0x10E | vb_dxe 0x1c24 (MOV W8,#0x10E @0x1d00) |
| XBL Send_Milestone 0x204 + set_fuse(22) | vb_dxe 0x1a80 (0x1b70) |
| Device-info block | 0x6a978; unlock 0x6a985; critical 0x6a986; charger 0x6a987; 0x6aa08 |
| Init / persist | `sub_22F28` (called 0x1558), `sub_17E98`, `sub_228F8`, `sub_22A08` (rollback at l.82-97) |
| Locked getter | `sub_228A8` @0x228a8; callers include 0xb254 (AVB), 0x39ac8 (getvar), 0x3aac4 (VSM), 0x3f5f0 |
| `continue` → LoadImageAndAuth | ABL 0x3d4a8 → 0x3d4f0 → `sub_1E6C`; table entry 0x541a8/0x541b0 |
| Charger boot decision | `sub_13B4` (0x13b4); getter 0x228d8; cmdline 0x19d54/0x1a8f0 (string 0x4c3eb) |
| TA table | vaddr 0x31628 (file 0x34628), 63×16 B |
| TA dispatcher gates | 0xa5c..0xa98 (b0 at 0xa64-0xa7c; b1 at 0xa80-0xa98) |
| SET_VERSION 0x207 | 0x6d0; globals 0x31a7c / 0x31a80 / 0x31a78 / 0x31a84 / 0x31a88; one-shot 0x32108 |
| configure flag | 0x32104 (written in `sub_21CDC`), CONFIGURE 0x116 → 0xb114 |
| 0x10E → wipe | 0x2050 → `sub_FC1C` (sub_F980 idx 2, 0x3000) + `sub_EBBC` |
| 0x202/0x203 device-state | `sub_B848`/`sub_F980` idx 0 (0x1000) at 0xb828 / 0xbabc |
| sw-fuse checks | `bl 0xfab8` at 0xbb8c, 0xb674, 0xb908, 0xb320, 0xbd74; blow at 0xbe58 (0x204) |

**Verdict: no new standalone unlock path found.** The static picture confirms the existing plan (ABL
fastboot RAM write → charger-toggle persist via VB RWDeviceState → keymaster 0x203 → RPMB BTMK sub-range 0),
adds the missing keymaster HAL-command surface as a TZ research target, and closes the two hoped-for XBL
shortcuts (DeviceInit/VerifyImage dead; devinfo partition dead; charger flag has no lock effect; fastboot
Reset_State gate passes).
