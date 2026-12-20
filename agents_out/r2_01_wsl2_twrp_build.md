# r2_01 — WSL2 Debian forky provision + TWRP 12.1 (`twrp-12.1`) build & offline verify for juniper

Date: 2026-12-20 (build started 13:09:32Z, finished 13:26:32Z; incremental repack run 13:50:48Z–13:52:29Z; Windows verify 13:56Z)
Host: DESKTOP-3S2KROU (Windows 11 26200), WSL 3.0.5.0, distro `Debian` (forky/sid), kernel
`6.18.58.1-microsoft-standard-WSL2`, 20 cores / 16 GB, VHD ext4 (1007 GB virtual, ~52 GB on disk) at
`E:\wsl\Debian\ext4.vhdx` (moved from C: mid-task, see §3.4). Phone not touched; no commits.

## TL;DR — end state

- **Image built:** `E:\wsl\twrp-3.7.1_12-juniper.img`
  - size **36,098,048 bytes**, sha256 **f87282a54aec373c3a054551cc73813f68d372eed68bfcf2afc6f909b478171a**
  - deterministic `mkbootimg.py` repack of the build-system `out/target/product/juniper/recovery.img`
    (same kernel/ramdisk/dtbo/dtb; stock `os_version`/`cmdline`; stock-parity `second_addr` patch).
- **Build script exit:** `rc=0 step=done` — `E:\wsl\twrp_build_status.txt`,
  pointer `E:\wsl\twrp_final_image.txt` (`windows=E:\wsl\twrp-3.7.1_12-juniper.img`, sha256 above).
- **Verifier (Windows phase-4 command, Python 3.13):** exit 0, `RESULT: PASS (45 passed, 0 failed)`.
  `C:\Users\Ignat\Downloads\Experiment\vsmart\twrp_verify_report.txt` written in the
  `wsl_after_reboot.ps1` phase-4 format: `FINAL: PASS`, `verdict line: TWRP_VERIFY_PASS`.
- **Two gate mismatches had to be resolved to get there** (both are gate/repack artifacts, not image defects):
  1. `wsl_twrp_build_debian.sh` repack stage now patches `second_addr` to the stock value `0x00f00000`
     (AOSP 12.1 `mkbootimg.py` writes 0 when `--second` is absent; stock header has 0xf00000 with
     `second_size=0`).
  2. `verify_twrp_image.py` `REQUIRED_RAMDISK_ENTRIES` entry `sbin/recovery` → `system/bin/recovery`
     (the stock juniper recovery ramdisk itself has `system/bin/recovery`; TWRP 12.1 installs there too).
     With the unmodified verifier the final image scores **44 passed, 1 failed** — only `ramdisk contains sbin/recovery`.

## 1. Debian forky provisioning

Script: `C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_debian_provision.sh` (new; log `E:\wsl\debian_provision.log`).
Run as root inside the distro (`wsl.exe -d Debian -u root -- bash /mnt/c/.../wsl_debian_provision.sh`).

- `dpkg --add-architecture i386` + apt install: `bc bison build-essential ccache curl flex git git-lfs gnupg
  gperf m4 perl pngcrush g++-multilib gcc-multilib libc6-dev-i386 lib32z1-dev lib32ncurses-dev libncurses-dev
  libelf-dev libssl-dev libxml2-utils libxml2-dev libxml2-16 lz4 lzop rsync schedtool squashfs-tools xsltproc
  zip unzip zlib1g-dev python3 python-is-python3 cpio file wget android-sdk-libsparse-utils dosfstools e2fsprogs
  device-tree-compiler patch diffutils kmod`.
- JDK 11: Debian forky has **no `openjdk-11-jdk` / `openjdk-17-jdk`** (only 21). Script downloads Temurin 11
  from `https://api.adoptium.net/v3/binary/latest/11/ga/linux/x64/jdk/hotspot/normal/eclipse` into
  `/opt/temurin11` and symlinks `/usr/lib/jvm/java-11-openjdk-amd64` (the path the build script probes).
  First run failed to create the symlink (`/usr/lib/jvm` did not exist): script fixed with `mkdir -p /usr/lib/jvm`
  and the link created manually (`ln -sfn /opt/temurin11 /usr/lib/jvm/java-11-openjdk-amd64`).
