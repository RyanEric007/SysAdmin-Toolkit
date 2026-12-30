#Requires -Version 5.1
<#
.SYNOPSIS
Create per-user Windows shortcuts. Preview with -WhatIf.
#>
[CmdletBinding(SupportsShouldProcess)]
param([switch]$ListOnly)
$ErrorActionPreference = 'Stop'

# Store actions as data. Only the selected shortcut runs its action.
function Add-Entry($Group, $Name, $Target, $Arguments = '') {
    [pscustomobject]@{ Group=$Group; Name=$Name; Target=$Target; Arguments=$Arguments }
}
function Add-Action($Group, $Name, [scriptblock]$Action, [switch]$ConfirmAction) {
    $code = '$ErrorActionPreference = ''Stop''; '
    if ($ConfirmAction) {
        $code += "if ((Read-Host 'Confirm $Name by typing YES') -ne 'YES') { exit }; "
    }
    $code += $Action.ToString().Trim()
    if ($code.Contains('"')) { throw "Unexpected quote in $Name" }
    Add-Entry $Group $Name 'WindowsPowerShell\v1.0\powershell.exe' ('-NoLogo -NoProfile -NoExit -Command "' + $code + '"')
}
function Add-Report($Name, $FileName, [scriptblock]$Command) {
    $scriptText = @'
$dir = Join-Path $env:LOCALAPPDATA 'SuperTools\Reports'
[void][IO.Directory]::CreateDirectory($dir)
$file = Join-Path $dir ((Get-Date -Format yyyyMMdd-HHmmss-fff) + '-FILE_NAME')
REPORT_COMMAND
if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $file)) { throw 'Report failed' }
Invoke-Item -LiteralPath $file
'@
    $code = $scriptText.Replace('FILE_NAME',$FileName).Replace('REPORT_COMMAND',$Command.ToString().Trim()) -replace '\r?\n','; '
    Add-Action ReportsTools $Name ([scriptblock]::Create($code))
}
$entries = @(
    # Shell links avoid creating special namespace directories on synced desktops.
    Add-Entry HiddenTools 'All Tasks (God Mode)' explorer.exe 'shell:::{ED7BA470-8E54-465E-825C-99712043E01C}'
    Add-Entry HiddenTools 'Network Connections' ncpa.cpl
    Add-Entry HiddenTools 'Printers' explorer.exe 'ms-settings:printers'
    Add-Entry HiddenTools 'Firewall' firewall.cpl
    Add-Entry HiddenTools 'Recycle Bin' explorer.exe 'shell:RecycleBinFolder'
    Add-Entry HiddenTools 'Devices and Printers' control.exe '/name Microsoft.DevicesAndPrinters'

    Add-Entry AdminTools 'Server Manager' ServerManager.exe
    Add-Entry AdminTools 'Group Policy Management' gpmc.msc
    Add-Entry AdminTools 'Active Directory Users and Computers' dsa.msc
    Add-Entry AdminTools 'DNS Manager' dnsmgmt.msc
    Add-Entry AdminTools 'DHCP Manager' dhcpmgmt.msc
    Add-Entry AdminTools 'Server Configuration' SConfig.cmd

    Add-Entry SystemTools 'Event Viewer' eventvwr.msc
    Add-Entry SystemTools 'Services' services.msc
    Add-Entry SystemTools 'Task Scheduler' taskschd.msc
    Add-Entry SystemTools 'Disk Management' diskmgmt.msc
    Add-Entry SystemTools 'System Information' msinfo32.exe
    Add-Entry SystemTools 'Device Manager' devmgmt.msc

    Add-Action SpeedTweaks 'Empty Recycle Bin' { Clear-RecycleBin -Confirm }
    Add-Entry SpeedTweaks 'Temporary Files' explorer.exe 'ms-settings:storagesense'
    Add-Entry SpeedTweaks 'Power Options' powercfg.cpl
    Add-Action SpeedTweaks 'Disable Hibernation' { Start-Process -Verb RunAs -FilePath ([IO.Path]::Combine([Environment]::SystemDirectory,'powercfg.exe')) -ArgumentList '/hibernate off' } -ConfirmAction
    Add-Action SpeedTweaks 'Restart Explorer' { Get-Process explorer | Where-Object { $_.SessionId -eq (Get-Process -Id $PID).SessionId } | Stop-Process -Force; Start-Process (Join-Path $env:SystemRoot 'explorer.exe') } -ConfirmAction

    Add-Entry EvaluationTools 'Activation Settings' explorer.exe 'ms-settings:activation'
    Add-Action EvaluationTools 'License Summary' { cscript.exe //nologo ./slmgr.vbs /dli }
    Add-Action EvaluationTools 'License Details' { cscript.exe //nologo ./slmgr.vbs /dlv }
    Add-Action EvaluationTools 'Activate Windows' { Start-Process -Verb RunAs -FilePath ([IO.Path]::Combine([Environment]::SystemDirectory,'cscript.exe')) -ArgumentList '//nologo slmgr.vbs /ato' -WorkingDirectory ([Environment]::SystemDirectory) -Wait } -ConfirmAction
    Add-Action EvaluationTools 'OEM Key Status' { if ((Get-CimInstance SoftwareLicensingService).OA3xOriginalProductKey) { 'Firmware key present' } else { 'No firmware key reported' } }

    Add-Entry DebuggingTools 'Windows Memory Diagnostic' mdsched.exe
    Add-Entry DebuggingTools 'User Accounts' netplwiz.exe
    Add-Entry DebuggingTools 'Recovery Options' explorer.exe 'ms-settings:recovery'
    Add-Entry DebuggingTools 'System Preparation' 'Sysprep\Sysprep.exe'
    Add-Entry DebuggingTools 'Network Reset Settings' explorer.exe 'ms-settings:network-advancedsettings'
    Add-Action DebuggingTools 'Upgrade All WinGet Packages' { winget.exe upgrade --all --include-unknown } -ConfirmAction

    Add-Report 'Battery Report' battery.html { powercfg.exe /batteryreport /output $file }
    Add-Report 'Group Policy Report' policy.html { gpresult.exe /h $file }
    Add-Report 'System Information' system.txt { systeminfo.exe | Out-File -LiteralPath $file -Encoding utf8 }
    Add-Action ReportsTools 'Wi-Fi Networks' { netsh.exe wlan show networks mode=bssid }
    Add-Action ReportsTools 'Wi-Fi Report' { $p = Start-Process -Verb RunAs -FilePath ([IO.Path]::Combine([Environment]::SystemDirectory,'netsh.exe')) -ArgumentList 'wlan show wlanreport' -Wait -PassThru; if ($p.ExitCode -eq 0) { Invoke-Item -LiteralPath (Join-Path $env:ProgramData 'Microsoft\Windows\WlanReport\wlan-report-latest.html') } else { throw 'Report failed' } }
    Add-Entry ReportsTools 'Sysinternals Live' explorer.exe 'https://live.sysinternals.com/'
    Add-Action ReportsTools 'Installed Programs' { $dir = Join-Path $env:LOCALAPPDATA 'SuperTools\Reports'; [void][IO.Directory]::CreateDirectory($dir); $file = Join-Path $dir ((Get-Date -Format yyyyMMdd-HHmmss-fff) + '-programs.txt'); Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue | Where-Object DisplayName | Sort-Object DisplayName | Format-List DisplayName,DisplayVersion,Publisher | Out-File -LiteralPath $file -Encoding utf8; Invoke-Item -LiteralPath $file }

    Add-Entry DefenderTools 'Windows Security' explorer.exe 'windowsdefender:'
    Add-Entry DefenderTools 'Firewall Settings' explorer.exe 'windowsdefender://network'
    Add-Action DefenderTools 'Defender Status' { Get-MpComputerStatus | Select-Object AntivirusEnabled,RealTimeProtectionEnabled,AntivirusSignatureLastUpdated }
    Add-Action DefenderTools 'Firewall Status' { Get-NetFirewallProfile | Format-Table Name,Enabled }
    Add-Action DefenderTools 'Enable Firewall Profiles' { Start-Process -Verb RunAs -FilePath ([IO.Path]::Combine([Environment]::SystemDirectory,'WindowsPowerShell\v1.0\powershell.exe')) -ArgumentList '-NoProfile -NoExit -Command Set-NetFirewallProfile -Profile Domain,Private,Public -Enabled $true' } -ConfirmAction
    Add-Action DefenderTools 'Enable Defender Real-Time Monitoring' { Start-Process -Verb RunAs -FilePath ([IO.Path]::Combine([Environment]::SystemDirectory,'WindowsPowerShell\v1.0\powershell.exe')) -ArgumentList '-NoProfile -NoExit -Command Set-MpPreference -DisableRealtimeMonitoring $false' } -ConfirmAction

    Add-Action Launchers 'Admin CMD' { Start-Process -Verb RunAs -FilePath ([IO.Path]::Combine([Environment]::SystemDirectory,'cmd.exe')) -ArgumentList '/d /k title Admin CMD' }
    Add-Action Launchers 'Admin PowerShell' { Start-Process -Verb RunAs -FilePath ([IO.Path]::Combine([Environment]::SystemDirectory,'WindowsPowerShell\v1.0\powershell.exe')) -ArgumentList '-NoProfile -NoExit' }

    Add-Entry HiddenToolsPlus 'IExpress Wizard' iexpress.exe
    Add-Entry HiddenToolsPlus 'System Configuration' msconfig.exe
    Add-Entry HiddenToolsPlus 'Performance Monitor' perfmon.exe
    Add-Entry HiddenToolsPlus 'Group Policy Editor' gpedit.msc
    Add-Entry HiddenToolsPlus 'Local Security Policy' secpol.msc
    Add-Entry HiddenToolsPlus 'Certificates' certmgr.msc
    Add-Entry HiddenToolsPlus 'Computer Management' compmgmt.msc
    Add-Entry HiddenToolsPlus 'Advanced Firewall' wf.msc
    Add-Entry HiddenToolsPlus 'Optimize Drives' dfrgui.exe
    Add-Entry HiddenToolsPlus 'Backup and Restore' sdclt.exe
    Add-Entry HiddenToolsPlus 'Resultant Set of Policy' rsop.msc
)
if ($ListOnly) { return $entries }
if ($env:OS -ne 'Windows_NT') { throw 'Windows desktop required.' }
$desktop = [Environment]::GetFolderPath('DesktopDirectory')
if (!$desktop -or !(Test-Path -LiteralPath $desktop -PathType Container)) { throw 'Desktop unavailable.' }
$root = Join-Path $desktop SuperTools
$system = [Environment]::SystemDirectory
$shell = $null
$count = 0
foreach ($item in $entries) {
    $target = Join-Path $system $item.Target
    if ($item.Target -eq 'explorer.exe') { $target = Join-Path $env:SystemRoot explorer.exe }
    if (!(Test-Path -LiteralPath $target -PathType Leaf)) {
        Write-Host "Unavailable: $($item.Name)"
        continue
    }
    $folder = Join-Path $root $item.Group
    $path = Join-Path $folder ($item.Name + '.lnk')
    if (Test-Path -LiteralPath $path) { Write-Host "Keeping $path"; continue }
    if (!$PSCmdlet.ShouldProcess($path,'Create shortcut')) { continue }
    if (!$shell) { $shell = New-Object -ComObject WScript.Shell }
    [void][IO.Directory]::CreateDirectory($folder)
    $link = $shell.CreateShortcut($path)
    $link.TargetPath = $target
    $link.WorkingDirectory = $system
    $link.Arguments = $item.Arguments
    $link.Description = $item.Name
    $link.Save()
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Cannot save $path" }
    $count++
}
Write-Host "Created $count shortcuts. Location: $root"
