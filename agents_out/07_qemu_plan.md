# QEMU/WHPX plan for Ubuntu 22.04 TWRP 12.1 build (Vsmart Joy 4 / juniper)

Checked: 2026-12-20 local time (UTC 2026-12-19 22:30-22:50). All checks were read-only: nothing was installed, downloaded to disk, enabled, or changed; no adb/phone access; no subagents.

## 1. Verdict and prerequisite correction

**Recommended path:** enable the Windows optional feature **Windows Hypervisor Platform** (`HypervisorPlatform`) as Administrator, restart Windows, install QEMU 11.2.0 with winget, boot an Ubuntu 22.04 Jammy cloud image with `-accel whpx`, and feed cloud-init over NoCloud-Net from a loopback Python HTTP server on Windows.

**Critical correction to the plan's premise:** `HypervisorPresent = True` does **not** mean QEMU WHPX is usable yet.

- `Win32_ComputerSystem.HypervisorPresent = True`; `systeminfo` says "A hypervisor has been detected" (this is the Hyper-V hypervisor already running for WSL2 / `VirtualMachinePlatform`).
- But `Win32_OptionalFeature` reports:
  - `VirtualMachinePlatform` = **1 (Enabled)**
  - `Microsoft-Windows-Subsystem-Linux` = **1 (Enabled)**
  - `HypervisorPlatform` (Windows Hypervisor Platform) = **2 (Disabled)**
  - `Microsoft-Hyper-V-All` = **2 (Disabled)**
- QEMU's WHPX documentation states: "WHPX requires the Windows Hypervisor Platform feature to be installed." (https://www.qemu.org/docs/master/system/whpx.html, HTTP 200). Its install command is `DISM /online /Enable-Feature /FeatureName:HypervisorPlatform /All`.
- Therefore `-accel whpx` will not initialize until `HypervisorPlatform` is enabled and Windows restarted. This requires Administrator rights and a restart (enabling the feature leaves it pending until reboot; `/NoRestart` only defers the reboot).
- `C:\Windows\System32\WinHvPlatform.dll` and `vmcompute.exe` exist on disk even with the feature disabled, so file presence is not proof of WHPX availability.
- `Win32_Processor` reports `VirtualizationFirmwareEnabled=False`, `VMMonitorModeExtensions=False`, `SecondLevelAddressTranslationExtensions=False`; that is expected while the Hyper-V hypervisor already owns VT-x/SLAT, not evidence that BIOS virtualization is off. `hypervisorlaunchtype Auto` was already set (existing `bcd_set.txt`) and `hvhost` is Running.
- No admin-only checks were attempted beyond read-only WMI; `dism /Get-FeatureInfo` returned error 740 (elevation required). Enabling `HypervisorPlatform` is a state change and was **not** performed.

**If Administrator access or a restart is not acceptable:** skip the feature enable/reboot and use the TCG fallback (`-accel tcg,thread=multi`). It works without WHPX/admin, but software emulation will make the compile roughly 3-6x slower; budget ~2.5-4.5 h total instead of 1-2 h. A hybrid option is to start TCG now for `repo sync` (network-bound), then power off, enable `HypervisorPlatform` + restart, and resume the same qcow2 under WHPX before compiling.

## 2. Host and tool inventory (read-only checks)

