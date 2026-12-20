# debug_state.md — project ledger (goal / done / falsified / open)

Updated: 2026-12-20 ~22:05 local (UTC+5). Owner: Ignat.

## Session goal (active, from /goal)

"https://github.com/HyperRamzey/Root-My-Galaxy-Payloads/ и https://github.com/HyperRamzey/Root-My-Galaxy/ склонируй и посмотри тут исходники и улучши временный рут. а так же поставь докер или всл2 и собери тврп и эксплоит на анлок бутлоадера и проверь что всё работает. начинай собирать девайс три используя рут. используй до 32 агентов"

User follow-ups (2026-12-20 ~15:10):
- User rebooted and replaced the WSL distro: **WSL2 Debian forky** is installed now (was WSL1 Ubuntu probe).
- "resume 32 agents and run ida disasm: use wsl2 not wsl1 debian forky and reverse engineer with Ida dumped kernels and such things; git clone and analyse [both Root-My-Galaxy repos]".
- "setup git repo for this project and push it public on my gh already authorized".
- "sudo password is root; setup agents.md file with brief session info and setup debug_state.md with info about this project session goal/whats done/falsified/etc ledger".
- ~16:00: "rresearch any way we can make a semi permanent root as hyperramzey repo does it with auto reinstall and head controller like kernelsu".

End state wanted: bootloader unlock proven working (or the blocker precisely named), TWRP 12.1 image built for `juniper` and verified, temporary root improved, project public on GitHub, phone alive.

## Status ledger (as of 2026-12-20 21:25)

### Done / verified (evidence in repo / on disk)

- **Temp root v4** (r2_12) — `root\exploit\vsmart_kgsl_root_v4.c` → `root\exploit\juniper_root_v4` (1,447,832 B, md5 d9f011945ee5d6b6ae679a8a5639d8d4, zig cc 0 warnings; v3 untouched). Protocol 3 (`bad request header ... ver=2` for v3 clients), oom_score_adj=-1000 on daemon+standby, standby auto-promotion, NPROC-aware spray, 2 reclaim rounds (`JUNIPER_RECLAIM_ROUNDS` 1..5), 60 s child wait + abort cleanup, `ping/status/version/stop` subcommands, kernel guard 4.14.117-perf. On phone as `/data/local/tmp/juniper_root` and `_v4`.
  - Verified 16:20–16:35 (boot_id df7201fe-…): ROOT_OK, protocol-3 suite, standby failover (`kill -9` → promotion), clean stop, oom_score_adj=-1000.
  - Same-boot re-run limitation confirmed 16:27–17:02: after several runs/stop the reclaim stops landing (`Reclaim incomplete task=0x0`) for v4 and v3 → **reboot the phone** and run again (17:08 reboot → fresh boot_id e208bca1-…; v4 run on fresh boot succeeded round 1, daemon 21614 + standby 21615).
  - **Post-fastboot re-root 21:15–21:17**: phone booted from fastboot (boot_id **4524ef1a-f863-45ca-af20-cee2bf17ae17**, 21:14:49), `/data/local/tmp/juniper_root` (v4) → `ROOT_OK`, `RC=0`, daemon pid **21883** + standby **21888**, `su -c 'id; getenforce'` → uid=0(root) / Permissive, `status`: daemon=alive uid=0 euid=0 version_ok=1, sentinel_boot_match=1. Log on phone `/data/local/tmp/v4_postfb.log`.
