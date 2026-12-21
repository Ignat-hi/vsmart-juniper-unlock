# R3-69 — B8 ABL vs A5 ABL: unlock/AVB/overflow paths (static, host-only)

Date: 2026-12-21. Agent R3-69. Host-only (no adb/phone, nothing flashed).
Status: IN PROGRESS — this file is appended incrementally.

## Questions
1. Is the fastboot RX overflow (CVE-2021-1931) fixed in B8 ABL?
2. Does B8 ABL still trust the AOSP testkey (vbmeta pk == testkey blob)?
3. What else changed in unlock-related code paths (ValidateVbmetaPublicKey sub_AEB4, unlock setter
   sub_22A08, VSM auth sub_3F468, reboot-recovery sub_1B090/0x3D590, misc BCB, rollback index RPMB)?
4. Verdict: B8 firmware dead end or unlock avenue?

## Evidence log (appended)

## Artifacts / method

- A5 ABL PE: `root/firmware/abl_unpacked2/abl_pe.efi` (IDA instance `1c50faa3857c`).
- B8 ABL: extracted `agents_out/_r3_69/b8_abl/abl.elf` (sha256 `f969a97c…bbc929e`), unpacked with
  `abl_unpack.py` → `agents_out/_r3_69/b8_abl/abl_unpacked2/003_pe32.bin` (sha256
  `0fbd07c79ca6932f6b99c8fac564a231ea23bab0bde620348d764ba0b72f3902`, 479232 B, ImageBase 0, file off == RVA).
  IDA instance `5ab9604b0da1`.
- B8 build string `JUNIPER_OPEN_1671`, `May 22 2021 10:59:57`; A5 `JUNIPER_OPEN`, `Dec  8 2020 18:33:06`.
- Byte diff .text 92.8% (326719 B) → heavily recompiled, addresses shifted; function order is largely
  parallel (map below).
- A5→B8 function map established by decompilation: `sub_37808→sub_306F4` (fastboot event pump),
  `sub_381F4→sub_310E0` (OUT length), `sub_37AAC→sub_3099C` (fastboot RX/TX alloc),
  `sub_AEB4→sub_E118` (ValidateVbmetaPublicKey), `sub_B738→sub_EB60` (AvbOps builder),
  `sub_1E6C→sub_4DC0` (boot flow main), `sub_4BF8→sub_7CF4` (avb_slot_verify wrapper),
  `sub_38BC→sub_69E8` (State: Unlocked helper), `sub_A6E8→sub_D964` (LoadImage),
  `sub_228A8→sub_261D8` (unlock byte reader), `sub_230C8→sub_26A20`, `sub_23190→sub_26AF0`
  (rollback index read/write), `sub_17E98→sub_1BBD8` (VB device-state store).

---

## Q1 — CVE-2021-1931 fastboot RX overflow in B8: **NOT FIXED**

B8 still arms the fastboot OUT endpoint with a 16 MiB length into a 1 MiB RX buffer, exactly like A5.

- B8 `sub_3099C` (fastboot init, analog of A5 `sub_37AAC`): allocates RX buffer via protocol
  `off_6B1A8[4]` with size **0x100000** → `qword_6B1B0`; TX 0x100000 → `qword_6B1B8`.
  (A5: qword_6B378, 0x100000.)
- B8 `sub_310E0` (analog of A5 `sub_381F4`): returns the OUT length. Default **0x1000000**; the only
  `movz … 0x1000000` in the function is at 0x31104. If the download flag is set and
  `(remaining >> 24) == 0`, it returns the smaller remaining count instead (same logic as A5).
- B8 `sub_306F4` (event pump, analog of A5 `sub_37808`), IN-complete path:
  - `v15 = sub_34854()` → byte_72244 (download flag)
  - `v16 = off_6B1A8[2]` (Send)
  - `v17 = sub_310E0()` → 0x1000000
  - `v18 = (v15 == 1) ? sub_34844() (qword_72290 download buf) : qword_6B1B0 (RX buf)`
  - `v16(1, v17, v18)` → arms OUT with 16 MiB into the 1 MiB RX buffer.
