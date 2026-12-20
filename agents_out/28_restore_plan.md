# 28 — Restore plan / decision tree: vdrvroot · vhdmp · VHD provider (`ERROR_VIRTDISK_PROVIDER_NOT_FOUND`)

Date: 2026-12-20 04:05 local (host DESKTOP-3S2KROU, Windows 11 IoT Enterprise 25H2 build 26200.10075, booted 2026-12-20 02:28:59)
Status: **read-only research — no fix executed, no system state changed.** Every command below is for a later elevated session.
Author: agent 28.

---

## 0. TL;DR

1. **First and highest-value action: a clean reboot, with NO manual `sc start vhdmp` / `sc start FsDepends` / vdrvroot restart / vdrvroot IOCTL before inspection.** The failure state is in-memory, per-boot (slot state machine + two loaded images `FsDepends.sys` and `vhdmp.sys`), and the last boot started with `ROOT\VDRVROOT\0000` still disabled (Code 22 at 02:29), so the "vdrvroot enabled at boot, vhdmp started by PnP" path has **never been exercised yet**. Then run the first VHDX probe (`diskpart create vdisk`). Verify with the block in §4.
2. If the clean reboot does not produce the child: remove the stale `Services\vdrvroot\StartOverride\0 = 3` (back to the INF's Start=0 Boot) and reboot again.
3. Everything else (scan-devices, restart-device, add-driver, DISM/SFC, `EnableVhdopDriver`, devnode reinstall) is low expected value; §3 gives the exact commands, expected result, risk, reversibility and when to stop.
4. **Do not hand-create `Services\vhdmp\Enum`; do not `pnputil /delete-driver` (there is no `oemNN.inf` — `vhdmp.inf` is inbox); do not `wsl --set-version wsl1probe 2`; do not `sc start vhdmp` after the reboot.**
5. **Bypass already works**: WSL1 distro `wsl1probe` (registered 03:33, `wsl -l -v` → VERSION 1) needs no VHDX/vhdmp and the TWRP build is already running there (`E:\wsl\twrp_build.log`, started 03:45). Do **not** reboot while that build is running.
6. **Do not retry the WSL2 import in a loop** — it fails deterministically in ~1 s (`Wsl/Service/RegisterDistro/ERROR_VIRTDISK_PROVIDER_NOT_FOUND`), leaves no residue.

---

## 1. Verified state snapshot (04:04 local, 2026-12-20)

Evidence: `admin_enable_vdrv*.txt`, `admin_trigger_vdrv*.txt`, `admin_diag4.txt`, `admin_fsdeps.txt`, `admin_wpp.txt`, `vdrvroot_probe.txt`, `vdrvtrace.csv`, `vs_probe_load.txt`, `agents_out/03_pnp_forensics.md` (+ `.txt` raw), `agents_out/04_wsl_state.md`, `agents_out/08_wsl1.md`, `agents_out/09_vm_alternatives.md`, live reads 03:34–04:04.

### 1.1 Devices / PnP

| Item | State |
|---|---|
| `ROOT\VDRVROOT\0000` | Present, **OK / CM_PROB_NONE** (Problem 0), ConfigFlags=0, InstallState=0, LastArrival 02:41:16 (re-enable), stack `vdrvroot` + `PnpManager`, driver `vdrvroot.inf` 10.0.26100.1591 |
| `DEVPKEY_Device_Children` | empty; `pnputil /enum-devicetree ROOT\VDRVROOT\0000` → parent only |
| `MsVhdHba` child | **not present anywhere**: `Enum\ROOT\MSVHDHBA` absent, no `8e7bd593…` / `MsVhdHba` / `vhdmp` anywhere in `Enum` (searched recursively), no SCSIAdapter class key |
| `Services\vhdmp\Enum` | **absent** (was never created) |
| Fresh setupapi activity | none since 02:29:18 (only 02:29 TiWorker Code 22 entries — before the 02:37 re-enable) |
| Sibling buses re-enabled by the same debloat | COMPOSITEBUS, UMBUS, NDISVIRTUALBUS → all OK / CM_PROB_NONE (present, no problem) |

### 1.2 Services / loaded images

| Service | SCM | Registry | Notes |
|---|---|---|---|
| `vdrvroot` | Running, **STOPPABLE** | `Start`=0 (Boot), `StartOverride\0`=**3** → `sc qc` shows DEMAND_START; Group Boot Bus Extender, Tag 4, ErrorControl 3; ImagePath `System32\drivers\vdrvroot.sys` | override 0=3 also present for pciide/atapi/isapnp/3ware (looks like an OS-servicing pattern, not necessarily debloat) |
| `vhdmp` | Running, **NOT_STOPPABLE** (`sc stop` → 1052) | `Start`=3, Group SCSI miniport, Tag 0x22, ErrorControl 1, `BootFlags`=2, `ImagePath` `\SystemRoot\System32\drivers\vhdmp.sys`; `SharedState` subkey exists (access denied non-elevated); no `Enum` | started **manually** twice: `sc start vhdmp` at 00:23:39 and 02:37:37 (VHDMP-Operational CtLog pairs 215/223 at those exact times; nothing at boot) |
| `FsDepends` | **STOPPED**, exit 1077 | `Start`=3, Type=2, Group FSFilter Top, BootFlags=2, DependOnService fltmgr, Altitude 407000 | **image IS resident in the kernel module list** (`admin_fsdeps.txt` §loaded modules) yet has **no fltmc filter instance**; `fltmc load FsDepends` → 0x80070420; `sc start FsDepends` → 1056; `NtLoadDriver(FsDepends)` → **0xC000019D = STATUS_IMAGE_ALREADY_LOADED_AS_DLL**, win32 1056 (`vs_probe_load.txt`) |

`0xC000010E` (STATUS_IMAGE_ALREADY_LOADED) **and** `0xC000019D` (STATUS_IMAGE_ALREADY_LOADED_AS_DLL) both map to Win32 **1056 (0x420)** — verified with `certutil -error`.

### 1.3 Files / packages — the version question is settled: **they match**

| Item | Fact |
|---|---|
| `C:\Windows\INF\vhdmp.inf` | 3388 B, UTF-16, DriverVer `06/21/2006, 10.0.26100.10068`, SHA256 `945667B1D079CE1586327C2D2587B78C171236FF4DC79781B5059BBC0BDC22EA`, Authenticode Valid (Microsoft Windows) |
| DriverStore package | `vhdmp.inf_amd64_b8aaefd6be99c41d` only (old `fa1eced90c759b09` deleted 2026-11-20 16:47:08); its `vhdmp.inf` is byte-identical to the INF above; its `vhdmp.sys` is **hardlinked** (3 links) to `C:\Windows\System32\drivers\vhdmp.sys` and WinSxS `amd64_dual_vhdmp.inf_…_10.0.26100.10068_none_d71c597fa6ecb3de`, SHA256 `E5920533554CD5D631FBBB7CF88E1E0290387E8501759D0CF8A5D2D6781B7556` |
| Version | `FileVersionRaw` = 10.0.26100.10068 everywhere (the `FileVersion` *string* "…8875" is a stale resource — not a mismatch) |
| `oemNN.inf`? | **No** — `vhdmp.inf` is an **inbox** driver; `pnputil /enum-drivers` lists 192 third-party packages, none match; all `oem*.inf` searched, none mention vhdmp |
| DriverDatabase | no `vhdmp` key — also true for `pci.inf`, `vdrvroot.inf`, `uaspstor.inf`, `disk.inf`, `volume.inf` → normal for these inbox storage INFs, not a defect |
| `vdrvroot.sys` | 124,216 B, 10.0.26100.1591, valid MS signature; DriverStore `vdrvroot.inf_amd64_f1a4bd2901856b58` exists |
| `FsDepends.sys` | 126,312 B, valid MS signature |
| setupapi | Nov 20 16:46–16:47 restage vhdmp 9974→10068 succeeded (stage/publish/unstage/delete); no vhdmp install section after; no install attempt when vdrvroot was re-enabled |

**Conclusion for task item #6/#1: there is no version/Inf mismatch and no half-staged package to repair.** Reinstalling `vhdmp.inf` is at best a no-op.

### 1.4 IOCTL probes (all read-only, already done)

- `0x2D592C` to `\\.\GLOBAL\VDRVROOT` (32-byte input, version 1–3, devid 1–4, zero buffer, valid VIRTUAL_STORAGE_TYPE `{ec984aec-a0f9-47e9-901f-715a66345b34}`): **ok=0, err=1056 (0x420), 0 ms**, returned 0 — every variant (`admin_trigger_vdrv2.txt`, `vdrv_ioctl_test.txt`, `vdrvroot_probe.txt`, `admin_wpp.txt`).
- `0x2D9938` (notify) in=1 → ok; in=0 → 87; 8-byte buf → 122 — inconclusive (the handler only acts on slots in state 3; none is).
- `0x2D56CC` (sent by the admin script, 32 zero bytes): ok, 0 bytes returned, 14 ms — not handled by vdrvroot's EvtIoDeviceControl; ignore.

### 1.5 Timeline (key)

- **≤ 2026-10-30** — debloat disabled `ROOT\VDRVROOT\0000` (archived setupapi `setupapi.dev.20261030_063403.log` L4273/4290: `Code = 22`).
- 2026-11-20 16:46–16:47 — inbox driver servicing restages `vhdmp.inf` 9974→10068 (fine).
- 2026-12-19 21:07 — previous boot (vdrvroot still disabled).
- 2026-12-20 00:23 — features enabled; `sc start vhdmp` #1 (manual).
- 2026-12-20 **02:28:59** — current boot; at 02:29:11/18 TiWorker sees vdrvroot **Code 22** (still disabled at boot).
- 02:37–02:41 — `Enable-PnpDevice` for vdrvroot/CompositeBus/UMBus/NdisVirtualBus; `pnputil /scan-devices`; **`sc start vhdmp` #2 (manual)**; `pnputil /restart-device ROOT\VDRVROOT\0000` ×2 → "success", no child; diskpart probe fails.
- 03:07–03:12 — vdrvroot IOCTL triggers → 1056 / 0 ms; `0x2D56CC`; `fltmc`, etc.
- 03:33 — WSL1 `wsl1probe` imported OK (WSL2 import failed before and again at 03:40/03:45).
- 03:40 — `fltmc load FsDepends` 0x80070420; `sc start FsDepends` 1056; loaded-module list shows FsDepends resident.
- 03:45 — TWRP build started in WSL1 (`E:\wsl\twrp_build.log`), still running at 04:04.
- 03:48 — `NtLoadDriver(FsDepends)` → `0xC000019D` (win32 1056); `admin_load.ps1`, `vs_probe_load.py`.
- 04:04 — no pending-reboot flags (`CBS RebootPending=False`, `WU RebootRequired=False`); no logon autostart left (one-shot Startup vbs deleted); no scheduled task touches vhdmp/diskpart.

---

## 2. Mechanism (from the vdrvroot.sys RE + the new 0xC000019D evidence)

**State machine in `vdrvroot.sys` (all in `.data`, per boot, global):** two 0x70-byte slot structs at `0x5440` / `0x54b0`; `+0x48` = state (0 empty, 1/2 in-progress, 3 registered, 4 unregistered), `+0x50` = KEVENT, `+0x68` = slot index (1/2, set in EvtDriverDeviceAdd, which also `KeInitializeEvent`s both events).

**`0x2D592C` handler (0x9249):** if `state <= 1` → call `sub_9960`; if status < 0 → return it; then require `state == 3`, else `STATUS_NOT_SUPPORTED (0xC00000BB)`. Success path forwards via a WDF call.

**`sub_9960` (0x9960, re-read 04:06):**
- `state == 0` → `ZwLoadDriver("\Registry\Machine\System\CurrentControlSet\Services\FsDepends")`; success **or 0xC000010E** tolerated; any other negative status → returned as-is (0x9b18).
- then two WDF calls (second with a `{8, slotIndex}` struct, slot index from `[slot+0x68]`); if the second returns < 0 → **return that status, state stays 0**; else `state = 1`.
- `state == 1` → release lock → `KeWaitForSingleObject(slot+0x50, 45 s)` → on timeout `state = 2`.
- `state >= 2` → **return 0 (success) without loading/waiting**.
- Registration callback (0x82e0: owner + 0x38-byte block) moves state `1|2 → 3` and sets the event; unregister (0x8460) → 4.
- `EnableVhdopDriver` (REG_DWORD at `Services\vdrvroot`, read once in DriverEntry) only gates the multi-slot mode: if flag && `input[0] > 1` then slot = `*(DWORD*)(input+0x20)` (0/1) and `*(input+0x20) > 2` → INVALID_PARAMETER. It changes nothing for single-slot requests (the prior trigger sent `version=1` and devid at +4, so it never tested v2 anyway).

**What the evidence now says about the 1056:**
- `FsDepends.sys` **is loaded in the kernel** but SCM reports STOPPED/1077 and FltMgr has no instance → it was loaded out-of-band (by `ZwLoadDriver` from `sub_9960`, or earlier) and never became an SCM service.
- `NtLoadDriver(FsDepends)` now returns **0xC000019D (STATUS_IMAGE_ALREADY_LOADED_AS_DLL)** = Win32 1056 (measured `vs_probe_load.txt`). `sub_9960` tolerates only 0xC000010E, so this status is returned straight back → `DeviceIoControl` = 1056 in 0 ms, slot state stays 0/1, never 3.
- The first VHD-related call of this boot must therefore have loaded FsDepends (ZwLoadDriver returned 0) and then failed at the second WDF call (it returned a negative status, leaving `state = 0`), after which every later call hits 0xC000019D. That second WDF call is the step that would create the child/start vhdmp — and it was invoked while **vhdmp was already loaded out-of-band via `sc start vhdmp`** (CtLog events 02:37:37.697). STATUS_IMAGE_ALREADY_LOADED from that step is the coherent explanation (not proven beyond the RE + probe pairing).
- Either way: the state is **per-boot, in-memory, and self-sustaining** — the only way out is a reboot that unloads both images (vhdmp is NOT_STOPPABLE; FsDepends has no unload path via SCM).
- A healthy sequence should be: vdrvroot FDO starts at boot → first `create vdisk` → `sub_9960` → ZwLoadDriver(FsDepends) OK → PDO `MsVhdHba` created → PnP starts `vhdmp` as its function driver → vhdmp registers → state 3 → event set → IOCTL completes.

**So yes — a clean reboot is very plausible to fix this**: (a) device is enabled now (ConfigFlags=0) — it was disabled at the last boot; (b) reboot clears the resident FsDepends image and the half-done slot state; (c) if vhdmp is not pre-loaded by hand, the PnP path can run without an "already loaded" collision. Unproven, but the best single shot.

---

## 3. Decision tree (ordered by expected value ÷ risk)

> Every command is **elevated** (PowerShell 7 or Windows PowerShell as admin). Time-box each; keep outputs in `vsmart\` as evidence. Before any registry write: `reg export` the key. Create a System Restore point once (§3.0).

### Step 0 — pre-flight (2 min, read-only except the exports)

```powershell
$d = 'C:\Users\Ignat\Downloads\Experiment\vsmart\backup\pre_restore'
New-Item -ItemType Directory -Force $d | Out-Null
reg export "HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot" "$d\vdrvroot.reg" /y
reg export "HKLM\SYSTEM\CurrentControlSet\Services\vhdmp"    "$d\vhdmp.reg" /y
reg export "HKLM\SYSTEM\CurrentControlSet\Enum\ROOT\VDRVROOT" "$d\Enum_ROOT_VDRVROOT.reg" /y
reg export "HKLM\SYSTEM\CurrentControlSet\Control\Class\{4d36e97d-e325-11ce-bfc1-08002be10318}\0048" "$d\Class_System_0048.reg" /y
reg export "HKLM\SYSTEM\CurrentControlSet\Services\FsDepends" "$d\FsDepends.reg" /y
# the non-elevated reads that previously returned ACCESS DENIED:
reg query "HKLM\SYSTEM\CurrentControlSet\Services\vhdmp\SharedState" /s
reg query "HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot\StartOverride" /s
# summary of device + service state to keep as "before" evidence:
Get-PnpDevice -InstanceId 'ROOT\VDRVROOT\0000' | Format-List Status,Problem,Class
sc.exe query vhdmp ; sc.exe query FsDepends ; sc.exe query vdrvroot
```
Also: check the WSL1 TWRP build finished (or save its state) before rebooting — **a reboot kills the running WSL1 build** (`E:\wsl\twrp_build.log`, status file `E:\wsl\twrp_build_status.txt`).

Optionally create a restore point: `Checkpoint-Computer -Description "pre-vhd-restore"` (if System Protection is on; harmless if it refuses).
`SharedState` is informational only — record its contents, **do not edit or delete it** (unknown layout).

---

### Step 1 — **clean reboot**, no manual service starts (top candidate)  ★★★☆☆ expected value, low risk

**Do this only after the TWRP build is done or is not worth saving.** Nothing else pending: no pending-reboot flags, no logon autostart touches vhdmp.

1. Verify the device is enabled and problem-free (it is, 04:04): `Get-PnpDevice -InstanceId 'ROOT\VDRVROOT\0000'` → Status OK, Problem 0.
2. Reboot:
   ```powershell
   shutdown /r /t 10 /c "clean-boot test: vdrvroot enabled, do NOT sc start vhdmp"
   ```
3. **After logon — before ANY manual action** (no `sc start vhdmp`, no `sc start FsDepends`, no `pnputil` restart, no vdrvroot IOCTL): run the read-only check block of §4.1 and record whether `MsVhdHba` / `Services\vhdmp\Enum` already exist (at boot vhdmp may not be started yet — that is fine; PnP starts it when the child is created).
4. Run the first probe: the diskpart block of §4.2 (this is the call that exercises `sub_9960` for the first time in this boot; **do not** pre-start vhdmp).
5. Re-run §4.1, then try the WSL2 import (§4.3) or just the diskpart probe.

- **Expected if it works:** `MsVhdHba` PDO appears (under `ROOT\VDRVROOT\0000` / class SCSIAdapter, friendly "VHD Loopback Controller" or similar), `HKLM\SYSTEM\CurrentControlSet\Services\vhdmp\Enum` appears with an instance, VHDMP-Operational gets a new CtLog pair at the probe time (not at boot), `diskpart create vdisk` succeeds, `wsl --import … --version 2` succeeds.
- **Risk:** Low (reboot). Loses the running WSL1 TWRP build only.
- **Reversibility:** reboot is its own inverse. No state change is persisted except what the OS records.
- **Stop condition:** child + diskpart OK → done. Optional cleanup afterwards: apply Step 2's StartOverride deletion (without another forced reboot; it will apply next boot). If the child is still absent after a clean boot and the first probe still fails → go to Step 2.
- If after this success you ever see vhdmp loaded WITHOUT a child again: never `sc start vhdmp` manually — it is the likely poison.

---

### Step 2 — clear the stale `StartOverride` (restore Boot start) + reboot  ★★☆☆☆ expected, low risk

`Services\vdrvroot` base `Start` = 0 (Boot, from the INF: StartType=0); `StartOverride\0` = 3 forces DEMAND_START. Probably an OS-servicing leftover (same value exists on pciide/atapi/isapnp/3ware), possibly debloat. Removing it lets the driver load at boot via SCM as designed.

```powershell
# export already done in Step 0
reg delete "HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot\StartOverride" /v 0 /f
reg query "HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot" /v Start     # must still be 0x0
shutdown /r /t 10 /c "vdrvroot StartOverride cleared - clean-boot test"
```
After logon: §4.1 checks → §4.2 diskpart probe → §4.1 again.
- **Expected if it works:** vdrvroot loads at boot (Boot Bus Extender, tag 4) and the child/enumeration path succeeds.
- **Risk:** Low–Medium. If the override was there for a reason (some OS update pattern), booting with Start=0 is still what the inbox INF declares; the driver is a boot-group bus driver. Worst case is unchanged boot behavior.
- **Reversibility:** `reg add "HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot\StartOverride" /v 0 /t REG_DWORD /d 3 /f` (or `reg import` the export from Step 0), reboot.
- **Stop condition:** works → done; otherwise Step 3.

---

### Step 3 — in-session re-enumeration / restarts (low value, zero risk; already partly tried)

Only meaningful right after a boot or after a Step 2 attempt; **cannot** clear the FsDepends-loaded state (no unload path), so do not expect success in a long-lived session.

```powershell
pnputil /scan-devices
pnputil /restart-device "ROOT\VDRVROOT\0000"
pnputil /disable-device  "ROOT\VDRVROOT\0000"
pnputil /enable-device   "ROOT\VDRVROOT\0000"
Update-HostStorageCache
```
then §4.1 → §4.2 → §4.1.
- **Expected:** no change. Prior evidence: `restart-device` ×2 → "Device restarted successfully", no child, IOCTL still 1056; `disable/enable` never tried but the slot state + loaded images survive it.
- **Risk:** Low. After `disable-device` make sure the device is enabled again (`Get-PnpDevice -InstanceId 'ROOT\VDRVROOT\0000'`).
- **Reversibility:** `/enable-device`; last resort `pnputil /restart-device`.
- **Stop condition:** works → done; otherwise Step 4.

---

### Step 4 — (re)install the inbox driver packages: expected **no-op**, zero risk

```powershell
pnputil /add-driver "C:\Windows\INF\vhdmp.inf"   /install
pnputil /add-driver "C:\Windows\INF\vdrvroot.inf" /install
pnputil /enum-drivers | Select-String -Pattern 'vhdmp|vdrvroot'   # expect: no match (inbox packages are not listed)
```
- **Fact check before running:** `C:\Windows\INF\vhdmp.inf`, the DriverStore copy (`vhdmp.inf_amd64_b8aaefd6be99c41d`) and `System32\drivers\vhdmp.sys` are the same 10.0.26100.10068 package, hashes identical; no `oemNN.inf` exists for it. So **`pnputil /delete-driver <oemNN.inf> /uninstall /force` does not apply** — there is nothing to delete; do not force-delete inbox drivers by other means.
- **Expected:** "already present"/no matching device → no change.
- **Risk:** negligible. **Reversibility:** n/a.
- **Stop condition:** if pnputil reports a real error (not "already exists"), capture it and move on; otherwise Step 5.

---

### Step 5 — component-store / system-file repair (low probability, low risk, 5–20 min)

```powershell
DISM /Online /Cleanup-Image /RestoreHealth
sfc /scannow
```
- **Expected:** no corruption found (file hashes already match the WinSxS/DriverStore copies). Low chance of fixing anything; include `CBS.log` findings in evidence.
- **Risk:** Low (repairs system files from Windows Update / store); run after a restore point.
- **Reversibility:** n/a (repair only).
- **Stop condition:** works → done; else Step 6.

---

### Step 6 — registry experiment: `EnableVhdopDriver` (diagnostic, very low expected value; reversible)

RE: the value is `REG_DWORD` (Type 4, DataLength 4, non-zero) at `HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot`, read **once in DriverEntry** → so it needs a reboot (or vdrvroot reload) to take effect. It only enables the **multi-slot** path in `0x2D592C`: with `input[0] > 1`, slot index = `*(DWORD*)(input+0x20)` (0 or 1); `> 2` → `STATUS_INVALID_PARAMETER`. With the flag off, or `input[0] <= 1`, behavior is unchanged → it cannot fix the single-slot failure by itself.

```powershell
reg add "HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot" /v EnableVhdopDriver /t REG_DWORD /d 1 /f
shutdown /r /t 10 /c "EnableVhdopDriver=1 test"
# after logon and §4.1: send a v2 32-byte input: DWORD version=2 at 0, devid at 4,
# 16-byte VIRTUAL_STORAGE_TYPE {ec984aec-a0f9-47e9-901f-715a66345b34} at 8, DWORD 0 at 0x18,
# DWORD slot(0 or 1) at 0x20, DWORD 0 at 0x24   (see vdrvroot_trigger.py; it sent version=1 before)
```
- **Expected if it works:** slot 0 and slot 1 behave the same as slot 0 — low chance.
- **Risk:** Low. **Reversibility:** `reg delete "HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot" /v EnableVhdopDriver /f` + reboot.
- **Do NOT** hand-create `Services\vhdmp\Enum` (PnP owns it; a fake key does nothing), do not change vhdmp's `Start`/`Group`/`BootFlags` (INF-declared), do not touch `SharedState`.

---

### Step 7 — devnode/driver reinstall of `ROOT\VDRVROOT\0000` (medium risk; last resort)

Only after Steps 1–6 failed. There is no "oem" package for vdrvroot either (inbox; class System, driver key `{4d36e97d…}\0048`).

- **Low-risk variant (try first):** Device Manager → Microsoft Virtual Drive Enumerator → Update driver → Browse → `C:\Windows\INF` (vdrvroot.inf) → reinstall. Equivalent CLI: `pnputil /add-driver "C:\Windows\INF\vdrvroot.inf" /install` (likely no-op because already installed).
- **Medium-risk variant:** remove the devnode and re-enumerate:
  ```powershell
  pnputil /remove-device "ROOT\VDRVROOT\0000"
  pnputil /scan-devices
  Get-PnpDevice | Where-Object InstanceId -match 'VDRVROOT'
  ```
  If it does not come back: restore the Step-0 exports (`reg import "$d\Enum_ROOT_VDRVROOT.reg"`) and reboot, or Device Manager → Action → Add legacy hardware → Have Disk → `vdrvroot.inf`. Root-enumerated `ROOT\*` devnodes are usually re-created on rescan, but that is not guaranteed — hence the exports and the restore path.
- **Expected:** likely no change (the devnode is healthy; the failure is in the in-memory slot state / loaded images).
- **Risk:** Medium (if the devnode does not re-appear, VHD stays broken — same as now). **Reversibility:** registry export restore + reboot, or Add legacy hardware.

---

### Step 8 — bypasses (work now, no system changes)

| Option | Status |
|---|---|
| **WSL1 `wsl1probe`** | **Working, already in use.** `wsl -l -v` → `wsl1probe  Running  1`; `wsl --import wsl1probe E:\wsl\wsl1probe <rootfs> --version 1` OK in 53 s; gcc 11.4 + apt OK; kernel 4.4.0-26100-Microsoft. TWRP build running in it since 03:45 (`E:\wsl\twrp_build.log`; workdir `/root/twrp` wslfs). Needs **no VHDX/vhdmp**. Limitations: no loop devices, `/mnt/e` not exec/case-sensitive. See `agents_out/08_wsl1.md`. |
| WSL2 options | NOT bypasses: `--import … --version 2`, `--import --vhd`, `--import-in-place`, `--set-version <distro> 2`, `--mount --vhd` all go through virtdisk/vhdmp → same `ERROR_VIRTDISK_PROVIDER_NOT_FOUND`. **Never** `wsl --set-version wsl1probe 2` while wsl1probe is the only working build env. |
| VMware Workstation 17.5.0 | Installed (`C:\Program Files (x86)\VMware\VMware Workstation`), `vmrun` responds; existing Linux VM `home-assistant`; but the active Windows hypervisor blocks native VT-x and `HypervisorPlatform` is Disabled → enabling needs admin + reboot. Not launch-tested. See `agents_out/09_vm_alternatives.md`. |
| VirtualBox 7.2.22 | Broken (VBoxSDS times out 1053; mixed 7.0.20/7.2.22 binaries on disk) → needs reinstall. Not usable now. |
| Hyper-V / QEMU / Docker | Hyper-V role not enabled; QEMU not installed (see `agents_out/07_qemu_plan.md`); Docker absent. |

---

## 4. Verification commands (elevated PowerShell)

### 4.1 PnP / Enum / service checks (read-only, run after every step)

```powershell
# devices: expect a MsVhdHba / VHD child of ROOT\VDRVROOT\0000
Get-PnpDevice | Where-Object { $_.InstanceId -match 'VDRV|VHD|MSVHDHBA' -or $_.FriendlyName -match 'VHD|Virtual Drive' } |
  Format-Table Status,Class,FriendlyName,InstanceId,Problem -AutoSize
Get-PnpDevice | Where-Object InstanceId -like '*MSVHDHBA*'
pnputil /enum-devices /deviceid "{8e7bd593-6e6c-4c52-86a6-77175494dd8e}\MsVhdHba"
pnputil /enum-devicetree "ROOT\VDRVROOT\0000"
# registry: Enum key created by PnP
Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Services\vhdmp\Enum'
Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Services\vhdmp\Enum' -ErrorAction SilentlyContinue
Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\ROOT' | Where-Object PSChildName -match 'VHD'
# class key for the child (SCSIAdapter)
Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e97b-e325-11ce-bfc1-08002be10318}' -ErrorAction SilentlyContinue |
  ForEach-Object { Get-ItemProperty $_.PSPath } | Where-Object DriverDesc -match 'VHD' | Format-List
