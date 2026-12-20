$ErrorActionPreference = 'Continue'
$out = 'C:\Users\Ignat\Downloads\Experiment\vsmart\admin_vdrv_ioctl.txt'
$lines = @()
function Add($t) { $script:lines += $t }

Add ("whoami: " + (whoami))
Add ("integrity: " + ((whoami /groups | Select-String 'S-1-16-12288','S-1-16-8192') -join ' | '))

Add "--- optional features ---"
foreach ($f in 'Microsoft-Windows-Subsystem-Linux','VirtualMachinePlatform') {
    $r = dism.exe /online /get-featureinfo /featurename:$f 2>&1 | Out-String
    $state = ($r -split "`r?`n" | Select-String 'State' | Select-Object -First 1)
    Add ($f + ' : ' + ($state -join ''))
}

Add "--- IOCTL 0x2D56CC to VDRVROOT ---"
$src = @"
using System;
using System.Runtime.InteropServices;
public class IoVdrv {
  [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)]
  public static extern IntPtr CreateFileW(string name, uint access, uint share, IntPtr sec, uint disp, uint flags, IntPtr tmpl);
  [DllImport("kernel32.dll", SetLastError=true)]
  public static extern bool DeviceIoControl(IntPtr h, uint code, byte[] inBuf, int inLen, byte[] outBuf, int outLen, out int ret, IntPtr ov);
  [DllImport("kernel32.dll", SetLastError=true)]
  public static extern bool CloseHandle(IntPtr h);
}
"@
Add-Type -TypeDefinition $src
$h = [IoVdrv]::CreateFileW("\\.\GLOBAL\VDRVROOT", 0xC0000000, 3, [IntPtr]::Zero, 3, 0, [IntPtr]::Zero)
if ($h -eq [IntPtr]::Zero -or $h -eq [IntPtr](-1)) {
    $err = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
    Add ("CreateFile(GENERIC_RW) failed err=" + $err + " -> retry with 0")
    $h = [IoVdrv]::CreateFileW("\\.\GLOBAL\VDRVROOT", 0, 3, [IntPtr]::Zero, 3, 0, [IntPtr]::Zero)
    if ($h -eq [IntPtr]::Zero -or $h -eq [IntPtr](-1)) {
        Add ("CreateFile(0) failed err=" + [Runtime.InteropServices.Marshal]::GetLastWin32Error())
    }
}
if ($h -ne [IntPtr]::Zero -and $h -ne [IntPtr](-1)) {
    Add "opened VDRVROOT handle OK"
    $in = New-Object byte[] 32
    $outb = New-Object byte[] 64
    $ret = 0
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $ok = [IoVdrv]::DeviceIoControl($h, 0x2D56CC, $in, 32, $outb, 64, [ref]$ret, [IntPtr]::Zero)
    $sw.Stop()
    $err = [Runtime.InteropServices.Marshal]::GetLastWin32Error()
    Add ("DeviceIoControl ok=" + $ok + " err=" + $err + " (0x" + $err.ToString('X8') + ") bytesReturned=" + $ret + " elapsed_ms=" + $sw.ElapsedMilliseconds)
    Add ("outhex=" + (($outb | ForEach-Object { $_.ToString('X2') }) -join ''))
    [void][IoVdrv]::CloseHandle($h)
} else {
    Add "cannot open VDRVROOT"
}

Start-Sleep -Seconds 2

Add "--- PnP devices VDRVROOT/VHD ---"
Add ((Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -match 'VDRVROOT|VHD' -or $_.FriendlyName -match 'VHD|Virtual Drive|Loopback' } | Select-Object Status,Present,Class,FriendlyName,InstanceId,Problem | Format-Table -AutoSize | Out-String).Trim())
Add "--- Enum ROOT with MsVhd ---"
Add ((Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\ROOT' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty PSChildName | Sort-Object) -join ', ')
Add ((Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\ROOT\VDRVROOT' -ErrorAction SilentlyContinue | ForEach-Object { $_.PSChildName + ' :: ' + ((Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue).DeviceDesc) }) -join ' | ')
Add "--- vhdmp service Enum ---"
if (Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Services\vhdmp\Enum') { Add ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\vhdmp\Enum' | Out-String).Trim()) } else { Add 'no vhdmp Enum key' }
Add "--- vhdmp service state ---"
Add ((sc.exe query vhdmp 2>&1 | Out-String).Trim())
Add "--- vdrvroot device children ---"
try { $c = Get-PnpDeviceProperty -InstanceId 'ROOT\VDRVROOT\0000' -KeyName 'DEVPKEY_Device_Children' -ErrorAction Stop; Add ("Children: " + ($c.Data -join ',')) } catch { Add ("children err: " + $_.Exception.Message) }

Add "--- diskpart vhdx probe ---"
$probe = 'E:\wsl\test_probe.vhdx'
if (Test-Path $probe) { Remove-Item $probe -Force -ErrorAction SilentlyContinue }
$dp = @("create vdisk file=$probe maximum=64 type=expandable", "select vdisk file=$probe", "detach vdisk", "exit")
Add (($dp | diskpart.exe 2>&1) | Out-String)
Add ("probe exists: " + (Test-Path $probe))
if (Test-Path $probe) { Remove-Item $probe -Force -ErrorAction SilentlyContinue; Add "probe removed" }

Add "--- wsl -l -v ---"
Add ((& wsl.exe -l -v 2>&1 | Out-String).Trim())
Add "--- wsl --status ---"
Add ((& wsl.exe --status 2>&1 | Out-String).Trim())

Set-Content -Path $out -Value ($lines -join "`r`n") -Encoding UTF8