- Conclusion: same bug, same trigger. The upstream fix (commit 0727b7b0, `USB_BUFF_SIZE` →
  `USB_BUFFER_SIZE` 16 MiB) is **not present**: the buffer is still 0x100000 and the OUT length
  still 0x1000000.
- Related B8 strings: "detected buffer overflow in %a, line %d" (0x44b13) exists in the image but
  is a generic debug-assert string, not a clamp on the fastboot path.

## Q2 — AOSP testkey trust in B8: **STILL TRUSTED**

- Embedded AOSP testkey public-key blob (RSA-4096, 1032 B, sha256
  `7728e30f50bfa5cea165f473175a08803f6a8346642b5aa10913e9d9e6defef6`): A5 at 0x46d17
  (byte_46D17), **B8 at 0x4802e (word_4802E)** — identical bytes. B8 top-level vbmeta public key
  parses to the same sha256 (see Q3/vbmeta).
- B8 `sub_E118` (ValidateVbmetaPublicKey, 0xe118..0xe30c, AvbOps slot 5, analog of A5 sub_AEB4):
  1. GetUserKey (sub_26DE0); if length == user key len and memcmp(pk, userkey)==0 → trusted.
  2. **else if len == 1032 and memcmp(pk, word_4802E, 1032) == 0 → trusted.**
  3. else untrusted (opt_EC98 path).
  4. if trusted and len >= 0x801 → return 1 ("public key length too large"); else copy pk and return 0.
  No lock-state gate. Identical structure to A5.
- New in B8: `sub_E30C` (0xe30c..0xe52c) = `validate_public_key_for_partition` (AvbOps slot 11,
  libavb 1.2+ callback) — **same testkey acceptance logic** (len==1032 vs word_4802E) → the
  NO_VBMETA_PARTITION recovery path (below) also trusts the testkey.
- B8 AvbOps builder `sub_EB60` (96 B, 12 slots): [0]=a1, [3]=sub_D964 (LoadImage), [4]=loc_E110,
  [5]=sub_E118, [6]=sub_E52C (ReadRollbackIndex), [7]=sub_E5BC (WriteRollbackIndex),
  [8]=sub_E69C (read_is_device_unlocked → sub_261D8 → byte_6A7CD), [9]=sub_E6E4, [10]=loc_EA74,
  [11]=sub_E30C. (A5 `sub_B738` only has slots 0..10.)

---

## Q3 — Other unlock-path changes (in progress)

### Device-info / rollback index block (B8)

- B8 device-info block base **0x6A7C0** (A5 0x6A978), init flag byte_6B158 (A5 byte_6B310),
  unlock byte at base+0xD = **byte_6A7CD** (same layout: magic "ANDROID-BOOT!" at base).
- Rollback index array at `unk_6A7C0 + 275*8 = 0x6B058` (32 qwords). `sub_26A20` read (index<0x20),
  `sub_26AF0` write → `sub_1BBD8(1, &unk_6A7C0, 2456)` (B8 analog of A5 sub_17E98: VB device-state
  persist into RPMB via the vendor-specific protocol). `sub_C480` keeps the A5 gate
  "Not updating rollbackindex as current slot is unbootable".
- B8 `sub_E69C` (is_device_unlocked) → `sub_261D8` → byte_6A7CD.

### Boot flow (`sub_4DC0`, A5 `sub_1E6C`)

- B8 has a new string "Device is unlocked, Skipping boot verification" (0x45960) absent in A5.
- Boot state stored at payload+0x438 (index 270 dwords): init 3; v124 = unlocked(byte_6A7CD!=0) ? 1 :
  (2 if *(BYTE*)v164 else 0). Switch at 0x5cd4:
  - case 1 (unlocked): if FFBM cookie == 0 or sub_15508()!=0 → sub_21950(1) → log
    "Device is unlocked, Skipping boot verification", sleep 5 s (0x4C4B40 µs) → milestone;
    else "Device will boot into FFBM mode".
  - case 2 (yellow): "Your device has loaded a different operating system…", sleep 5 s.
  - case 3 (red): corrupt message, sleep 30 s, shutdown.