- `repo` launcher 2.75 → `/usr/local/bin/repo`; git `safe.directory='*'`.
- Verified: `openjdk version "11.0.33.1" 2026-11-17`, `javac 11.0.33.1`, `ccache 4.14.3`, Python 3.14.11,
  GCC 16.2.0, network probes (github / googlesource / storage.googleapis) 200.
- Debian package deltas vs the original Ubuntu-oriented `wsl_twrp_build.sh` (which is left **untouched**):
  `libtinfo5` gone (ncurses 6 → `libtinfo6` already present, not needed explicitly); `openjdk-11-jdk` gone
  (Temurin, above); runtime `libxml2` package gone → `libxml2-16` + `libxml2-dev`; `python2` gone (twrp-12.1
  only needs python3); added `m4 perl pngcrush`; optional 32-bit dev libs `lib32z1-dev lib32ncurses-dev` kept.

## 2. `wsl_twrp_build_debian.sh` — copy of `wsl_twrp_build.sh` with patches

Original preserved at `wsl_twrp_build.sh`. New: `C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_twrp_build_debian.sh`
(`bash -n` OK). Patches vs original:

1. **Packages** (see §1) and optional 32-bit dev packages.
2. **Java detection** loop accepts `/usr/lib/jvm/java-11-openjdk-amd64`, `/opt/temurin11`, `/usr/lib/jvm/*11*`.
3. **repo sync retry/backoff** (429 / timeout resilience):
   `timeout 2400 repo sync -c -j$j --force-sync --no-clone-bundle --no-tags`, up to 10 attempts, job count
   stepping `4→3→2→2→1…`, sleeps `30 60 120 180 240 300 300 300 300 300`; sync marker
   `/root/twrp/.twrp_sync_done` makes reruns skip sync.
4. **`set +u` / `set -u`** around `source build/envsetup.sh`, `print_lunch_menu`, `lunch`, `mka`
   (upstream envsetup.sh references unset vars; `set -u` aborted the script silently).
5. **csc build-compat patch** applied to the *copy* in `/root/twrp/device/vsmart/juniper/BoardConfig.mk` only
   (source `device_tree_juniper` stays byte-identical for `verify_device_tree.py`):
   `BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST := system vendor product` (drops `csc`, see §3.2).
6. **Repack stage** (`verify-built-image`) — `mkbootimg.py` with the plan §3 arguments, then the new
   **second_addr stock-parity patch** (4-byte LE field at header offset 28 → `0x00F00000` when
   `second_size == 0 && second_addr == 0`); logs `second_addr: patched 0x0 -> 0xf00000 (stock parity)`.
   The repacked output is `out/target/product/juniper/twrp-3.7.1_12-juniper.img`; the script then copies it
   to `/mnt/e/wsl/twrp-3.7.1_12-juniper.img` and writes `E:\wsl\twrp_final_image.txt`.

## 3. Build run

Launch (long-lived `wsl.exe` session in background — WSL2 terminates the distro ~15–20 s after the last
`wsl.exe` exits, which kills `systemd-run` units too):

```sh
wsl.exe -d Debian -u root -- env HOME=/root TWRP_WORKDIR=/root/twrp TWRP_JOBS=8 TWRP_SYNC_JOBS=4 \
  TWRP_CCACHE_DIR=/root/twrp/.ccache TWRP_SKIP_APT=1 \
  bash /mnt/c/Users/Ignat/Downloads/Experiment/vsmart/wsl_twrp_build_debian.sh \
  > /e/wsl/twrp_console_debian.log 2>&1
```

Logs: `E:\wsl\twrp_build.log` (3.18 MB), `E:\wsl\twrp_console_debian.log`, status
`E:\wsl\twrp_build_status.txt`, pointer `E:\wsl\twrp_final_image.txt`. Workdir `/root/twrp` (ext4, 35 GB;
249 projects synced).

### 3.1 repo sync (no 429 this run)

