# Post-reboot runbook — WSL2 setup, TWRP 12.1 build, offline verification

State before the reboot: `VirtualMachinePlatform` + `Microsoft-Windows-Subsystem-Linux` are
re-enabled (pending reboot), `E:\wsl\rootfs\ubuntu-jammy-wsl-amd64-ubuntu22.04lts.rootfs.tar.gz`
is present, `E:\wsl` is otherwise empty. Nothing in this runbook touches the phone.

## 1. Reboot Windows, then run ONE command (normal PowerShell / PowerShell 7)

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_after_reboot.ps1
```

It runs idempotently and does everything in order:

1. **WSL + setup** — polls `wsl.exe -d Ubuntu2204 -u root -- true`; if `Ubuntu2204` is not
   registered or `E:\wsl\wsl_setup_inside.log` lacks `WSL_SETUP_DONE`, runs
   `wsl_setup.ps1` (imports the rootfs to `E:\wsl\Ubuntu2204`, writes `/etc/wsl.conf`, runs
   `wsl_setup_inside.sh` → `E:\wsl\wsl_setup_inside.log`).
2. **Inputs** — copies `wsl_twrp_build.sh` to `E:\wsl\wsl_twrp_build.sh` (LF), waits up to
   15 min for `vsmart\device_tree_juniper\BoardConfig.mk`.
3. **Build** — starts `wsl.exe -d Ubuntu2204 -u root -- bash /mnt/e/wsl/wsl_twrp_build.sh`
   hidden in the background; stdout → `E:\wsl\twrp_console.log`; the build script also tees to
   `E:\wsl\twrp_build.log`. Inside the distro the script:
   - installs any missing build packages (plan §4 list, plus `dpkg --add-architecture i386`),
     selects OpenJDK 11, ensures `repo` and `git config --global safe.directory '*'`;
   - uses work dir `/mnt/e/wsl/twrp` (if that drvfs dir fails an exec/symlink/case probe it
     automatically falls back to ext4 `/root/twrp`, per plan §4);
   - `repo init --depth=1 -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git -b twrp-12.1`
     (skipped if `.repo` exists; falls back to plain `repo init` on failure);
   - `repo sync -c -j$(nproc) --force-sync --no-clone-bundle --no-tags` (skipped when
     `/mnt/e/wsl/twrp/.twrp_sync_done` marker exists);
   - copies `device_tree_juniper` → `device/vsmart/juniper` (`rm -rf` + `cp -a`), clones
     `device/qcom/twrp-common` if the manifest did not provide it;
   - `ccache` on `/mnt/e/wsl/ccache` (max 20G), `source build/envsetup.sh`, auto-detects the
     `twrp_juniper-…` lunch target (`AndroidProducts.mk` → `print_lunch_menu` → fallback
     `twrp_juniper-eng`; override with `TWRP_LUNCH`), `mka -j12 recoveryimage` (12 = plan §4 cap
     for WSL2's ~16 GB default RAM; override with `TWRP_JOBS`), `tee` to `twrp_build.log`;
   - runs `verify_twrp_image.py` on `out/target/product/juniper/recovery.img`; if that fails
     (e.g. wrong `os_version`/header fields from the 12.1 build system) it does the plan §3
     deterministic `mkbootimg.py` repack to `out/target/product/juniper/twrp-3.7.1_12-juniper.img`
     and verifies that;
   - writes `E:\wsl\twrp_build_status.txt` (`rc=…`, `step=…`) and
     `E:\wsl\twrp_final_image.txt` (`local=`, `windows=`, `sha256=`).
4. **Verify** — runs `verify_twrp_image.py <final image> --refs vsmart\refs --devicetree
   vsmart\device_tree_juniper` on Windows and writes `vsmart\twrp_verify_report.txt`
   (ends with `FINAL: PASS` or `FINAL: FAIL`). Exit code 0 only on PASS.

Expected total duration: **45–120 min** (setup 3–15 min; `repo sync` 15–60 min; first build
20–45 min; verify < 10 s). Incremental rebuild is 2–5 min.

## 2. Check progress (any terminal, while it runs)

```powershell
Get-Content E:\wsl\wsl_setup_inside.log -Tail 20      # phase 1 setup
Get-Content E:\wsl\twrp_console.log -Tail 30           # live build output
Get-Content E:\wsl\twrp_build.log -Tail 30             # same log (tee)
Get-Content E:\wsl\twrp_build_status.txt               # rc=0/step=done when finished
Get-Content C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_after_reboot.log -Tail 20
Get-Content C:\Users\Ignat\Downloads\Experiment\vsmart\twrp_verify_report.txt
```

The orchestrator also appends a one-line "build running …" heartbeat to
`wsl_after_reboot.log` every minute.

## 3. Re-running / resuming

Run the same one command again at any time:

- setup already done → skipped (probe + `WSL_SETUP_DONE` check);
- `repo init` skipped if `.repo/manifest.xml` exists; `repo sync` skipped if
  `E:\wsl\twrp\.twrp_sync_done` exists (`TWRP_FORCE_SYNC=1` inside the shell to redo);
- an unfinished build resumes because the script is idempotent (`mka` is incremental);
  concurrent runs are serialised by `flock` on `/tmp/wsl_twrp_build.lock` inside the distro;
- if `E:\wsl\twrp_build_status.txt` has `rc=0` and the final image exists, the build is
  skipped and only verification re-runs. Use `-ForceBuild` to force the build script again:
  `powershell.exe -NoProfile -ExecutionPolicy Bypass -File ...\wsl_after_reboot.ps1 -ForceBuild`.

## 4. Manual equivalent (if you want to run stages by hand)

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_setup.ps1
Copy-Item C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_twrp_build.sh E:\wsl\ -Force
wsl.exe -d Ubuntu2204 -u root -- bash /mnt/e/wsl/wsl_twrp_build.sh
python C:\Users\Ignat\Downloads\Experiment\vsmart\verify_twrp_image.py E:\wsl\twrp\out\target\product\juniper\recovery.img --refs C:\Users\Ignat\Downloads\Experiment\vsmart\refs --devicetree C:\Users\Ignat\Downloads\Experiment\vsmart\device_tree_juniper
```

If the build script repacked or fell back to ext4, the image to verify is the `windows=` path
in `E:\wsl\twrp_final_image.txt`.

## 5. Notes / changes made

- `wsl_setup.ps1` fixed (real bug): `Start-Process -ArgumentList @(... 'bash','-c', "<long
  pipeline>" ...)` joins args with spaces without quoting, so the base64 write +
  `wsl_setup_inside.sh` command would never have executed. It now passes one pre-quoted
  argument line (`-d <distro> -u root -- bash -c "<insideCmd>"`), removes any stale
  `E:\wsl\wsl_setup_inside.log` before running, and logs the correct output path.
- `wsl_twrp_build.sh` default work dir is `/mnt/e/wsl/twrp` as requested, but it probes that
  directory for exec / symlink / case-sensitivity support and falls back to ext4 `/root/twrp`
  (plan §4: "Put sources under ~/twrp (ext4, never /mnt/c)") if the probe fails; in that case
  the final image is copied to `E:\wsl\twrp-3.7.1_12-juniper.img` for Windows verification.
- `wsl_setup_inside.sh` was not modified; `wsl_twrp_build.sh` installs anything it missed.
- After PASS, flashing is still gated on unlocking the bootloader (plan §5/§6) — not part of
  this runbook.
