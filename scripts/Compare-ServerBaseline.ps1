<#
.SYNOPSIS
  Compare two baselines from Export-ServerBaseline.ps1 and list what was added, removed or changed.
.EXAMPLE
  .\Compare-ServerBaseline.ps1 -Before .\APP01-before.json -After .\APP01-after.json
#>
param([Parameter(Mandatory)] [string] $Before, [Parameter(Mandatory)] [string] $After)
$a = Get-Content $Before -Raw | ConvertFrom-Json
$b = Get-Content $After  -Raw | ConvertFrom-Json
"OS: $($a.OS.Caption) $($a.OS.BuildNumber)  ->  $($b.OS.Caption) $($b.OS.BuildNumber)"

function Compare-List($name, $x, $y) {
    Compare-Object @($x) @($y) | ForEach-Object {
        [pscustomobject]@{ Area = $name; Change = if ($_.SideIndicator -eq '<=') { 'Removed' } else { 'Added' }; Item = $_.InputObject; Detail = '' }
    }
}
$out = @()
$out += Compare-List 'Feature' $a.Features $b.Features
$out += Compare-List 'Share'   ($a.Shares | ForEach-Object { "$($_.Name)=$($_.Path)" }) ($b.Shares | ForEach-Object { "$($_.Name)=$($_.Path)" })
$out += Compare-List 'Port'    ($a.Listening | ForEach-Object { "$($_.Port)/$($_.Process)" }) ($b.Listening | ForEach-Object { "$($_.Port)/$($_.Process)" })
$out += Compare-List 'Task'    ($a.Tasks | ForEach-Object Name) ($b.Tasks | ForEach-Object Name)
$out += Compare-List 'App'     $a.Apps $b.Apps

$svcB = @{}; $b.Services | ForEach-Object { $svcB[$_.Name] = $_ }
foreach ($s in $a.Services) {
    $n = $svcB[$s.Name]
    if (-not $n) { $out += [pscustomobject]@{ Area = 'Service'; Change = 'Removed'; Item = $s.Name; Detail = '' }; continue }
    if ($s.State -ne $n.State -or $s.StartMode -ne $n.StartMode -or $s.Account -ne $n.Account) {
        $out += [pscustomobject]@{ Area = 'Service'; Change = 'Changed'; Item = $s.Name; Detail = "$($s.State)/$($s.StartMode) -> $($n.State)/$($n.StartMode)" }
    }
}
$ipA = ($a.IPConfig | ConvertTo-Json -Compress); $ipB = ($b.IPConfig | ConvertTo-Json -Compress)
if ($ipA -ne $ipB) { $out += [pscustomobject]@{ Area = 'IPConfig'; Change = 'Changed'; Item = 'Network'; Detail = 'Review IP/DNS/gateway' } }

$out | Sort-Object Area, Change, Item | Format-Table -AutoSize -Wrap
'Services that were running before and are stopped now are the first thing to look at.'
