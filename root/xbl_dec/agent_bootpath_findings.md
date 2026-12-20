# Agent 2 findings — XBL VerifiedBootDxe RWDeviceState / ABL device-info path & security-state reachability

Scope: XBL `RWDeviceState` (`sub_156C`), XBL/ABL security-state masks, ABL device-info
init/writeback, the `devinfo` partition, and whether any other partition feeds the lock state.
Device access was strictly read-only (root daemon `su -c` for reads only). Nothing was written to
the device, nothing rebooted, exploit not re-run.

Files re-read: `root/xbl_dec/sub_00156C.c`, `dis_156C.txt`, `sub_00391C.c`, `sub_0038C0.c`,
`sub_0037F0.c`, `sub_00288C.c`, `sub_002A28.c`, `sub_006CA4.c`, `sub_006CB4.c`,
`sub_001D64.c`; `root/abl_dec/sub_022F28.c`, `sub_017E98.c`, `sub_018630.c`, `sub_018730.c`,
`sub_0228A8.c`, `sub_022A08.c`, `sub_03AAC4.c`, `sub_039AC8.c`, `sub_04073C.c`;
raw disassembly via capstone of `firmware/xbl_unpack/vb_dxe.efi` and
`firmware/abl_unpacked2/abl_pe.efi` (file offset == RVA in both).

---

## TL;DR

1. TZ security state `S` (returned by SCM SIP syscall `0x2000404`, XBL `sub_37F0`) is masked twice:
   - `need_rpmb = (S & 0x47) == 0x40`  — XBL `sub_391C`
   - `secure    = (S & 0x67) == 0x40`  — XBL `sub_38C0` = VB protocol `Is_Device_Secure` (+0x38)
2. **On this device `secure` is TRUE**: the `fastboot getvar all` capture taken earlier from this
   handset (`fastboot_getvar_all.txt`) shows `secure:yes` (and `unlocked:no`). ABL builds the
   `secure` getvar directly from `Is_Device_Secure() != 0` (proof below). Since
   `(S & 0x67) == 0x40` implies `(S & 0x47) == 0x40`, `need_rpmb` is TRUE as well.
3. **Consequence: the `devinfo` partition branches in XBL `RWDeviceState` are unreachable on this
   device** — both the direct ones (`need_rpmb == 0`) and both fallback ones (RPMB failure +
   `secure == 0`). RWDeviceState always goes through the keymaster TA (RPMB, cmds 0x202/0x203)
   and, on failure, returns 0x50.
4. The `devinfo` partition (`/dev/block/sde39`, PARTNAME=devinfo, 4096 B) is all zeros and is not
   consulted. **Writing a valid `ANDROID-BOOT!` struct into sde39 would have no effect on the next
   boot** while the device remains in the current security state (it would only matter if
   `(S & 0x47) != 0x40`, which TZ alone controls).

---

## 1. Security-state masks and branch reachability (verified against disassembly)

`sub_37F0` (XBL 0x37F0): `ScmSipSysCall(proto, 0x2000404, 0, buf80, &cnt)`; success only if
returned status `== 0` **and** `cnt == 1`; state = `*(u32 *)(buf80+8)`. Any failure → `0xFFFFFFFF`
and `sub_391C` / `sub_38C0` return error 0x50.

`sub_391C` (0x391C): `*out = ((S & 0x47) == 0x40)`.
`sub_38C0` (0x38C0): `*out = ((S & 0x67) == 0x40)`.
`Is_Device_Secure` (VB proto +0x38, tail of XBL `sub_1D64`, 0x1D64..): calls `sub_38C0`; on error logs
"VB: Is_Device_Secure: Cannot read security state", else writes the byte to out.

`RWDeviceState` = XBL `sub_156C` (proto slot +0x08, args: `(proto, op, buf, len)`):