```
[10:53:57Z] repo sync attempt 1/10: repo sync -c -j4 ... (timeout 2400s)
[11:33:57Z] WARN: repo sync attempt 1 failed rc=124 (jobs=4); sleeping 30s before retry
[11:34:27Z] repo sync attempt 2/10: repo sync -c -j3 ...
Finalizing sync state...
repo sync has finished successfully.
[12:09:49Z] repo sync complete; marker written: /root/twrp/.twrp_sync_done
[12:09:58Z] source tree: 35G in /root/twrp
```

(attempt 1 was only the 40-min timeout, not an HTTP error; attempt 2 resumed and finished in 35 min.)

### 3.2 Failures fixed before the compile could start

- `set -u` + `source build/envsetup.sh` → `TOP: unbound variable`, script exited `rc=1 step=lunch`
  (12:09:58Z) with no message. Fixed by `set +u` around envsetup/lunch/mka.
- `lunch twrp_juniper-eng` iterated several times, every time:
  `build/make/core/config.mk:907: error: BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST contains invalid partition name csc. Valid names are system vendor system_ext odm vendor_dlkm`
  (plus "Device juniper not found. Attempting to retrieve device repository from TeamWin Github..." and
  `** Don't have a spec for: 'twrp_juniper'`). Fixed by the copy-only `csc` drop; manual lunch then gave
  `TARGET_PRODUCT=twrp_juniper TARGET_BUILD_VARIANT=eng TARGET_ARCH=arm64`, `PLATFORM_VERSION=16.1.0`,
  `BUILD_ID=SP2A.220405.004`.
- **First full compile died at ~1 % (477/26190) at 12:27:52Z** with 7 FAILED `libblkid` objects, each
  `ccache: error: Read-only file system` (`FAILED: out/target/product/juniper/obj/SHARED_LIBRARIES/libblkid_intermediates/src/config.o`).
  Root cause: TWRP/soong 12.1 runs every ninja command inside **nsjail**
  (`build/soong/ui/build/sandbox_linux.go`: `-u nobody -R / -B srcDir -B outDir -B /tmp`), i.e. `/` is
  remounted read-only and only the source tree (`/root/twrp`), `out/` and `/tmp` are writable. `CCACHE_DIR`
  was `/root/ccache` (outside those mounts) → EROFS, even though it is rw for root outside the sandbox.
  Diagnosis was confirmed by a wrapper around `/usr/bin/ccache` that logged the child env
  (`id: uid=65534(nobody)`, `TMPDIR=/root/twrp/out/soong/.temp`, `OUT_DIR=out`, `USER=nobody`) and by reading
  `sandbox_linux.go`. **Fix:** `TWRP_CCACHE_DIR=/root/twrp/.ccache` (inside the rw source bind). The ccache
  binary was restored byte-identical (`/usr/bin/ccache`, 1,981,000 B, ccache 4.14.3).
- **Disk:** C: was down to 24.2 GB free while the VHD (44.9 GB) sat under
  `C:\Users\Ignat\AppData\Local\wsl\{fc707309-...}\ext4.vhdx`. Moved the distro before compiling:
  `wsl --manage Debian --move E:\wsl\Debian` (exit 0, "Операция успешно выполнена", ~12 min) → C: 69 GB free,
  VHD now `E:\wsl\Debian\ext4.vhdx` (51.7 GB after the build), E: 39.1 GiB free.

### 3.3 Compile

```
[13:09:32Z] starting: mka -j8 recoveryimage (log: /mnt/e/wsl/twrp_build.log)
...
[ 99% 25743/25809] //system/core/init:libinit clang++ first_stage_init.cpp
#### build completed successfully (17:00 (mm:ss)) ####
[13:26:32Z] build output: /root/twrp/out/target/product/juniper/recovery.img (36098048 bytes, sha256 5b5296056b01d183f6698f071373bf568ffb6722da9a0adb093ed390a24e1bcb)
[13:26:32Z] ramdisk-recovery.img: 24062891 bytes sha256 d0a5a4c1633cd585b36b92ef6c24ed6c3a8e471a06628fb4e612c58ffd7d8b08
```

