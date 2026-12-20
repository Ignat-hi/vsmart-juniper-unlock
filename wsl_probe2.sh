#!/bin/bash
echo "OS: $(head -2 /etc/os-release | tr '\n' ' ')"
echo "kernel: $(uname -r)"
echo "user: $(id)"
for t in git gcc g++ make python3 pip3 repo curl wget unzip zip file bc bison flex gperf ccache rsync cpio lz4 zstd aarch64-linux-gnu-gcc adb java docker openjdk; do printf "%-24s %s\n" "$t" "$(command -v $t || echo MISSING)"; done
echo "--- disk ---"
df -h / /mnt/c /mnt/e 2>/dev/null
echo "--- home ---"
ls -la /home/sanjxz 2>/dev/null | head -20
echo "--- apt sources ---"
cat /etc/apt/sources.list.d/0000debian.sources 2>/dev/null
echo "--- net ---"
timeout 15 curl -sI https://github.com | head -1
timeout 15 curl -sI https://android.googlesource.com | head -1
echo "--- mnt ---"
ls /mnt/c/Users/Ignat/Downloads/Experiment 2>&1 | head
ls /mnt/e/wsl 2>&1 | head
