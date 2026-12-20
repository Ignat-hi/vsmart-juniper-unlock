# r2-50 — Round-1 integration digest (condensed for the round-2 plan)

Date: 2026-12-20 (written after the 15:35 round-2 fan-out). Scope: condense the 32 round-1 reports
listed in the task (24 in `agents_out\`, 6 in `root\abl_dec\`, 2 in `root\exploit\`) into digests,
one consolidated TODO, and the gaps vs the current round-2 plan.
Read-only: no phone, no commits/pushes. All paths relative to `C:\Users\Ignat\Downloads\Experiment\vsmart\`
unless absolute.

**Live state observed while writing** (`stat`/peek, read-only):
- `wsl_probe2.sh` (15:21) → WSL2 **Debian forky** probe script in workspace; `debug_state.md` (15:27) records it works.
- `agents_out\r2_40_run1.log` (mtime **15:35:30**) shows a **successful** `juniper_root` v3 run on the phone:
  `RACE_WON attempt=1 … TASK_FOUND pid=12310 … CRED_PATCH_CONFIRMED … SELINUX_PERMISSIVE_CONFIRMED … ROOT_OK … ROOT_DAEMON_DETACHED`.
  So the phone re-root from the "Open / in flight" list appears already done by round-2 agent 40; the
  `debug_state.md` 15:20 line ("daemon died, Connection refused") is superseded by that log.
- No `.git` / `.gitignore` exists in the workspace; no `r2_*.md` reports exist yet (only `r2_40_run1.log`).

---

## 1. Per-report digests

### 1.1 Host / WSL2 / Windows (all now OBSOLETE — reboot ~05:00 + Debian WSL2 fixed the blocker)

- **`03_pnp_forensics.md`** — PnP forensics of `vdrvroot`/`vhdmp`/`FsDepends` for the VHDX failure. Root cause: binaries/INFs intact and signed, but `vhdmp` had been manually `sc start`ed without a PnP child, is `NOT_STOPPABLE`, so vdrvroot's enumeration returns `0xC000010E`/1056 (`STATUS_IMAGE_ALREADY_LOADED`); secondary: `Services\vdrvroot\StartOverride\0 = 3` (effective Demand Start, base Start=0). The one discriminating experiment was a clean reboot with no manual `sc start vhdmp` — which is what happened at ~05:00 and WSL2 now works. Only lingering optional cleanup: clear `vdrvroot\StartOverride`.
- **`04_wsl_state.md`** — Elevated WSL state at 03:45: features enabled, WSL 3.0.5.0, `WslService` running; `wsl --import --version 2` still failed `ERROR_VIRTDISK_PROVIDER_NOT_FOUND`; recommended staying on WSL1 `wsl1probe`. **Stale**: `wsl1probe` and the Ubuntu2204 import chain no longer exist; Debian WSL2 works.
- **`05_web_wsl.md`** — Web research on 0xC03A0014: no Dec-2026 Windows known issue; ranked causes R1–R4; untried fixes F1–F10 (`sfc /scannow` + `DISM /RestoreHealth` had one confirmed success in WSL #40167; in-place repair fixed the closest bug #13504); `EnableVhdopDriver` is an opt-in second VHD bus flag (not a fix); WSL 2.7.8 MSI bug ruled out. **Stale** for our host (moot after reboot); useful only if VHDX breaks again.
- **`07_qemu_plan.md`** — QEMU/WHPX fallback plan. Premise correction: `HypervisorPresent=True` ≠ WHPX usable — the `HypervisorPlatform` optional feature was **Disabled** (needs admin + reboot); QEMU not installed; TCG fallback 3–6× slower. **Obsolete** now that WSL2 works.
- **`08_wsl1.md`** — WSL1 probe: no loop devices (`losetup`/`mount -o loop` fail), no real `mknod`, no systemd, emulated 4.4 kernel, `wslfs` rootfs case-sensitive but `/mnt/c` `/mnt/e` DrvFs `case=off`. **Stale** (`wsl1probe` gone); surviving lesson: never build on `/mnt/*`, and `E:\wsl\twrp_build.log` (`rc=1 step=repo sync`) is from this dead attempt — do not read it as current status.
- **`09_vm_alternatives.md`** — Non-WSL inventory: VMware Workstation 17.5 installed (best alternative, needs WHP under the active hypervisor), VirtualBox 7.2.22 installed but broken (`VBoxSDS` 1053, mixed binaries), Docker/Hyper-V absent, WHP disabled. Optional today: `ROOT\VMWARE\0000/0001` and `ROOT\NET\0004` (ZeroTier) are still disabled (see 27).
- **`10_rootfs.md`** — Ubuntu 22.04 jammy WSL rootfs tarball valid for `wsl --import` (systemd=true, root default, ~1.1 GB uncompressed). **Stale**: unused now; `E:\wsl\rootfs\ubuntu-jammy-*` (~326 MiB) is leftover.
- **`27_history.md`** — The four ROOT devices were disabled before the Win10→Win11 in-place upgrade (2026-09-13 preserved disabled state); nothing re-disables them; `StartOverride` present on ~58 drivers system-wide; VMnet1/VMnet8/ZeroTier still disabled. **Mostly moot**; optional cleanup only.
- **`28_restore_plan.md`** — Restore decision tree: step 1 clean reboot (already done, worked); do NOT hand-create `Services\vhdmp\Enum`, do NOT `pnputil /delete-driver` inbox vhdmp, do NOT `wsl --set-version wsl1probe 2`. **Superseded** entirely.
- **`31_update_logs.md`** — Dec 19/20 servicing did NOT touch vhdmp/vdrvroot; KB5137282 is the .NET rollup; the Dec LCU KB5135566 and preview KB5143899 both failed `0x800F081F` on pre-existing CSI store corruption (3 corrupt payloads, 0 repaired). Action (low priority): `DISM /Online /Cleanup-Image /RestoreHealth` + `sfc /scannow` never tried; future LCUs may keep failing.
- **`26_pipeline.md`** — Reconstructed the pre-reboot chain (`wsl_after_reboot.ps1` → `wsl_setup.ps1` → `wsl_twrp_build.sh` → `verify_twrp_image.py`); it died in phase 1 on the VHDX import; orchestrator/`wsl_setup.ps1` hardcode distro **`Ubuntu2204`** and jammy rootfs; `wsl_setup.ps1` masks failures as exit 0; `resume_after_reboot` logon trigger consumed; log encoding mangled. **Stale** for the import path, but the `wsl_twrp_build.sh` stages/outputs it documents are still the build contract. **Conflict**: its claim that `wsl_twrp_build.sh` lacks `chmod 755 recovery/root/system/bin/*` is stale — the script (mtime 04:06, line 307) now does exactly that chmod.

### 1.2 TWRP / device tree / kernel artifacts

- **`21_twrp_research.md`** — TWRP 12.1 research. Key corrections: manifest is `platform_manifest_twrp_aosp` branch `twrp-12.1` (not `_omni`); the manifest already syncs `device/qcom/common` + `device/qcom/twrp-common` @ `android-12.1` (README_BUILD's CaptainThrowback `android-10` clone note is stale); TeamWin trees use branch `android-12.1`; lime is SM6115 not SM6125. Host packages/pitfalls written for **Ubuntu 22.04** (Python3, in-tree JDK11, `libncurses5`/`libtinfo5`, `git://` dead). Juniper risk checklist C.9 (first boot, post-unlock): no `BOARD_AVB_ENABLE`, no `system.prop`/`sys.usb.controller` or `androidboot.usbcontroller`, no `TW_USE_FSCRYPT_POLICY=2`/`TW_FORCE_KEYMASTER_VER`/`TW_PREPARE_DATA_MEDIA_EARLY`, no `BOARD_HAS_LARGE_FILESYSTEM`, `/sdcard1`+`/usb-otg` non-standard names, `/vendor/firmware_mnt` vs `/firmware`. Action: build as-is first; keep C.9 for TWRP bring-up after unlock.
- **`18_dt_verify.md`** — Audit of `device_tree_juniper/verify_device_tree.py`: 52/52 PASS, genuinely useful, but confirmed false positives (commented-out makefile lines, `;slotselect` in `twrp.flags`, `/data` fstype/mount-opts changes, stray files all still PASS) and workspace-conditional skips (standalone copy drops to 51 checks). Action: fix §3–4 items (parse twrp.flags tokens properly, validate `mnt_flags`/fstype, count `root/device` files, fail on missing files, compute "refs resolved").
- **`20_twrp_verify_audit.md`** — Audit of `verify_twrp_image.py` (621 lines). **R1 CRITICAL (proven)**: a 12 MB image with a 192-byte gzip ramdisk of 5 empty cpio entries passes `RESULT: PASS (45 passed)`; cpio modes/uid/content ignored, decrypt is a name regex, no `recovery.fstab` content check, no TWRP identity, header `id` unverified, BoardConfig-only anchors, trailing garbage OK, gzip ratio unbounded. Note: the script does **not** print `FINAL: PASS` (the orchestrator wraps it). Action: apply §5.1–5.7 fixes (~70 lines) and add a cpio exec-bit check before any "FINAL: PASS" is trusted.
- **`22_ksrc.md`** — **No kernel source tree** for 4.14.117 exists locally; `root/ksrc` is 14 flattened files of which only 9 are usable (4 `a14_*` are 2-byte failures, `include_linux_thread_info.h` is a GitHub 429 HTML page); `root/qsee/tree.txt` is a path listing of an SM8150 OnePlus tree (no juniper, no contents); no defconfig (`config.gz` = running-kernel config); only compiled DTB/DTBO blobs. TWRP needs no kernel source (prebuilt kernel). Kernel RE must use `root/dump/vmlinux.elf` (symtab/strtab), `root/firmware/vmlinux_a5.elf`, `config.gz`.
- **`23_blobs.md`** — Blob audit: 36 proprietary/prebuilt files, 12.6 MB (11 prebuilts 12.02 MB: `Image.gz`, trimmed `dtbo.img`, 9 DTBs; 25 ELFs 1.19 MB); 0 missing/empty; all binary-valid; 52/52 PASS. Notes: 4 `recovery/root/system/bin/*` ELFs have no exec bit on NTFS (chmod 755 now done by `wsl_twrp_build.sh:307`); `08.dtb` (173 B) is load-bearing (index 7 = trinket); tree-root copies of fstab/twrp.flags are dead weight (edit canonical `recovery/root/system/etc/*`); no `proprietary-files.txt`.
- **`24_dt_compare.md`** — `device_tree_extracted` (live-phone survey dump, not buildable) vs `device_tree_juniper` (hand-built TWRP tree, buildable): zero shared paths. Conflicts/notes: SD node `mmcblk0p1` (tree) vs `mmcblk1p1` (report says stock recovery fstab / `stock_recovery_notes.md` recommends `mmcblk1p1`); `/persist` vs `/mnt/vendor/persist`; AVB flags dropped; dynamic sizes corrected to A5; `device_tree_extracted/props` are `juniper_open` not the phone's `juniper_rus` (use `refs/backup/getprop.txt`). Action: settle SD/OTG nodes on device before trusting external storage in TWRP.
- **`30_web_juniper.md`** — Public record: **no** public TWRP/ROM/device tree/kernel source/unlock for juniper; VinSmart exited May 2021, unlock servers dead; only firmware dump `THE-Neutron/vsmart_juniper_dump`. The relevant public vuln class is **CVE-2021-1931** (Qualcomm ABL fastboot RX overflow; affected list includes SD665/QCM6125/QCS6125; edk2 fix `0727b7b`; public exploits exist on other Qualcomm devices — Pen Test Partners SD660 write-up + 7 GitHub repos) — corroborates our local RE. Stock dump confirms `recovery.fstab`; SD is SDHCI `4784000.sdhci` (so `mmcblk0p1` is natural); OTG `sdg1` unverified; stock vold mounts `/storage/usbotg`. Action: mine the public CVE-2021-1931 exploits for endgame ideas.
- **`25_phone_facts.md`** — Fact sheet: Vsmart Joy 4 `juniper`, SM6125 trinket, Android 10/API 29, build `V441E_RUS_U_A5_201208` (2020-12-08), kernel 4.14.117-perf+, **A-only** (no slots), 85 partitions, locked (`unlocked:no`, `secure:yes`), `devinfo` all zero, `oeminfo` = `RUS`, `misc` = `bootonce-bootloader`. Three serials: fastboot `1387a80d0013`, Android `BKG00129482`, PCB `S02F010660001404`. Traps: `refs/_vbmeta*.img` are **A3**, phone's are `refs/backup/vbmeta*.img` (A5); `vbmeta.size=9024` = 3-blob chain; extracted props are `juniper_open`.

### 1.3 Backups / tools

- **`15_backup_verify.md`** — PASS: 23/23 sha256 OK, 5/5 gzip OK, 54 MiB, device locked at capture (flash.locked=1, green), serial BKG00129482. Action: none; treat `refs\backup` as read-only and **never push** (personal device partitions).
- **`14_fastboot_tool.md`** — Audit of `root\tools\fastboot_rawusb.py` (903 lines, 76 unit tests OK offline; `overflow` gated by `--i-understand-risk`). Live-use caveats: default `--fill 0x41` pads an embedded getvar with `'A'` → **always `--fill 0`**; no ZLP (refuses `N%512==0` unless `N==0x1000000`); hard-coded VID:PID `18d1:4ee7` (verify with `list`; design template says `18d1:d00d`); needs WinUSB/libusbK binding (Zadig admin if not); uncaught `USBError` tracebacks; `overflow` exits 0 on `<timeout>` (inspect the printed tag); no reset/re-enum (one CLI call per shot); 15 s timeout per 64 KiB chunk (16 MiB = 256 writes).

### 1.4 ABL / unlock (`root\abl_dec\`)

- **`agent_abl_vuln_findings.md`** — PRIMARY: after every fastboot reply in command mode, `sub_37808` re-arms a **16 MiB** bulk-OUT into the **1 MiB** RX buffer `qword_6B378`; locked, unauthenticated, repeatable, up to ~15 MiB linear heap overflow; no heap bounds/cookies/PAC/CFI. Auth gate is sound (same `AsciiStrnCmp` for deny and dispatch); no other parser bug. Unauthenticated persistence: `oem enable/disable-charger-screen` / `oem off-mode-charge` → `sub_228F8` → VB write (`byte_6A987` only) persists the whole 0x6A978 block. Exploit routes A–D sketched; direct handler overwrite blocked by `W0∈{0,1}` ABI constraint. (Routes A/C refined away by heap-layout + exploit-design.)
- **`agent_exploit_design.md`** — Design doc; corrections: low RX anchor is **`0x9FE52000`** (not 0x9FF42000; high world `0xA00F9000`), DxeCore pool page allocator (payload = page+0x18, 0x80 classes), dispatcher length cap `0xf4240` (longer = assert deadloop), flash handler re-checks lock. **Endgame NOT solved statically**: no verified one-shot write to `byte_6A985`; ranked path = calibration Oracles A/B/C → Strategy A arbitrary read or Strategy B allocator-node corruption → ring write at `B_ABL+0x6A980` / gadget hunt with known `B_ABL`. Persistence chain: set `byte_6A985` in RAM (magic intact) → `oem off-mode-charge <v≠current>` → devinfo persisted; boot `sub_22F28` re-derives if magic is corrupted. Live plan §5: Phase 0 baseline + `oem get_bk_log`; Phase 1 harmless trigger proof `N=0x100010`; Phase 2 Oracle A (`C=0x100018`, step 0x80, cap 0x200000); Phase 3 Oracle B (X lattice).
- **`agent_fastboot_reach_findings.md`** — 25 registered commands; dispatcher gate runs before list walk; `erase:`, `set_active`, `flashing get_unlock_ability` always denied; `flash:` denied locked; `flashing unlock/lock` always denied and unregistered. **No command sequence reaches `sub_22A08`/VB unlock without a VSM session** (`dword_73850==1` only after `VsmVerifySession`; UI `sub_1D130` path unreachable from the fastboot menu kind 6). Ungated locked-reachable state changes: charger-screen/off-mode-charge (`sub_17E98(1)`), display-panel override, `vsm get-session` (state 2 only), `continue` (AVB), `reboot*` (misc write).
- **`agent_heap_layout_findings.md`** — RX/TX 1 MiB each, top-down from the highest conventional block below 4 GiB; `max-download-size:804263936` → block `0x7FD59000`, download buffer `0x5FE03000`, 16 KiB control buffer just before RX. Window content depends on unresolved **case A** (pool above 4 GiB → nothing useful in the 15 MiB window) vs **case B** (pool below → fastboot var-node pool pages + 48-byte allocator node at `X+0x100000`). No function pointers/EFI_EVENT in window; TX is the immediate neighbour. Victim ranking: var nodes (arbitrary read via `getvar all`) > allocator node > nothing. **Conflict**: its anchor `0x9FF42000` is superseded by the design-doc correction `0x9FE52000`.
- **`agent_leak_findings.md`** — Determinism: **yes** (no ASLR in XBL/EDK2, static memory map, deterministic allocator) → one-time calibration suffices. No fastboot leak of ABL base found (ABL's load address goes to UART/status-code table only); `oem get_bk_log` dumps 1 MiB from PA `0x62000000` (BLLG header holds XBL/kernel pointers at +0x08/+0x48/+0x50, not ABL base) — capture once when a fastboot session is allowed. `/dev/mem` absent, `logfs` is empty FAT12; partial overwrite is technically possible but not established.
- **`agent_vsm_auth_findings.md`** — VSM auth cannot be bypassed/forged: `flashing unlock/lock` unconditionally denied; `vsm unlock/lock/erase` require `VsmVerifySession` (RSA-2048 over a per-session digest from device RNG + challenge, bound to session id/hash/time, plus AVB vbmeta check; hard-coded VinSmart CA cert); state machine 0→2 on `get-session`, 2→1 only after full verify; `force` parsed only after verify; replay window ≤1 h in-session. Consequence: the only road to unlock is memory corruption (the overflow).

### 1.5 Temp root / RMG (`root\exploit\`, `agents_out\11`, `12`)

- **`11_rmg_repos.md`** — Root-My-Galaxy (Kotlin app, Samsung Fold5 SM-F946B only, minSdk 33) + Root-My-Galaxy-Payloads (CVE-2026-43499 chain, su_daemon, KernelSU). **Portable**: reliability discipline R1–R10 — probe-child with timeout around risky window derefs, retry-safety classification (clean vs dirty failure), readback-verified restore + terminal latch, idempotence gate = fresh sentinel **and** live ping, boot_id-scoped artifact cleanup, CPU pinning + waker, env-tunable timing knobs, slabinfo-sized spray; protocol deltas (PTY mode with 5th `io` fd, `set_root_env` parity, total request deadline). Do not port: Samsung offsets/tables, KernelSU machinery, the app, checked-in keystore; `docs/oem-unlock-f946b-audit.md` is a cautionary model (verify no boot-time token re-derivation / wipe-on-unlock-change before writing `byte_6A985`). Caveats: squashed history, binaries not rebuildable, Apache-2.0 top-level + KernelSU GPL.
- **`12_root_review.md`** — Review of `vsmart_kgsl_root.c` v3 (2074 lines): design sound, no high-severity bug, 21 findings. Top reliability issues: **#1** selected child waits 10 s but parent worst case `pte_window_open` is 12.8 s + 0.9 s → can patch the cred of an exited/reallocated task (fix: 60 s wait + `abort` flag); **#2** on failure the selected/daemon child is not killed, keeps the listener fd → immediate re-run fails `EADDRINUSE`; **#3** "Reclaim incomplete" is terminal (20 attempts only retry the KGSL race) and spray ignores `RLIMIT_NPROC=13681`; **#4** 8-byte heap OOB read in vestigial UDP-storage scan (delete ~300 lines); **#8** SELinux confirmation false-fails if `/sys/fs/selinux/enforce` unreadable; **#11** `LD_*` passed into root shell; **#12** `O_NOFOLLOW` missing; **#13** `root_daemon_alive()` accepts a bare `'A'` (spoofable, version-blind); **#14** client retries 10 s even on `ECONNREFUSED`; #9 zombies; #17 argv validation. §3 has concrete diffs; §6 test matrix; P0 = diffs 3.1, 3.2, 3.5, delete dead code.
- **`cred_refcount_analysis.md`** — v2.3 in-place cred patch + fork is **refcount-safe** (exit_creds = 2 puts; plain fork → `prepare_creds` private copy, usage 2; `session_keyring` key_get/key_put balanced; daemon kill safe, live-verified). `init_cred.usage=4` explained; v1/v2.1 `init_cred` swaps superseded and unsafe. Residual risks: sanity doesn't assert `usage==2`; `cred->user` stays the uid-2000 `user_struct` (RLIMIT_NPROC accounting only); bypasses `commit_creds` side effects; non-atomic writes guarded by release/acquire stage; calibration `0x40080000+slide` assumption validated by readback.
- **`agent_app_review_digest.md`** — RMG app/payloads review for v2. Portable: PTY mode, `set_root_env` parity, total request deadline, liveness semantics (`btime`/`boot_id`), supervisor pattern, app Design A/B pieces. P0 if an app-domain launch is ever done: accept launcher uid in `serve_connection` (else `'D'` → `root_daemon_alive` says not alive → `EADDRINUSE`), trust the kernel-SID child's SELinux confirmation when enforce is unreadable, scrub `LD_*`, compute spray headroom from `RLIMIT_NPROC`. Warnings: do not port KernelSU / CVE-2026-43499 offsets / `setxattr` in UMH / `setresuid(0,0,0)`; keep abstract socket `@juniper_rootd`; client-side `SO_PEERCRED` is not root proof; static ELF cannot be `dlopen`ed.

---

## 2. Consolidated TODO (highest value first)

### P0 — on the critical path to the goal

1. **Verify/repeat phone root and find out why the daemon died at 15:20** (phone not rebooted, same boot_id).
   `r2_40_run1.log` (15:35) already shows `RACE_WON attempt=1 … ROOT_OK` — confirm on phone with
   `juniper_root su -c id`; update `debug_state.md`. Investigate the death: `logcat`/LMK, `juniper_root_diag.log`;
   add `oom_score_adj = -1000` write after the daemon forks; treat a sentinel whose `boot_id` matches but
   whose ping fails as stale (clean it). Also note review #2: a failed run can leave the listener bound → `EADDRINUSE`.
2. **TWRP 12.1 build in WSL2 Debian forky** — run `wsl_twrp_build.sh` **directly** in Debian
   (`wsl.exe -d Debian -u root -- bash /mnt/e/wsl/wsl_twrp_build.sh`; copy script to `/mnt/e/wsl/` first with LF);
   the `wsl_after_reboot.ps1`/`wsl_setup.ps1` orchestrator is hard-wired to `Ubuntu2204` and dead — do not use it.
   Script workdir probe will pick `/root/twrp` (ext4) over `/mnt/e/wsl/twrp` (DrvFs case=off) — good; ccache/logs on `/mnt/e/wsl`.
   **Before/at the package step, check Debian forky availability of the mandatory list** (see Gap G1).
   Poll `E:\wsl\twrp_build.log`, `twrp_build_status.txt`, `twrp_final_image.txt`.
3. **Harden `verify_twrp_image.py` before any "FINAL: PASS" is trusted** — apply audit 20 §5.1–5.7:
   full cpio entry parse (modes/types/content, exec bit on `init`/`sbin/recovery`/`system/bin/*`), require
   `system/etc/recovery.fstab` + compare `twrp.flags`, concrete decrypt binaries instead of the name regex,
   TWRP identity/version check, header `id` = SHA1 digest check, kernel anchor to `root/firmware/boot_kernel.bin`
   sha256, zero-pad/trailing-byte rule, gzip/size caps.
4. **Temp-root v3.1 hardening (review 12 P0 + RMG-portable ideas)** — bug #1 (60 s child wait + `abort` flag),
   #2 (kill selected/daemon child + waitpid before closing listener on failure), #3 (return a distinct
   "reclaim incomplete" code and retry race+reclaim in-process; RLIMIT_NPROC-aware spray with logged
   `requested/created/rlimit`), #4 (delete the vestigial UDP scan), #8 (SELinux fallback when enforce unreadable),
   #11 (`unsetenv` LD_*/MALLOC_* in the worker before exec), #13 (`--ping` liveness returning version/uid instead of
   bare `'A'`), #14 (client 1 s connect retry, poll timeouts), #12 (`O_NOFOLLOW`), #9 (poll+reap workers), #16/#17.
   Then borrow RMG reliability items: probe-child wrapper for risky PTE-window derefs, readback-verified
   `pte_window_close`, sentinel-only-after-live-ping, boot_id-scoped cleanup, CPU pinning + waker, `--status`/`--version`.
   Rebuild with zig 0.14.1 (`ZIG_LIB_DIR` or cwd=workspace) → verify on phone → update `TEMP_ROOT_v3_NOTES.md`.