| Item | Result |
|---|---|
| OS | Windows 11 IoT Enterprise, build 10.0.26200.10075 (x64) |
| CPU / RAM | Intel Core i7-12700, 20 logical processors, 34,084,962,304 bytes RAM (~31.75 GiB) |
| Disk free | E: 102 GiB available (448 GiB total, 78% used); C: 80 GiB available |
| Hypervisor | `HypervisorPresent=True`; `hvhost` Running; `vmcompute` Stopped; `hypervisorlaunchtype Auto` (existing `bcd_set.txt`) |
| Virtualization features | `VirtualMachinePlatform=1`, `Microsoft-Windows-Subsystem-Linux=1`, **`HypervisorPlatform=2` (Disabled)**, `Microsoft-Hyper-V-All=2` |
| QEMU | **Not installed** (`qemu-system-x86_64`, `qemu-img` not found) |
| Winget | Working (`winget search`/`show` return results); package `SoftwareFreedomConservancy.QEMU` 11.2.0 |
| Tools already present | Python 3.13 (`C:\Program Files\Python313\python.exe`), curl (Git + System32), Git Bash SSH/ssh-keygen, Windows OpenSSH, openssl, tar |
| Network | Direct HTTPS works; env `HTTP_PROXY`/`HTTPS_PROXY=http://127.0.0.1:4444` also works; `NO_PROXY=127.0.0.1,localhost`; Windows registry `ProxyEnable=0`; winget works. |
| WSL (for reference) | WSL 3.0.5.0, kernel 6.18.58.1-1; `wsl --list --verbose` showed only `wsl1probe` in `Installing` state. Not touched. |
| Existing WSL rootfs | `E:\wsl\rootfs\ubuntu-jammy-wsl-amd64-ubuntu22.04lts.rootfs.tar.gz`, 326 MiB; tar listing shows `boot/` empty, no `lib/modules` or kernel; includes `etc/cloud/99_wsl.cfg` and systemd. |

Short download-throughput samples (16 MiB range unless noted; single sample, not a sustained guarantee):

| Source | Direct (no proxy) | Via 127.0.0.1:4444 |
|---|---|---|
| `cloud-images.ubuntu.com` Jammy image | 6.84 MB/s | 4.48 MB/s |
| `qemu.weilnetz.de` installer | 9.91 MB/s | 8.72 MB/s |
| `android.googlesource.com` archive (6.55 MB) | 3.84 MB/s | 4.29 MB/s |
| GitHub archive (11.36 MB) | 3.46 MB/s | n/a |

`repo sync` uses parallel git connections, so aggregate throughput should be better than the single-stream AOSP sample, but source sync remains the largest schedule uncertainty. Guest traffic through QEMU user-mode networking goes out through the host network stack directly (it does not inherit the Windows env proxy variables); direct egress was verified working.

## 3. Sources checked, URLs and HTTP status

Statuses below are the HTTP statuses observed from the host on 2026-12-19/20 (UTC), either via the local proxy or direct where noted.

