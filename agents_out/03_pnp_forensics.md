# 03 PnP Forensics - vdrvroot / vhdmp / FsDepends

## Artifacts and scope

- Collector script (elevated, read-only): `C:\Users\Ignat\Downloads\Experiment\vsmart\agents_out\03_pnp_forensics.ps1`
- Raw evidence (UTF-8): `C:\Users\Ignat\Downloads\Experiment\vsmart\agents_out\03_pnp_forensics.txt` (3603 lines, generated 2026-12-20 03:51:22-03:51:29 +05:00)
- Elevation proof: `WindowsIdentity.Name = DESKTOP-3S2KROU\Ignat`, `IsAdmin = True`, 64-bit process, Windows 10 IoT Enterprise 25H2 build 26200.10075 (`03_pnp_forensics.txt:1-14`).
- The script only read registry, files, event logs, PnP/service state, and ran `reg query`, `pnputil /enum-*`, `wevtutil qe`, `sc query/qc/qtriggerinfo/enumdepend`, `fltmc`, and `Get-*`/`Select-String`. No registry writes, no service start/stop/config, no `pnputil` add/remove/enable/restart, no IOCTLs.
- Historical actions referenced below are from existing workspace logs (`admin_fix_wsl.txt`, `admin_enable_vdrv.txt`, `admin_enable_vdrv3.txt`, `admin_fsdeps.txt`, `admin_trigger_vdrv2.txt`), not performed by this collector.

## Direct answers

### 1. Is `vhdmp.inf` validly staged in DriverStore, and which `oemNN.inf` is it?

