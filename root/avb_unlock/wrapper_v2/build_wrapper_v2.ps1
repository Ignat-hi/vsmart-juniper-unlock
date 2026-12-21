# Build wrapper_v2.c -> wrapper_v2 (static aarch64 musl, stripped) with the
# bundled zig 0.14.1.  Run from anywhere:
#   pwsh -File root/avb_unlock/wrapper_v2/build_wrapper_v2.ps1
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Resolve-Path (Join-Path $here '..\..')
$zig = Join-Path $root 'tools\zig-x86_64-windows-0.14.1\zig.exe'
if (-not (Test-Path $zig)) { throw "zig not found: $zig" }
Push-Location $here
try {
    & $zig cc -target aarch64-linux-musl -static -Os -s -Wall -Wextra `
        -o wrapper_v2 wrapper_v2.c
    if ($LASTEXITCODE -ne 0) { throw "zig cc failed: exit $LASTEXITCODE" }
    $f = Get-Item wrapper_v2
    "{0} bytes  {1}" -f $f.Length, $f.Name
    (Get-FileHash wrapper_v2 -Algorithm SHA256).Hash.ToLower() + "  wrapper_v2"
} finally {
    Pop-Location
}
