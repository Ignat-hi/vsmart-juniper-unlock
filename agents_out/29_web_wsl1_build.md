# 29 — Building TWRP 12.1 under WSL1; Docker Desktop Hyper-V backend; QEMU/KVM

**Date:** 2026-12-20
**Type:** web research only. No adb, no phone access, no subagents, no system changes were made. Nothing on this host was installed, enabled, or reconfigured; every command below is a recommendation for the operator to run later.
**Question:** Is WSL1 viable for building TWRP 12.1 (AOSP 12.1 / LineageOS 19.1 / minimal TWRP manifest) on Windows 11, with which workarounds and commands? Is Docker Desktop's Hyper-V backend (and Docker Engine without WSL2) an option? What about QEMU/KVM?

---

## 1. Verdict summary

### 1.1 WSL1 for TWRP 12.1 — **not supported and unproven; high-risk; in use here because WSL2 is currently blocked**

- **No confirmed success report was found** for building Android 12.1 / LineageOS 19.1 / TWRP 12.1 under WSL1. The last *confirmed* WSL1 Android builds in the sources found are LineageOS 15.1/16.0 (2018–2019), and they needed WSL-specific patches (notably a `dex2oat` single-thread workaround and, before the patches were merged, build-system fixes).
- The last well-documented WSL1 attempt at a newer branch — **LineageOS 17.1 on WSL1** (XDA, 2020) — failed during Soong/Blueprint bootstrap with `loading 'out/soong/.minibootstrap/build-globs.ninja': Exec format error` (after `Build sandboxing disabled due to nsjail error`), and the reply was "It's a WSL 1 issue, upgrade to WSL 2" with no WSL1 fix posted: <https://xdaforums.com/t/guide-how-to-build-android-on-windows.3750175/page-29> and <https://xdaforums.com/t/problem-with-compiling-custom-rom.4041917/>.
- WSL1's structural limitations that can bite an AOSP 12.1 build:
  - **No 32-bit ELF execution** (WSL1 is 64-bit only; older AOSP host tools such as 32-bit `bison`/`flex`/`ijar` broke, later fixed upstream by 64-bit prebuilts — Google updated bison/flex to 64-bit and removed ijar before LineageOS 16): <https://github.com/microsoft/WSL/issues/1771>, XDA thread page 1.
  - **No loop devices / ext4 mount / FUSE**: <https://github.com/microsoft/WSL/issues/131> (closed as `fixed-in-wsl2`), <https://github.com/microsoft/WSL/issues/4980>.
  - **No `mknod`** (EPERM even as root): <https://github.com/microsoft/WSL/issues/7629>.
  - **No arbitrary xattrs** on DrvFs (only WSL-internal metadata EAs and the special `system.wsl_case_sensitive` case flag are documented): <https://learn.microsoft.com/en-us/windows/wsl/file-permissions>, <https://devblogs.microsoft.com/commandline/improved-per-directory-case-sensitivity-support-in-wsl/>.
  - **Case sensitivity on Windows drives (`/mnt/*`) is off by default**; Android's build aborts on a case-insensitive filesystem. On NTFS this is fixable (per-directory `fsutil` flag, `wsl.conf case=dir|force`, or the `system.wsl_case_sensitive` xattr), but in WSL1 the flag is **not inherited** by new directories per current Microsoft docs, so every directory may need explicit marking: <https://learn.microsoft.com/en-us/windows/wsl/case-sensitivity>, <https://github.com/microsoft/WSL/issues/4651>, <https://github.com/MicrosoftDocs/WSL/issues/383>.
  - **Open severe WSL1 DrvFs inotify hang bug (#41721, opened 2026-09-29, still open on 2026-12-20)**: file watchers on `/mnt/*` combined with a parallel build that deletes/regenerates watched directories can leave a process unkillable; `wsl --shutdown` / `wsl --terminate` then hang forever and only a full Windows reboot clears it. <https://github.com/microsoft/WSL/issues/41721>. On the WSL1 *native* filesystem (`~/…`) this DrvFs-specific bug does not apply, so keep the tree off `/mnt/*` and avoid IDE watchers on `/mnt/*`.
  - **Performance**: Microsoft's own comparison says WSL2 is up to 20x faster than WSL1 when unpacking a tarball and 2–5x faster for `git clone`, `npm install`, `cmake`; the one place WSL1 wins is cross-OS access to `/mnt/*`, which is exactly where a build should not live. <https://learn.microsoft.com/en-us/windows/wsl/compare-versions>.
  - **Memory/OOM**: Android 12 builds are RAM-hungry (TWRP 12.1 guide: ≥16 GB RAM, ≥200 GB disk; full AOSP latest: 64 GB minimum, 400 GB disk; XDA LineageOS 17.1 on an 8 GB host hit `java.lang.OutOfMemoryError: Java heap space` near the end, fixed by much larger swap). WSL1 has OOM/crash reports of its own with multiple shells + VS Code workspaces (<https://github.com/microsoft/WSL/issues/12802>).
- **What still makes WSL1 tempting**: it needs **no hardware virtualization / Hyper-V / nested virtualization**. If WSL2 cannot run on this host (virtualization disabled in firmware, or the host is a VM without nested virtualization), WSL1 is the only local Linux-compatible option short of a remote build machine. If hardware virtualization *is* available, **WSL2 (or a Hyper-V Ubuntu VM) is strictly better**.
- **Best-effort WSL1 configuration** (only if WSL2 is truly unavailable): WSL1 Ubuntu 20.04/22.04, source tree in the native WSL1 filesystem (`~/twrp`, case-sensitive by default), 64-bit-only host tools, no `/mnt/*` paths for source, `out`, ccache or repo cache, no file watchers on `/mnt/*`. Exact commands are in §4.2. If the tree must live on NTFS (`/mnt/d/...`), §4.3 lists the `fsutil` / `wsl.conf` / registry workarounds and their caveats.
- **Host-local context (parallel-agent probe reports in `agents_out`, read after this web research was drafted; not produced by this task):** on THIS host WSL2 is currently **blocked** — `wsl --import ... --version 2` fails with `Wsl/Service/RegisterDistro/ERROR_VIRTDISK_PROVIDER_NOT_FOUND` (0xC03A0014) when creating `E:\wsl\Ubuntu2204\ext4.vhdx` (WSL 3.0.5.0, kernel 6.18.58.1-1, Windows 11 IoT Enterprise 10.0.26200.10075); see `agents_out/04_wsl_state.md`. A WSL1 distro `wsl1probe` (Ubuntu 22.04.5, imported with `--version 1` in 53 s) is registered and is where the TWRP 12.1 build is running (`/root/twrp` on `wslfs`). As of the last log read (03:51 local), it was in `repo sync`, hitting HTTP 429 rate limits from android.googlesource.com; the attempt ended at 04:04:51 local with `rc=1`, `step=repo sync` (`E:\wsl\twrp_build_status.txt`), so no compile stage was reached (`agents_out/08_wsl1.md`, `E:\wsl\twrp_build.log`, `agents_out/wsl_twrp_build.sh`). Local probes on WSL 3.0.5.0 refine two older GitHub findings: `mknod` succeeds as metadata-only emulation, and tmpfs/bind mounts and `unshare -m` work; loop devices and `/dev/kvm` do not exist, `mount -o loop` fails EPERM; the `wslfs` rootfs is case-sensitive even though the NTFS case flag on its directory is off; `/mnt/c` and `/mnt/e` are DrvFs `case=off` (the build script's `/mnt/e/wsl/twrp` probe correctly failed rc=3 and fell back to `/root/twrp`). Host: 20 logical CPUs, 32 GB RAM (+32 GB swap), ~99–102 GiB free on E:, dd 297 MB/s, ~900 files/s create. Details in §9.
- **Verdict:** In general, if virtualization works: **use WSL2, or a Hyper-V Ubuntu VM, not WSL1** — Android 12.1 on WSL1 is unsupported and unproven, and nothing found in public sources confirms a clean Android 12.1 build on WSL1. **On this host specifically**, WSL2 is currently blocked by the VHDX provider fault and the Hyper-V/WHP features are disabled, so WSL1 is the only working local Linux environment already in use; whether a resumed `repo sync` → Soong → `mka recoveryimage` run completes is the decisive empirical test. If it fails at Blueprint/Soong (the documented 2020 WSL1 failure mode), the fallbacks are enabling `HypervisorPlatform` (admin + reboot) for QEMU-WHPX/VMware, enabling Hyper-V (admin + reboot; VHDX path untested under the current fault), or a remote build host.

### 1.2 Docker Desktop Hyper-V backend — **yes, WSL2 is not mandatory (conditions apply)**

- Docker Desktop for Windows has **three backends: WSL 2 (default), Hyper-V, and Docker VMM**. "Hyper-V is only available with all-users installation." <https://docs.docker.com/desktop/setup/install/windows-install/>
- Hyper-V backend requirements (Docker docs, x86_64):
  - Windows 10 64-bit Enterprise/Pro/Education 22H2 (19045) **or** Windows 11 64-bit Enterprise/Pro/Education **23H2 (build 22631) or higher**.
  - `LanmanServer` (Server service) enabled, start mode Automatic.
  - **Turn on Hyper-V and Containers Windows features.**
  - 64-bit CPU with SLAT, 8 GB RAM, hardware virtualization enabled in BIOS/UEFI; inside a VM, the host must expose nested virtualization.
- Install mode: **all-users install (Administrator)**. Per-user install offers only WSL 2 and Docker VMM. `--backend=hyper-v` cannot be combined with `--user`; `--always-run-service` is required for the Hyper-V backend (`com.docker.service`), `--hyper-v-default-data-root=<path>` sets the VM disk location.
- Edition caveat for this host: Docker documents "Enterprise, Pro, or Education" and does **not** explicitly name Windows 11 IoT Enterprise. Microsoft states Windows IoT Enterprise is "a full version of Windows Enterprise … a binary equivalent to Windows Enterprise" (<https://learn.microsoft.com/en-us/windows/iot/iot-enterprise/overview>), so Hyper-V should exist; verify on the host (see §5.3) before committing.
- After install, if the admin account differs from the user account, add the user to `docker-users` (`net localgroup docker-users <user> /add`); Docker warns that group membership grants daemon-socket access **equivalent to administrative privileges**.
- **Linux containers** run inside a Linux VM managed by Docker Desktop's Hyper-V backend — Linux containers cannot run directly on the Windows kernel: <https://learn.microsoft.com/en-us/virtualization/windowscontainers/deploy-containers/set-up-linux-containers>.
- **Docker Engine**: there is no native Linux Docker Engine on Windows 11. Options without WSL2 are (a) Docker Desktop Hyper-V backend, or (b) a plain Hyper-V Ubuntu VM with Docker Engine (or with a direct TWRP build environment). A plain Hyper-V Ubuntu VM avoids Docker Desktop licensing entirely and is the cleaner choice if the only goal is building TWRP.
- **On this host (parallel-agent read-only inventory, `agents_out/09_vm_alternatives.md`):** Docker Desktop is not installed (only stale 2026-08-17 installer logs); `Microsoft-Hyper-V-All`, `HypervisorPlatform`, `Containers`, `Microsoft-Hyper-V-Hypervisor`, `Microsoft-Hyper-V-Management-PowerShell` are all **Disabled**; `VirtualMachinePlatform` is Enabled; a Windows hypervisor is active (VBS Running, `HypervisorPresent=True`); VMware Workstation 17.5.0 is installed (Linux VM last ran 2026-09-14 on native VT-x) but likely needs `HypervisorPlatform` enabled under the active hypervisor; VirtualBox 7.2.22 is installed but its CLI is currently broken. The Docker Desktop Hyper-V backend is therefore an option only after an admin turns on Hyper-V + Containers and reboots; it is untested whether Hyper-V VMs would work while the WSL2 VHDX path reports `ERROR_VIRTDISK_PROVIDER_NOT_FOUND` (flagged uncertain in `09_vm_alternatives.md` §4).
- **Licensing**: Docker Desktop is free for personal use, education, non-commercial open source, and small businesses (<250 employees and <$10M annual revenue); otherwise a paid subscription is required. Check before using Docker Desktop rather than a plain VM.

### 1.3 QEMU/KVM — **not a workaround; KVM is Linux-only**

- KVM is a Linux kernel module; it does not exist on Windows.
- QEMU on Windows can use **WHPX** (Windows Hypervisor Platform accelerator) for hardware acceleration, which requires the `HypervisorPlatform` Windows feature and hardware virtualization/Hyper-V support: <https://www.qemu.org/docs/master/system/whpx.html>. Without it QEMU falls back to **TCG** (pure software emulation), which is far too slow for an AOSP/TWRP build.
- Therefore QEMU adds nothing beyond Hyper-V/WSL2 when virtualization is available, and is impractical when it is not. If virtualization is disabled, **no** accelerated VM option (WSL2, Hyper-V, Docker Desktop, QEMU-WHPX) works.
- **On this host (`agents_out/07_qemu_plan.md`):** QEMU is not installed, but winget offers `SoftwareFreedomConservancy.QEMU` 11.2.0; `HypervisorPresent=True` while the `HypervisorPlatform` optional feature is **Disabled**, so `-accel whpx` will not initialize until an admin runs `DISM /online /Enable-Feature /FeatureName:HypervisorPlatform /All` and reboots; QEMU-TCG (`-accel tcg,thread=multi`) works without admin but is estimated ~3–6x slower (budget ~2.5–4.5 h instead of 1–2 h for the whole job).

---

## 2. WSL1 vs WSL2 background (why this matters for a build)

From Microsoft's comparison page <https://learn.microsoft.com/en-us/windows/wsl/compare-versions>:

| Property | WSL1 | WSL2 |
|---|---|---|
| Full Linux system-call compatibility | No (translation layer `lxcore.sys`) | Yes (real Linux kernel in lightweight VM) |
| Full Linux kernel | No | Yes |
| Performance, cross-OS file access (`/mnt/*`) | **Faster** | Slower (9P / network-style share) |
| Performance, native Linux filesystem | Slower | **Much faster** (up to 20x tarball unpack, 2–5x git clone/npm/cmake vs WSL1) |
| Hardware virtualization required | **No** | Yes (Virtual Machine Platform) |
| systemd | No | Yes |
| Strict memory requirements | Yes (uses Windows memory directly) | Grows/shrinks, but cached memory isn't returned until shutdown; can be capped via `.wslconfig` |

Microsoft recommends WSL2 unless a specific WSL1-only requirement applies (cross-OS `/mnt` tooling, strict memory, VirtualBox, same LAN IP, serial/USB). An Android/TWRP build does **not** match any WSL1-only advantage: it wants a fast, POSIX-complete, case-sensitive native filesystem — i.e. the exact profile WSL2 is designed for.

WSL1 is still present and usable on current Windows 11 builds: issue #41721 is filed against WSL 2.7.14.0 on Windows 11 24H2 (10.0.26100.9448), Ubuntu 22.04 imported as version 1, kernel string `4.4.0-26100-Microsoft` (2026-09-29). So WSL1 has not been removed; it is simply not where fixes go.

---

## 3. Issue-by-issue findings for a TWRP 12.1 build under WSL1

### 3.1 Case-sensitive filesystem

**Why it matters:** AOSP's build refuses to run on a case-insensitive filesystem. Error reported by users: `You are building on a case-insensitive filesystem. Please move your source tree to a case-sensitive filesystem.` / `Case-insensitive filesystems not supported` (<https://github.com/microsoft/WSL/issues/4651>, where a LineageOS 16 build on `/mnt/e` failed with DrvFs mounted `case=off`).

**Where filesystems stand:**
- WSL1 **native** distro filesystem (`~/…`): case-sensitive by default; `fsutil` cannot change it (<https://learn.microsoft.com/en-us/windows/wsl/case-sensitivity>, "Directories in the WSL (Linux) file system are case sensitive by default (and cannot be set to be case insensitive using the fsutil.exe tool)").
- Windows NTFS drives mounted at `/mnt/*` via DrvFs: **case-insensitive by default** (`case=off`).

**Per-directory flag via `fsutil.exe` (Windows side):**
```powershell
# Query (works on NTFS dirs)
fsutil.exe file queryCaseSensitiveInfo D:\twrp
# Enable (must be an EMPTY directory; requires admin and NTFS permissions)
fsutil.exe file setCaseSensitiveInfo D:\twrp enable
# Disable
fsutil.exe file setCaseSensitiveInfo D:\twrp disable
```
Microsoft Learn states: "A directory must be empty in order to change the case sensitivity flag attribute on that directory. You cannot disable the case sensitivity flag on a directory containing folders/files whose names differ on only by case." (<https://learn.microsoft.com/en-us/windows/wsl/case-sensitivity>). The directory needs "Write attributes", "Create files", "Create folders", "Delete subfolders and files" permissions; only local NTFS supports it (not FAT/SMB/ReFS per that page).

**WSL1 inheritance gap (current docs):** "When a distribution is running in WSL 1 mode, the per-directory case sensitivity flag is not inherited; directories created in a case sensitive directory are not automatically case sensitive themselves. You must explicitly mark each directory as case sensitive" (<https://learn.microsoft.com/en-us/windows/wsl/case-sensitivity>). This differs from the 2018 devblog that announced inheritance (<https://devblogs.microsoft.com/commandline/improved-per-directory-case-sensitivity-support-in-wsl/>); the current Learn page is the newer statement and explicitly calls out WSL1, so assume new subdirectories under `/mnt/*` need explicit marking in WSL1.
This is why the community workaround (from 2019, <https://github.com/MicrosoftDocs/WSL/issues/383>) was a recursive loop after populating the tree:
```cmd
for /d /r D:\twrp %a in (**) do fsutil.exe file setCaseSensitiveInfo %a enable
```
That loop is slow ("can be slow, even on an SSD") and may hit the "directory is not empty" rule on current builds, so the safer sequence is: create an **empty** directory → set the flag → clone/unpack into it (and, on WSL1, check a freshly created subdirectory with `queryCaseSensitiveInfo` to confirm inheritance; if not inherited, mark directories explicitly).

**Mount options (`/etc/wsl.conf`):** from <https://learn.microsoft.com/en-us/windows/wsl/case-sensitivity>:
```ini
[automount]
options = case = off     # default: all DrvFs dirs case-insensitive
# options = case = dir   # per-directory flag honoured; new WSL dirs are case-sensitive
# options = case = force # treat ALL NTFS directories as case-sensitive (WSL1 only)
```
`case = force` is "only supported for mounting drives on Linux distributions running as WSL 1 and may require a registration key":
```cmd
reg.exe add HKLM\SYSTEM\CurrentControlSet\Services\lxss /v DrvFsAllowForceCaseSensitivity /t REG_DWORD /d 1
```
then in WSL `wsl --shutdown` (from Windows) and restart. Check with `mount | grep /mnt/c` — the DrvFs options should include `case=force`. The WSL #4651 thread points at the fix in <https://github.com/microsoft/WSL/issues/101#issuecomment-370293978> (search-result level reference; the registry key and option are confirmed by the Learn page above).

**From inside WSL (xattr route, build 17692+):** per <https://devblogs.microsoft.com/commandline/improved-per-directory-case-sensitivity-support-in-wsl/>, the per-directory flag is exposed as the extended attribute `system.wsl_case_sensitive` (`0` = insensitive, `1` = sensitive):
```bash
sudo apt install attr
getfattr -n system.wsl_case_sensitive /mnt/d/twrp
setfattr -n system.wsl_case_sensitive -v 1 /mnt/d/twrp
```
Requirements: none of the folder's descendants may be open in WSL; the right NTFS permissions; only local NTFS; cannot disable if names differ only by case. (This is a WSL-defined xattr on DrvFs, not evidence of general `user.*` xattr support — see §3.4.)

**Git:** when Git runs on a case-sensitive directory, set `git config --global core.ignorecase false` so Git does not fold case itself. (`core.ignorecase` defaults to true when Git detects a case-insensitive filesystem.)

**Conflict with the old devblog:** the 2018 posts say DrvFs defaults `case=off` and that new WSL-created directories are case-sensitive when `case=dir`; the 2018 improved-support post says WSL1 inherited the flag. The current Learn page says WSL1 does not inherit. Treat current Learn + actual `queryCaseSensitiveInfo` results on the host as authoritative.

### 3.2 Loop devices, `mount`, FUSE

- WSL1 has no loop devices and cannot loop-mount filesystems: `mount -t ext4 /tmp/test /mnt/test` → "mount: Could not find any loop device…", `modprobe loop` fails, Microsoft closed <https://github.com/microsoft/WSL/issues/131> as **fixed in WSL2** (not WSL1); FUSE was not supported/roadmapped there. <https://github.com/microsoft/WSL/issues/4980> (2020) is a duplicate asking for loop devices in WSL1 — again pointed at WSL2; commenters noted WSL2 has `/dev/loop0..loop7, loop-control`.
- **Host-local probe, WSL 3.0.5.0 on Windows 11 26200 (`agents_out/08_wsl1.md`):** `losetup -f` → "cannot find an unused loop device: No such device"; `mount -o loop /tmp/img /tmp/mnttest` → "mount failed: Operation not permitted" (rc=1). However `mount -t tmpfs tmpfs /tmp/mnttest`, `mount --bind`, and `unshare -m` **do work**, and symlinks/hardlinks work on `wslfs`. So "WSL1 cannot mount anything" is too broad for this 2026 build; loop/block-device mounts remain impossible, and there is no `/dev/kvm`.
- **Impact on TWRP 12.1:** `mka recoveryimage` packs a boot/recovery image (kernel + ramdisk cpio) using host tools (`mkbootimg`, `mke2fs` for userdata-like images if any); it does **not** require loop-mounting an ext4 image. Loop/mount would matter for building/using emulator system images or mounting images for inspection, not for the recovery image. So this WSL1 gap is **unlikely to block `recoveryimage`**, but it blocks workflows that loop-mount images inside the build host.
- Workaround if image mounting is ever needed: do it on the Windows side with OSFMount/7-Zip/WSL2, or use a small helper VM; not inside WSL1.

### 3.3 `mknod` / special files

- Older WSL1 builds reject `mknod`: issue <https://github.com/microsoft/WSL/issues/7629> shows `mknod console c 5 1` → "Operation not permitted" on WSL1 even as root (the same report shows "Operation not supported" in its WSL2 test; location/mount not established).
- **Host-local probe, WSL 3.0.5.0 on Windows 11 26200 (`agents_out/08_wsl1.md`):** `mknod /tmp/mynull c 1 3` and `mknod /tmp/myblk b 7 0` **succeed** as root on `wslfs`, creating metadata-only emulated nodes (ls shows character/block device types, but no real device is behind them). There is still no `/dev/loop*` and no `/dev/kvm`. So newer WSL1 can create inert device nodes; do not rely on them for real devices.
- Microsoft's 2018 devblog "Chmod/Chown WSL Improvements" says DrvFs with `metadata` can create "special files like fifos, unix sockets, and device files" (<https://devblogs.microsoft.com/commandline/chmod-chown-wsl-improvements/>), and the current file-permissions doc says non-regular files (symlinks, FIFOs, sockets, block/character devices) use NTFS reparse points and `$LXDEV` stores the device number (<https://learn.microsoft.com/en-us/windows/wsl/file-permissions>). So DrvFs+metadata is the documented exception; the native WSL1 filesystem still refuses `mknod`.
- **Impact on TWRP 12.1:** host-side `mknod` is not part of building `recovery.img`. Only an issue if a tool tries to create device nodes in the build tree.

### 3.4 Extended attributes (xattr)

- DrvFs with `metadata` stores Linux metadata in four NTFS extended attributes: `$LXUID`, `$LXGID`, `$LXMOD`, `$LXDEV` (<https://learn.microsoft.com/en-us/windows/wsl/file-permissions>). The mount option is `metadata` (e.g. `sudo mount -t drvfs C: /mnt/c -o metadata,uid=1000,gid=1000,umask=22`); Windows ACLs still control real access.
- The only documented "Linux-style" xattr accessible from WSL is the special `system.wsl_case_sensitive` flag on DrvFs directories (§3.3/§3.1). No Microsoft documentation was found promising general `user.*` or `security.*` xattr support on WSL1; a WSL issue shows `rsync_xal_set: lsetxattr(..., "security.selinux") failed: Operation not supported` (<https://github.com/microsoft/WSL/issues/2677>, search/API-level detail).
- Without `metadata`, `chmod`/`chown` on DrvFs were historically no-ops (pre-17063) and even now new files need metadata enabled for Linux permission bits to stick; Windows editors can strip the metadata (<https://devblogs.microsoft.com/commandline/chmod-chown-wsl-improvements/>).
- **Impact on TWRP 12.1:** the ext4/recovery images are produced by userspace tools that format image *files*; host-filesystem xattrs are not required for packaging `recovery.img`. No evidence found that `recoveryimage` needs arbitrary xattrs. Keep the source on the WSL1 native filesystem, where Linux permission semantics are native.

### 3.5 inotify (and the open WSL1 DrvFs hang bug)

- inotify exists in WSL1 since Windows 10 Insider build 14942, including for Windows-side changes on DrvFs (<https://devblogs.microsoft.com/commandline/wsl-adds-inotify-filesystem-change-notification-support/>). Older reports of `inotifywait` not firing on lxfs exist (issue #4399, closed as not reproducible per the summary).
- **Open bug #41721 (opened 2026-09-29, open as of 2026-12-20):** "WSL1: exiting process hangs forever in LXCORE!LxpInotifyNtWatchDecrementWatchCount (DrvFs inotify); `wsl --shutdown` hangs, only a reboot recovers" — <https://github.com/microsoft/WSL/issues/41721>. Conditions in the report: large source tree on `/mnt/c` (DrvFs), VS Code WSL file watcher adding recursive inotify watches, parallel `make -j` build deleting/regenerating watched directories; the watcher process becomes an unkillable zombie on exit, `wsl --shutdown`/`--terminate` hang and the WSL service stays stuck; Fast Startup "Shut down" can preserve the stuck kernel thread, so a full restart is needed. More frequent on many-core machines (20 logical CPUs in the report). It is a DrvFs-inotify exit-path bug, not a general limitation of compiling in WSL1.
- **Practical rule:** keep source/build tree off `/mnt/*`; do not run VS Code / recursive file watchers against `/mnt/*` build trees; if a hang occurs, expect a reboot. On the WSL1 native filesystem this specific bug does not apply, and the build itself (Soong/Ninja) does not rely on inotify.

### 3.6 32-bit ELF / host tools

- WSL1 executes only 64-bit Linux ELF binaries. Issue <https://github.com/microsoft/WSL/issues/1771> (2017, Android Nougat build era): missing 32-bit ELF support caused failures; users built LineageOS by ensuring the whole toolchain was 64-bit; a commenter specifically noted "people confirm TWRP can be compiled on WSL — make sure entire toolchain uses 64bit binaries." Older AOSP host tools (`bison`, `flex`, `ijar`) were 32-bit and broke; Google later moved bison/flex to 64-bit prebuilts and removed `ijar` (XDA thread page 1, 2019 post).
- TWRP 12.1's manifest still lists `g++-multilib`-style packages in community dependency lists, but the host binaries shipped in AOSP 12.1 (`prebuilts/jdk/jdk11`, `build/soong`, `mke2fs`, `mkbootimg`, Go-based Blueprint tools) are 64-bit; the manifest's `default.xml` (fetched from raw.githubusercontent.com, 110,907 bytes) contains `prebuilts/jdk/jdk11`, `prebuilts/jdk/jdk9`, `prebuilts/jdk/jdk8`, `build/soong`, `build/make`, `bootable/recovery`. No 32-bit host tool was identified in the TWRP 12.1 manifest metadata. If a build step emits a 32-bit host executable, WSL1 will fail with `Exec format error` and cannot be fixed without rebuilding that tool 64-bit.

### 3.7 Java/JDK

- The TWRP 12.1 manifest pins the prebuilt JDK 11 (`prebuilts/jdk/jdk11`, plus jdk8/jdk9 projects) — 64-bit Linux binaries from the AOSP tree; no system Java is needed. Java itself is therefore **not** a WSL1 compatibility problem.
- OOM evidence: XDA thread page 29 reports LineageOS 17.1 on WSL2 with an 8 GB host hitting `Exception in thread main java.lang.OutOfMemoryError: Java heap space` at ~98% of the build; raising swap to 32 GB fixed it for users. (The old `JACK_SERVER_VM_ARGUMENTS` workaround seen in older guides is obsolete — Jack was removed well before Android 12.)
- WSL1 uses the host's memory directly, so a low-RAM Windows host is a low-RAM build. Use ≥16 GB RAM (32 GB recommended for Android 12), plenty of pagefile/swap, and lower parallelism (`mka -jN` with a smaller N) if RAM is limited. `free -h` in WSL1 shows host memory.

### 3.8 Android-version field reports (WSL1)

- **LineageOS 15.1 (Android 8.1), WSL1, 2018** — `dex2oatd` hangs when run multi-threaded under WSL1; completes single-threaded. Workaround: force `-j1` for `dex2oatd` in `core/dex_preopt_libart.mk` (LineageOS patch review 214842). Issue closed in 2020 with "not using wsl 1.0 anymore" — no WSL1 fix: <https://github.com/microsoft/WSL/issues/2948>.
- **LineageOS 16.0 (Android 9), WSL1, 2019** — author of the XDA guide got a generic LineageOS 16.0 build working on WSL1 after: Google's 64-bit bison/flex prebuilts, removal of `ijar`, `m4` installed, a `dex2oat` patch, and LineageOS's `wsl-compile-lineage-16.0` patches merged into `android_build`. Quote: "only dex2oat needed a patch this time around" (XDA thread page 1).
- **LineageOS 17.1 (Android 10), WSL1, 2020** — XDA post #566: WSL1 Ubuntu 18.04.4, kernel `4.4.0-18362-Microsoft`; after "Build sandboxing disabled due to nsjail error":
  `FAILED: ninja: ./build/blueprint/bootstrap/build.ninja:11: loading 'out/soong/.minibootstrap/build-globs.ninja': Exec format error`.
  Reply: "It's a WSL 1 issue, upgrade to WSL 2". Same error in <https://xdaforums.com/t/problem-with-compiling-custom-rom.4041917/> (Jan 2020) with no fix posted. The underlying cause was not stated in either thread.
- **LineageOS 17.1 on WSL2** is reported working ("compiles fine using wsl2 on 19041 build. It compiles pretty fast too compared to wsl1", XDA post #563). The guide author's May 2020 update: "WSL 2.0 is OUT, build all the droids! … goodbye Lineage hax patches for WSL1."
- **TWRP 12.1 / LineageOS 19.1 on WSL1:** no success or failure report found. TWRP's official compile instructions assume a Linux host (<https://twrp.me/faq/howtocompiletwrp.html>); WSL1 is not a supported build environment.

### 3.9 `repo` tool

- `repo` is a Python wrapper over Git and works on the WSL1 native filesystem. TWRP's minimal manifest README specifies `repo init -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git -b twrp-12.1` (optionally `--depth=1`) and `repo sync` (<https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp>).
- On DrvFs (`/mnt/*`), users report `repo sync` failing with `Permission denied` while copying `.repo/project-objects/...` to `.repo/projects/...`; workarounds were fixing Windows directory permissions or moving the WSL install/source off `/mnt` (XDA thread page 29 and page 1). Keeping the tree in `~/` avoids both this and the case-sensitivity failure.
- `repo` needs Python 3 and Git in the distro (standard in Ubuntu 20.04/22.04); install via the distro package (`sudo apt install repo`) or the Google `repo` launcher script from <https://source.android.com/docs/setup/start/requirements>.
- Host-local 2026-12-20 log (`E:\wsl\twrp_build.log`): `repo sync -c -j20 --force-sync --no-clone-bundle --no-tags` against `android.googlesource.com` got repeated HTTP 429 `RESOURCE_EXHAUSTED` / `shared/shared_anonymous` "Short term server-time rate limit exceeded" on many projects (`platform/system/gsid`, `platform/system/timezone`, `platform/system/tools/aidl`, …), sleeping 4 s and retrying. The first build attempt ended at 04:04:51 local with `rc=1`, `step=repo sync`, last line `error: RPC failed; HTTP 429 curl 22 ...` (`E:\wsl\twrp_build_status.txt`); no compile stage was reached. This is a server-side quota/rate limit, not a WSL1 failure; lower `-j`, retry later, or use a mirror.

### 3.10 Symlinks

- The WSL1 **native** filesystem supports Linux symlinks normally (no issue for `repo sync` into `~/twrp`).
- On DrvFs, symlinks are WSL reparse points: Windows tools cannot follow WSL symlinks (<https://blog.trailofbits.com/2024/02/12/why-windows-cant-follow-wsl-symlinks/>), Git interop problems are reported when Windows and Linux tools share a repo (issue #353, #8163, #8385 — search-result level; <https://stackoverflow.com/questions/56504821/sharing-git-repo-symlinks-between-windows-and-wsl>), and NTFS symlink size/reparse semantics can confuse Git indexes. Enable `metadata` on DrvFs if symlinks must live there, but the reliable answer is: keep the source on the WSL1 native filesystem.
- AOSP trees contain symlinks (e.g. `build/make` `Makefile` copyfile, toolchain links), so this matters; it is a non-issue in `~/twrp`.

### 3.11 Performance

- Microsoft (<https://learn.microsoft.com/en-us/windows/wsl/compare-versions>): WSL2 is up to 20x faster unpacking a tarball and 2–5x faster for `git clone`, `npm install`, `cmake` than WSL1; WSL1 is faster only for cross-OS access to Windows-mounted files (`/mnt/*`).
- XDA/LineageOS reports: WSL2 LineageOS 17.1 compiled faster than WSL1; one WSL2 LineageOS 17.1 build used ~340 GB storage and was reported at ~22 minutes with ccache on a Ryzen 9 3950X (<https://www.xda-developers.com/how-to-build-lineageos-on-windows-10-using-wsl-2/>).
- No direct WSL1-vs-WSL2 TWRP 12.1 benchmark exists publicly; expect WSL1 on its native filesystem (its faster case) to still trail WSL2 ext4 on the many-small-files workload of a Soong build, and to be dramatically slower if the tree is on `/mnt/*`.
- Host-local `wslfs` measurements (`agents_out/08_wsl1.md`): sequential `dd` 200 MiB in 0.71 s (297 MB/s); create 5,000 small files 5.5 s (~900 files/s); `rm -rf` of those 1.5 s; `git init/add/commit/status` 0.23 s. Workable, but slower per small file than ext4 — `repo sync`/checkout of ~100k files will take noticeably longer than WSL2/ext4.

### 3.12 Memory / OOM

- TWRP 12.1 build guide: disk ≥ 200 GB, RAM ≥ 16 GB ("16G or more recommended; if less, increase swap") — <https://jhfuture.github.io/2022/10/27/Android/compileTwrp/index.html>.
- AOSP current requirements (latest branch, newer than 12.1): 64 GB RAM minimum, 400 GB disk (250 GB checkout + 150 GB build); Ubuntu 18.04+ for Android 11+ — <https://source.android.com/docs/setup/start/requirements>. Treat the 64 GB figure as the current-branch guideline; for Android 12.1, 16–32 GB is the realistic range, 32 GB comfortable.
- 8 GB host OOM report on WSL2 LineageOS 17.1 (Java heap) fixed by 32 GB swap (XDA page 29).
- WSL1 OOM/crash report with 32 GB host, 16 GB free, several shells + VS Code workspaces (<https://github.com/microsoft/WSL/issues/12802>, 2025; auto-closed stale, no fix). WSL1 also shares the Windows pagefile dynamics; a huge AOSP link/Soong/Java phase can exhaust RAM.
- Host-local facts (`agents_out/08_wsl1.md`, `04_wsl_state.md`, `07_qemu_plan.md`): Intel Core i7-12700, 20 logical CPUs; 32,505 MiB RAM and 32,000 MiB swap; at build start ~19,135 MiB available. The local build script caps `mka -j` at 12 for 32 GB RAM (`agents_out/wsl_twrp_build.sh`).

### 3.13 Disk

- The WSL1 distro lives as a directory tree under the distro's package data on the drive where it was installed (typically `C:`). A 200–400 GB build tree (`~/twrp` + `out`) therefore needs that much free space on the distro's drive, plus ccache if used. WSL1 distributions can be moved with `wsl --export` / `wsl --import --version 1` to another drive if C: is small. (WSL2 `.vhdx` location is handled differently; `.wslconfig` `swap` and disk placement matter there.)
- Host-local facts: E: is 448 GiB total with ~99–102 GiB free (78% used); C: ~80 GiB free. The local build plan estimates 40–70 GB peak and warns below ~45 GiB free; the WSL1 rootfs is at `E:\wsl\wsl1probe` and the build workdir is `/root/twrp` inside it (so it consumes E:), while ccache/logs are on `/mnt/e/wsl/...` (`agents_out/08_wsl1.md`, `04_wsl_state.md`, `wsl_twrp_build.sh`).

### 3.14 Namespaces / sandboxing

- WSL1 lacks full namespace support; the XDA LineageOS 17.1 WSL1 log shows "Build sandboxing disabled due to nsjail error" before the later Ninja failure. AOSP normally runs parts of the build in nsjail when available and falls back/aborts depending on branch; this message is commonly seen in constrained environments and is not by itself the fatal error (the fatal error there was `build-globs.ninja: Exec format error`).

---

## 4. TWRP 12.1 minimal manifest — facts and commands

### 4.1 Manifest facts (fetched)

- Repository: <https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp>, branch **`twrp-12.1`** (AOSP 12.1 base; README states FDE decryption is not supported in this branch).
- README build sequence:
  ```bash
  repo init -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git -b twrp-12.1
  repo sync
  export ALLOW_MISSING_DEPENDENCIES=true
  . build/envsetup.sh
  lunch twrp_<device>-eng
  mka recoveryimage    # recovery partition devices
  mka bootimage        # boot-ramdisk devices
  mka vendorbootimage  # vendor_boot devices
  ```
- `default.xml` on `twrp-12.1` (110,907 bytes, fetched via raw.githubusercontent.com) includes `build/make` (with `copyfile core/root.mk → Makefile`), `build/soong`, `bootable/recovery`, `prebuilts/jdk/jdk11`, `prebuilts/jdk/jdk8`, `prebuilts/jdk/jdk9`, `external/boringssl`, `external/python/cpython3`, etc.
- Device tree location per community guides: `device/<vendor>/<codename>/` (e.g. `device/xiaomi/lmi/`), with TWRP-prefixed makefiles/dependencies; `.repo/local_manifests/` can pin it (<https://jhfuture.github.io/2022/10/27/Android/compileTwrp/index.html>).
- Typical dependency list (Ubuntu 20.04/22.04; package names vary slightly by release):
  ```bash
  sudo apt update
  sudo apt install -y bc bison build-essential ccache curl flex g++-multilib gcc-multilib \
    git gnupg gperf imagemagick lib32ncurses5-dev lib32readline-dev lib32z1-dev liblz4-tool \
    libncurses5 libncurses5-dev libsdl1.2-dev libssl-dev libxml2 libxml2-utils lzop pngcrush \
    rsync schedtool squashfs-tools xsltproc zip zlib1g-dev python3 m4 unzip
  ```
  (AOSP's own current list: `git-core gnupg flex bison build-essential zip curl zlib1g-dev libc6-dev-i386 x11proto-core-dev libx11-dev lib32z1-dev libgl1-mesa-dev libxml2-utils xsltproc unzip fontconfig`, <https://source.android.com/docs/setup/start/requirements>; TWRP guides add the legacy extras above.)

### 4.2 If WSL1 is used — recommended procedure (source in WSL1 native filesystem)

Run inside the WSL1 distro (Ubuntu 20.04 or 22.04; WSL1 is selected with `wsl --set-version <Distro> 1` from Windows, then verify `uname -r` shows a `…-Microsoft` 4.4 kernel):

```bash
# 1. Dependencies
sudo apt update
sudo apt install -y bc bison build-essential ccache curl flex g++-multilib gcc-multilib \
  git gnupg gperf imagemagick lib32ncurses5-dev lib32readline-dev lib32z1-dev liblz4-tool \
  libncurses5 libncurses5-dev libsdl1.2-dev libssl-dev libxml2 libxml2-utils lzop pngcrush \
  rsync schedtool squashfs-tools xsltproc zip zlib1g-dev python3 m4 unzip repo

# 2. Source MUST live on the native WSL1 FS (case-sensitive, POSIX), not /mnt/*
mkdir -p ~/bin ~/twrp
export PATH="$HOME/bin:$PATH"
# repo: either the distro package above, or the launcher script per source.android.com

# 3. Optional sanity checks
mount | grep -E ' / | /mnt'        # / is lxfs; /mnt/* shows drvfs with case=off by default
df -h ~                            # need a few hundred GB free
free -h                            # want >= 16 GB, preferably 32 GB

# 4. Init + sync (shallow to save time/space; README allows --depth=1)
cd ~/twrp
git config --global core.ignorecase false
repo init --depth=1 -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git -b twrp-12.1
repo sync -j4                      # lower -j on slow links / low RAM

# 5. Place the device tree
#    git clone <device-tree-url> device/<vendor>/<codename>
#    (or clone into .repo/local_manifests/roomservice.xml per device guides)

# 6. Build
export ALLOW_MISSING_DEPENDENCIES=true
. build/envsetup.sh
lunch twrp_<codename>-eng
mka recoveryimage                  # or: mka bootimage / mka vendorbootimage
```

Notes for WSL1:
- Do not use `/mnt/c`, `/mnt/d`, etc. for the source, `out/`, `.repo`, or `ccache` — that brings back case sensitivity, repo permission errors, DrvFs symlink issues, and the open #41721 inotify hang.
- Do not point VS Code / any recursive watcher at a `/mnt/*` build tree (see §3.5).
- If the build dies at Blueprint/Soong with `Exec format error` (the LineageOS 17.1 WSL1 failure), that is the known dead end; no public fix exists. Fall back to WSL2 or a VM.
- Output path (do not flash from this research): `out/target/product/<codename>/recovery.img` (or `boot.img` for boot-ramdisk devices).
- **Local run (`agents_out/wsl_twrp_build.sh`, `E:\wsl\twrp_build.log`):** the script defaults to `/mnt/e/wsl/twrp`, probes exec/symlink/case, and on this host the probe returned rc=3 (`case-insensitive`) so it fell back to `/root/twrp` on `wslfs` — the correct outcome. It installs OpenJDK 11 (`openjdk-11-jdk`), i386 multiarch packages, `android-sdk-libsparse-utils`, etc.; uses `ccache` max 20G on `/mnt/e/wsl/ccache`; runs `repo init --depth=1` and `repo sync -c -j20 --force-sync --no-clone-bundle --no-tags` (the `-j20` sync was hitting HTTP 429s at the last log read); then `mka -j12 recoveryimage`. The first attempt ended at 04:04:51 local with `rc=1`, `step=repo sync` due to HTTP 429 (`E:\wsl\twrp_build_status.txt`); it never reached `lunch`/`mka`. Re-run the script (or `repo sync ...` inside `wsl1probe` `/root/twrp`) after the rate limit clears; it resumes at the failed stage (existing `.repo`, `.twrp_sync_done` marker written only on success).

### 4.3 If source must live on NTFS `/mnt/d/twrp` (WSL1 workarounds)

1. Create an **empty** directory on Windows: `mkdir D:\twrp`.
2. Mark it case-sensitive (admin PowerShell/CMD):
   ```cmd
   fsutil.exe file setCaseSensitiveInfo D:\twrp enable
   fsutil.exe file queryCaseSensitiveInfo D:\twrp
   ```
   Or, from inside WSL (build 17692+): `setfattr -n system.wsl_case_sensitive -v 1 /mnt/d/twrp` (requires the `attr` package).
3. Because WSL1 does not inherit the flag (current Learn docs), verify a newly created subdirectory:
   ```cmd
   mkdir D:\twrp\probe
   fsutil.exe file queryCaseSensitiveInfo D:\twrp\probe
   ```
   If it reports disabled, either mark directories explicitly after creation or use `case = force` below.
4. Global/DrvFs-wide option (WSL1 only): in `/etc/wsl.conf`:
   ```ini
   [automount]
   options = case = force,metadata
   ```
   plus the registry key (admin) and restart:
   ```cmd
   reg.exe add HKLM\SYSTEM\CurrentControlSet\Services\lxss /v DrvFsAllowForceCaseSensitivity /t REG_DWORD /d 1
   wsl --shutdown
   ```
   Check: `mount | grep /mnt/d` should show `case=force` (and `metadata` if set).
5. `git config --global core.ignorecase false`.
6. Expect slower builds (DrvFs), `repo sync` permission pitfalls (fix NTFS ACLs or move off `/mnt`), symlink interop caveats, and the `#41721` inotify hang if anything watches the tree.
7. Community recursive marking loop (use with caution; current `fsutil` requires emptiness for flag changes, so prefer marking before populating):
   ```cmd
   for /d /r D:\twrp %a in (**) do fsutil.exe file setCaseSensitiveInfo %a enable
   ```

### 4.4 What the build does NOT need from WSL1

- `recoveryimage` does not need loop devices, ext4 mount, FUSE, `mknod`, or arbitrary host xattrs. Those WSL1 gaps matter for other Android workflows (emulator images, mounting images, SELinux-capable filesystems), not for packing a TWRP recovery image.
- Do not run adb / fastboot against the phone during the build; this report intentionally contains no device commands.

### 4.5 Practical fallback ladder

1. **WSL2 Ubuntu 20.04/22.04** (needs Virtual Machine Platform + hardware virtualization): the supported-by-community path; LineageOS 17.1+ builds and TWRP 12.1 guides assume a full Linux userspace.
2. **Hyper-V Ubuntu VM** (no WSL needed): full ext4, real kernel, no DrvFs quirks; can also host Docker Engine if containerization is wanted.
3. **WSL1** only if 1 and 2 are impossible; follow §4.2 and expect risk.
4. Remote build host / cloud VM if the local machine cannot expose hardware virtualization (WSL1 would still work without it, but is the riskiest option).

---

## 5. Docker Desktop, Docker Engine, and the Hyper-V backend

### 5.1 Is WSL2 mandatory for Docker Desktop?

No. Docker Desktop for Windows supports **WSL 2, Hyper-V, and Docker VMM** backends (x86_64). WSL 2 is the default and the only backend that works without administrator privileges at install time. "Hyper-V is only available with all-users installation." <https://docs.docker.com/desktop/setup/install/windows-install/>

### 5.2 Hyper-V backend — exact requirements (Docker docs)

- OS: Windows 10 64-bit Enterprise/Pro/Education 22H2 (build 19045) **or** Windows 11 64-bit Enterprise/Pro/Education **23H2 (build 22631) or higher**. (Windows Home is not listed for this backend; Docker Desktop is not supported on Windows Server 2019/2022.)
- Windows features: **Hyper-V and Containers** turned on. (The all-users installer turns features on and may ask for a restart; a per-user install cannot.)
- Service: `LanmanServer` (Server) enabled, startup Automatic.
- Hardware: x86_64 CPU with SLAT, 8 GB RAM, hardware virtualization enabled in BIOS/UEFI; if the Windows host is itself a VM, the host must expose nested virtualization.
- Windows containers: need Windows 10/11 Professional or Enterprise; Home/Education only allow Linux containers. (Not needed for TWRP-in-Docker.)
- Install (elevated; all-users): download `Docker Desktop Installer.exe` and run
  ```powershell
  Start-Process 'Docker Desktop Installer.exe' -Wait -ArgumentList 'install','--backend=hyper-v','--always-run-service','--accept-license'
  # optional: '--hyper-v-default-data-root=D:\DockerData' (location of Hyper-V VM disk)
  ```
  `--backend=hyper-v` and `--backend=windows` cannot be combined with `--user`. `--always-run-service` sets `com.docker.service` to Automatic and is required by the Hyper-V backend and Windows containers. After installation, if the admin account differs from the user account:
  ```cmd
  net localgroup docker-users <user> /add
  ```
  Docker warns that `docker-users` grants daemon-socket access **equivalent to administrative privileges**; only add users who need Hyper-V VM management/Windows containers.
- Switching backend after install: Docker Desktop Settings → General → choose Hyper-V in the backend selector (docs: use the "Use WSL 2 instead of Hyper-V" switch / backend list; per-user installs offer only WSL 2 and Docker VMM).
- Docker Desktop on a Windows host that is itself a VM: nested virtualization is required (same <https://docs.docker.com/desktop/setup/install/windows-install/> page; VM/VDI guidance at <https://docs.docker.com/desktop/setup/vm-vdi/> — search-level reference).

### 5.3 Windows 11 IoT Enterprise caveat (this host: Windows 11 IoT Enterprise 10.0.26200)

- Build 26200 is above Docker's minimum 22631, so the version requirement is met.
- Docker's table names only "Enterprise, Pro, or Education", not "IoT Enterprise". Microsoft's IoT documentation: "Windows IoT Enterprise is a full version of Windows Enterprise … a binary equivalent to Windows Enterprise" — <https://learn.microsoft.com/en-us/windows/iot/iot-enterprise/overview>. Hyper-V should therefore be available, but verify on the host before relying on it:
  ```powershell
  Get-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V-All
  Get-WindowsOptionalFeature -Online -FeatureName Containers
  systeminfo   # Hyper-V Requirements section: "Virtualization Enabled In Firmware: Yes" etc.
  ```
  (Read-only checks; not executed by this research.) If the Hyper-V feature is present and firmware virtualization is on, the backend should work; if Docker Desktop refuses IoT Enterprise, a plain Hyper-V Ubuntu VM (PowerShell `New-VM`, or Hyper-V Manager) is the fallback.

### 5.4 Docker Desktop licence

Free for personal use, education, non-commercial open source, and small businesses (<250 employees **and** <$10M annual revenue); otherwise paid subscription (government entities always paid). This is a private single-operator machine, so personal use likely qualifies, but check if the machine is used for an employer's commercial work.

### 5.5 Docker Engine without WSL2 / plain Hyper-V VM

- **Linux containers cannot run directly on Windows**: "Since containers share a kernel with the container host, however, running Linux containers directly on Windows isn't an option. This is where virtualization comes into the picture." Prerequisites in Microsoft's guide: Windows 10 Professional/Enterprise or later (incl. Windows 11), Hyper-V enabled, Docker Desktop installed: <https://learn.microsoft.com/en-us/virtualization/windowscontainers/deploy-containers/set-up-linux-containers>.
- **Docker Engine** for Linux containers is a Linux daemon; on Windows 11 without WSL2 the realistic arrangement is a Linux VM on Hyper-V running Docker Engine (or Docker Desktop's Hyper-V backend, which supplies a Linux VM). There is no native Windows 11 Docker Engine for Linux containers.
- **Cleaner alternative:** create an Ubuntu 20.04/22.04 Hyper-V VM (Gen 2, 8–16 vCPU, 16–32 GB RAM, 300–400 GB dynamically expanding VHDX, default switch or external switch), install the TWRP build dependencies, and build there directly — or install Docker Engine inside that VM (`sudo apt install docker.io` / Docker's Ubuntu repo) and build in a container. This avoids Docker Desktop licensing, the Docker VM management layer, and DrvFs/WSL1 issues entirely, at the cost of managing a VM.
- Windows-container requirements (for completeness): Windows 10 Pro/Enterprise 1607+ or Windows 11 Pro/Enterprise, Hyper-V role for Hyper-V isolation, nested virtualization for a virtualized host: <https://learn.microsoft.com/en-us/virtualization/windowscontainers/deploy-containers/system-requirements>. These apply to Windows containers, not to Linux containers used for TWRP.

### 5.6 Docker VMM backend (third option)

- Docker Desktop's newer "Docker VMM" backend is a container-optimized hypervisor that reclaims idle memory and improves file I/O; x86_64 only (not Arm). It requires the **Windows Hypervisor Platform** and **Virtual Machine Platform** Windows features on, **not** the Hyper-V feature; the all-users installer enables them (a per-user install cannot enable Windows Hypervisor Platform, so an admin must enable it first). Hardware virtualization in BIOS/UEFI is still required; nested virtualization if in a VM. It can be combined with `--user` from Docker Desktop 4.97+. Same Windows version list as WSL2 backend. <https://docs.docker.com/desktop/setup/install/windows-install/>

### 5.7 Host-state cross-check (parallel-agent read-only inventory, `agents_out/09_vm_alternatives.md`)

- **Docker Desktop is not installed**: no `C:\Program Files\Docker`, no `docker.exe`, no `com.docker.service`; only stale installer logs (`C:\ProgramData\DockerDesktop\install-log-admin.txt`, attempt 2026-08-17, version 4.87.0, ends "No installation found"). No Podman either.
- **Optional features**: `VirtualMachinePlatform` Enabled; `HypervisorPlatform` (Windows Hypervisor Platform) **Disabled**; `Microsoft-Hyper-V-All`, `Microsoft-Hyper-V`, `Microsoft-Hyper-V-Hypervisor`, `Microsoft-Hyper-V-Services`, `Microsoft-Hyper-V-Tools-All`, `Microsoft-Hyper-V-Management-PowerShell`, `Microsoft-Hyper-V-Management-Clients` all **Disabled**; `Containers`, `Containers-HNS`, `Containers-SDN` **Disabled**; Windows Sandbox Disabled.
- **Hypervisor already active**: `systeminfo` says "A hypervisor has been detected. Features required for Hyper-V will not be displayed"; VBS Running (`Win32_DeviceGuard.VirtualizationBasedSecurityStatus = 2`, no HVCI service); `hypervisorlaunchtype Auto`, `hvhost` Running. `Win32_Processor` showing `VirtualizationFirmwareEnabled=False` / `VMMonitorModeExtensions=False` is expected while the running hypervisor owns VT-x/SLAT and is **not** evidence that BIOS virtualization is off (`agents_out/07_qemu_plan.md` §1).
- **Hyper-V role is absent**: `vmms` service not installed; Hyper-V PowerShell module absent; `New-VM` cannot be used without enabling Hyper-V + management tools (admin + reboot). `vhdmp`, `vdrvroot`, `storvsp` drivers are loaded/Running, yet the WSL2 VHDX attach still fails — whether Hyper-V VMs would hit the same VHDX-provider issue is **unverified** (flagged uncertain in `09_vm_alternatives.md` §4).
- **Other installed hypervisors**: VMware Workstation 17.5.0 is installed and `vmrun.exe` responds non-elevated; its Linux VM (`home-assistant`) last ran 2026-09-14 on native VT-x (`Monitor Mode: CPL0`). With the Windows hypervisor now active (VirtualMachinePlatform/VBS) and `HypervisorPlatform` disabled, VMware would likely need WHP enabled (admin + reboot) to power on VMs (not launch-tested; state change excluded). VirtualBox 7.2.22 is installed but currently broken: `VBoxSDS` fails to start (30 s timeout, error 1053) and disk binaries are mixed 7.0.20/7.2.22; it last worked 2026-12-12 on native VT-x. No QEMU installed (`SoftwareFreedomConservancy.QEMU` 11.2.0 available in winget).
- **Consequence:** the smallest admin change that unlocks hardware-accelerated alternatives to WSL1 is enabling **`HypervisorPlatform`** (+ reboot) for QEMU-WHPX / VMware / VirtualBox; the Docker Desktop Hyper-V backend or Hyper-V VMs additionally need **Hyper-V + Containers + Hyper-V PowerShell** (plus `LanmanServer` Automatic and the all-users installer) and a reboot. All of these are admin changes and were not performed.

---

## 6. QEMU / KVM on Windows

- **KVM** is a Linux kernel subsystem (hardware-assisted virtualization via `/dev/kvm`); Windows has no KVM. Any guide saying "use KVM" implies running Linux itself under Hyper-V/WSL2, at which point you are back to needing hardware virtualization.
- **QEMU on Windows** supports the **WHPX** accelerator (Windows Hypervisor Platform API), requiring Windows 8+ with Hyper-V/WHP enabled; the QEMU docs describe WHPX usage (`-accel whpx`) and note it requires the Windows Hypervisor Platform feature (e.g. `DISM /online /Enable-Feature /FeatureName:HypervisorPlatform /All`) and compatible hardware virtualization: <https://www.qemu.org/docs/master/system/whpx.html>. Without WHPX, QEMU uses **TCG** (software binary translation) — usable for small tests, not for compiling Android.
- **Conclusion:** QEMU/KVM is not an alternative to WSL2 issues; if firmware virtualization is available, Hyper-V/WSL2/Docker all use the same hardware feature and are the supported path. If virtualization is unavailable or not exposed to the Windows host, QEMU-TCG is too slow to build TWRP, and WSL1 remains the only local option (with the risks in §3).
- **Host-local QEMU plan (`agents_out/07_qemu_plan.md`):** recommended path there is: as Administrator enable `HypervisorPlatform` (`DISM /online /Enable-Feature /FeatureName:HypervisorPlatform /All`), reboot, install QEMU 11.2.0 via winget, boot Ubuntu 22.04 with `-accel whpx` (cloud image + NoCloud seed). Without admin/reboot, `-accel tcg,thread=multi` works now but is estimated ~3–6x slower (total ~2.5–4.5 h vs ~1–2 h); a hybrid is to sync under TCG and resume the same qcow2 under WHPX after enabling the feature. WSL2 is blocked today by the VHDX provider error, but that does not affect QEMU's qcow2 path once WHP is enabled (untested here, because enabling WHP is a state change).

---

## 7. Source list (fetched unless marked otherwise)

**WSL / Microsoft**
- WSL version comparison: https://learn.microsoft.com/en-us/windows/wsl/compare-versions
- WSL case sensitivity: https://learn.microsoft.com/en-us/windows/wsl/case-sensitivity
- Per-directory case sensitivity (2018 devblog): https://devblogs.microsoft.com/commandline/per-directory-case-sensitivity-and-wsl/
- Improved per-directory case sensitivity, `system.wsl_case_sensitive` xattr, inheritance (2018): https://devblogs.microsoft.com/commandline/improved-per-directory-case-sensitivity-support-in-wsl/
- File permissions / DrvFs metadata: https://learn.microsoft.com/en-us/windows/wsl/file-permissions
- Chmod/Chown WSL improvements, `metadata`, special files (2018): https://devblogs.microsoft.com/commandline/chmod-chown-wsl-improvements/
- inotify support announcement: https://devblogs.microsoft.com/commandline/wsl-adds-inotify-filesystem-change-notification-support/
- Windows IoT Enterprise overview: https://learn.microsoft.com/en-us/windows/iot/iot-enterprise/overview

**WSL GitHub issues**
- #131 mount/loop (fixed-in-wsl2): https://github.com/microsoft/WSL/issues/131
- #4980 loop devices duplicate: https://github.com/microsoft/WSL/issues/4980
- #7629 mknod fails: https://github.com/microsoft/WSL/issues/7629
- #41721 WSL1 DrvFs inotify hang (open, 2026-09-29): https://github.com/microsoft/WSL/issues/41721
- #4399 inotify on lxfs report: https://github.com/microsoft/WSL/issues/4399
- #4651 AOSP/LineageOS case-insensitive failure on /mnt: https://github.com/microsoft/WSL/issues/4651
- #101 comment (case-force workaround pointer): https://github.com/microsoft/WSL/issues/101#issuecomment-370293978 (search-result level)
- MicrosoftDocs/WSL #383 fsutil non-recursive workaround: https://github.com/MicrosoftDocs/WSL/issues/383
- #1771 32-bit ELF / AOSP Nougat, TWRP on WSL comment: https://github.com/microsoft/WSL/issues/1771
- #2948 dex2oat hang (workaround-available): https://github.com/microsoft/WSL/issues/2948
- #12802 WSL1 OOM/crash report: https://github.com/microsoft/WSL/issues/12802
- #2677 xattr `security.selinux` operation not supported: https://github.com/microsoft/WSL/issues/2677
- #2777 DrvFs metadata EA bug (historical, fixed 1809): https://github.com/microsoft/WSL/issues/2777
- #353, #8163, #8385 DrvFs symlink reports (search-result level)

**Android / TWRP / LineageOS**
- TWRP minimal manifest `platform_manifest_twrp_aosp`, branch twrp-12.1: https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp (README; `default.xml` via raw.githubusercontent.com)
- TWRP issue #51 (system requirements question) and #82 (twrp-12.1 symlink error): https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp/issues/51 , https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp/issues/82
- TWRP FAQ compile: https://twrp.me/faq/howtocompiletwrp.html
- AOSP requirements: https://source.android.com/docs/setup/start/requirements
- AOSP building: https://source.android.com/docs/setup/build/building
- XDA guide "How to build Android on Windows" (WSL1 → WSL2 transition; posts #563, #566, page 1): https://xdaforums.com/t/guide-how-to-build-android-on-windows.3750175/ and https://xdaforums.com/t/guide-how-to-build-android-on-windows.3750175/page-29
- XDA "Problem with compiling custom ROM" (same `build-globs.ninja: Exec format error`): https://xdaforums.com/t/problem-with-compiling-custom-rom.4041917/
- XDA WSL2 LineageOS build article: https://www.xda-developers.com/how-to-build-lineageos-on-windows-10-using-wsl-2/
- jhfuture TWRP compile guide (≥200 GB disk, ≥16 GB RAM, twrp-12.1): https://jhfuture.github.io/2022/10/27/Android/compileTwrp/index.html
- Medium "Building AOSP: Android 12" (32 GB RAM / 450 GB SSD recommendation; search-result snippet): https://medium.com/@vishtech36/building-aosp-android-12-cb6ac900b8e9
- Trail of Bits, WSL symlinks: https://blog.trailofbits.com/2024/02/12/why-windows-cant-follow-wsl-symlinks/
- StackOverflow, sharing Git symlinks WSL/Windows (search-result level): https://stackoverflow.com/questions/56504821/sharing-git-repo-symlinks-between-windows-and-wsl
- dev.to LineageOS in WSL (WSL2, memory/jack notes): https://dev.to/wetterkrank/building-lineageos-in-wsl-51jg
- danielcosenza.com WSL DrvFs metadata/case and inotify notes (2026 blogs): https://danielcosenza.com/posts/wsl-drvfs-metadata-case/ , https://danielcosenza.com/posts/wsl-inotify-filesystem-watchers/

**Docker / Microsoft virtualization**
- Docker Desktop Windows install (backends, requirements, flags, docker-users, licence pointer): https://docs.docker.com/desktop/setup/install/windows-install/
- Docker Desktop VM/VDI (nested virtualization; search-level): https://docs.docker.com/desktop/setup/vm-vdi/
- Microsoft Learn "Set up Linux containers on Windows": https://learn.microsoft.com/en-us/virtualization/windowscontainers/deploy-containers/set-up-linux-containers
- Microsoft Learn "Windows container requirements": https://learn.microsoft.com/en-us/virtualization/windowscontainers/deploy-containers/system-requirements
- QEMU WHPX accelerator docs: https://www.qemu.org/docs/master/system/whpx.html

---

## 8. Evidence gaps and caveats

- **No public report of a TWRP 12.1 / LineageOS 19.1 / Android 12.1 build under WSL1 was found.** The WSL1 verdict rests on (a) documented structural gaps, (b) the last confirmed WSL1 Android build reports (LineageOS 15.1–16.0 with patches), and (c) the 2020 LineageOS 17.1 WSL1 failure with `Exec format error` attributed to WSL1. A clean WSL1 build of twrp-12.1 has not been demonstrated in the sources reviewed; it is not proven impossible either.
- The exact cause of `build-globs.ninja: Exec format error` on WSL1 was not stated in the public threads; it is treated as an unexplained WSL1/Soong incompatibility.
- The 2018 devblog on case-sensitivity inheritance conflicts with the current Learn page's WSL1 non-inheritance note; current Learn is treated as authoritative, but the host's actual `fsutil queryCaseSensitiveInfo` result should be tested.
- Docker's Hyper-V backend list does not mention Windows 11 IoT Enterprise explicitly; the binary-equivalence statement from Microsoft IoT docs suggests it works, but this was not tested on the host (no system modifications allowed).
- Docker Desktop licence terms are summarized from Docker's docs; confirm current terms before commercial use.
- The machine is Windows 11 IoT Enterprise 10.0.26200; Docker's build threshold (22631) is met. This task itself inspected no local system state (web research only; no system changes). §9 reconciles host facts reported by parallel tasks in `agents_out` after drafting.

---

## 9. Host-local ground-truth cross-check (added after reading parallel-agent reports in `agents_out`)

This section is **not** web research and was not produced by this task; it records what other parallel tasks in the same session wrote into `C:\Users\Ignat\Downloads\Experiment\vsmart\agents_out\`, read after this report was first drafted, so the reader can see where local facts refine or supersede the web findings. Timestamps are local 2026-12-20; state may have changed since.

- **WSL2 is currently blocked on this host.** `wsl --import Ubuntu2204 E:\wsl\Ubuntu2204 <rootfs> --version 2` fails in ~1 s with exit -1 and `Wsl/Service/RegisterDistro/ERROR_VIRTDISK_PROVIDER_NOT_FOUND` ("A virtual disk support provider for the specified file was not found", HRESULT 0xC03A0014 per the earlier report) on `E:\wsl\Ubuntu2204\ext4.vhdx`; post-state clean (no vhdx, no Lxss key). WSL 3.0.5.0, kernel 6.18.58.1-1, WslService Running, `vhdmp`/`vdrvroot`/`storvsp` Running. Source: `agents_out/04_wsl_state.md`, `04_wsl_state.txt`.
- **WSL1 is imported and in use.** `wsl1probe` (Ubuntu 22.04.5 jammy, VERSION 1, rootfs at `E:\wsl\wsl1probe`, imported in 53 s from the Jammy rootfs tarball) runs kernel `4.4.0-26100-Microsoft`; apt/network works; build-essential/gcc 11.4.0/make 4.3 installed; runs as root. Source: `agents_out/08_wsl1.md`.
- **Local WSL1 probes (WSL 3.0.5.0, Win 11 10.0.26200.10075):** rootfs `/` is `wslfs`, case-sensitive (verified Foo/foo/FOO); the NTFS case flag on `E:\wsl\wsl1probe` itself is disabled but wslfs enforces case; `/mnt/c` and `/mnt/e` are `drvfs ... case=off`; `mknod` c/b succeeds (metadata-only emulation); tmpfs mount, bind mount, `unshare -m`, symlinks, hardlinks work; `losetup -f` fails, `mount -o loop` fails EPERM; no `/dev/kvm`, no USB (`/dev/bus` missing), no systemd (PID 1 `/init`); `df /` reports host E: size; dd 297 MB/s; 5000-file create 5.5 s (~900 files/s). Source: `agents_out/08_wsl1.md`.
- **TWRP 12.1 build attempt on WSL1 (failed at repo sync, resumable).** `agents_out/wsl_twrp_build.sh` started 22:45:59Z (03:45:59 local); probe of `/mnt/e/wsl/twrp` returned rc=3 (case-insensitive) → workdir `/root/twrp` on `wslfs`; installed build packages incl. `openjdk-11-jdk` and i386 multilib; `repo init --depth=1 -u https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git -b twrp-12.1`; `repo sync -c -j20 --force-sync --no-clone-bundle --no-tags`. The attempt ended at 04:04:51 local with `rc=1`, `step=repo sync` (`E:\wsl\twrp_build_status.txt`; last log line `error: RPC failed; HTTP 429 curl 22 The requested URL returned error: 429`), after retrying `android.googlesource.com` HTTP 429 `RESOURCE_EXHAUSTED` (`shared/shared_anonymous` short-term rate limit). **No compile stage was reached; no `mka recoveryimage` outcome exists yet.** Re-running the script after the rate limit clears resumes at sync (existing `.repo`; `.twrp_sync_done` marker only written on success). Source: `E:\wsl\twrp_build.log`, `E:\wsl\twrp_build_status.txt`, `agents_out/twrp_build_stdout.log`, `agents_out/wsl_twrp_build.sh`.
- **Host resources:** Intel Core i7-12700, 20 logical CPUs, 32,505 MiB RAM, 32,000 MiB swap (build start: 19,135 MiB avail); E: 448 GiB total, ~99–102 GiB free; C: ~80 GiB free; Windows 11 IoT Enterprise 10.0.26200.10075. Source: `agents_out/08_wsl1.md`, `04_wsl_state.md`, `07_qemu_plan.md`, `09_vm_alternatives.md`.
- **Virtualization/container state:** `VirtualMachinePlatform` Enabled; `HypervisorPlatform`, `Microsoft-Hyper-V-*`, `Containers*` Disabled; hypervisor active (VBS Running); Docker Desktop not installed; VMware Workstation 17.5.0 installed (Linux VM last ran 2026-09-14 on native VT-x; under the active hypervisor it likely needs WHP enabled); VirtualBox 7.2.22 installed but `VBoxSDS` times out (broken CLI); QEMU not installed, winget package 11.2.0 available; enabling `HypervisorPlatform` (admin + reboot) is the smallest change for QEMU WHPX / VMware / VirtualBox, enabling Hyper-V + Containers + management tools (admin + reboot) for Docker Desktop's Hyper-V backend / Hyper-V VMs. Source: `agents_out/09_vm_alternatives.md`, `07_qemu_plan.md`.
- **What would change the verdict:** a successful `mka recoveryimage` in `wsl1probe` on `/root/twrp` would make WSL1 empirically viable for TWRP 12.1 on this host (despite the lack of public precedent); a failure at Blueprint/Soong with `Exec format error` or similar would reproduce the documented 2020 WSL1 wall and point to QEMU-WHPX/VMware after enabling `HypervisorPlatform`, or a remote build host.
