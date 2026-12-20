# Vsmart Joy 4 (`juniper`) — temporary root, TWRP device tree & bootloader-unlock research

Independent, own-device research into the **Vsmart Joy 4** (`juniper`, Qualcomm Snapdragon 665 /
SM6125 "trinket", Android 10 / VOS 3, build `V441E_RUS_U_A5_201208`, A-only, UFS, dynamic
partitions, FBE). The repository is a snapshot of the working tree: docs, reports, sources,
scripts, the TWRP 12.1 device tree and reverse-engineering notes.

> Research snapshot — 2026-12-21. Some round-1 files (`NEXT_STEPS.md`,
> `POST_REBOOT_RUNBOOK.md`, `wsl_*.ps1`, `admin_*.ps1`, `vdrvroot_*.py`, …) are historical
> notes from a superseded WSL1/vdrvroot detour. Authoritative current state:
> [`debug_state.md`](debug_state.md) and the round-2 reports in [`agents_out/`](agents_out/)
> (start with [`agents_out/r2_50_integration_digest.md`](agents_out/r2_50_integration_digest.md)).

## Status (honest)

| Area | State |
|---|---|
| **Temporary root v4** | **Works** on the device (verified 2026-12-20 21:15, boot_id `4524ef1a-…`, daemon PID 21883 + standby 21888; again 2026-12-21 01:45, boot_id `41a99c36-…`, daemon 20290; earlier 16:20–17:12 runs on boot_ids `df7201fe-…` / `e208bca1-…`). KGSL UAF → `task_struct` reclaim → PTE alias window → in-place cred patch (keeps the fscrypt session keyring) → forked root daemon with standby failover; SELinux permissive; protocol-3 `su -c` client. **RAM-only** (lost on phone reboot, safe to re-run). After repeated runs in one boot the reclaim stops landing (`Reclaim incomplete task=0x0`) → reboot first. v3 source/notes kept. Binaries are not committed. See [`root/exploit/vsmart_kgsl_root_v4.c`](root/exploit/vsmart_kgsl_root_v4.c), [`root/exploit/TEMP_ROOT_v3_NOTES.md`](root/exploit/TEMP_ROOT_v3_NOTES.md), [`agents_out/r2_12_temp_root_improve.md`](agents_out/r2_12_temp_root_improve.md). |
| **Semi-permanent root (research)** | Research only, not built yet ([`r2_60`](agents_out/r2_60_semiperm_root_auto.md), [`r2_61`](agents_out/r2_61_kernelsu_like_controller.md), [`r2_62`](agents_out/r2_62_web_semiperm_root.md)). KernelSU-family kernels need a rebuilt `boot.img` on Linux 4.14; recommended design: auto re-root at boot (BOOT_COMPLETED / LOCKED_BOOT_COMPLETED receiver, or loopback ADB `127.0.0.1:5555` via `persist.adb.tcp.port` + `adb_keys`) re-running the v4 exploit after each reboot, plus a userspace `su` manager. The deployed boot wrapper (pre-policy first-stage `/init` hook, see AVB row) is now a ready foothold if this is pursued. |
| **TWRP 12.1** | **Device tree complete and device-verified** in [`device_tree_juniper/`](device_tree_juniper/) (`verify_device_tree.py` 54/54 PASS). **Image built** in WSL2 Debian forky with `wsl_twrp_build_debian.sh` (`twrp-3.7.1_12-juniper.img`, 36,106,240 B, sha256 `5cf4c2e8…`; kept locally, not committed) and **verified** by `verify_twrp_image.py` → `RESULT: PASS (48 passed, 0 failed)`. **Flashed and booted live on the locked phone** as `recovery_twrp.img` (testkey-signed footer, sha256 `bb96ba68…`): TWRP 3.7.1_12-1 reaches its **main menu on cold boot**, root `adb` and the USB gadget (`mtp,adb`, `ffs.adb`, `mtp.gs0`, UDC `4e00000.dwc3`) work, verified boot stays `green`/locked. The earlier splash-screen hang was root-caused to a missing `libion.so` and missing device/framework VINTF manifests in the recovery ramdisk (`qseecomd` → keymaster/gatekeeper never registered → keystore2 never started → `Decrypt_DE` blocked in `AServiceManager_waitForService`); fixed in the tree (`PRODUCT_PACKAGES += libion libion.recovery` + two `vintf/manifest.xml`) and proven by cold-boot verification. Persists across Android boots thanks to the boot wrapper (next row). See [`root/avb_unlock/README.md`](root/avb_unlock/README.md) and [`device_tree_juniper/README_BUILD.md`](device_tree_juniper/README_BUILD.md). |
| **AVB testkey bypass (custom boot + persistent TWRP)** | **Works on the locked bootloader.** The stock top-level `vbmeta` is signed with the **AOSP test key** (RSA-4096) and ABL's `ValidateVbmetaPublicKey()` trusts that public-key blob regardless of lock state → (1) a recovery image with a testkey-signed embedded vbmeta boots (TWRP live, two full Android→TWRP→Android cycles, `ro.boot.vbmeta.digest=ae9556ac…`); (2) the top vbmeta can be re-signed with the test key for a modified boot image. The modified boot carries a first-stage `/init` wrapper that issues `BLKROSET(1)` on the recovery block device at ~1.5 s uptime, blocking Android's `install-recovery.sh` (`applypatch` EPERM) from restoring the stock recovery. Lock flag itself is **not** flipped (fastboot flashing still blocked); `vbmeta_system` (Vsmart RSA-2048) untouched. Sources, build steps, hashes and rollback: [`root/avb_unlock/`](root/avb_unlock/). |
| **Bootloader unlock** | **Lock flag not changed — blocker named.** Static RE of ABL shows fastboot has no unauthenticated unlock command, and a real heap overflow: a 16 MiB bulk-OUT into the 1 MiB RX buffer (CVE-2021-1931 class). **Live-tested** via raw USB (`agents_out/fastboot_live/`): phase-1 overflow PASS; the address-free Oracle A sweep (8192 probes covering window offsets `0x100000..0x200000`) missed, and `getvar:all` (190 vars) stayed intact → under DxeCore pool-allocator modelling the ABL var/command nodes live outside the 16 MiB window (above 4 GiB, or old DXE pool pages near `0xFFD59000`); the window holds only inert buffers (16 KiB control buffer, leaked superblock temps, download buffer). The `devinfo` partition path in `vb_dxe` is unreachable on this `secureboot=yes` unit (keymaster RPMB only). The public CVE-2021-1931 record was mined — write-ups in [`r2_71`](agents_out/r2_71_cve1931_writeups.md) and 10 exploit repos in [`r2_70`](agents_out/r2_70_cve1931_repos.md): all published endgames need a live object in the overflow window (a copy of the ABL PE at a fixed offset, or an adjacent-heap pointer object); none works on an inert window, no public SM6125 layout/attempt exists, and Qualcomm reported an SD665 replication "was not effective". **Practical effect obtained instead:** the AVB testkey bypass row above runs custom signed boot/recovery on the locked device. See [`root/abl_dec/agent_exploit_design.md`](root/abl_dec/agent_exploit_design.md) and [`debug_state.md`](debug_state.md). |
| **Pre-unlock backups** | 23 partition files captured and SHA256-verified (`refs/backup/`, **not in this repo** — personal partitions with IMEI/serial). |
| **Kernel / XBL / QSEE RE** | Notes and decompiled excerpts in `root/abl_dec/`, `root/xbl_dec/`, `root/qsee/`, `root/ksrc/`. Kernel dumps and IDA databases are not included; no kernel source tree exists locally (only the running config `config.gz` and header excerpts). |