- It is **not an `oemNN.inf`**. `vhdmp.inf` is an inbox Windows driver at `C:\Windows\INF\vhdmp.inf` (3388 bytes, SHA256 `945667B1D079CE1586327C2D2587B78C171236FF4DC79781B5059BBC0BDC22EA`, Authenticode `Valid`, signer `CN=Microsoft Windows`; `03_pnp_forensics.txt:2055-2059`).
- `pnputil /enum-drivers` enumerated 192 third-party (OEM) driver packages; 0 matched `vhdmp`, `vdrvroot`, `MsVhdHba`, or `8e7bd593` (`:2049-2050`). All 192 `C:\Windows\INF\oem*.inf` files were searched; 0 mention `vhdmp`, `vdrvroot`, `MsVhdHba`, or `8e7bd593` (`:2238-2239`). `pnputil` itself states `/enum-drivers` enumerates third-party packages only.
- The DriverStore package is present and complete on disk exactly once:
  - `C:\Windows\System32\DriverStore\FileRepository\vhdmp.inf_amd64_b8aaefd6be99c41d` exists; the old `vhdmp.inf_amd64_fa1eced90c759b09` directory is gone (`:2450-2455`).
  - `vhdmp.inf` inside it has SHA256 `945667...C22EA`, identical to `C:\Windows\INF\vhdmp.inf`.
  - `vhdmp.sys` inside it has SHA256 `E5920533554CD5D631FBBB7CF88E1E0290387E8501759D0CF8A5D2D6781B7556`, identical to `C:\Windows\System32\drivers\vhdmp.sys` (`:2469-2477`). Both driver files and the INF are valid Microsoft signatures.
  - The INF `DriverVer` is `06/21/2006,10.0.26100.10068` and the DriverStore `vhdmp.sys` reports `10.0.26100.10068` (the System32 path's string FileVersion reads `10.0.26100.8875`, but its fixed version part is `10.0.26100.10068` and the SHA256 is byte-identical).
- setupapi history (Nov 20) confirms the staged package lifecycle: `b8aa...` was staged and became active at 16:46:20-16:46:26; old package `fa1e...` was unregistered/deleted at 16:47:08 with `b8aa...` remaining registered (`:2742-2864`, especially L23127-L23146, L24526-L24535, L38803-L38808, L39968-L39982).
- **Verdict:** On-disk staging is valid and signed; there is simply no OEM-published `oemNN.inf` because `vhdmp.inf` is an inbox driver.

### 2. What does DriverDatabase say?

- `reg query HKLM\DRIVERS\DriverDatabase\DriverInfFiles /f vhdmp /s` -> `End of search: 0 match(es) found.` (`:2483-2487`).
- `reg query HKLM\DRIVERS\DriverDatabase\DriverPackages /f vhdmp /s` -> `End of search: 0 match(es) found.` (`:2489-2493`).
- Direct key enumeration: 0 `vhdmp` child keys under `DriverInfFiles` or `DriverPackages`. Total keys: `DriverInfFiles = 560`, `DriverPackages = 562` (`:2495-2498`).
- **Control probes show this is not vhdmp-specific.** The same absence holds for `vdrvroot.inf`, `pci.inf`, `uaspstor.inf`, `disk.inf`, and `volume.inf`, although all have FileRepository directories; `61883.inf` is present in both DriverDatabase trees (`:2499-2512`).
- **Verdict:** DriverDatabase has no `vhdmp` record in this boot snapshot, but that is normal-looking for these inbox boot/storage INFs (they are absent from DriverDatabase while their FileRepository directories exist). It neither proves corruption nor independently confirms which package is active; on-disk evidence and the Nov 20 setupapi history point to `vhdmp.inf_amd64_b8aaefd6be99c41d`.

### 3. What do the four `Microsoft-Windows-VHDMP-Operational` records contain?

The log is enabled and contains exactly 4 records, all Level `Information` (`:2519-2605`):

| Time (`Get-WinEvent` TimeCreated, local +05:00) | Event ID | Message |
|---|---|---|
| 2026-12-20 02:37:37.697 | 223 | `Using following values [0x0, 0x1000000, 0x32, 0x800000] for CtLog` |
| 2026-12-20 02:37:37.697 | 215 | `No configurations were found for CtLogPerfOpts; Using default [0x0]` |
| 2026-12-20 00:23:39.226 | 223 | `Using following values [0x0, 0x1000000, 0x32, 0x800000] for CtLog` |
| 2026-12-20 00:23:39.226 | 215 | `No configurations were found for CtLogPerfOpts; Using default [0x0]` |

(`wevtutil /f:text` prints the same clock values with a `Z` suffix, e.g. `2026-12-20T02:37:37.6970000Z`; the structured `Get-WinEvent` output and the prior admin logs place these at 02:37:37 / 00:23:39 local.)

- These are CtLog/VHDMP driver-load configuration messages, not PnP device-start or disk-attach records. There are no Warning/Error events.
- The two timestamp pairs line up exactly with the two manual `sc start vhdmp` invocations already in the workspace:
  - 00:23:39 local in `admin_fix_wsl.ps1` / `admin_fix_wsl.txt` (before the 02:29 reboot).
  - 02:37:37 local in `admin_enable_vdrv.ps1` / `admin_enable_vdrv.txt` (after enabling vdrvroot and before `sc start vhdmp`; the VHDMP event timestamp is 02:37:37.697).
- `Microsoft-Windows-VDRVROOT/Operational` is enabled but has 0 records (`:2522`, `:2587-2609`).
- System log last 3h: 228 events read, 10 matched the filter; all 10 are `Virtual Disk Service` start/stop Information events (IDs 3/4), no vdrvroot/vhdmp error (`:2611-2612` onward).

### 4. Anything about vhdmp/vdrvroot in setupapi since boot?

- `setupapi.dev.log` last write time is `2026-12-20 02:29:18.531` (`:2697`); it has not been written since boot.
- Boot sessions in the last 4000 lines: tail line 3123 = `[Boot Session: 2026/12/19 21:07:52.500]`, tail line 3938 = `[Boot Session: 2026/12/20 02:28:59.500]` (`:2700-2701`).
- Only 2 pattern matches in the last 4000 lines (tail lines 3977 and 3993; `:2702-2703`), both from `[Enable Device Install]` by `TiWorker.exe` at 02:29:11.889 and 02:29:18.528:
  - `ump: Device 'ROOT\vdrvroot\0000' has problem. Code = 22, Status = 0x00000000.`
  - Same blocks also list CompositeBus, NdisVirtualBus, NET\0004, UMBUS, VMware devices with Code 22, and `DeviceInstall service is not started.`
  - These are **before** vdrvroot was re-enabled (~02:37-02:41); Code 22 = `CM_PROB_DISABLED`.
- No vhdmp install/stage/start section, no MsVhdHba device install, and no vdrvroot re-install section after boot/re-enable.
- Full-file scan (46794 lines) found 104 matches total, 102 before the 4000-line tail (`:2742-2744`). Those are the Nov 20 vhdmp package stage/unpublish/unstage events and the same Code 22 vdrvroot entries at 2026-11-20 16:47; no other failure section was recorded.
- Note: tail line 4000 of `setupapi.dev.log` is binary garbage (`:2720` region), an existing torn/corrupt tail; the log was not modified or repaired.

### 5. Is there any stale Enum entry?

**No. There is no Enum entry at all for the VHD loopback child.**

- `HKLM\SYSTEM\CurrentControlSet\Enum\ROOT\VDRVROOT` contains only `0000`; no `0001` or other child (`:2344-2368`).
- `HKLM\SYSTEM\CurrentControlSet\Enum\ROOT\MSVHDHBA` does not exist (`:2370-2374`).
- Recursive Enum searches:
  - `/f MsVhdHba /s` -> 0 matches (`:2413-2417`)
  - `/f 8e7bd593 /s` -> 0 matches (`:2419-2423`)
  - `/f vhdmp /s` -> 0 matches (`:2425-2429`)
- `HKLM\SYSTEM\CurrentControlSet\Services\vhdmp\Enum` does not exist (`:2338-2342`).
- `HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot\Enum` contains only `Count=1, NextInstance=1, 0=ROOT\vdrvroot\0000` — the parent itself; no second instance (`:2329-2336`).
- Current PnP:
  - `Get-PnpDevice` matches only `ROOT\VDRVROOT\0000`; `ROOT\MSVHDHBA\0000` is NOT FOUND (`:2998-3077`).
  - `DEVPKEY_Device_Children = <null>` / empty (`:3133-3134`).
  - `pnputil /enum-devices /deviceid "{8e7bd593-6e6c-4c52-86a6-77175494dd8e}\MsVhdHba"` -> `No devices were found on the system.` (`:3334-3339`).
  - `pnputil /enum-devicetree "ROOT\VDRVROOT\0000"` shows only the parent node, no child (`:3341-3351`).
  - `pnputil /enum-devices /problem` -> no problem devices (`:3353-3358`).
- **Verdict:** this is not a stale-enum/duplicate-key problem. The child PDO (`MsVhdHba`) was never created/enumerated in the current boot.

## Current state summary

| Item | Evidence |
|---|---|
| `ROOT\VDRVROOT\0000` | Present, `Status=OK`, `Problem=0`, `ConfigFlags=0`, `InstallState=0`, `LastArrivalDate=2026-12-20 02:41:16` local; stack `vdrvroot` + `PnpManager`; driver `vdrvroot.inf`, version `10.0.26100.1591` (`:3079-3131`, `:3136-3332`). |
| `vdrvroot` service | Running, `sc qc` effective `START_TYPE = 3 DEMAND_START` (`:3437-3440`), although registry base `Start = 0` (Boot) because `Services\vdrvroot\StartOverride\0 = 3` (`:2250-2267`). |
| `vhdmp` service | Running now, `NOT_STOPPABLE`; `Start=3`, group `SCSI miniport`, `BootFlags=2`, no `Enum` key (`:2278-2295`, `:3473-3476`). |
| `FsDepends` service | STOPPED, exit 1077 (`ERROR_SERVICE_NEVER_STARTED`), `Start=3`, Type=2 file system driver, Group `FSFilter Top`, depends on `fltmgr`; not present in `fltmc` or `fltmc instances` (`:2301-2327`, `:3508-3511`). |
| Driver binaries | All three exist, valid Microsoft signatures, intact: `vdrvroot.sys` 124216 bytes / SHA `0029FA9F...BDB6D`; `vhdmp.sys` 1072504 bytes / SHA `E5920533...B7556`; `FsDepends.sys` 126312 bytes / SHA `C18CB47F...E6E7` (`:2434-2448`). |
| Diskpart/WSL symptom | Previous logs: diskpart VHDX create fails `A virtual disk support provider for the specified file was not found` (`admin_enable_vdrv3.txt`, `admin_trigger_vdrv2.txt`). |
| IOCTL 0x2D592C | Previous probe: `CreateFile OK`, `DeviceIoControl` fails immediately (0.00 s) with err 1056 = 0x420 (`admin_trigger_vdrv2.txt:34-37`). |

## Most likely cause of `0xC000010E` and the missing PDO

1. **vhdmp was loaded manually/out-of-band before a PnP child existed, and is now stuck loaded without a device.**
   - At the 02:29 boot, vdrvroot was still disabled (setupapi Code 22 at 02:29:11/18) and vhdmp was **not** started: no VHDMP load event at boot, and `admin_enable_vdrv.txt:40-47` shows `vhdmp` `STATE 1 STOPPED`, exit 1077, immediately before the manual start.
   - `admin_enable_vdrv.ps1:25` then ran `sc start vhdmp`; VHDMP-Operational events 215/223 at 02:37:37.697 prove `vhdmp.sys` DriverEntry executed at that instant. The same pattern happened pre-reboot at 00:23:39.226 (`admin_fix_wsl.ps1:14`, VHDMP events at 00:23:39.226).
   - There is no `Services\vhdmp\Enum` and no child PDO, so this load was not a PnP function-driver start for a devnode; it was a manual kernel-service start. `vhdmp` is `NOT_STOPPABLE`, and the earlier `sc stop vhdmp` failed with 1052 (`admin_enable_vdrv3.txt:75-78`), so it cannot be unloaded or cleanly re-owned without a reboot.
   - Error `0xC000010E` is `STATUS_IMAGE_ALREADY_LOADED`; `RtlNtStatusToDosError(0xC000010E)` returns Win32 1056 (`0x420` = `ERROR_SERVICE_ALREADY_RUNNING`) — verified locally with `ntdll.dll` and `certutil -error 0xC000010E`. This matches the `DeviceIoControl(0x2D592C)` failure exactly: the vhdmp image is already resident, so the vdrvroot query/enumeration path returns image-already-loaded (1056) and no `MsVhdHba` PDO is produced.
   - Current vdrvroot parent is healthy and started, but `DEVPKEY_Device_Children` is empty and there is no setupapi activity after re-enable. That is consistent with the path being stuck in this already-loaded/no-devnode state rather than with a missing or corrupted driver.

2. **Secondary config finding (should be cleaned up, not the immediate blocker):**
   - `HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot\StartOverride\0 = 3` forces the effective start type to Demand Start (`sc qc` shows `START_TYPE : 3`) even though the service's base `Start` is `0` (Boot). This is a lingering debloat/override artifact and should be removed/restored when repairing, but the device is currently able to start under PnP (`Status=Started`, Problem 0), so it does not by itself explain the currently absent child.

3. **Ruled out as primary causes:**
   - Missing/corrupt binaries or INF: all present, signed, and hashes match between System32 and DriverStore.
   - Missing OEM driver package: `vhdmp.inf` is inbox, not `oemNN.inf`; its `DriverStore` package `vhdmp.inf_amd64_b8aaefd6be99c41d` is present and active from Nov 20 staging.
   - DriverDatabase lacking a `vhdmp` key: also true for `pci.inf`, `vdrvroot.inf`, `uaspstor.inf`, `disk.inf`, `volume.inf`; not specific to vhdmp.
   - Stale Enum entries: none exist anywhere for `MsVhdHba`, `8e7bd593`, or `vhdmp`.
   - VHDMP operational log errors: none; only the two load-time CtLog info pairs, aligned with manual `sc start vhdmp` actions.
   - setupapi failure since boot: none; only pre-enable Code 22 (CM_PROB_DISABLED) entries at 02:29.
   - `FsDepends` being stopped: it has no filter instance and is not attached; it should be rechecked after a clean boot, but it does not account for the missing PnP child/Enum key.

## Single next experiment that discriminates

**Cleanly reboot Windows, and do not manually run `sc start vhdmp`, `sc start FsDepends`, a vdrvroot restart, or any vdrvroot IOCTL before inspection. Immediately after logon, inspect PnP/Enum first, then run one VHDX/diskpart or WSL probe.**

Why this discriminates: a reboot is the only way to unload the `NOT_STOPPABLE` vhdmp image and clear any half-loaded FsDepends/vhdmp service state. The test is whether the PnP path still fails when vhdmp was never pre-loaded by SCM.

Concrete checks after reboot (read-only, before any manual service action):

1. `Get-PnpDevice | Where-Object { $_.InstanceId -match 'VDRV|VHD|MSVHDHBA' -or $_.FriendlyName -match 'VHD|Virtual Drive' } | Format-Table Status,Class,FriendlyName,InstanceId,Problem`
2. `Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Services\vhdmp\Enum'` and, if present, list its `0`/`Count`/`NextInstance` values.
3. `pnputil /enum-devices /deviceid "{8e7bd593-6e6c-4c52-86a6-77175494dd8e}\MsVhdHba"`
4. `sc query vdrvroot`; `sc query vhdmp`; `Get-WinEvent -LogName 'Microsoft-Windows-VHDMP-Operational' -MaxEvents 4` (compare timestamps: a PnP start should create a new event at boot/device start, without a manual `sc start`).
5. Run one `diskpart` `create vdisk file=E:\wsl\test_probe.vhdx maximum=64 type=expandable` (or WSL import), then repeat checks 1-3.

Interpretation:

- **If `MsVhdHba` / a `Services\vhdmp\Enum` instance appears, vhdmp starts through PnP, and diskpart/WSL succeeds:** the cause was the manual out-of-band `sc start vhdmp` / stuck loaded-without-devnode state. Avoid manual `sc start vhdmp`; optionally clear the stale `vdrvroot\StartOverride` afterward for clean boot configuration.
- **If the child is still absent and diskpart still fails after a clean reboot with vhdmp never manually started:** the problem is persistent in vdrvroot's boot/enumeration configuration rather than the manual startup. The next change (not part of this read-only task) would be to clear `HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot\StartOverride` (restore Boot start effective), reboot, and retest; if still absent, reinstall/restart the `ROOT\VDRVROOT\0000` devnode or repair the inbox vhdmp/vdrvroot driver package.

## Residual uncertainties / gaps

- This run did not disassemble `vdrvroot.sys`/`vhdmp.sys` and did not send IOCTLs; the `0x2D592C` -> `0xC000010E`/1056 mechanism is inferred from the mapped NTSTATUS, the manual-load timeline, and the existing probe logs, not from a live test with vhdmp unloaded (which cannot be done without a reboot).
- `DriverDatabase` does not list several inbox drivers, so it cannot confirm the active package by itself; the on-disk DriverStore hash match plus the Nov 20 setupapi active-package records are the stronger evidence.
- `setupapi.dev.log` ends with binary garbage at its tail; no log repair was attempted (read-only). All matches in the relevant pre-tail sections were still readable.
- `FsDepends` shows an inconsistent service state (STOPPED/1077 in SCM, no `fltmc` filter, while an earlier `sc start` returned 1056); a clean reboot is needed to determine whether that is transient stuck state or a separate issue.