- Verdict path: if `sub_261D8`-style unlocked check != 0 and AvbSlotVerify result <= 5 → log via
  `sub_69E8` "State: Unlocked, AvbSlotVerify returned %a, continue boot" and continue; else only
  result==0 continues.
- B8 requested-partition list helper `sub_694C(list, idx)` uses table `off_45A28`:
  idx0="boot", idx1="dtbo", idx2="vbmeta", idx3="recovery", idx4="vendor_boot".
  B8 adds vendor_boot (idx4) when IsValidPartition ok ("Invalid vendor_boot partition. Skipping");
  recovery appends idx3 "recovery".
- Normal path: `sub_7CF4(AvbOps, list, ..., flags = unlocked?1:0, ...)`.
  Recovery path (non-A/B, *v178==0): flags = (unlocked?1:0) | 4 (NO_VBMETA_PARTITION) after
  appending "recovery"; `sub_7CF4(...)` then verifies recovery using its **embedded vbmeta footer**
  → goes through `validate_public_key_for_partition` (sub_E30C) → **testkey accepted**.
- `sub_14A30()=1`, `sub_14A38()=0` constant stubs (A5 analog sub_118F8).

### Top-level vbmeta descriptors (parsed from firmware)

- A5 vbmeta descriptors (2896 B): CHAIN recovery + CHAIN vbmeta_system + 6 PROP
  (vendor/boot os_version 11 / security_patch 2020-12-0) + HASH boot (0xc23000) + HASH dtbo
  (0x1ccd0) + HASHTREE vendor.
- B8 vbmeta descriptors (2248 B): **only CHAIN vbmeta_system** (ril 2; no CHAIN recovery) +
  8 PROP (vendor/boot/dtbo fingerprint `vsmart/juniper_open/juniper:11/RKQ1.201105.002/V441A_OPN_U_B8_210521:user/release-keys`,
  os_version 11, security_patch 2021-05-0x) + HASH boot (15,425,536 = 0xeb6000) + HASH dtbo
  (118,966 = 0x1d0b6) + HASHTREE vendor (image_size 587,300,864, tree_offset 0x23018000).
  Matches r3_39: recovery CHAIN was removed from B8 top vbmeta; top vbmeta pk is still the AOSP testkey.

### Unlock setter: A5 sub_22A08 ↔ B8 sub_26378 — **same code**

B8 `sub_26378(a1=0 unlock | 1 critical, a2=value)` is a straight recompile of A5 `sub_22A08`:
- unlock byte **byte_6A7CD** (A5 byte_6A985), critical **byte_6A7CE** (A5 byte_6A986).
- on change: `sub_1BBD8(1, &unk_6A7C0, 2456)` = "VBRwDevice" VB-protocol write (A5 `sub_17E98(1)`).
- gate `sub_1C488()` (A5 `sub_18730()`); when 0 → wipe BCB `"recovery\n--wipe_data\n--reason=MasterClearConfirm\n--locale=en_US\n"`
  written to misc via sub_1BCE8 / sub_1C1F8 (A5: sub_17FA8 / loc_184A0) — identical.
- same messages: "Unable set the unlock value: %r", "Unable set the unlock critical value: %r", "Unable to set the Value: %r".
- callers: `sub_345AC` (fastboot path) and `sub_208F0` (pending unlock-status apply; A5 `sub_1D130`).
- B8 adds a tail block that builds `"trinket-<serial>"` strings into device-info fields (unk_6A7D0 / unk_6A810)
  and persists ("Unable to Write Device Info: %r").

### Fastboot command table and unlock gating

- A5 table: 25 entries @0x54088 (`flash:` 0x3B120, `erase:` 0x384F4, `set_active` 0x38FB8, `flashing get_unlock_ability` 0x3CB98,
  `vsm getinfo|get-session|get-session-status` 0x3ED50, `vsm unlock` 0x3F520, `vsm lock` 0x3FD68, …, `oem get_bk_log`,
  `reboot-recovery` 0x3D590, `reboot-fastboot` 0x3D5E8, `getvar:`, `download:`).
