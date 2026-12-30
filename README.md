# SysAdmin Toolkit

PowerShell tools for diagnosing network connections and recovering Windows profile folders.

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
