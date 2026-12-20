# VSM unlock/lock authorization in ABL — findings (round 2, agent B)

Task: reverse the VSmart VSM unlock/lock auth protocol in ABL — how `fastboot oem vsm unlock` / `vsm lock` and `fastboot flashing unlock` are authorized, where every check lives, and whether authorization can be bypassed or forged (excluding command→primitive reachability and generic parser memory bugs).

Image analyzed: `root/firmware/abl_unpacked2/abl_pe.efi` (479,232 bytes, PE/ARM64 EDK2, QcomModulePkg `LinuxLoader` for SM6125 "trinket"; RVA == file offset, `.text` 0x1000–0x57000). Protocol GUIDs cross-checked against `root/firmware/xbl_unpack/vb_dxe.efi`. All work was static (no device commands issued).

---

## 0. Verdict

| Question | Answer |
|---|---|
| Can `fastboot flashing unlock` / `flashing lock` be authorized? | **No.** Both names are on an unconditional deny list in the fastboot dispatcher (`sub_3B0A0`, group 2) and there is no handler-table entry for either. Reply: `permission denied, auth needed.` |
| Can `oem vsm unlock` / `vsm lock` skip the token check? | **No path found.** The handlers always call `VsmVerifySession` (`0x3F5F0`); every writer of the unlock flags is gated on session state == 1. |
| Can the token be forged or replayed? | **Not with ABL-only data.** The token requires an RSA-2048 PKCS#1 v1.5 signature by the VinSmart OEM key over a digest that is recomputed per `get-session` from fresh device RNG bytes (32-byte random session hash + random/time challenge), bound to session id/hash/time, and additionally contains an AVB-verified vbmeta image whose public key must pass `ValidateVbmetaPublicKey`. A valid token needs the OEM private key (signing is done by VinSmart's server, which ABL never contacts). Old tokens fail because the digest/session hash/challenge change every `get-session`. |
| Does the `force` argument skip auth? | **No.** `force` is only parsed from the command string *after* `VsmVerifySession` succeeds (`StrStr(args,"force")`), and in `sub_3AAC4` it only chooses direct device-info write instead of the on-screen confirmation menu. The session check (`sub_3F468`) happens before the `force` branch. |
| Trust boundary | VinSmart's OEM signing service + secrecy of its RSA-2048 private key (certificate is hard-coded in ABL at `0x546E2`). Device-side replay window is limited to the 1-hour session timeout, tied to a device-random session hash. |

---

## 1. Fastboot dispatch and the deny list

- Dispatcher `sub_395D0(ctx, cmd_buf, len)`. Packets shorter than 0x40 bytes are skipped (fastboot handshake length filter).
- Deny-list helper `sub_3B0A0(cmd, idx)`:
  - group 0 (always denied): `erase:`, `set_active`, `flashing get_unlock_ability`.
  - group 1: `flash:` denied unless `sub_228A8() != 0` (i.e. device-info byte `0x6A985`, bootloader-unlocked flag).
  - group 2 (always denied, no state check): **`flashing unlock`**, **`flashing lock`** → reply string `permission denied, auth needed.` (`0x5281C`). This kills the stock fastboot `flashing unlock` flow regardless of `get_unlock_ability`.
- Allowed commands come from a 24-entry table at `0x54088` (pairs `{name_ptr, handler}`; populated by the registration loop at `0x3A7A4` reading `0x54078 + 0x10*i`). Handlers are invoked with `(cmd+len, qword_72448 = download buffer ptr, qword_72430 = download length)`.
- Relevant VSM entries:

| idx | name | handler |
|---|---|---|
| 4 | `vsm getinfo` | `0x3ED50` |
| 5 | `vsm get-session` | `0x3EF20` |
| 6 | `vsm get-session-status` | `0x3F3E0` |
| 7 | `vsm unlock` | `0x3F520` |
| 8 | `vsm lock` | `0x3FD68` |
| 9 | `vsm disable-verity` | `0x3F4F4` (stub → `not support yet`) |
| 10 | `vsm get-log` | `0x3F500` (sends log buffer `0x72794` and clears it) |
| 11 | `vsm erase` | `0x3FE38` |

