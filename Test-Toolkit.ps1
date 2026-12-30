$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/Windows/FolderTools.ps1"
[void][scriptblock]::Create((Get-Content "$PSScriptRoot/Windows/Repair-OneDriveFolders.ps1" -Raw))
$temp = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
try {
    $root = Join-Path $temp OneDrive
    $src = Join-Path $root Documents
    $dst = Join-Path $temp Documents
    $plan = @(Get-FolderPlan @{Personal=$src; Desktop='custom'} $root $temp)
    if ($plan.Count -ne 1 -or $plan[0].Target -ne $dst) { throw 'Mapping error' }
    [void][IO.Directory]::CreateDirectory("$src/sub")
    Set-Content -LiteralPath "$src/sub/[1].txt" -Value original
    Copy-CheckedTree $src $dst
    if (Test-Path $dst) { throw 'Check wrote files' }
    Copy-CheckedTree $src $dst -Write
    Copy-CheckedTree $src $dst -Write
    foreach ($folder in $src,$dst) {
        if ((Get-Content -LiteralPath "$folder/sub/[1].txt") -ne 'original') { throw 'Copy failed' }
    }
    Set-Content -LiteralPath "$dst/sub/[1].txt" -Value changed
    try { Copy-CheckedTree $src $dst -Write; throw 'Missed conflict' }
    catch { if ($_.Exception.Message -notlike 'Conflict at *') { throw } }
    if ((Get-Content -LiteralPath "$dst/sub/[1].txt") -ne 'changed') { throw 'Overwrote file' }
    'Checks passed'
} finally {
    if (Test-Path $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}
