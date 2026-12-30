# Local tests only. No external service or administrator privileges required.
$ErrorActionPreference = 'Stop'
$scriptPath = "$PSScriptRoot/Windows/Test-NetworkHealth.ps1"
$local = & $scriptPath
if ($local.Tcp -ne 'Skipped' -or $local.Resolution -ne 'Skipped' -or $local.Adapters -isnot [array]) {
    throw 'Unexpected local inventory'
}
$listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
$listener.Start()
try {
    $port = $listener.LocalEndpoint.Port
    foreach ($target in '127.0.0.1','localhost') {
        $report = & $scriptPath -ComputerName $target -Port $port
        $expected = if ($target -eq 'localhost') { 'Resolved' } else { 'IP literal' }
        if ($report.Resolution -ne $expected -or $report.Tcp -ne 'Connected') { throw $report.Detail }
        $listener.AcceptTcpClient().Dispose()
    }
} finally { $listener.Stop() }
$closed = & $scriptPath -ComputerName 127.0.0.1 -Port $port -TimeoutSeconds 2
if ($closed.Tcp -ne 'Failed' -or !$closed.Detail) { throw 'Expected closed port' }
foreach ($options in @(@{Port=80}, @{ComputerName='localhost';Port=65536}, @{ComputerName='https://localhost'})) {
    $rejected = $false
    try { & $scriptPath @options | Out-Null } catch { $rejected = $true }
    if (!$rejected) { throw 'Invalid input accepted' }
}
'Network checks passed'
