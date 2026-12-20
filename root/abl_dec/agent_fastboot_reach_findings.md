# ABL fastboot command surface — reachability to unlock/VB-write primitives (agent A)

Task: map every fastboot command handler in `abl_pe.efi` to the listed state-changing primitives (`sub_22A08`, `sub_17E98(1)` VB write, device-info setters, Reset_State, Qseecom) and decide whether any command sequence reaches them without VSM auth. Static only (IDA + `root/abl_dec/*.c`); no device interaction.

## 1. Dispatch and permission gate

- Single dispatch point: `sub_395D0(cmd, len)` (called from `sub_393D0` at 0x3953c and from the timer thunk `sub_3B054` at 0x3b08c). NUL-terminates `cmd` at `min(len,64)`, handles download/flash state, then runs the gate **before** walking the node list (head `qword_72460`, built only by `sub_39AC8` via `sub_3AA44(name, cb)` from the 25-entry table at 0x54088).
- Gate (`sub_3B0A0`, tables `off_5BE50`):
  - group 0 (0x5be50): `erase:`, `set_active`, `flashing get_unlock_ability` — always deny.
  - group 1 (0x5be60): `flash:` — deny iff `sub_228A8()==0` (i.e. locked: `byte_6A985==0`).
  - group 2 (0x5be70): `flashing unlock`, `flashing lock` — always deny (and not in the registered 25-entry list, so no handler anyway).
  - Deny reply: "permission denied, auth needed."
- Gate match = `sub_2A56C(cmd, gate_name, strlen(gate_name))`; list match (0x2A56C in the dispatch loop) uses the *same* function, the *same* strings (`0x51fd4/51fdb/51fe6/52002/52009/52019`) and the *same* lengths (`sub_3E694`→`sub_2A398`). Therefore there is no prefix/case/length/malformed-name way to reach a gated handler: a command string either matches a gate entry with identical semantics or is not the handler name. No gate entry is a prefix of another registered name other than `flash:`/`flashing ...`, and those gate names match identically.

## 2. Reachability matrix (25 registered commands)