| URL | HTTP status | Notes |
|---|---|---|
| https://qemu.weilnetz.de/w64/ | 200 | 200 also with `--noproxy '*'`; latest listed: `qemu-w64-setup-20261218.exe` |
| https://qemu.weilnetz.de/w64/qemu-w64-setup-20261218.exe | 200 | `Content-Length: 199224856` (190.0 MiB); Last-Modified Fri, 18 Dec 2026 09:27:42 GMT |
| https://qemu.weilnetz.de/w64/qemu-w64-setup-20261218.sha512 | 200 | SHA512 `ce9e978ccf715a9cb987c7097ce7e99eb60567af771672eb215895943e89e3e0fa86dafa21394cd4dcfcb9b3f796515c43daa3dd1bef8983917bcc0466a6d2c8` |
| https://qemu.weilnetz.de/w64/2026/qemu-w64-setup-20261218.exe | 200 | Same size as above; URL used by winget manifest |
| https://cloud-images.ubuntu.com/jammy/current/ | 200 | Directory listing reached |
| https://cloud-images.ubuntu.com/jammy/current/jammy-server-cloudimg-amd64.img | 200 (206 on Range) | `Content-Length: 704117248` (671.5 MiB); Last-Modified Wed, 16 Dec 2026 11:27:39 GMT; first bytes `51 46 49 fb 00 00 00 02` = qcow2 v2 |
| https://cloud-images.ubuntu.com/jammy/current/SHA256SUMS | 200 | Line: `9d01286c70ac21a4ba3753e207d972644c4da213d1e71daa26e5544e94a25c91 *jammy-server-cloudimg-amd64.img` |
| https://cloud-images.ubuntu.com/jammy/current/jammy-server-cloudimg-amd64.manifest | 200 | `cloud-init 26.1-0ubuntu1~22.04.2`, `linux-virtual 5.15.0.208.180`, `openssh-server 1:8.9p1-3ubuntu0.18`, `cloud-guest-utils 0.32-22-g45fe84a5-0ubuntu1`, `systemd 249.11-0ubuntu3.23` |
| https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/s/SoftwareFreedomConservancy/QEMU/11.2.0/SoftwareFreedomConservancy.QEMU.installer.yaml | 200 | InstallerType `nullsoft`, Scope `machine`, DefaultInstallLocation `%ProgramFiles%\qemu`, SHA256 `43314f79211c787b33cbee2647fd7dadeb95d805643c34613279663177a1e64a` |
| https://www.qemu.org/docs/master/system/whpx.html | 200 | WHPX prerequisites, DISM enable command, x86_64 quick start |
| https://www.qemu.org/docs/master/system/devices/net.html | 200 | User-mode network: guest 10.0.2.15, gateway/host 10.0.2.2, DNS 10.0.2.3 |
| https://cloudinit.readthedocs.io/en/latest/reference/datasources/nocloud.html | 200 | NoCloud via DMI/SMBIOS serial; `seedfrom` URI must end with `/` |
| https://docs.cloud-init.io/en/23.1/tutorial/qemu.html | 200 | Official QEMU tutorial: Python `http.server`, `-smbios type=1,serial=ds='nocloud-net;s=http://10.0.2.2:8000/'`; empty `vendor-data` speeds retry |
| https://raw.githubusercontent.com/canonical/cloud-init/main/cloudinit/sources/DataSourceNoCloud.py | 200 | Recognizes `ds=nocloud` and `ds=nocloud-net`; HTTP/HTTPS `seedfrom` sets network mode; reads DMI `system-serial-number` |
| https://raw.githubusercontent.com/canonical/cloud-init/main/cloudinit/util.py | 200 | `read_seeded()` appends `user-data`, `meta-data`, `vendor-data`, `network-config` to the base URL |
| https://raw.githubusercontent.com/minimal-manifest-twrp/platform_manifest_twrp_aosp/twrp-12.1/default.xml | 200 | Remote `https://android.googlesource.com`, default revision `refs/tags/android-12.1.0_r4` |
| https://android.googlesource.com/platform/build/+archive/refs/tags/android-12.1.0_r4.tar.gz | 200 | 6.55 MB test archive downloaded to `/dev/null` |
| https://storage.googleapis.com/git-repo-downloads/repo | 200 | `Content-Length: 52326` (repo launcher) |
| https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git/info/refs?service=git-upload-pack | 200 | Git smart-HTTP endpoint reachable |
| https://learn.microsoft.com/en-us/virtualization/api/hypervisor-platform/hypervisor-platform | 200 | Windows Hypervisor Platform API Definitions (page text did not include enable instructions) |

Winget package metadata (`winget show --source winget --id SoftwareFreedomConservancy.QEMU --exact`): version 11.2.0, publisher QEMU Community, homepage https://qemu.weilnetz.de/, installer URL `https://qemu.weilnetz.de/w64/2026/qemu-w64-setup-20261218.exe`, SHA256 `43314f79211c787b33cbee2647fd7dadeb95d805643c34613279663177a1e64a`, installer type nullsoft, machine scope, default `%ProgramFiles%\qemu`.

## 4. Boot-media alternatives evaluated

