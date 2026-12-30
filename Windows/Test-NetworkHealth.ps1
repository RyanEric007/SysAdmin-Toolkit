#Requires -Version 7.2
<#
.SYNOPSIS
Inspect active adapters and optionally test name resolution and one TCP service.
.EXAMPLE
./Test-NetworkHealth.ps1 -ComputerName example.com -Port 443
#>
[CmdletBinding()]
param(
    [ValidateScript({ [Uri]::CheckHostName($_) -ne [UriHostNameType]::Unknown })]
    [string]$ComputerName,
    [ValidateRange(1,65535)][int]$Port = 443,
    [ValidateRange(1,60)][int]$TimeoutSeconds = 5
)
$ErrorActionPreference = 'Stop'
if (!$ComputerName -and $PSBoundParameters.ContainsKey('Port')) {
    throw 'Specify -ComputerName with -Port.'
}
$adapters = @(foreach ($nic in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
    if ($nic.OperationalStatus -ne 'Up' -or $nic.NetworkInterfaceType -eq 'Loopback') { continue }
    try {
        $ip = $nic.GetIPProperties()
        [pscustomobject]@{
            Name = $nic.Name
            Addresses = @($ip.UnicastAddresses | ForEach-Object { $_.Address.ToString() })
            Gateways = @($ip.GatewayAddresses | ForEach-Object { $_.Address.ToString() })
            DnsServers = @($ip.DnsAddresses | ForEach-Object { $_.ToString() })
        }
    } catch { Write-Warning "Cannot inspect $($nic.Name). $($_.Exception.Message)" }
})
$result = [ordered]@{
    Adapters = $adapters
    ComputerName = $ComputerName
    Port = if ($ComputerName) { $Port }
    Resolution = 'Skipped'
    Addresses = @()
    Tcp = 'Skipped'
    ConnectedTo = $null
    Detail = if ($adapters.Count) { 'Local inventory only' } else { 'No active non-loopback adapters reported' }
}
if ($ComputerName) {
    $limit = [TimeSpan]::FromSeconds($TimeoutSeconds)
    $literal = $null
    if ([Net.IPAddress]::TryParse($ComputerName, [ref]$literal)) {
        $addresses = @($literal)
        $result.Resolution = 'IP literal'
    } else {
        try {
            $lookup = [Net.Dns]::GetHostAddressesAsync($ComputerName)
            $addresses = @($lookup.WaitAsync($limit).GetAwaiter().GetResult())
            if (!$addresses.Count) { throw 'No addresses returned' }
            $result.Resolution = 'Resolved'
        } catch {
            $result.Resolution = 'Failed'
            $result.Detail = $_.Exception.GetBaseException().Message
            return [pscustomobject]$result
        }
    }
    $result.Addresses = @($addresses | ForEach-Object { $_.ToString() })
    $client = [Net.Sockets.TcpClient]::new()
    try {
        $connect = $client.ConnectAsync([Net.IPAddress[]]$addresses, $Port)
        $null = $connect.WaitAsync($limit).GetAwaiter().GetResult()
        $result.Tcp = 'Connected'
        $result.ConnectedTo = $client.Client.RemoteEndPoint.ToString()
        $result.Detail = 'TCP handshake completed'
    } catch {
        $result.Tcp = 'Failed'
        $result.Detail = $_.Exception.GetBaseException().Message
    } finally { $client.Dispose() }
}
[pscustomobject]$result