There is **no** `flashing unlock`/`flashing lock` entry in the table.

---

## 2. VSM global state block and init

Base `0x73794`:

| addr | off | size | meaning |
|---|---|---|---|
| `0x73804` | +0x70 | 32 | session id — device-static copy of the 32-byte device id at `0x737A4` (filled by `sub_3EC08`) |
| `0x73825` | +0x91 | 32 | session hash — fresh random per `get-session`, then replaced by `SHA256(...)` |
| `0x73848` | +0xb4 | u32 | session time (ms from `sub_17DA8()`, set in `get-session`) |
| `0x7384C` | +0xb8 | u32 | timeout, `0x36EE80` (3,600,000 ms = 1 h) |
| `0x73850` | +0xbc | u32 | state: 0 = none/expired, 1 = verified, 2 = session in progress |
| `0x73854` | +0xc0 | 32 | digest to be signed by the VSM server (computed in `get-session`) |
| `0x73874` | +0xe0 | u8 | version = 2 (also `"version"` in `getinfo`) |
| `0x73875` | +0xe1 | char[256] | `serialno` string (hex of the 32-byte ID at `0x737A4`) |
| `0x738a7` | +0x113 | char[206] | product string (from `0x737C4`, built with `"%a %a"`, `"trinket"`, …) |
| `0x7396C` | | u32 | `challenge_code` = `rand32 + now` (updated by every `getinfo`) |
| `0x73970` | | u32 | `now` at last `getinfo` |
| `0x72794` | | 0x1000 | VSM log buffer (appended via `sub_295B4`, drained by `vsm get-log`) |
| `0x72420` | | u32 | flag set by `sub_3AAC4` once the set-lock path starts |

`sub_3EC08` (VSM init): zeroes fields, sets `byte_73874 = 2`, calls `sub_F390(&0x737A4, 32)` for the 32-byte device id, hex-encodes it into `0x73875`, calls `sub_3ED40(&0x737C4, 64)`, builds the product string, copies `0x737A4` → `0x73804`, sets state = 0.

Device-info block (separate, base `0x6A978`, 2456 bytes, magic `"ANDROID-BOOT!"`):
- offset 0x0D = `0x6A985` = unlock flag (reader `sub_228A8`, writer `sub_22A08`, init `sub_22F28`);
- offset 0x0E = `0x6A986` = critical-unlock flag (reader `sub_228B8`);
- offset 0x94 = `dword_6AA0C` (user-key length), offset 0x98 = `0x6AA10` (user key buffer, 2048 B) — consumed by `ValidateVbmetaPublicKey` (§3.4);
- persisted through `sub_17E98(op)` (`op=0` read at boot, `op=1` write; VB protocol RWDeviceState).

---

## 3. Command handlers

### 3.1 `vsm getinfo` — `0x3ED50`

1. `now = sub_17DA8()`; `sub_3EB0C(&local, 4)` gets 4 fresh random bytes; `dword_73970 = now`; `dword_7396C = rand32 + now`.
2. Builds a `key:value;` response via `snprintf` (`sub_41640`) and string helpers (`sub_40730`, `sub_40724`). Keys/fields seen: `version` (byte `0x73874` = 2), `serialno` (`0x73875`), `product` (`0x738a7`), `hw_revision`, `radio`, **`challenge_code` = `dword_7396C`**, `time` (= `dword_73970`), `mode` (`avb rsa`), `build_time` (`Dec  8 2020 18:33:06`).
3. Sends the response via `sub_3AD6C`.

Note: every `getinfo` regenerates `challenge_code` (rand32 + now). The value that ends up in the signed digest is the one present when `get-session` runs.

### 3.2 `vsm get-session` — `0x3EF20` (state → 2)

