# 04 — Elevated WSL state check + WSL2 import retry

Date: 2026-12-20, 03:47 local (report run 03:45:25–03:45:32; an identical first run at 03:40:06–03:40:13 gave the same results)
Host: DESKTOP-3S2KROU, Windows 11 IoT Enterprise 10.0.26200.10075, booted 2026-12-20 02:28:59
Run context: **elevated** (`IsAdmin: True`, `whoami: DESKTOP-3S2KROU\Ignat`) via
`Start-Process powershell.exe -Verb RunAs -Wait -PassThru -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','...\04_wsl_state.ps1'`
Evidence: `agents_out\04_wsl_state.ps1` (ASCII-only, parser check 0 errors), `agents_out\04_wsl_state.txt` (UTF-8, no BOM),
raw redirected captures `agents_out\04_raw_{version,status,list_before,import,list_after}.bin` (UTF-16LE, no BOM).

## TL;DR

- The Windows-level WSL prerequisites are in place: `Microsoft-Windows-Subsystem-Linux` = **Enabled**, `VirtualMachinePlatform` = **Enabled**
  (both `RestartNeeded=False`), Appx WSL **3.0.5.0 Status=Ok**, `WslService` **Running/Automatic** (`C:\Program Files\WSL\wslservice.exe`),
  kernel drivers `vhdmp` and `vdrvroot` **RUNNING**.
- `wsl --status` **no longer** says "WSL is not installed". Exit 0; decoded output:
  `Дистрибутив по умолчанию: wsl1probe` / `Версия по умолчанию: 2`.
- The retried WSL2 import **still fails identically**: exit `-1` (`0xFFFFFFFF`), decoded error
  `Wsl/Service/RegisterDistro/ERROR_VIRTDISK_PROVIDER_NOT_FOUND` on `E:\wsl\Ubuntu2204\ext4.vhdx`
  ("Не найден поставщик поддержки виртуального диска для указанного файла" / "A virtual disk support provider for the specified file was not found").
  Nothing is left behind: `E:\wsl\Ubuntu2204` is removed and no `Ubuntu2204` Lxss key is created.
- A parallel task (08) registered the **WSL1** distro `wsl1probe` at ~03:33 (import exit 0, 53 s) and the TWRP 12.1 build
  is already running there (`E:\wsl\twrp_build.log`, started 22:45:59Z = 03:45:59 local). WSL1 bypasses vhdx entirely.
  **Next step: stay on WSL1 (`wsl1probe`); WSL2 is blocked by the host VHD-provider fault, not by WSL settings.**

## 1. Optional features (`Get-WindowsOptionalFeature -Online`, one call per feature)

Source: `04_wsl_state.txt` lines 8–13.

| Feature | State | RestartNeeded |
|---|---|---|
| Microsoft-Windows-Subsystem-Linux | **Enabled** | False |
| VirtualMachinePlatform | **Enabled** | False |
| HypervisorPlatform | Disabled | False |
| Microsoft-Hyper-V-All | Disabled | False |
| Microsoft-Hyper-V-Hypervisor | Disabled | False |

No feature is pending a restart.

## 2. Services

Source: `04_wsl_state.txt` lines 15–56.

| Name | Status | StartType | Notes |
|---|---|---|---|
| WslService | **Running** | Automatic | `sc qc`: WIN32_OWN_PROCESS, AUTO_START, `"C:\Program Files\WSL\wslservice.exe"`, LocalSystem, DisplayName "WSL Service" |
| LxssManager | **NOT FOUND** | — | expected with modern WSL 3.x (WslService replaces it); also absent in 09_vm_alternatives.md |
| hns | Running | Manual | |
| vmcompute | Stopped | Manual | |
| storvsp | Running | Manual | |
| vhdmp | **Running** | Manual | `sc query`: STATE 4 RUNNING, win32 exit 0, NOT_STOPPABLE |
| vdrvroot | **Running** | Manual | `sc query`: STATE 4 RUNNING, win32 exit 0, STOPPABLE |

So every WSL/VHD driver that *should* be loaded is loaded — yet the VHD provider is still "not found" (section 4).

## 3. `wsl.exe` output (raw file redirect via `cmd.exe /c`, decoded UTF-16LE)