5. **ABL unlock endgame** — still the real blocker (static endgame unsolved). Next: (a) mine the public
   **CVE-2021-1931** exploits (Pen Test Partners SD660 write-up + the 7 GitHub repos listed in 30 §6.1) for
   endgame techniques/victim objects; (b) continue IDA on the "gadget hunt with known B_ABL" and Strategy A/B
   (allocator node → ring write); (c) check the boot-time re-init trap (`sub_22F28`) and whether `sub_18630()`
   can return 0; (d) fastboot live-test **Phase 0 + Phase 1 only** first (see item 6).
6. **Fastboot live-test prep (Phase 0/1, zero address knowledge)** — put phone in fastboot, run
   `rawusb_venv\Scripts\python.exe fastboot_rawusb.py list` (confirm VID:PID `18d1:4ee7`; WinUSB binding),
   `getvar all` (compare `fastboot_getvar_all.txt`), `oem device-info` (expect unlock flag 0), capture
   `oem get_bk_log` (`bl_log.bin`; record BLLG header pointers +0x08/+0x48/+0x50). Then Phase 1 model shot:
   `overflow --size 0x100010 --cmd 'getvar:version' --fill 0 --i-understand-risk` → expect normal `OKAY<version>`;
   if reset/disconnect, stop and analyse. Only after that Oracle A (`C=0x100018` …) — never before the hole in item 5 has a follow-up.