1. Sets `dword_73850 = 2`.
2. `sub_3EB0C(0x73825, 32)` — 32 fresh random bytes at session hash.
3. Session hash (hash protocol, GUID `0x55F50`; algorithm GUID `0x55F60`): `P[0]` GetHashInfo (size must be 32), `P[2]` HashInit, `P[3]` update with:
   - the 32 random bytes (`0x73825`),
   - `"%lu" now`,
   - `"%u" sub_309AC()`;
   `P[4]` final → copied to `0x73825`.
   So **session_hash = SHA256( rand32 || decimal(now) || decimal(sub_309AC()) )**.
4. `dword_73848 = now`; `dword_7384C = 0x36EE80`.
5. Builds the 68-byte body: `0x73804[32] || 0x73825[32] || time(u32 LE)` and the 75-byte response blob:
   `"vbl" || u32(0x44) || body(68)`.
6. Computes the 32-byte digest `0x73854` with the same hash protocol:
   - `strlen(0x73875)` bytes of the serialno string,
   - `strlen(0x738a7)` bytes of the product string,
   - `"%u" dword_7396C` (challenge_code),
   - `0x73825[32]` (session hash),
   - `0x10` bytes constant at `0x546D2` = `df7cde1c1bf9d9195bb7474cb9702ead`;
   `P[4]` final → copied to `0x73854`.
   So **digest = SHA256( serialno_str || product_str || decimal(challenge_code) || session_hash || const16 )**.
7. Sends the 75-byte blob (`sub_40978` / `sub_3AD6C`); log `BuildSessionId Status=%d`.

### 3.3 `vsm get-session-status` — `0x3F3E0`; expiry `sub_403E0`; `sub_3F468`

- `sub_403E0`: if `dword_73850 != 0` and `dword_73848 + dword_7384C < sub_17DA8()`, logs `Session expired. current %u time %u expire %u`, sets state = 0 and resets time/timeout.
- `sub_3F468()` returns `(dword_73850 == 1)`.
- `get-session-status` replies `Status: %d` after running `sub_403E0`.

### 3.4 `VsmVerifySession(ctx, token, len)` — `0x3F5F0` (the gate)

Called with the fastboot download buffer and its length (via trampoline `0x4062C`, which loads `x1=download_ptr, w2=download_len`).

1. `token == NULL || len < 0x101` → return **-2**.
2. `state = sub_403E0()` (expiry first). If `(state-1) >= 2` (i.e. state not 1 or 2) → log `VsmVerifySession wrong state %d`, return **-5**. (`get-session` puts state 2.)
3. **OEM cert**: copies the embedded 1014-byte DER cert `0x546E2` to stack; `LocateProtocol(GUID 0x55F70 = ASN1X509)` → `proto1`;
   - `proto1[0x30](proto1, cert, 1014, out)` — `ASN1X509VerifyOEMCertificate` (self-signature/format validation; error string `ASN1X509VerifyOEMCertificate error`);
   - `proto1[0x18](proto1, ...)`;
   - `proto1[0x10](proto1, ...)` — `ASN1X509GetKeymaterial` (error string `ASN1X509GetKeymaterial error %d`) → modulus/exponent buffers.
4. **RSA verify**: `LocateProtocol(GUID 0x55F80 = SecRSA)` → `proto2`;
   - `proto2[8]` ×2 (`SecRSABigIntReadBin`) loads modulus and exponent into 524-byte big-int buffers;
   - `proto2[0x10](proto2, out, 1, 0, 3, digest=0x73854, 0x20, sig=token+len-0x100, 0x100)` — RSA-2048 PKCS#1 v1.5 verification of the **last 256 bytes** of the token against digest `0x73854`, using the key extracted from the embedded VinSmart cert. Failure → log `SecRSAVerifySig: Failed %d!` → return **-3**.