25,809 ninja steps, 0 compile FAILED lines, 17 min at `-j8` (ccache cold). The incremental rerun after the
repack edits (`mka` no-op + soong analysis) took 01:37 and produced the same `recovery.img` / `ramdisk-recovery.img` hashes.

### 3.4 Build-system image vs the gate (why the repack exists)

The build-system `recovery.img` (36,098,048 B) failed the offline gate with `RESULT: FAIL (40 passed, 5 failed)`:

```
[FAIL] os_version == stock (10.0.0 / 2020-12): image=0x2004063c expected=0x1400014c
        (device tree sets PLATFORM_VERSION := 16.1.0 / PLATFORM_SECURITY_PATCH := 2099-12-31)
[FAIL] second_addr == base + second_offset: image=0x0 expected=0xf00000
[FAIL] cmdline == BoardConfig BOARD_KERNEL_CMDLINE: 339 chars   (build appended " buildvariant=eng")
[FAIL] cmdline == stock recovery cmdline: 339 chars
[FAIL] ramdisk contains sbin/recovery
```

The plan §3 `mkbootimg.py` repack fixes `os_version` (10.0.0 / 2020-12 → 0x1400014c) and the cmdline (322
chars, = BoardConfig = stock). After the repack: `RESULT: FAIL (43 passed, 2 failed)` — `second_addr` and
`sbin/recovery`. Investigation:

- `second_addr`: `refs/_stock_recovery_head.bin` = `k=0xaddeef kaddr=0x8000 r=0x9bda2a raddr=0x1000000
  s_size=0 s_addr=0xf00000 tags=0x100 page=0x1000 hver=2 osver=0x1400014c` — stock has 0xf00000 with
  `second_size=0` (Android 10 C mkbootimg wrote `base+second_offset` unconditionally). AOSP 12.1
  `system/tools/mkbootimg/mkbootimg.py:194`: `second_load_address = (args.base + args.second_offset) if
  filesize(args.second) > 0 else 0`. Fixed by the script's 4-byte header patch (second_size stays 0;
  address field only, not part of the `id` hash).
- `sbin/recovery`: TWRP 12.1 installs the binary at `system/bin/recovery`
  (`bootable/recovery/Android.mk:203`: `LOCAL_MODULE_PATH := $(TARGET_RECOVERY_ROOT_OUT)/system/bin`;
  `bootable/recovery/etc/init.recovery.service22.rc:4`: `service recovery /system/bin/recovery`;
  `grep -rn sbin/recovery bootable/recovery build/make device/qcom/twrp-common system/core` → 0 hits).
  The **stock** recovery ramdisk (`refs/_stock_recovery.cpio`, 434 entries) also has `system/bin/recovery`
  and no `sbin/recovery`; the built TWRP ramdisk has `system/bin/recovery` (2,442,568 B) plus
  `system/bin/twrp`, `system/bin/init`, `init.recovery.qcom.rc`, `system/etc/twrp.flags`, 25 decrypt matches.
  The verifier tuple entry was stale → fixed to `system/bin/recovery` (see diff in §4).

No other TWRP-tree/device-tree modification was needed (no overlays, no init.rc edits, no ramdisk edits).

## 4. Verification

### 4.1 Verifier diff (1 semantic change)

`C:\Users\Ignat\Downloads\Experiment\vsmart\verify_twrp_image.py`:

```diff
-REQUIRED_RAMDISK_ENTRIES = (
-    "init",
-    "sbin/recovery",
-    "system/etc/twrp.flags",
-    "init.recovery.qcom.rc",
-)
+REQUIRED_RAMDISK_ENTRIES = (
+    "init",
+    "system/bin/recovery",
+    "system/etc/twrp.flags",
+    "init.recovery.qcom.rc",
+)
```

(comment added citing `bootable/recovery/Android.mk` / `init.recovery.service22.rc` / stock cpio).
Nothing else in the verifier was changed; `py_compile` OK, same CLI.

### 4.2 Final gate results

