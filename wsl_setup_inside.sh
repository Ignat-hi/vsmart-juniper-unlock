#!/bin/bash
# Runs inside the Ubuntu 22.04 WSL2 distro as root after the post-reboot import.
set -uo pipefail
export DEBIAN_FRONTEND=noninteractive
echo "=== WSL_SETUP_START $(date -u) ==="
id
uname -a
nproc
free -m | head -2
df -h / | tail -1

echo "=== apt update ==="
apt-get update -qq || echo "APT_UPDATE_FAILED"

CORE_PKGS="git-core gnupg flex bison gperf build-essential zip unzip curl wget ca-certificates zlib1g-dev gcc-multilib g++-multilib libc6-dev-i386 libncurses-dev lib32z1-dev libgl1-mesa-dev libxml2-utils xsltproc fontconfig python3 python3-pip python-is-python3 bc rsync cpio libssl-dev libelf-dev kmod device-tree-compiler lz4 e2fsprogs schedtool aria2 ccache file patch diffutils gcc-aarch64-linux-gnu binutils-aarch64-linux-gnu lz4-tool"
echo "=== apt install core ==="
apt-get install -y --no-install-recommends $CORE_PKGS
echo "CORE_RC=$?"

for p in openjdk-8-jdk openjdk-11-jdk android-sdk-libsparse-utils libtinfo5 lib32ncurses-dev x11proto-core-dev python2; do
  echo "=== apt install $p ==="
  if apt-get install -y --no-install-recommends "$p"; then
    echo "PKG_OK $p"
  else
    echo "PKG_MISSING $p"
  fi
done

echo "=== repo tool ==="
if ! command -v repo >/dev/null 2>&1; then
  curl -fsSL -o /usr/local/bin/repo https://storage.googleapis.com/git-repo-downloads/repo && chmod a+x /usr/local/bin/repo && echo "REPO_INSTALLED" || echo "REPO_DOWNLOAD_FAILED"
fi
if [ -x /usr/local/bin/repo ]; then
  head -1 /usr/local/bin/repo
fi

echo "=== git config ==="
git config --global user.email "builder@localhost"
git config --global user.name "builder"
git config --global --add safe.directory '*'

echo "=== versions ==="
python3 --version
gcc --version | head -1
aarch64-linux-gnu-gcc --version | head -1
java -version 2>&1 | head -2 || true
echo "=== WSL_SETUP_DONE $(date -u) ==="
