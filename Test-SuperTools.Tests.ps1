# Parse the catalog without creating links or invoking their targets.
$ErrorActionPreference = 'Stop'
$items = @(& "$PSScriptRoot/Windows/Install-SuperTools.ps1" -ListOnly)
if (($items.Group | Sort-Object -Unique).Count -ne 10) { throw 'Missing category' }
$seen = @{}
foreach ($item in $items) {
    $key = "$($item.Group)/$($item.Name)"
    if ($seen.ContainsKey($key) -or !$item.Target) { throw "Invalid entry $key" }
    $seen[$key] = $item.Target
    if ($item.Arguments -match '^-NoLogo -NoProfile -NoExit -Command "(.+)"$') {
        [void][scriptblock]::Create($Matches[1])
    } elseif ($item.Target -like '*powershell.exe') { throw "Invalid command $key" }
}
if ($seen['SystemTools/Disk Management'] -ne 'diskmgmt.msc' -or
    $seen['DebuggingTools/Windows Memory Diagnostic'] -ne 'mdsched.exe') { throw 'Wrong Windows utility' }
"Checked $($items.Count) shortcut definitions"
