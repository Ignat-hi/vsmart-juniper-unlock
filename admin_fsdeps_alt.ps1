$ErrorActionPreference = 'Continue'
$dir = 'C:\Users\Ignat\Downloads\Experiment\vsmart'
$out = Join-Path $dir 'admin_fsdeps_alt.txt'
$lines = New-Object System.Collections.Generic.List[string]
function L($s) { $lines.Add([string]$s); Write-Output $s }

$key = 'HKLM:\SYSTEM\CurrentControlSet\Services\FsDepends'
$origPath = 'System32\drivers\FsDepends.sys'
$altPath = 'System32\drivers\FsDependsAlt.sys'
$src = 'C:\Windows\System32\drivers\FsDepends.sys'
$dst = 'C:\Windows\System32\drivers\FsDependsAlt.sys'
$py = 'C:\Program Files\Python313\python.exe'
$qpy = Join-Path $dir 'vdrvroot_query.py'
$qout = Join-Path $dir 'vdrvroot_query_stdout.txt'

L ("whoami: " + (whoami))
try {
    $k = Get-Item $key
    $cur = $k.GetValue('ImagePath', $null, 'DoNotExpandEnvironmentNames')
    $curKind = $k.GetValueKind('ImagePath')
    L ("ImagePath before: [$curKind] $cur")
    $origPath = [string]$cur

    # 1. copy the signed driver under a new image name (the loaded-as-DLL name FsDepends.sys is what
    #    makes ZwLoadDriver return 0xC000019D; a different image name is a fresh module)
    if (-not (Test-Path $dst)) {
        Copy-Item -LiteralPath $src -Destination $dst -Force
        L "copied FsDepends.sys -> FsDependsAlt.sys"
    } else {
        L "FsDependsAlt.sys already present"
    }
    $h1 = (Get-FileHash $src -Algorithm SHA256).Hash
    $h2 = (Get-FileHash $dst -Algorithm SHA256).Hash
    L ("hash src=$h1 alt=$h2 same=" + ($h1 -eq $h2))

    # 2. temporarily point the FsDepends service at the copy
    Set-ItemProperty -Path $key -Name ImagePath -Value $altPath -Type ExpandString
    L ("ImagePath during test: " + (Get-Item $key).GetValue('ImagePath', $null, 'DoNotExpandEnvironmentNames'))

    # 3. trigger the vdrvroot enumeration path (slot 1 = virtdisk's first attempt, device 2 = VHDX)
    if (Test-Path $qout) { Remove-Item $qout -Force }
    $env:PYTHONUTF8 = '1'
    $p = Start-Process -FilePath $py -ArgumentList '-I', $qpy, '1', '2' -RedirectStandardOutput $qout -RedirectStandardError ($qout + '.err') -PassThru -WindowStyle Hidden
    if (-not $p.WaitForExit(90000)) { L "query timeout - killing"; try { $p.Kill() } catch {} }
    L ("query exit=" + $p.ExitCode)
    if (Test-Path $qout) { L "--- query stdout ---"; Get-Content $qout | ForEach-Object { L $_ } }
    if (Test-Path ($qout + '.err')) { $e = Get-Content ($qout + '.err'); if ($e) { L "--- query stderr ---"; $e | ForEach-Object { L $_ } } }
} catch {
    L ("EXCEPTION: " + $_.Exception.Message)
} finally {
    # 4. restore the original ImagePath no matter what
    try {
        Set-ItemProperty -Path $key -Name ImagePath -Value $origPath -Type ExpandString
        $after = (Get-Item $key).GetValue('ImagePath', $null, 'DoNotExpandEnvironmentNames')
        L ("ImagePath restored: " + $after + " match=" + ($after -eq $origPath))
    } catch {
        L ("RESTORE FAILED: " + $_.Exception.Message)
    }
}

L "--- sc query FsDepends ---"
(sc.exe query FsDepends 2>&1 | Out-String).Trim().Split("`n") | ForEach-Object { L $_.Trim() }
L "--- fltmc filters ---"
(fltmc.exe filters 2>&1 | Out-String).Trim().Split("`n") | ForEach-Object { L $_.Trim() }
L "--- sc query vhdmp ---"
(sc.exe query vhdmp 2>&1 | Out-String).Trim().Split("`n") | ForEach-Object { L $_.Trim() }
L "--- PnP: MsVhdHba / VHD devices ---"
Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object { $_.FriendlyName -match 'VHD|MsVhd' -or $_.InstanceId -match 'VHD' } | ForEach-Object { L ("{0} | {1} | {2} | {3}" -f $_.Status, $_.Class, $_.FriendlyName, $_.InstanceId) }

Set-Content -Path $out -Value ($lines -join "`r`n") -Encoding UTF8
