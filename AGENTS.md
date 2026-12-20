# vsmart — Vsmart Joy 4 (juniper) unlock / TWRP / temp-root workspace

Brief session info for agents working in this repo (working dir `C:\Users\Ignat\Downloads\Experiment\vsmart`).
Read `debug_state.md` for the goal ledger (what is done / falsified / open).

## Host & environments

- Windows 11 (build 26200), PowerShell 7, 20 threads, 32 GB RAM. C: ~70 GB free, E: ~105 GB free.
- WSL2: distro **Debian** (forky/sid), kernel `6.18.58.1-microsoft-standard-WSL2`, 20 cores, 16 GB RAM, 956 GB free.
  Run: `wsl.exe -d Debian -u root -- bash -lc '...'` (set `WSL_UTF8=1` for clean output).
  `/mnt/c` = C:, `/mnt/e` = E:. User `sanjxz` exists in the distro; its sudo password is `root`.
  The distro started bare (no git/gcc/python); agents install what they need via apt (`apt-get update` works).
- Phone: Vsmart Joy 4 `juniper` (SM6125), serial `BKG00129482`, adb:
  `C:\Users\Ignat\Downloads\fffffffdf\platform-tools\adb.exe` (set `MSYS_NO_PATHCONV=1`).
- Python: `C:\Program Files\Python313\python.exe` (use `-I -X utf8` for untrusted input).
- zig 0.14.1: `root\tools\zig-x86_64-windows-0.14.1\zig.exe` (aarch64-linux-musl static builds).
- IDA Pro via MCP tools `mcp__ida__*` — load with ToolSearch `select:mcp__ida__open_database,mcp__ida__execute_python,mcp__ida__list_databases,mcp__ida__close_database`.
  When several databases may be open: `open_database(path, set_current=false)` and pass the returned `instance_id` to every `execute_python` call; `close_database(instance_id)` when done.
- `gh` CLI authenticated as **Ignat-hi** (keyring; scopes gist, read:org, repo, workflow). No global git identity is set.

## Layout (selected)

- `root\exploit\` — temp root v3 (`vsmart_kgsl_root_v3.c`, `juniper_root_v3`), `TEMP_ROOT_v3_NOTES.md`, `cred_refcount_analysis.md`.
- `root\abl_dec\` — ABL (Android bootloader) RE + unlock exploit design (`agent_exploit_design.md`, `agent_*_findings.md`).
- `root\dump\` — phone kernel dumps: `vmlinux.elf` (Linux 4.14.117-perf+, .symtab/.strtab present), `kernel.raw`, `kernel.bin`.
- `root\firmware\` — `boot.img`, `abl_unpacked2\abl_pe.efi` (+ id0/id1/til), `xbl.elf`, `xbl_unpack\`, OTA zips (5.2 GB — never add to git).
- `root\tools\` — `fastboot_rawusb.py` (+ `rawusb_venv`), zig toolchain (390 MB — never add to git).
- `device_tree_juniper\` — TWRP 12.1 device tree (`verify_device_tree.py` 54/54 PASS, `README_BUILD.md`; includes the libion + VINTF manifest boot-hang fix).
- `refs\` — pre-unlock backups (`refs\backup` = personal device partitions — never push), `Root-My-Galaxy` + `Root-My-Galaxy-Payloads` git clones, research notes.
- `agents_out\` — agent reports (round 1: `NN_*.md`; round 2: `r2_*.md`).
- `wsl_twrp_build.sh`, `verify_twrp_image.py`, `wsl_after_reboot.ps1`, `wsl_setup.ps1` — build/verify scripts (written for the old Ubuntu WSL1/2 attempt; adapt for Debian).
- `E:\wsl\` — build logs (`twrp_build.log`, `twrp_build_status.txt`, `twrp_final_image.txt`).

## Rules for agents

- Bound every shell command with the tool `timeout`; long jobs run in background + poll logs.
- No `/tmp` helper scripts for reads/greps — use Read/Grep/Glob tools.
- Evidence over assertion: quote command output; never invent paths/APIs.
- Do not reboot the host. Do not touch the phone unless your task says so. Do not commit/push unless your task says so.
- Write your report to `agents_out\r2_<NN>_<name>.md`.
- Reply to the user in Russian (the user writes Russian).
