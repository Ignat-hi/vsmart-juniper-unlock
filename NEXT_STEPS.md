# State / next steps (written 2026-12-20 02:18, just before the Windows reboot)

## Done

- **Temp root v3** (v2.3 design) working live on the phone (BKG00129482, boot_id df7201fe-...):
  `vsmart\root\exploit\vsmart_kgsl_root.c` / `juniper_root_v3`, pushed to `/data/local/tmp/juniper_root`
  (and `/data/local/tmp/juniper_root_v3`). Daemon on abstract socket `juniper_rootd`, uid 0,
  SELinux permissive, fscrypt session keyring intact. See `root\exploit\TEMP_ROOT_v3_NOTES.md`.
  - Verified: su stdin/stdout/stderr/exit code/env/cwd/--hex/idempotent; write in /data/local/tmp
    and /data/local; keyprobe (fscrypt search + create OK); daemon `kill -9` clean (dmesg unchanged).
  - `root\exploit\cred_refcount_analysis.md`: verdict — v2.3 in-place cred patch + fork is refcount-safe.
  - Note: the phone's daemon is RAM-only; reboot of the phone loses it (re-run `juniper_root_v3`).
- **Pre-unlock backups**: `vsmart\refs\backup\` — 23 files verified (SHA256SUMS.txt, `--verify` OK):
  recovery, boot, dtbo, vbmeta, vbmeta_system, misc, persist, metadata, modemst1/2, fsg, fsc, oeminfo,
  frp, devinfo (+gzip), super_head_4MiB.bin, text dumps. Script `root\tools\backup_pre_unlock.sh`.
- **TWRP device tree**: `vsmart\device_tree_juniper\` (49 files, 13 MB; `verify_device_tree.py` 52/52 PASS;
  `README_BUILD.md`). Needs `chmod 755 recovery/root/system/bin/*` after copy into WSL (build script/README).
- **Windows**: VirtualMachinePlatform + WSL features enabled, reboot pending. Rootfs tarball at
  `E:\wsl\rootfs\ubuntu-jammy-wsl-amd64-ubuntu22.04lts.rootfs.tar.gz`. E: 101 GB free, 32 GB RAM, 20 threads.
- **Auto-start after logon** (installed): Startup `resume_claude_vsmart.vbs` → runs
  `vsmart\resume_after_reboot.cmd` hidden, which: deletes the Startup vbs (one-shot), waits for LiteLLM
  health, starts `wsl_after_reboot.ps1` (WSL2 setup + TWRP 12.1 sync/build + verify, log
  `vsmart\wsl_after_reboot.log`, report `vsmart\twrp_verify_report.txt`), then runs
  `claude --settings settings.deepseek.json --resume 9937747f-... -p "<continue prompt>"` appending to
  `vsmart\resume_after_reboot.log`.
- **Unlock research**: `root\abl_dec\` — fastboot has no unauthenticated unlock command; raw-USB overflow
  tool `root\tools\fastboot_rawusb.py` (venv `root\tools\rawusb_venv\Scripts\python.exe`, 76 unit tests OK);
  design doc: `root\abl_dec\agent_exploit_design.md` (agent UNLOCK-DESIGN, finished 02:26).
  Design summary: the ABL fastboot bulk-OUT buffer overflow (N = 0x100000 + L) is real and gives a
  linear overwrite window after the 1 MiB RX buffer; address-free calibration oracles A/B/C are
  designed (find O24, find X, leak B_ABL); persistence via `oem off-mode-charge`/charger-screen
  (`sub_228F8` → `sub_17E98(1)` → devinfo). **Endgame (write to unlock byte 0x6A985 preserving
  magic) is NOT solved statically** — live phases 1–3 (harmless `getvar:version` shot + Oracle A/B
  scans) are the next experiment; the endgame needs in-session work (allocator-node ring write
  reaches 0x6A985 but destroys the magic → reboot re-init depends on secure state; var-node read;
  gadget hunt with B_ABL). See §5/§6 of the design for exact shots, expectations, stop conditions,
  rollback (reset only; no flash writes during experiments).

## Next

1. After logon: watch `vsmart\wsl_after_reboot.log` / `E:\wsl\twrp_build.log` (build 45–120 min);
   `vsmart\POST_REBOOT_RUNBOOK.md` explains status files and resume.
2. Read `root\abl_dec\agent_exploit_design.md`; if it is sound, test the unlock exploit on the phone:
   - phone currently in Android, root daemon alive until phone reboot;
   - `adb reboot bootloader` then run the raw-USB steps from the design (Windows libusb sees the phone
     in adb mode as 18d1:4ee2; fastboot mode VID/PID per `fastboot_rawusb.py`).
   - NOTE: phone stays rooted until the phone is rebooted; the unlock test itself needs fastboot.
3. Once TWRP image verified (`twrp_verify_report.txt` FINAL: PASS) and bootloader unlocked: flash TWRP,
   verify boot to recovery, then optionally flash patched boot (root) etc. per plan.
4. Phone-side checks after any reboot: root is lost; re-run `/data/local/tmp/juniper_root` (v3) on the
   phone (takes ~1 min; if `Reclaim incomplete: task=0x0`, `adb reboot` and run again).

## Key facts

- adb: `/c/Users/Ignat/Downloads/fffffffdf/platform-tools/adb.exe` with `MSYS_NO_PATHCONV=1`, `tr -d '\r'`.
- Build root exploit: `root\tools\zig-x86_64-windows-0.14.1\zig.exe cc -target aarch64-linux-musl -static -O2 -g -Wall -Wextra -o juniper_root_v3 vsmart_kgsl_root.c -lpthread`.
- Python: use system `python` (without `-I`) for pyelftools; use `py -3`/`python` on Windows.
- The `unreal` MCP server is off (editor not running) — ignore ECONNREFUSED.

## Update 2026-12-20 03:46 (post-update session; 32 background agents launched)

- Phone re-rooted after its reboot: `/data/local/tmp/juniper_root` run at 03:21 (v3, daemon pid 21120, uid=0, SELinux Permissive); `su -c id` verified.
- WSL2 import still fails (`ERROR_VIRTDISK_PROVIDER_NOT_FOUND`), root cause under investigation (vdrvroot/vhdmp).
- **WSL1 works**: `wsl --import wsl1probe E:\wsl\wsl1probe ...tar.gz --version 1` OK in 53 s (Ubuntu 22.04.5,
  kernel 4.4.0-26100-Microsoft, wslfs case-sensitive, no loop devices). `build-essential zip unzip` + gcc/make OK.
- **TWRP build launched in WSL1** at 03:45:45 local: `wsl.exe -d wsl1probe -u root -- bash /mnt/c/Users/Ignat/Downloads/Experiment/vsmart/wsl_twrp_build.sh`
  (background id bolplgrdf; log E:\wsl\twrp_build.log, status E:\wsl\twrp_build_status.txt). workdir fell back to /root/twrp (wslfs).
  Patched wsl_twrp_build.sh: added `chmod 755 device/vsmart/juniper/recovery/root/system/bin/*` after copy.
- Agents reporting to `vsmart\agents_out\NN_*.md`.
