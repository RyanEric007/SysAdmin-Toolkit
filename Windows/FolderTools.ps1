function Get-FolderPlan($Current, $Root, $ProfilePath) {
    $folders = [ordered]@{
        Desktop = 'Desktop'
        Personal = 'Documents'
        'My Pictures' = 'Pictures'
        'My Music' = 'Music'
        'My Video' = 'Videos'
        '{374DE290-123F-4565-9164-39C4925E467B}' = 'Downloads'
        '{0DDD015D-B06C-45D5-8C4C-F59713854639}' = 'Pictures'
        '{F42EE2D3-909F-4907-8871-4C22FC0BF756}' = 'Documents'
        '{B7BEDE81-DF94-4682-A7D8-57A52620B86F}' = 'Pictures\Screenshots'
    }
    foreach ($name in $folders.Keys) {
        $relative = $folders[$name]
        $source = Join-Path $Root $relative
        if ($Current[$name] -eq $source) {
            [pscustomobject]@{
                Name = $name
                Relative = $relative
                Source = $source
                Target = Join-Path $ProfilePath $relative
            }
        }
    }
}

function Assert-LocalItem($Path, [switch]$Optional) {
    if ($Optional -and !(Test-Path -LiteralPath $Path)) { return }
    $item = Get-Item -LiteralPath $Path -Force
    if ($item.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline)) {
        throw "Link, placeholder or offline item requires manual review at $Path"
    }
}

function Copy-CheckedTree($Source, $Target, [switch]$Write) {
    Assert-LocalItem $Source
    Assert-LocalItem $Target -Optional
    if (!(Test-Path -LiteralPath $Source -PathType Container) -or [IO.File]::Exists($Target)) {
        throw "Expected folders at $Source and $Target"
    }
    if ($Write) { [void][IO.Directory]::CreateDirectory($Target) }
    foreach ($item in Get-ChildItem -LiteralPath $Source -Force) {
        $from = $item.FullName
        $to = Join-Path $Target $item.Name
        Assert-LocalItem $from
        if ($item.PSIsContainer) {
            Copy-CheckedTree $from $to -Write:$Write
            continue
        }
        if (Test-Path -LiteralPath $to) {
            Assert-LocalItem $to
            if ([IO.Directory]::Exists($to) -or (Get-FileHash -LiteralPath $from).Hash -ne (Get-FileHash -LiteralPath $to).Hash) {
                throw "Conflict at $to. Compare both copies manually."
            }
        } elseif ($Write) {
            [IO.File]::Copy($from, $to, $false)
            if ((Get-FileHash -LiteralPath $from).Hash -ne (Get-FileHash -LiteralPath $to).Hash) {
                throw "Copy verification failed at $to"
            }
        }
    }
}