```
v48[0] = sub_391C()            ; need_rpmb = ((S & 0x47) == 0x40)   [dis_156C 0x15c8]
...
1630-1668: always builds UTF-16 L"devinfo" in v50:
    4E9C = strlen, 4F18 = ascii copy to v51, 2834 = ascii->UTF16 v51 -> v50
1670/1674: if v48[0] == 0  -> skip keymaster, go to dispatch (direct devinfo path)
            else: LocateProtocol(Qseecom GUID @0xE0E8); if dword_E1F4==0
                  QseecomStartApp("keymaster") (wide L"keymaster" @0xA044 string)
1730: op==0 (read) -> 17F0;  op==1 (write) -> 173C;  else "invalid operation"
```

Read path (op 0):
- `17F0: if v48[0]==0` → `18CC: sub_288C(L"devinfo", buf, len)` → "Succeed using devinfo!" (direct).
- else: `sub_6CA4(1)` = alloc 4096 pool buffer; cmd `{0x202, buf_lo32, 0x1000}` (12 B) via
  Qseecom SendCmd (`[proto+0x18]`), rsp 12 B, checked via rsp[2] (`var_D8`) == 0.
  - success → `memcpy_s(buf, len, rpmb_buf, 4096)` (truncated to len; ABL passes 0x998) → "Succeed using rpmb!".
  - failure → `sub_38C0()`; error → "Cannot read security state!" exit 0x50;
    `v49[0]!=0` (secure) → log "read_req err …" exit 0x50;
    `v49[0]==0` → `loc_1A40: sub_288C(L"devinfo", …)` (read fallback) → "Succeed using devinfo!".

Write path (op 1):
- `173C: if v48[0]==0` → `18A8: sub_2A28(L"devinfo", buf, len)` (direct).
- else: alloc 4096, cmd 0x202 read first; if fail → `sub_38C0()`;
  error → exit 0x50; secure → "wread_req err …" exit 0x50; not secure → `loc_1A10: sub_2A28(L"devinfo", …)` fallback.
  If read ok: `memcpy_s(rpmb_buf, 4096, caller_buf, len)` then cmd `0x203` write; on failure
  "write_req err …" → exit 0x50 (no fallback there).

`sub_288C` (read): `sub_4600(0x606, {0,0,0,name}, ...)` partition-handle lookup on the wide name,
allocates the whole partition (`(last_block+1)*block_size`), reads it via block-IO and
`memcpy_s(dst, len, part, part_size)`; `sub_2A28` (write): same lookup, reads the whole partition,
overwrites its first `len` bytes and writes the whole partition back.

### State-value class table

| Class | Condition | RWDeviceState behaviour | Reachable on this device? |
|---|---|---|---|
| A | `(S & 0x67) == 0x40` (secure) ⟹ `(S & 0x47) == 0x40` | RPMB only; on error 0x50; devinfo never touched | **YES (current state)** |
| B | `(S & 0x47) == 0x40` and `(S & 0x67) != 0x40` (i.e. bit 0x20 set too) | RPMB first; on RPMB failure falls back to devinfo partition | no |
| C | `(S & 0x47) != 0x40` | direct devinfo partition (keymaster never started) | no |

Class A values: `S = 0x40 | x` with `x & 0x67 == 0` (x may only use bits 0x08, 0x10, 0x80+);
e.g. 0x40, 0x48, 0x50, 0x58, 0xC0, 0xD0….
Class B values: `S = 0x60 | x` with `x & 0x67 == 0`; e.g. 0x60, 0x68, 0x70, 0x78, 0xE0….
Class C: everything else — no bit 0x40, or any of bits 0..2 set (0x04/0x02/0x01).
(Meaning of the individual bits beyond 0x40 is TZ-internal; only the masks matter.)

**Verdict: on this device the devinfo fallback branches (decompiled source lines ~161 write / ~216
read) and the direct devinfo branches (lines ~116 / ~255) are all unreachable.** They require
either `(S & 0x47) != 0x40` or `(S & 0x67) != 0x40`, both false here.

---

## 2. Actual security-state evidence

- `fastboot_getvar_all.txt` (captured earlier from this handset, serialno 1387a80d0013):
  `(bootloader) secure:yes`, `(bootloader) unlocked:no`, `partition-size:devinfo: 0x1000`.
