# Disk-space cleanup log (host E:)

Context: on 2026-12-21 ~07:30 local the WSL2 Debian VHDX on `E:\wsl\Debian\ext4.vhdx` grew to
fill the whole 447 GB `E:` volume (0 bytes free). WSL stopped responding (`Bus error` in git,
`Input/output error` on files, `wsl -l -v` showed Stopped with a hung vmmemWSL) and the crDroid
build prep hit the 5 GB free floor. The user authorized removing non-critical items (e.g. old
games) and moving things to `C:`; every removal/move is recorded here.

## Moves (nothing lost)

| What | From | To | Size |
|---|---|---|---|
| Debian 14 nocloud rootfs tarball (install media) | `E:\wsl\rootfs\debian-14-nocloud-amd64-daily.tar.xz` | `C:\Users\Ignat\wsl_reloc\` | 321,680,080 B |
| Ubuntu 22.04 WSL rootfs tarball (install media) | `E:\wsl\rootfs\ubuntu-jammy-wsl-amd64-ubuntu22.04lts.rootfs.tar.gz` | `C:\Users\Ignat\wsl_reloc\` | 341,130,963 B |
| TWRP 3.7.1_12 juniper unsigned image (copy) | `E:\wsl\twrp-3.7.1_12-juniper.img` | `C:\Users\Ignat\wsl_reloc\` | 36,106,240 B |
| TWRP juniper signed with MTP fix (copy) | `E:\wsl\twrp_mtpfix_signed.img` | `C:\Users\Ignat\wsl_reloc\` | 100,663,296 B |

Total moved off E:: ~800 MB.

## Configuration change

- `wsl --manage Debian --set-sparse true` (sparse VHDX mode; WSL 3.0.5.0, "experimental" per
  the message) → TRIM/discard from ext4 now returns blocks to the host, so deleting files inside
  WSL frees space on `E:` again. After enabling it `E:` free went from ~28 MB to ~2.8 GB with no
  data deleted.

## Deleted (user-authorized, non-critical, old games / trash)

| Path on E: | Size | What it was | Last modified | Why safe |
|---|---|---|---|---|
| `E:\GTA V\` | ~5.02 GB | GTA V Russian voice-over mod: `Русская озвучка для GTA 5.part2-4.rar` + extracted folder + readme/video | 2023-09-14 (files), 2024-11-10 (dir) | old game mod archive, 2+ years untouched |
| `E:\Wrap House Simulator\` | ~3.59 GB | Unreal Engine packaged game (WrapHouseSimulator.exe) | 2025-06 | old game, 1.5 years untouched |
| `E:\People Playground\` | ~0.43 GB | Unity game People.Playground.v1.27.3 | 2024-11 | old game, 2 years untouched |
| `E:\.Trash-1000\` | ~0.46 GB (partial) | trash folder from 2024-07; most content deleted, a few AMD-Installer junction points (`files\ProgramData\...`) refused removal (Access denied) and were left | 2024-07-03 | already deleted items (trash) |

Measured result: `Get-PSDrive E` free before deletions = 5,826 MB, after = 15,082 MB → **+9,258.8 MB
(~9.04 GiB)** freed by deleting the three game folders (+ partial trash). `E:` free after cleanup:
**~15.1 GB**.

Not touched: `GNight` (has `.git`, `.claude` — dev project), `fortnite` (modified 2026-12-20),
`SteamLibrary` (modified 2026-12-17), `Video`, `vsmart_userdata_backup` (device backups),
`082c_0011` (Unreal build, unclear ownership), `eddfs…` (UE project `ProjectHNAR`),
`HTC One M9` (phone dump), all `E:\wsl\*` project data.
