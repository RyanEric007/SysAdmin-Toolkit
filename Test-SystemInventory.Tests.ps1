# Offline fixtures shadow the Windows providers only inside this test script.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/Windows/InventoryTools.ps1"
[void][scriptblock]::Create((Get-Content "$PSScriptRoot/Windows/Get-SystemInventory.ps1" -Raw))
$script:reads = 0
$script:fail = $false
function Get-CimInstance($ClassName) {
    switch ($ClassName) {
        Win32_ComputerSystem { [pscustomobject]@{Model='Lab';TotalPhysicalMemory=16GB;UserName='PRIVATE'} }
        Win32_OperatingSystem { [pscustomobject]@{Caption='Windows';SerialNumber='PRIVATE'} }
        Win32_Processor { [pscustomobject]@{Name='CPU';NumberOfCores=8} }
        Win32_VideoController {
            if ($script:fail) { throw 'PRIVATE' }
            [pscustomobject]@{Name='GPU'}
        }
        Win32_LogicalDisk {
            [pscustomobject]@{DriveType=3;DeviceID='C:';Size=100GB;FreeSpace=25GB}
            [pscustomobject]@{DriveType=3;DeviceID='D:';Size=0}
            [pscustomobject]@{DriveType=4;DeviceID='Z:'}
        }
    }
}
function Get-ItemProperty($Path) {
    $script:reads++
    if ($Path -like 'HKCU:*') { throw 'PRIVATE' }
    if ($Path -like '*WOW6432Node*') { return }
    1..2 | ForEach-Object { [pscustomobject]@{DisplayName='Demo';DisplayVersion='1';InstallLocation='PRIVATE'} }
    [pscustomobject]@{DisplayName='Hidden';SystemComponent=1}
}
$r = Get-InventoryReport
if ($script:reads -or $r.Software.Count -or $r.Issues.Count -or $r.MemoryGiB -ne 16) { throw 'Default report' }
if ($r.Volumes.Count -ne 2 -or $r.Volumes[0].FreePercent -ne 25 -or $null -ne $r.Volumes[1].FreePercent) { throw 'Storage' }
$script:fail = $true
$r = Get-InventoryReport -IncludeSoftware
if ($script:reads -ne 3 -or $r.Software.Count -ne 1 -or $r.Software[0].Name -ne 'Demo') { throw 'Software filtering' }
if ($r.Issues.Count -ne 2 -or $r.Graphics.Count -or $r.Model -ne 'Lab') { throw 'Partial report' }
if (($r | ConvertTo-Json -Depth 6) -match 'PRIVATE') { throw 'Unexpected private field' }
'Inventory checks passed'
