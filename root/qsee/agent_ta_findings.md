# keymaster64 TA — sw-fuse gate findings (agent 1)

Scope: (1) which branch produces -15; (2) what `qsee_is_sw_fuse_blown` / `qsee_blow_sw_fuse` are, where the state lives, can it be cleared, and what XBL does for `TZ_HLOS_BL_MILESTONE_FUSE`; (3) survey of every command in the TA dispatch table (file 0x34728) for ungated device-state/RPMB access; (4) globals 0x332a8 and 0x32184.

Method: static analysis only. `root/device/keymaster.bin` (512 KB dump of /dev/block/sde10) disassembled with capstone; XBL `root/firmware/xbl_unpack/vb_dxe.efi` and ABL `root/firmware/abl_unpacked2/abl_pe.efi` in IDA (instances b9ea4ca6a567, 8ff542444c45). **No TA command was sent, no device state was touched, no reboot.**

---

## (a) Exact cause of -15

**There is only one -15 exit per gated handler, and it is reached from BOTH branches — the status code alone cannot tell them apart. On this device the "fuse blown" branch is the one that fires.**

Handler 0x202 (READ_KM_DEVICE_STATE, `0xb62c`):

```
b670  add x0, sp, #4
b674  bl  #0xfab8                 ; km_check_is_sw_fuse_blown(&byte)
b678  cbnz w0, 0xb70c             ; branch 1: helper returned error (it returns -0xb)
b67c  ldrb w9, [sp,#4]
b680  cbnz w9, 0xb70c             ; branch 2: byte != 0 (fuse blown)
...
b70c  adrp x1,#0x2b000; mov w20,#-0xf; add x1,x1,#0x415   ; "-15", log "km_check_is_sw_fuse_blown failed or fuse already blown" (0x2b415)
```

Helper `km_check_is_sw_fuse_blown` @ `0xfab8`:

```
fad0  mov w0, #1                  ; fuse index = 1
fad8  add x1, sp, #4              ; bool *out
fadc  mov w2, #1                  ; size
fae8  strb wzr, [sp,#4]
faec  bl  #0xa0                   ; qsee_is_sw_fuse_blown(1, &byte, 1)
faf4  cbz w8, 0xfb20              ; success -> copy byte out, return 0
fb18  mov w0, #-0xb               ; syscall error -> -0xb
fb20  ldrb w9,[sp,#4]; strb w9,[x19]; ...
```

The identical pattern is used by the other four gated handlers (all `bl #0xfab8` at one site each, and the same `-0xf` sink + same log string 0x2b415):

| cmd | handler | `bl 0xfab8` at | -15 sink |
|---|---|---|---|
| 0x201 SET_ROT | 0xbb54 | 0xbb8c | 0xbbc4 (`mov w19,#-0xf`) |
| 0x202 READ_KM_DEVICE_STATE | 0xb62c | 0xb674 | 0xb70c (`mov w20,#-0xf`) |
| 0x203 WRITE_KM_DEVICE_STATE | 0xb8c0 | 0xb908 | (same block as 0x202) |
| 0x208 SET_BOOT_STATE | 0xb2f0 | 0xb320 | 0xb354 (`mov w19,#-0xf`) |
| 0x211 KEYMASTER_SET_VBH | 0xbd44 | 0xbd74 | 0xbdb4 (`mov w19,#-0xf`) |

`bl #0xfab8` has exactly these 5 call sites in the whole TA; `bl #0xa0` (is_sw_fuse_blown) is called at 0xfaec and twice more with fuse 0x17 (23) at 0xe0c0 / 0xe1e4 (attestation boot-state helpers, not the gate).

**Why the "fuse blown" branch is the operative one here:**

