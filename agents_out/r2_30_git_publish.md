# r2_30 — Git repository setup and public GitHub publish

Date: 2026-12-20 ~15:50–15:57 local (UTC+5). Operator account: `Ignat-hi` (gh CLI keyring auth, scopes
gist/read:org/repo/workflow).

## Result

| item | value |
|---|---|
| Repository URL | https://github.com/Ignat-hi/vsmart-juniper-unlock |
| Visibility | **PUBLIC** (`private: false`, `visibility: "PUBLIC"`) |
| Default / pushed branch | `main` (tracks `origin/main`) |
| Repo-local git identity | `Ignat-hi <174179247+Ignat-hi@users.noreply.github.com>` (no global identity was set) |
| Initial commit | `57f5caf2afbea5f7240ff2ef5bb650ebb404ca9b` — "Initial public snapshot: temp root v3, TWRP 12.1 device tree, ABL unlock research" (2026-12-20 15:50:17 +0500) |
| Latest content checkpoint commit | `4b9b6f33b827a60e1ca9eab3d2d19348c233ab17` — "Checkpoint: latest workspace state (r2 reports, temp-root v4 source)" (15:54 local) |
| Report commit | this file (`agents_out/r2_30_git_publish.md`) plus the latest `root/exploit/vsmart_kgsl_root_v4.c` edits are pushed in a follow-up commit on `main`; remote HEAD is that commit (verify with `git ls-remote origin`) |
| Tracked files (at 4b9b6f3) | **386 files, 16.84 MB** total file size (`git ls-files -z \| xargs -0 stat -c %s`); `git count-objects -vH` → 409 objects, 14.46 MiB |
| Largest tracked file | `device_tree_juniper/prebuilt/Image.gz` — 11,394,799 B (11.4 MB); next: `root/qsee/qseecom_8150.c` 263 KB, `device_tree_juniper/prebuilt/dtb/07.dtb` 336 KB. **No file > 50 MB; none > 12 MB.** |
| `.gitignore` | 100 lines, committed in the initial snapshot |

## Inclusion summary (at checkpoint 4b9b6f3)

Tracked tree = docs / reports / sources / scripts / TWRP device tree:

- `root/` (141 files): `root/exploit/` temp-root v3/v4 C sources, notes, cred-refcount analysis,
  reviews, `v3_run.log`; `root/abl_dec/` unlock research notes + decompiled C excerpts +
  `agent_exploit_design.md`; `root/xbl_dec/`, `root/qsee/` research notes + kernel excerpts;
  `root/ksrc/` header excerpts; `root/tools/` scripts only (see exceptions below).
- top-level files (94): `README.md`, `LICENSE`, `.gitignore`, `AGENTS.md`, `debug_state.md`,
  `NEXT_STEPS.md`, `POST_REBOOT_RUNBOOK.md`, `research_edl.md`, `research_web.md`,
  `verify_twrp_image.py`, `wsl_twrp_build.sh`, `wsl_*.ps1/sh`, `admin_*.ps1/txt`,
  `vdrvroot_*.py`, `probe_*.py`, `pkg_*.txt`, `fastboot_getvar_all.txt`, `config.gz`, `fq/` (2 tiny files).
- `device_tree_juniper/` (49 files, 13 MB): complete TWRP 12.1 device tree — makefiles, rc/fstab/flags,
  `verify_device_tree.py`, `README_BUILD.md`, `prebuilt/Image.gz`, `prebuilt/dtbo.img`,
  `prebuilt/dtb/00..08.dtb`, and the 25 stock decrypt binaries/libs under `recovery/root/`.
- `device_tree_extracted/` (47 files): live-phone survey (fstabs, init rc, partition table,
  hardware dumps, build.prop, kernel `proc_config.gz`).
- `agents_out/` (49 files at checkpoint): round-1 reports (`NN_*.md`/`.txt`/`.ps1`), round-2 reports
  present then (`r2_10_rmg_app.md`, `r2_40_phone_reroot.md`, `r2_50_integration_digest.md`), this report.