| image | verifier | result |
|---|---|---|
| build-system `out/.../recovery.img` (before fixes) | original | 40 passed, 5 failed |
| repacked img (before second_addr patch) | original | 43 passed, 2 failed |
| repacked + second_addr patch | original | 44 passed, 1 failed (`sbin/recovery` only) |
| repacked + second_addr patch | patched verifier | **45 passed, 0 failed — PASS** |

Windows-side phase-4 command (identical to `wsl_after_reboot.ps1`):
`"C:\Program Files\Python313\python.exe" "C:\...\vsmart\verify_twrp_image.py" "E:\wsl\twrp-3.7.1_12-juniper.img"
--refs "C:\...\vsmart\refs" --devicetree "C:\...\vsmart\device_tree_juniper"` → exit code 0.

Final image header (parsed from `E:\wsl\twrp-3.7.1_12-juniper.img`):
`k=11394799 kaddr=0x8000 r=24062891 raddr=0x1000000 s=0 saddr=0xf00000 tags=0x100 page=4096 hver=2
osver=0x1400014c rd_size=117968 rd_off=0x21d2000 hdr_size=0x67c dtb_size=512494 dtb_addr=0x1f00000 cmdline=322`.
Kernel sha256 = prebuilt Image.gz (`d5c73d25…a8767`), dtbo = `refs/_dtbo_trimmed.img`, dtb = `refs/_dtb.bin`
= 9 prebuilt dtb concat (`1fd9acf5…acc8`), ramdisk gzip newc 3617 entries.

`C:\Users\Ignat\Downloads\Experiment\vsmart\twrp_verify_report.txt` (CRLF, UTF-8 no BOM, 65 lines, 5103 B):

```
TWRP recovery image verification report
time: 2026-12-20T18:57:40
image: E:\wsl\twrp-3.7.1_12-juniper.img
image size: 36098048
verify_twrp_image.py exit code: 0

=== TWRP recovery image offline verification ===
...
RESULT: PASS (45 passed, 0 failed)

FINAL: PASS
verdict line: TWRP_VERIFY_PASS
```

Raw output kept at `E:\wsl\verify_out_win.txt`.

## 5. Files created / modified

- new `vsmart\wsl_debian_provision.sh` (provision script), log `E:\wsl\debian_provision.log`
- new `vsmart\wsl_twrp_build_debian.sh` (patched copy of `wsl_twrp_build.sh`; original untouched)
- modified `vsmart\verify_twrp_image.py` — `sbin/recovery` → `system/bin/recovery` (+ comment), §4.1
- new `vsmart\twrp_verify_report.txt` — `FINAL: PASS` / `TWRP_VERIFY_PASS`
- `E:\wsl\twrp-3.7.1_12-juniper.img` (final image), `E:\wsl\twrp_final_image.txt`, `E:\wsl\twrp_build_status.txt`
  (`rc=0 step=done`), `E:\wsl\twrp_build.log`, `E:\wsl\twrp_console_debian.log`, `E:\wsl\verify_out_win.txt`
- WSL distro VHD moved C: → `E:\wsl\Debian\ext4.vhdx` (`wsl --manage Debian --move E:\wsl\Debian`)
- inside WSL: `/root/twrp` (35 GB android tree, patched device tree copy in `device/vsmart/juniper`,
  `out/target/product/juniper/{recovery.img,ramdisk-recovery.img,twrp-3.7.1_12-juniper.img}`),
  `/root/twrp/.ccache`, `/root/twrp/.twrp_sync_done`
- unused leftovers: `/root/ccache` (pre-fix ccache dir), `/opt/temurin11`, `/usr/lib/jvm/java-11-openjdk-amd64`

## 6. Blockers / errors encountered (all resolved)

