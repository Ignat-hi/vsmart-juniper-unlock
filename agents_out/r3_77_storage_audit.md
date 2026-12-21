# R3-77 Storage Audit (read-only host) — planning a ~400 GB crDroid-16 source/build

Date: 2026-12-21 ~13:00 local. Scope: read-only. Nothing was deleted, moved, or resized; no adb/phone access.
Host: Windows 11, 20 logical CPUs, 31.7 GB RAM. No external/other volumes: only C: and E: (Disk 0 = NVMe 1 TB -> C:, Disk 1 = "TO Exter nal USB 3.0" 447 GB -> **E: is a USB-attached external drive**).

## 1. Top-level usage

`Get-Volume` / `Get-PSDrive`:

| Volume | FS | Size | Free | Used |
|---|---|---|---|---|
| C: | NTFS | 953.8 GB | **42.5 GB** | 95.5% |
| E: | NTFS | 447.0 GB | **20.6 GB** | 95.4% |

### C: root (largest)

| Path | Size | Notes |
|---|---|---|
| `C:\Users` (all `Ignat`) | 511.0 GB | see below |
| `C:\Program Files (x86)\Steam` | 185.5 GB | games: BeamNG.drive 58.8, Euro Truck Sim 2 35.3, Poppy Playtime 12.2, GarrysMod 6.8, Lethal Company 4.7, Teardown 4.5, wallpaper_engine 2.2, Banana 1.6 |
| `C:\ProgramData` | 62.0 GB | `NVIDIA Corporation\SDKs\RTX_Kit_2026.3_Windows` 44.1 GB, `NVIDIA App` 4.6, `Topaz Labs` 9.0 |
| `C:\Program Files` | 51.6 GB | VS 14.2, Epic Games 7.2, NVIDIA Corp 6.1, CUDA Toolkit 4.8, Android 2.6, dotnet 1.9 |
| `C:\Windows` | 50.4 GB | WinSxS 20.1, System32 12.0, Installer 7.0, Panther 2.4, Logs 2.2 |
| `C:\pagefile.sys` | 15.6 GB | system managed |
| `C:\Camera` | 9.9 GB | stray user dir on C:\ |
| `C:\video` 1.9, `C:\Galaxy J5` 1.6, `C:\VulkanSDK` 1.5 | | stray dirs |
| `C:\$Recycle.Bin` | 0.31 GB | |

No `C:\hiberfil.sys`, no `C:\Windows.old`.

### C:\Users\Ignat (511 GB) — top level

| Dir | Size | Key sub-items |
|---|---|---|
| Downloads | 189.9 GB | Compressed 22.5; Experiment 12.8; "New folder (8)" 9.6 + "New folder (10)" 8.3 (Samsung A52 firmware tar.md5); Schedule I 7.6; Tomodachi rar 6.2; nvidia 6.1; "Разблокировка загрузчика Vsmart joy 4" 4.7; Update 4.3 (Animal Crossing nsp); webos-tv-sdk 4.0; tadc9 3.8; MIMESIS 3.0; videoplayback.mp4 2.8; Fairhaven.7z 2.8; MECCHA CHAMELEON 2.6+2.4; GTA-SA apk 2.4; FydeOS ova 2.1; ... (all last-modified 2024-2026, none this month except Experiment/folder) |
| AppData | 160.7 GB | **Local 96.6**: Temp 23.85, uv 9.2, BeamNG.drive 8.5, NVIDIA 8.0, UnrealEngine 6.5, Roblox 4.1, npm-cache 3.3, pip 3.3, Google 3.2, Programs 2.4, Overwolf 2.3, CapCut 2.0, tts 1.8, Microsoft 1.6, BeamNG 1.6, ms-playwright 1.4, Discord 1.3, Packages 1.2. **Roaming 63.7**: PrismLauncher 23.8, Thunderstore 12.7, .tlauncher 8.0, Maxon 4.4, .minecraft 3.0, horizon-launcher 1.5, Ryujinx 1.2, npm 1.2, uv 1.0, vesktop 0.9, Mozilla 0.9, Zoom 0.8, Kodi 0.8. LocalLow 0.45 |
| .local | 60.1 GB | **`share\opencode\opencode.db` = 57.91 GB** (+ `.db-wal` 0.58), single SQLite file last modified 2026-11-26; rest of opencode 0.3 |
| Desktop | 49.6 GB | 4 Cyrillic-named folders 20.0 + 18.9 + 5.8 + 0.4, roblox 3.8 |
| .tools | 15.7 GB | llamacpp 15.67 |
| Documents | 11.3 GB | |
| .cache | 8.1 GB | huggingface 7.3, opencode 0.7 |
| .claude 3.5, Nox_share 2.3, .gradle 2.1, .mcreator 1.6, .pi 1.5, Videos 0.9, wsl_reloc 0.84, .pi-lens 0.7, .clawgod 0.6, .bun 0.3 | | `wsl_reloc` = debian rootfs 307 MB, ubuntu rootfs 325 MB, twrp images 34+96+96 MB |

