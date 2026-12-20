#!/bin/bash
# wsl_debian_provision.sh — provision the WSL2 Debian forky distro for the TWRP 12.1 (juniper) build.
#
#   wsl.exe -d Debian -u root -- bash /mnt/c/Users/Ignat/Downloads/Experiment/vsmart/wsl_debian_provision.sh
#
# Debian forky/sid specifics handled here (relative to the old Ubuntu 22.04 package list in
# wsl_twrp_build.sh):
#   * openjdk-11-jdk does not exist in forky (only openjdk-21) -> Adoptium Temurin JDK 11
#     tarball installed to /opt/temurin11 and symlinked at /usr/lib/jvm/java-11-openjdk-amd64
#     (the path wsl_twrp_build.sh checks).
#   * libxml2 (runtime pkg name) is gone -> libxml2-16 + libxml2-dev (libxml2-utils kept).
#   * libtinfo5 is gone -> skipped; ncurses 6 libtinfo6 is present (symlink libtinfo.so.5 -> 6
#     only if a prebuilt binary actually asks for it).
#   * python2 / python-is-python3: python2 is not needed by AOSP 12.1; python-is-python3 exists.
#   * i386 multiarch is enabled here so g++-multilib / libc6-dev-i386 resolve.
# Idempotent: re-running only installs what is missing.
set -uo pipefail
export DEBIAN_FRONTEND=noninteractive
export LC_ALL=C LANG=C

log() { printf '[%s] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*"; }

PKGS=(
  bc bison build-essential ccache curl flex git git-lfs gnupg gperf m4
  g++-multilib gcc-multilib libc6-dev-i386 lib32z1-dev lib32ncurses-dev
  libncurses-dev libelf-dev libssl-dev libxml2-utils libxml2-dev libxml2-16
  lz4 lzop rsync schedtool squashfs-tools xsltproc pngcrush zip unzip zlib1g-dev
  python3 python-is-python3 cpio file wget android-sdk-libsparse-utils
  dosfstools e2fsprogs device-tree-compiler patch diffutils kmod perl
)

# --- i386 multiarch
if ! dpkg --print-foreign-architectures | grep -qx i386; then
  log "adding i386 architecture"
  dpkg --add-architecture i386
fi
log "apt-get update"
apt-get update -qq || log "WARN: apt-get update rc=$?"

missing=()
for p in "${PKGS[@]}"; do
  if ! dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q "install ok installed"; then
    missing+=("$p")
  fi
done
if [ "${#missing[@]}" -gt 0 ]; then
  log "installing ${#missing[@]} packages: ${missing[*]}"
  apt-get install -y --no-install-recommends "${missing[@]}" || {
    log "WARN: bulk install failed; retrying individually"
    for p in "${missing[@]}"; do
      apt-get install -y --no-install-recommends "$p" || log "ERROR: package failed: $p"
    done
  }
else
  log "all packages already installed"
fi

# --- JDK 11 (Temurin) at /usr/lib/jvm/java-11-openjdk-amd64
JAVA_HOME=/usr/lib/jvm/java-11-openjdk-amd64
if [ ! -x "$JAVA_HOME/bin/java" ]; then
  log "installing Temurin JDK 11 to /opt/temurin11"
  mkdir -p /opt/temurin11
  URL="https://api.adoptium.net/v3/binary/latest/11/ga/linux/x64/jdk/hotspot/normal/eclipse"
  if curl -fsSL --retry 5 --retry-delay 5 -o /opt/temurin11.tar.gz "$URL"; then
    tar -xzf /opt/temurin11.tar.gz -C /opt/temurin11 --strip-components=1 && rm -f /opt/temurin11.tar.gz
    mkdir -p /usr/lib/jvm
    ln -sfn /opt/temurin11 "$JAVA_HOME"
    log "Temurin JDK 11 installed: $("$JAVA_HOME/bin/java" -version 2>&1 | head -n1)"
  else
    log "ERROR: Temurin JDK 11 download failed"
  fi
else
  log "JDK 11 already present at $JAVA_HOME"
fi
if [ -x "$JAVA_HOME/bin/java" ]; then
  update-alternatives --set java "$JAVA_HOME/bin/java" >/dev/null 2>&1 || true
  update-alternatives --set javac "$JAVA_HOME/bin/javac" >/dev/null 2>&1 || true
fi

# --- repo tool
if ! command -v repo >/dev/null 2>&1; then
  log "downloading repo launcher to /usr/local/bin/repo"
  curl -fsSL --retry 5 --retry-delay 5 -o /usr/local/bin/repo https://storage.googleapis.com/git-repo-downloads/repo \
    && chmod a+x /usr/local/bin/repo
fi

# --- git identity for repo
git config --global --add safe.directory '*'
git config --global user.name "${GIT_USER_NAME:-builder}"
git config --global user.email "${GIT_USER_EMAIL:-builder@localhost}"

# --- report
log "=== provision summary ==="
log "os: $(. /etc/os-release; echo "$PRETTY_NAME") kernel: $(uname -r)"
log "gcc: $(gcc --version | head -n1) | g++: $(g++ --version | head -n1)"
log "python3: $(python3 --version 2>&1) | git: $(git --version)"
log "java: $("$JAVA_HOME/bin/java" -version 2>&1 | head -n1 || echo missing)"
log "repo: $(command -v repo || echo missing) ($(repo --version 2>&1 | head -n1 || true))"
log "ccache: $(ccache --version 2>&1 | head -n1)"
log "PROVISION_DONE"