7. **Git publish (`Ignat-hi`, public)** — no round-1 report covers this; no `.git`/`.gitignore` exists yet (see Gap G3).
   `git init`, write a curated `.gitignore`, set repo-local identity, commit, `gh repo create --public --source . --push`
   (never push `refs\backup`, OTA/firmware, toolchain, kernels, third-party clones unless intended).

### P1 — needed for a complete, trustworthy result

8. **Fix `fastboot_rawusb.py` live-use pitfalls** (audit 14 §9): change default `--fill` to 0 (or refuse the
   getvar default), add ZLP for `N%512==0`, allow VID:PID override/scan, catch `USBError` in the CLI, make
   `overflow` exit non-zero on `<timeout>`, add a `reset`/re-enumerate helper, document WinUSB binding.
9. **Device-tree C.9 items for TWRP first boot (post-unlock)** (21): add `system.prop` with `sys.usb.controller=4e00000.dwc3`
   and crypto/gatekeeper props (ginkgo reference), decide `BOARD_AVB_ENABLE`, `TW_USE_FSCRYPT_POLICY := 2`,
   `TW_FORCE_KEYMASTER_VER`, `TW_PREPARE_DATA_MEDIA_EARLY`, `BOARD_HAS_LARGE_FILESYSTEM := true`; verify USB gadget
   (`init.recovery.usb.rc`), `/firmware` vs `/vendor/firmware_mnt`, and the **SD node conflict** (`mmcblk0p1` per 30
   vs `mmcblk1p1` per 24/stock notes) and OTG `sdg1` + TWRP names `/external_sd` `/usb_otg` on device.