- ABL getvar handler (`sub_039AC8`, raw at 0x39FF4):
  ```
  39ff4: bl 0x18630          ; Is_Device_Secure()
  39ff8: bl 0x3e760          ; loads x8 = "yes" (0x45CF6), x9 = "no" (0x529DC); w0 unchanged
  39ffc: tst w0, #0xff
  3a004: csel x1, x9, x8, eq ; eq (w0&0xff==0) -> x1 = x9 = "no"; else x1 = x8 = "yes"
  3a008: x0 = 0x529DF "secure"; bl 0x3DB08   ; builds "secure:<value>"
  ```
  so `secure:yes` ⟺ `sub_18630()` returned nonzero.
- `sub_18630` (ABL, verified in raw disasm 0x18630): LocateProtocol(VB GUID @ `qword_55FC0`),
  then `ldr x8,[x0,#0x38]; blr x8` → XBL `Is_Device_Secure` → `sub_38C0` → `(S & 0x67) == 0x40`.
  ⇒ **`secure:yes` proves `(S & 0x67) == 0x40`.**

Corroborating runtime reads (today, read-only):
- `getprop`: `ro.boot.verifiedbootstate=green`, `ro.boot.flash.locked=1`,
  `ro.boot.vbmeta.device_state=locked`, `ro.boot.secureboot=yes`, `ro.oem_unlock_supported=1`,
  `sys.oem_unlock_allowed=0`.
- `/proc/cmdline` (root): `androidboot.verifiedbootstate=green androidboot.keymaster=1
  androidboot.vbmeta.device_state=locked … androidboot.secureboot=yes …` (no `flash.locked` in
  cmdline; `ro.boot.flash.locked` is derived in Android userspace — does not matter here).
- `/dev/block/by-name/devinfo` (sde39) content: **4096 bytes, all zero** (re-read today via root →
  `root/xbl_dec/devinfo_now.bin`, nonzero count 0). No `ANDROID-BOOT!` magic anywhere ⇒ the
  devinfo-partition path has never populated it (consistent with Class A).
- XBL/ABL do not log into anything readable from Android: `dmesg` and
  `/sys/fs/pstore/console-ramoops-0` contain no `VB:` / `Succeed using` strings; `logfs`
  (sde46) is an empty FAT12 volume (label LOGFS). So there is no direct "Succeed using rpmb!"
  log line; the `secure:yes` getvar is the direct evidence for the state.

---

## 3. ABL device-info init and the VB-protocol wrapper

`sub_17E98(op, buf, len)` (ABL 0x17E98..0x17FA0, verified in raw disasm):
```
LocateProtocol(proto GUID @ qword_55FC0) -> x24-0x10
17f28: ldur x0,[x24,#-0x10]  ; proto
17f2c: w1 = w23 (op), x2 = x22 (buf), w3 = w21 (len)
17f38: ldr x8,[x0,#8]; blr x8   ; VB protocol slot +0x08 = XBL RWDeviceState
```
Errors: "Unable to locate VB protocol: %r" / "VBRwDevice failed with: %r".
The only direct callers are the device-info init (0x22F28), the setters below, and a read at
0x1D158. All op=1 writes pass the exact same XBL RWDeviceState gate, so they all live/die by the
same Class A/B/C logic.