1. ABL `LoadImageAndAuth` (`sub_1E6C`, 0x1e6c–0x3518) ends with an unconditional call of the VB interface method at +0x20: `0x2cc8 "Sending Milestone Call"` → `0x2cd4 ldr x8,[sp,#0x120+var_98]; ldr x0,[x8]; ldr x8,[x0,#0x20]; blr x8`; non-zero return → `0x2d04 "Error sending milestone call to TZ"` → boot fails. All success paths fall into it; only the fastboot path skips `sub_1E6C` entirely. Android is running, so this call succeeded.
2. The +0x20 method is XBL `vb_dxe.efi!sub_1A80` (`QCOM_VB_Send_Milestone`):
   - `0x1b70..0x1b8c`: `QseecomSendCmd(app=keymaster, req={u32 0x204}, 4, resp, 4)` (W8=0x204);
   - on success `0x1ba0`: `ScmSipSysCall(0x2000603, ...)` = TZ_INFO_GET_FEATURE_VERSION_ID(feature 10); `sub_3A38(ver)` = supported if major>4 || (major==4 && minor!=0);
   - `0x1bc4`: if supported → `sub_3978(0x16)` = `ScmSipSysCall(0x2000801, {fuse_id=22})` = set_fuse(22); failure logs "QCOM_VB_Send_Milestone: set_fuse (TZ_HLOS_BL_MILESTONE_FUSE) fails!". If not supported it logs "TZ didn't support this feature" and returns 0 (the TA call already happened).
3. TA cmd 0x204 handler @ `0xbe3c` (`MILESTONE_CALL`): `cmp x1,#4`; `mov w0,#1; bl #0x70` → `qsee_blow_sw_fuse(1)` at 0xbe58; success returns 0, failure logs "km_set_milestone" (0x2b611) and returns -0xa. `bl #0x70` has exactly this one call site.
4. So during the current boot the TA executed `qsee_blow_sw_fuse(1)` successfully. When Android's client later calls 0x202, `qsee_is_sw_fuse_blown(1,&b,1)` returns success with b=1 → `0xb680 cbnz` → -15.

There is no HLOS-visible way to separate the branches (same status, same log string). The conclusion rests on the call chain above plus the corroborating public evidence (same -15 from HLOS after a normal AVB boot on SM8650 and SM4450, while the fuse is clean in bootloader fastboot — see sources at end).

---

## (b) The software fuse

