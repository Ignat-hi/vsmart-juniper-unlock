# 26 — WSL/TWRP pipeline state reconstruction

Scope: scripts, logs and side-artifacts in `C:\Users\Ignat\Downloads\Experiment\vsmart`
plus `E:\wsl` and the user Startup folder. Read-only inspection; no adb, no phone access,
no subagents, every command bounded.

## 1. Pipeline scripts and order

| # | Component | File | Role |
|---|-----------|------|------|
| 0 | One-shot logon trigger | `%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\resume_claude_vsmart.vbs` | Ran `resume_after_reboot.cmd` hidden at logon. **Already deleted** by the cmd on its first run (Startup now contains only `SleepOnLan.lnk`, `desktop.ini`). |
| 1 | Resume wrapper | `vsmart\resume_after_reboot.cmd` (copy `.ran.cmd` identical) | Appends to `resume_after_reboot.log`; copies itself to `.ran.cmd`; deletes the Startup `.vbs` (one-shot); waits up to 240 s for LiteLLM health `http://127.0.0.1:4000/health/liveliness`; launches `wsl_after_reboot.ps1` detached (`start "wsl_reboot" /min powershell.exe ...`, no wait); then runs `claude.cmd --settings settings.deepseek.json --resume 9937747f-1a18-4547-9e6a-73c8d9003891 -p "<continue prompt>"` and logs `claude exited rc=`. |
| 2 | Orchestrator | `vsmart\wsl_after_reboot.ps1` | 4 phases: (1) wait for distro `Ubuntu2204` + `E:\wsl\wsl_setup_inside.log` containing `WSL_SETUP_DONE`, calling `wsl_setup.ps1` when distro missing or setup incomplete (30 min deadline, probe `wsl -d Ubuntu2204 -u root -- true` bounded 30 s); (2) copy `wsl_twrp_build.sh` → `E:\wsl\wsl_twrp_build.sh` with LF endings, wait up to 15 min for `vsmart\device_tree_juniper\BoardConfig.mk`; (3) launch `wsl.exe -d Ubuntu2204 -u root -- bash /mnt/e/wsl/wsl_twrp_build.sh` hidden with stdout/stderr redirected, poll with 240 min timeout and 60 s heartbeat line, skip if `twrp_build_status.txt` has `rc=0` and image exists (`-ForceBuild` overrides); (4) run `verify_twrp_image.py <image> --refs vsmart\refs --devicetree vsmart\device_tree_juniper` (180 s timeout) and write `vsmart\twrp_verify_report.txt`; exit 0 only on `RESULT: PASS`. |
| 3 | WSL import + inside setup | `vsmart\wsl_setup.ps1` | Idempotent: `wsl.exe -l -q` check; if `Ubuntu2204` absent, `wsl.exe --import Ubuntu2204 E:\wsl\Ubuntu2204 E:\wsl\rootfs\ubuntu-jammy-wsl-amd64-ubuntu22.04lts.rootfs.tar.gz --version 2`; probe `bash -c "echo WSL_OK; uname -a; nproc; free -m ...; df -h /"`; base64-write `/etc/wsl.conf` (`[boot] systemd=true`, `[user] default=root`, `[interop] enabled=true appendWindowsPath=true`); base64-write `wsl_setup_inside.sh` to `/root/setup_inside.sh` and run it as one pre-quoted `bash -c` via `Start-Process -Wait`, redirecting output to `E:\wsl\wsl_setup_inside.log`. Logs everything to `vsmart\wsl_setup.log`. |
| 4 | In-distro setup | `vsmart\wsl_setup_inside.sh` | `apt-get update`, installs CORE_PKGS (build-essential, multilib, dtc, ccache, aria2, cross gcc, etc.), tries optional pkgs (`openjdk-8/11`, `python2`, `libtinfo5` … logging `PKG_OK`/`PKG_MISSING`), downloads `repo` to `/usr/local/bin/repo`, sets git user/safe.directory, prints versions, always ends with `=== WSL_SETUP_DONE <UTC> ===`. |
| 5 | TWRP build | `vsmart\wsl_twrp_build.sh` (copied to `E:\wsl\wsl_twrp_build.sh`) | Runs as root inside `Ubuntu2204` (lock `/tmp/wsl_twrp_build.lock`): installs missing packages + `dpkg --add-architecture i386`, selects OpenJDK 11, ensures `repo`; probes `/mnt/e/wsl/twrp` for exec/symlink/case and falls back to `/root/twrp`; ccache on `/mnt/e/wsl/ccache` (20G); `repo init --depth=1 -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git -b twrp-12.1` (skip if `.repo/manifest.xml`; fallback plain init); `repo sync -c -j$(nproc) --force-sync --no-clone-bundle --no-tags` (marker `.twrp_sync_done`); `cp -a` device tree → `device/vsmart/juniper` (clones `device/qcom/twrp-common` if missing); `source build/envsetup.sh`, auto `lunch` (`twrp_juniper-…`, fallback `twrp_juniper-eng`); `mka -j12 recoveryimage` (12 = min(nproc,12)); in-WSL `verify_twrp_image.py` on `out/target/product/juniper/recovery.img`; on failure deterministic `mkbootimg.py` repack → `out/target/product/juniper/twrp-3.7.1_12-juniper.img` + re-verify; if workdir was ext4 `/root/twrp`, copies image to `E:\wsl\twrp-3.7.1_12-juniper.img`; EXIT trap writes status/pointer files. |
| 6 | Offline verifier | `vsmart\verify_twrp_image.py` | Pure-stdlib gate: boot image header v0/v1/v2 vs `BoardConfig.mk`, stock recovery header, `refs/` blobs, device-tree prebuilt blobs, payload hashes/ramdisk cpio entries/page alignment/size; prints `RESULT: PASS|FAIL (n passed, m failed)`, exit 0/1/2. Also invoked by the build script inside WSL. |
| 7 | Docs | `vsmart\POST_REBOOT_RUNBOOK.md`, `vsmart\NEXT_STEPS.md` | Intended operator workflow and pre-reboot state notes. |
| — | Historical/helper files | `admin_fix_wsl.ps1/.txt` (pre-reboot feature enable + VHDX probe), `wsl_enable.wsl.ps1`/`wsl_enable.log` (DISM enable of both features), `wsl_feats.ps1`/`wsl_feats.txt`/`wsl_feats2.txt` (pre-enable feature state), `wsl_status_utf8.txt` (pre-enable `wsl --status`), `admin_enable_vdrv*.ps1/.txt`, `admin_diag4.*`, `admin_trigger_vdrv*.*`, `admin_vdrv_ioctl.*`, `vdrvroot_trigger.py`, `vdrv_ioctl_test.py` (post-reboot VHD-provider diagnostics by the main session). |