- B8 table: **24 entries @0x53920**: `flash:` 0x34CF0, `erase:` 0x32188, `set_active` 0x32A4C,
  `flashing get_unlock_ability` 0x35FF0, `vsm getinfo` 0x38164, `vsm get-session` 0x38304,
  `vsm get-session-status` 0x38854, `vsm unlock` 0x38994, `vsm lock` 0x39428, `vsm disable-verity` 0x38968,
  `vsm get-log` 0x38974, `vsm erase` 0x394D8, `oem *` (charger-screen, off-mode-charge, select-display-panel,
  device-info), `continue` 0x366C8, `reboot` 0x36770, `reboot-recovery` 0x367AC, `reboot-fastboot` 0x36804,
  `reboot-bootloader` 0x3685C, `getvar:` 0x368A0, `download:` 0x36B30.
  **Removed vs A5**: `flashing unlock`, `flashing lock`, `oem get_bk_log` (strings + handlers gone).
- A5 dispatcher `sub_395D0` had a deny list (name arrays at 0x5BE50/0x5BE60/0x5BE70, checked by `sub_3B0A0`):
  {"erase:", "set_active", "flashing get_unlock_ability"} always, {"flash:"} when locked, and
  {"flashing unlock", "flashing lock"} → `"permission denied, auth needed."`. B8 has **no such deny list / string** —
  commands go straight to the handlers.
- B8 `vsm unlock` (sub_38994) → `sub_39C40` → **VsmVerifySession sub_38A44** → if 0:
  `sub_39DD8(0,1)` = `sub_345AC(0,1)` (unlock=1), then `sub_39DD8(1,1)` = `sub_345AC(1,1)` (critical=1),
  then sub_4DB0(0), sub_39E08(), sub_311EC(), sub_10FA0(2) (reboot). A5: `vsm unlock` sub_3F520 →
  sub_4062C→sub_3F5F0 (VsmVerifySession) → sub_40600(0,1)=sub_3AAC4(0,1) → sub_40600(1,1) → sub_D990(2).
- B8 `sub_345AC(a1=0/1, a2=value)` = A5 `sub_3AAC4`:
  - current == requested → `sub_377E8()` → `"Device already : %a%a"`.
  - else if `sub_388DC()` (= `sub_39A88()==1`, session state) == 0 → `"Session not ready\n"`, error 0x50
    (A5: `sub_3F468()` = `sub_403E0()==1`).
  - `dword_72250 = 1` (A5 `dword_72420 = 1`); log `"unlock bootloader, force to use vsm lock\n"`.
  - **B8-new check**: `if (value != 0 && dword_72250 == 0) → "Flashing Unlock is not allowed\n"`.
    **It is dead code**: the only store before the load is `dword_72250 = 1` made 8 instructions earlier
    (0x34668 STR W8=1 → 0x346ac LDR → 0x346b0 CBNZ). No other writer exists besides the FRP read in
    sub_335A0 (0x34414: FRP last byte & 1 = "IsAllowUnlock", printed by `flashing get_unlock_ability`
    "get_unlock_ability: %d" / "IsAllowUnlock is %d"). So the FRP allow-unlock gate is not enforced on
    the session-verified path.
  - if `sub_4DB0()==3` (display state) → direct `sub_26378`; else `sub_209F0` ("Creating unlock keys detect event",
    A5 `sub_1D230`) — the on-screen volume-key UI path; "Command not support: the display is not enabled".
- B8 `flashing get_unlock_ability` handler sub_35FF0 prints dword_72250.
- B8 `vsm erase`/erase-related helper sub_3493C: checks `sub_388DC()` before erasing, else
  `"Session is not verified!"` (A5 same string in sub_3AE64).

### VSM auth: A5 sub_3F468/sub_3F5F0 ↔ B8 sub_388DC/sub_38A44

- A5 `sub_3F468` = `sub_403E0()==1`. B8 `sub_388DC` = `sub_39A88()==1` (same session-state/expiry logic:
  state dword + start time + 3600000 ms; "Session expired…" strings identical).