5. **"vbl" binding** (token must begin with the 75-byte blob from `get-session`):
   - `memcmp(token, "vbl", 3) == 0` and `*(u32*)(token+3) == 0x44` else return **-2**;
   - `memcmp(token+0x07, 0x73804, 0x20) == 0` (session id);
   - `memcmp(token+0x27, 0x73825, 0x20) == 0` (session hash);
   - `*(u32*)(token+0x47) == dword_73848` (session time);
   any mismatch → return **-3**.
6. **AVB verification** (`sub_6F00`, AVB slot-verify port) with the token region `[0, len-256)` as the image:
   - `sub_228A8()` (current unlocked flag) is read only for the log message (`Device State %a` = `Unlocked`/`Locked`);
   - allocates a 2064-byte scratch + `sub_B738()` AvbOps;
   - `sub_6F00(ops, &off_5C128 {"session", NULL}, "" /*suffix@0x54AD8*/, token, len-256, 1, 3, &out)`;
   - inside `sub_6F00`: copies the last 64 bytes of the image (`image + size - 64`) and validates an **AVB footer** (`sub_C2C0`), reads `vbmeta_offset`/`vbmeta_size` from it, copies that vbmeta image out and runs `sub_9524` = `avb_vbmeta_image_verify`, then validates descriptors (`sub_C130`, helper `sub_8318`) using the AvbOps callbacks (rollback index read/write, unique GUID, size, `validate_vbmeta_public_key` — all six slots checked non-NULL at `sub_6F00` entry lines 200–235);
   - on failure logs `ERROR: Device State %a, AvbSlotVerify returned %a` and returns **-6** (handler log `verify session failed, %d`).
   - **AvbOps** (`sub_B738`, 88-byte table, slots 3..10): `0xA6E8` (read-from-partition, logs `Load Image %a total time: %lu ms`), `0xAEAC` (returns 2 = IO error), `0xAEB4` **ValidateVbmetaPublicKey**, `0xB0D8` ReadRollbackIndex, `0xB168` WriteRollbackIndex, `0xB248` `read_is_device_unlocked` → `sub_228A8()`, `0xB298` GetUniqueGuidForPartition, `0xB640` GetSizeOfPartition.
   - **ValidateVbmetaPublicKey (`0xAEB4`)**: calls `sub_23480` (GetUserKey) which returns the "user key" stored inside the device-info block (`len = dword_6AA0C`, `ptr = 0x6AA10`); compares the vbmeta image's public key (length + `memcmp` via `sub_42970`) against it; if pubkey length == 0x408 also compares against an embedded 0x408-byte constant at `0x46D17`. Only a match sets `out_is_trusted = 1`. Logs `ValidateVbmetaPublicKey PublicKeyLength %d, PublicKeyMetadataLength %d` and `ValidateVbmetaPublicKey OutIsTrusted %d, UserKey %d`.
7. Success: `dword_73850 = 1`, return 0.

Embedded OEM cert (`0x546E2`, 1014 B DER): self-signed **VinSmart CA**, RSA-2048, sha256WithRSAEncryption, serial `98:bb:6a:b7:82:1a:3d:aa`, subject/issuer `C=VN, ST=Ha Noi, L=Ha Noi, O=VinSmart, OU=VinSmart, CN=VinSmart, emailAddress=care@vinsmart.net.vn`, valid 2020-05-13 → 2030-05-11, SKI=AKI `1A:D2:FD:00:2E:16:84:C8:6D:12:A3:67:CB:32:E0:AC:3F:BA:B5:5C`, e=65537. (Extracted copy saved earlier to `%TEMP%/abl_oem_cert.der`.)

The same GUIDs exist in `vb_dxe.efi` (`0xE098` hash, `0xE028` alg, `0xE0B8` ASN1X509, `0xE0C8` SecRSA) — the actual ASN1X509/SecRSA/hash provider implementations used by LocateProtocol live outside ABL (XBL), so ABL trusts whatever the platform provides.

### 3.5 `vsm unlock` (`0x3F520`) and `vsm lock` (`0x3FD68`)

