# 10 — Rootfs inspection: Ubuntu Jammy WSL tarball

## Target file

- Path: `E:\wsl\rootfs\ubuntu-jammy-wsl-amd64-ubuntu22.04lts.rootfs.tar.gz`
- Size: **341,130,963 bytes** (325.3 MiB / 341.1 MB)
- Timestamps: mtime/ctime `2026-12-18 01:03:10 +0500` (directory created `2026-12-18 01:02:01`)
- SHA-256: `1483cc5c1dce13064f774834cbffdff226559fd522a67a381a8ea77d63fb4109` (computed in ~1 s)
- First 32 bytes (hex):
  `1f 8b 08 00 00 00 00 00 00 03 ec 5d 7b 77 db 36 b2 cf df fa 14 88 ec 36 76 36 94 f9 14 65 7b 9d`
- Format: **gzip-compressed tar** (magic `1f 8b 08`), not xz, zstd, ext4, vhdx, or raw disk image.
  - `file`: `gzip compressed data, from Unix, original size modulo 2^32 1113845760`
  - `gzip -l`: uncompressed tar stream **1,113,845,760 bytes** (~1.04 GiB), ratio 69.4%
  - Sum of non-directory member sizes: **1,026,677,896 bytes** (~0.956 GiB); the rest is tar headers/padding.

## Archive listing

- `tar -tzf` exit 0 (~5 s), **50,631 entries** (46,328 non-directory entries).
- Full listing saved to: `C:\Users\Ignat\Downloads\Experiment\vsmart\agents_out\10_rootfs_list.txt`
- Top-level layout (usrmerge):
  - Directories: `boot/`, `dev/`, `etc/` (1,369 entries), `home/`, `media/`, `mnt/`, `opt/`, `proc/`, `root/`, `run/` (25), `snap/`, `srv/`, `sys/`, `tmp/`, `usr/` (46,238), `var/` (2,965).
  - Symlinks: `bin -> usr/bin`, `sbin -> usr/sbin`, `lib -> usr/lib`, `lib32 -> usr/lib32`, `lib64 -> usr/lib64`, `libx32 -> usr/libx32`.
  - `boot/`, `home/`, `opt/`, `snap/`, `srv/`, `tmp/` contain no listed files (only the directory entry); `boot/` is empty (no kernel inside rootfs).
- Key paths:
  - `bin/bash`: **present via usrmerge** (`bin -> usr/bin`; `usr/bin/bash` exists, 1,396,520 bytes)
  - `usr/bin/apt-get`: **present** (51,680 bytes)
  - `sbin/init`: **present via usrmerge** as `usr/sbin/init -> /lib/systemd/systemd`; `/lib -> usr/lib`, so it resolves to `usr/lib/systemd/systemd` (present, 1,849,992 bytes)
  - `lib/systemd/systemd`: present as `usr/lib/systemd/systemd` (not a literal `lib/...` entry because `lib` is a symlink)
  - `etc/os-release`: **present**, symlink `etc/os-release -> ../usr/lib/os-release`
  - `etc/wsl.conf`: **present** (20 bytes)
  - `usr/lib/wsl`: **absent** from archive (0 entries)
  - `/init`: **absent** from archive (only `usr/sbin/init` exists; WSL supplies its own `/init` at runtime)

## OS identity and configuration

- `etc/os-release` (via symlink):
  - `PRETTY_NAME="Ubuntu 22.04.5 LTS"`
  - `VERSION="22.04.5 LTS (Jammy Jellyfish)"`
  - `VERSION_ID="22.04"`, `VERSION_CODENAME=jammy`, `UBUNTU_CODENAME=jammy`, `ID=ubuntu`, `ID_LIKE=debian`
- `etc/lsb-release`: Ubuntu 22.04 / jammy / "Ubuntu 22.04.5 LTS"
- `etc/issue`: `Ubuntu 22.04.5 LTS \n \l`
- `etc/wsl.conf` raw content:
  ```ini
  [boot]
  systemd=true
  ```
  No `[user] default=...` section is present.