- VsmVerifySession: A5 `sub_3F5F0`, B8 `sub_38A44` — same skeleton:
  state must be 1/2 ("VsmVerifySession wrong state %d"), session blob ≥ 0x101 bytes, `"vbl"` tag + 68 (0x44) length,
  two 32-byte hash fields, timestamp dword compare → "verify session failed, %d"; same protocol signature
  callback (sub_39D0C with &dword_569DC); same erase-frp / wipe-data tail ("Verify session failed",
  "Erase frp failed", "Cannot WipeData", "Cannot get Nand Misc partition", "Done!").
- **B8 additions in VsmVerifySession**:
  - ASN.1 X.509 OEM certificate verification ("ASN1X509VerifyOEMCertificate error") and
    SecRSATestApp (SecRSABigIntReadBin for modulus, SecRSAVerifySig, "SecRSAVerify Status=%d",
    "VerifyBinaryAVB ret = %d") — none of these strings exist in A5.
  - **VerifyBinaryAVB**: `avb_slot_verify` (sub_A0F0) called at 0x38dd4 with AvbOps from sub_EB60 and
    requested partition list at 0x5C048 = { 0x5263d **"session"**, NULL }, suffix "" (0x54566),
    X3 = session blob pointer (a2, X20), a6=1, a7=3, out at sp — same arg shape as A5 sub_6F00 call.
    Success → "VerifyBinaryAVB OK" → `dword_736D8 = 1` → "verify session ok". Because AvbOps here is
    sub_EB60, this AVB check uses the testkey-trusting `validate_public_key_for_partition` (sub_E30C) —
    i.e. B8 requires a "session" partition signed under the same trust anchor.
  - "vsm getinfo" handler sub_38164 builds the session challenge (BuildSessionId / BuildSessionHash,
    "build session ok size %d", "juniper_open" via sub_38154→sub_3A6A8, "vbl" 68-byte blob, timestamp
    dword_736D0/736D4=3600000, sets state dword_736D8=2). A5 sub_3ED50 equivalent lacks BuildSession*/
    juniper_open/SecRSA strings.

### reboot-recovery, misc/BCB, virtual A/B, FFBM

- A5: `reboot-recovery` handler sub_3D590 → sub_1B090("boot-recovery") writes BCB cmd into misc
  (read/write via sub_17FA8/loc_184A0); `reboot-fastboot` sub_3D5E8 → sub_1B090("boot-fastboot").
- B8: `reboot-recovery` handler sub_367AC → loc_1E958("boot-recovery") → same BCB write through
  sub_1EAF8 (B8 analog of sub_1B090; read via sub_1E718 "ReadFromPartitionOffset").
  Messages identical ("Error Reading from misc partition: %r", "Error in loading Data from misc partition").
- B8 misc helpers new vs A5: `sub_1E540` virtual-A/B message at misc offset 0x8000 (version==2, magic
  0x56740AB0, MergeStatus; "Error reading virtualab msg from misc partition"), `sub_1E358`
  WriteVirtualABMessage, `sub_1ED50` FFBM info from misc ("ffbm-02").
  A5 has FFBM strings but **no virtualab strings** → virtual A/B misc code is B8-new (generic Qcom 4.14.190 BSP).
- Wipe-data BCB write identical in B8 sub_26378 and sub_38A44 (same string; sub_1BCE8/sub_1C1F8).

### Rollback index / device info persistence (RPMB via VB protocol)

- A5: device-info block unk_6A978, 2456 B; unlock +0xD byte_6A985, critical +0xE byte_6A986; rollback array
  at +275 qwords = 0x6B210; `sub_230C8` read / `sub_23190` write; init flag byte_6B310; persist = sub_17E98
  ("VBRwDevice").
- B8: block unk_6A7C0, 2456 B; unlock +0xD byte_6A7CD, critical +0xE byte_6A7CE; rollback array at
  +275 qwords = 0x6B058; `sub_26A20` read / `sub_26AF0` write; init flag byte_6B158; persist =
  sub_1BBD8 (same "VBRwDevice": protocol `off_5C070[40]` locate VB protocol → R/W device state).
  `sub_C480` gate "Not updating rollbackindex as current slot is unbootable" same.
- Layout/code unchanged; only addresses shifted.

### Chain keys in top vbmeta (decoded raw descriptors)