- `refs/` (4 files): `stock_recovery_notes.md`, `twrp_build_plan.md`, `web_research_juniper.md`,
  `claude_help.txt` (binary artifacts and clones in `refs/` are ignored).

## Exclusion summary (`.gitignore` + judgment calls)

Ignored large / sensitive / vendor / scratch material:

- `root/firmware/` (5.2 GB OTAs, boot/abl/xbl images), `root/dump/` (kernel dumps),
  `root/vdrvroot_ana/`, `root/device/` (all 43 MB: `persist.bin`, `frp.bin`, `oeminfo.bin`,
  `misc.bin`, `devinfo.bin`, `keymaster.bin`, `abl.bin`, `services.jar/dex`, vendor bins/libs —
  personal partitions / IMEI+serial material), `refs/backup/` (23 pre-unlock partition backups).
- `refs/Root-My-Galaxy/`, `refs/Root-My-Galaxy-Payloads/`, `refs/_dtb_split/`, `refs/_ramdisk*`,
  `refs/_stock_recovery*`, `refs/_dtb.bin`, `refs/_dtbo.img`, `refs/_vbmeta*.img`.
- Third-party reference clones: `root/OnePlus7P_4.14_Jailbreak/`, `root/Pixel4XL_GPU_TempRoot/`,
  `root/CVE-2023-33107/`.
- Extracted app / UI / scrape scratch: `settings_x/`, `apps/`, `scratch_audit/`, `uistates/`,
  `_web_vdrvroot_scratch/`, `root/lofi/`, `root/*.html`, `Settings.apk` (57 MB), `root/qsee/tree.txt`.
- Agent scratch/build trees: `agents_out/wdf_repo/`, `agents_out/wdf_src/`,
  `agents_out/_ref16_scratch/`, `agents_out/10_rootfs_list.txt`.
- Binary patterns: `*.bin`, `*.img`, `*.raw`, `*.elf`, `*.exe`, `*.dll`, `*.zip`, `*.7z`, `*.rar`,
  `*.tar`, `*.cpio`, `*.apk`, `*.vhdx`, `*.vmdk`, `*.etl`, `*.pcap`, `*.o`, `*.a`,
  `root/exploit/juniper_root*`, `root/qsee/qsee_test`, `root/qsee/pa_trace_test`.
- IDA/decompiler DBs: `*.i64`, `*.idb`, `*.id0`, `*.id1`, `*.id2`, `*.nam`, `*.til`.
- Logs `*.log` (large run/dmesg logs), except tiny evidence logs `root/exploit/v3_run.log` and
  `root/exploit/v3_diag_sentinel.log`.
- `__pycache__/`, `*.py[cod]`, `.env*`, `*.pem`, `*.key`, `*.p12`, `*.pfx`, `*.keystore`, `*.jks`.

Deliberate exceptions / judgment calls (documented in `.gitignore` and `README.md`):

1. `root/tools/*` is ignored **except** `*.py`, `*.sh`, `*.md` — so the raw-USB fastboot tool
   (`fastboot_rawusb.py` 40 KB, `test_fastboot_rawusb.py` 37 KB, `build_overflow_payload.py` 10 KB),
   `backup_pre_unlock.sh` (29 KB) and `README_pre_unlock_backup.md` are tracked, while the zig
   toolchain, `zig.zip`, `rawusb_venv`, `zig_index.json`, `__pycache__` stay local.
2. `!device_tree_juniper/prebuilt/dtbo.img` — the **only** tracked `.img` (117,968 B, trimmed stock
   dtbo). It is a device-tree build input required by `verify_device_tree.py` (52 checks); all
   partition images (`boot.img`, `refs/_dtbo.img` 25 MB, …) remain ignored. The other 35 device-tree
   prebuilts/blobs (12.6 MB total) are tracked the same way because the verifier requires them;
   provenance/hashes are in `device_tree_juniper/README_BUILD.md` and the license scope note.