- Call `0x4062C` → `sub_3F5F0(ctx, download_ptr, download_len)`. If nonzero: log `verify session failed\n` + reply FAIL (`verify session failed`).
- `force = (sub_2A748(args, "force") != 0)` (`0x40608`, string `"force"` at `0x5434B`).
- **unlock**: `sub_40600(0, 1)` and `sub_40600(1, 1)` — i.e. `sub_3AAC4(0, 1, force)` then `sub_3AAC4(1, 1, force)`. On both 0: reply `\tDevice unlocked/critical_unlocked on AVB %d` (arg = `sub_1E5C()` which is the constant 2), `sub_D990(2)`.
- **lock**: `sub_3AAC4(0, 0, force)`, `sub_3AAC4(1, 0, force)`. On both 0: reply `\tDevice locked/critical_locked on AVB %d`, `sub_D990(2)`.
- `0x40600` is `mov w2, w20; b sub_3AAC4` — the `force` flag is `w20`.

### 3.6 `sub_3AAC4(target, value, force)` — `0x3AAC4` (decision point for the flag write)

1. `current = (target==1 ? sub_228B8() : sub_228A8())`. If `current == value` → return 0.
2. If `sub_3F468() == 0` (state != 1): log `Session not ready\n`, return **80**. ← **the authorization check for setting the flag**
3. `dword_72420 = 1`; log `unlock bootloader, force to use vsm lock\n`.
4. If `sub_1E5C() == 3` (never — constant 2) → direct write path.
5. Else LocateProtocol(GUID `{C0DD69AC-76BA-11E6-AB24-1FC7F5575F19}` at `0x54068`) → `iface`; query `iface[0x10](3, buf, &24)`. If the call returns `0x800000000000000E` (NOT_FOUND) → `v30 = 1`, else 0.
6. If `force || v30` → `sub_22A08(target, value)` (direct write).
   Else → `sub_1D230(target, value)` — shows the on-screen confirmation menu (menu types 5/7/8/9, table `qword_4CD08`, confirm action 2 at `0x1CF38` → `sub_1D130(t)` → `sub_22A08(qword_4CEC8[2t], qword_4CEC8[2t+1])`, then `sub_D990(1)`; mapping idx5=(0,1) unlock, idx7=(1,1) crit unlock, idx8=(0,0) lock, idx9=(1,0) crit lock).
- Only callers of `sub_3AAC4`: the trampoline `0x40600`, itself called only from the `vsm unlock` and `vsm lock` handlers.
- Only creator of menus 5/7/8/9 is `sub_1D230`, which is only called from `sub_3AAC4` after the state==1 check. So the boot-menu confirm path (which itself does not re-check `sub_3F468`) is unreachable without a verified session.
- `force` never skips step 2; it only picks direct write over the confirmation menu.

### 3.7 `sub_22A08(target, value)` — `0x22A08` (the only flag writer reachable at runtime)

- target 0 → writes `byte_6A985`; target 1 → writes `byte_6A986`; persists the whole device-info block via `sub_17E98(1)` (logs `Unable set the unlock value: %r` / `Unable set the unlock critical value: %r`).
- Calls `sub_18730` (Reset_State) and writes the BCB command `recovery\n--wipe_data\n--reason=MasterClearConfirm\n--locale=en_US\n` (data wipe on next boot).
- Other writer of `0x6A985/0x6A986`: `sub_22F28` (boot-time device-info init when the `"ANDROID-BOOT!"` magic is absent: zeroes block, writes magic, zeroes user key, sets unlocked state from `sub_18630()` and writes it back). No other writers.
- Callers of `sub_22A08`: `sub_3AAC4` (behind state==1) and the menu-confirm chain `sub_1D130` (reachable only via `sub_3AAC4`).

### 3.8 `vsm erase` — `0x3FE38`

