# R3-41 — Stage the WSL2 Debian host for the crDroid 16 build (packages + repo init + juniper manifest)

Date: 2026-12-21, 07:12–07:30 UTC. Host-only (no adb/phone). No tracked files modified. No git commit/push.
Input: `agents_out/r3_26_crdroid16_build.md` (§1.1/1.3/1.4/3.2/3.4/5/6).

## STATUS: STOPPED at step 2 of 6 — host E: free fell below the 5 GB stop floor

| Step | State |
|---|---|
| 1. State check | **DONE** (§1) |
| 2. Install missing packages | **DONE** — 13 packages installed, `apt-get clean` run, verified (§2) |
| 3. sysctl `/etc/sysctl.d/99-android-build.conf` | **NOT RUN** — blocked by E: floor (§4, ready-to-run) |
| 4. `repo init` + `.repo/local_manifests/juniper.xml` + `repo manifest -o` | **NOT RUN** — blocked by E: floor (§4, ready-to-run) |
| 5. `/root/crdroid16_env.sh` | **NOT RUN** — blocked by E: floor (§4, content ready) |
| 6. This report + `agents_out/_r3_prep/` artifacts | **DONE** |

`repo sync` was **not** run (not approved; no `/root/crdroid16` exists).

**STOP TRIGGER (hard constraint "E: free < 5 GB → stop and report")**: host E: free went
11.28 GB (07:13) → 5.4 GB (07:26, right after apt) → 4.86 GB → 4.18 GB (07:28) → **825 MB
(07:29:29 UTC)**, while this task was idle between commands.

