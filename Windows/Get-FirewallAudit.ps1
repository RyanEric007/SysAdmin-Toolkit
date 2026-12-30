#Requires -Version 7.2
<#
.SYNOPSIS
Report active Windows firewall policy and enabled inbound allow rules.
.EXAMPLE
(./Get-FirewallAudit.ps1).Rules | Where-Object AnyRemoteAddress
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$profiles = @(Get-NetFirewallProfile -PolicyStore ActiveStore |
    Select-Object Name, Enabled, DefaultInboundAction, DefaultOutboundAction)
$issues = [Collections.Generic.List[string]]::new()
$rules = @(foreach ($rule in Get-NetFirewallRule -PolicyStore ActiveStore -Enabled True -Direction Inbound -Action Allow) {
    $port = $address = $app = $service = $null
    try {
        $port = $rule | Get-NetFirewallPortFilter
        $address = $rule | Get-NetFirewallAddressFilter
        $app = $rule | Get-NetFirewallApplicationFilter
        $service = $rule | Get-NetFirewallServiceFilter
        if (!$address -or !$port -or !$app -or !$service) { throw 'Missing filter' }
    } catch {
        $issues.Add("Incomplete filters for $($rule.Name). $($_.Exception.Message)")
    }
    [pscustomobject]@{
        Name = $rule.DisplayName
        RuleId = $rule.Name
        Profile = [string]$rule.Profile
        Protocol = $port.Protocol -join ','
        LocalPort = $port.LocalPort -join ','
        LocalAddress = $address.LocalAddress -join ','
        RemoteAddress = $address.RemoteAddress -join ','
        Program = $app.Program
        Service = $service.Service
        AnyRemoteAddress = if ($address.RemoteAddress) { 'Any' -in $address.RemoteAddress }
    }
})
[pscustomobject]@{
    Profiles = $profiles
    Rules = $rules
    Issues = $issues.ToArray()
}