### E: root (447 GB) — top level

| Path | Size | Notes |
|---|---|---|
| `E:\GNight` | 135.4 GB | active dev project (modified 2026-12-21). Sub: `.tools` 60.4 (ollama 23.8, audio 20.1, tts 15.0, llamacpp 1.2), `_ship` 24.5, `Audio` 17.4, `_staging` 9.4, `Intermediate` 5.25, `.tts` 4.9, `Plugins` 4.5, `Saved` 3.2, `.git` 2.6 |
| `E:\fortnite` | 108.2 GB | game (untouched per space_cleanup.md) |
| `E:\wsl` | 94.9 GB | `Debian\ext4.vhdx` 94.61 GB (logical; SparseFile, 1092 allocated ranges = 93.3 GiB on disk; virtual disk 1007 GB), `ccache` 0.2, `stock` 0.04 |
| `E:\Video` | 30.0 GB | big mp4 recordings 2024-2026 |
| `E:\SteamLibrary` | 18.6 GB | steamapps |
| `E:\vsmart_userdata_backup` | 17.6 GB | `data_nomedia_20261220.cpio` 11.77, `media_20261220.tar` 5.37, **`userdata_20261220.tar` 0.21, `userdata_20261220_v2.tar` 0.21, `tar_stderr.log`** (the "stale tars" were here, not E:\ root) |
| `E:\082c_0011` | 6.8 GB | WindowsNoEditor UE build, 2025-07 |
| `E:\pagefile.sys` + `swapfile.sys` | 5.0 + 0.25 GB | pagefile is on E: |
| `E:\HTC One M9` | 4.2 GB | phone dump |
| `E:\!projects\clang` | 4.0 GB | |
| `E:\up-mod-download-...GTA...apk` | 2.46 GB | GTA SA mod apk (duplicate of Downloads one) |
| `E:\Program Files` 2.1, `Galaxy J5 2025` 1.8, `eddfs…` 1.4, `.Trash-1000` 0.46, Discord 0.45, `haos_ova-16.3.vmdk.zip` 0.41 | | misc |

## 2. WSL Debian internals

`wsl -l -v`: only `Debian` (Running, Version 2). Registry Lxss has only Debian. No Docker install (`ProgramData\DockerDesktop` empty, no `Local\Docker`).

Inside Debian (`df -h /`): `/dev/sdd 1007G size, 92G used, 865G avail (10%)` — the "865G avail" is virtual; the VHDX can only grow into host E: free space (**20.6 GB**), so the fs is effectively capped at ~92+20 GB right now. VHDX: `E:\wsl\Debian\ext4.vhdx`, length 94.61 GB, SparseFile (93.3 GiB allocated), last dir mtime 2026-12-20.

/root top consumers (`du -sh`):