- Chain descriptor wire layout observed: u32 rollback_index_location, u32 name_len, u32 pk_len, 64 zero bytes,
  name, u32 key_num_bits, public key blob (+pad).  (AVB chain descriptor fields; pk blob = vbmeta pk minus
  its 4-byte key_num_bits header.)
- **A5 CHAIN recovery key = the AOSP testkey blob** (1024 B key; equals a5_vbmeta_pk.bin minus the 4-byte
  header + 4 zero pad — verified byte-wise). CHAIN vbmeta_system key = vbmeta_system pk (Vsmart RSA-2048,
  equals a5_vbmeta_system_pk.bin minus header).
- **B8**: only CHAIN vbmeta_system (same Vsmart RSA-2048 key, same bytes); no recovery chain.
- So "CHAIN recovery removed" is NOT a trust change: recovery was testkey-verified in A5 via the chain, and in
  B8 it is testkey-verified via the `NO_VBMETA_PARTITION` footer path → sub_E30C (testkey trusted).

---

## Summary of B8 ABL deltas vs A5 ABL (unlock/AVB-relevant)

| item | A5 | B8 | effect |
|---|---|---|---|
| fastboot RX buf / OUT len | 0x100000 / 0x1000000 (sub_37AAC/sub_381F4) | 0x100000 / 0x1000000 (sub_3099C/sub_310E0) | CVE-2021-1931 **unfixed** |
| validate_vbmeta_public_key | sub_AEB4 (testkey) | sub_E118 (testkey) + slot 11 sub_E30C (testkey) | testkey **still trusted** |
| unlock setter | sub_22A08 | sub_26378 | identical |
| persist | sub_17E98 VBRwDevice | sub_1BBD8 VBRwDevice | identical |
| session gate | sub_3F468/sub_403E0 | sub_388DC/sub_39A88 | identical |
| VsmVerifySession | sub_3F5F0 | sub_38A44 + ASN1X509 + SecRSA + VerifyBinaryAVB("session") | **changed** (new AVB check) |
| vsm unlock flow | sub_3F520→sub_3AAC4 | sub_38994→sub_345AC | same |
| "Flashing Unlock is not allowed" | n/a | sub_345AC check dead (dword_72250 set 1 just before) | no new gate |
| fastboot cmds | flashing unlock/lock, oem get_bk_log + deny list | removed; only vsm unlock/lock and flashing get_unlock_ability | same effective |
| vbmeta recovery chain | CHAIN recovery (testkey pk) | removed → footer+sub_E30C (testkey) | same trust |
| misc | BCB write sub_1B090 | sub_1EAF8 + virtualab (sub_1E540) + FFBM sub_1ED50 | extra code |
| rollback index | 0x6B210, 32 qwords | 0x6B058, 32 qwords | same; vbmeta_system rollback bump (r3_39) |

## Q4 — Verdict

B8 ABL is **not a dead end**; it is a recompiled "Android 11" refresh of the same ABL with the same
security properties on the paths that matter:
1. CVE-2021-1931 fastboot RX overflow is present unchanged → an A5-based exploit transfers to B8.
2. AOSP testkey trust is intact in both `validate_vbmeta_public_key` (sub_E118) and the new
   `validate_public_key_for_partition` (sub_E30C) → testkey-signed vbmeta/boot/dtbo/vendor_boot/recovery
   still accepted (top vbmeta pk is the testkey; vbmeta_system chained under Vsmart key unchanged).
3. Unlock state / setter / persistence / VSM-session gate are the same code moved; the new
   "Flashing Unlock is not allowed" check is dead code, and the FRP "IsAllowUnlock" value is not enforced
   once the session state is 1.
Caveats for a B8-based plan: VsmVerifySession now also runs `avb_slot_verify` on a **"session"** partition
(via the same testkey-trusting AvbOps) and has new BuildSessionId/Hash + SecRSA/X.509 OEM-cert steps — the
VSM session-forgery analysis must be redone against sub_38A44 (the A5 flow sub_3F5F0 was simpler). Also
B8 raises the vbmeta_system rollback index and ships kernel 4.14.190 (outside ABL).

