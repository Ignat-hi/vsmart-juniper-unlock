# 05 — Web research: `0xC03A0014` / "virtual disk support provider ... not found" on Windows 11 26200 (WSL2, diskpart, VHDX)

- Date: 2026-12-20, ~03:30–04:00 local (host DESKTOP-3S2KROU, Windows 11 IoT Enterprise 10.0.26200.10075, booted 02:28:59)
- Constraints honoured: no adb / no phone contact, no subagents, **no system changes**. Local work was read-only
  (registry queries via `reg query` / `Get-ItemProperty`, file hash / disassembly of inbox binaries) plus reading the existing
  `vsmart\*.txt` / `agents_out\*` diagnostics written by the other tasks.
- Web protocol: DuckDuckGo search + full fetches (scrapling `make_request` / `ddg-search fetch_content`, `gh api` for GitHub issue text).
- Companion local evidence read: `NEXT_STEPS.md`, `admin_diag4.txt`, `admin_enable_vdrv3.txt`, `admin_trigger_vdrv2.txt`,
  `admin_vdrv_ioctl.txt`, `admin_fix_wsl.txt`, `admin_fsdeps.txt`, `admin_wpp.txt`, `vs_probe_load_plain.txt`, `bcd_check.txt`,
  `agents_out\04_wsl_state.md`, `agents_out\03_pnp_forensics.txt`.

---

## 0. TL;DR

1. **No December-2026 Windows 11 25H2 known issue** about VHD / vhdmp / WSL exists. The Windows release-health page (checked
   2026-12-20, page updated 2026-12-18) lists only: KB5135566 0x800f081f install failure (mitigated), Bluetooth HFP (resolved
   KB5143899), PxHlpa64.sys boot issue (resolved KB5135566), SQL linked servers (resolved), Task Manager CPU speed (confirmed).
   Full text of KB5135566 and KB5143899 contains zero mentions of `vhd`, `vdrv`, `virtual disk`, `WSL`.
2. **The WSL 2.7.8 MSI bug is ruled out**: that one gives `Wsl/Service/CreateInstance/CreateVm/HCS/ERROR_FILE_NOT_FOUND`
   (missing `C:\Program Files\WSL\tools\system.vhd`). This machine has Appx WSL **3.0.5.0** and
   `C:\Program Files\WSL\system.vhd` (758,039,040 B) is present.
3. Every public report of `0xC03A0014` with a confirmed fix is about the **VHD device/bus stack** (VDRVROOT -> `MsVhdHba` -> vhdmp),
   not about WSL, Hyper-V features or DISM:
   - `jacoo030407-ops/vhdx-provider-not-found-fix`: exact error, root cause = `ROOT\VDRVROOT\0000` disabled by a debloat tool,
     fix = re-enable it (already done here).
   - WSL issues #10101 / #41358: same check (enable Virtual Drive Enumerator + Composite Bus + UMBus + NDIS Virtual Bus +
     Hyper-V Virtualization Infrastructure Driver) — already done here.
   - WSL #13504 (Sep-Oct 2025): "Microsoft VHD Loopback Controller" present but **Code 19** (incomplete/damaged registry config);
     healthy machine has `Enum\{8e7bd593-...}\MsVhdHba\<instance>` with `ParentIdPrefix` and `Device Parameters\StorPort\AdapterGuid`;
     importing a healthy key did **not** help; **only an in-place Windows upgrade fixed it**.
   - WSL #40167 (Apr 2026, AtlasOS-debloated machine): WSL engineer diagnosis — virtdisk's `VirtualStorageTypeMap` had
     UNKNOWN/ISO/VHD but **no VHDX (3)**; `CreateVirtualDisk` -> `STATUS_VHD_MISSING_DISK_VIRTUAL_STORAGE_TYPE (0xC03A0014)`;
     fixed by **`sfc /scannow`** (it found and repaired corrupted system files).
4. Local state is a sibling of #13504, not of jacoo: `ROOT\vdrvroot\0000` is **OK** (ProblemCode 0, ConfigFlags 0) and `vdrvroot`
   is RUNNING, yet the enumerator reports no children and the child key `Enum\{8e7bd593-6e6c-4c52-86a6-77175494dd8e}` does not
   exist at all; `Services\vhdmp` has no `Enum` subkey; the `vhdmp` service is RUNNING (loaded) but has no devnode.