| Option | Verdict | Reason |
|---|---|---|
| **(a) Ubuntu Jammy cloud image qcow2 + NoCloud-Net HTTP seed** | **Recommended** | 671.5 MiB self-contained bootable image; already includes cloud-init, OpenSSH, growpart/cloud-guest-utils, systemd, kernel 5.15; NoCloud-Net via SMBIOS serial needs no ISO/FAT image tooling on Windows. Official cloud-init QEMU tutorial uses exactly this pattern. |
| (b) Ubuntu live-server ISO with autoinstall | Rejected for this time budget | ISO is much larger (typically 1.5-2.5 GB), still needs an autoinstall/NoCloud seed or interactive install, and spends time installing packages that the cloud image already has. |
| (c) WSL rootfs tarball + `-kernel`/`-initrd` | Rejected | Tarball has no kernel/initrd/modules (`boot/` empty, no `lib/modules`). Booting it requires sourcing a separate Ubuntu kernel + modules + initramfs and converting the tar to ext4; Windows has no native ext4 tooling and WSL cannot import. Chicken-and-egg, more moving parts, slower. |
| (d) Alpine virt ISO | Rejected | Small (~60-200 MB), but musl/BusyBox instead of glibc/Ubuntu; AOSP/TWRP 12.1 build expects GNU tools, bash, Python, OpenJDK; porting friction risks the 1-2 h target. |

Cloud image checksum and metadata were verified; qcow2 means QEMU uses its own user-space disk backend and completely bypasses the broken WSL VHDX / `vhdmp` / `vdrvroot` stack.

## 5. Recommended runbook (WHPX path)

Prerequisites on Windows: Administrator rights (for `HypervisorPlatform` and machine-scope QEMU install), a restart, Python 3.13 (present), OpenSSH client/ssh-keygen (present), curl (present), network access. E: has 102 GiB free; the VM overlay is sparse and expected to consume 40-70 GiB at peak.

All Git Bash code blocks below assume `cd /e/qemu/twrp` and use Git Bash paths (`/e/...`). Use Windows paths (`E:/...`) where a native Windows program requires them.

### Step 0 - Enable Windows Hypervisor Platform (one-time, elevated, then reboot)

In an **elevated** PowerShell or Command Prompt:

```powershell
dism.exe /Online /Enable-Feature /FeatureName:HypervisorPlatform /All /NoRestart
Restart-Computer
```

(Equivalent PowerShell: `Enable-WindowsOptionalFeature -Online -FeatureName HypervisorPlatform -All -NoRestart`; the restart is required to activate the feature.)

After reboot, verify from Git Bash:

```bash
powershell.exe -NoProfile -Command "(Get-CimInstance Win32_OptionalFeature -Filter \"Name='HypervisorPlatform'\").InstallState"
# Expect: 1 (Enabled). If it prints 2, the feature is not active yet.
```

If admin/restart is unavailable, skip to section 6 (TCG).

### Step 1 - Install QEMU 11.2.0

```bash
winget install --id SoftwareFreedomConservancy.QEMU --exact --source winget \
  --accept-package-agreements --accept-source-agreements --silent
```

Approve the UAC prompt if shown. Verify:

```bash
QEMU="/c/Program Files/qemu"
"$QEMU/qemu-system-x86_64.exe" --version
"$QEMU/qemu-img.exe" --version
"$QEMU/qemu-system-x86_64.exe" -accel help
# Expected accelerator list includes: whpx, tcg
```

Manual fallback if winget installation fails:

```bash
mkdir -p /e/qemu/cache
curl --noproxy '*' -fL --retry 3 -o /e/qemu/cache/qemu-w64-setup-20261218.exe \
  https://qemu.weilnetz.de/w64/2026/qemu-w64-setup-20261218.exe
echo "43314f79211c787b33cbee2647fd7dadeb95d805643c34613279663177a1e64a  /e/qemu/cache/qemu-w64-setup-20261218.exe" | sha256sum -c -
```

Then run the installer elevated (NSIS silent switch `/S`, installs to `C:\Program Files\qemu`):

```powershell
Start-Process -FilePath 'E:\qemu\cache\qemu-w64-setup-20261218.exe' -ArgumentList '/S' -Verb RunAs -Wait
```

### Step 2 - Download and verify the Ubuntu Jammy cloud image; create a resized sparse overlay