- Argument is a partition name; length must be `< 0x24` (else `Invalid partition name`) and its last character must be `'f'` (else `Invalid erase command`).
- Direct erase condition: `(sub_1E5C()!=3 && (sub_1E5C()==3 || sub_12420()==0)) || sub_228A8()!=0`. With `sub_1E5C()` ≡ 2 and `sub_12420()` ≡ 1 this reduces to **`sub_228A8() != 0` (already unlocked)**: if unlocked, erase runs directly via `loc_38814`.
- Otherwise: requires `sub_3F5F0(...)` success (`Verify session failed` if not); then erases `"frp"` (`loc_3AF00`), writes the `--wipe_data` BCB and reboots to recovery (`sub_D990(1)`), replies `Done!`.

---

## 4. Token format (what `VsmVerifySession` expects)

`token_len >= 0x101`. Layout:

| offset | size | content |
|---|---|---|
| `0x00` | 3 | `"vbl"` |
| `0x03` | 4 | `u32 LE 0x44` (68) |
| `0x07` | 32 | session id (`0x73804`, device-static) |
| `0x27` | 32 | session hash (`0x73825`, fresh per `get-session`) |
| `0x47` | 4 | `u32 LE` session time (`dword_73848`) |
| `0x4B` | … | preceding part of the AVB "image" region (vbmeta image at footer-specified offset, filler) |
| `len-0x140` | 64 | AVB footer (last 64 bytes of region `[0, len-0x100)`) |
| `len-0x100` | 256 | RSA-2048 PKCS#1 v1.5 signature over digest `0x73854` |