| Path | Size | Last mtime | State |
|---|---|---|---|
| `/root/twrp` | **47.0 GB** | 2026-12-20 18:09 (out touched 10:11 today) | TWRP 12.1 source + build: prebuilts 20 GB, `out` 12 GB (soong 9.0, target 1.8, host 0.44), `.repo` 9.5, external 2.1, frameworks 1.8, system 0.75; rest ~1 GB. Not actively written now; needed if TWRP rebuilds continue. `out/` is regenerable |
| `/root/b8` | 4.3 GB | 08:24 (4h) | kernel tree (dead-ish scratch) |
| `/root/stock` / `/root/stock2` | 4.2 / 3.6 GB | 05:12 / 05:09 (7h) | stock kernel sources |
| `/root/k35` 3.6, `/root/k37` 2.3, `/root/k38` 2.3 | 8.2 GB | 06:16-08:11 (4-6h) | kernel build trees |
| `/root/r3_17` 3.3, `/root/r3_53` 3.3, `/root/r3_45` 2.1, `/root/r3_46` 1.2, `/root/r3_09_camera` 1.4, `/root/r3_62` 0.34, `/root/a5_ref` 0.28, `/root/r3_12_fp` 0.25, `/root/r3_wifi_scratch` 0.14 | ~15.7 GB | 3-7h | per-agent scratch (ports/camera/fp), stale |
| `/root/r306` 3.2, `/root/r373` 0.7 | 3.9 GB | r373 **12:43 (active)**; r306 08:00 | r373 = active agent vendor dump |
| `/root/r3_54` | 3.5 GB | **12:48 (active)** | src 1.2 + out 2.3 (kernel build, active agent) |
| `/root/r3_72` 40M, `/root/r3_70` 0.3M | small | **12:54 / 12:58 (active)** | |
| `/root/r3_58` 67M, `/root/r3_55` 51M | small | 11:12 / 11:16 (recent) | |
| `/root/vendor_test.img` 620 MB, `/root/avb_twrp` 69M, `/root/avb_sign` 69M, `/root/r3_61` 1.2G, `/root/r3_48` 104M, `/root/k44` 13M, `/root/r3_51` 11M, `/root/r3_16` 30M, `/root/r3_13` 31M, `/root/r3_18_tmp` 0.8M, `/root/r3_11` 1.4M, `/root/r3_blobs` 1.2M, `/root/stock_extract` 60K | ~2.2 GB | | |

Caches are tiny: `/var/cache/apt/archives` 2.1 MB (whole `/var/cache/apt` 148 MB), `/root/.cache` 1.3 MB, `/root/ccache` 5.9 MB, `/tmp` 0, `/opt` 312 MB. So inside-WSL reclaim is **only** stale kernel/scratch trees (~37 GB outside twrp), `twrp/out` (12 GB, rebuildable), and potentially the whole `twrp` tree (47 GB) if TWRP work is finished — all via TRIM on the sparse VHDX (freeing blocks on E:).
Processes running in Debian: only systemd + my bash (no builds running at 12:59). Active scratch = r373, r3_54, r3_72, r3_70.

## 3. Windows-side cleanup candidates (READ-ONLY; nothing deleted)

### Safe (regenerable / temp / trash — still user-approval for deletion since main thread only deletes)

| Item | Size | Comment |
|---|---|---|
| `C:\Users\Ignat\AppData\Local\Temp` | 23.9 GB | Temp; contains `claude` 1.8, DiagOutputDir 0.9, .pch files; a few files may be in use |
| `C:\Users\Ignat\.local\share\opencode\opencode.db` (+wal) | 58.5 GB | OpenCode CLI session DB, untouched since 2026-11-26; huge, not used by current tooling |
| `.cache\huggingface` 7.3, `.tools\llamacpp` 15.7 (models?), `AppData\Local\uv` 9.2, `pip` 3.3, `npm-cache` 3.3 | 38.8 GB | caches / downloaded toolchains / models — re-downloadable |
| `C:\$Recycle.Bin` 0.31 + `E:\.Trash-1000` 0.46 | 0.77 GB | already-deleted trash (E: trash had Access-denied leftovers from 2024) |
| `C:\Windows\Panther` 2.4 + `C:\Windows\Logs` 2.2 | 4.6 GB | upgrade/install logs (system — use Disk Cleanup, not manual) |
| In-WSL stale scratch `/root/{b8,stock,stock2,k35,k37,k38,r306,r3_17,r3_53,r3_45,r3_46,r3_09_camera,r3_62,a5_ref,r3_12_fp,r3_wifi_scratch,r3_48,r3_61,...}` | ~37 GB | dead per-agent kernel/port trees (mtime 3-7h, no running build); freeing them TRIMs the VHDX -> E: free grows |
| `/root/twrp/out` | 12 GB | TWRP build output, regenerable (rebuild cost ~1 h) — optional |
| `E:\vsmart_userdata_backup\userdata_20261220.tar` + `_v2.tar` + `tar_stderr.log` | 0.42 GB | stale (v1+v2 same size, backup-verify work); keep `data_nomedia`/`media` backups! |