| command | handler | dispatcher gate (locked) | primitives reachable | guards / notes |
|---|---|---|---|---|
| `flash:` | 0x3b120 (sub_3B120) | **denied** (group 1, `sub_228A8()==0`) | if reached: `sub_22990` (byte_6AA08 + `sub_17E98(1)`, line 269, only if `sub_3E97C()==0 && sub_228C8()==0 && qword_72478==0`); `sub_22D20` (trinket-<arg> strings + `sub_17E98(1)`, line 1334); `sub_23298` StoreUserKey + `sub_17E98(1)` (`avb_custom_key`, line 1591); block writes via `sub_38AB8`/`sub_384F4` | handler body also has its own lock check (lines 230-241): locked → "Flashing is not allowed in Lock State"; critical partitions additionally gated by `sub_38A50`+`sub_228B8()` |
| `erase:` | 0x38814 | **denied** (group 0) | if reached: `sub_233B8` EraseUserKey + `sub_17E98(1)` (`avb_custom_key`); `sub_38BFC(part)` → `sub_18730(0)` (Reset_State) on the `sub_29C44("u",name)` path | handler body lock check ("Erase is not allowed in Lock State"; critical-partition check) |
| `set_active` | 0x38fb8 | **denied** (group 0) | none of the listed primitives (slot metadata edit via `sub_1EA40`, `qword_72438`) | handler lock check `sub_12420()!=0 && sub_228A8()==0` → "Slot Change is not allowed in Lock State" |
| `flashing get_unlock_ability` | 0x3cb98 | **denied** (group 0) | read-only (prints `dword_72420`) | — |
| `vsm getinfo` | 0x3ed50 | open | read-only text build + `sub_3AD6C` send | — |
| `vsm get-session` | 0x3ef20 | open | sets `dword_73850=2` (state "session created", **not** verified), builds session id/hash/time payload, `sub_3AD6C` | `sub_3F468()` is false in state 2; does not grant the unlock path (protocol internals = agent B) |
| `vsm get-session-status` | 0x3f3e0 | open | read-only (`sub_403E0()` + `sub_3AD6C`) | — |
| `vsm unlock` | 0x3f520 | open at dispatcher, **VSM auth in handler** | `sub_3F5F0` (VsmVerifySession) → only if 0: `sub_40600(0,1)`/`sub_40600(1,1)` → `sub_3AAC4` → `sub_22A08` → `sub_17E98(1)` + Reset_State/wipe; `sub_40608` "force" flag | fails with "verify session failed" unless `sub_3F5F0` returns 0 |
| `vsm lock` | 0x3fd68 | open at dispatcher, **VSM auth in handler** | same: `sub_3F5F0` → only if 0: `sub_40600(0,0)`/`sub_40600(1,0)` → `sub_3AAC4` → `sub_22A08` | same guard |
| `vsm disable-verity` | 0x3f4f4 | open | none ("not support yet") | — |
| `vsm get-log` | 0x3f500 | open | none (sends `byte_72794` log buffer, then clears it) | — |
| `vsm erase` | 0x3fe38 | open at dispatcher, **VSM auth in handler** when locked | `sub_3F5F0` → only if 0: session-gated erase `loc_3AF00` (`sub_3F468` check → "Session is not verified!"; `sub_38BFC`) + wipe-data misc write + `sub_D990(1)`. The alternative branch `(sub_1E5C()!=3 && sub_12420()==0) || sub_228A8()!=0` is **false** when locked (`sub_1E5C()=2`, `sub_12420()=1`, `sub_228A8()=0`), so locked always goes through VsmVerifySession | name ≥0x24 rejected ("Invalid partition name") |
| `oem enable-charger-screen` | 0x3cc1c | **open** | `sub_228F8(1)` → `byte_6A987=1` + `sub_17E98(1)` | **unauthenticated **VB write** |
| `oem disable-charger-screen` | 0x3cc70 | **open** | `sub_228F8(0)` → `byte_6A987=0` + `sub_17E98(1)` | same |
| `oem off-mode-charge` | 0x3ccc4 | **open** | parses `0`/`1` → `sub_228F8(v)` → same VB write | "Invalid input entered" otherwise |
| `oem select-display-panel` | 0x3ce34 | **open** | UEFI variable `DisplayPanelOverride` (GetVariable/SetVariable via `sub_3E880`/`qword_56060`) | not one of the listed primitives |
| `oem device-info` | 0x3d1c0 | open | read-only (`sub_228C8/228A8/228B8/228D8`) | — |
| `oem get_bk_log` | 0x3d2a4 | open | reads MEMORY[0x62000000] (magic 1196182594), uploads `bl_log.bin`/`kern_log.bin` via transport vtable `off_6B370`; `sub_3AE64` is the transport ack helper, not a write | read-only |
| `continue` | 0x3d4a8 | open | `sub_1E6C` LoadImageAndAuth (AVB; `sub_B738`→`sub_B168`→`sub_23190` WriteRollbackIndex→`sub_17E98(1)` only if AVB calls it); QSEECom `sub_394C` KeyMasterStartApp via `sub_3B54`/`sub_3F8C`/`sub_413C`; then `sub_F7B8` boot | normal boot verification path, not an unlock path |
| `reboot` | 0x3d558 | open | `sub_D990` | — |
| `reboot-recovery` | 0x3d590 | open | `sub_1B090` (misc boot-command write) + `sub_D990` | not unlock |
| `reboot-fastboot` | 0x3d5e8 | open | `sub_1B090` + `sub_D990` | not unlock |
| `reboot-bootloader` | 0x3d640 | open | `sub_3E788` + `sub_D990` | not unlock |
| `getvar:` | 0x3d680 | open | read-only (`sub_18F10` battery check, `sub_1E188` has-slot, `sub_2A654`, `sub_228D8`, …) | no primitive calls in range |
| `download:` | 0x3d920 | open | parses size (`loc_2A924("DATA")`), stores `qword_72428/72430`, `byte_72414=1`, sends DATA via transport vtable | no storage writes |

Non-command strings: `ERROR: oem_repair_*` (0x4f26e/0x4f346/0x4f3aa) live in `sub_25A28`/`sub_25EA8`, which are factory-parameter helpers called from `sub_DB00` (serial-number getter, calls `sub_25EA8("sn",…)`) and internal helper `sub_25C10` only. There is no `oem_repair` entry in the 25-entry table; not reachable from the fastboot command surface.

## 3. Why the unlock setter is unreachable without VSM auth

`sub_22A08(field, value)` callers: `0x1d1d4` in `sub_1D130`, and `0x3abd4` in `sub_3AAC4`.