- Region `[0, len-256)` is passed to the AVB verifier `sub_6F00` as the image; its trailing 64 bytes must be a valid AVB footer (`sub_C2C0`) pointing at a vbmeta image inside the region, which must pass `avb_vbmeta_image_verify` (`sub_9524`) and the AvbOps callbacks, including **ValidateVbmetaPublicKey** against the device-info "user key" (`0x6AA10`) or the embedded 0x408-byte key (`0x46D17`). No descriptor lookup for a real on-device partition named `session` is evident; requested-parts list is `{"session"}` with empty suffix.
- The signature covers only the 32-byte digest `0x73854` (structured as PKCS#1 v1.5 DigestInfo for SHA-256, hash selector arg 3), whose preimage is: serialno string, product string, decimal challenge_code, session hash, constant `df7cde1c1bf9d9195bb7474cb9702ead`.
- How the VSM server learns the digest is outside ABL: all inputs except the 16-byte constant are visible to the host from `vsm getinfo` (`serialno`, `product`, `challenge_code`) and the `vsm get-session` blob (session hash/session id/time); the host tool must send them to the server, which returns the signed token.

---

## 5. Check inventory (quick reference)

| Check | Location |
|---|---|
| `flashing unlock`/`lock` unconditional denial | `sub_3B0A0` group 2 (dispatcher `sub_395D0`) |
| `flash:` requires unlocked | `sub_3B0A0` group 1 → `sub_228A8` (byte `0x6A985`) |
| Session state must be 1 or 2 for verify | `0x3F5F0` start (`VsmVerifySession wrong state %d`) |
| Session expiry → state 0 | `sub_403E0` (`Session expired...`, timeout `0x36EE80` ms) |
| RSA-2048 verify vs embedded VinSmart cert | `0x3F5F0` (ASN1X509 `0x55F70` + SecRSA `0x55F80`; cert `0x546E2`) |
| `vbl` magic/len == 0x44 | `0x3F5F0` |
| session id / session hash / time equality | `0x3F5F0` (token+0x07/0x27/0x47 vs `0x73804`/`0x73825`/`0x73848`) |
| AVB vbmeta verify + trusted public key | `sub_6F00` (footer `sub_C2C0`, image verify `sub_9524`), `sub_B738` AvbOps, `0xAEB4` ValidateVbmetaPublicKey |
| State = 1 on success | `0x3F5F0` tail (`dword_73850 = 1`) |
| Unlock/lock requires state == 1 | `sub_3AAC4` (`sub_3F468()`, `Session not ready`) |
| `force` parse | `0x40608` → `StrStr(args, "force")`; consumed only after `VsmVerifySession` returns 0 |
| Flag write | `sub_22A08` (bytes `0x6A985`/`0x6A986`) + `sub_17E98(1)` persist + BCB wipe |
| `vsm erase` session requirement | `0x3FE38` (direct only if `sub_228A8()!=0`, else `sub_3F5F0`) |

---

## 6. Bypass / forgery analysis

1. **Dispatcher bypass** — `flashing unlock`/`lock` never reach a handler; the names are matched before the table lookup and denied unconditionally. There is no table entry for them. Only the VSM commands are routed.
2. **Logic bypass in the state machine** — state transitions: `0→2` only in `vsm get-session`; `2→1` only at the end of `VsmVerifySession` after signature + binding + AVB all succeed; any non-zero state → `0` on expiry. The only runtime writer of the unlock flags (`sub_22A08`) is called from `sub_3AAC4` only after `sub_3F468()==1`, and from `sub_1D130`, whose only trigger is the confirmation menu created by `sub_1D230` — itself only called from `sub_3AAC4` after the same check. No other call sites exist for `sub_3AAC4`, `sub_22A08`, `sub_1D130`, `sub_1D230` (confirmed by xref scans).
3. **`force`** — parsed at `0x40608` from the fastboot command arguments, passed as `w20` to `sub_3AAC4`; only affects the branch at `0x3AAC4` between `sub_22A08` (direct) and `sub_1D230` (UI menu). The session check (`sub_3F468`) precedes it.
4. **Replay** — token binding checks require `token[0x27..0x47] == 0x73825` (fresh 32 random bytes per `get-session`, overwritten by a SHA-256 that also includes the time string and `sub_309AC()`), `token[0x47..0x4B] == dword_73848` (session time), and the RSA signature is over digest `0x73854`, which includes the random session hash and `challenge_code` (`rand32+now` from `getinfo`). A token from an earlier session fails the RSA verify or the memcmp checks. The only reuse window: while state is still 1 and unexpired (< 1 h), an identical token can be resubmitted (e.g. unlock then lock); after expiry state→0 and a fresh `get-session` regenerates all random values.
5. **Forgery** — two independent signature layers must be satisfied: (a) RSA-2048 over the digest with the key certified by the hard-coded VinSmart CA cert (verified via XBL ASN1X509 + SecRSA), and (b) AVB vbmeta signature accepted by `ValidateVbmetaPublicKey` (device-provisioned user key from device-info or the embedded 0x408-byte key at `0x46D17`). Neither private key is in ABL. The only "trust" ABL places is in the platform XBL providers (hash/ASN1X509/SecRSA) and in the OEM server that signs digests.
6. **Other unlock-state paths** — `sub_22F28` (device-info factory init) resets device-info and writes the locked state; no path sets the unlock flag. `vsm erase` requires unlocked state or a verified session. Nothing else writes `0x6A985/0x6A986` (single writer `sub_22A08` plus init `sub_22F28`).

**Conclusion:** the authorization cannot be bypassed or forged by logic or data manipulation inside ABL. Production unlock requires a token end-to-end signed by the VinSmart OEM key for the current session (device RNG + time), delivered through `vsm get-session`/`download:`/`vsm unlock`. Any practical attack would have to be outside this auth path (e.g. another vulnerability that writes the device-info partition or calls `sub_22A08` directly through memory corruption — out of scope here).

---

## 7. Residual uncertainties (not needed for the verdict)

- `sub_309AC()` (number mixed into the session hash) was not decompiled in detail.
- The server-side signing service / host client protocol is not in ABL; the inference that the host computes the digest from `getinfo` + `get-session` output values is consistent with the field choices but was not observed on a live session.
- The ASN1X509/SecRSA/hash provider implementations located by GUID live in XBL (`xbl_inner.bin`), not ABL; their correct behavior is assumed (same GUIDs appear in `vb_dxe.efi`).
- Exact index naming of the first two AvbOps slots (3/4) is from log-string evidence only; slots 5–10 are unambiguous from their log strings.