`sub_22F28` (ABL 0x22F28..0x230C0, raw disasm), the boot-time device-info init:
```
if (byte_6B310 & 1) return;                       ; once per boot
v = sub_17E98(0, &unk_6A978, 0x998)               ; op=0 READ, len 2456
if (v != 0) { "Unable to Read Device Info: %r"; return v; }   ; error is logged, not fatal here
byte_6B310 = 1;
if (sub_42970(&unk_6A978, "ANDROID-BOOT!", 13) == 0) return 0;  ; magic MATCH -> keep what was read
; magic MISMATCH -> fresh init:
log "Device Magic does not match"
memset(&unk_6A978, 0, 0x998)  (BS+0x168)
memcpy(&unk_6A978, "ANDROID-BOOT!", 13) (BS+0x160)
[+0x94] = 0; memset(+0x898, 0x100); memset(+0x98, 0x800)
w0 = sub_18630()             ; Is_Device_Secure() via VB proto +0x38
[+0x0F] = 0
[+0x0D] = (w0 & 0xff) == 0   ; unlock  = !Is_Device_Secure   (cset w8, eq)
[+0x0E] = (w0 & 0xff) == 0   ; critical unlock = !Is_Device_Secure
[+0x90] = 1
sub_17E98(1, &unk_6A978, 0x998)  ; op=1 WRITE; error -> "Unable to Write Device Info: %r"
```
So on a secure device with a magic mismatch, init writes `unlock=0, critical=0` — i.e. locked;
on a non-secure device it would write 1/1.

Other RWDeviceState callers in ABL (all `op=1`, len 0x998, i.e. "set field then write back"):
0x2292C ([+0x0F] setter), 0x229BC ([+0x90]), 0x22AA4 ([+0x0D]), 0x22AF8/0x22B64 ([+0x0E]),
0x22C54 ([+0x0D]), 0x22E58 (struct bulk update), 0x2324C ([+0x898]), 0x23368 ([+0x94]),
0x233FC ([+0x94]). Read at 0x1D158 (op=0, alloc 0x998). `sub_22A08` is the unlock setter that
writes byte 0x0D/0x0E via `sub_17E98(1)` and then calls `sub_18730` (VB proto +0x30 Reset_State).

**Next-boot behaviour if sde39 held a valid struct:** the struct checked by `sub_22F28` comes from
`sub_17E98(0)` → XBL `RWDeviceState` → RPMB (Class A). The devinfo partition is never read, so its
content is ignored regardless of magic/flags. (If a Class C/B state ever applied, ABL would read
sde39, sub_17E98(0) would return a copy of the partition, magic would match, `sub_22F28` would
return 0 early and keep the flags from it.)

---

## 4. `devinfo` partition = sde39, 4096 bytes

