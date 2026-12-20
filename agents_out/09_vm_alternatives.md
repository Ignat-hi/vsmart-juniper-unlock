# 09 — Non-WSL virtualization/container alternatives on this host

Date: 2026-12-20 (host clock ~03:38). Scope: read-only inventory; no installs, no state changes, no VM launches, no `adb`.
Host: Windows 11 IoT Enterprise, 10.0.26200.10075, 32 GB RAM (32505 MB), C: free ~84.9 GB, shell **non-elevated** (`IsAdmin=False`).

---

## TL;DR

| Candidate | Present? | State | Viable without installs/elevation? |
|---|---|---|---|
| **VMware Workstation 17.5.0** | **Yes** (ARP + `C:\Program Files (x86)\VMware\VMware Workstation`) | `vmrun.exe` works non-elevated; drivers present; existing Linux VM (`home-assistant`) last ran 2026-09-14 using native VT-x | **Best installed candidate — with one caveat:** the Windows hypervisor is now active (VirtualMachinePlatform/VBS) and **HypervisorPlatform (WHP) optional feature is Disabled**; VMware will need WHP enabled (admin + reboot) to run on top of it — not launch-tested (state change) |
| **Oracle VirtualBox 7.2.22** | **Yes** (registry + winget; `C:\Program Files\Oracle\VirtualBox`) | **Broken CLI right now**: `VBoxSDS` service fails to start (30 s timeout, error 1053); mixed 7.0.20 / 7.2.22 binaries on disk; last worked 2026-12-12 on native VT-x | **No** — needs admin repair/reinstall; same WHP caveat under active hypervisor |
| **Hyper-V (scripted VMs)** | **No** (vmms absent, Hyper-V role/module absent) | Only VM-platform pieces are enabled (`VirtualMachinePlatform=Enabled`); `Microsoft-Hyper-V-*` all Disabled; no Hyper-V PowerShell module | **No** — requires enabling Hyper-V role + management tools (admin + reboot) |
| **Docker Desktop / Docker CLI** | **No** | No binaries, no service, no winget entry; only stale installer logs in `C:\ProgramData\DockerDesktop` | **No** (and Linux containers would need WSL2/Hyper-V anyway) |
| **Podman / Vagrant / QEMU (installed)** | **No** | Not on PATH, not in winget, no install dirs | No (QEMU is being evaluated separately) |
| **WSL** | Yes: package `MicrosoftCorporationII.WindowsSubsystemForLinux` 3.0.5.0, `WslService` Running | Broken per project context (VHDX attach fails); not re-tested here | n/a |

**Most promising non-WSL route besides QEMU: VMware Workstation 17.5.0** (already installed and its CLI responds). Second: VirtualBox 7.2.22 after an admin repair and WHP enable. Neither is usable as-is *if* the active Windows hypervisor blocks VT-x and the WHP feature remains disabled — see "Hypervisor / WHP nuance" below.

---

## 1. Services and CLI inventory

Services queried (`Get-Service`):
- Present: `hns` (Running, Manual), `storvsp` (Running, Manual), `vdrvroot` (Running, Manual), `vhdmp` (Running, Manual), `vmcompute` (Stopped, Manual; Win32 exit 1077 = never started), `WslService` (Running, Automatic), `VBoxSDS` (Stopped, Manual), `VMAuthdService` (Stopped, Manual), `VMnetDHCP` (Stopped, Manual), `VMware NAT Service` (Stopped, Manual), `VMUSBArbService` (Stopped, Manual), `VmwareAutostartService` (Stopped, Manual), plus stopped `vmic*` guest-integration services (`vmicheartbeat`, `vmickvpexchange`, `vmicrdv`, `vmicshutdown`, `vmictimesync`, `vmicvmsession`, `vmicguestinterface`, `vmicvss`).
- **Absent**: `vmms` (`sc query vmms` → error 1060: not installed), `com.docker.service`, `docker`, `LxssManager`.

`where.exe docker docker.exe VBoxManage VBoxManage.exe vmrun vmrun.exe vmware vmware.exe podman podman.exe wsl wsl.exe vagrant qemu-system-x86_64`:
- Found only: `C:\Windows\System32\wsl.exe`, `C:\Program Files\WSL\wsl.exe`, `C:\Users\Ignat\AppData\Local\Microsoft\WindowsApps\wsl.exe`.
- Not found: docker, VBoxManage, vmrun, vmware, podman, vagrant, qemu-system-x86_64 (none on PATH — VirtualBox and VMware CLIs exist only at their install dirs).

