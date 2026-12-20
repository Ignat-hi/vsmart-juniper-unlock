# debug_state.md — project ledger (goal / done / falsified / open)

Updated: 2026-12-20 ~15:35 local (UTC+5). Owner: Ignat.

## Session goal (active, from /goal)

"https://github.com/HyperRamzey/Root-My-Galaxy-Payloads/ и https://github.com/HyperRamzey/Root-My-Galaxy/ склонируй и посмотри тут исходники и улучши временный рут. а так же поставь докер или всл2 и собери тврп и эксплоит на анлок бутлоадера и проверь что всё работает. начинай собирать девайс три используя рут. используй до 32 агентов"

User follow-ups (2026-12-20 ~15:10):
- User rebooted and replaced the WSL distro: **WSL2 Debian forky** is installed now (was WSL1 Ubuntu probe).
- "resume 32 agents and run ida disasm: use wsl2 not wsl1 debian forky and reverse engineer with Ida dumped kernels and such things; git clone and analyse [both Root-My-Galaxy repos]".
- "setup git repo for this project and push it public on my gh already authorized".
- "sudo password is root; setup agents.md file with brief session info and setup debug_state.md with info about this project session goal/whats done/falsified/etc ledger".

End state wanted: bootloader unlock proven working (or the blocker precisely named), TWRP 12.1 image built for `juniper` and verified (`twrp_verify_report.txt` FINAL: PASS), temporary root improved, project public on GitHub, phone alive.

## Status ledger (as of 2026-12-20 15:35)

### Done / verified (evidence in repo)

- **Temp root v3** (v2.3 design) — `root\exploit\vsmart_kgsl_root_v3.c` → `juniper_root_v3` (aarch64 static, zig 0.14.1).
  Installed on phone as `/data/local/tmp/juniper_root` (+ `_v3`). RAM-only (lost on phone reboot), always safe to re-run.
  KGSL UAF → task_struct reclaim → PTE alias window → in-place cred patch (keeps session_keyring) → fork root daemon
  on abstract socket `juniper_rootd`, SELinux permissive, client `juniper_root su -c 'cmd'`.
  Verified 2026-12-20 03:21 (boot_id df7201fe-…): `su -c id` uid=0, write tests, keyprobe, exit codes, idempotent re-run.
  Notes: `root\exploit\TEMP_ROOT_v3_NOTES.md`. Cred refcount analysis: `root\exploit\cred_refcount_analysis.md` (v2.3 safe).
- **Pre-unlock backups** — `refs\backup\` 23 files, `SHA256SUMS.txt` `--verify` OK (recovery, boot, dtbo, vbmeta, misc, persist, metadata, modemst1/2, fsg, fsc, oeminfo, frp, devinfo, super_head_4MiB.bin, text dumps).
- **TWRP device tree** — `device_tree_juniper\` (49 files, 13 MB; `verify_device_tree.py` 52/52 PASS; `README_BUILD.md`).
- **Unlock static research** — `root\abl_dec\`: fastboot has no unauthenticated unlock command; ABL fastboot bulk-OUT buffer overflow (N = 0x100000 + L) is real; address-free calibration oracles A/B/C designed; persistence via `oem off-mode-charge` charger-screen (`sub_228F8` → `sub_17E98(1)` → devinfo). Raw-USB tool `root\tools\fastboot_rawusb.py` (venv `rawusb_venv`, 76 unit tests OK). Design: `root\abl_dec\agent_exploit_design.md`. **Endgame not solved statically yet.**
- **WSL2 Debian forky** — user-installed; probe 15:13 OK: `Debian GNU/Linux forky/sid`, kernel 6.18.58.1-microsoft-standard-WSL2, 20 cores, 16 GB RAM, 956 GB free on `/dev/sdd`, `/mnt/c`, `/mnt/e` mounted. systemd=true in /etc/wsl.conf. **Bare install**: git/gcc/python3/curl etc. are NOT installed yet (apt works, Debian forky/sid sources).
- **Root-My-Galaxy + Root-My-Galaxy-Payloads** — cloned at `refs\Root-My-Galaxy` (HEAD c563e57) and `refs\Root-My-Galaxy-Payloads` (HEAD 7ab885d); round-1 reviews exist (`root\exploit\agent_app_review.md`, `agent_app_review_digest.md`, `agent_payloads_review.md`, `agents_out\11_rmg_repos.md`).
- **Kernel dumps** — `root\dump\vmlinux.elf` (38 MB ELF, `Linux version 4.14.117-perf+ (vsmart@VSM-BUILD-SVR23) (clang 8.0.12 …) #1 SMP PREEMPT Wed Oct 21 21:00:51 +07 20…`, sections `.kernel .kernel2 .bss .symtab .strtab .rela.dyn`), `kernel.raw` (32 MB), `kernel.bin` (11 MB); `root\firmware\boot.img`, `boot_kernel.raw/.bin`, `vmlinux_a5.elf`.