## Repository map

```
README.md, LICENSE, .gitignore
AGENTS.md, debug_state.md          agent session brief + project ledger (done / falsified / open)
NEXT_STEPS.md, POST_REBOOT_RUNBOOK.md   round-1 planning notes (partly historical)
device_tree_juniper/               TWRP 3.7.1_12 (twrp-12.1, Android 12.1) device tree
  BoardConfig.mk, *.mk, recovery.fstab, twrp.flags, recovery/root/ (init rc, fstab, flags, decrypt blobs)
  prebuilt/Image.gz, dtbo.img, dtb/00..08.dtb   stock prebuilts (see README_BUILD.md for provenance/hashes)
  verify_device_tree.py            54-check offline verifier;  README_BUILD.md  build instructions
device_tree_extracted/             live-phone survey: fstabs, init rc, partition table, hardware, build.prop
root/exploit/                      temp root v3/v4 source (vsmart_kgsl_root_v3.c, vsmart_kgsl_root_v4.c), notes, reviews
root/avb_unlock/                   AVB testkey bypass: builder, init wrapper, blkroset, testkey (AOSP public), README
root/abl_dec/                      ABL RE notes, decompiled excerpts, unlock exploit design + oracles
root/xbl_dec/                      XBL / boot-path RE notes and disassembly
root/qsee/                         QSEE / TrustZone research notes and kernel excerpts
root/ksrc/                         kernel header excerpts used by the exploit (partial; see 22_ksrc.md)
root/tools/                        tracked scripts only: fastboot_rawusb.py (+ tests), build_overflow_payload.py,
                                   backup_pre_unlock.sh, README_pre_unlock_backup.md (zig/venv are ignored)
refs/                              research notes: stock_recovery_notes.md, twrp_build_plan.md, web_research_juniper.md
agents_out/                        agent reports: round 1 (NN_*.md), round 2 (r2_*.md), verification logs/scripts
research_edl.md, research_web.md   early EDL and web-research briefs
verify_twrp_image.py, wsl_twrp_build.sh, wsl_*.ps1/sh   TWRP build/verify scripts (see digest for stale ones)
```

