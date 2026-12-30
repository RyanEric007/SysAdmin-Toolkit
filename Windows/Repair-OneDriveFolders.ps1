#Requires -Version 7.2
<#
.SYNOPSIS
Preview or repair stale OneDrive paths for the current Windows user.
.PARAMETER RootName
Single former sync folder directly under the profile.
.PARAMETER Apply
Back up registry settings, copy files and update matching values.
#>
[CmdletBinding(SupportsShouldProcess,ConfirmImpact='High')]
param(
    [ValidatePattern('^OneDrive( - [^\\/:*?"<>|]+)?$')]
    [string]$RootName = 'OneDrive',
    [switch]$Apply
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/FolderTools.ps1"
if (!$IsWindows) { throw 'Run on Windows under the affected account.' }
if ($RootName -match '[.\s]$') { throw 'Invalid folder name.' }
$root = Join-Path $env:USERPROFILE $RootName
$key = 'Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
$settings = Get-Item -LiteralPath "HKCU:\$key"
$current = @{}
foreach ($name in $settings.GetValueNames()) {
    $current[$name] = $settings.GetValue($name)
}
$plan = @(Get-FolderPlan $current $root $env:USERPROFILE)
if (!$plan.Count) { Write-Host 'No matching redirected folders.'; return }
$plan | Format-List Name, Source, Target | Out-Host
if (!$Apply) { Write-Host 'Preview only. No files or settings changed.'; return }
if (!$PSCmdlet.ShouldProcess($root, 'Copy files and repair the listed registry values')) { return }
if (Get-Process -Name OneDrive -ErrorAction SilentlyContinue) { throw 'Unlink and quit OneDrive first.' }

# Check every tree before writing. Pictures already includes Screenshots.
Assert-LocalItem $root
$trees = @($plan | Sort-Object Target -Unique | Where-Object {
    $_.Relative -ne 'Pictures\Screenshots' -or 'Pictures' -notin $plan.Relative
})
foreach ($tree in $trees) {
    if ($tree.Relative -eq 'Pictures\Screenshots') {
        Assert-LocalItem (Join-Path $root Pictures)
        Assert-LocalItem (Join-Path $env:USERPROFILE Pictures) -Optional
    }
    Copy-CheckedTree $tree.Source $tree.Target
}
$backup = Join-Path $env:LOCALAPPDATA "UserShellFolders-$([guid]::NewGuid()).reg"
& "$env:SystemRoot\System32\reg.exe" export "HKCU\$key" $backup
if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $backup) -or !(Get-Item -LiteralPath $backup).Length) {
    throw 'Registry export failed. Repair stopped.'
}
Write-Host "Registry backup saved to $backup"
foreach ($tree in $trees) { Copy-CheckedTree $tree.Source $tree.Target -Write }
foreach ($entry in $plan) {
    if ($settings.GetValue($entry.Name) -ne $entry.Source) { throw 'Mapping changed during repair.' }
    New-ItemProperty -LiteralPath "HKCU:\$key" -Name $entry.Name -PropertyType ExpandString -Value ("%USERPROFILE%\" + $entry.Relative) -Force -Confirm:$false | Out-Null
    if ($settings.GetValue($entry.Name) -ne $entry.Target) { throw "Verify $($entry.Name) manually." }
}
Write-Host 'Sign out and back in, then check each folder in Explorer.'