```bash
mkdir -p /e/qemu/twrp/seed
cd /e/qemu/twrp
curl --noproxy '*' -fL --retry 3 -o jammy-server-cloudimg-amd64.img \
  https://cloud-images.ubuntu.com/jammy/current/jammy-server-cloudimg-amd64.img
curl --noproxy '*' -fsSL -o SHA256SUMS \
  https://cloud-images.ubuntu.com/jammy/current/SHA256SUMS
grep 'jammy-server-cloudimg-amd64.img$' SHA256SUMS | sha256sum -c -
# Expect: jammy-server-cloudimg-amd64.img: OK
```

Create the overlay and grow it to 90 GiB virtual (sparse; actual host usage grows only as data is written, leaving headroom for the 40-70 GiB peak plus ccache):

```bash
QEMU="/c/Program Files/qemu"
"$QEMU/qemu-img.exe" info jammy-server-cloudimg-amd64.img
"$QEMU/qemu-img.exe" create -f qcow2 -F qcow2 \
  -b jammy-server-cloudimg-amd64.img jammy-build.qcow2
"$QEMU/qemu-img.exe" resize jammy-build.qcow2 90G
"$QEMU/qemu-img.exe" info jammy-build.qcow2
# Expect virtual size 90 GiB, backing file jammy-server-cloudimg-amd64.img
```

### Step 3 - Create the SSH key and cloud-init NoCloud-Net seed files, then serve them on Windows

```bash
cd /e/qemu/twrp
ssh-keygen -t ed25519 -C twrp-builder -f /e/qemu/twrp/id_ed25519 -N ''
PUB="$(cat /e/qemu/twrp/id_ed25519.pub)"

cat > seed/meta-data <<'EOF'
instance-id: twrp-builder-01
local-hostname: twrp-builder
EOF

cat > seed/user-data <<EOF
#cloud-config
users:
  - name: builder
    gecos: TWRP Builder
    groups: [adm, sudo]
    sudo: "ALL=(ALL) NOPASSWD:ALL"
    shell: /bin/bash
    lock_passwd: true
    ssh_authorized_keys:
      - "${PUB}"
ssh_pwauth: false
growpart:
  mode: auto
  devices: ['/']
resize_rootfs: true
EOF

: > seed/vendor-data   # empty file avoids a cloud-init vendor-data retry delay
```

Inspect the files (`cat seed/meta-data seed/user-data`) and confirm `#cloud-config` is on line 1 and line endings are LF. Then start the seed HTTP server on host loopback in its own terminal and leave it running through first boot:

```bash
python -m http.server 8000 --bind 127.0.0.1 --directory E:/qemu/twrp/seed
```

From a second terminal, verify the seed is served (127.0.0.1 is in `NO_PROXY`):

```bash
curl -sS http://127.0.0.1:8000/meta-data
curl -sS http://127.0.0.1:8000/user-data | head -n 8
```

Why this works: QEMU user-mode networking makes guest `10.0.2.2` the host (gateway), forwarding to host loopback; cloud-init reads the DMI system serial from `-smbios type=1,serial=...`, sees `ds=nocloud-net;s=http://10.0.2.2:8000/`, and fetches `meta-data`, `user-data`, `vendor-data` from the Python server after DHCP. This is the pattern in the official cloud-init QEMU tutorial.

### Step 4 - Launch QEMU with WHPX

Check that ports 8000 and 2222 are free:

```bash
powershell.exe -NoProfile -Command "Get-NetTCPConnection -LocalPort 8000,2222 -ErrorAction SilentlyContinue | Select-Object LocalAddress,LocalPort,State,OwningProcess"
```

Launch from Git Bash (run from Windows Terminal/PowerShell if mintty does not give QEMU a usable console; see note below):

```bash
"/c/Program Files/qemu/qemu-system-x86_64.exe" \
  -name twrp-builder \
  -machine pc \
  -accel whpx \
  -m 12G -smp 8 \
  -drive file=E:/qemu/twrp/jammy-build.qcow2,if=virtio,format=qcow2 \
  -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 \
  -smbios 'type=1,serial=ds=nocloud-net;s=http://10.0.2.2:8000/' \
  -display none -serial mon:stdio
```