## Key tools

**Temporary root v4** — source [`root/exploit/vsmart_kgsl_root_v4.c`](root/exploit/vsmart_kgsl_root_v4.c)
(v3: `vsmart_kgsl_root_v3.c`), aarch64 static build with zig 0.14.1:

```sh
zig cc -target aarch64-linux-musl -static -O2 -g -Wall -Wextra -o juniper_root_v4 vsmart_kgsl_root_v4.c -lpthread
adb push juniper_root_v4 /data/local/tmp/juniper_root
adb shell 'cd /data/local/tmp && ./juniper_root'          # exploit; if "Reclaim incomplete: task=0x0", reboot and retry
adb shell '/data/local/tmp/juniper_root su -c "id; getenforce"'
```

`juniper_root su -c 'cmd'`, `su cmd arg …`, `su --hex <hex>`; idempotent re-run prints
`ROOT_DAEMON_ALREADY_RUNNING`. RAM-only; daemon listens on abstract unix socket `juniper_rootd`.

**TWRP device tree** — verify offline, then build per [`device_tree_juniper/README_BUILD.md`](device_tree_juniper/README_BUILD.md):

```sh
python -I device_tree_juniper/verify_device_tree.py      # 54 checks -> PASS
bash wsl_twrp_build.sh                                    # WSL2 Debian build driver (workdir/logs configurable)
python -I verify_twrp_image.py <recovery.img>             # post-build check — read its audit first (agents_out/20_*.md)
```

**AVB testkey bypass (custom boot + persistent TWRP)** — [`root/avb_unlock/README.md`](root/avb_unlock/README.md).
The stock top-level vbmeta is signed with the AOSP test key; re-signing the `HASH "boot"` descriptor
and a testkey footer on TWRP lets both run on the locked bootloader. Build:

```sh
zig cc -target aarch64-linux-musl -static -Os -s -Wall -Wextra -o init_wrapper root/avb_unlock/boot_init_wrapper.c
zig cc -target aarch64-linux-musl -static -Os -s -Wall -Wextra -o blkroset root/avb_unlock/blkroset.c
python -I -X utf8 root/avb_unlock/build_boot_vbmeta.py --boot-stock boot_stock.img \
    --vbmeta-stock refs/backup/vbmeta.img --wrapper init_wrapper \
    --key root/avb_unlock/testkey_rsa4096.pem --out-dir out
```

**Raw-USB fastboot research tool** — [`root/tools/fastboot_rawusb.py`](root/tools/fastboot_rawusb.py)
(903 lines, 76 offline unit tests in `test_fastboot_rawusb.py`; WinUSB/libusbK binding needed).
Implements the fastboot-over-USB transport and the experimental bulk-OUT overflow shot; the
`overflow` subcommand is gated behind `--i-understand-risk`. **Use `--fill 0`** and read
[`agents_out/14_fastboot_tool.md`](agents_out/14_fastboot_tool.md) and
[`root/abl_dec/agent_exploit_design.md`](root/abl_dec/agent_exploit_design.md) before running
it. Only for the device you own. The live-session driver used for the 2026-12-20 run is
[`root/tools/fastboot_live.py`](root/tools/fastboot_live.py) (fixed fastboot VID:PID `18d1:d00d`;
`preflight` / `phase1` / `oracle-a` / `oracle-b` / `oracle-c` / `endgame` / `cmd`; 121 offline tests
in `test_fastboot_live.py`).