# services + events
sc.exe query vhdmp ; sc.exe query FsDepends ; sc.exe query vdrvroot
Get-WinEvent -LogName 'Microsoft-Windows-VHDMP-Operational' -MaxEvents 10 -ErrorAction SilentlyContinue |
  Select-Object TimeCreated,Id,Message
# (VDRVROOT/Operational was empty so far; setupapi tail for new sections)
Select-String -Path C:\Windows\INF\setupapi.dev.log -Pattern 'vhdmp|MsVhdHba|VDRVROOT' | Select-Object -Last 20
```
(If `pnputil /enum-devices /deviceid` needs different quoting in your shell, use the `&` form: `pnputil /enum-devices /deviceid '"{8e7bd593-…}\MsVhdHba"'`.)

**Success indicators** (any of): MsVhdHba device present under `ROOT\VDRVROOT\0000` / class SCSIAdapter; `Services\vhdmp\Enum` exists; `Enum\ROOT\...` has the new child; a VHDMP-Operational CtLog pair at probe time.

### 4.2 Functional probe — diskpart create vdisk (writes a 64 MB VHDX in E:\wsl, then deletes it)

```powershell
$probe = 'E:\wsl\test_probe.vhdx'
Remove-Item $probe -ErrorAction SilentlyContinue
@"
create vdisk file="$probe" maximum=64 type=expandable
select vdisk file="$probe"
detail vdisk
detach vdisk
"@ | diskpart
Remove-Item $probe -ErrorAction SilentlyContinue
```
- **Success:** "Virtual Disk Service error: The operation completed successfully" / `100 percent completed` and `detail vdisk` shows a 64 MB expandable VHDX; otherwise the known `A virtual disk support provider for the specified file was not found.`
- This is the same call path that WSL2 uses; run it **as the first probe after the reboot** (it is the trigger for `sub_9960`). Re-run §4.1 immediately after.

### 4.3 Acceptance test — WSL2 import (only after 4.2 passes)

```powershell
wsl --import Ubuntu2204 E:\wsl\Ubuntu2204 E:\wsl\rootfs\ubuntu-jammy-wsl-amd64-ubuntu22.04lts.rootfs.tar.gz --version 2
wsl -l -v
wsl -d Ubuntu2204 -- uname -r       # expect 6.18.58.1-1
```
Expected on success: exit 0, `Ubuntu2204  Stopped  2` in `wsl -l -v`. (Takes ~1 min; leaves a ~1.7 GB ext4.vhdx on E:.)

---

## 5. What NOT to do (dead ends found in this research)

- **Do not `sc start vhdmp` or `sc start FsDepends` before the post-reboot probe.** The whole point of the clean-boot test is that vhdmp is started by PnP as the MsVhdHba function driver, not by SCM. Manual starts are what the timeline shows at 00:23 and 02:37.
- **Do not hand-create `Services\vhdmp\Enum`** — PnP writes it when the devnode exists; a synthetic key is inert and could confuse later forensics.
- **Do not `pnputil /delete-driver` for vhdmp/vdrvroot** — they are inbox drivers, there is no `oemNN.inf` (192 third-party packages checked; none match); the `fa1e…` old package is already gone.
- **Do not delete or edit `Services\vhdmp\SharedState`** (contents unknown, access-denied without elevation) — read it only.
- **Do not change vhdmp's Start/Group/BootFlags or the FsDepends settings** — INF-declared (Start=3, SCSI miniport, tag 0x22; FsDepends Start=3, FSFilter Top, bootflags 2).
- **Do not `wsl --set-version wsl1probe 2`** and do not loop the WSL2 import (deterministic failure, exit −1 in ~1 s, `ERROR_VIRTDISK_PROVIDER_NOT_FOUND`, no residue).
- **Do not reboot while the WSL1 TWRP build is running** (started 03:45; log `E:\wsl\twrp_build.log`; check `E:\wsl\twrp_build_status.txt`).
- Do not "fix" via `EnableVhdopDriver` alone — it only changes the multi-slot selection for `input[0] > 1` (`input+0x20` = slot 0/1); the standard single-slot path is untouched.

---

## 6. Open questions / residual uncertainty

1. **Exact source of the 1056 inside `sub_9960`**: the direct `NtLoadDriver(FsDepends)` probe returns 0xC000019D (STATUS_IMAGE_ALREADY_LOADED_AS_DLL), which `sub_9960` does not tolerate (only 0xC000010E is). That fits the 0 ms 1056, but the alternative — the post-load WDF call returning 0xC000010E while the state stays 0 — cannot be excluded without a kernel debugger/WPP capture. Either way the state is stuck in the `state <= 1` branch and only a reboot clears it (image is resident, no unload path).
2. **How FsDepends got loaded initially in this boot** (first VHD request time). Candidates: 02:41 diskpart probe (after the manual `sc start vhdmp` #2), or a 03:07 trigger. Not decisive.
3. **`vhdmp\SharedState` contents** — never read elevated. Only a diagnostic (see Step 0).
4. **Whether StartOverride 0=3 is OS-made or debloat-made** — same value exists on pciide/atapi/isapnp/3ware; treated as a low-priority cleanup (Step 2).
5. **Success probability of the clean reboot** is an estimate, not measured: every fact points to an in-memory per-boot fault whose clean-boot path has never run with vdrvroot enabled (last boot had it Code-22-disabled at 02:29; re-enable at 02:37–02:41 was after boot).

---

## 7. Evidence index

- `vsmart\admin_enable_vdrv.txt`, `admin_enable_vdrv2.txt`, `admin_enable_vdrv3.txt` — re-enable, restart-device, `sc start vhdmp` 1056, setupapi tail, diskpart failure.
- `vsmart\admin_trigger_vdrv.txt`, `admin_trigger_vdrv2.txt`, `vdrvroot_trigger.txt`, `vdrvroot_trigger.py`, `vdrv_ioctl_test.txt`, `admin_vdrv_ioctl.txt` — IOCTL 0x2D592C → 1056/0 ms; 0x2D56CC → ok/0.
- `vsmart\admin_diag4.txt`, `admin_fsdeps.txt`, `admin_wpp.txt`, `vdrvroot_probe.txt`, `vdrvtrace.csv`, `vs_probe_load.txt`, `admin_load.ps1`, `vs_probe_load.py` — FsDepends loaded module + 0xC000019D; fltmc load 0x80070420; notify probe; WPP trace.
- `vsmart\agents_out\03_pnp_forensics.md` (raw `03_pnp_forensics.txt`, script `.ps1`) — elevated PnP forensics, file hashes, DriverStore/INF, setupapi, DriverDatabase, event logs.
- `vsmart\agents_out\04_wsl_state.md` (+ `04_raw_*.bin`) — WSL2 import retry fails; features enabled; wsl1probe registered; WSL version 3.0.5.0.
- `vsmart\agents_out\08_wsl1.md`, `09_vm_alternatives.md`, `07_qemu_plan.md` — bypass options.
- `vsmart\agents_out\wsl1_*.txt`, `04_wsl_state.txt` — WSL state raw.
- RE: `/e/!projects/clang/bin/llvm-objdump.exe` on `C:\Windows\System32\drivers\vdrvroot.sys` (10.0.26100.1591), image base 0x1c0000000 — DriverEntry 0xa040 (EnableVhdopDriver read 0x8100), EvtDriverDeviceAdd 0x9530, EvtIoDeviceControl 0x90d0 (0x2D592C→0x9249, 0x2D9938→0x9190), sub_9960 (FsDepends load / slot wait), register callback 0x82e0, unregister 0x8460, PDO creator 0x88d0. (Scratch copies: `vsmart\_web_vdrvroot_scratch\` — open-source reimplementation, not authoritative.)

---

## 8. One-line instruction for the operator

```
# After the WSL1 TWRP build is finished:
shutdown /r /t 10 /c "clean-boot vhdmp test"
# log on -> run §4.1 read-only checks FIRST -> run §4.2 diskpart probe (do NOT sc start vhdmp)
#   success -> §4.3 wsl --import ... --version 2 → done (optional: delete vdrvroot StartOverride\0=3)
#   fail    -> Step 2 (delete StartOverride\0=3) + reboot + repeat; then Steps 3–7 in order
```
