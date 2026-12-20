# 27 — History investigation: who disabled the ROOT devices, and what else is altered

Read-only forensics, 2026-12-20 ~03:45 (host `DESKTOP-3S2KROU`, Win11 IoT Enterprise 25H2 26200.10075, last boot 2026-12-20 02:28:59, no reboot since the 02:37–02:41 re-enable).

## TL;DR

- **The four devices were not disabled by a recent optimizer run.** They were already disabled in the *previous* Windows 10 installation and the state was carried across the **in-place upgrade to Windows 11 on 2026-09-13** (source OS 10.0.19042 → target 10.0.26055; now 26200.10075). `C:\Windows\INF\setupapi.upgrade.log` literally logs `Disabled device '...' state preserved.` for `ROOT\CompositeBus\0000`, `ROOT\vdrvroot\0000`, `ROOT\UMBUS\0000`, `ROOT\NdisVirtualBus\0000`, `ROOT\NET\0004`, and the VMware adapters were migrated with their disabled state.
- **No active mechanism re-disables anything.** No optimizer scheduled task, service, Run key, startup item or script exists; PSReadLine history has no device-disable command. Nothing will flip `ConfigFlags` back at boot.
- **Same tweak set, three other devices are still disabled today:** `ROOT\VMWARE\0000` (VMnet1), `ROOT\VMWARE\0001` (VMnet8), `ROOT\NET\0004` (ZeroTier Virtual Port) — all `ConfigFlags=1`.
- `vdrvroot` has `Start=0` (boot) but `StartOverride\0=3` → `sc qc vdrvroot` reports DEMAND_START. The same override exists on ~58 boot-start storage/bus drivers (storahci, stornvme, isapnp, atapi, pciide, vmbus, vpci, …). It is a system-wide pattern (and the ggOS tweak file explicitly sets `vdrvroot Start=3`). It does not block loading: driver `vdrvroot` is RUNNING now.
- **Reboot:** not required for the 4 devices to work (they are already `OK` / `CM_PROB_NONE` and their drivers are Running after the earlier `restart-device`). A reboot is the clean end-to-end confirmation that the fix survives boot; nothing on the system re-applies the disabled state.

## 1. Current state of the four re-enabled devices (verified 03:49)

All four: `ConfigFlags = 0`, `Capabilities = 0`, `Problem = none`, `Get-PnpDevice` → `Status=OK`, `Problem=CM_PROB_NONE`; drivers all RUNNING.

| Instance | Service | Driver | DeviceDesc |
|---|---|---|---|
| `ROOT\VDRVROOT\0000` | `vdrvroot` | `{4d36e97d-…}\0048` | Microsoft Virtual Drive Enumerator |
| `ROOT\COMPOSITEBUS\0000` | `CompositeBus` | `{4d36e97d-…}\0001` | Composite Bus Enumerator |
| `ROOT\UMBUS\0000` | `umbus` | `{4d36e97d-…}\0002` | UMBus Root Bus Enumerator |
| `ROOT\NDISVIRTUALBUS\0000` | `NdisVirtualBus` | `{4d36e97d-…}\0003` | NDIS Virtual Network Adapter Enumerator |

`sc query`: `vdrvroot`, `vhdmp`, `CompositeBus`, `umbus`, `NdisVirtualBus` → `STATE : 4 RUNNING`.
`HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot\Enum\0 = ROOT\vdrvroot\0000` intact. No `Problem` value is persisted in the Enum keys (by design; problem code is live PnP state).

## 2. Who disabled them — evidence chain

### 2.1 The upgrade migration log (decisive)

`C:\Windows\INF\setupapi.upgrade.log` (header: `OS Version = 10.0.19042` old OS, `Source OS Version = 10.0.19042`, `Target OS Version = 10.0.26055`, sessions 2026/09/13 10:15–20:11):

- line 10037–10054: `Device ROOT\NET\0004` (ZeroTier Virtual Port) — `Problem Code: CM_PROB_DISABLED (22)` … `Disabled device 'ROOT\NET\0004' state preserved.`
- line 10320–10339: `Device ROOT\CompositeBus\0000` — `CM_PROB_DISABLED (22)` … `Disabled device 'ROOT\CompositeBus\0000' state preserved.`
- line 10344–10363: `Device ROOT\vdrvroot\0000` — `CM_PROB_DISABLED (22)` … `Disabled device 'ROOT\vdrvroot\0000' state preserved.`
- line 10756–10775: `Device ROOT\UMBUS\0000` — `Disabled device 'ROOT\UMBUS\0000' state preserved.`
- line 12389–12408: `Device ROOT\NdisVirtualBus\0000` — `CM_PROB_DISABLED (22)` … `Disabled device 'ROOT\NdisVirtualBus\0000' state preserved.`
- line 10124–10161: `ROOT\VMWARE\0000` / `ROOT\VMWARE\0001` migrated as root devices (their Enum keys carry `Migrated = 1`, `ConfigFlags = 1`; they were disabled in the old OS too — see 2.2).