- **`sub_3AAC4` branch**: only caller is thunk `sub_40600`. `sub_40600` callers are only `0x3f584/0x3f594` (`vsm unlock`) and `0x3fdcc/0x3fddc` (`vsm lock`). Both handlers call `sub_3F5F0` (VsmVerifySession) first and return "verify session failed" unless it returns 0. `sub_3AAC4` additionally checks `sub_3F468()` (= `sub_403E0()==1`, i.e. `dword_73850==1`) and returns "Session not ready" (80) otherwise. `dword_73850=1` is written at exactly one site: `0x3fcb0` at the end of `sub_3F5F0`, after SecRSAVerifySig, "vbl" magic/len 68, session-id/hash/time match, `sub_8A24(2064)`, `sub_B738()`, `sub_6F00` AVB verify. `vsm get-session` only sets 2.
- **`sub_1D130` branch**: reachable only from the UI timer callback at `0x1ce18` (inside IDA's merged `sub_1CBC8`), via menu table `qword_4CD08`, and only for menu kinds passing `(1<<kind) & 0x3A0` = bits 5,7,8,9. Those menu entries are created only by `sub_1D230`, whose only caller is `sub_3AAC4` line 118 (after `sub_3F468()==1` and `dword_72420=1`). The fastboot menu built by `sub_1D5C8` (called from fastboot main `sub_37AAC` at 0x37de4) is kind 6 — bit 6 is not in `0x3A0`, so `sub_1D130` is not reachable from it.

So both paths to `sub_22A08` require `dword_73850==1`, which requires a fully verified VSM session. No ungated handler calls `sub_3AAC4`, `sub_1D130`, `sub_40600` or `sub_22A08`.

## 4. Verdict

- **No.** In fastboot with fuse clean / device locked (`byte_6A985==0`), no fastboot command sequence — including malformed, truncated, prefixed or re-dispatched names — reaches `sub_22A08` (unlock/critical-unlock setter) or an `RWDeviceState(op=1)` write to the unlock bytes. The dispatcher gate runs before list dispatch, uses the same string matcher and literals as handler lookup, and the only two callers of `sub_22A08` both sit behind `VsmVerifySession` success plus `dword_73850==1`.
- **Unauthenticated state-changing reachability that does exist on a locked device:**
  1. `oem enable-charger-screen` / `oem disable-charger-screen` / `oem off-mode-charge 0|1` → `sub_228F8` → `byte_6A987` write + `sub_17E98(1)` **VB device-info write** (byte offset 0x0F only). This is a real unauthenticated `op=1` VB write from fastboot; it does not touch `byte_6A985`/`byte_6A986` and has no unlock effect in ABL, but confirms the VB write path is reachable from an ungated command.
  2. `oem select-display-panel` → UEFI variable `DisplayPanelOverride`.
  3. `vsm get-session` → `dword_73850=2` (creates the session-request state; does not satisfy `sub_3F468`).
  4. `continue` → LoadImageAndAuth (AVB, possible rollback-index VB write via `sub_23190` if AVB triggers it) + QSEECom KeyMasterStartApp; normal verified-boot path, not an unlock bypass.
  5. `reboot-recovery` / `reboot-fastboot` → misc boot-command write (`sub_1B090`); `oem get_bk_log` / `getvar:` / `download:` are read-only or transport-only.

## 5. Evidence index (file offsets == RVAs, IDA base 0)

- Dispatcher/gate: `ln_sub_395D0.c`, `ln_3b0a0.c`, `ln_2a56c.c`; table 0x54088; gate tables `off_5BE50`.
- Unlock chain: `sub_03AAC4.c`, `sub_022A08.c`, `sub_03F5F0.c`, `sub_03F468.c`, `sub_03ED50.c`; disasm of 0x3f520/0x3fd68/0x3fe38/0x3f584/0x3f594/0x3fdcc.
- Setters: `sub_0228F8` (0x3cc48/0x3cc9c/0x3cdb0 callers), `sub_022990` (0x3b83c, 0x17d0), `sub_022D20` (0x3c284), `sub_023190` (0xb1f8), `sub_023298` (0x3b2e4), `sub_0233B8` (0x3895c), `sub_022F28` (init only).
- Menu chain: `ln_37aac.c` (`sub_1D5C8` at 0x37de4), `sub_031?`→ 0x1ce18 callback, table `qword_4CD08`, `sub_1D230` (caller only `sub_3AAC4` line 118), `sub_1D130`.
- Handlers: `sub_03B120.c` (flash), `ln_38814.c` (erase), `ln_38fb8.c` (set_active), `ln_3d920.c` (getvar/download), `sub_03CCC4.c` (oem), `sub_03ED50.c` (vsm getinfo), `sub_03F500.c`/`sub_03F4F4.c`.
- VB layer: `sub_017E98.c` (LocateProtocol `qword_55FC0`, vtable+8, op 0/1), `sub_017FA8.c`, callers list of `sub_17E98` (0x17e94, 0x1d158, 0x2292c, 0x229bc, 0x22aa4/22af8/22b64/22c54, 0x22e58, 0x22f4c/23070, 0x2324c, 0x23368, 0x233fc).
- Constants: `sub_1E5C()`=2, `sub_12420()`=1.