- **TWRP 12.1 built + verified (WSL2 Debian forky)** — r2_01. Image `E:\wsl\twrp-3.7.1_12-juniper.img`, 36,098,048 B, sha256 f87282a54aec373c3a054551cc73813f68d372eed68bfcf2afc6f909b478171a. Build rc=0 (13:09:32Z–13:26:32Z, repack 13:50–13:52Z), verifier exit 0 `RESULT: PASS (45 passed, 0 failed)` (`twrp_verify_report.txt` FINAL: PASS, `TWRP_VERIFY_PASS`). Repack patches `second_addr` to stock 0x00f00000; verifier ramdisk entry `sbin/recovery` → `system/bin/recovery` (both gate/repack artifacts, not image defects). WSL distro provisioned (`wsl_debian_provision.sh`), JDK 11 = Temurin 11 in /opt/temurin11 (forky has no openjdk-11).
- **Pre-unlock backups on E:** `E:\vsmart_userdata_backup\media_20261220.tar` (5,768,672,256 B) and `data_nomedia_20261220.cpio` (12,632,677,252 B); earlier `refs\backup\` 23 partition files with SHA256SUMS `--verify` OK (recovery, boot, dtbo, vbmeta, misc, persist, metadata, modemst1/2, fsg, fsc, oeminfo, frp, devinfo, super_head_4MiB.bin, text dumps). Stale truncated leftovers on E: `userdata_20261220.tar`, `userdata_20261220_v2.tar`, `tar_stderr.log` (ignore/delete).
- **Windows raw-USB fastboot works**: 18d1:d00d bound to WinUSB (Zadig, elevated PS; logs `root\tools\zadig_step*.log`, `winusb_probe.log`); `root\tools\fastboot_rawusb.py` (76 unit tests) + `root\tools\fastboot_live.py` (121 tests OK in `test_fastboot_live.py`) with fixed VID/PID 18d1:d00d and single-command CLI `cmd`.
- **Unlock — fastboot RX overflow: bug live-verified; calibration sweep MISSED (blocker below)**.
  - Live session log `root\tools\....agents_outfastboot_livelive_session.log` (mangled name from backslash --log), evidence dir `agents_out\fastboot_live\`.
  - 19:08:34 preflight: `getvar:all` 190 vars, unlocked: no, serialno/model/max-download-size (804263936)/battery-soc-ok PASS; `oem get_bk_log` → FAIL "kernel addr not correct." (expected without kernel; bklog_raw.log, bl_log.bin saved). `refs/backup/proc_iomem.txt`: System RAM 0x80000000–0x13fffffff (3 GiB, 1 GiB above 4 GiB).
  - 19:11:16 **phase1 PASS**: shot N=0x100010, RX='getvar:max-download-size' → reply OKAY 804263936 (overflow path confirmed live).
  - 19:13:01–19:23:24 **Oracle A sweep**: i=0..8191, C=0x100018+0x80*i (forged head command node {next=0,name=0,len=0}, N=0x100000+C+0x14, RX='00001000') → **every shot FAIL unknown command**, rc=5 "CAP reached C=0x200018 with no hit". Window bytes [0x100000, 0x20002C) of RX now zeroed in that boot's RAM (gone after reboot).
  - 21:09:12 post-sweep preflight (same boot, before reboot): `getvar:all` **190 vars**, unlocked: no, all checks PASS → var list + command list fully intact after zeroing 1 MiB of the window; 20:24–20:25 probes `getvar:serialno`→1387a80d0013, `getvar:kernel`→uefi.
- **Heap-layout verdict (why Oracle A missed)** — DxeCore pool allocator re-verified in IDA (002_pe32.bin, `sub_EB74` CoreAllocatePoolI): block size align8(size)+0x28, payload = block+0x18, class table `word_21882` (0x80..0x7480, 12 entries; small path iff sub_F020(size+0x28)<7 i.e. size ≤ 0xa58), page-granular small pool with per-memtype global free lists (class-0 request checks list 0, else walks classes 1..6 and takes the first non-empty block whole, carving the remainder); large path = AllocatePages(AllocateAnyPages) → top-most conventional memory anywhere. ABL `sub_1D14` → gBS->AllocatePool(EfiBootServicesData) (verified via disasm).
  - ABL pool allocations between the 1.5 GiB download buffer (DB) and RX: ~190 var nodes (24 B), 25 command nodes (32 B), 85 superblock temp buffers `sub_1D14(sector_size)` (4096 B → 2 pages each, leaked, inert), FRP temp, 2 late vars, UsbDeviceDxe descriptor pool blobs, 48 B uncached-allocator node.
  - **Case A** (conventional RAM above 4 GiB exists): all pool goes above 4 GiB → window = 16 KiB UsbDeviceDxe control buffer (inert, never read) + first 14.98 MiB of download buffer (staging data).
  - **Case B** (pool below 4 GiB): fresh pool pages descend from DB base (block top 0xFFD59000 or 0x100000000); the 190+25 small nodes are class-0/1 allocations that DxeCore serves from free blocks left in **old DXE pool pages near block_top 0xFFD59000** (global free lists; one fresh 0x80-class page leaves 0xF80 free in bigger classes) → also outside the window (window top ≈ block_top − 1.5 GiB + 16 MiB). Only the 2-page superblock temps (and maybe a few late fresh pages) would be in the window; they are inert.
  - Either case: **ABL var/command nodes and the uncached-allocator node are not inside the overflow window**; the entire plausible fresh-pool region in case B (P' ≤ ~0xAA000 temps + small pages ≈ 0xB5000 from X+0x105000 -> ≤ X+0x1BA000) was covered by the sweep range [0x100000, 0x200000].
- **vb_dxe / devinfo**: r2_22 — SCM security state `S` (SIP 0x2000404); `need_rpmb = (S & 0x47)==0x40`, `secure = (S & 0x67)==0x40`. Device is `secureboot=yes` ⇒ Class A ⇒ RWDeviceState uses keymaster 0x202 (read) / 0x203 (write) via Qseecom "keymaster" RPMB **only**; devinfo-partition branches (sub_288C / sub_2A28 → sde39) unreachable; `refs/backup/devinfo.img` all zeros; `vendor.sys.wt_rpmb_status=1`. `sub_22A08` unlock setter needs Reset_State (keymaster 0x10E) == 0; boot re-init `sub_22F28` on magic mismatch sets unlock = (Is_Device_Secure()==0) = 0 on retail.
- **UsbfnDwc3Dxe gates (this session)**: `sub_2478` (UsbfnConfigureEnableEndpoints) only calls `sub_83F4`+`sub_7F28`(→`sub_F32C` descriptor buffer) when byte `*(inst+0xDD0)` != 0; that byte is set only in `sub_154C` CreateUsbfnInstance from UEFI **variable "U"** (gRT->GetVariable(name="U", guid unk_18028, size 1)) — absent on stock ⇒ 0 ⇒ SET_CONFIGURATION does not allocate via sub_F32C. EP rings: `sub_4278` (sub_F32C(0x50,0x10) if ring ptr at +1584==0) called from `sub_692C` ← `sub_6580` during transfer setup (cached per EP). Normal fastboot traffic after the sweep kept working → consistent with pool nodes not being in the window.
- **GitHub public repo** — https://github.com/Ignat-hi/vsmart-juniper-unlock (PUBLIC, branch `main`), HEAD `06ecec47` (387 files, 16.86 MB; excludes firmware/tools/dumps/refs\backup/3rd-party clones/IDA DBs/binaries/logs). Report `agents_out\r2_30_git_publish.md`. This checkpoint (r2_01/11/12/20/21/22/41/60/61/62, debug_state, fastboot_live.py + tests, twrp_verify_report.txt, session evidence txt) is being committed next.
- **CVE-2021-1931 public record mining** — r2_71 `agents_out\r2_71_cve1931_writeups.md` (625 lines; host-only, phone untouched). Exactly three published endgames exist and **all need something live in the window `[RX+0x100000, RX+0x1000000)`**: (A) old layout — ABL PE copied at a fixed offset after RX (SDM660 0x100000, KEY2 0x101000, PTP 0x403000, Yoshino ~0xF45000, Tama ~0x3FA000), overwrite with padding + patched stock PE, no address leak; (B) SM8150 "separate heap" (aomsin2526 + kaeru-shigure) — ABL above 4 GiB unreachable, corrupt live `RPMBListenerParams`/`RPMBProtocol` fn-ptrs in adjacent heap1 → write primitive → fake cmdlist → real unlock fn; needs static per-fw addresses (UART/crash log); (C) Quest — downgrade to vulnerable firmware + copy-of-ABL. **No published technique works on an inert window** (juniper verdict stands). Leak tricks: xperable PIE self-locating payload + hijacked FAIL reply (needs code exec first); PTP crash-oracle brute force; aomsin crash-PC UART read; kaeru `strncmp` byte oracle (needs write primitive); nobody leaks addresses via `getvar`. **No public SM6125/trinket ABL memory map or load address; no public juniper/SM6125 attempt; Qualcomm QPSS 2022 (Wade) states an SD665 replication of the SDM660 overflow "was not effective".** Also noted: keys neither in KEY2's `bootmode` persistence nor Quest's `flash:unlock_token` transfer (OEM-specific); downgrade impossible (A-only, no pre-fix juniper build). Scratch `agents_out\_r2_71_scratch\` (gitignored).
- **Semi-permanent root research** (user question ~16:00): r2_60 (RMG-style auto re-root), r2_61 (KernelSU-like controller), r2_62 (web). Key findings: no KernelSU-family on Linux 4.14 without rebuilding boot.img (KernelSU 0.9.5 last non-GKI; KernelSU-Next pruned 4.x; SukiSU-Ultra/Nova need builtin branch; BakaSU/ReSukiSU manual hook 3.4–6.18; late-load LKM GKI 5.10+ only); practical auto re-root = BOOT_COMPLETED/LOCKED_BOOT_COMPLETED receiver re-running the exploit binary (in-app via nativeLibraryDir / targetSdk ≤28, or loopback ADB 127.0.0.1:5555; Android 10 adbd reads persist.adb.tcp.port at start; adb_keys persists; untrusted_app may open /dev/kgsl-3d0 per AOSP app.te); userspace su manager/controller possible.

### Falsified / dead ends (do not redo)

- **WSL1 path** (Ubuntu 22.04 `wsl1probe`): repo sync HTTP 429; no loop devices; case-insensitive fs. Gone. Do not go back to WSL1.
- **WSL2 `--import` failure chain** (vdrvroot/vhdmp/virtdisk; CM_PROB_NEED_RESTART) — moot after user reboot; scripts kept for reference only.
- Fastboot `oem unlock`/`flashing unlock` etc. without auth — none exists (r2_21/22: VSM auth gate, server dead).
- **Android-side devinfo write**: dead — vb_dxe Class A never touches devinfo partition (keymaster RPMB 0x202/0x203 only); devinfo all-zero; `secureboot=yes`.
- **Fastboot overflow → ABL pool nodes (Oracle A/B/C plan)**: blocked — nodes are not in the overflow window (see heap-layout verdict); live sweep of window [0x100000, 0x200000] missed (8192 probes) and lists stayed intact. No address leak of X/B_ABL found (`oem get_bk_log` gives XBL/kernel pointers only; getvar has no addresses).
- SET_CONFIGURATION → `sub_F32C` on stock: gated off by UEFI variable "U" = 0.
- `unreal` MCP server is off (ECONNREFUSED) — ignore.
- New-boot-only root: same-boot re-run of the KGSL exploit after stop/several runs fails reclaim (`Reclaim incomplete task=0x0`); reboot first.

### Open / in flight

- **r2_70 (launched ~21:14, still running, asked to wrap up 22:03)**: mine the CVE-2021-1931 exploit repos cloned to `refs\cve_2021_1931_repos\` (j4nn_xperable, markutell_Maybe-xperable-, ss2552_xperable, darknight1050 quest unlockers, QuestStack, BotchedRPR_kibo, FakeShell KEY2, stanw47 Key2 research, aomsin2526 Xperia 5 PoC) → report `agents_out\r2_70_cve1931_repos.md` (not written yet). r2_71 done (write-ups) — see Done list; conclusion: no published endgame works on an inert window.
- Semi-permanent root: implementation of auto-reinstall (BOOT_COMPLETED receiver / loopback adbd) + userspace su manager not built yet (design in r2_60/61/62).
- Commit + push this checkpoint (authorized).
- Optional cleanup: stale E: tar files; close IDA databases (448514be9802 DxeCore 002_pe32.bin, 1c50faa3857c abl_pe.efi.i64, 090b9e1851af 175_pe32.bin.i64); stale background bash task b60tr1ctx (elevated Zadig probe).

### Key facts / commands

- adb: `C:\Users\Ignat\Downloads\fffffffdf\platform-tools\adb.exe`, `MSYS_NO_PATHCONV=1`, `| tr -d '\r'`; device serial `BKG00129482`; fastboot serial `1387a80d0013`, USB 18d1:d00d.
- Fastboot live driver: `root\tools\rawusb_venv\Scripts\python.exe -I -X utf8 fastboot_live.py [--log <fwd-slash-path>] preflight|phase1|oracle-a|oracle-b|oracle-c|endgame|cmd <cmd>`.
- Build root exploit: `root\tools\zig-x86_64-windows-0.14.1\zig.exe cc -target aarch64-linux-musl -static -O2 -g -Wall -Wextra -o juniper_root_v4 vsmart_kgsl_root_v4.c -lpthread`.
- `wsl.exe -d Debian -u root -- bash -lc '...'`, `WSL_UTF8=1`; TWRP image `E:\wsl\twrp-3.7.1_12-juniper.img`.
- Python: `-I -X utf8`; reports `agents_out\r2_<NN>_<name>.md`.

## Event log (this session, local time)

- 04:16–04:54 — vdrvroot/vhdmp root-cause work → reboot needed.
- ~05:00–15:00 — (user) rebooted; installed Debian forky WSL2; WSL2 works.
- 15:13 — probe Debian forky OK. 15:20 — phone daemon dead. 15:35 — AGENTS.md + debug_state.md; round-2 agent fan-out.
- 15:45 — phone re-rooted; 15:40–16:20 — r2_40, r2_50 (digest), r2_10 (RMG app), r2_30 (git publish, HEAD 06ecec47).
- 16:04 — v4 built (`juniper_root_v4`, md5 d9f01194…), 0 warnings; 16:20–16:35 v4 verified on phone (daemon 30085 + standby 30086, full protocol-3 suite, failover, stop).
- 16:27–17:02 — same-boot re-run fails (`Reclaim incomplete task=0x0`; v4 ×4 rounds, v3) → reboot needed.
- 17:08:51 — `adb reboot` → boot_id e208bca1-…; 17:09–17:12 v4 fresh-boot run OK (daemon 21614 + 21615).
- ~17:10–19:00 — r2_11 (RMG payloads), r2_12 (v4), r2_20 (kernel IDA: A5 kernel is the running one), r2_21 (ABL endgame IDA), r2_22 (XBL/QSEE/vb_dxe IDA), r2_41 (fastboot live prep), r2_60/61/62 (semi-permanent root) reports written.
- 18:09–18:26 (13:09–13:26Z) — TWRP 12.1 built in WSL2 Debian (rc=0); 18:50–18:52Z repack; 18:56Z verify PASS 45/45.
- ~18:20–18:30 — userdata backups to E: (media tar 5.77 GB, data cpio 12.63 GB).
- 18:43:30 — phone rebooted into fastboot; 18:53–19:05 WinUSB/Zadig bind of 18d1:d00d (elevated PS; logs).
- 19:08:34 — preflight (190 vars, unlocked no, oem get_bk_log FAIL kernel addr). 19:11:16 — phase1 PASS (N=0x100010 → OKAY 804263936).
- 19:13:01–19:23:24 — Oracle A sweep i=0..8191 (C=0x100018..0x1FFFF98): all FAIL unknown command → rc=5 cap, no hit.
- 20:24–20:25 — probes getvar:serialno (OKAY 1387a80d0013), getvar:kernel (OKAY uefi).
- ~20:30–21:05 — DxeCore pool allocator + UsbfnDwc3Dxe gating re-verified in IDA; heap-layout verdict written (window inert; nodes out of window).
- 21:09:12 — post-sweep preflight: getvar:all 190 vars intact, unlocked no (evidence agents_out/fastboot_live/post_sweep_1mib/).
- 21:12:24 — `fastboot_live.py cmd reboot` → OKAY; phone booted Android 21:14:49 (boot_id 4524ef1a-…).
- 21:15–21:17 — v4 exploit run (`/data/local/tmp/v4_postfb.log`): ROOT_OK RC=0, daemon 21883 + standby 21888; su uid=0 / Permissive; status OK. Phone usable with temp root.
- ~21:14 — launched r2_70 (CVE-2021-1931 exploit repos) and r2_71 (write-ups) research agents (host-only, phone untouched).
- ~21:55 — r2_71 completed → `agents_out/r2_71_cve1931_writeups.md`: no published technique works on an inert window; SD665 replication "not effective" (QPSS 2022); no public SM6125 map/attempt.
- ~22:03 — messaged r2_70 to wrap up and write `r2_70_cve1931_repos.md` with what it has.