Notes on the command:
- `-accel whpx` requires Step 0 to have completed and the host to have rebooted.
- `-machine pc` matches QEMU's documented x86_64 WHPX quick start; no `-cpu` flag is needed (default CPU model is sufficient for Ubuntu 22.04). Host has 32 GiB; if free memory allows, `-m 16G` is a safe upgrade; `-m 12G` is the baseline.
- `-nic user,...hostfwd=tcp:127.0.0.1:2222-:22` binds the forwarded SSH port to loopback only (safer than `tcp::2222-:22`, which binds all interfaces). If you use `tcp::2222-:22`, add a Windows Firewall rule or accept the prompt and expose only on trusted networks.
- `-display none -serial mon:stdio` multiplexes serial console and QEMU monitor on stdio. Quit with `Ctrl-A` then `x`; `Ctrl-A` then `c` switches to monitor. If Git Bash/mintty mishandles stdio, replace with `-serial file:E:/qemu/twrp/console.log` and poll SSH/logs; or run QEMU from Windows Terminal PowerShell.
- Optional: add `-device virtio-rng-pci` if cloud-init/SSH key generation stalls on entropy; typically unnecessary.
- TCG fallback variant: replace only `-accel whpx` with `-accel tcg,thread=multi` (section 6).

### Step 5 - Wait for cloud-init and SSH in

From a second Git Bash terminal (while QEMU is running):

```bash
for i in $(seq 1 60); do
  ssh -p 2222 -i /e/qemu/twrp/id_ed25519 \
    -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=3 \
    -o UserKnownHostsFile=/e/qemu/twrp/known_hosts \
    builder@127.0.0.1 'echo SSH_UP; cloud-init status --wait' && break
  sleep 5
done
```

Verify VM resources and root filesystem growth:

```bash
ssh -p 2222 -i /e/qemu/twrp/id_ed25519 \
  -o UserKnownHostsFile=/e/qemu/twrp/known_hosts builder@127.0.0.1 \
  'uname -a; nproc; free -h; lsblk; df -h /; cloud-init status --long; cloud-init query datasource'
```

Expect `nproc=8`, ~12 GiB RAM, root `/` roughly 87-88 GiB on `/dev/vda1`, `cloud-init status` = `done`, datasource NoCloud/NoCloudNet. If `/` is still ~2 GiB, grow it manually:

```bash
ssh -p 2222 -i /e/qemu/twrp/id_ed25519 \
  -o UserKnownHostsFile=/e/qemu/twrp/known_hosts builder@127.0.0.1 \
  'sudo growpart /dev/vda 1 || true; sudo resize2fs /dev/vda1; df -h /'
```

If SSH never comes up: check the QEMU serial console and the Python server's request log. The Python server should show requests for `/meta-data`, `/user-data`, `/vendor-data`. If QEMU is waiting on the HTTP server, confirm it is bound to 127.0.0.1:8000 and that the guest URL is exactly `http://10.0.2.2:8000/`; cloud-init logs are in `/var/log/cloud-init.log` and `/var/log/cloud-init-output.log` on the serial console. Once cloud-init has finished, the Python seed server can be stopped.

### Step 6 - Copy build inputs into the VM and run the existing TWRP build script

The existing `wsl_twrp_build.sh` is designed for WSL (`/mnt/c`, `/mnt/e`), so inside the VM copy inputs and override all path variables to VM paths.

On the Windows host:

```bash
cd /c/Users/Ignat/Downloads/Experiment/vsmart
tar -czf /e/qemu/twrp/inputs.tar.gz \
  device_tree_juniper refs verify_twrp_image.py wsl_twrp_build.sh
scp -P 2222 -i /e/qemu/twrp/id_ed25519 -o UserKnownHostsFile=/e/qemu/twrp/known_hosts \
  /e/qemu/twrp/inputs.tar.gz builder@127.0.0.1:/home/builder/
```

Inside the VM:

```bash
ssh -p 2222 -i /e/qemu/twrp/id_ed25519 \
  -o UserKnownHostsFile=/e/qemu/twrp/known_hosts builder@127.0.0.1 \
  'mkdir -p ~/vs && tar -xzf ~/inputs.tar.gz -C ~/vs && chmod 755 ~/vs/device_tree_juniper/recovery/root/system/bin/* 2>/dev/null || true; ls -la ~/vs'
```

Run the build script (foreground SSH; it installs Ubuntu packages itself, installs repo, syncs `twrp-12.1`, builds `recoveryimage`, verifies, and leaves the final image in `/home/builder/logs/`):

```bash
ssh -p 2222 -i /e/qemu/twrp/id_ed25519 \
  -o UserKnownHostsFile=/e/qemu/twrp/known_hosts -o ServerAliveInterval=30 \
  builder@127.0.0.1 \
  'sudo env TWRP_WORKDIR=/home/builder/twrp \
     TWRP_DEVICE_TREE=/home/builder/vs/device_tree_juniper \
     TWRP_REFS=/home/builder/vs/refs \
     TWRP_VERIFY_PY=/home/builder/vs/verify_twrp_image.py \
     TWRP_LOG_DIR=/home/builder/logs \
     TWRP_CCACHE_DIR=/home/builder/ccache \
     TWRP_JOBS=8 \
     bash /home/builder/vs/wsl_twrp_build.sh'
```

Monitor from another terminal if desired:

```bash
ssh -p 2222 -i /e/qemu/twrp/id_ed25519 \
  -o UserKnownHostsFile=/e/qemu/twrp/known_hosts builder@127.0.0.1 \
  'tail -f /home/builder/logs/twrp_build.log'
```

The script is idempotent/resumable: if the SSH session drops, rerun the same command; completed sync/build stages are skipped by markers. Running it as root via `sudo` is required (it runs `apt-get` and installs packages). `verify_twrp_image.py` uses only the Python standard library, so no extra Python packages are needed inside the VM.

Retrieve the result and verify on Windows:

```bash
scp -P 2222 -i /e/qemu/twrp/id_ed25519 -o UserKnownHostsFile=/e/qemu/twrp/known_hosts \
  builder@127.0.0.1:/home/builder/logs/twrp-3.7.1_12-juniper.img /e/qemu/twrp/

cd /c/Users/Ignat/Downloads/Experiment/vsmart
python verify_twrp_image.py E:/qemu/twrp/twrp-3.7.1_12-juniper.img \
  --refs refs --devicetree device_tree_juniper
```

Power the VM off cleanly from inside (`sudo poweroff`) when finished, or quit with `Ctrl-A x` in the serial console.

## 6. TCG fallback (no WHPX, no admin, no reboot)

Use the same Step 2 seed/prep and Step 4 command with `-accel whpx` replaced by `-accel tcg,thread=multi`:

```bash
"/c/Program Files/qemu/qemu-system-x86_64.exe" \
  -name twrp-builder \
  -machine pc \
  -accel tcg,thread=multi \
  -m 12G -smp 8 \
  -drive file=E:/qemu/twrp/jammy-build.qcow2,if=virtio,format=qcow2 \
  -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 \
  -smbios 'type=1,serial=ds=nocloud-net;s=http://10.0.2.2:8000/' \
  -display none -serial mon:stdio
```

- MTTCG (`thread=multi`) runs guest vCPUs on multiple host threads; with `-smp 8`, the guest's `mka -j8` still uses 8 guest CPUs, but each guest CPU is software-emulated.
- Boot is slower; allow up to 90 loop iterations in Step 5.
- Network downloads, apt, and `repo sync` are mostly I/O/network-bound and do not slow down proportionally; compilation (`mka recoveryimage`) is CPU-bound and is where TCG hurts.
- Hybrid schedule hedge: boot TCG immediately so apt and `repo sync` run now; when Administrator/reboot becomes available, `sudo poweroff`, enable `HypervisorPlatform`, restart the host, and relaunch the same `jammy-build.qcow2` with `-accel whpx`; the script skips completed sync and continues into the build.

