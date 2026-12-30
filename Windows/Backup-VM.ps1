#Requires -Version 7.2
<#
.SYNOPSIS
Archive one offline, self-contained VM directory with 7-Zip and test the archive.
.PARAMETER Offline
Confirms that the VM is shut down and the source will remain unchanged.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$Source,
    [Parameter(Mandatory)][string]$Destination,
    [switch]$Offline,
    [string]$SevenZip = $(if ($IsWindows) { "$env:ProgramFiles\7-Zip\7z.exe" } else { '7zz' })
)
$ErrorActionPreference = 'Stop'
function Get-PlainDirectory($Path) {
    $dir = Get-Item -LiteralPath $Path -Force
    if ($dir -isnot [IO.DirectoryInfo] -or !$dir.Parent) { throw "Expected a non-root directory at $Path" }
    for ($p = $dir; $p; $p = $p.Parent) {
        if ($p.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked path at $p" }
    }
    $dir
}
$vm = Get-PlainDirectory $Source
$out = Get-PlainDirectory $Destination
$sep = [IO.Path]::DirectorySeparatorChar
if (($out.FullName.TrimEnd($sep) + $sep).StartsWith(($vm.FullName.TrimEnd($sep) + $sep), [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Choose a destination outside the VM folder.'
}
$exe = (Get-Command -Name $SevenZip -CommandType Application | Select-Object -First 1).Source
if (!$exe) { throw '7-Zip not found' }
$files = 0
foreach ($entry in Get-ChildItem -LiteralPath $vm.FullName -Force -Recurse) {
    if ($entry.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline)) {
        throw "Linked or offline item at $entry"
    }
    if ($entry.Name -match '\.(lck|lock|vmss|sav)$') { throw "Lock or suspended state at $entry" }
    if (!$entry.PSIsContainer) { $files++ }
}
if (!$files) { throw 'Empty VM folder' }
$id = [guid]::NewGuid().ToString('N')
$final = Join-Path $out.FullName "$($vm.Name)-$(Get-Date -Format yyyyMMdd-HHmmss)-$($id.Substring(0,8)).7z"
if (!$PSCmdlet.ShouldProcess($final, "Archive and test $files files from $($vm.FullName)")) { return }
if (!$Offline) { throw 'Shut down the VM and confirm with -Offline.' }
$temp = Join-Path $out.FullName "$id.partial.7z"
Push-Location -LiteralPath $vm.Parent.FullName
try {
    & $exe a -t7z -mx=9 -m0=lzma2 -md=256m -mfb=64 -ms=on -mmt=on -spd -- $temp ".$sep$($vm.Name)" | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "Archive creation returned $LASTEXITCODE" }
    & $exe t -spd -- $temp | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "Archive test returned $LASTEXITCODE" }
    [IO.File]::Move($temp, $final, $false)
    Get-Item -LiteralPath $final
} catch {
    Write-Warning "Backup incomplete. Check for a partial archive at $temp"
    throw
} finally { Pop-Location }