10. **Fix `verify_device_tree.py` false positives** (18) so it cannot pass a corrupted tree.
11. **Docs/ledger sync**: update `debug_state.md` (WSL2 Debian works, r2_40 root result, new reports), mark
    `POST_REBOOT_RUNBOOK.md`, `NEXT_STEPS.md`, `wsl_after_reboot.ps1`, `wsl_setup.ps1`, `wsl_setup_inside.sh`,
    `resume_after_reboot.*`, `E:\wsl\twrp_build.log` (WSL1 `rc=1`) as stale/archive; note `README_BUILD.md`
    qcom-tw-common correction (21 premise 4); optionally `wsl --unregister wsl1probe` if still registered.
12. **Optional Windows cleanup** (low priority): clear `HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot\StartOverride\0=3`;
    re-enable `ROOT\VMWARE\0000/0001` and `ROOT\NET\0004` if VMware networking/ZeroTier is ever wanted;
    run `DISM /Online /Cleanup-Image /RestoreHealth` + `sfc /scannow` for the CSI store corruption that made
    KB5135566/KB5143899 fail `0x800F081F`.

### P2 — nice to have, not on the critical path

13. Android-10 auto-root app (~300-line Java, Design A from `agent_app_review_digest.md`) with its P0 items applied.
14. Interactive PTY mode, `--status`/`--version`, structured exit codes, keyring/FBE self-check (review 12 P2).
15. Kernel RE side quests from `vmlinux.elf`/`vmlinux_a5.elf` + `config.gz` (e.g. SELinux/oom symbols, AVB chain details).