**Addendum 07:32 UTC**: a final read-only `df` probe hung and then failed with
`Wsl/Service/CreateInstance/E_FAIL` (WSL error code 6 at step 2, "Не удалось запустить
распространение") — i.e. the Debian distro could no longer be started because host E: was full.
The report artifacts below were written to C: before that. No further WSL commands were run.

**Cause is NOT this task's apt step** (63.9 MB download / 286 MB installed): the WSL VHDX
(`E:\wsl\Debian\ext4.vhdx`, 85,443,215,360 B at 07:13) grew to 93,697,605,632 B (07:26) and
then 97,724,137,472 B (07:29:29) because **parallel agents inside the same WSL distro were
writing multi-GB files at 07:10–07:29** (all inside ext4, i.e. inside the VHDX):

| File (inside WSL) | Size | mtime (UTC) |
|---|---|---|
| `/root/twrp/out/soong/build.ninja` | 2.39 GB | 07:10 |
| `/root/b8/dl/b8_ota.zip` | 1.93 GB | 07:18 |
| `/root/b8/img/system.img` | 1.73 GB | 07:22 |
| `/root/b8/img/product.img` | 1.52 GB | 07:22 |
| `/root/r306/gsi/gsi16.zip` | 0.92 GB | 07:25 |
| `/root/k38/out/vmlinux.o` + `vmlinux` + `.tmp_vmlinux{1,2}` | ~1.46 GB | 07:23–07:24 |
| `/root/b8/img/vendor.img` | 0.60 GB | 07:22 |
| `/root/twrp/out/build-twrp_juniper.ninja` | 0.50 GB | 07:10 |
| `/root/b8/img/system_ext.img` | 0.35 GB | 07:23 |
| `/root/avb_twrp/*.img` | 0.20 GB | 07:22 |
| `/root/k38/out_repro/` (new, 07:27), `/root/r306/` | growing | 07:27 |

`df -h` inside WSL went `/dev/sdd 77G→78G→85G→86G→87G used` in the same window; the space
is real usage inside the distro, not a WSL reporting artefact. A dynamic VHDX does not shrink
when files are deleted; E: cannot be recovered without deleting/hard-parking those trees or
moving the distro off E:.

## 1. State check (2026-12-21 07:12 UTC, before any change)

```
Debian forky/sid  (VERSION_CODENAME=forky, ID=debian)
Linux DESKTOP-3S2KROU 6.18.58.1-microsoft-standard-WSL2 #1 SMP PREEMPT_DYNAMIC x86_64 GNU/Linux
df: /dev/sdd  1007G  77G used  880G avail  9% /        (inside WSL ext4)
    E:\        448G  436G used   12G avail  98% /mnt/e   (host E: holds the VHDX)
free: Mem 15Gi total, 4.0Gi used, 11Gi available; Swap 4.0Gi (172Ki used)
ulimit -n: 10240
repo: launcher 2.75 at /usr/local/bin/repo
git: 2.53.0;  git-lfs: 3.8.1 (GitHub; linux amd64; go 1.27.3)
python3: 3.14.11;  ccache: 4.14.3
host volumes (PowerShell Get-Volume): C: 953.8 GB size / 48.11 GB free; E: 447.0 GB size / 11.28 GB free
E:\wsl\Debian\ext4.vhdx = 85,443,215,360 B (79.6 GiB) @ 07:13
/root/crdroid16, /root/crDroid*, /root/rom: do not exist
/etc/sysctl.d: only README.sysctl
/root/.gitconfig: [user] name=builder email=builder@localhost; [safe] directory = * (repeated)
C:\Users\Ignat\.wslconfig: only [experimental] bestEffortDnsParsing=true (no [wsl2] memory/swap — unchanged)
```

## 2. Package install — DONE

- `apt-cache policy` verified candidates on forky for all 13 missing names (+ `git-lfs` 3.8.1-2 already installed → skipped).
- Missing from the full R3-26 §3.2 list, confirmed by `dpkg-query`:
  `erofs-utils imagemagick protobuf-compiler python3-protobuf lib32readline-dev libdw-dev libgnutls28-dev libsdl1.2-dev xxd libgl1-mesa-dev libx11-dev x11proto-core-dev libwxgtk3.2-dev`
  (`xxd` was `un` in `dpkg -l`; candidate `2:9.2.0858-1+b1`).
- Exact commands run (inside WSL as root, `DEBIAN_FRONTEND=noninteractive`):
  ```bash
  apt-get update                        # fetched 496 kB (forky main amd64/i386 diffs)
  apt-get install -y --no-install-recommends \
    erofs-utils imagemagick protobuf-compiler python3-protobuf \
    lib32readline-dev libdw-dev libgnutls28-dev libsdl1.2-dev xxd \
    libgl1-mesa-dev libx11-dev x11proto-core-dev libwxgtk3.2-dev
  apt-get clean
  ```
  (pre-flight `apt-get install -s --no-install-recommends` → 185 NEW, RC 0; log in `_r3_prep/apt_sim.log`).
- Result (`apt_install.log`):
  `0 upgraded, 185 newly installed, 0 to remove and 48 not upgraded.`
  **`Need to get 63.9 MB of archives.`** → **`After this operation, 286 MB of additional disk space will be used.`**
  `apt install RC=0`, `apt-get clean` run; `/var/cache/apt/archives` = 56 KB after.
- Post-install verification (`dpkg-query -W` → all `install ok installed`):
  erofs-utils 1.9.4-1 · imagemagick 8:7.1.2.36+dfsg1-2 · protobuf-compiler 3.21.12-17 ·
  python3-protobuf 3.21.12-17 · lib32readline-dev 8.3-5 · libdw-dev 0.197-2 ·
  libgnutls28-dev 3.8.14-2 · libsdl1.2-dev 1.2.78-1 · xxd 2:9.2.0858-1+b1 ·
  libgl1-mesa-dev 26.3.2-2 · libx11-dev 2:1.8.14-1 · x11proto-core-dev 2025.1-1 ·
  libwxgtk3.2-dev 3.2.12+dfsg1-1 · git-lfs 3.8.1-2 (pre-existing).
  Tools on PATH: `/usr/bin/mkfs.erofs` (erofs-utils 1.9.4), `/usr/bin/protoc` (libprotoc 3.21.12),
  `/usr/bin/xxd`, `/usr/bin/convert`, `/usr/bin/magick`. No `libxml2` / `libncurses5` packages were touched.
- Side note: apt installed `libsdl3-dev`/`libsdl2-dev` as deps of forky's `libsdl1.2-dev`; no `apt upgrade` run.

Disk around step 2:
| Point | `/mnt/e` avail (df) | host E: free (PowerShell) | VHDX bytes |
|---|---|---|---|
| before apt (07:16) | 12G | 11.28 GB (07:13) | 85,443,215,360 (07:13) |
| after apt + clean (07:26) | 5.4G | 4.86 GB (07:26) | 93,697,605,632 (07:26) |
| after apt + 2 min idle (07:28) | 4.3G | 4.18 GB | 94,100,258,816 (07:27:44) |
| last reading (07:29:29) | **825M** | (not re-read) | 97,724,137,472 |

## 3. Not executed — steps 3–5 blocked by the E: stop floor

Nothing below was written. The exact commands (from R3-26 §6, forky-adapted) to run once
E: is made safe again:

```bash
# STEP 3 — sysctl (minimal)
cat > /etc/sysctl.d/99-android-build.conf <<'CONF'
fs.inotify.max_user_watches=524288
fs.file-max=2097152
CONF
sysctl --system && cat /proc/sys/fs/inotify/max_user_watches   # expect 524288

# STEP 4 — repo init (NO sync)
mkdir -p /root/crdroid16 && cd /root/crdroid16
repo init -u https://github.com/crdroidandroid/android.git -b 16.0 --git-lfs --no-clone-bundle --depth=1

# STEP 4b — local manifest .repo/local_manifests/juniper.xml
mkdir -p /root/crdroid16/.repo/local_manifests
cat > /root/crdroid16/.repo/local_manifests/juniper.xml <<'XML'
<?xml version="1.0" encoding="UTF-8"?>
<manifest>
  <!-- UNPUBLISHED placeholders: replace <org> with our published GitHub org; remote="github" == https://github.com/ -->
  <project path="device/vsmart/juniper"        name="<org>/android_device_vsmart_juniper"        remote="github" revision="16.0" />
  <project path="vendor/vsmart/juniper"        name="<org>/proprietary_vendor_vsmart_juniper"    remote="github" revision="16.0" />
  <!-- kernel: LineageOS sm6125 (4.14) or our fork (UNPUBLISHED placeholder) -->
  <project path="kernel/vsmart/juniper"        name="LineageOS/android_kernel_xiaomi_sm6125"      remote="github" revision="lineage-23.2" />
  <!-- SM6125 common tree + blobs: only LineageOS/TheMuppets have lineage-23.2 branches -->
  <project path="device/xiaomi/sm6125-common"  name="LineageOS/android_device_xiaomi_sm6125-common" remote="github" revision="lineage-23.2" />
  <project path="vendor/xiaomi/sm6125-common"  name="TheMuppets/proprietary_vendor_xiaomi_sm6125-common" remote="github" revision="lineage-23.2" />
  <project path="hardware/xiaomi"              name="LineageOS/android_hardware_xiaomi"          remote="github" revision="lineage-23.2" />
</manifest>
XML

# STEP 4c — validate
cd /root/crdroid16
repo manifest -o /root/crdroid16/manifest-out.xml      # must parse; grep juniper/sm6125/hardware/xiaomi
git -C /root/crdroid16/.repo/manifests log -1 --format='%H %ci %s'   # pinned manifest commit
repo info | head -40
du -sh /root/crdroid16/.repo

# STEP 5 — /root/crdroid16_env.sh (source helper)
cat > /root/crdroid16_env.sh <<'SH'
# source /root/crdroid16_env.sh — crDroid 16 (juniper) build env on WSL2 Debian
export USE_CCACHE=1
export CCACHE_EXEC=/usr/bin/ccache
export CCACHE_DIR=/root/ccache
ccache -M 10G >/dev/null 2>&1          # MODEST on purpose: host E: (VHDX) is the disk bottleneck; 50G is NOT recommended
ccache -o compression=true >/dev/null 2>&1
export ALLOW_MISSING_DEPENDENCIES=true
export LC_ALL=C
export TARGET_PRODUCT=lineage_juniper
ulimit -n 65536 2>/dev/null || true
# No host JDK: crDroid 16 uses in-tree prebuilts/jdk/jdk21 (do not set JAVA_HOME / OVERRIDE_ANDROID_JAVA_HOME).
# RAM 15 GiB + 4 GiB swap on this host: cap parallelism, e.g.  m bacon -j8  (do not use default -j20).
# Do NOT run repo sync until host E: has >= ~350 GB free (R3-40 storage audit decides when).
# Build: cd /root/crdroid16 && source build/envsetup.sh && breakfast juniper && m bacon -j8   (never pipe breakfast)
SH
```

Notes to carry over:
- `repo init` in R3-26 §1.3/§6 has **no `--depth=1`**; the task asked for it. `--depth=1` only shallow-clones
  the manifest repo (`.repo/manifests` + `.repo/repo`); if that flag errors on repo 2.75, retry without it.
- Manifest head recorded in R3-26 §1.1: branch `16.0` = `682ead12d95711438f71d34368127efae8bc8adf` (2026-11-17);
  re-verify live at init time (`repo info` / `.repo/manifests git log -1`).
- Skeleton discrepancy to settle when writing BoardConfig: §1.4 puts the kernel at `kernel/vsmart/juniper`,
  while `device/xiaomi/sm6125-common/BoardConfigCommon.mk` (per §2.3) defaults
  `TARGET_KERNEL_SOURCE := kernel/xiaomi/sm6125` → either use path `kernel/xiaomi/sm6125` or override
  `TARGET_KERNEL_SOURCE` in `device/vsmart/juniper/BoardConfig.mk`. The §1.4 placeholders
  `<org>/…` are unpublished names; `hardware/xiaomi`, `sm6125-common`, `vendor/...` are real upstream repos.
- `crdroid.dependencies` must NOT list HyperRamzey / local / LineageOS device+kernel repos (roomservice
  `validate_repository` rejects them) — manual `juniper.xml` is the right place (R3-26 §1.4).

## 4. Exact next command to start the sync (once disk is ready)

```bash
MSYS_NO_PATHCONV=1 WSL_UTF8=1 wsl.exe -d Debian -u root -- bash -lc '
  source /root/crdroid16_env.sh && cd /root/crdroid16 && repo sync -c -j8'
# on interrupt/failure (R3-26 README): repo sync --force-sync --no-tags --no-clone-bundle -j8
# then (device repos only): repo sync -c -j8 device/vsmart/juniper vendor/vsmart/juniper kernel/vsmart/juniper \
#                                         device/xiaomi/sm6125-common vendor/xiaomi/sm6125-common hardware/xiaomi
```
Prerequisite: `repo init` + `juniper.xml` from §3 above must have been run, and **E: free ≥ ~350 GB**
(or the distro moved off E:) — R3-40 storage audit owns that decision.

## 5. Artifacts (copied to `agents_out/_r3_prep/`)

- `apt_sim.log` — `apt-get install -s --no-install-recommends` (185 NEW)
- `apt_install.log` — full real install log (size lines + all 185 Setting up lines)
- `df_before_apt.log`, `df_after_apt.log` — `df -h / /mnt/e` snapshots
- WSL-side logs remain in `/root/r3_41/` (same 4 files).

## 6. Blockers / recommendation

1. **E: is at 825 MB free and was still falling ~1–2 GB/min** from parallel agents' WSL writes
   (`/root/b8`, `/root/k38`, `/root/r306`, `/root/twrp` rebuild). Moving/widening the WSL VHDX or
   stopping the parallel writers is a prerequisite for ANY further crDroid staging (and for the
   rest of the team). `repo init` was deliberately not attempted — it writes into the same VHDX.
2. **RAM/swap unchanged** (15 GiB + 4 GiB): `.wslconfig` needs `[wsl2] memory=24GB processors=16 swap=16GB`
   + `wsl --shutdown` before the build (R3-26 §3.5) — not done (host-level change outside this task).
3. Nothing in `/root/crdroid16`, `/etc/sysctl.d/99-android-build.conf` or `/root/crdroid16_env.sh`
   exists yet; re-run §3 after the disk fix (≈1 min + `repo init` ~tens of MB).