### Falsified / dead ends (do not redo)

- **WSL1 path** (Ubuntu 22.04 distro `wsl1probe`): TWRP build died at `repo sync` with Google HTTP 429/RESOURCE_EXHAUSTED; WSL1 has no loop devices and a case-insensitive wslfs. `wsl1probe` is gone; `wsl --list -v` shows only `Debian` (v2). Do not go back to WSL1.
- **WSL2 `--import` failure chain (vdrvroot/vhdmp/virtdisk)** — root cause found: vhdmp control extension byte +216 = 1 (pending PnP query-remove) → `VhdmpiIncrementDriverUserCount`→0 → `STATUS_INVALID_DEVICE_STATE` 0xC0000184 → win32 22. Earlier FsDepends-as-DLL check: 0xC000010E was accepted; the temporary `FsDependsAlt.sys` ImagePath trick let vdrvroot enumerate the MsVhdHba PDO. `pnputil /restart-device` then stuck at CM_PROB_NEED_RESTART / CM_PROB_DRIVER_FAILED_PRIOR_UNLOAD → reboot was required. **Now moot** (reboot done, Debian WSL2 works). Scripts kept for reference only: `vdrvroot_query.py`, `virtdisk_test.py`, `probe_*.py`, `admin_*.ps1` (do not spend time on vdrvroot/vhdmp anymore).
- Wrong vendor GUID assumption in early probe (`…715a66345b34`) — real VIRTUAL_STORAGE_TYPE_VENDOR_MICROSOFT bytes: `ec4a98ec f9a0 e947 901f7141 5a66345b`.
- Fastboot `oem unlock`/`flashing unlock` etc. without auth — no unauthenticated unlock command found.
- TWRP build with the old WSL1 logs: `E:\wsl\twrp_build.log` / `twrp_build_status.txt` (`rc=1 step=repo sync`) are from the failed WSL1 attempt, not valid anymore; `E:\wsl\twrp` is empty.
- `wsl_after_reboot.ps1` / `resume_after_reboot.cmd` → `resume_claude_vsmart.vbs` (Startup) — the one-shot resume was consumed on the 02:29 logon; Startup folder has no resume VBS now (only `SleepOnLan.lnk`).
- `unreal` MCP server is off (ECONNREFUSED) — ignore.

### Open / in flight (round 2 agents, 2026-12-20 ~15:40+)

- Debian WSL2 provisioning + TWRP 12.1 build + `verify_twrp_image.py` gate → `twrp_verify_report.txt` FINAL PASS.
- Root-My-Galaxy / -Payloads deep analysis + "improve temp root" proposals.
- IDA RE of dumped kernel (`vmlinux.elf` etc.), ABL unlock endgame, XBL/QSEE secondary.
- GitHub public repo setup + push (as `Ignat-hi`).
- Phone temp root: daemon died (`vsmart root daemon unavailable: Connection refused`, 15:20) while phone was NOT rebooted (uptime ~49922 s, boot_id df7201fe-…). Re-run `/data/local/tmp/juniper_root` (exploit mode) to re-root; if `Reclaim incomplete: task=0x0` → `adb reboot` then run again.
- Unlock live test (fastboot raw-USB phases 1–3) — preparation only until endgame is solved.

### Key facts / commands

- adb: `C:\Users\Ignat\Downloads\fffffffdf\platform-tools\adb.exe`, `MSYS_NO_PATHCONV=1`, `| tr -d '\r'`.
- Build root exploit: `root\tools\zig-x86_64-windows-0.14.1\zig.exe cc -target aarch64-linux-musl -static -O2 -g -Wall -Wextra -o juniper_root_v3 vsmart_kgsl_root.c -lpthread`.
- `wsl.exe -d Debian -u root -- bash -lc '...'`, `WSL_UTF8=1`; `-u sanjxz` + `echo root | sudo -S ...` for the user.
- Python: `-I -X utf8` (isolated ignores PYTHON* env), or plain `python` when pyelftools needed.
- Reports: `agents_out\r2_<NN>_<name>.md`.

## Event log (this session, local time)

- 04:16–04:54 — vdrvroot/vhdmp root-cause work, pnputil restart/remove/enable experiments → device stuck CM_PROB_DRIVER_FAILED_PRIOR_UNLOAD; reboot needed.
- ~05:00–15:00 — (user) rebooted; installed Debian forky WSL2; WSL2 works.
- 15:13 — probe Debian forky via `wsl.exe -d Debian -u root` OK (WSL_OK, 20 cores, 956 GB free).
- 15:20 — phone: `juniper_root su -c id` → "vsmart root daemon unavailable: Connection refused".
- 15:35 — AGENTS.md + debug_state.md written; round-2 agent fan-out.