Upgrade log strings confirm the simulator: the same day (2026-09-13 10:23) the old OS ran DDU (`c:\users\ignat\downloads\[guru3d]-ddu\ddu v18.1.5.7\display driver uninstaller.exe`), so this was a genuine in-place upgrade of a long-lived Windows 10 install, not a clean install.

### 2.2 Install-day third-party snapshot (independent corroboration)

`C:\Users\Ignat\Downloads\SDIO_2.0.4.887\logs\2026_09_13__23_59_01__DESKTOP-3S2KROU_log.txt` (Snappy Driver Installer Origin inventory, run 2026-09-13 23:59, ~3.5 h after OS install finished at 20:30) already lists **8 devices as `Status: Device is disabled`, `ConfigFlags: 1`**:

1. Famatech Radmin VPN Ethernet Adapter (`ROOT\NET\0002` at the time)
2. ZeroTier Virtual Port (`ROOT\NET\0004`)
3. VMware Virtual Ethernet Adapter for VMnet1 (`ROOT\VMWARE\0000`)
4. VMware Virtual Ethernet Adapter for VMnet8 (`ROOT\VMWARE\0001`)
5. Composite Bus Enumerator (`ROOT\CompositeBus\0000`)
6. Microsoft Virtual Drive Enumerator (`ROOT\vdrvroot\0000`)
7. UMBus Root Bus Enumerator (`ROOT\UMBUS\0000`)
8. NDIS Virtual Network Adapter Enumerator (`ROOT\NdisVirtualBus\0000`)

(64 "Device is disabled" blocks = 8 devices × 8 passes.) The rotated `C:\Windows\INF\setupapi.dev.20261030_063403.log` (starts 2026-09-13 23:35 boot session) shows the same set with `problem. Code = 22` from 2026-09-15 11:34 onward, including `ROOT\NET\0002` (Radmin) and `ROOT\NET\0004` (ZeroTier).

### 2.3 Where the disable came from — the old Windows 10 install

- The old OS carried pre-existing tweak tooling, all with timestamps long before the 2026-09-13 OS InstallDate (2026-09-13 20:30:25) — i.e. migrated along in the upgrade:
  - `C:\Program Files\GGOS` — ggOS custom-Windows support files (`github.com/getggos`), created **2022-05-02**; README: "Experience Windows 10 with hundreds of latency, performance, privacy, and quality of life tweaks."
  - `C:\Program Files\Windows Optimization` — created **2022-05-04**; a portable toolkit: **DevManView** (NirSoft device manager, can disable/enable devices), **Serviwin** (NirSoft services), Autoruns, Dism++, NSudo, DDU, NVCleanstall, MSI Mode Utility, etc.
  - VMware Workstation 17.5.0 (InstallDate 2024-08-05), ZeroTier One (InstallDate 2026-04-04), Radmin VPN folder created 2025-10-14 — all predate the 2026-09-13 OS install; migrated.
- `C:\Program Files\GGOS\Troubleshooting\Drivers and Services\default-ggos-drivers-and-services.reg` (the ggOS tweak/restore file, 446 services) differs from `default-windows-drivers-and-services.reg` in 46 services; notably **`vdrvroot`: Windows default `Start=0`, ggOS `Start=3`** (vhdmp stays 3 in both). Other ggOS tweaks in that file: LanmanServer/LanmanWorkstation, Spooler, Themes, BITS, ShellHWDetection, rdyboost, KSecPkg, NetBT, etc.
- So the disable set (Virtual Drive Enumerator + Composite Bus + UMBus + NDIS Virtual Bus + the virtual NICs: VMnet1/8, ZeroTier, Radmin VPN) matches the tweak-image profile: "disable virtual drive/bus/network devices" in the pre-upgrade Windows 10 install. **The exact binary that flipped `ConfigFlags=1` is not logged anywhere** (no setupapi "Disable Device" section; `Microsoft-Windows-Kernel-PnP/Configuration` log only starts 2026-09-13 21:27 after the new OS booted, and contains no events for these instances). Most likely candidate tooling: DevManView / Device Manager / a tweak script in the old OS; cannot be attributed more precisely from available logs.

### 2.4 No active re-disabler on the machine (checked)