`winget list` filtered (docker|vmware|virtualbox|qemu|hyper|wsl|vagrant|podman|container|virtual|oracle|windows subsystem):
- `Oracle VirtualBox 7.2.22` (`Oracle.VirtualBox`, installed 7.2.22, update 7.2.24 offered)
- `VMware Workstation` 17.5.0 (ARP entry)
- `Подсистема Windows для Linux` (`Microsoft.WSL` 3.0.5.0)
- No Docker Desktop, no Podman, no Vagrant, no QEMU. (`hyperfine`, `HyperX NGENUITY`, `VBCABLE` are unrelated name matches.)

Install-dir checks:
- MISSING: `C:\Program Files\Docker`, `C:\Program Files\Docker\Docker`, `C:\Program Files\VMware`, `C:\Program Files\qemu`, `C:\Program Files\Podman`, `C:\Program Files\vagrant`, `C:\HashiCorp`, `C:\Program Files\Red Hat`.
- EXISTS: `C:\Program Files\Oracle\VirtualBox`, `C:\Program Files (x86)\VMware` (contains `VMware Workstation`, `VMware VIX`), `C:\ProgramData\DockerDesktop` (only `install-log-admin.txt`, `install-log-admin.0.txt`; last attempt 2026-08-17 14:18, Docker Desktop Installer 4.87.0 (236836), final line `No installation found` → leftover log, no product installed).

---

## 2. VMware Workstation 17.5.0 — installed and responsive

