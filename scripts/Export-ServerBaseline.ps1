<#
.SYNOPSIS
  Capture a server baseline (features, services, listening ports, shares, tasks, IP config, apps) to JSON.
.EXAMPLE
  .\Export-ServerBaseline.ps1 -Path \\fileserver\it\baselines\APP01-before.json
#>
[CmdletBinding()]
param([Parameter(Mandatory)] [string] $Path)
$b = [ordered]@{
    Computer   = $env:COMPUTERNAME
    Taken      = (Get-Date).ToString('s')
    OS         = (Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber)
    Features   = @((Get-WindowsFeature | Where-Object Installed).Name | Sort-Object)
    Services   = @(Get-CimInstance Win32_Service | Sort-Object Name | ForEach-Object { [ordered]@{ Name = $_.Name; State = $_.State; StartMode = $_.StartMode; Account = $_.StartName } })
    Listening  = @(Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | ForEach-Object {
                    [pscustomobject]@{ Port = $_.LocalPort; Address = $_.LocalAddress; Process = (Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue).ProcessName } } |
                    Sort-Object Port, Process -Unique)
    Shares     = @(Get-SmbShare -Special $false -ErrorAction SilentlyContinue | ForEach-Object { [ordered]@{ Name = $_.Name; Path = $_.Path } })
    Tasks      = @(Get-ScheduledTask | Where-Object { $_.TaskPath -notlike '\Microsoft\*' } | ForEach-Object { [ordered]@{ Name = "$($_.TaskPath)$($_.TaskName)"; State = "$($_.State)"; RunAs = $_.Principal.UserId } })
    IPConfig   = @(Get-NetIPConfiguration | ForEach-Object { [ordered]@{ Interface = $_.InterfaceAlias; IPv4 = "$($_.IPv4Address.IPAddress)"; Gateway = "$($_.IPv4DefaultGateway.NextHop)"; DNS = ($_.DNSServer.ServerAddresses -join ',') } })
    Apps       = @(Get-ItemProperty 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
                    Where-Object DisplayName | ForEach-Object { "$($_.DisplayName) $($_.DisplayVersion)" } | Sort-Object -Unique)
}
$b | ConvertTo-Json -Depth 6 | Set-Content $Path -Encoding UTF8
"Baseline written to $Path"