Resolution in the elevated process (`where.exe wsl.exe`, `04_wsl_state.txt` lines 59–63):
`C:\Windows\System32\wsl.exe` first (Get-Command Version 10.0.26100.9818; file 274,432 B, FileVersion 10.0.26100.8737,
2026-10-29), then `C:\Program Files\WSL\wsl.exe` (3.0.5.0), then `C:\Users\Ignat\AppData\Local\Microsoft\WindowsApps\wsl.exe` (0-length alias).
All three `wsl.exe` invocations below used `cmd.exe /c wsl.exe ... > 04_raw_*.bin 2>&1`; raw bytes are UTF-16LE without BOM
(first bytes e.g. `12 04 35 04 40 04 41 04 38 04 4f 04 20 00` = "Версия …") and decode cleanly as UTF-16LE.

### `wsl.exe --version` — exit 0 (`04_raw_version.bin`, 426 B)
```
Версия WSL: 3.0.5.0
Версия ядра: 6.18.58.1-1
Версия WSLg: 1.0.79
Версия MSRDC: 1.2.7391
Версия Direct3D: 1.611.1-81528511
Версия DXCore: 10.0.26100.1-240331-1435.ge-release
Версия Windows: 10.0.26200.10075
```

### `wsl.exe --status` — exit 0 (`04_raw_status.bin`, 122 B) — **this is what it says now**
```
Дистрибутив по умолчанию: wsl1probe
Версия по умолчанию: 2
```
("Default distribution: wsl1probe / Default version: 2"). The previously reported "WSL is not installed / run wsl --list --online"
text did **not** appear, neither in this elevated run nor in the non-elevated baseline of parallel task 08 at 03:31
(`agents_out\08_wsl1.md` §Step 1: `wsl.exe --status` exit 0 → `Версия по умолчанию: 2`, before any distro existed). The default distro
line appeared only after `wsl1probe` was registered.

### `wsl.exe -l -v` — exit 0 (`04_raw_list_before.bin`, 148 B)
```
  NAME         STATE           VERSION
* wsl1probe    Stopped         1
```
`wsl1probe` is the only registered distro (created by parallel task 08 via `wsl --import wsl1probe E:\wsl\wsl1probe <rootfs> --version 1`,
`08_wsl1.md` §Step 2; it runs the WSL1 4.4.0-26100-Microsoft kernel). `-l -v` after the failed import is byte-identical (`04_raw_list_after.bin`).

## 4. WSL2 import retry — FAILED, unchanged

Command (exactly as requested; run twice, 03:40:12 and 03:45:30, both fail in ~1 s — no timeout hit):
```
cmd.exe /c wsl.exe --import Ubuntu2204 E:\wsl\Ubuntu2204 E:\wsl\rootfs\ubuntu-jammy-wsl-amd64-ubuntu22.04lts.rootfs.tar.gz --version 2 > 04_raw_import.bin 2>&1
```
- `E:\wsl\Ubuntu2204` did not exist; the script created it first (`New-Item -ItemType Directory`).
- **Exit code: -1 (`0xFFFFFFFF`)** (`IMPORT_RESULT: timedOut=False exit=-1`).
- Raw output `04_raw_import.bin`, 720 B, UTF-16LE. Decoded verbatim (`04_wsl_state.txt` lines 119–122):
```
Не удалось создать диск "E:\wsl\Ubuntu2204\ext4.vhdx": Не найден поставщик поддержки виртуального диска для указанного файла. 
Код ошибки: Wsl/Service/RegisterDistro/ERROR_VIRTDISK_PROVIDER_NOT_FOUND
Если эта ошибка была непредвиденной, попробуйте найти существующие проблемы или сообщить о новой проблеме по адресу https://github.com/microsoft/WSL/issues.
```
English: *Failed to create disk "E:\wsl\Ubuntu2204\ext4.vhdx": A virtual disk support provider for the specified file was not found.
Error code: Wsl/Service/RegisterDistro/ERROR_VIRTDISK_PROVIDER_NOT_FOUND.* (symbolic name printed by WSL; HRESULT 0xC03A0014 per the previous failure report).
- Post-state: `E:\wsl\Ubuntu2204` is **missing** (WSL removed the dir it had created); `wsl -l -v` still shows only `wsl1probe`
  (Stopped, VERSION 1); Lxss registry after import has only the `wsl1probe` key — no `Ubuntu2204` key; no `*.vhdx` exists anywhere under `E:\wsl`.

## 5. Host state around the import