- `qsee_is_sw_fuse_blown(qsee_sw_fuse_t fuse, bool *out, uint32_t out_sz)` and `qsee_blow_sw_fuse(fuse)` are QTEE QSEE syscalls (import stubs 0xa0 / 0x70 in the TA). They are TZ-internal "software fuses": per-boot volatile flags in TZ memory, **not** QFPROM eFuses, **not** a partition, **not** RPMB, **not** TZ persistent storage. No storage API is involved in either call.
- TA fuse ids actually used:
  - **1** — the milestone/boot gate: probed by `km_check_is_sw_fuse_blown` (0xfab8, w0=1), blown by `km_set_milestone` (0xbe3c, w0=1, cmd 0x204). (Leaked old headers call index 1 `QSEE_WINSECAPP_LOADED_FUSE`; the TA treats it as the milestone fuse.)
  - **23 (0x17)** — probed at 0xe0c0 / 0xe1e4 inside the attestation boot-state helper (leaked header: `QSEE_HLOS_TAMPER_NOTIFY_FUSE`); not the gate.
  - (XBL's `set_fuse(22)` is the SCM/TZ fuse plane, `TZ_HLOS_BL_MILESTONE_FUSE`, index 22 in the same enum family — a different mechanism called after the TA call; it is not what the TA checks.)
- **Can it be cleared from HLOS?** No. The TA has no un-blow syscall, no TA command clears it; only cmd 0x204 blows it, and qsee_blow_sw_fuse is the only mutator imported. The state resets only when TZ RAM resets (reboot / TZ restart). No TA command was sent to test 0x204 (it would be a no-op blow, but it is also the only way to confirm — not needed).
- **Proof it is per-boot volatile (not persistent):**
  1. Local: XBL's own `RWDeviceState` (`vb_dxe.efi!sub_156C`, lines 130–230) sends keymaster TA cmds **514 (0x202) / 515 (0x203)** with `{u32 cmd, u32 pa, u32 0x1000}` via `QseecomStartApp("keymaster")` + `QseecomSendCmd` on every boot, at the XBL stage, i.e. *before* ABL's milestone call. That path has to work on every boot, so the fuse must start clean after each reset.
  2. Public: XDA thread (OnePlus Pad Pro, SM8650) — SW fuse #1 blown by `km_set_milestone → qsee_blow_sw_fuse(1)` after AVB; 0x202/0x203 return -15 from HLOS; fuse clean again in bootloader fastboot after reboot.
  3. The SM7635 research notes describe `qsee_is_sw_fuse_blown` as a QTEE singleton (plane 0x16) probe op; no persistent backing store documented.
- After the current boot the fuse is blown; after a reboot into fastboot (milestone not sent) it is clean; a normal Android boot re-blows it (ABL `sub_1E6C` is unconditional for every non-fastboot path, including orange/yellow boot states).

---

## (c) Dispatch table survey

Table at file 0x34728, entries `{u32 cmd; u8; u8; u16; u64 handler}`. Command names recovered from the TA's own name-logging switch (`0xf3d4` + jump tables at 0x2be1c/0x2be64/0x2be84/0x2bec4/0x2bedc; strings at 0x2c843..).

| cmd | name | handler | gated 0xfab8 | storage reachable (ungated?) | notes |
|---|---|---|---|---|---|
| 0x200 | GET_VERSION | 0x5e4 | – | no | static 16-byte reply at rodata 0x293d0 = {4,0,4,0x211} (ta_major=4, ta_minor=0, hal_major=4, hal_minor=529). Not sent. |
| 0x201 | SET_ROT | 0xbb54 | **yes** | via helper only | after gate: flag 0x32184==1 → -1 (ROT_ALREADY_SET); stores ROT digest 0x20 B at 0x31a8d (via 0x15d38) + raw ROT ≤0x20 B at 0x31aad; sets 0x32184=1 |
| 0x202 | READ_KM_DEVICE_STATE | 0xb62c | **yes** | W_rd 0xf848 | after gate: [0x332a8]→flag 0x32208==0 → -0xe; req {cmd, u32 addr, u32 len}; len 0x200..0x1000; `km_register_shared_buffer(addr,0x1000)`; `qsee_stor_read_sectors`; `prepare_shared_buf_for_nosecure_read` |
| 0x203 | WRITE_KM_DEVICE_STATE | 0xb8c0 | **yes** | W_wr 0xf980 | mirror of 0x202 with `qsee_stor_write_sectors` |
| 0x204 | MILESTONE_CALL | 0xbe3c | – | no | **calls qsee_blow_sw_fuse(1) unconditionally** (only caller of 0x70); req len ≥4 ignored; 0 on success, -0xa on error |
| 0x205 | GET_AUTH_TOKEN_KEY | 0xbe90 | – | no | gatekeeper auth-token key; uses qsee_cfg_getpropval, encapsulate_inter_app_message, open_singleton; no stor |
| 0x207 | SET_VERSION | 0x6d0 | – | no | **ungated**, but only one-shot (flag 0x32108): copies 5 u32 from req (≥0x18 B) to globals 0x31a78,0x31a7c,0x31a80,0x31a84,0x31a88; logs "ta_major_version…" — no memory-safety effect, no bypass |
| 0x208 | SET_BOOT_STATE | 0xb2f0 | **yes** | W_rd/W_wr | after gate: [0x31a8c]!=0 → -1; copies boot state incl. 0x20-byte digest at 0x31ad4; sets 0x31a8c=1 |
| 0x20a | PROVISION_DEVICE_IDS | 0xd7b8 | – | F_11184 (+wr) | only touches 22KG ("GK") partition (see below) |
| 0x20b | DESTROY_DEVICE_IDS | 0xda84 | – | F_11184 | 22KG only |
| 0x20c | SET_PROVISIONING_SUCCESS | 0xda30 | – | F_11184 | 22KG only |
| 0x20d | KEYMASTER_SPU_INIT | 0x162f8 | – | no | shared-buffer only |
| 0x20e | GET_HMAC_SHARING_PARAMS | 0x1e76c | – | no | trampoline → HMAC sharing |
| 0x20f | COMPUTE_SHARING_HMAC | 0x1e92c | – | no | trampoline |
| 0x210 | GET_PRE_SHARED_SECRET | 0x1ec4c | – | F_11184 | 22KG only |
| 0x211 | KEYMASTER_SET_VBH | 0xbd44 | **yes** | via helper | after gate: len≥0x24; memcpy 0x20 B req+4 → 0x32185 |
| 0x212 | SET_ICE_KEY | 0xc154 | – | no | open_singleton only |
| 0x213 | CLEAR_ICE_KEY | 0xc3b8 | – | no | open_singleton only |
| 0x214 | KEYMASTER_PROVISION_ATTEST_KEY_NEW | 0xdb7c | – | F_11184 | 22KG only |
| 0x215 | KEYMASTER_GET_DATE_SUPPORT | 0xc4b0 | – | no | `mov w0,wzr; ret` |
| 0x1001 | GK_ENROLL | 0x9598 | – | F_11184 + F_102ec + 0x10950 | 22KG only |
| 0x1002 | GK_VERIFY | 0xa3d8 | – | same | 22KG only |
| 0x1003 | GK_DELETE_USER | 0xaa44 | – | F_11184 + 0x101d0/F_102ec | 22KG only |
| 0x1004 | GK_DELETE_ALL_USERS | 0xabc0 | – | no (reaches only qsee_malloc) | — |
| 0x1501 | GK_SB_ENROLL | 0xa260 | – | F_11184 + F_102ec | 22KG only |
| 0x1502 | GK_SB_VERIFY | 0xaa3c | – | no | stub `mov w0,#-0x2718; ret` |
| 0x1503 | GK_SB_DELETE_USER | 0xaabc | – | F_11184 + 0x101d0/F_102ec | 22KG only |
| 0x1504 | GK_SB_DELETE_ALL_USERS | 0xac18 | – | F_11184 | 22KG only |
| 0x508/0x509/0x50b–0x50e/0x50f/0x511/0x512/0x513/0x515/0x517 | SB_* (strongbox) | 0x162e8/0x162f0/0x16c4/0x1a8c/0x1e10/0x1f60/0xc4b8 | – | no | **all stubs** `mov w0,#-0x2718; ret` (-10008 = unsupported) |
| 0x702–0x705 | SB_PROVISION_* / SB_DESTROY_DEVICE_IDS / SB_SET_PROVISIONING_SUCCESS | 0xdb74/0xd7b0/0xda7c/0xda28 | – | no | stubs -0x2718 |
| 0x706/0x707 | SB_GET_HMAC_SHARING_PARAMS / SB_COMPUTE_SHARING_HMAC | 0x1e904/0x1ec24 | – | no | trampolines |

**Storage layout used by the TA** (init function 0x824, called from the TA entry at 0x277bc):
- `qsee_stor_device_init` (stub 0x30, only call site 0xb7c) then `open_add_km_partition` (0x10a30): `qsee_stor_open_partition(&dev=0x321f0, name="BTMK", &handle=0x321f8)`; if missing, `qsee_stor_add_partition(0x321f0, "BTMK", 0x28 sectors)`; then the same for `"22KG"` (0x474b3232, 0x18 sectors) with handle 0x32200.
- Storage-ready flag **0x32208**: set to 1 at 0xc10 after successful init, cleared to 0 at 0xbfc on failure, and checked by every stor wrapper and by 0x202/0x203.
- Wrappers `W_rd` 0xf848 / `W_wr` 0xf980 (handle 0x321f8 = BTMK, 3 sub-ranges from the table at 0x2cd74 = {8, 8, 24} sectors; sector = idx*8 + offset; bounds-checked; length multiple of 512; error strings "Invalid Partition", "Invalid buflen", "Invalid partition_offset", "partition_len", "buflen") — **only** called by handlers 0x202/0x203/0x208/0x201/0x211 (0xf848 callers: 0xb62c, 0x110e8; 0xf980 callers: 0xb8c0, 0xfc1c, 0xfd04, 0xfe1c — all reachable only from gated handlers).
- Gatekeeper helpers (F_11184 @ 0x11184 and 0x102ec etc.) call `qsee_stor_read_sectors`/`qsee_stor_write_sectors` **directly** with the fixed handle pointer 0x32200 (22KG, 24 sectors) and hard-coded sector 0 / count 0x18 (whole partition). Reachable from the ungated provisioning/GK commands listed above — but that is the **GK ("22KG") partition only**, not the KM ("BTMK") device-state partition, and with fixed offsets/counts — no attacker-controlled sector/offset, no arbitrary read/write primitive.

**Survey verdict (a/b/c of the task):**
- (a) No command reads/writes the device-state/BTMK partition without the sw-fuse check; 0x202/0x203/0x208/0x201/0x211 are all gated at 0xfab8.
- (b) No command changes the sw-fuse state except 0x204, which only blows fuse 1.
- (c) No usable write primitive found in any ungated path. The only ungated side effects are: 0x207 SET_VERSION (writes 5 attacker-chosen u32 to fixed globals, one-shot, only logged), and the 22KG-partition read/modify/write through the Gatekeeper commands (fixed partition, fixed offsets).
- The two "strongbox" handlers that look interesting in some listings (0x513@0x1f60, 0x515@0xc4b8) are **2-instruction stubs**; an earlier call-graph pass over-approximated them because the next function begins right after the `ret`.

---

## (d) Globals 0x332a8 and 0x32184

- **0x332a8** is a *pointer slot* in a relocated pointer table at 0x332a0: `0x332a0 → 0x321f0` (stor device), `0x332a8 → 0x32208` (byte flag), `0x332b0 → 0x31a7c`, `0x332b8 → 0x31a80`.
  The byte it points to (**0x32208**) is the "KM/GK storage initialized" flag written by the TA storage init (1 at 0xc10, 0 at 0xbfc).
  Readers: handler 0x202 at 0xb688 and 0x203 at 0xb918 (`ldrb w11,[x9]; cbz → -0xe "RPMB not provisioned or enabled"`), the stor wrappers 0xf868 / 0xf9a0, and the GK/provisioning stor helpers (0xfb68, 0xfc2c, 0xfd1c, 0xfe34, 0xffb0, 0x10100, 0x104ac, 0x10608, 0x111e8).
  In short: 0x332a8 = indirect pointer to the "storage ready" byte that the KM device-state handlers use to return -0xe.
- **0x32184** (0x32000+0x184) is the 1-byte **"ROT is set" flag**:
  - read by handler 0x201 (SET_ROT) at 0xbba0: if ==1 → log 0x2b44c `KM_ERROR_ROOT_OF_TRUST_ALREADY_SET`, return -1;
  - set to 1 at 0xbd38 by 0x201 after `deserializeSetRot` + hash helper 0x15d38 succeed;
  - read by the ROT getter 0xb1b0 at 0xb1c8 (flag 0 → -0x1e "Current ROT not set"); the getter then copies the 32-byte ROT digest from 0x31a8d.
  - Neighbours for context: 0x32185..0x321a4 = 32-byte VBH buffer written by handler 0x211 (0xbdd4 → 0x27ec0 memcpy dest; also 0xbe18 tail); 0x31a8c = "boot state set" flag for 0x208 (checked 0xb334, set 0xb574); 0x31a8d..0x31aac = 0x20-byte ROT digest; 0x31aad..0x31acc = raw ROT; 0x31ad0.. = boot-state struct (incl. 0x20-byte digest at 0x31ad4); 0x32108 = SET_VERSION-done flag; 0x31a78..0x31a88 = version fields.

---

## (e) Ranked options (access to device-state/RPMB or bypass of the gate)

1. **[Closed — do not spend time] atlas4381 PoC route (force ABL to "NO_AVB" so the milestone is skipped).** That PoC renames the `vbmeta` GPT partition so ABL's runtime `Is_VERIFIED_BOOT_2()` (GetPartitionIndex("vbmeta_a")) fails → AVB version 1 → LoadImageNoAuth → no milestone. Our VSM ABL has **no runtime VB check**: the "AVB version %d" log at 0x2090 prints a constant 2 (GetAVBVersion constant-folded to AVB_2), and there is no "vbmeta_a" string in the binary (ascii or UTF-16). The milestone call in `sub_1E6C` is unconditional on every non-fastboot path (success paths all reach 0x2cc8). Feasibility: none. Next step: none.
2. **[Worth checking, low–medium] Fastboot window (fuse is clean there).** In fastboot ABL skips `sub_1E6C` (`byte_5C1B8 & 1`) → no milestone → sw fuse 1 stays clean for the whole fastboot session. If any fastboot/OEM handler in ABL issues Qseecom commands to keymaster (0x202/0x203 or the VB RWDeviceState path), it would run ungated. Next step: survey ABL fastboot command handlers for QseecomSendCmd / VB API calls (own lane, not started here); note fastboot flashing unlock is VSM-auth gated.
3. **[Low] Pre-milestone code-execution window.** Any code that runs before ABL's `sub_1E6C` milestone call (XBL stage, ABL pre-AVB) sees a clean fuse. On a locked device the only HLOS-writable inputs there are what XBL reads before AVB — i.e. the `devinfo` partition handled by the XBL `RWDeviceState`/devinfo path (other agent's lane). Next step: coordinate with the devinfo/XBL agent on whether XBL RWDeviceState can be steered from devinfo.
4. **[Not available] Clear/unblow sw fuse 1 from Android.** No TA command, no imported syscall; requires TZ code execution or a boot without the milestone. Feasibility: none.
5. **[If the gate is ever passed] How to drive 0x202/0x203 from HLOS.** The request is `{u32 cmd; u32 shared_buf_ptr; u32 buf_size}` (≤0x1000). Use `QSEECOM_IOCTL_SEND_MODFD_CMD_REQ` (libQSEEComAPI / kernel qseecom "modfd" ioctl) with a dma-buf and `ifd_data[].cmd_buf_offset = 4`: the kernel then patches `shared_buf_ptr` (offset 4) with the dma-buf physical address, which the TA passes to `qsee_register_shared_buffer` — this is exactly how the atlas4381 PoC avoids needing /proc/pagemap. Hand this to the PA/KGSL agent.
6. **[No bypass found] Other TA commands.** Per the survey: all other storage users are limited to the separate 22KG gatekeeper partition with fixed offsets; nothing ungated touches the BTMK device-state partition or arbitrary RPMB sectors.

---

## Sources
- Local: `root/device/keymaster.bin`; `root/firmware/xbl_unpack/vb_dxe.efi` (sub_1A80 / 0x156C; sub_3978, sub_3A6C, sub_3A38); `root/firmware/abl_unpacked2/abl_pe.efi` (sub_1E6C @ 0x2cc8–0x2ce0); `root/xbl_dec/sub_00156C.c`, `sub_001D64.c`; `root/xbl_dec/agent_bootpath_findings.md`.
- Web (fetched earlier): raw.githubusercontent.com/coppfe/SM7635-Qualcomm-Research/main/SoC/Datasheets/Fuses/qfprom.md (software-fuse plane, `qsee_is_sw_fuse_blown` / `qsee_blow_sw_fuse`); xdaforums.com/t/bootloader-re-lock-after-unofficial-unlock.4806378 (OnePlus Pad Pro SM8650: fuse #1 blown by km_set_milestone; -15 from HLOS; clean in fastboot); atlas4381/qualcomm_avb_exploit_poc (vbmeta-rename + SEND_MODFD_CMD_REQ; mirror in gmh5225/awesome-game-security archive); leaked Qualcomm TZ headers (qsee_fuse.h / tz_sw_fuse.h) via gh code search.