---

## 3. What the round-2 plan might be missing (gaps & conflicts)

- **G1 — Debian forky is not Ubuntu 22.04.** Every build document (21, 26, 29) and the scripts were written
  for jammy/`Ubuntu2204`. `wsl_twrp_build.sh` has `openjdk-11-jdk` in the **mandatory** apt list (dies if
  unavailable on forky/sid — AOSP 12.1 uses the in-tree JDK 11 anyway, so demote it to optional), plus
  `gcc-multilib`/`g++-multilib`/`libc6-dev-i386` (`dpkg --add-architecture i386` + forky's gcc-15 multilib),
  `schedtool`, `android-sdk-libsparse-utils`, `libtinfo5`/`lib32z1-dev`/`lib32ncurses-dev` (optional) — verify
  each on forky before a 30-minute sync; `python-is-python3` and libtinfo.so.5 (clang) are the known pain
  points. `wsl_after_reboot.ps1` phase 1–2 cannot be reused as-is (it waits for `Ubuntu2204` and the jammy rootfs).
  Also confirm `/root` inside WSL2 Debian is ext4 with the full ~956 GB free (it was reported as `/dev/sdd`).
- **G2 — The verify gate is weaker than "FINAL: PASS" sounds** (audit 20 R1: an arbitrary/broken ramdisk
  passes). Hardening it is a prerequisite to trusting the build result, and no round-2 item lists it.
- **G3 — Git publish hygiene is uncovered by any report and unprepared in the workspace.** No `.git`, no
  `.gitignore`, no git identity (`gh` = Ignat-hi only). Must exclude at least: `root\firmware\` (5.2 GB OTA +
  stock images), `root\tools\` (410 MB zig + venv), `root\dump\` (410 MB kernel dumps), `refs\backup\`
  (personal device partitions), `refs\Root-My-Galaxy*` (third-party clones, 59 MB), `agents_out\*.txt` raw logs
  (e.g. `10_rootfs_list.txt` 2.5 MB, `03_pnp_forensics.txt` 160 KB, `31_update_logs.txt` 197 KB,
  `twrp_build_stdout.log`), `agents_out\wsl1_*.bin` / `04_raw_*.bin` / `wdf_src` / `wdf_repo` /
  `_web_vdrvroot_scratch`, `root\abl_dec\logfs_full.bin` (8 MB) + `.head.bin`, `root\exploit\*.log` +
  binaries, `root\Pixel4XL_GPU_TempRoot\` (third-party repo), `apps\`, `Settings.apk` (57 MB), `screen*.png`,
  `__pycache__`, `fq\`, `config.gz`; decide whether the 13 MB device-tree blobs and `agents_out` reports are
  published (blobs are vendor-proprietary from the OTA; personal backup must never be pushed).
- **G4 — Daemon-death root cause is unassigned.** `debug_state.md` records the daemon dying with the same
  boot_id; no report explains it. Check logcat/LMK, the diag log, and consider `oom_score_adj=-1000` + a
  "sentinel valid only with live ping" rule (also fixes the spoofable bare-`'A'` liveness check).
- **G5 — ABL endgame has no concrete next attack.** The round-2 plan says "ABL IDA RE", but the design doc's
  ranked list ends at "gadget hunt with B_ABL — open". The public CVE-2021-1931 exploits (same bug class on
  Qualcomm ABL) are the obvious untapped source; fastboot live tests currently prove only trigger + oracle
  calibration, not unlock.
- **G6 — TWRP runtime correctness is untestable while locked.** C.9 items (USB/USB controller, FBE flags,
  external SD/OTG names, AVB) are deferred until unlock; the plan should list them as known follow-ups rather
  than expect a bootable TWRP from the first build.
- **G7 — Windows health/cleanup leftovers**: CSI corruption (`0x800F081F`) will keep breaking future LCUs
  until DISM/SFC is run; `vdrvroot\StartOverride` and the 3 still-disabled devices remain (optional).
- **G8 — State sync**: `debug_state.md` (15:20 "daemon died") contradicts `r2_40_run1.log` (15:35 `ROOT_OK`);
  no round-2 report besides that log exists yet. Update the ledger before the next fan-out so agents don't
  redo the re-root.
- **G9 — No kernel source exists**; if any round-2 task expects to build the kernel, add KSU, or patch kernel
  source, it is impossible locally (only `vmlinux.elf`/`vmlinux_a5.elf` + `config.gz` + 9 usable `ksrc` files).
- **G10 — Conflicts to resolve explicitly**: heap-layout anchor `0x9FF42000` vs corrected `0x9FE52000`
  (use the correction); SD node `mmcblk0p1` (tree/30) vs `mmcblk1p1` (24/stock notes); `README_BUILD.md`
  qcom-tw-common android-10 clone note vs manifest's `android-12.1`; report 26's missing-chmod claim vs
  the current script (chmod present at line 307); `device_tree_extracted` props (`juniper_open`) vs the
  phone's `juniper_rus`.

---

## 4. Quick stale/obsolete index

| Item | Status |
|---|---|
| 03, 04, 05, 27, 28, 31 (vdrvroot/vhdmp forensics, restore plan) | OBSOLETE — reboot + Debian WSL2 fixed it; keep only: no manual `sc start vhdmp`, `EnableVhdopDriver` is not a fix, optional `StartOverride` cleanup, CSI corruption note |
| 07 QEMU/WHPX, 08 WSL1, 09 VM alternatives, 10 jammy rootfs, 29 WSL1 build research | OBSOLETE for the current plan (WSL2 Debian works) |
| 26 pipeline / `wsl_after_reboot.ps1` / `wsl_setup.ps1` / `wsl_setup_inside.sh` | STALE — hardcode `Ubuntu2204`; run `wsl_twrp_build.sh` directly in Debian |
| `POST_REBOOT_RUNBOOK.md`, `NEXT_STEPS.md`, `resume_after_reboot.*`, `E:\wsl\twrp_build.log` (rc=1 WSL1) | STALE docs/logs |
| `wsl1probe` distro, `E:\wsl\rootfs\ubuntu-jammy-*.tar.gz` | leftover, can remove |
| `debug_state.md` open item "phone temp root daemon died" | superseded by `r2_40_run1.log` (15:35 ROOT_OK) — re-verify + update |
| `root\ksrc` (`a14_*`, `include_linux_thread_info.h`) | 5/14 files are failed downloads; do not use |
| `refs\_vbmeta*.img` (A3), `device_tree_extracted\props` (`juniper_open`) | not the phone's (use `refs\backup\*` / `getprop.txt`) |
