#Requires -Version 7.2
<#
.SYNOPSIS
Check memory, CPU, fixed volumes and recent critical System events.
#>
[CmdletBinding()]
param(
    [ValidateRange(1,99)][int]$MinFreePercent = 15,
    [ValidateRange(1,100)][int]$HighCpuPercent = 90,
    [ValidateRange(1,720)][int]$Hours = 24
)
$ErrorActionPreference = 'Stop'
$checks = [Collections.Generic.List[object]]::new()
function Add-Check($Name, $Value, $Status, $Detail) {
    $checks.Add([pscustomobject]@{Check=$Name; Value=$Value; Status=$Status; Detail=$Detail})
}
function Add-FreeCheck($Name, $Free, $Total) {
    if ($null -eq $Free -or $Total -le 0 -or $Free -lt 0 -or $Free -gt $Total) {
        Add-Check $Name $null Unknown 'Missing or invalid capacity'
        return
    }
    $pct = 100.0 * $Free / $Total
    $state = if ($pct -lt $MinFreePercent) { 'Review' } else { 'OK' }
    Add-Check $Name ([math]::Round($pct,2)) $state "Free percent. Minimum $MinFreePercent"
}
try {
    $os = Get-CimInstance -ClassName Win32_OperatingSystem
    Add-FreeCheck 'Memory' $os.FreePhysicalMemory $os.TotalVisibleMemorySize
} catch { Add-Check Memory $null Unknown $_.Exception.Message }
try {
    $cpu = Get-CimInstance -ClassName Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'"
    $load = $cpu.PercentProcessorTime
    if ($null -eq $load) { throw 'Counter unavailable' }
    $state = if ($load -ge $HighCpuPercent) { 'Review' } else { 'OK' }
    Add-Check CPU $load $state "Busy percent. Review at $HighCpuPercent"
} catch { Add-Check CPU $null Unknown $_.Exception.Message }
try {
    $disks = @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3')
    if (!$disks.Count) { throw 'No fixed volumes returned' }
    foreach ($d in $disks) { Add-FreeCheck $d.DeviceID $d.FreeSpace $d.Size }
} catch { Add-Check Storage $null Unknown $_.Exception.Message }
try {
    $query = @{LogName='System'; Level=1; StartTime=(Get-Date).AddHours(-$Hours)}
    $events = @(Get-WinEvent -FilterHashtable $query -ErrorAction Stop)
    $state = if ($events.Count) { 'Review' } else { 'OK' }
    Add-Check CriticalEvents $events.Count $state "System log, last $Hours hours"
} catch {
    if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') {
        Add-Check CriticalEvents 0 OK "System log, last $Hours hours"
    } else { Add-Check CriticalEvents $null Unknown $_.Exception.Message }
}
$checks.ToArray()