## 2. What ran after the 02:28 reboot

Boot session start `2026/12/20 02:28:59.500` (setupapi.dev.log, quoted in `admin_trigger_vdrv2.txt`).

- `02:29:45.46` — `resume_after_reboot.cmd` triggered (`resume_after_reboot.log`); deleted Startup `.vbs`; waited for LiteLLM.
- `02:30:08.03` — launched `wsl_after_reboot.ps1` (detached, minimized) and started `claude --resume`. `resume_after_reboot.log` then shows `[claude-code:unrecognized_model] {"model":"deepseek/deepseek-v4.1-flash-1214-free","query_source":"sdk"}`; no `claude exited rc=` line — the cmd and claude processes (`cmd.exe` PID 15868, `bun.exe` 16492, `claude.aot.exe` 16900) are **still running** at report time (the resumed session).
- `02:30:09`–`02:31:51` — `wsl_after_reboot.ps1` phase 1/4 (`wsl_after_reboot.log`, 29 lines, ends abruptly; no `aborted`/`done` line):
  - attempts 1–9 at 02:30:09, 02:30:21, 02:30:34, 02:30:46, 02:30:59, 02:31:11, 02:31:24, 02:31:36, 02:31:48;
  - each iteration: distro `Ubuntu2204` not registered → run `wsl_setup.ps1` (returns `exit=0 timedOut=False` in 1–3 s) → probe still fails `exit=-1` with `Отсутствует распределение с указанным именем. Код ошибки: Wsl/Service/WSL_E_DISTRO_NOT_FOUND` → sleep 10 s.