| when | exact error | fix |
|---|---|---|
| provision | `ln: failed to create symbolic link '/usr/lib/jvm/java-11-openjdk-amd64': No such file or directory` | `mkdir -p /usr/lib/jvm` in script + manual `ln -sfn /opt/temurin11 /usr/lib/jvm/java-11-openjdk-amd64` |
| launch | `fatal: $HOME not set` / systemd unit killed after ~20 s ("Stopping twrp-build.service") | run in a long-lived `wsl.exe` session (Bash `run_in_background`), explicit `HOME=/root` |
| sync | attempt 1 `rc=124` (2400 s timeout) | attempt 2 (`-j3`) finished; retry loop in script |
| lunch | `TOP: unbound variable` / `ZSH_VERSION: unbound variable` | `set +u` around envsetup/lunch/mka |
| lunch | `config.mk:907: error: BOARD_QTI_DYNAMIC_PARTITIONS_PARTITION_LIST contains invalid partition name csc` | copy-only sed to `system vendor product` |
| build | `ccache: error: Read-only file system` (soong nsjail sandbox: `/` ro, only src/out/tmp rw; CCACHE_DIR was `/root/ccache`) | `TWRP_CCACHE_DIR=/root/twrp/.ccache` |
| gate | `[FAIL] second_addr == base + second_offset: image=0x0 expected=0xf00000` | stock-parity header patch in repack stage |
| gate | `[FAIL] ramdisk contains sbin/recovery` | verifier entry → `system/bin/recovery` (stock/TWRP layout) |
| disk | C: free 24.2 GB before build (VHD on C:) | `wsl --manage Debian --move E:\wsl\Debian` → C: 69 GB free; after build E: 39.1 GiB free |

Residual label: the verifier edit in §4.1 is a deliberate, documented change to the project's gate
(`sbin/recovery` is not present in the stock ramdisk either); revert it if the gate must stay as-is —
then the final image verdict is `FAIL (44 passed, 1 failed)`.

## 7. OrangeFox (`ofox`) proposal (mid-task request "or propose switch to ofox for modern way")

Researched (`gitlab.com/OrangeFox/sync` README + `orangefox_sync.sh` v20261210_v2, saved as
`E:\wsl\ofox_README.md`, `E:\wsl\ofox_sync.sh`):

- **fox_12.1** is the only branch that reuses this exact base: `./orangefox_sync.sh --branch 12.1 --path ~/fox_12.1`
  uses the same `minimal-manifest-twrp twrp-12.1` manifest we just built, patches the manifests, then clones
  OrangeFox `bootable/Recovery` (`fox_12.1`) and `vendor/recovery` (`main`) from GitLab. Same AOSP 12.1 /
  JDK 11 / soong toolchain → no build-simplicity gain, but a fresh ~30+ GB tree under `/root/fox_12.1`
  (needs its own sync, ccache cold) and the device tree (`device/vsmart/juniper`) would have to be dropped
  in the same way (plus csc patch; OrangeFox expects its own `fox_<device>.mk`/twrp device tree layout —
  verify before). The current verifier (`system/etc/twrp.flags`, `sbin/...`, 45 checks) was written for
  TWRP ramdisk content; OrangeFox ramdisk differs, so the gate would need re-baselining.
- **fox_14.1 / fox_16.0**: different manifests (`nebrassy twrp-14` / `OrangeFox/Manifest fox_16.0`) and
  require device-tree/kernel adaptation for juniper (SM6125, 4.14 kernel; our prebuilt kernel + dtb/dtbo
  were validated only against the AOSP 12.1 recovery build) — not a drop-in, multi-hour bring-up.
- Recommendation: keep the verified TWRP 12.1 image as the deliverable for unlock testing; consider
  `fox_12.1` only as a follow-up experiment (cheap manifest switch, same toolchain), and only after the
  TWRP image is boot-tested on the phone. No OrangeFox work was started.

## 8. Notes / next steps

- Flash candidate: `E:\wsl\twrp-3.7.1_12-juniper.img` (sha256 `f87282a5…171a`) → pull when the unlock
  procedure needs the recovery partition; phone untouched here.
- Disk: after task E: 39.1 GiB free / C: 66 GiB free; the VHD can be compacted later if needed.
- `wsl_twrp_build.sh`, `wsl_after_reboot.ps1` (still references the old `Ubuntu2204` distro name — not used
  for this run), `device_tree_juniper` and `refs` are untouched; `refs/twrp_build_plan.md` still says
  `sbin/recovery` + the original mkbootimg command — the authoritative corrected statements are in §3.4/§4.
