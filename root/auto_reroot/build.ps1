#Requires -Version 7
<#
  Rebuild everything in root/auto_reroot from the host (Windows 11 + WSL Debian):
    1. patches/apply_v4_app_patch.py  - stock v4 source -> app-capable source (+ .patch)
    2. zig cc (aarch64-linux-musl, static) -> app/jniLibs/arm64-v8a/libjuniper_root_v4.so
    3. WSL: tools/build_apk.sh        - aapt2/javac/d8/zipalign/apksigner -> dist/auto_reroot.apk

  Usage:  pwsh -File root/auto_reroot/build.ps1
#>
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$repo = Split-Path -Parent (Split-Path -Parent $root)

Write-Host "[1/3] patching vsmart_kgsl_root_v4.c -> vsmart_kgsl_root_v4_app.c"
$py = 'C:\Program Files\Python313\python.exe'
& $py -I -X utf8 (Join-Path $root 'patches\apply_v4_app_patch.py')
if ($LASTEXITCODE -ne 0) { throw "patch step failed ($LASTEXITCODE)" }

Write-Host "[2/3] zig cc -> app/jniLibs/arm64-v8a/libjuniper_root_v4.so"
$zig = Join-Path $repo 'root\tools\zig-x86_64-windows-0.14.1\zig.exe'
if (-not (Test-Path $zig)) { throw "zig not found: $zig" }
$outLib = Join-Path $root 'app\jniLibs\arm64-v8a\libjuniper_root_v4.so'
& $zig cc -target aarch64-linux-musl -static -O2 -g -Wall -Wextra `
    -o $outLib (Join-Path $root 'exploit\vsmart_kgsl_root_v4_app.c') -lpthread
if ($LASTEXITCODE -ne 0) { throw "zig build failed ($LASTEXITCODE)" }

Write-Host "[3/3] WSL: tools/build_apk.sh"
$drive = $root.Substring(0, 1).ToLower()
$rest = $root.Substring(2) -replace '\\', '/'
$wslRoot = "/mnt/$drive$rest"
& wsl.exe -d Debian -u root -- bash "$wslRoot/tools/build_apk.sh"
if ($LASTEXITCODE -ne 0) { throw "APK build failed ($LASTEXITCODE)" }

Write-Host ""
Write-Host "=== evidence ==="
Get-Content (Join-Path $root 'dist\auto_reroot.apk.sha256')
Get-Content (Join-Path $root 'dist\aapt2_badging.txt') | Select-Object -First 8
Get-Content (Join-Path $root 'dist\apksigner_verify.txt') | Select-Object -First 6