- Inside every `wsl_setup.ps1` run (`wsl_setup.log`; 9 post-reboot runs at 02:30:10, 02:30:22, 02:30:35, 02:30:47, 02:31:00, 02:31:12, 02:31:24, 02:31:37, 02:31:49):
  - `HypervisorPresent=True`, `existing distros:` empty;
  - `wsl --import ... --version 2` → `import exit=-1` with the VHDX provider error (see §3);
  - probe and `/etc/wsl.conf` write both fail with `WSL_E_DISTRO_NOT_FOUND`;
  - `running inside setup script (output -> E:\wsl\wsl_setup_inside.log)` → `inside setup process exit=-1`.
- Termination: the orchestrator log stops at attempt 9 / `02:31:51` (~1 min 45 s into a 30 min window; deadline would have been 03:00:09). Log mtimes are 02:31 and no `wsl_after_reboot.ps1` PowerShell process exists now (checked via `Win32_Process`), so the detached PowerShell was killed / its window closed, not a clean timeout. Nothing after phase 1 ever ran.
- Pre-reboot run for contrast: `wsl_setup.log` starts at `00:14:04` with the same import error (older script revision, output path `vsmart\wsl_setup_inside.log`); script was fixed at 00:59 (`POST_REBOOT_RUNBOOK.md` §5).

## 3. Where it stopped — WSL2 import failure

`wsl --import Ubuntu2204 E:\wsl\Ubuntu2204 E:\wsl\rootfs\ubuntu-jammy-wsl-amd64-ubuntu22.04lts.rootfs.tar.gz --version 2` returns exit code -1 every time:

```
Не удалось создать диск "E:\wsl\Ubuntu2204\ext4.vhdx": Не найден поставщик поддержки
виртуального диска для указанного файла.
Код ошибки: Wsl/Service/RegisterDistro/ERROR_VIRTDISK_PROVIDER_NOT_FOUND
Если эта ошибка была непредвиденной, попробуйте найти существующие проблемы или сообщить
о новой проблеме по адресу https://github.com/microsoft/WSL/issues.
```
(EN: "Could not create disk E:\wsl\Ubuntu2204\ext4.vhdx: A virtual disk support provider for the specified file was not found. Error code: Wsl/Service/RegisterDistro/ERROR_VIRTDISK_PROVIDER_NOT_FOUND".)

Follow-up probe / wsl.conf / inside-script calls all return:
`Отсутствует распределение с указанным именем. Код ошибки: Wsl/Service/WSL_E_DISTRO_NOT_FOUND` ("distribution with the specified name is absent").