### Drives (`04_wsl_state.txt` lines 100–108)
- `E:\wsl`: `rootfs\` (dir) and `wsl1probe\` (dir, 03:44:47 — actively used by the parallel WSL1 build task).
  Also `twrp\` (dir) and `twrp_build.log` appeared at 03:45 (parallel TWRP build on WSL1; the build script is `vsmart\wsl_twrp_build.sh`).
- `E:\wsl\rootfs`: `ubuntu-jammy-wsl-amd64-ubuntu22.04lts.rootfs.tar.gz` — **341,130,963 bytes**, 2026-12-18 01:03:10 (intact).
- `Get-PSDrive E`: Used 372,655,251,456 B (**347.06 GB**), Free 107,325,165,568 B (**99.95 GB**) — was ~101.6 GB before the 1.7 GB `wsl1probe` import.

### Lxss registry (`HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss`)
- `DefaultDistribution = {1517359f-8528-4720-97fd-448d4418738e}`
- Key `{1517359f-…}`: `DistributionName=wsl1probe | Version=2 | BasePath=E:\wsl\wsl1probe | Flags=7 | DefaultUid=0 | VhdFileName=ext4.vhdx | Modern=1 | Flavor=ubuntu | OsVersion=22.04 | State=1`
  (raw values read as-is; `wsl -l -v` reports this distro as VERSION 1 and it runs the WSL1 4.4.0 kernel. The registry `Version=2` field
  therefore does not match the effective WSL version in this WSL 3.0.5 "Modern=1" schema — noted as an unexplained detail, not load-bearing).
- No `Ubuntu2204` key before or after the import attempt.

### WSL package / files / user config (`04_wsl_state.txt` lines 142–206)
- `%USERPROFILE%\.wslconfig` (`C:\Users\Ignat\.wslconfig`): **does not exist** (no user-level WSL override in play).
- WindowsApps aliases: `wsl.exe`, `wslconfig.exe` — 0-length ReparsePoint entries dated 2026-12-18 00:51:56.
- `C:\Windows\System32\wsl.exe`: 274,432 B, 2026-10-29, FileVersion 10.0.26100.8737; `C:\Program Files\WSL\wsl.exe`: 5,401,928 B, FileVersion/ProductVersion **3.0.5.0**, 2026-10-29 22:30:42.
- `C:\Program Files\WSL`: 3.0.5.0 binaries (`wslservice.exe`, `libwsl.dll`, `wslhost.exe`, `container.exe`, …, 2026-10-29) plus `system.vhd` (758,039,040 B, 2026-06-25).
- `Get-AppxPackage -Name *WindowsSubsystemForLinux*`: `MicrosoftCorporationII.WindowsSubsystemForLinux`, Version **3.0.5.0**, Status **Ok**, X64,
  InstallLocation `C:\Program Files\WindowsApps\MicrosoftCorporationII.WindowsSubsystemForLinux_3.0.5.0_x64__8wekyb3d8bbwe`;
  `-AllUsers`: same package, `users=S-1-5-21-…-1001:Installed`.

## 6. What changed vs prior state

| Item | Prior (evidence) | Now (03:45, elevated) |
|---|---|---|
| Microsoft-Windows-Subsystem-Linux | Disabled (`wsl_feats2.txt`, Dec 18) → DISM enable OK, RebootPending True (`admin_fix_wsl.txt`, 00:23) | **Enabled**, RestartNeeded=False |
| VirtualMachinePlatform | Disabled (`wsl_feats2.txt`) → DISM enable OK, RebootPending True (`admin_fix_wsl.txt`) | **Enabled**, RestartNeeded=False |
| HypervisorPlatform / Hyper-V-All / Hyper-V-Hypervisor | Disabled | Disabled (unchanged) |
| Pending reboot | CBS RebootPending True, WU RebootRequired True (00:23) | consumed — LastBootUpTime 2026-12-20 02:28:59 |
| `wsl --status` | reportedly "WSL is not installed / run wsl --list --online" (brief) | exit 0: default distro `wsl1probe`, default version 2 (normal output). Already normal at 03:31 in `08_wsl1.md` (§Step 1, before any distro). |
| Distros | none | `wsl1probe` (WSL1, default, Stopped at check time) — created by parallel task 08 at ~03:33; TWRP build running on it since 03:45 (`E:\wsl\twrp_build.log`) |
| WSL2 import | failed 02:31 with ERROR_VIRTDISK_PROVIDER_NOT_FOUND (`wsl_setup.log`) | **failed identically** at 03:40 and 03:45 (exit -1, same error, no residue) |
| VHD stack | vhdmp/vdrvroot RUNNING; `diskpart create vdisk` fails with same VHD provider error (`admin_fix_wsl.txt`, `admin_enable_vdrv3.txt`, `admin_trigger_vdrv2.txt`); `Services\vhdmp\Enum` absent; `ROOT\VDRVROOT\0000` OK/CM_PROB_NONE; `DEVPKEY_Device_Children` empty (`admin_enable_vdrv3.txt`); IOCTL to `\Device\VDRVROOT` devid 1–4 → err 1056 (`admin_trigger_vdrv2.txt`) | vhdmp/vdrvroot still RUNNING; import still fails the same way — nothing changed |
| `.wslconfig` | absent | absent |

Material changes since the pre-reboot state: the two optional features are now **Enabled** after the reboot (no pending restart), and
the parallel task added the WSL1 distro `wsl1probe` (default). The WSL2 import failure is **unchanged**.

## 7. Interpretation

- The failure is **not** a WSL feature, package, service, or configuration problem: `Microsoft-Windows-Subsystem-Linux` and
  `VirtualMachinePlatform` are Enabled (RestartNeeded=False), WSL 3.0.5.0 Status=Ok, `WslService` is Running/Automatic, `vhdmp` and
  `vdrvroot` are loaded/RUNNING, `.wslconfig` does not exist, default version is 2. Since the default version was already 2 and
  `--version 2` was passed explicitly, default-version is not the cause.
- The error comes from Windows' virtual-disk layer: creating `ext4.vhdx` fails with `ERROR_VIRTDISK_PROVIDER_NOT_FOUND`
  ("A virtual disk support provider for the specified file was not found"). The same error is produced by plain `diskpart`
  `create vdisk` (prior `admin_fix_wsl.txt`, `admin_enable_vdrv3.txt`, `admin_trigger_vdrv2.txt`), i.e. it is independent of WSL.
- Local facts from prior elevated forensics: `vhdmp`/`vdrvroot`/`storvsp` loaded, PnP device `ROOT\VDRVROOT\0000`
  "Microsoft Virtual Drive Enumerator" present with CM_PROB_NONE, but the enumerator reports no children
  (`DEVPKEY_Device_Children` empty), the service has no `Enum` key (`Services\vhdmp\Enum` absent), and
  `DeviceIoControl` probes to `\Device\VDRVROOT` for devid 1–4 return 1056. `setupapi.dev.log` showed
  `ROOT\vdrvroot\0000` problem code 22 (CM_PROB_DISABLED) during the post-update servicing (TiWorker).
  So the VHD miniport/enumerator is loaded but does not expose a working virtual-disk support provider.
- Exact root cause of the provider failure is **not proven** (post-update storage-stack state vs. device/driver registration); what is
  proven is that it survives feature enabling + reboot and driver restarts and blocks both diskpart and WSL2. Nothing in WSL
  configuration can work around it.

## 8. Next step

1. **Do not keep retrying the WSL2 import in a loop** — it fails deterministically in ~1 s with exit -1 and leaves no state
   (`E:\wsl\Ubuntu2204` removed, no Lxss key); the tarball remains intact at `E:\wsl\rootfs\…`.
2. **Use WSL1 `wsl1probe` as the build environment (Plan C, `agents_out\08_wsl1.md`).** It is already registered, is the default
   distro, has gcc 11.4.0 + apt + case-sensitive rootfs, and a parallel task already started the TWRP 12.1 build there
   (`E:\wsl\twrp_build.log`, 03:45:59 local, workdir `/root/twrp` fallback because `/mnt/e` is not exec/case-sensitive, i.e. WSL1 confirmed).
   WSL1 needs no VHDX and is unaffected by this fault.
3. Only if WSL2 is still wanted later: it requires repairing the **Windows VHD support provider** (candidate actions, none verified here:
   `sfc /scannow` / `DISM /Online /Cleanup-Image /RestoreHealth`, inspect the `vhdmp` service/PnP device state, another reboot,
   check Microsoft-Windows-VHDMP-Operational events). Until that is fixed, the WSL2 import cannot succeed.
4. Keep `04_wsl_state.ps1/.txt/.md` + `04_raw_*.bin` as the evidence set; a future re-run of the script reproduces the same checks.

## Key evidence files (absolute paths)

- `C:\Users\Ignat\Downloads\Experiment\vsmart\agents_out\04_wsl_state.ps1`
- `C:\Users\Ignat\Downloads\Experiment\vsmart\agents_out\04_wsl_state.txt`
- `C:\Users\Ignat\Downloads\Experiment\vsmart\agents_out\04_raw_version.bin`, `04_raw_status.bin`, `04_raw_list_before.bin`, `04_raw_import.bin`, `04_raw_list_after.bin`
- Prior state: `admin_fix_wsl.txt`, `admin_diag4.txt`, `admin_enable_vdrv3.txt`, `admin_trigger_vdrv2.txt`, `wsl_setup.log`, `wsl_feats2.txt`; parallel task reports `agents_out\08_wsl1.md`, `agents_out\09_vm_alternatives.md`, `agents_out\10_rootfs.md`
