# SysAdmin Toolkit

Seven tools for Windows troubleshooting, recovery and offline VM backups. Start in the repository root with 64-bit PowerShell 7.2 or later. The SuperTools launcher invokes Windows PowerShell 5.1.

[SuperTools](#supertools) · [Windows tests](#windows-test-results) · [Firewall](#audit-windows-firewall) · [Health](#check-system-health) · [VM backup](#back-up-an-offline-vm) · [Inventory](#get-a-system-inventory) · [Network](#check-network-health) · [Folder repair](#repair-folders-after-onedrive-removal)

## SuperTools

[SuperTools.bat](Windows/SuperTools.bat) starts [Install-SuperTools.ps1](Windows/Install-SuperTools.ps1) using Windows PowerShell 5.1. Keep both files together. Setup creates shortcuts under the current user's Desktop in **SuperTools**, including redirected desktops. It does not run the shortcuts or request elevation.

```powershell
# Preview from the repository root. No shortcuts are written.
.\Windows\SuperTools.bat /preview

# Install after reviewing the preview
.\Windows\SuperTools.bat
```

The catalog includes 60 entries across ten categories. Missing console targets such as RSAT tools are skipped. Some actions require optional Windows components, WinGet, supported hardware or administrator access when opened. Existing shortcuts are preserved. If you have an older SuperTools folder, move it aside before setup so old scripts stay separate.

- **SystemTools, AdminTools, HiddenTools and HiddenToolsPlus** provide access to management consoles, settings and shell folders.
- **DebuggingTools, SpeedTweaks and EvaluationTools** include diagnostics, package upgrades, power settings and activation. Review prompts carefully. Save work before restarting Explorer.
- **ReportsTools** saves timestamped reports under `%LOCALAPPDATA%\SuperTools\Reports`. Windows generates its Wi-Fi report under ProgramData. Reports can contain device, user and network details. Keep them private.
- **DefenderTools and Launchers** include status checks, protection controls and elevated terminals. Approve UAC only for actions you intended to start.

Setup preserves existing files. To uninstall, remove only the shortcuts it created. Removing a shortcut does not reverse any actions you ran.

The catalog test checks names, targets and command syntax without launching actions. Windows shortcut creation and interactive behavior still need live testing. For a smoke test, preview, install, open System Information, then run setup again and check that existing links are kept.

## Windows test results

On December 30, 2026, the four original test scripts passed on Windows 11 Pro 25H2 (x64), PowerShell 7.6.11 and 7-Zip 26.06. Install 7-Zip before running the full suite. The backup test looks for `C:\Program Files\7-Zip\7z.exe` by default.

| Tool | Coverage |
| --- | --- |
| Inventory, network, firewall and health | Ran on a live Windows PC. Automated checks also used sample Windows data and local loopback connections. |
| VM backup | Archived and extracted two temporary sample files and compared their hashes. A full VM boot after restoration remains untested. |
| OneDrive repair | Preview ran against live folder mappings. Automated tests used temporary files. Registry writes and rollback remain untested. |

Run all test scripts from the repository root. This reports each result and throws at the end if any script failed.

```powershell
$failed = @()
foreach ($test in Get-ChildItem -File -Filter 'Test*.ps1') {
    try {
        & $test.FullName
        Write-Host "PASS $($test.Name)"
    } catch {
        $failed += $test.Name
        Write-Warning "$($test.Name) failed. $_"
    }
}
if ($failed.Count) { throw "Failed tests: $($failed -join ', ')" }
```

## Audit Windows Firewall

[Get-FirewallAudit.ps1](Windows/Get-FirewallAudit.ps1) reads firewall profiles and enabled inbound allow rules from ActiveStore. It requires the Windows NetSecurity module. No policy changes are made.

```powershell
$audit = .\Windows\Get-FirewallAudit.ps1
$audit.Profiles | Format-Table
$audit.Rules | Where-Object AnyRemoteAddress |
    Format-Table Name, Profile, Protocol, LocalPort, Program, Service
$audit.Issues
```

AnyRemoteAddress flags a literal Any remote address filter. Check the profile, program, service and local binding before drawing conclusions. The report does not evaluate every filter, blocking rule, listener or upstream firewall. It cannot establish internet reachability. Review Issues for incomplete filter data.

## Check system health

[Get-SystemHealth.ps1](Windows/Get-SystemHealth.ps1) reports free physical memory, CPU utilization, free space on fixed volumes and the number of critical System log events.

```powershell
$checks = .\Windows\Get-SystemHealth.ps1 -MinFreePercent 15 -HighCpuPercent 90 -Hours 24
$checks | Format-Table -AutoSize
$checks | Where-Object Status -ne 'OK'
```

Review means free memory or disk space fell below the minimum, CPU reached the threshold, or at least one critical event occurred. Unknown means the measurement was unavailable. Repeat high CPU readings before investigating sustained load. Check Event Viewer for timestamps and event details.

## Back up an offline VM

[Backup-VM.ps1](Windows/Backup-VM.ps1) archives a single self-contained VM directory. Install 7-Zip in its default location or specify the executable with `-SevenZip`. Use an existing destination outside the source. Maximum LZMA2 compression uses a 256 MiB dictionary and can require substantial RAM and time.

1. Shut down the guest completely, close the hypervisor and verify all disks and snapshot dependencies are inside the VM folder. External disks and linked clone parents are excluded.
2. Preview the paths. Keep the source unchanged throughout the backup. The offline switch is your confirmation. Lock detection alone cannot verify shutdown.

```powershell
$vm = @{
    Source = 'C:\Media\Virtual Machines\UbuntuSvr'
    Destination = 'D:\VM Archives'
}
.\Windows\Backup-VM.ps1 @vm -WhatIf
$archive = .\Windows\Backup-VM.ps1 @vm -Offline
$archive.FullName
```

The script rejects links, offline entries and common lock or suspend files. It preserves the source, tests the temporary archive with 7-Zip and assigns a unique final name only after success. Check for leftover partial archives after failure. Archives are unencrypted. Store them on protected storage.

3. Extract into a new empty directory. Check the restored files and boot a separate copy with networking disconnected before relying on it. The archive test alone cannot verify bootability.

```powershell
& "$env:ProgramFiles\7-Zip\7z.exe" x $archive.FullName '-oD:\RestoreTest'
```

### Test firewall, system health and VM backup

Run `pwsh -NoProfile -File ./Test-AdminTools.Tests.ps1`. This uses simulated Windows firewall and health data and a real 7-Zip round trip with temporary sample files. On a Windows test machine, compare the live reports with Windows Defender Firewall, Task Manager and Event Viewer.

## Get a system inventory

Use [Get-SystemInventory.ps1](Windows/Get-SystemInventory.ps1) to capture a PC's configuration before troubleshooting or upgrading it. Keep [InventoryTools.ps1](Windows/InventoryTools.ps1) beside the script. Run from the repository root in 64-bit PowerShell 7.2 or later on Windows.

```powershell
$pc = .\Windows\Get-SystemInventory.ps1
$pc | Format-List Manufacturer, Model, OS, Version, Build, Architecture, LastBoot, MemoryGiB
$pc.Processors | Format-Table
$pc.Graphics | Format-Table
$pc.Volumes | Sort-Object FreePercent | Format-Table
$pc.Issues
```

Volumes are local fixed drives. Capacity and free space use GiB. A blank percentage means the capacity or free space was unavailable. Check Issues before relying on a partial report.

### Optional software inventory and export

```powershell
$pc = .\Windows\Get-SystemInventory.ps1 -IncludeSoftware
$pc.Software | Format-Table Name, Version, Publisher, Scope
$pc.Issues

# Save outside the repository without replacing an existing report
$pc | ConvertTo-Json -Depth 6 | Out-File "$HOME/system-inventory.json" -NoClobber
```

Software comes from the machine, 32-bit machine and current-user uninstall registry entries. Portable apps, Store apps and installations for other users may be missing. The script omits usernames, serial numbers and installation paths from its selected fields. Review software names and versions before sharing a report.

Run `pwsh -NoProfile -File ./Test-SystemInventory.Tests.ps1` for offline tests using simulated CIM and registry responses.

## Check network health

[Test-NetworkHealth.ps1](Windows/Test-NetworkHealth.ps1) lists active non-loopback adapters, IP addresses, gateways and DNS servers. Run from the repository root in PowerShell 7.2 or newer. The default command stays local and makes no configuration changes.

```powershell
(.\Windows\Test-NetworkHealth.ps1).Adapters | Format-List

# Check one service you expect to be available
.\Windows\Test-NetworkHealth.ps1 -ComputerName example.com -Port 443 -TimeoutSeconds 5
```

With a hostname, the script uses the system resolver and then attempts a TCP connection. An IP address skips name resolution. Port 443 is the default. The timeout applies separately to resolution and connection.

| Result | What to check next |
| --- | --- |
| Resolution failed | Check spelling, configured DNS servers and whether the name requires a VPN. TCP was skipped. |
| TCP failed | Read Detail. Verify the service is listening on the expected port and check routing and firewall rules. |
| TCP connected | ConnectedTo shows the endpoint. Check TLS or the application separately if the service still fails. |

The report is a PowerShell object. Check its Tcp property in automation. Connection failures are reported as data. Review addresses before sharing output.

Run `pwsh -NoProfile -File ./Test-NetworkHealth.Tests.ps1` for local inventory, loopback, closed-port and input validation tests.

## Repair folders after OneDrive removal

OneDrive is gone, but saving to Documents still sends files to the old sync folder. [Repair-OneDriveFolders.ps1](Windows/Repair-OneDriveFolders.ps1) lists the affected paths and can copy local files back before updating the current user's folder settings.

**Experimental.** Test in a disposable Windows profile first. The file tests do not exercise the Windows registry.

### Preview

Keep both files in [Windows](Windows/) together. Open PowerShell 7.2 or later as the affected user, from the repository root.

```powershell
.\Windows\Repair-OneDriveFolders.ps1
```

For a former work account, specify its exact folder name under your profile. Only migrate work data with permission.

```powershell
.\Windows\Repair-OneDriveFolders.ps1 -RootName 'OneDrive - Example'
```

The preview reads registry mappings only. It lists exact matches for Desktop, Documents, Pictures, Screenshots, Downloads, Music and Videos. Custom paths, missing values and other accounts are left alone. An empty plan does not mean all files were recovered.

### Apply

1. Back up files independently. Download cloud-only files before unlinking OneDrive. Verify the files open offline.
2. Unlink and quit OneDrive. Close applications using these folders. Check free space for a second copy. Skip managed profiles where policy controls redirection.
3. Review the preview. Use the same root name when applying. The following example uses the personal folder.

```powershell
.\Windows\Repair-OneDriveFolders.ps1 -Apply
```

After confirmation the script checks for conflicts, exports User Shell Folders to a unique .reg file in `$env:LOCALAPPDATA`, copies missing files and compares SHA-256 hashes. It retains originals and skips identical files. Missing sources, differing files, offline items and reparse points stop the repair. Even downloaded OneDrive files can retain reparse points. Review these manually.

Sign out and back in. Open each repaired folder in Explorer, check its location and save a test file. Repeat the preview. Keep originals until you verify the result.

### Recovery

The operation is not atomic. A failure can leave partial copies or some updated mappings. Preserve both trees and compare any conflicting files before retrying. To restore settings, review the printed backup path and import that specific export as the same user, then sign out and back in.

```powershell
reg.exe import "C:\path\to\your-backup.reg"
```

Importing restores values across the exported key and can undo later folder changes. It does not remove copied files or restore missing data.

### Tests

Run `pwsh -NoProfile -File ./Test-Toolkit.ps1` to check syntax, mapping selection, read-only preflight, nested file copies, repeat runs and conflict handling in temporary storage.

For a Windows integration test, use a VM snapshot and a disposable account with Documents redirected to a local OneDrive folder. Check that preview and declined confirmation leave settings unchanged. Introduce a conflicting file and confirm the repair stops before registry writes. Resolve it, apply, verify both copies and the new Documents location after signing in again, then test recovery using the export.