- `/dev/block/by-name/devinfo -> /dev/block/sde39` (readlink today).
- `/sys/class/block/sde39/uevent`: `MAJOR=259 MINOR=25 DEVNAME=sde39 DEVTYPE=partition PARTN=39 PARTNAME=devinfo`.
- `/sys/class/block/sde39/size` = 8 (512-byte sectors) = 4096 bytes.
- fastboot: `partition-size:devinfo: 0x1000`.
- live content: 4096 bytes all zero (`root/xbl_dec/devinfo_now.bin`); matches earlier `root/device/devinfo.bin`.
- XBL looks it up as UTF-16 L"devinfo" via `sub_4600(0x606, {0,0,0,name}, …)` (same GPT name from
  which Android's ueventd makes the `by-name` symlink). Mapping confirmed.

---

## 5. Other partitions vs the lock state

- XBL `vb_dxe.efi` (VerifiedBootDxe) strings: only `devinfo`, `rpmb`, `keymaster`. No frp / misc /
  oeminfo / persist / metadata / limits / secdata / uefivarstore strings at all. So XBL's VB path
  reads only the RPMB block (keymaster TA) or the `devinfo` partition.
- ABL: the stored lock state (byte_6A985/6A986, the only inputs to `getvar unlocked` and the AVB
  `read_is_device_unlocked` callback) is set only by `sub_22A08` and persists only via
  `sub_17E98(1)` (VB proto). Nothing else writes those bytes.
- `frp`: read in the getvar/vsm code (wide L"frp" @0x53E6E) — the last byte & 1 becomes
  `dword_72420` = `get_unlock_ability` (and logged as "IsAllowUnlock is %d"). It gates whether the
  unlock flow may proceed; it is not the stored lock state and does not change what XBL reads.
- `oeminfo`: `sub_4073C` (`oeminfo_read`, wide L"oeminfo") — getvar/info only.
- `misc`: "Error Reading from misc partition", "FFBM info from misc" — boot-reason/FFBM only.
- `persist`/`metadata` strings in ABL are AVB/other logs ("persistent digest", "Public key
  metadata"), not partitions feeding the lock state; `limits`, `secdata`, `uefivarstore` do not
  appear in ABL at all.
- Verdict: no other partition is consulted for the lock state by the boot path.

---

## 6. Device-info struct layout (ABL view; offsets within `unk_6A978`, size 0x998 = 2456)

| Offset | Size | Meaning / init value |
|---|---|---|
| 0x000 | 13 | magic `"ANDROID-BOOT!"` (0x41 0x4E 0x44 0x52 0x4F 0x49 0x44 0x2D 0x42 0x4F 0x4F 0x54 0x21) |
| 0x00D | 1 | unlock flag (`byte_6A985`); init = `!Is_Device_Secure()` |
| 0x00E | 1 | critical unlock (`byte_6A986`); init = `!Is_Device_Secure()` |
| 0x00F | 1 | `byte_6A987`; init 0 (settable separately, setter @0x2292C) |
| 0x010-0x08F | 128 | zero at init |
| 0x090 | 1 | `byte_6AA08` = 1 at init (setter @0x229BC) |
| 0x091-0x093 | 3 | zero |
| 0x094 | 4 | dword (`dword_6AA0C`) = 0 at init; setters @0x23368 / 0x233FC |
| 0x098-0x897 | 2048 | zero at init (`unk_6AA10`) |
| 0x898-0x997 | 256 | zero at init (`unk_6B210`; setter @0x2324C stores qwords) |

The struct is the same 0x998 bytes in both storage paths: ABL always passes len=0x998 to
RWDeviceState; the RPMB path reads/writes a full 4096-byte RPMB block with the struct at offset 0;
the devinfo-partition path writes the struct at offset 0 of the 4096-byte partition (the rest of
the partition is read-modify-written untouched).

**"Write procedure if reachable" (it is not, on this device):** would be `dd` of a 4096-byte image
with magic + 0x0D/0x0E = 1 to `/dev/block/by-name/devinfo` (sde39) from root (`base64` pipe, as
with any partition dump), then reboot — ABL would then keep the flags from that buffer. This is
recorded only for completeness; doing it now changes nothing at boot.

---

## 7. Side observations (context for agent 1 / cross-check)

- ABL calls XBL's `Send_Milestone` (VB proto slot +0x20) in its boot flow: ABL string
  "Sending Milestone Call" @0x4427D, then at 0x2CD4..0x2CE0 `ldr x0,[x8]; ldr x8,[x0,#0x20];
  blr x8`; failure → "Error sending milestone call to TZ" @0x44295.
- XBL `Send_Milestone` (vb_dxe.efi 0x1A80): starts keymaster app "keymaster" if needed, then
  `QseecomSendCmd` with **cmd 0x204** (4-byte req/rsp, at 0x1B70: `mov w8,#0x204`), then
  `sub_3A6C(10,&v)` / `sub_3A38` and `sub_3978(22)` (`set_fuse (TZ_HLOS_BL_MILESTONE_FUSE)`).
- TA handler 0x204 is `km_set_milestone` → `qsee_blow_sw_fuse(1)` — the same fuse id (1) that
  `qsee_is_sw_fuse_blown(1)` checks at the top of TA handler 0x202/0x203 (which yields the
  -15/"fuse already blown" seen from HLOS). So the TA gate is consistent with the bootloader
  blowing the sw fuse at the milestone step, after ABL has already read device-info via RPMB.
  (Agent 1's area — not verified by execution here.)

## Artifacts created (local, read-only pulls)

- `root/xbl_dec/devinfo_now.bin` — fresh read of sde39 today (4096 B, all zero)
- `root/xbl_dec/console-ramoops-0.bin` — pulled pstore console (no XBL strings)
- `root/xbl_dec/logfs_head.bin` — first 256 KB of logfs (empty FAT12, label LOGFS)
- `root/xbl_dec/init_aosp.bin` — pulled /system/bin/init (only to check where
  `ro.boot.flash.locked` string lives; inconclusive, nothing depends on it)
