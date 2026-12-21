#!/bin/sh
# Build wrapper_v2.c -> wrapper_v2 (static aarch64 musl, stripped) with the
# bundled zig 0.14.1.  Run from anywhere (Git Bash / WSL):
#   sh root/avb_unlock/wrapper_v2/build_wrapper_v2.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
zig="$root/tools/zig-x86_64-windows-0.14.1/zig.exe"
[ -x "$zig" ] || { echo "zig not found: $zig" >&2; exit 1; }
cd "$here"
"$zig" cc -target aarch64-linux-musl -static -Os -s -Wall -Wextra \
    -o wrapper_v2 wrapper_v2.c
ls -l wrapper_v2
sha256sum wrapper_v2
file wrapper_v2 2>/dev/null || true
