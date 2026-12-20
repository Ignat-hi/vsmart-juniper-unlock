$ErrorActionPreference = 'Continue'
$out = 'C:\Users\Ignat\Downloads\Experiment\vsmart\admin_logon_diag.txt'
$lines = New-Object System.Collections.Generic.List[string]
function L($s) { $lines.Add([string]$s); Write-Output $s }

L ("whoami: " + (whoami /groups | Select-String 'S-1-16-12288' | Out-String).Trim())
try {
    $ev = Get-WinEvent -FilterHashtable @{LogName='Security'; Id=4624; StartTime=[datetime]'2026-12-20 02:28:00'; EndTime=[datetime]'2026-12-20 02:32:00'} -ErrorAction Stop
    foreach ($e in ($ev | Sort-Object TimeCreated)) {
        $x = [xml]$e.ToXml()
        $d = @{}
        foreach ($n in $x.Event.EventData.Data) { $d[$n.Name] = $n.'#text' }
        L ("4624 {0:HH:mm:ss.fff} type={1} user={2}\{3} proc={4} ip={5} auth={6} logonid={7}" -f $e.TimeCreated, $d['LogonType'], $d['TargetDomainName'], $d['TargetUserName'], $d['ProcessName'], $d['IpAddress'], $d['AuthenticationPackageName'], $d['TargetLogonId'])
    }
} catch { L ("4624 query failed: " + $_.Exception.Message) }

# is there an LSA DefaultPassword secret configured? (Only check AutoAdminLogon-related registry)
L "=== Winlogon keys ==="
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon' | Select-Object AutoAdminLogon, DefaultUserName, DefaultDomainName, AutoLogonCount | Format-List | Out-String | ForEach-Object { L $_.Trim() }

# Who is logged on now
L "=== quser ==="
L ((quser 2>&1 | Out-String).Trim())

$cur = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
if ($cur.AutoAdminLogon -ne '1') {
    # Check whether the DefaultPassword LSA secret exists via lsass? Not accessible; skip.
    L "AutoAdminLogon disabled"
}

Set-Content -Path $out -Value ($lines -join "`r`n") -Encoding UTF8
