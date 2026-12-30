# Offline Windows fixtures and a real 7-Zip round trip with disposable files.
[CmdletBinding()]
param([string]$SevenZip = $(if ($IsWindows) { "$env:ProgramFiles\7-Zip\7z.exe" } else { '7zz' }))
$ErrorActionPreference = 'Stop'
$tools = "$PSScriptRoot/Windows"
function Get-NetFirewallProfile($PolicyStore) { [pscustomobject]@{Name='Private'; Enabled=$true} }
function Get-NetFirewallRule($PolicyStore,$Enabled,$Direction,$Action) {
    if ($PolicyStore -ne 'ActiveStore' -or $Enabled -ne 'True' -or $Direction -ne 'Inbound' -or $Action -ne 'Allow') { throw 'Wrong scope' }
    foreach ($name in 'Wide','Limited','Missing') { [pscustomobject]@{Name=$name;DisplayName=$name} }
}
function Get-NetFirewallPortFilter { process { @{Protocol='TCP';LocalPort=443} } }
function Get-NetFirewallAddressFilter {
    process {
        if ($_.Name -eq 'Missing') { throw 'Unavailable' }
        if ($_.Name -eq 'Wide') { @{RemoteAddress='Any'} } else { @{RemoteAddress='LocalSubnet'} }
    }
}
function Get-NetFirewallApplicationFilter { process { @{Program='Any'} } }
function Get-NetFirewallServiceFilter { process { @{Service='Any'} } }
$a = & "$tools/Get-FirewallAudit.ps1"
if ($a.Profiles.Count -ne 1 -or $a.Rules.Count -ne 3 -or !$a.Rules[0].AnyRemoteAddress -or $a.Rules[1].AnyRemoteAddress -or $a.Issues.Count -ne 1) { throw 'Firewall audit' }

function Get-CimInstance($ClassName,$Filter) {
    switch ($ClassName) {
        Win32_OperatingSystem { @{FreePhysicalMemory=15; TotalVisibleMemorySize=100} }
        Win32_LogicalDisk { @{DeviceID='C:';Size=100;FreeSpace=10} }
        default { throw 'Counter unavailable' }
    }
}
function Get-WinEvent($FilterHashtable) { 1; 2 }
$checks = & "$tools/Get-SystemHealth.ps1"
if (($checks.Status -join ',') -ne 'OK,Unknown,Review,Review' -or $checks[-1].Value -ne 2) { throw 'Health checks' }

$testRoot = if ($IsMacOS) { "/private/tmp" } else { [IO.Path]::GetTempPath() }
$base = Join-Path $testRoot ([guid]::NewGuid().ToString())
$src = Join-Path $base 'Test VM'
$dest = Join-Path $base archives
$restore = Join-Path $base restore
$backup = "$tools/Backup-VM.ps1"
try {
    [void][IO.Directory]::CreateDirectory("$src/sub")
    [void][IO.Directory]::CreateDirectory($dest)
    Set-Content -LiteralPath "$src/sub/test.vmdk" -Value 'fixture'
    Set-Content -LiteralPath "$src/test.vmx" -Value 'configuration'
    $opts = @{Source=$src;Destination=$dest;SevenZip=$SevenZip}
    & $backup @opts -WhatIf
    try { & $backup @opts; throw 'Missing offline check' } catch { if ($_ -notlike '*Shut down*') { throw } }
    try { & $backup -Source $src -Destination "$src/sub" -Offline; throw 'Nested output' } catch { if ($_ -notlike '*outside*') { throw } }
    Set-Content -LiteralPath "$src/test.lck" -Value locked
    try { & $backup @opts -Offline; throw 'Ignored lock' } catch { if ($_ -notlike '*suspended*') { throw } }
    Remove-Item -LiteralPath "$src/test.lck"
    if (Get-ChildItem -LiteralPath $dest) { throw 'Unexpected archive' }
    $archive = & $backup @opts -Offline
    & $SevenZip x "-o$restore" -- $archive.FullName | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'Extraction failed' }
    foreach ($file in 'test.vmx','sub/test.vmdk') {
        if ((Get-FileHash -LiteralPath "$src/$file").Hash -ne (Get-FileHash -LiteralPath "$restore/Test VM/$file").Hash) { throw 'Restore mismatch' }
    }
    'Admin checks passed'
} finally {
    if (Test-Path -LiteralPath $base) { Remove-Item -LiteralPath $base -Recurse -Force }
}