3. **Personal screenshots excluded**: `screen1..6.png` (root) showed the phone lock screen with the
   owner's account e-mail address and avatar → `/screen*.png` added to `.gitignore`.
4. **Raw getprop dumps excluded**: `device_tree_extracted/props/getprop_root.txt` and
   `getprop_shell.txt` (identical 38,303 B) contained the per-device `persist.netd.stable_secret`
   (value not reproduced here) and factory serials → `/device_tree_extracted/props/getprop_*.txt`
   ignored. The `*.prop` build files and the rest of `device_tree_extracted/` are tracked.
5. Own-device serials already in the docs (`BKG00129482`, plus the fastboot `1387a80d0013` and PCB
   `S02F010660001404` fields documented in `agents_out/25_phone_facts.md` / `SUMMARY.md` /
   `fastboot_getvar_all.txt`) were left as-is per instruction (own device; no other personal data).

Secret scan over the staged tree (`git grep --cached -I -E`): no `ghp_`/`gho_`/`github_pat_`,
no `sk-…` keys, no `TOKENROUTER`/`LITELLM`/`API_KEY`, no private keys, no personal e-mail address
from the screenshots (the lock-screen account e-mail is not reproduced here). Only hits were
documentation strings (`password` in `AGENTS.md` for the local throwaway WSL distro,
`ANTHROPIC_API_KEY` in `refs/claude_help.txt` help text, `stable_secret` in the `.gitignore` comment).

## Verification output

```
$ gh repo view Ignat-hi/vsmart-juniper-unlock --json url,visibility,isPrivate,defaultBranchRef,pushedAt
{"defaultBranchRef":{"name":"main"},"isPrivate":false,"pushedAt":"2026-12-20T10:54:34Z","url":"https://github.com/Ignat-hi/vsmart-juniper-unlock","visibility":"PUBLIC"}

$ gh api repos/Ignat-hi/vsmart-juniper-unlock --jq '{full_name, private, visibility, default_branch, pushed_at}'
{"default_branch":"main","full_name":"Ignat-hi/vsmart-juniper-unlock","private":false,"pushed_at":"2026-12-20T10:54:34Z","visibility":"public"}

$ git ls-remote origin
4b9b6f33b827a60e1ca9eab3d2d19348c233ab17	HEAD
4b9b6f33b827a60e1ca9eab3d2d19348c233ab17	refs/heads/main

$ git count-objects -vH
count: 409
size: 14.46 MiB
in-pack: 0
packs: 0
size-pack: 0 bytes

$ git log --oneline -2
4b9b6f3 Checkpoint: latest workspace state (r2 reports, temp-root v4 source)
57f5caf Initial public snapshot: temp root v3, TWRP 12.1 device tree, ABL unlock research

# files > 50 MB among tracked:
$ git ls-files -z | xargs -0 stat -c '%s %n' | awk '$1>52428800'
(empty)

# fresh clone from GitHub (depth 1) + device-tree verifier:
clone tracked files: 386
SUMMARY: 51 checks, 51 passed, 0 failed -> PASS      # standalone clone (workspace-only dtb concat check skipped)
SUMMARY: 52 checks, 52 passed, 0 failed -> PASS      # in the full local workspace
```

Note: `gh api repos/... .size` reported `0` KB right after creation (GitHub computes repo size
asynchronously); `git count-objects -vH` gives the real object size (14.46 MiB).

## Follow-ups

- `vsmart_kgsl_root_v4.c` was still being edited by another agent during the publish; the latest
  worktree state at report time is committed in the report/checkpoint commit.
- `device_tree_juniper/README_BUILD.md` still carries the round-1 `twrp-common` clone note that
  `agents_out/21_twrp_research.md` / `r2_50_integration_digest.md` correct (manifest already syncs
  `device/qcom/twrp-common` @ `android-12.1`); left untouched per "do not overwrite project files".
- No phone access and no project-file modifications were made by this task; only `.gitignore`,
  `README.md`, `LICENSE`, `.git/` and this report were added.