## 7. Time estimate

Assumes WHPX active, host network sustained around the sampled 4-10 MB/s, 8 vCPU, 12-16 GiB RAM. The source sync is parallel, so it may be faster than the single-stream samples.

| Stage | WHPX | TCG fallback |
|---|---|---|
| Enable `HypervisorPlatform` + restart | 5-10 min (one-time, admin) | 0 (not needed) |
| Install QEMU via winget (190 MiB + installer) | 1-3 min | 1-3 min |
| Download 671.5 MiB cloud image + SHA256 + overlay | 2-4 min | 2-4 min |
| Seed files/key, first boot, cloud-init, SSH ready | 1-3 min | 3-8 min |
| apt build dependencies + JDK 11 + repo tool | 5-10 min | 5-10 min |
| `repo sync` TWRP `twrp-12.1` (`--depth=1`, `-c -j8`) | 15-60 min typical; ~60-90 min if sustained only ~4 MB/s single-stream | same (network-bound) |
| `mka recoveryimage` + verify/repack | 15-35 min | 1.5-3 h (3-6x slower) |
| **Total** | **~1-2 h if sync <= 45 min; realistically 1.5-2.5 h** | **~2.5-4.5 h** |

Bottom line: WHPX is the only path with a credible 1-2 h target, but the 1-2 h goal still depends on `repo sync` throughput; enable `HypervisorPlatform` and reboot before starting if at all possible.

## 8. Risks and gotchas

1. **WHPX feature disabled (confirmed):** `HypervisorPlatform` InstallState is 2. QEMU WHPX will fail without enabling it and rebooting; no amount of `HypervisorPresent=True` changes that.
2. **Admin/restart required:** Step 0 and machine-scope QEMU install require elevation. This plan did not perform either.
3. **Host disk:** E: has 102 GiB free; 90 GiB qcow2 virtual disk is sparse. Actual source+out+ccache peak is expected 40-70 GiB; keep at least 15-20 GiB host free; if the build fills the disk, `qemu-img resize` after clean shutdown or reduce `CCACHE_MAXSIZE` in the script.
4. **RAM:** 12 GiB is the requested baseline and usually sufficient for minimal TWRP 12.1; 16 GiB on this 32 GiB host is safer if host has no other heavy load. If `mka` hits OOM, add an 8 GiB swapfile in the VM or relaunch with `-m 16G`.
5. **Input path mismatch:** `wsl_twrp_build.sh` defaults to `/mnt/e/...` and `/mnt/c/...`; in the VM always pass the `TWRP_*` env overrides shown in Step 6, and copy `device_tree_juniper`, `refs`, and `verify_twrp_image.py` via scp. `to_windows_path()` returns empty for `/home/...`, which is fine: the script copies the final image to `/home/builder/logs/` (inside the VM); pull it back with scp.
6. **Console/terminal:** `-serial mon:stdio` works best from a real Windows console host (Windows Terminal / PowerShell / cmd). If Git Bash mintty does not pass console input cleanly, use `-serial file:E:/qemu/twrp/console.log` and work over SSH, or launch QEMU from PowerShell. Quit with `Ctrl-A x`.
7. **Cloud-init troubleshooting:** QEMU serial console shows cloud-init output. The Python HTTP server log should show `/meta-data`, `/user-data`, `/vendor-data` requests. Keep `seed/vendor-data` present (empty) to avoid retry delays; keep the trailing `/` in the seed URL; the seed URL must be `http://10.0.2.2:8000/`, not `127.0.0.1` (inside the guest, 127.0.0.1 is the guest itself).
8. **Re-seeding:** After first boot, cloud-init will not rerun per-instance config unless you change `instance-id` and run `cloud-init clean` inside the VM. For a normal second boot, just relaunch QEMU with the same overlay; the Python seed server is not required after first boot.
9. **WSL remains untouched/broken:** the VHDX/`vhdmp`/`vdrvroot` issue is separate; qcow2 on QEMU avoids that stack entirely. No WSL distro commands were changed.
