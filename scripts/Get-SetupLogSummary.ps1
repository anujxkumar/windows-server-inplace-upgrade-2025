<#
.SYNOPSIS
  Summarise Windows Setup (Panther) logs after a failed scan or upgrade.
.EXAMPLE
  .\Get-SetupLogSummary.ps1
  .\Get-SetupLogSummary.ps1 -Panther 'C:\Windows\Panther' -Last 80
#>
param(
    [string] $Panther = 'C:\$WINDOWS.~BT\Sources\Panther',
    [int] $Last = 60
)
if (-not (Test-Path -LiteralPath $Panther)) { Write-Warning "$Panther not found. Try C:\Windows\Panther or the Rollback folder under C:\WINDOWS.~BT."; return }

'== Key lines from setupact.log'
Select-String -LiteralPath (Join-Path $Panther 'setupact.log') -Pattern 'SkuLib|0xC19|EditionID|ImageIndex|ei\.cfg|BlockMigration|Hard block|Error  ' -ErrorAction SilentlyContinue |
    Select-Object -Last $Last | ForEach-Object { $_.Line }

''
"== setuperr.log (last $Last lines)"
Get-Content -LiteralPath (Join-Path $Panther 'setuperr.log') -Tail $Last -ErrorAction SilentlyContinue

''
'== Compatibility blocks (latest CompatData_*.xml)'
Get-ChildItem -LiteralPath $Panther -Filter 'CompatData_*.xml' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1 | ForEach-Object {
    [xml]$x = Get-Content -LiteralPath $_.FullName
    $x.SelectNodes('//*[@BlockingType]') | Where-Object { $_.BlockingType -ne 'None' } | ForEach-Object {
        [pscustomobject]@{ Element = $_.LocalName; Name = $_.Name; BlockingType = $_.BlockingType; Title = $_.Title }
    } | Format-Table -AutoSize -Wrap
}