Resulting artifact state:
- `E:\wsl\Ubuntu2204` does not exist; no `ext4.vhdx`.
- `E:\wsl\wsl_setup_inside.log`, `E:\wsl\wsl_twrp_build.sh`, `E:\wsl\twrp_console.log`, `E:\wsl\twrp_build.log`, `E:\wsl\twrp_build_status.txt`, `E:\wsl\twrp_final_image.txt`, `E:\wsl\twrp*` images: none exist.
- `vsmart\twrp_verify_report.txt`: does not exist.
- Only `E:\wsl\rootfs\ubuntu-jammy-wsl-amd64-ubuntu22.04lts.rootfs.tar.gz` (341 MB) and `E:\wsl\wsl1probe\` exist under `E:\wsl` (plus later probe distro, see §7).

Later diagnostics from the main session (02:37–03:12; `admin_enable_vdrv*.txt`, `admin_diag4.txt`, `admin_trigger_vdrv2.txt`, `admin_vdrv_ioctl.txt`):
- features `VirtualMachinePlatform` and `Microsoft-Windows-Subsystem-Linux` are Enabled (post-reboot), WSL 3.0.5.0 / kernel 6.18.58.1-1; hypervisor present;
- after boot `ROOT\VDRVROOT\0000` and several root buses were `CM_PROB_DISABLED` (code 22); `Enable-PnpDevice` / `pnputil /restart-device` moved vdrvroot to `CM_PROB_NONE`, `vhdmp` service is Running; `sc start vdrvroot`/driverquery OK — yet a `diskpart` "create vdisk ... type=expandable" probe on E: still fails with **"A virtual disk support provider for the specified file was not found"**, and `Services\vhdmp\Enum` is absent. `DeviceInstall`/`DsmSvc` started, IOCTL attempts to vdrvroot (`0x2D592C`, `0x2D56CC`) return err 1056/0 with no effect. So the VHD/VHDX provider path is still broken; no re-run of `wsl_after_reboot.ps1` has been recorded after 02:31:51.

## 4. What remains (stages and expected outputs)

Once WSL2 `--import --version 2` works, the remaining chain is:

1. **Rootfs import + wsl.conf + inside setup** (`wsl_after_reboot.ps1` phase 1 → `wsl_setup.ps1` → `wsl_setup_inside.sh`):
   - creates `E:\wsl\Ubuntu2204\ext4.vhdx` (distro registered in `--version 2`), writes `/etc/wsl.conf`;
   - produces `E:\wsl\wsl_setup_inside.log` ending in `=== WSL_SETUP_DONE <UTC> ===` (plus `INSIDE_EXIT=<n>`); appends `vsmart\wsl_setup.log`;
   - orchestrator requires `WSL_SETUP_DONE` in `E:\wsl\wsl_setup_inside.log` and a successful probe `wsl -d Ubuntu2204 -u root -- true`.
2. **Inputs** (phase 2): writes `E:\wsl\wsl_twrp_build.sh` (LF); validates `vsmart\device_tree_juniper\BoardConfig.mk` (already present, 5770 B, device tree materialized; `vsmart\refs` present; `vsmart\verify_twrp_image.py` present; E: 100 GB free).
3. **TWRP sync + build** (phase 3, inside distro): work dir `E:\wsl\twrp` (or `/root/twrp` fallback), ccache `E:\wsl\ccache`, outputs:
   - `E:\wsl\twrp_console.log` (stdout), `E:\wsl\twrp_console.err.log` (stderr), `E:\wsl\twrp_build.log` (tee of all steps, with `=== TWRP_BUILD_START/=== TWRP_BUILD_DONE rc=… step=… ===`);
   - `E:\wsl\twrp_build_status.txt`: `rc=`, `step=`, `workdir=`, `image_local=`, `image_windows=`, `finished=`;
   - `E:\wsl\twrp_final_image.txt` (only on rc=0 + image exists): `workdir=`, `local=`, `windows=`, `sha256=`;
   - build outputs: `<workdir>/out/target/product/juniper/recovery.img`, and if repacked `…/twrp-3.7.1_12-juniper.img`; if workdir was `/root/twrp`, copy at `E:\wsl\twrp-3.7.1_12-juniper.img`;
   - in-WSL verify output appended to `E:\wsl\twrp_build.log`.
4. **Windows verification** (phase 4): `vsmart\twrp_verify_report.txt` (image path/size, verifier exit code, full output, `FINAL: PASS|FAIL`, `verdict line: TWRP_VERIFY_PASS|FAIL`); orchestrator exits 0 only on PASS. If build fails, the same report file is written with `result: VERIFY NOT RUN (build failed)` + 40-line tail of `twrp_build.log`.
5. **Other logs**: `vsmart\wsl_after_reboot.log` (orchestrator, incl. per-minute heartbeat during build), `vsmart\resume_after_reboot.log`. After this, flashing is still gated on bootloader unlock (per NEXT_STEPS/runbook).

## 5. Stale / broken pieces in these scripts and docs

- **`wsl_setup.ps1` masks failure as exit 0.** `$ErrorActionPreference='Continue'`, import failure is only logged; script proceeds through probe/wsl.conf/inside-script (all failing) and returns 0, so `wsl_after_reboot.ps1` logs `exit=0` and retries blindly every ~12 s for 30 min without surfacing or diagnosing the import error (`ERROR_VIRTDISK_PROVIDER_NOT_FOUND`). No early `exit 1` after failed import.
- **Log encoding is mangled.** `wsl_setup.log`: pre-reboot run captured wsl.exe's UTF-16LE output as raw bytes-in-UTF-8; post-reboot runs double-encoded Russian UTF-8 via CP866 (e.g. `╨¥╨╡`), so text is unreadable without re-decoding (python cp866→utf-8 or utf-16le fix-ups). `wsl_after_reboot.log` stores the probe message after the same bad decode. `wsl_setup.ps1` does not set `WSL_UTF8=1` itself (only `wsl_after_reboot.ps1` does, inherited by child), and `admin_fix_wsl.txt`/`wsl_feats*.txt` also lose Cyrillic DISM text to `????`.
- **`wsl_setup_inside.sh` always reports done and exit 0.** No `set -e`; `apt-get update`/per-package failures are logged (`APT_UPDATE_FAILED`, `PKG_MISSING …`, `REPO_DOWNLOAD_FAILED`) but `WSL_SETUP_DONE` is printed unconditionally and the script exits 0. `Test-SetupDone` therefore only proves the script ran, not that packages installed (the build script does re-check/install mandatory packages, so this is mitigated but the gate is weak).
- **Logon auto-start is one-shot and already consumed.** `resume_after_reboot.cmd` deleted `resume_claude_vsmart.vbs` from Startup; a reboot will not restart anything automatically. The detached `wsl_after_reboot.ps1` was launched via `start /min` without any parent watching it; when it disappeared at 02:31:51 nothing logged an abort, and the orchestrator has no self-restart/watchdog. The cmd wrapper (and the claude resume) from 02:29 is still alive/waiting.
- **`resume_after_reboot.cmd` background process unmanaged:** `start "wsl_reboot" /min powershell.exe ...` opens a console window that was apparently closed/killed; a rerun should be done in a visible/independent shell (or with output redirected) and left alone.
- **`wsl_twrp_build.sh` misses the device-tree exec-bit fix named elsewhere.** `NEXT_STEPS.md` and `device_tree_juniper\README_BUILD.md` say to `chmod 755 recovery/root/system/bin/*` after copy into WSL, but the script only does `cp -a "$DEVICE_TREE_SRC" device/vsmart/juniper` and never chmods; the files on NTFS are `-rw-r--r--` (e.g. `qseecomd`, `android.hardware.keymaster@4.0-service-qti`), so the packaged ramdisk may lack exec bits (verify_twrp_image.py lists ramdisk entries, but check exec bits/decrypt checks).
- **Fallback `/root/twrp` assumes ext4 (WSL2 only).** On a WSL1 distro `/root` is `wslfs` on NTFS (case behavior/exec/mount differ; see the WSL1 probe results below: `mount --loop` not permitted, `losetup` no loop device, ext4/kernel modules unavailable), so the "fallback to ext4 /root/twrp per plan §4" guarantee does not hold under WSL1. WSL1 cannot be assumed to work for the Android 12 build.
- **`wsl_setup.ps1` `wsl -l -q` parsing:** strips NULs and trims; fine with WSL_UTF8=1, but standalone invocation without `WSL_UTF8` can produce UTF-16LE text where the `-contains $distro` check would miss a registered distro (would then retry `--import` and fail with "already exists"). Minor.
- **`wsl_after_reboot.ps1` heartbeat line** takes `Get-TailText $buildLog 1` then the last line of the split — effectively the last line; fine.
- **Docs stale:** `POST_REBOOT_RUNBOOK.md` still describes pre-reboot state ("reboot pending, E:\wsl otherwise empty") and pre-reboot `wsl --status` complains; `E:\wsl` now also contains a `wsl1probe` dir/distro created later. Manual commands in the runbook reference logs/files that do not exist yet (expected). `NEXT_STEPS.md` "Windows: features enabled, reboot pending" is stale.
- **Verify report path** is hard-coded to `C:\Program Files\Python313\python.exe` first with PATH fallback — present on this host; fine.

## 6. Exact commands an operator would run once WSL2 works

Run from normal PowerShell / PowerShell 7 (admin not required for WSL after features are enabled; elevation was only needed for DISM/PnP):

```powershell
# 0) sanity: WSL2 default version + VHDX provider works
wsl.exe --status
wsl.exe -l -v
wsl.exe --import Ubuntu2204 E:\wsl\Ubuntu2204 E:\wsl\rootfs\ubuntu-jammy-wsl-amd64-ubuntu22.04lts.rootfs.tar.gz --version 2
wsl.exe -d Ubuntu2204 -u root -- true
```

If the probe import above was run manually and succeeds, the orchestrator will see `Ubuntu2204` registered and only run `wsl_setup.ps1` for `/etc/wsl.conf` + inside setup (it skips import when the distro is listed). Single command for the whole pipeline (idempotent, resumable):

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_after_reboot.ps1
# force re-running the build even if a previous rc=0 exists:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_after_reboot.ps1 -ForceBuild
```

Manual stage-by-stage equivalent (from `POST_REBOOT_RUNBOOK.md` §4):

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_setup.ps1
Copy-Item C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_twrp_build.sh E:\wsl\ -Force
wsl.exe -d Ubuntu2204 -u root -- bash /mnt/e/wsl/wsl_twrp_build.sh
# then verify the image named by windows= in E:\wsl\twrp_final_image.txt, e.g.:
python C:\Users\Ignat\Downloads\Experiment\vsmart\verify_twrp_image.py E:\wsl\twrp\out\target\product\juniper\recovery.img --refs C:\Users\Ignat\Downloads\Experiment\vsmart\refs --devicetree C:\Users\Ignat\Downloads\Experiment\vsmart\device_tree_juniper
```

Progress checks while running:

```powershell
Get-Content E:\wsl\wsl_setup_inside.log -Tail 20
Get-Content E:\wsl\twrp_console.log -Tail 30
Get-Content E:\wsl\twrp_build.log -Tail 30
Get-Content E:\wsl\twrp_build_status.txt
Get-Content E:\wsl\twrp_final_image.txt
Get-Content C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_after_reboot.log -Tail 20
Get-Content C:\Users\Ignat\Downloads\Experiment\vsmart\twrp_verify_report.txt
```

## 7. Current state notes at report time (03:3x–03:4x)

- `wsl_after_reboot.ps1` is not running; `wsl_after_reboot.log` and `wsl_setup.log` last changed 02:31.
- The resumed claude/cmd processes from 02:29–02:30 are still alive; Startup folder has no vbs.
- Another agent registered a **WSL1** test distro between 03:33 and 03:37: `agents_out\wsl1_import.bin` says "Операция успешно завершена"; `wsl1probe` shows `VERSION 1` (later Running), `E:\wsl\wsl1probe\` holds its rootfs/fsserver/temp, and `wsl1_list.bin` before that said no distros installed. `wsl1probe` is unrelated to `Ubuntu2204` and will not be touched by the pipeline, but it is leftover state (unregister with `wsl.exe --unregister wsl1probe` if not wanted). WSL1 probe results (`agents_out\wsl1_t*.bin`): runs as root, 20 cores, ~32 GB RAM, Ubuntu 22.04.5 userspace, gcc/make work, but `mount --loop` → EPERM, `losetup` → no loop device, net access via urllib failed; i.e. WSL1 can host a userspace shell but not a real kernel/ext4 build environment.
- `admin_diag4.txt` / `admin_trigger_vdrv2.txt` show the remaining WSL2 blocker is the virtual-disk support provider (vdrvroot/vhdmp), not the WSL feature flags; until that is fixed `wsl --import --version 2` will keep failing with `ERROR_VIRTDISK_PROVIDER_NOT_FOUND`.
