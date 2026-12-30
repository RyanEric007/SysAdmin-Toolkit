#Requires -Version 7.2
<#
.SYNOPSIS
Read a local Windows hardware and OS snapshot.
.PARAMETER IncludeSoftware
Include visible uninstall entries for this user and the computer.
.EXAMPLE
$report = .\Windows\Get-SystemInventory.ps1 -IncludeSoftware
$report.Software | Format-Table
#>
[CmdletBinding()]
param([switch]$IncludeSoftware)
$ErrorActionPreference = 'Stop'
if (!$IsWindows -or ![Environment]::Is64BitProcess) {
    throw 'Use 64-bit PowerShell 7.2 or newer on Windows.'
}
. "$PSScriptRoot/InventoryTools.ps1"
Get-InventoryReport -IncludeSoftware:$IncludeSoftware