- **Scheduled tasks:** no debloat/optimizer/tweak task. Non-Microsoft tasks: `CreateExplorerShellUnelevatedTask`, `FanControl`, `Intelligent StandbyList Cleaner`, `litellm-tokenrouter`, `LittleBigMouse` (disabled), `MSIAfterburner`, `NVIDIA App SelfUpdate`, `Nvidia SDK Manager Update Task`, `RTSS`, `StartAllBack Update`, `Throne AutoRun`, `ThrottleStop`, `ZoomUpdateTaskUser`, `RunPlatformExperienceHelper_*`, Firefox Default Browser Agent. No task actions referencing scripts/device disabling.
- **Services:** no optimizer service. Non-Windows services: chromoting, edgeupdate/m, Everything, FvSvc, GameInputRedistService, LibreOfficeMaintenance, NvContainerLocalSystem, OverwolfUpdater, PlutonQcService, PrintScanBrokerService, ProtonVPN (disabled), Rockstar, RtkAudioUniversalService, RustDesk, RvControlSvc, spacedeskService, ss_conn_service(2) (disabled), VBoxSDS, VMAuthd/VMUSBArb/VmwareAutostart, VS*, WMPNetworkSvc, WSLService, ZeroTierOneService (Disabled), plus protected OS services shown as "Unknown".
- **Autostart:** HKCU Run: IDMan, dev.vencord.vesktop, RobloxPlayerBeta, Discord. HKLM Run: Everything. WOW6432Node Run: RadminVPN. Startup folders: `SleepOnLan.lnk`, `RustDesk Tray.lnk`. RunOnce / Policies\Explorer\Run: empty. Chocolatey libs: only git/make/ninja/nodejs/chocolatey.
- **PSReadLine history** (`…\PSReadLine\ConsoleHost_history.txt`, 11 KB, last write 2026-12-16): no device/optimizer commands (one hit `pi-cache-optimizer` is an npm package).
- **Installed programs:** nothing named optimizer/debloat/tweaker (only "AAF Optimus" audio driver matched the keyword filter). No O&O ShutUp, Winaero, Privacy.sexy, Atlas, ReviOS, NTLite, WinUtil.
- `C:\Users\Ignat\Downloads\wu-fix-backup-20260913-205606\` (Sep 13–14) is Defender/Windows-Update policy surgery ("defkill" scripts); grep shows it only touches SecurityHealthService/Sense/wuauserv/UsoSvc — no PnP/device/Enum writes.
- Device-install restrictions keys are absent; `DeviceInstall` service Manual/Stopped (normal), `PlugPlay` Running.

## 3. `vdrvroot` Start / StartOverride

- `HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot`: `Start=0`, `Type=1`, `Group=Boot Bus Extender`, `Tag=4`, `ImagePath=System32\drivers\vdrvroot.sys`; subkey `StartOverride\0 = 3`.
- `sc qc vdrvroot` → `START_TYPE : 3 DEMAND_START` (SCM honours the override). `driverquery` shows StartMode Manual, State Running.
- The same `StartOverride\0 = 3` exists on 58 boot-start drivers: 3ware, ADP80XX, amdsata, amdsbs, amdxata, AppleSSD, arcsas, atapi, b06bdrv, bttflt, cht4iscsi, ebdrv, ebdrv0, EhStorTcgDrv, GenPass, HpSAMD, iaStorAVC, iaStorV, intelide, isapnp, ItSas35i, LSI_SAS/2i/3i, megasas2i/35i, megasr, mpi3drvi, mvumis, nvdimm, nvraid, nvstor, pciide, pcmcia, percsas2i/3i, pmem, pvscsi, sbp2port, scmbus, SiSRaid2/4, SmartSAMD, stexstor, storahci, storflt, stornvme, storufs, storvsc, **vdrvroot**, vmbus, vpci, vsmraid, VSTXRAID.
- So it is a machine-wide pattern (servicing/upgrade or tweak inherited), not a vdrvroot-specific brake. It matches the ggOS tweak file's explicit intent (`vdrvroot Start=3`). It does not prevent the driver from loading: `vdrvroot` is RUNNING and its device is OK. (vhdmp: `Start=3`, no StartOverride, RUNNING.)

## 4. What else is altered / still broken

1. **Still-disabled devices (same inherited tweak set, untouched by our script):**
   - `ROOT\VMWARE\0000` VMware VMnet1 — `ConfigFlags=1`, `Migrated=1`, CM_PROB_DISABLED
   - `ROOT\VMWARE\0001` VMware VMnet8 — `ConfigFlags=1`, `Migrated=1`, CM_PROB_DISABLED
   - `ROOT\NET\0004` ZeroTier Virtual Port — `ConfigFlags=1`, `Migrated=1`, CM_PROB_DISABLED; `ZeroTierOneService` is also Disabled
   - (Radmin VPN was reinstalled 2026-11-15; its current adapter `ROOT\NET\0000` is OK.)
   - No other device currently has non-zero `ConfigFlags` (full Enum scan) or CM_PROB_DISABLED.
2. **ggOS-style OS surgery still in effect** (from the pre-upgrade OS / image):
   - Service keys **absent**: `WinDefend`, `WdNisSvc`, `Sense`, `SecurityHealthService`, `wscsvc`, `DiagTrack`.
   - Policy `HKLM\SOFTWARE\Policies\Microsoft\Windows Defender`: `DisableAntiSpyware=1`, `PUAProtection=0`, `DisableLocalAdminMerge=1`.
   - `HKLM\SOFTWARE\Policies\Microsoft\Windows\DriverSearching`: `DontSearchWindowsUpdate=1`, `DontPromptForWindowsUpdate=1`.
   - `wuauserv` Start=3 (demand), `WaaSMedicSvc` Start=3.
3. **Servicing store damage:** Setup event log 2026-12-19 21:26–21:40: KB5043080 + KB5143899 staging failed `0x800f081f`; CBS "System store corruption detection and repair": **3 instances of corruption found, 0 repaired** ("Unrepaired corruptions may lead to failures in future system servicing"). KB5137282 still installed at 2026-12-20 02:29:18 (with WSL + VirtualMachinePlatform optional features turned on at the same moment).

## 5. Windows Update / setupapi timeline (for the three events asked about)

| When | What | setupapi evidence |
|---|---|---|
| 2026-09-13 10:15–20:11 | In-place upgrade Win10 19042 → 26055; disabled state of 5 ROOT devices explicitly "preserved"; VMWARE 0000/0001 + Radmin + ZeroTier migrated disabled | `setupapi.upgrade.log` |
| 2026-09-13 23:35 → | First new-OS setup log; SDIO 23:59 shows the 8 disabled devices | `setupapi.dev.20261030_063403.log` |
| 2026-09-15 11:34 | First `problem. Code = 22` (8 devices incl. `ROOT\NET\0002` Radmin, `ROOT\NET\0004`) | rotated dev log L4266–L4292 |
| 2026-11-11 00:02–10:30 | KB5132688, KB5132061 (LCU) staged/installed; reboot 10:29; TiWorker "Enable Device Install" logs the 7 disabled devices code 22 (by now Radmin old instance gone) | `setupapi.dev.log` L21312–L21339 |
| 2026-11-20 15:04–16:47 | KB5132056, KB5132057, KB5137003 installed. Inbox **vhdmp** driver refreshed: `vhdmp.inf` 10.0.26100.10068 staged → `vhdmp.inf_amd64_b8aaefd6be99c41d` published 16:46:21, reflected, old `vhdmp.inf_amd64_fa1eced90c759b09` unregistered/deleted 16:47:08; TiWorker code-22 pass 16:47:08 & 16:47:11. **Normal LCU driver update, not the cause — the devices were already disabled 2 months earlier.** | dev log L22115, L23127, L24526, L38803, L39968, L40736–L40760 |
| 2026-12-19 → 2026-12-20 02:29 | KB5137282 installed; WSL/VirtualMachinePlatform optional features enabled 02:29:18; TiWorker code-22 pass 02:29:11/02:29:18 (still disabled then) | dev log tail; Setup log |
| 2026-12-20 02:37–02:41 | Our script clears ConfigFlags on the 4 devices + restart-device; all 4 OK | — |

Current vhdmp binaries: `C:\Windows\System32\drivers\vhdmp.sys` 1,072,504 B, 10.0.26100.10068 (2026-11-20), SHA256 `E5920533554CD5D631FBBB7CF88E1E0290387E8501759D0CF8A5D2D6781B7556`, identical to the single DriverStore copy `vhdmp.inf_amd64_b8aaefd6be99c41d` (the old `fa1eced…` dir is gone). `vhdmp` service has no `Enum` subkey (it is a kernel service, not a root-enumerated PnP device) — that is not an error.

## 6. Reboot recommendation

- Not needed to make the 4 devices usable: they are already `OK` and the 5 relevant drivers (`vdrvroot`, `vhdmp`, `CompositeBus`, `umbus`, `NdisVirtualBus`) are Running in the current boot session (boot 02:28:59; fix at 02:37–02:41).
- A reboot is the clean verification that the ConfigFlags edits stick through boot enumeration; nothing found on the box (tasks/services/run keys/startup) would re-disable them. Recommended post-boot check: `Get-PnpDevice -InstanceId ROOT\VDRVROOT\0000,… | ft Status,Problem` and `reg query HKLM\SYSTEM\CurrentControlSet\Enum\ROOT\VDRVROOT\0000 /v ConfigFlags`.
- Caveat: the `diskpart` "virtual disk support provider … not found" symptom observed earlier persisted immediately after the vdrvroot restart; that may need a reboot (fresh enumeration of VHD children) or has a separate cause — do not attribute it solely to ConfigFlags.
