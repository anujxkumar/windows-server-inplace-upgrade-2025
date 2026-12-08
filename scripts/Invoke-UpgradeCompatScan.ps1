<#
.SYNOPSIS
  Run a Windows Server in-place upgrade COMPATIBILITY SCAN ONLY and decode the result.

.DESCRIPTION
  - Lists the images in install.wim so you can pick the right index (Desktop Experience vs Core).
  - Warns if sources\ei.cfg is present (pins Setup to a channel, e.g. Evaluation).
  - Runs setup.exe /Compat ScanOnly with an explicit /PKey and /ImageIndex. It never performs the upgrade.

.EXAMPLE
  .\Invoke-UpgradeCompatScan.ps1 -MediaRoot D:\ -ImageIndex 2 -ProductKey <TARGET_EDITION_KEY>
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $MediaRoot,
    [Parameter(Mandatory)] [int]    $ImageIndex,
    [Parameter(Mandatory)] [string] $ProductKey
)

$wim = Join-Path $MediaRoot 'sources\install.wim'
if (-not (Test-Path $wim)) { $wim = Join-Path $MediaRoot 'sources\install.esd' }

Write-Host "`n== Images in $wim ==" -ForegroundColor Cyan
Get-WindowsImage -ImagePath $wim | Select-Object ImageIndex, ImageName | Format-Table -AutoSize
$img = Get-WindowsImage -ImagePath $wim -Index $ImageIndex
Write-Host ("Selected index {0}: {1} | InstallationType: {2}" -f $ImageIndex, $img.ImageName, $img.InstallationType)

$current = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').InstallationType
if ($img.InstallationType -ne $current) {
    Write-Warning "Install type mismatch: current '$current' vs image '$($img.InstallationType)'. Upgrade will be blocked."
}
if ($img.ImageName -match 'Eval') {
    Write-Warning "Selected image is an EVALUATION edition. Use licensed media for production."
}
if (Test-Path (Join-Path $MediaRoot 'sources\ei.cfg')) {
    Write-Warning "sources\ei.cfg present: it can pin Setup to the wrong channel (copy the media and remove it for lab testing)."
}

$setup = Join-Path $MediaRoot 'setup.exe'
$setupArgs  = "/Auto Upgrade /Compat ScanOnly /PKey $ProductKey /ImageIndex $ImageIndex /DynamicUpdate Disable /Quiet /NoReboot"
Write-Host "`nRunning: setup.exe $setupArgs" -ForegroundColor Cyan
$p = Start-Process -FilePath $setup -ArgumentList $setupArgs -Wait -PassThru
$code = '0x{0:X8}' -f $p.ExitCode

$meaning = @{
    '0xC1900210' = 'PASS - no compatibility issues found'
    '0xC1900208' = 'Incompatible app found - see Panther\CompatData_*.xml'
    '0xC1900204' = 'Migration choice not available (edition / language / install type)'
    '0xC1900215' = 'No valid upgrade edition (key / image index / ei.cfg / Eval media)'
    '0xC1900200' = 'System does not meet minimum requirements'
}
$text = if ($meaning.ContainsKey($code)) { $meaning[$code] } else { 'See setupact.log / setuperr.log' }
Write-Host "`nExit code: $code  ->  $text"
Write-Host 'Logs: C:\$WINDOWS.~BT\Sources\Panther\'