### Needs user approval (user data / installed software / active project)

| Item | Size | Comment |
|---|---|---|
| `E:\fortnite` | 108.2 GB | game, re-downloadable |
| `E:\SteamLibrary` | 18.6 GB | game library on E: |
| `E:\Video` | 30.0 GB | personal mp4 recordings |
| `E:\082c_0011` 6.8, `HTC One M9` 4.2, `!projects\clang` 4.0, `Galaxy J5 2025` 1.8, `eddfs…` 1.4, GTA apk 2.5, haos zip 0.4, misc 2 | ~23 GB | old dumps/projects/apks; ownership unclear for 082c_0011/eddfs |
| `E:\GNight` | 135.4 GB | ACTIVE UE project (modified today) — do not touch; internal candidates only with owner: `.tools\ollama` 23.8 (Sep 2025 models), `.tools\tts` 15.0, `Intermediate` 5.3 + `Saved` 3.2 (UE regenerable) |
| `C:\Program Files (x86)\Steam\steamapps\common` | 185.5 GB | Steam games on C: (BeamNG 58.8, ETS2 35.3, ...); uninstall via Steam or move library |
| `C:\ProgramData\NVIDIA Corporation\SDKs\RTX_Kit_2026.3_Windows` | 44.1 GB | installed NVIDIA RTX Kit SDK |
| `C:\ProgramData\NVIDIA Corporation\NVIDIA App` 4.6, `Topaz Labs` 9.0 | 13.6 GB | installed software |
| `C:\Users\Ignat\Downloads` | 189.9 GB | old installers/archives/firmware/games; a large part (Compressed 22.5, New folder (8)/(10) 17.9, Schedule I 7.6, Update 4.3, rars 15+, etc.) is 2024-2026 and likely disposable; `Experiment` 12.8 is current workspace |
| `C:\Users\Ignat\Desktop` | 49.6 GB | user data (4 large folders) |
| `AppData\Roaming\PrismLauncher` 23.8, `Thunderstore` 12.7, `.tlauncher` 8.0, `.minecraft` 3.0, `Maxon` 4.4, etc. | ~54 GB | Minecraft launchers / user app data |
| `C:\Camera` 9.9, `C:\video` 1.9, `C:\Galaxy J5` 1.6 | 13.4 GB | stray root dirs on C: |
| `E:\pagefile.sys` 5.0 GB, `C:\pagefile.sys` 15.6 GB | 20.6 GB | can shrink/re-target in System Properties (needs admin+reboot; 32 GB RAM) — not recommended to drop entirely |
| `C:\Windows\WinSxS` 20.1 GB | | only via `DISM /Online /Cleanup-Image /StartComponentCleanup` (expect a few GB, not huge) |
| `C:\Windows\Installer` 7.0 GB | | do NOT delete manually |

### Unsafe / keep
- `E:\vsmart_userdata_backup\data_nomedia_20261220.cpio` (11.77 GB) + `media_20261220.tar` (5.37 GB) — device backups needed for restore.
- `E:\wsl\Debian\ext4.vhdx` (94.6 GB) — live WSL distro (TWRP/kernel work, repo, toolchains).
- `C:\Users\Ignat\wsl_reloc` (0.84 GB) — rootfs tarballs used to recreate distros; small, keep.
- `C:\Windows\WinSxS`, `Installer`, `System32` — no manual deletion.
- `C:\Users\Ignat\Downloads\Experiment` (12.8 GB) — current workspace.

