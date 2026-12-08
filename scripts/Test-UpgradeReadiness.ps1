<#
.SYNOPSIS
  Pre-checks before an in-place upgrade to Windows Server 2025. Read-only. Run as administrator.
.EXAMPLE
  .\Test-UpgradeReadiness.ps1 -MinFreeGB 40
#>
[CmdletBinding()]
param([int] $MinFreeGB = 40)
$res = [System.Collections.Generic.List[object]]::new()
function R($check, $status, $value, $note = '') { $res.Add([pscustomobject]@{ Check = $check; Status = $status; Value = $value; Note = $note }) }

$cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$build = [int]$cv.CurrentBuildNumber
$supported = $build -in 9600, 14393, 17763, 20348
R 'Source OS' ($(if ($supported) { 'PASS' } else { 'CHECK' })) "$($cv.ProductName) build $build" 'Direct upgrade sources: 2012 R2 (9600), 2016 (14393), 2019 (17763), 2022 (20348)'
R 'Edition' 'INFO' $cv.EditionID 'Target edition must be the same or higher'
R 'Install type' 'INFO' $cv.InstallationType 'Pick a 2025 image with the same install type'
R 'Language' 'INFO' (Get-Culture).Name 'Media language must match the system UI language'
if ($cv.EditionID -match 'Eval') { R 'Evaluation' 'FAIL' $cv.EditionID 'Convert to a licensed edition first (DISM /Set-Edition)' }

$free = [math]::Round((Get-PSDrive C).Free / 1GB, 1)
R 'Free space C:' ($(if ($free -ge $MinFreeGB) { 'PASS' } else { 'FAIL' })) "$free GB" "Want at least $MinFreeGB GB"

$pending = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
           (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') -or
           [bool](Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name PendingFileRenameOperations -ErrorAction SilentlyContinue)
R 'Pending reboot' ($(if ($pending) { 'FAIL' } else { 'PASS' })) $pending 'Reboot and re-run'

$lastCu = Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 1
R 'Last update' 'INFO' "$($lastCu.HotFixID) $($lastCu.InstalledOn)" 'Patch the source to the latest CU first'

$roles = (Get-WindowsFeature | Where-Object { $_.Installed -and $_.FeatureType -eq 'Role' }).Name -join ', '
R 'Roles' 'INFO' $roles 'See docs/role-specific-notes.md'

$cs = Get-CimInstance Win32_ComputerSystem
if ($cs.DomainRole -ge 4) { R 'Domain controller' 'CHECK' $env:COMPUTERNAME 'Prefer replace over in-place; adprep first; SYSVOL on DFSR' }
if (Get-Command dfsrmig -ErrorAction SilentlyContinue) { R 'SYSVOL replication' 'INFO' ((dfsrmig /getglobalstate) -join ' ') '' }

$bl = Get-BitLockerVolume -MountPoint C: -ErrorAction SilentlyContinue
if ($bl -and $bl.ProtectionStatus -eq 'On') { R 'BitLocker' 'CHECK' 'On' 'Suspend-BitLocker -MountPoint C: -RebootCount 3 before Setup' }

$apps = Get-ItemProperty 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
    Where-Object { $_.DisplayName -and $_.Publisher -notmatch 'Microsoft' } | Select-Object -ExpandProperty DisplayName -Unique
R 'Third-party software' 'INFO' (($apps | Sort-Object) -join '; ') 'Confirm 2025 support with each vendor'

R 'Platform' 'INFO' $cs.Model 'If virtual: checkpoint before; if physical: check firmware/driver support'

$res | Format-Table -AutoSize -Wrap