5. **Untried, worth trying next (in this order, all read-only-safe except where noted):**
   a. `sfc /scannow` + `DISM /Online /Cleanup-Image /RestoreHealth` — one confirmed success in WSL #40167; cheap; NOT yet done here.
   b. `pnputil /add-driver C:\Windows\INF\vhdmp.inf /install` then `pnputil /scan-devices` — documented syntax, not tried.
   c. FsDepends `Start=0` + reboot (MS KB 2013544) — the only Microsoft-documented registry fix for this exact dialog, but now
      **low priority**: `FsDepends.sys` is already loaded in the kernel here (`NtLoadDriver(FsDepends)` = `0xC000019D`
      `STATUS_IMAGE_ALREADY_LOADED`), so the KB's "driver not loaded yet" timing premise does not fit.
   d. In-place repair: Settings > System > Recovery > **Fix problems using Windows Update > Reinstall now**
      (or an ISO in-place upgrade) — the only confirmed fix in the closest bug (#13504). Heavy (30-60 min).
   e. `rundll32 setupapi.dll,InstallHinfSection DefaultInstall 132 C:\Windows\INF\vhdmp.inf` (PNF regeneration) — the jacoo
      report says it does nothing.
6. **`EnableVhdopDriver`** is UNDOCUMENTED (zero web hits). Disassembly of the local `vdrvroot.sys` shows it is an opt-in
   REG_DWORD flag read from the driver's own `Parameters` key (`IoOpenDriverRegistryKey` + `ZwQueryValueKey`) that gates a
   **second** VHD/ISO HBA bus ("VHD Bus 1", `MsVhdHba2` / `MsCompatibleVhdHba2`, description `Microsoft_VHD_ISO_VHBA_%02d`).
   It is NOT involved in creating the primary `MsVhdHba` ("VHD Bus 0") child. Setting it is not a fix.

---

## 1. Local state this report is conditioned on (read-only; verified 03:10–03:57)

| Item | State | Source |
|---|---|---|
| OS | Windows 11 IoT Enterprise 10.0.26200.10075; last boot 2026-12-20 02:28:59 | `04_wsl_state.md` |
| Pending reboot | CBS RebootPending **False**, WU RebootRequired **False**, PendingFileRenameOperations **0** (post-reboot) | live check 03:56 |
| `vdrvroot` service | RUNNING; Start=0, Group "Boot Bus Extender", ErrorControl 3, Tag 4, StartOverride\0=3 | `admin_diag4.txt`, `admin_enable_vdrv3.txt` |
| `ROOT\vdrvroot\0000` | Status OK, ProblemCode **0**, ConfigFlags **0**, DriverVersion 10.0.26100.1591, INF `vdrvroot.inf`; `Device Parameters\VirtualDriveSupport\VHD = 1`; **`DEVPKEY_Device_Children` empty** | `admin_enable_vdrv3.txt` |
| `Services\vdrvroot\Parameters` | exists, only a `Wdf` subkey; **no `EnableVhdopDriver` value** | live check 03:57 |
| `vhdmp` service | RUNNING (STATE 4), START_TYPE 3 DEMAND, `vhdmp.sys`, Group "SCSI miniport", Tag 34; `BootFlags=2`, `Parameters\BusType=0xf`, `Parameters\PnpInterface\5=1` | `admin_diag4.txt`, `admin_enable_vdrv3.txt` |
| `Services\vhdmp\Enum` | **absent** (only `Parameters`, `Parameters\PnpInterface`, `SharedState`) | live check |
| `Enum\{8e7bd593-6e6c-4c52-86a6-77175494dd8e}` | **key does not exist**; Enum-wide search for `MsVhdHba` = 0 hits; SCSIAdapter class store has no vhdmp entry | live check |
| `FsDepends` | SCM: STOPPED (exit 1077), Start=3, Group "FSFilter Top"; **but** `fltmc load FsDepends` -> 0x80070420 "already running", `sc start` -> 1056, `NtLoadDriver` -> `0xC000019D` (STATUS_IMAGE_ALREADY_LOADED); loaded-module list shows `FsDepends`, `vdrvroot`, `vhdmp`; `fltmc filters` does NOT list FsDepends | `admin_fsdeps.txt`, `vs_probe_load_plain.txt`, `admin_wpp.txt` |
| Driver files | `vhdmp.inf` DriverVer 06/21/2006,**10.0.26100.10068**, line 39 `%VHDMP.Description%=vhdmp_inst,{8e7bd593-6e6c-4c52-86a6-77175494dd8e}\MsVhdHba`; `vhdmp.PNF` **missing** | `C:\Windows\INF\vhdmp.inf` |
| Driver store | `DriverStore\FileRepository\vhdmp.inf_amd64_b8aaefd6be99c41d\{vhdmp.inf, vhdmp.sys}` (vhdmp.sys 1,072,504 B, 2026-11-20 15:42), 3 hardlinks to `System32\drivers\vhdmp.sys` and WinSxS `amd64_dual_vhdmp.inf_31bf3856ad364e35_10.0.26100.10068_none_d71c597fa6ecb3de`; SHA256 `e5920533554cd5d631fbbb7cf88e1e0290387e8501759d0cf8a5d2d6781b7556`; PE FileVersion resource reads 10.0.26100.8875 (resource only; package version is 10068) | live check |
| setupapi log | routine split: new package `b8aaefd6be99c41d` published/hardlinked (16:46:25–26), old `fa1eced90c759b09` unstage/delete (16:47:08), "Higher version of 'vhdmp.inf' is currently reflected" | `admin_enable_vdrv3.txt` |
| StartOverride | 54 inbox storage/bus services all have `Start=0` + `StartOverride\0=3` (incl. storahci, stornvme, vmbus, vpci, isapnp, vdrvroot) — universal Windows pattern, not a fault | live check |
| Debloat residue | `HKLM\SYSTEM\CurrentControlSet\Services\WinDefend` **NOT FOUND** (Defender service key gone) | live check 03:53 |
| WSL | Appx WSL **3.0.5.0**; `C:\Program Files\WSL\system.vhd` present; features `Microsoft-Windows-Subsystem-Linux` + `VirtualMachinePlatform` Enabled (RestartNeeded False after reboot); HypervisorPlatform / Hyper-V-All Disabled; WSL1 distro `wsl1probe` imports and works; WSL2 import fails `Wsl/Service/RegisterDistro/ERROR_VIRTDISK_PROVIDER_NOT_FOUND` | `04_wsl_state.md` |
| `vds` | Stopped / Manual (normal) | live check |

---

## 2. (a) Candidate root causes, ranked

### R1 — HIGH confidence — Residual PnP state: the enumerator is up but its child device (`{8e7bd593-...}\MsVhdHba`) was never re-created after the optimizer's disable/re-enable

Mechanism (confirmed locally from `vdrvroot.sys` strings/INF + web sources):

```
vdrvroot.sys (boot bus enumerator, ROOT\VDRVROOT\0000)
   -> creates child PDO  HWID  {8e7bd593-6e6c-4c52-86a6-77175494dd8e}\MsVhdHba   (compat {..}\MsCompatibleVhdHba)
                        location "VHD Bus 0", desc "Microsoft_VHD_ISO_VHBA_%02d"
   -> PnP creates Enum\{8e7bd593-...}\MsVhdHba\<instance>  +  Services\vhdmp\Enum
   -> vhdmp.inf binds (%VHDMP.Description%=vhdmp_inst,{8e7bd593-...}\MsVhdHba, line 39) and starts vhdmp.sys
   -> vhdmp.sys registers the VHD/VHDX virtual-storage providers that virtdisk.dll uses
      (diskpart / New-VHD / Mount-DiskImage / WSL2 ext4.vhdx)
```

Locally the last three links are missing: `DEVPKEY_Device_Children` = empty, `Enum\{8e7bd593-...}` absent, no
`Services\vhdmp\Enum`. With no child PDO, `vhdmp` stays a loaded image with no devnode, and `virtdisk` reports
`ERROR_VIRTDISK_PROVIDER_NOT_FOUND` / `STATUS_VHD_MISSING_DISK_VIRTUAL_STORAGE_TYPE` (0xC03A0014).

Web corroboration:

- **jacoo030407-ops/vhdx-provider-not-found-fix** (README, Win11 Pro 26200 x64, 2026-08-14): exact error, root cause named as
  "the Microsoft Virtual Drive Enumerator device (`ROOT\VDRVROOT\0000`) is disabled" by a debloat tool; `ConfigFlags=1`
  means disabled, 0 OK; fix = `Enable-PnpDevice`. It lists the same ruled-out items (vhdmp service disabled, vdrvroot service
  Start=0, vhdmp.inf corrupt, DISM/SFC, AV, disk space, permissions, build 26200 vs 26100) and notes `vhdmp.PNF` missing is a
  side effect (re-running `DefaultInstall` changed nothing). It also says the fault survived 23H2 -> 24H2 -> 25H2 feature
  updates, and that the same debloat run killed WinDefend (`Get-MpPreference` 0x800106ba). *Our machine has the same
  debloat residue: the WinDefend service key is absent.*
- **WSL #10101** (2023; same error; fix comment 1937980260 lists the devices to enable: Virtual Drive Enumerator,
  Composite Bus Enumerator, UMBus Root Bus Enumerator, Microsoft Virtual Network Adapter Enumerator, Microsoft Hyper-V
  Virtualization Infrastructure Driver). **WSL #41358** (Aug 2026, 26200.9168, WSL 2.9.3.0): WSL1 works, WSL2/New-VHD/diskpart
  fail, "Microsoft Virtual Disk Provider does not appear under Storage controllers", closed next day "fixed, as per #10101
  comment" (= the device-enable list). **WSL #12194**: same error with devices already enabled; MS dev owned it; never
  root-caused; closed stale Jun 2026.