## 4. Verdict — freeable space vs crDroid-16 build requirements

**Requirement (from `agents_out/r3_26_crdroid16_build.md`, `r3_41_crdroid_prep.md`, AOSP/LineageOS docs):** 64 GB RAM recommended (host has 31.7 GB; WSL 15 GiB + swap can still build with lower `-j`), **400 GB free disk** (250 GB checkout + 150 GB build; LineageOS 21+ says 300–400 GB; ccache 50 GB optional). crDroid 16 = AOSP 16 / LineageOS 23.x. Realistic tight minimum with pruned/shallow sync and `out` cleaned: ~250–300 GB. Also r3_41 says explicitly: do NOT `repo sync` until host volume has >= ~350 GB free.

**Current:** C: 42.5 GB free (NVMe), E: 20.6 GB free (USB external, holds the VHDX). Both ~95% full. The VHDX (94.6 GB) is on E:, and E: cannot grow it by more than ~20 GB. Even inside Debian, `df` shows 92 GB used (47 GB TWRP tree + ~45 GB kernel/scratch) and 865 GB "avail" is virtual — the real ceiling is host free space.

**Realistic freeing scenarios (read-only estimate):**
1. **Conservative (safe/regenerable only, no user data):** C: Temp 24 + opencode.db 58.5 + caches (hf 7.3, uv 9.2, pip/npm 6.6, llamacpp 15.7) + trash/logs ~5 = **~126 GB** -> C: ~168 GB free. E: WSL stale scratch ~37 GB + twrp/out 12 GB (TRIM to host) + .Trash 0.5 + stale userdata tars 0.4 = **~50 GB** -> E: ~70 GB free. Still far below 350–400 GB on either volume.
2. **Aggressive, user-approved:** add Steam games C: 185.5 + RTX Kit SDK 44.1 + Downloads old data ~100–150 + Desktop 50 + Camera/video 13 + pagefile trim 15 -> **C: could exceed 400 GB free** (e.g. ~150 base + 185 + 44 + 100 + 50 = ~530 GB theoretical). On E: add fortnite 108 + SteamLibrary 18.6 + Video 30 + misc 20 + GNight-internal ollama/tts 39 (if owner agrees) + WSL: entire /root/twrp 47 (if TWRP work is done) -> **E: theoretical max ~250–280 GB free**, still short of 400 GB without deleting `GNight` (135 GB) or `vsmart_userdata_backup` (17.5 GB) — both NOT advisable.

**Conclusion:**
- The only realistic route to a ~400 GB build **without new hardware** is to build on **C: (NVMe)** after freeing ~350–400 GB there: safe cleanup gives ~168 GB; the rest requires user approval to remove Steam games (185 GB), RTX Kit SDK (44 GB), old Downloads/Desktop data, and trim pagefile. Then either (a) move the Debian VHDX to C: (`wsl --manage Debian --move`, needs ≥95 GB free on C: first — not possible now, possible after cleanup) or (b) create a new WSL Debian distro on C: from `C:\Users\Ignat\wsl_reloc\debian-14-nocloud-amd64-daily.tar.xz` (307 MB) and provision it there.
- On E: (USB external) even maximal deletions (games, video, WSL scratch, twrp tree) reach only ~250–280 GB free and would destroy in-progress TWRP/kernel assets and backups; not viable for the full crDroid 16 build. Build on USB would also be slow.
- Recommended: (1) user approves safe C: cleanup (~125 GB) + Steam/NVIDIA/Downloads/Desktop deletions to reach ≥350–400 GB free on C:; (2) keep E: as the TWRP/kernel workspace, delete only stale WSL scratch (~37 GB) + twrp/out (12 GB) if a TWRP rebuild is not pending, which brings E: to ~70 GB free; (3) alternatively add a larger SSD / external NVMe for the crDroid tree. RAM 32 GB is also below the 64 GB recommendation — plan `-j` throttling / swap, not a disk issue.