- Location: `C:\Program Files (x86)\VMware\VMware Workstation`
- Version (PE + registry): 17.5.0 build-22583795 (`vmware.exe`, `x64\vmware-vmx.exe`, `vmrun.exe`, `vmware-vdiskmanager.exe` all 17.5.0 build-22583795; registry `ProductVersion=17.5.0.22583795`, `InstallPath64=...\x64\`).
- `vmrun.exe list` → `Total running VMs: 0` (command succeeds as non-admin; no elevation error).
- Drivers present in `C:\Windows\System32\drivers`: `vmx86.sys`, `vmnet.sys`, `vmnetadapter.sys`, `vmci.sys`, `vsock.sys`, `hcmon.sys`.
- Services are all Manual/Stopped while idle, e.g. `sc qc VMAuthdService`: `START_TYPE : 3 DEMAND_START`, `BINARY_PATH_NAME : "...\vmware-authd.exe"`, `SERVICE_START_NAME : LocalSystem`. (`vmware-authd.exe` lives at the top level, not `x64\`.)
- `Get-NetAdapter -IncludeHidden`: `VMware Network Adapter VMnet1` and `VMnet8` exist but `Status = Not Present` (driver not loaded while VMware services are stopped — expected while idle; **not** proven broken).
- Existing VM proves prior Linux use: `C:\Users\Ignat\Documents\Virtual Machines\home-assistant`
  - `home-assistant.vmx`: `guestOS = "other5xlinux-64"`, `numvcpus = "8"`, `memsize = "4096"`, `firmware = "efi"`, `virtualHW.version = "21"`, `e1000`, disk `home-assistant.vmdk` (~9.5 GB).
  - `vmware.log` (dated 2026-09-14 12:05 UTC): VMware Workstation 17.5.0 build-22583795, `Monitor Mode: CPL0`, `IOPL_VBSRunning: VBS is set to 0`, ends `VMX exit (0)`.
  - Interpretation: on Sep 14 the VM ran in native VT-x mode (`CPL0`), not the Hyper-V/WHP fallback (no WHP/ULM lines in the log). That was 3 months ago; the host's hypervisor state today is different (see section 5).

---

## 3. Oracle VirtualBox 7.2.22 — installed, currently broken CLI

- Location: `C:\Program Files\Oracle\VirtualBox`; registry `HKLM\SOFTWARE\Oracle\VirtualBox` `Version=7.2.22`, `InstallDir=...`.
- Kernel drivers: `VBoxSup` service RUNNING (`C:\WINDOWS\system32\DRIVERS\VBoxSup.sys`, 7.2.22.175245, StartMode System), plus `VBoxNetAdp`, `VBoxNetLwf`, `VBoxUSBMon` all Running. (`VBoxDrv` service does not exist; 7.x uses `VBoxSup`.)
- **`VBoxSDS` fails to start**: service is DEMAND_START, LocalSystem, `C:\Program Files\Oracle\VirtualBox\VBoxSDS.exe`. `VBoxManage list vms` / `list runningvms` (run at 2026-12-20 03:32:39) fail with:
  - `Failed to create the VirtualBox object! ... ERROR_SERVICE_REQUEST_TIMEOUT/0x8007041d ... component VirtualBoxClientWrap`
  - System event log at 12/20/2026 03:32:39: DCOM 10005 `error "1053" attempting to start the service VBoxSDS`; Service Control Manager 7009 `timeout (30000 ms) while waiting for the VirtualBox system service service to connect`; SCM 7000 `The VirtualBox system service service failed to start ... did not respond ... in a timely fashion`.
- **Mixed binary versions on disk**: 28 files are PE `7.0.20.163906` (mtime July 2024 — including `VBoxManage.exe`, `VBoxSVC.exe`, `VBoxC.dll`, `VBoxRT.dll`, `VBoxVMM.dll`, `VBoxHeadless.exe`), while 14 files are `7.2.22.175245` (mtime 2026-10-19 — `VBoxSDS.exe`, `VBoxSupLib.dll`, `VBoxSup.sys`). `VBoxManage --version` prints `7.0.20r163906`. Yet `VBoxSVC.log` (last written 2026-12-12 17:03) says `VirtualBox COM Server 7.2.22 r175245 (Oct 19 2026)` and `VirtualBox.xml` is stamped `Written by VirtualBox 7.2.22 (r175245)`.
  - So VirtualBox was working on 2026-12-12 and the current CLI failure is recent; the file-version mix suggests a partial/aborted upgrade, but whether that causes the `VBoxSDS` timeout is **uncertain**. Repair needs reinstall (admin).
- Existing VM: only registered machine is the LG webOS TV Emulator (`C:\Users\Ignat\Downloads\webos-tv-sdk\vm3\Emulator\v3.0.0\LG_webOS_TV_Emulator.vbox`, `/MachineRegistry` in `VirtualBox.xml`). Its `Logs\VBox.log` (2026-12-12) shows `Using execution engine 1`, `UseNEMInstead = 0`, `HM: HMR3Init: VT-x w/ nested paging and unrestricted guest execution hw support`, `HM: Using VT-x implementation 3.0` — i.e. native VT-x, not NEM/WHP. Default machine folder `C:\Users\Ignat\VirtualBox VMs` does not exist. Host-only adapter configured (192.168.56.1).

---

## 4. Hyper-V — not installed as a role; cannot be scripted without installs/elevation

- `vmms` service absent (`sc query vmms` → 1060); `C:\Windows\System32\vmms.exe` MISSING; `vmhost.exe` MISSING.
- Hyper-V PowerShell module absent: `Get-Module -ListAvailable Hyper-V` empty; `C:\Windows\System32\WindowsPowerShell\v1.0\Modules\Hyper-V` = False; `Get-VMHost` / `Get-VM` → "not recognized as the name of a cmdlet".
- Present binaries/services are the platform-specific pieces that ship with WSL/VBS: `vmcompute.exe`, `vmwp.exe`, `hns` (Running), `storvsp` (Running), `vhdmp` (Running), `vdrvroot` (Running), `vmcompute` (Stopped, Manual, exit 1077 = never started), `vmic*` services (Stopped, Manual).
- Optional feature states via `Get-CimInstance Win32_OptionalFeature` (readable non-elevated):
  - `VirtualMachinePlatform` = **1 (Enabled)**
  - `HypervisorPlatform` = **2 (Disabled)**
  - `Microsoft-Hyper-V-All`, `Microsoft-Hyper-V`, `Microsoft-Hyper-V-Hypervisor`, `Microsoft-Hyper-V-Services`, `Microsoft-Hyper-V-Tools-All`, `Microsoft-Hyper-V-Management-PowerShell`, `Microsoft-Hyper-V-Management-Clients` = all **2 (Disabled)**
  - `Containers`, `Containers-HNS`, `Containers-SDN`, `Containers-Server-For-Application-Guard` = **2 (Disabled)**
  - `Containers-DisposableClientVM` (Windows Sandbox) = **2 (Disabled)**
  - (`Microsoft-Windows-Subsystem-Linux` did not appear in the WMI feature list; WSL is the MSIX package `MicrosoftCorporationII.WindowsSubsystemForLinux` 3.0.5.0 with `WslService` Running.)
- `systeminfo` (filtered): `Hyper-V Requirements: A hypervisor has been detected. Features required for Hyper-V will not be displayed.` and `Virtualization-based security: Status: Running / Base Virtualization Support / APIC Virtualization`.
- DeviceGuard: `Win32_DeviceGuard.VirtualizationBasedSecurityStatus = 2` (Running), `SecurityServicesRunning = {0}` (no HVCI/Credential Guard service); registry `HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\EnableVirtualizationBasedSecurity = 0`. Net effect: **a Windows hypervisor is active** (at minimum driven by the enabled VirtualMachinePlatform plus VBS status), while the Hyper-V role itself is not installed.
- Elevation limits observed: `Get-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V-All` → `The requested operation requires elevation.` `bcdedit /enum` → `Access is denied` (`/enum {current}` returns "The specified entry type is invalid"). So `bcdedit` and DISM feature queries are not readable non-elevated.
- **Answer: Hyper-V cannot be scripted on this host without extra installs/elevation.** `New-VM` requires the Hyper-V PowerShell module (`Microsoft-Hyper-V-Management-PowerShell`) and Hyper-V Platform (`vmms`), both disabled/absent; enabling them is an admin change and normally needs a reboot.

### VHDX vs vhdmp nuance (uncertain — flagged)
- `sc qc` for `storvsp`, `vhdmp`, `vdrvroot`: all are kernel drivers, `START_TYPE : 3 DEMAND_START`, `DEPENDENCIES :` (empty), currently Running. `storvsp.sys` is the Hyper-V Storage Virtual Service Provider; `vhdmp.sys` is the Virtual Hard Disk miniport driver; `vdrvroot.sys` is the Virtual Drive Root Enumerator.
- We cannot verify locally (without enabling Hyper-V) whether Hyper-V's VHDX path depends on `vhdmp` or only on `storvsp`; and we cannot test whether Hyper-V would work while the WSL VHDX attach (`ERROR_VIRTDISK_PROVIDER_NOT_FOUND`) is failing. **Mark as uncertain.** Note that `vhdmp`, `vdrvroot`, `storvsp` are currently loaded/Running, so the failure is not simply "driver not loaded".

---

## 5. Hypervisor / WHP nuance (important for any non-QEMU route)

Local facts:
- The Windows hypervisor is active (`systeminfo`: "A hypervisor has been detected"; VBS Running; `VirtualMachinePlatform` Enabled).
- `HypervisorPlatform` (Windows Hypervisor Platform / WHP) optional feature is **Disabled** (InstallState 2).
- `C:\Windows\System32\WinHvPlatform.dll` (393216 B) and `WinHvEmulation.dll` (163840 B) **exist** despite the feature being Disabled — so DLL presence alone is not evidence of WHP enablement.
- Last successful VM runs for both installed hypervisors were on native VT-x, not on the Windows hypervisor: VirtualBox (`UseNEMInstead=0`, `HMR3Init: VT-x ...`, 2026-12-12) and VMware (`Monitor Mode: CPL0`, `IOPL_VBSRunning: VBS is set to 0`, 2026-09-14). No local log shows either product running in WHP/NEM/ULM mode on this host.
- Both VirtualBox (NEM) and VMware Workstation 17 (ULM) run on top of the Windows hypervisor via WHP when Hyper-V/VBS is active; that requires the `HypervisorPlatform` feature, which is Disabled here. **Not verified by launching a VM** (launching would be a state change and was excluded). Enabling WHP is an admin + reboot change; it would also enable QEMU's WHPX accelerator.

---

## 6. Docker / containers

- Docker Desktop not installed (no `C:\Program Files\Docker`, no `docker.exe`, no `com.docker.service`/`docker` service, not in winget list). Only stale installer logs in `C:\ProgramData\DockerDesktop` (`install-log-admin.txt`: attempt on 2026-08-17, version 4.87.0, ends "No installation found").
- No Podman. No Windows Containers feature (`Containers` Disabled) and Windows Sandbox Disabled. Linux containers would need WSL2 or a Hyper-V VM, so there is no container shortcut around the broken WSL2.
- Note: `containerd.exe` and `containerd-shim-crx-v2.exe` live inside the VMware Workstation directory (VMware-bundled tooling), not a standalone Docker/containerd install.

---

## 7. Most promising non-WSL route (besides QEMU)

1. **VMware Workstation 17.5.0** — installed, `vmrun.exe` already responds non-elevated, Linux VM present (worked 2026-09-14). Headless workflow would be `vmrun start "<path>.vmx" nogui` / `vmrun runProgramInGuest ...` (not executed here). Caveats: (a) host hypervisor is active and `HypervisorPlatform` is Disabled — enabling WHP (admin + reboot) is likely required before VMware can power on a VM; (b) VMnet1/VMnet8 adapters are Not Present while services are stopped, so host networking should be verified after first start; (c) only ~84.9 GB free on C: (enough for a minimal Ubuntu/TWRP build VM, tight if snapshots/large artifacts are added).
2. **VirtualBox 7.2.22** — same WHP/active-hypervisor caveat, plus currently broken (`VBoxSDS` timeout, 7.0.20/7.2.22 mixed binaries) and needs an admin reinstall/repair first. Only worthwhile if VMware fails.
3. **Hyper-V role** — requires admin, enabling optional features, reboot, and installing management tools; no advantage over VMware since VMware is already present.
4. **Docker** — no installed product; dead end without installing Docker Desktop and still depending on WSL2/Hyper-V.

No virtualization software was installed, started, or modified; all checks were read-only.

---

## Appendix — key commands used (all read-only)
- `Get-Service -Name vmms,vmcompute,com.docker.service,docker,LxssManager,WslService,hns,storvsp,vhdmp,vdrvroot,...`; `Get-Service | Where-Object { ... }`
- `where.exe docker docker.exe VBoxManage vmrun vmware podman wsl vagrant qemu-system-x86_64`
- `winget list --disable-interactivity` filtered
- `Test-Path` on `C:\Program Files\Docker`, `C:\Program Files\Oracle\VirtualBox`, `C:\Program Files (x86)\VMware`, `C:\Program Files\qemu`, etc.
- `Get-Module -ListAvailable Hyper-V`; `Get-VMHost`; `Get-VM`; `Test-Path ...\Modules\Hyper-V`
- `Get-WindowsOptionalFeature -Online -FeatureName ...` (failed: requires elevation); `Get-CimInstance Win32_OptionalFeature` (succeeded non-elevated)
- `systeminfo | Select-String Hyper-V,Virtualization`; `Get-CimInstance Win32_DeviceGuard -Namespace root\Microsoft\Windows\DeviceGuard`; `Get-ItemProperty HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard`
- `bcdedit /enum` (access denied), `bcdedit /enum {current}`
- `Get-AppxPackage | Where-Object { $_.Name -match 'WindowsSubsystemForLinux|WSL|Ubuntu|Debian|Linux' }`
- `& "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe" --version`, `list vms`, `list runningvms`
- `& "C:\Program Files (x86)\VMware\VMware Workstation\vmrun.exe" list`
- `sc.exe query/qc` for `vmms`, `vmcompute`, `VBoxSDS`, `VBoxSup`, `VBoxDrv`, `VMAuthdService`, `storvsp`, `vhdmp`, `vdrvroot`, `hns`
- `Get-CimInstance Win32_SystemDriver | Where-Object { $_.Name -match 'VBox' }`
- `Get-WinEvent` System log (VBoxSDS, SCM 7000/7009, DCOM 10005)
- Log reads: `C:\Users\Ignat\.VirtualBox\VBoxSVC.log`, `VirtualBox.xml`, `...\LG_webOS_TV_Emulator\Logs\VBox.log`, `C:\Users\Ignat\Documents\Virtual Machines\home-assistant\vmware.log`, `home-assistant.vmx`, `C:\ProgramData\DockerDesktop\install-log-admin.txt`