- `etc/passwd` first 5 lines:
  ```
  root:x:0:0:root:/root:/bin/bash
  daemon:x:1:1:daemon:/usr/sbin:/usr/sbin/nologin
  bin:x:2:2:bin:/bin:/usr/sbin/nologin
  sys:x:3:3:sys:/dev:/usr/sbin/nologin
  sync:x:4:65534:sync:/bin:/bin/sync
  ```
- Login accounts: only `root` has a login shell (`/bin/bash`); `nobody` (UID 65534) is `/usr/sbin/nologin`; there are no regular user accounts.
- Root password: `etc/shadow` (`-rw-r----- root/shadow`) has root password field `*` — **locked, no password hash set**. (Hash value not printed.)
- Package markers: `ubuntu-wsl 1.481.4`, `wsl-setup 0.5.4~22.04`, `cloud-init 24.4.1`, `ubuntu-minimal 1.481.4`; 562 dpkg status stanzas.

## Suitability for `wsl --import`

**Yes — this is a plain Ubuntu 22.04.5 LTS WSL rootfs tarball, not an ext4.vhdx or .img.**

- Gzip-compressed root filesystem tar with Ubuntu usrmerge layout and WSL-specific packages/config (`/etc/wsl.conf` with `systemd=true`, `ubuntu-wsl`, `wsl-setup`).
- Suitable input for `wsl --import <distro> <install-dir> <this.tar.gz>` (WSL2; WSL supplies kernel, `/init`, and `/usr/lib/wsl` at runtime).
- `/etc/wsl.conf` enables systemd; requires a WSL build with systemd support (current WSL2).
- With no `[user]` section and root's shell `/bin/bash`, an imported distro will launch as `root` by default; root's password is locked (`*`) but `sudo` is installed. No regular user is provisioned.
- Rootfs is full Ubuntu userland (~1.11 GB uncompressed tar stream) and needs roughly >1 GB of disk for extraction plus WSL ext4.vhdx overhead.

## Tools inside (listing + dpkg checks)

Present (executables in `usr/bin` unless noted):

- Shell/core: `bash` 5.1, `busybox` (`/usr/bin/busybox`, from `busybox-static`), `perl`, `tar`, `gzip`, `xz`
- Packaging/update: `apt` 2.4.13, `apt-get`, `dpkg` 1.21.1, `snap` (`snapd` 2.67.1)
- Dev/build basics: `python3` 3.10.6 -> `python3.10` 3.10.12, `git` 2.34.1, `binutils` 2.38 (`ld`, `as` present as symlinks), `curl` 7.81.0, `wget` 1.21.2
- Remote/admin: `ssh`, `scp` (`openssh-client` 8.9p1; no `sshd`), `sudo` 1.9.9
- Init: `systemctl`, `systemd` 249.11 (`usr/lib/systemd/systemd`, `usr/sbin/init` symlink)

Absent (checked in listing and/or dpkg status):

- Compilers/build: **gcc, g++, clang, make, cmake, ninja, build-essential, headers (`usr/include/stdio.h`)**
- Java: **java, javac, jar, /usr/lib/jvm**
- SCM/mobile: **repo**
- Archives: **unzip, zip, bzip2, zstd**
- Other runtimes/containers: **node, npm, go, cargo, rustc, docker, qemu-x86_64, wslpath**
- Note: `usr/share/bash-completion/completions/` has completion stubs for `gcc`, `make`, `java`, etc., but the actual binaries are not in `usr/bin`.

## E:\wsl directory and disk state

- At initial inspection (`~03:29–03:31`): `E:\wsl` contained only `rootfs\` with the one tarball; **no other rootfs or kernel files**.
- During inspection (`~03:32–03:36`) a new `E:\wsl\wsl1probe\` appeared (created `2026-12-20 03:32:12`), containing `rootfs\`, `temp\`, and `fsserver` — apparently another in-progress WSL1 probe, not part of the original directory contents. `E:\wsl\rootfs` still contains only the tarball.
- Free space:
  - Initial check: E: **101.65 GB free** of 447.02 GB (345.36 GB used)
  - Recheck at ~03:36: **99.93 GB free** of 447.02 GB (347.08 GB used; change consistent with the concurrent `wsl1probe` extraction)