- **WSL #13504** (Sep-Oct 2025, 22631, WSL 2.5.10) is the closest *state* sibling: the device group exists but the
  "Microsoft VHD Loopback Controller" showed **Code 19** ("configuration information in the registry is incomplete or
  damaged"). The healthy-machine `Enum\{8e7bd593-...}\MsVhdHba\<instance>` key has `ParentIdPrefix` (e.g. `2&1f4adffe&0`)
  and `Device Parameters\StorPort\AdapterGuid`. The reporter tried: exporting/importing the healthy key, uninstall + rescan,
  `sfc /scannow` (no violations), `Get-AuthenticodeSignature vhdmp.sys` (Valid), `Services\vhdmp` export ("nothing abnormal").
  **Only an in-place Windows upgrade fixed it** (`wsl --set-version Ubuntu 2` then succeeded).
- **WSL #40167** (Apr 2026, 26300.8170, WSL 2.6.3.0, **AtlasOS 11 debloated**): WSL engineer `shuaiyuanxx`:
  "VirtualStorageTypeMap from virtdisk.dll shows your system only has 3 registered virtual storage types: UNKNOWN (0), ISO (1),
  VHD (2). The VHDX (3) provider is missing ... CreateVirtualDisk fails with STATUS_VHD_MISSING_DISK_VIRTUAL_STORAGE_TYPE
  (0xC03A0014)". Their log also showed vhdmp STOPPED (never started). Resolution: **`sfc /scannow` found and repaired
  corrupted system files -> WSL2 Ubuntu install then worked.**
- **anthropics/claude-code #46389** (Windows 11 ARM64 Snapdragon): "New-VHD and diskpart both fail with 'virtual disk support
  provider not found'", WSL 0xc03a0014, VirtualMachinePlatform Enabled. Referenced by the jacoo README as the same fault.
- Russian/Chinese search hits only repeat the same idea: CSDN articles (147005298, 158747005, 159022081) say the user had
  previously disabled "useless enumerators and timers" and fixed it by enabling **Microsoft Virtual Drive Enumerator** in
  Device Manager; the Microsoft Q&A pages are generic (restart vds, check features, chkdsk, DISM).

Why this fits here and what remains open: the device was re-enabled (ConfigFlags 0, ProblemCode 0) but the child PnP node
never came back. #13504 shows that PnP-generated child state that did not come back cannot be repaired by importing the
registry key by hand, and that a repair install was the only thing that rebuilt it.

### R2 — MEDIUM confidence (same mechanism, driver-side) — `vhdmp` loaded as a service but never started as a device, so the VHD/VHDX provider types are not registered in virtdisk's map

This is the driver-side view of R1 and matches the #40167 engineer's wording (map has UNKNOWN/ISO/VHD, no VHDX). `sc start
vhdmp` saying 1056 (already running) only means the image is loaded — it does not mean the driver got its PnP start IRP.
The map can only be inspected via a WSL ETL trace (WSL's `collect-wsl-logs.ps1`) since `VirtualStorageTypeMap` is the ETW
valueMap name of the `Microsoft-Windows-VIRTDISK` provider (found via `gh search code`), not a registry key.
Actionable difference from R1: none, except that it predicts a WSL trace would show VHDX (3) missing (or all types missing).

### R3 — LOW confidence — FsDepends / vhdmp load-order timing (MS KB 2013544)

Microsoft's troubleshooting article "A Virtual Disk Provider for the specified file was not found"
(`learn.microsoft.com/.../fail-to-manage-vhd-file`, KB 2013544, page updated 2026-02-12) describes the same dialog text in a
Hyper-V/VMMS context: events Hyper-V-VMMS 14098 / 15062, VHDMP event ID 3 error status 0xC0000061; cause = timing issue
between `FsDepends.sys` and `VHDMP.sys`; resolution = set `HKLM\SYSTEM\CurrentControlSet\Services\FsDepends\Start` from 3 to 0
and restart. Our local state weakens this: `FsDepends.sys` **is already loaded** in the kernel (`NtLoadDriver` returns
0xC000019D STATUS_IMAGE_ALREADY_LOADED; `fltmc load FsDepends` says already running) even though SCM reports STOPPED, and the
failure happens at device creation, not at VHD mount. The disassembly does show the dependency is real: `vdrvroot.sys`
itself does `RtlInitUnicodeString("\Registry\Machine\System\CurrentControlSet\Services\FsDepends")` + `ZwLoadDriver`
(at VA 0x1c00099a0–0x1c00099bd). Cheap, reversible (Start 0 -> reboot), MS-documented for the exact error text — keep as a
last-resort cheap test.

### R4 — LOW confidence — Servicing / driver-store residue (vhdmp.PNF missing, package replaced Nov 20)

Local facts: `vhdmp.PNF` absent; `vhdmp.inf` re-published as `b8aaefd6be99c41d` (10.0.26100.10068) and the older
`fa1eced90c759b09` deleted; hardlinks + SHA256 consistent; PE FileVersion resource says 10.0.26100.8875 while package
version says 10068. Web evidence against this being the cause: jacoo explicitly ruled out "vhdmp.inf corrupt" and says the
missing PNF is a side effect (re-running `setupapi` `DefaultInstall` regenerated PNF, no change); #13504 found `sfc` clean
and the binary Authenticode valid. Still untried here: `pnputil /add-driver C:\Windows\INF\vhdmp.inf /install` and SFC/DISM.

### R5 — RULED OUT — Windows 11 25H2 December 2026 known issue

`learn.microsoft.com/en-us/windows/release-health/status-windows-11-25h2` (updated 2026-12-18): known issues are KB5135566
0x800f081f install failure (mitigated; workaround "Settings > System > Recovery > Reinstall now"), Bluetooth HFP (resolved
KB5143899), PxHlpa64.sys boot block (resolved KB5135566), SQL Server linked servers (resolved KB5135566), Task Manager CPU
speed (confirmed / expected). No VHD, vhdmp, vdrvroot or WSL item. Full text of KB5135566 and KB5143899 fetched and grepped:
0 hits for `vhd|vdrv|virtual disk|WSL`.

### R6 — RULED OUT — WSL 2.7.8 MSI upgrade bug (WSL #40762 / #40488, fix PR #40625)

That bug: MSI upgrade left `C:\Program Files\WSL\tools\system.vhd` / `modules.vhd` missing -> `CreateVm/HCS/ERROR_FILE_NOT_FOUND`,
not 0xc03a0014. Here: WSL 3.0.5.0 and `system.vhd` present. Workaround for that bug (MSI Repair via Settings > Apps, or
`msiexec /fa`) is therefore not applicable.

### R7 — RULED OUT locally

`StartOverride\0=3` on 54 inbox services is the normal Windows layout; vhdmp/vdrvroot service configs are correct
(Start 3 / Start 0, boot bus extender); `VirtualDriveSupport\VHD=1` present; vdrvroot device ConfigFlags 0; features enabled
and reboot done; the VHD stack driver files are intact.

---

## 3. (b) Concrete fixes found, with exact commands and sources

All commands are for an elevated PowerShell / cmd. None of the following was executed in this task.

### F1. Re-enable the enumerator device(s) — **already done here**
Source: jacoo README, WSL #10101, #41358.
```powershell
Get-PnpDevice -InstanceId "ROOT\VDRVROOT\0000" | Enable-PnpDevice -Confirm:$false
# or
pnputil /enable-device "ROOT\VDRVROOT\0000"
# verify: ConfigFlags must be 0 (1 = disabled)
Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Enum\Root\vdrvroot\0000' -Name ConfigFlags
```
Devices listed in the #10101 fix comment: Microsoft Virtual Drive Enumerator (`ROOT\VDRVROOT\0000`), Composite Bus
Enumerator (`ROOT\COMPOSITEBUS\0000`), UMBus Root Bus Enumerator (`ROOT\UMBUS\0000`), Microsoft Virtual Network Adapter
Enumerator (`ROOT\NDISVIRTUALBUS\0000`), Microsoft Hyper-V Virtualization Infrastructure Driver. Status here: all re-enabled;
VDRVROOT reports OK. This was the confirmed fix for jacoo and #10101/#41358, but not for our state.

### F2. Check the device binding state (diagnostic)
Source: #13504, jacoo README.
```powershell
Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Services\vhdmp' -Recurse
Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\{8e7bd593-6e6c-4c52-86a6-77175494dd8e}\MsVhdHba' -Recurse
Get-PnpDevice | Where-Object { $_.InstanceId -like '*8e7bd593*' -or $_.InstanceId -like '*VDRVROOT*' }
pnputil /enum-devices /deviceid "{8e7bd593-6e6c-4c52-86a6-77175494dd8e}\MsVhdHba"
```
Expected on a healthy machine (#13504): instance key with `ParentIdPrefix` (example `2&1f4adffe&0`) and
`Device Parameters\StorPort\AdapterGuid`; `Services\vhdmp\Enum` present. Here: all absent. (#13504 showed that manually
importing a healthy `Enum\{GUID}` export did NOT help.)

### F3. SFC + DISM — **NOT tried here**, one confirmed success in #40167
Source: WSL #40167 (SFC repair fixed the same error on an AtlasOS-debloated machine); generic advice in MS Q&A 3848541;
jacoo and #13504 report no corruption on their machines.
```powershell
sfc /scannow
DISM /Online /Cleanup-Image /RestoreHealth
```
Cost: SFC ~5–15 min, DISM a few minutes (may need Windows Update access). No reboot strictly required by the tools, but
reboot after. Probability low here (the jacoo and #13504 machines were clean), but it is the only confirmed software-repair
fix besides the in-place upgrade, and it has not been run yet.

### F4. Re-stage / install the inbox vhdmp driver package — **NOT tried here**
Source: MS Learn PnPUtil docs (`pnputil`, `pnputil-command-syntax`).
```powershell
pnputil /enum-drivers
pnputil /add-driver C:\Windows\INF\vhdmp.inf /install
pnputil /scan-devices
```
Syntax (verbatim from MS Learn): `pnputil /add-driver <filename.inf | *.inf> [/subdirs] [/install] [/reboot]`.
Notes: `pnputil /enum-drivers` enumerates OEM/3rd-party driver packages only, so the inbox `vhdmp.inf` will not appear
there. `/install` installs/updates the driver on matching present devices — none exists here right now, so the expected
effect is staging only (until a child devnode exists); it is still a harmless, documented re-stage attempt.

### F5. Regenerate `vhdmp.PNF` via `setupapi` — jacoo says it does nothing
Source: jacoo README.
```powershell
rundll32 setupapi.dll,InstallHinfSection DefaultInstall 132 C:\Windows\INF\vhdmp.inf
```
Note: local `C:\Windows\INF\vhdmp.inf` has **no `[DefaultInstall]` section** (only `[vhdmp_inst]` / `[vhdmp_inst.Services]`),
so this cannot install anything; jacoo reports it re-created `vhdmp.PNF` and changed nothing. Very low value.

### F6. FsDepends `Start = 0` + reboot — Microsoft KB 2013544 — **NOT tried** (low priority, see R3)
Source: `https://learn.microsoft.com/en-us/troubleshoot/windows-server/virtualization/fail-to-manage-vhd-file`
```powershell
reg add "HKLM\SYSTEM\CurrentControlSet\Services\FsDepends" /v Start /t REG_DWORD /d 0 /f
# restart Windows; to revert:
# reg add "HKLM\SYSTEM\CurrentControlSet\Services\FsDepends" /v Start /t REG_DWORD /d 3 /f
```
The KB's scenario is VMMS/Hyper-V event logs (Hyper-V-VMMS 14098/15062, VHDMP event ID 3, status 0xC0000061) with a
FsDepends.sys / VHDMP.sys timing issue; resolution is exactly this registry change + restart. Local FsDepends is already
loaded as an image, so the expected payoff is low, but it is reversible and Microsoft-documented for the identical error text.

### F7. In-place repair / upgrade — the only confirmed fix in the closest bug (#13504) — **NOT tried**
Source: WSL #13504 (in-place upgrade fixed a Code-19 VHD Loopback Controller); Microsoft Support
"Fix issues by reinstalling the current version of Windows".
- Settings > System > Recovery > **Fix problems using Windows Update** > **Reinstall now** — "Reinstalls the same version of
  Windows already on your PC, repairs system files and components, preserves apps, files and settings"; needs power + internet.
  (The Windows release-health 25H2 page also recommends this option for the KB5135566 0x800f081f update-install failure.)
- Or mount the Windows 11 25H2 ISO and run `setup.exe` -> Keep personal files and apps (full in-place upgrade).
Cost: 30–60 min. Caveat: jacoo reports the fault survived feature updates 23H2->24H2->25H2, but that is a different
operation from a repair install of the same build; no guarantee either way. #13504's device was present-but-Code-19, ours is
absent — still the closest precedent.

### F8. Device-side reinstall ideas — NOT supported by any source found (speculative; treat with caution)
- `pnputil /remove-device "ROOT\VDRVROOT\0000"` then `pnputil /scan-devices` (equivalent of Device Manager "Uninstall
  device" + "Scan for hardware changes" for the root-enumerated enumerator). No web source ties this fix to 0xC03A0014; in
  #13504 the analogous uninstall/rescan of the Loopback Controller did not help. Risk: the boot bus extender is removed and
  must be re-created by the scan (vdrvroot.inf matches `Root\VDRVROOT`); a reboot may be required. **Not recommended without
  a fallback plan.**
- Device Manager > Storage controllers > "Microsoft VHD Loopback Controller" / "Microsoft Virtual Disk Provider" > uninstall
  + rescan (MS Q&A 3848541 generic answer). Moot here: the device does not exist in Device Manager.

### F9. WSL MSI repair — NOT applicable (for reference only)
Source: WSL #40762 (dup #40488, fixed by PR #40625): WSL 2.7.8 MSI upgrade missing `system.vhd`/`modules.vhd` ->
`ERROR_FILE_NOT_FOUND`. Workaround there: Settings > Apps > WSL > Modify/Repair (`msiexec /fa {product-code}`) or reboot.
Our error is different and WSL is 3.0.5.0 with `system.vhd` present.

### F10. Generic MS Q&A suggestions seen repeatedly (low value)
Restart Virtual Disk service (`sc start vds` / `net start vds` — `vds` is Manual; already started once without effect),
`chkdsk`, "check Hyper-V/Virtual Machine Platform features are enabled" (done — only VirtualMachinePlatform + WSL are
needed for WSL2 and both are Enabled), Event Viewer. No confirmed resolution in those threads.

---

## 4. (c) Already tried — do NOT repeat these

| Attempt | Result | Evidence file |
|---|---|---|
| Enable PnP devices (VDRVROOT, CompositeBus, UMBus, NdisVirtualBus, etc.) | Devices enabled; VDRVROOT = OK / ProblemCode 0 / ConfigFlags 0; children still empty | `admin_diag4.txt`, `admin_enable_vdrv3.txt` |
| `pnputil /scan-devices` | no change | `admin_enable_vdrv3.txt` |
| `pnputil /restart-device ROOT\vdrvroot\0000` | "Device restarted successfully"; vdrvroot OK; no children; no vhdmp Enum | `admin_enable_vdrv3.txt` |
| `sc start vhdmp` | 1056 "already running"; service RUNNING | `admin_diag4.txt`, `admin_enable_vdrv3.txt` |
| IOCTL trigger on `\\.\GLOBAL\VDRVROOT`: `0x2D592C` (device-id 1..4) | CreateFile OK; DeviceIoControl -> Win32 err 1056 (0x420), returned 0, 0.00 s | `admin_trigger_vdrv2.txt` |
| IOCTL `0x2D56CC` on `\\.\GLOBAL\VDRVROOT`; `notify(1)`; query variants (dev 1–4, ver 2/3) | 0x2D56CC ok=0 err=0 in 14 ms with 96-byte zero buffer; notify(1) ok; queries err 1056; no state change; WPP trace (etl) empty of vdrvroot events | `admin_vdrv_ioctl.txt`, `vdrvroot_probe.txt`, `admin_wpp.txt` |
| Start `DeviceInstall` + `DsmSvc`; start `vds`; start `FsDepends` (`fltmc load`, `sc start`, `NtLoadDriver`) | DeviceInstall/DsmSvc Running; `vds` started; FsDepends: 0x80070420 / 1056 / 0xC000019D (image already loaded) | `admin_trigger_vdrv2.txt`, `admin_fix_wsl.txt`, `admin_fsdeps.txt`, `vs_probe_load_plain.txt` |
| DISM enable `VirtualMachinePlatform` + `Microsoft-Windows-Subsystem-Linux`; `bcdedit /set hypervisorlaunchtype Auto` | Features Enabled (now RestartNeeded False); hypervisorlaunchtype Auto | `admin_fix_wsl.txt`, `bcd_set.txt`, `04_wsl_state.md` |
| Reboot (2026-12-20 02:28:59) and retry WSL2 import | Still `Wsl/Service/RegisterDistro/ERROR_VIRTDISK_PROVIDER_NOT_FOUND` on `E:\wsl\Ubuntu2204\ext4.vhdx`; nothing left behind | `04_wsl_state.md` |
| WSL1 fallback (`wsl --import wsl1probe ... --version 1`) | Works (Ubuntu 22.04.5, 53 s); TWRP build runs there | `NEXT_STEPS.md`, `04_wsl_state.md` |

**Not yet tried** (inferred from the workspace files): `sfc /scannow`, `DISM /RestoreHealth`, `pnputil /add-driver`,
`rundll32 setupapi ... DefaultInstall`, FsDepends `Start=0`, in-place repair/upgrade, remove-device/rescan. No workspace
file mentions any of these having been executed (grep over `vsmart\*.{txt,ps1,md,py}`).

---

## 5. (d) Asked-about items

### 5.1 Registry `EnableVhdopDriver`

- **Web**: zero hits. DDG returns nothing for `"EnableVhdopDriver"`; GitHub code search finds it only inside string dumps
  of `vdrvroot.sys` (`WinDLLsExports` `vdrvroot.sys.strings`, Win10/11 builds 17763–25197), alongside `{GUID}\MsVhdHba`,
  `{GUID}\MsVhdHba2`, `MsCompatibleVhdHba2`. No documentation, no forum thread, no mention in any INF.
- **Local binary (vdrvroot.sys 10.0.26100.1591, 124,216 B)**: UTF-16 string `EnableVhdopDriver` at file offset 0x4400
  (= RVA 0x4400, VA 0x1c0004400, image base 0x1c000000), sitting between `\Registry\Machine\System\CurrentControlSet\Services\FsDepends`
  (0x42B0), `MsCompatibleVhdHba2` (0x44A0), `MsVhdHba2` (0x4520), `VHD Bus 1` (0x4588), `%02d` (0x45A0),
  `Microsoft_VHD_ISO_VHBA_%02d` (0x45B0).
- **Disassembly** (llvm-objdump, function at VA 0x1c0008008; IAT resolved from ntoskrnl import table):
  - `0x1c0008049`: `call IoOpenDriverRegistryKey` (rcx = DriverObject, edx = 0 = `DriverRegKeyParameters`,
    r8d = 0x20019 = KEY_READ, r9d = 0, 5th arg on stack = &hKey). Per the WDK page, `DriverRegKeyParameters` is the
    driver's `Parameters` key (provisioned with `HKR` + subkey `Parameters`), i.e.
    `HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot\Parameters`.
  - `0x1c0008059`–`0x1c0008064`: `RtlInitUnicodeString(&us, L"EnableVhdopDriver")`.
  - `0x1c0008091`: `ZwQueryValueKey(hKey, &us, KeyValuePartialInformation (=2), buf, 0x10, &len)`.
  - `0x1c00080a1`–`0x1c00080b1`: requires resultLen == 0x10, `Type == 4` (REG_DWORD), `DataLength == 4`; takes the DWORD.
  - `0x1c00080ca`–`0x1c00080cc`: `setne byte ptr [0x1c00051a4]` -> global boolean `g_EnableVhdopDriver = (value != 0)`.
  - `0x1c000932a`: the flag is compared against 0 and gates one extra validation branch (returning `0xC000000D`
    STATUS_INVALID_PARAMETER for malformed requests when the flag is set).
  - `0x1c00089f6`–`0x1c0008a85`: bus-name selection by bus index (`edi`): index 1 -> `MsCompatibleVhdHba` / `MsVhdHba` /
    "VHD Bus 0"; index 2 -> `MsCompatibleVhdHba2` / `MsVhdHba2` / "VHD Bus 1"; anything else -> `0xC000000D`.
    Description format `Microsoft_VHD_ISO_VHBA_%02d` (0x1c0008cf6).
  - `0x1c00099a0`–`0x1c00099bd`: the same driver does `RtlInitUnicodeString("\Registry\Machine\System\CurrentControlSet\Services\FsDepends")`
    + `ZwLoadDriver` (shows the FsDepends dependency is real).
- **Interpretation**: undocumented opt-in feature flag for a **second** VHD/ISO VHBA bus ("VHD Bus 1", `MsVhdHba2`,
  `Microsoft_VHD_ISO_VHBA_%02d`). Default = absent -> off. The primary bus (`MsVhdHba`, "VHD Bus 0") does not depend on it.
  Local check: `HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot\Parameters` exists but holds only a `Wdf` subkey; no
  `EnableVhdopDriver` value. **Setting it is not a fix** for the missing primary child. (Could in theory be tried as a
  probe — `REG_DWORD 1` + device restart — to see whether the driver's child-creation code path works at all for bus 1;
  not documented, not verified, not recommended as a remedy.)

### 5.2 `vhdmp.inf` reinstall via `pnputil /add-driver`

MS Learn syntax (`pnputil-command-syntax`, checked in full):
```
pnputil /add-driver <filename.inf | *.inf> [/subdirs] [/install] [/reboot]
pnputil /delete-driver <oem#.inf> [/uninstall] [/force] [/reboot]
pnputil /enum-drivers [/class <name|GUID>] [/files]
pnputil /enum-devices [/connected | /disconnected] [/deviceid <id>] [/class ...] [/bus ...] [/relations] [/services] [/stack] [/drivers] [/interfaces] [/properties] [/resources]
pnputil /restart-device <instance ID>
pnputil /remove-device [<instance ID> | /deviceid <device ID>] [/class ...] [/bus ...] [/subtree] [/reboot] [/force]
pnputil /scan-devices [/instanceid <instance ID>] [/async]
pnputil /enable-device <instance ID> | /disable-device <instance ID>
```
Relevant command here: `pnputil /add-driver C:\Windows\INF\vhdmp.inf /install`. Notes: `vhdmp.inf` is an inbox INF, so
`pnputil /enum-drivers` (OEM packages only) will not show it; `/install` acts on matching present devices; none exists here.
Not tried (see F4).

### 5.3 Driver store corruption

- Local evidence shows an **intact, consistent** package: `DriverStore\FileRepository\vhdmp.inf_amd64_b8aaefd6be99c41d`
  (vhdmp.inf 3,388 B + vhdmp.sys 1,072,504 B, 2026-11-20 15:42), 3 hardlinks to `System32\drivers\vhdmp.sys` and
  WinSxS `amd64_dual_vhdmp.inf_31bf3856ad364e35_10.0.26100.10068_none_d71c597fa6ecb3de`; identical SHA256
  `e5920533554cd5d631fbbb7cf88e1e0290387e8501759d0cf8a5d2d6781b7556`. `setupapi.dev.log` shows the normal "higher version
  reflected" replacement of `vhdmp.inf_amd64_fa1eced90c759b09`; the "Unstage Driver Package ...fa1eced..." line is routine
  cleanup of the superseded package, not corruption.
- Note: the PE FileVersion resource of vhdmp.sys reads 10.0.26100.8875 while DriverVer / WinSxS / DriverStore name say
  10.0.26100.10068 — resource metadata quirk, not a hash mismatch.
- No web source was found that reports driver-store corruption as the cause of 0xC03A0014. The closest checks are #13504's
  `Get-AuthenticodeSignature C:\Windows\System32\drivers\vhdmp.sys` -> Valid, `sfc /scannow` -> no violations, and
  `Services\vhdmp` export "nothing abnormal". Repair tools if ever needed: `DISM /Online /Cleanup-Image /RestoreHealth`
  (repairs component store, payload from WinSxS), `pnputil /add-driver ... /install`, or the in-place upgrade.

### 5.4 DISM / SFC

- `sfc /scannow` then `DISM /Online /Cleanup-Image /RestoreHealth`: recommended as an untried step here (F3).
- Evidence for: WSL #40167 — SFC "found and repaired corrupted system files", after which WSL2 Ubuntu installed fine (machine
  was an AtlasOS-debloated install).
- Evidence against: jacoo README — DISM/SFC reported no corruption and did not fix the fault; #13504 — `sfc /scannow` no
  violations and the fix was the in-place upgrade; MS Q&A 3848541 generally suggests DISM restorehealth but the thread has no
  confirmed resolution.
- Verdict: cheap to rule out (SFC), low probability of being the cause; runs before any heavy repair.

---

## 6. URLs fetched in full (or via API with full body/comments)

Web pages (scrapling `make_request` / `ddg-search fetch_content`):

1. https://github.com/jacoo030407-ops/vhdx-provider-not-found-fix
2. https://learn.microsoft.com/en-us/answers/questions/3848541/wsl-error-0xc03a0014-virtual-disk-support-provider
3. https://learn.microsoft.com/en-us/answers/questions/2080552/error-0xc03a0014-a-virtual-disk-support-provider-f
4. https://learn.microsoft.com/en-us/answers/questions/1343644/sandbox-issue-error-0xc03a0014-a-virtual-disk-supp
5. https://learn.microsoft.com/en-us/answers/questions/1526581/cannot-create-virtual-machine-error-0xc03a0014
6. https://learn.microsoft.com/en-us/answers/questions/3270380/lsi-embedded-megaraid-has-stopped-working
7. https://learn.microsoft.com/en-us/troubleshoot/windows-server/virtualization/fail-to-manage-vhd-file (KB 2013544)
8. https://learn.microsoft.com/en-us/windows/release-health/status-windows-11-25h2
9. https://support.microsoft.com/en-us/servicing/os/windows-11/2026/12/kb5135566-windows-11-24h2-25h2-26h2-security-update
10. https://support.microsoft.com/en-us/servicing/os/windows-11/2026/12/kb5143899-windows-11-24h2-25h2-26h2-update
11. https://support.microsoft.com/en-us/windows/deployment/install-upgrade/fix-issues-by-reinstalling-the-current-version-of-windows
12. https://learn.microsoft.com/en-us/windows-hardware/drivers/devtest/pnputil
13. https://learn.microsoft.com/en-us/windows-hardware/drivers/devtest/pnputil-command-syntax
14. https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/wdm/nf-wdm-ioopendriverregistrykey
15. https://learn.microsoft.com/en-us/previous-versions/windows/desktop/legacy/dd323654(v=vs.85) (About VHD)
16. https://raw.githubusercontent.com/Numanhacks/LiberNT-HP/hp-laptop/drivers/storage/vdrvroot/vdrvroot.inf (third-party INF copy, confirms Start 0 / VirtualDriveSupport VHD=1)
17. https://drivers.eu/DeviceId/%7B8e7bd593-6e6c-4c52-86a6-77175494dd8e%7D%5CMsVhdHba (HWID listing, no fixes)

GitHub issues via `gh api` (body + comments):

18. https://github.com/microsoft/WSL/issues/12194
19. https://github.com/microsoft/WSL/issues/10101
20. https://github.com/microsoft/WSL/issues/41358
21. https://github.com/microsoft/WSL/issues/13504
22. https://github.com/microsoft/WSL/issues/40762
23. https://github.com/microsoft/WSL/issues/40167 (plus comments — the AtlasOS/SFC case)
24. https://github.com/microsoft/WSL/issues/12521 (plus comments — closed stale, no resolution)
25. https://github.com/anthropics/claude-code/issues/46389 (body excerpt — same fault on Win11 ARM64)

GitHub code search hits (source files / string dumps, not fetched as pages):
`LiberNT/LiberNT` `drivers/storage/vdrvroot/vdrvroot.c` & `vdrvroot.inf` (clean-room reimplementation; child HWID/compat ID/
"VHD Bus 0" naming confirmed), `WinDLLsExports` `vdrvroot.sys.strings` (contains `EnableVhdopDriver`, `{GUID}\MsVhdHba`,
`{GUID}\MsVhdHba2`), `repnz/etw-providers-docs` `Microsoft-Windows-VIRTDISK.xml` (`VirtualStorageTypeMap` is the ETW valueMap
for the VIRTUAL_STORAGE_TYPE DeviceId enum), `WinDLLsExports` `virtdisk.dll.strings` (`VirtualStorageTypeMap`).

Fetch failures (skipped; noted for honesty): `analysepc.malekal.com` (403 then 503), `serverfault.com/questions/264413` (403),
`grep.app` (429), `html.duckduckgo.com` (bot challenge 202), `bing.com` (junk/unrelated), `google.com` (empty), `mojeek.com`
(JS challenge), `old.reddit.com` (403), `searchcode.com` API (404), `blog.csdn.net/m0_52329284/article/details/147005298`
(HTTP 521 this session; snippet only), `blog.csdn.net` 158747005 / 159022081 (snippets only). A 2008-era serverfault thread
about Hyper-V on Windows Server 2008 R2 was visible via snippet only (not relevant to Win11 PnP state).

---

## 7. Search log

DuckDuckGo (`mcp__ddg-search__search`) queries run in this final batch:

- `"Fix problems using Windows Update" "Reinstall now" Settings System Recovery support.microsoft.com`
- `Ошибка провайдер поддержки виртуальных дисков diskpart 0xC03A0014`
- `WSL не установлена после обновления Windows ошибка 0xc03a0014 виртуальный диск`
- `"VirtualStorageTypeMap" virtdisk VHDX provider missing registry` (0 results)
- `STATUS_VHD_MISSING_DISK_VIRTUAL_STORAGE_TYPE 0xC03A0014 VirtualStorageType DeviceId VHDX provider registry`

Run earlier in the same session (from this task's search plan; results were used above): the requested English queries
`ERROR_VIRTDISK_PROVIDER_NOT_FOUND Windows 11 fix`, `diskpart 'virtual disk support provider for the specified file was not
found' fix`, `MsVhdHba missing device manager`, `vhdmp service not starting virtual disk provider`, `WSL2 wsl --import
ERROR_VIRTDISK_PROVIDER_NOT_FOUND after Windows update`, `debloat script disabled VDRVROOT Microsoft Virtual Drive
Enumerator`, `Windows 11 25H2 KB update VHD vhdmp broken December 2026`, plus narrow lookups (`"EnableVhdopDriver"`,
`"MsVhdHba"`, `VHD Loopback Controller Code 19`, `MsCompatibleVhdHba`, `VHDOP`, `vdrvroot GLOBAL\VDRVROOT 2D592C`) that
returned zero results — which is why the EnableVhdopDriver analysis in 5.1 is from the local binary only.

---

## 8. Limits / open questions

- No system changes were permitted, so none of the untried fixes were tested and `EnableVhdopDriver` semantics could not be
  confirmed experimentally (disassembly + WDK doc only).
- No public report matches our exact combination (vdrvroot OK, child key absent, vhdmp RUNNING without devnode):
  jacoo = disabled device (fixed by enable), #13504 = device present with Code 19 (fixed by in-place upgrade),
  #40167 = vhdmp stopped + SFC repair (fixed by SFC), #41358 = device disabled (fixed by enable).
- The jacoo write-up is a single-reporter README, not a Microsoft source; treat as a strong hint, not proof.
- Whether the `LoadOrderGroup=SCSI miniport` demand-start vhdmp can bind without the child key is settled by PnP rules
  (no devnode -> no start IRP), not by a web source; the missing `Services\vhdmp\Enum` is consistent with that.
- After the reboot the pending-reboot flags are clear, so "reboot once more and retry" is NOT an outstanding step.