**Pre-unlock backup** — [`root/tools/backup_pre_unlock.sh`](root/tools/backup_pre_unlock.sh)
(pulls recovery/boot/dtbo/vbmeta/misc/persist/metadata/modemst/fsg/fsc/oeminfo/frp/devinfo and
writes `SHA256SUMS.txt`; its output is personal and ignored by git).

## What is not in this repository

Ignored via [`.gitignore`](.gitignore): stock firmware images and OTA packages (`root/firmware/`),
kernel dumps (`root/dump/`), the zig toolchain/venv (`root/tools/zig*`, `rawusb_venv`), phone
partition dumps and vendor blobs (`root/device/` — includes persist/frp/oeminfo/misc/devinfo/abl),
pre-unlock partition backups (`refs/backup/`), third-party clones (`refs/Root-My-Galaxy*`,
`refs/cve_2021_1931_repos/`, `root/OnePlus7P_4.14_Jailbreak`, `root/Pixel4XL_GPU_TempRoot`,
`root/CVE-2023-33107`), extracted app
analysis (`settings_x/`, `apps/`, `scratch_audit/`, `uistates/`), scrape/vdrv scratch
(`root/lofi/`, `_web_vdrvroot_scratch/`), agent build scratch (`agents_out/{wdf_repo,wdf_src,_ref16_scratch,_*}`),
IDA databases (`*.i64`, `*.idb`, `*.id0`, `*.id1`, `*.nam`, `*.til`), binary artifacts
(`*.bin`, `*.img`, `*.raw`, `*.elf`, `*.exe`, `*.zip`, `*.apk`, `juniper_root*`, `qsee_test`, …),
logs (`*.log`), raw getprop dumps (`device_tree_extracted/props/getprop_*.txt`, which contain a
per-device secret and factory serials) and personal phone screenshots (`screen*.png`).

The only tracked `.img` is `device_tree_juniper/prebuilt/dtbo.img` (118 KB trimmed dtbo, required
by the device-tree verifier); its provenance and the hashes of all prebuilts/blobs are documented in
`device_tree_juniper/README_BUILD.md` and embedded in `verify_device_tree.py`.

The only tracked `.pem` is `root/avb_unlock/testkey_rsa4096.pem` — the **public AOSP test key**
shipped in AOSP and accepted by this device's ABL (`*.pem` is ignored with an explicit exception).
Built binaries (`init_wrapper`, `blkroset`, `juniper_root_v4`) are not committed; they are rebuilt
from source with zig as shown above.

## Related third-party projects (cloned locally for study, not redistributed here)

- [HyperRamzey/Root-My-Galaxy](https://github.com/HyperRamzey/Root-My-Galaxy) and
  [HyperRamzey/Root-My-Galaxy-Payloads](https://github.com/HyperRamzey/Root-My-Galaxy-Payloads) —
  reviewed for portable reliability ideas (`agents_out/11_rmg_repos.md`, `12_root_review.md`).
- [Octobersama/OnePlus7P_4.14_Jailbreak](https://github.com/Octobersama/OnePlus7P_4.14_Jailbreak),
  [TaTrap/Pixel4XL_GPU_TempRoot](https://github.com/TaTrap/Pixel4XL_GPU_TempRoot),
  [keto0422/CVE-2023-33107](https://github.com/keto0422/CVE-2023-33107) — KGSL UAF / temp-root references.
- TWRP: `platform_manifest_twrp_aosp` (`twrp-12.1`), `device/qcom/twrp-common`.

## Legal / ethical note

- This is independent interoperability and repair research on a Vsmart Joy 4 owned by the author.
  It targets no other device or person; do not use the exploit code on hardware you do not own or
  have permission to test.
- Everything is provided **as is**, without warranty of any kind. Bootloader/root experiments can
  brick, wipe or void warranty of a device. Use at your own risk; keep verified backups.
- **Not included** in this repository: stock firmware images, OTA packages, kernel/partition dumps,
  device backups (`root/device/`, `refs/backup/`), IDA databases, and raw **decompiled vendor
  blobs**. The reverse-engineering notes contain decompiled/disassembled C excerpts of the
  author's own device firmware for study; all vendor code remains the property of its owners.
- The TWRP device tree ships the minimal stock prebuilts and Qualcomm/VinSmart decrypt libraries
  needed to build and verify it (provenance in `README_BUILD.md`); they remain the property of
  their respective owners and are included only for interoperability with the author's device.
- MIT licensed for the author's own work — see [`LICENSE`](LICENSE).
