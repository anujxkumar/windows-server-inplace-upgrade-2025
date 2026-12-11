# Windows Server 2016 → 2025 in-place upgrade fails with 0xC1900215

> **Use this when:** Setup fails early (before the compatibility scan or file copy) on an in-place upgrade, especially with an **Evaluation** ISO.
> **Platforms:** Windows Server 2016 Standard (14393) → Windows Server 2025  ·  **Effort:** 1–3 h  ·  **Risk:** Medium (always test on a clone)

> [!NOTE]
> **In plain words:** Upgrading a Windows Server in place (keeping its apps and settings) sometimes fails right at the start with an unhelpful message, especially with the evaluation download. This guide finds out why Setup can't choose an upgrade path, fixes the install media or command, and runs a safe compatibility check before the real upgrade.
>
> **Who it helps:** Admins upgrading 2016-era servers to Windows Server 2025.  
> **What you end up with:** A successful compatibility scan and a tested plan for the upgrade night.  
> **Real-world size:** 1–3 hours. Always try it on a copy of the server first.

**At a glance**

```mermaid
flowchart LR
  A["Setup fails early"] --> B["Read setup logs<br/>Panther"]
  B --> C["Fix blockers:<br/>disk, drivers, media"]
  C --> D["Run setup again"]
  D --> E["Windows Server 2025"]
  E --> F["Post-upgrade checks"]
```

## Contents
- [Repository contents](#repository-contents)
- [1. Overview & scope](#1-overview--scope)
- [2. Review / discovery](#2-review--discovery)
- [3. Planning](#3-planning)
- [4. Deployment / configuration](#4-deployment--configuration)
- [5. Validation & testing](#5-validation--testing)
- [6. Rollback](#6-rollback)
- [7. Findings & exceptions](#7-findings--exceptions)
- [8. Lessons learned](#8-lessons-learned)
- [9. Close-out](#9-close-out)
- [References](#references)

## Repository contents
This repo started as the fix for `0xC1900215` (sections 1–9 below) and now covers the whole upgrade.

| Path | What it is |
|---|---|
| [`docs/upgrade-runbook.md`](docs/upgrade-runbook.md) | End-to-end runbook: supported paths, pre-checks, scan, upgrade night, post-checks, rollback |
| [`docs/domain-controller-upgrade.md`](docs/domain-controller-upgrade.md) | DCs: in-place vs replace (recommended), adprep, functional levels |
| [`docs/role-specific-notes.md`](docs/role-specific-notes.md) | Hyper-V, file, print, IIS, RDS, SQL Server and third-party agents |
| [`scripts/Test-UpgradeReadiness.ps1`](scripts/Test-UpgradeReadiness.ps1) | Pre-checks: version, edition, install type, disk space, pending reboot, roles, DC, BitLocker, agents |
| [`scripts/Export-ServerBaseline.ps1`](scripts/Export-ServerBaseline.ps1) | Snapshot roles, services, ports, shares, tasks, IP config, installed apps to JSON |
| [`scripts/Compare-ServerBaseline.ps1`](scripts/Compare-ServerBaseline.ps1) | Compare two baselines (before/after) and list what changed |
| [`scripts/Invoke-UpgradeCompatScan.ps1`](scripts/Invoke-UpgradeCompatScan.ps1) | Compatibility scan only, with exit-code decoding |
| [`scripts/Get-SetupLogSummary.ps1`](scripts/Get-SetupLogSummary.ps1) | Pull the useful lines out of the Panther logs and CompatData blocks |

---

## 1. Overview & scope
Find out why Setup can't choose an upgrade target, fix the media/command line, and run a **compatibility scan only** before any real upgrade. For the whole upgrade (pre-checks → scan → upgrade night → post-checks) follow [Full upgrade sequence](#full-upgrade-sequence) and [`docs/upgrade-runbook.md`](docs/upgrade-runbook.md).

---

## 2. Review / discovery

### Logs to collect
`C:\$WINDOWS.~BT\Sources\Panther\` → `setupact.log`, `setuperr.log`, `diagerr.xml`, `ActionList.xml`, `DeviceInventory.xml`

```powershell
Select-String -Path 'C:\$WINDOWS.~BT\Sources\Panther\setupact.log' -Pattern 'SkuLib|0xC1900215|EditionID|ImageIndex|EI.cfg' | Select -Last 50
```

Or let the script pull the useful lines and CompatData blocks:
```powershell
.\scripts\Get-SetupLogSummary.ps1                                  # default: C:\$WINDOWS.~BT\Sources\Panther, last 60 lines
.\scripts\Get-SetupLogSummary.ps1 -Panther 'C:\Windows\Panther' -Last 80   # after a rollback
```

### Media check
```cmd
dism /Get-WimInfo /WimFile:D:\sources\install.wim
```
Note each index: **Edition** (Standard / Datacenter / *Eval*) and **Installation type** (Server Core vs Desktop Experience).

---

## 3. Planning
| Item | Decision |
|---|---|
| Target image | Same edition family + **same install type** as the source (Desktop Experience → Desktop Experience) |
| Media | **Licensed** media (Microsoft 365 admin center / VLSC / CSP partner). Evaluation media is for evaluation |
| Key | A product key valid for the target edition. A public **KMS client setup key (GVLK)** only lets Setup pick the edition; activation needs a KMS host or a MAK/retail key |
| Safety | Clone/snapshot first; scan with `/Compat ScanOnly` before any real run |

---

## 4. Deployment / configuration

### Root cause (as found)
`setupact.log` showed **"No SkuLib Upgrade edition available"** → `0xC1900215`. The ISO's `install.wim` held four images, **three of them Evaluation editions**. With no `/PKey` and no `/ImageIndex` on the command line, Setup couldn't resolve a valid upgrade target for a licensed Standard install.

### Fix
1. Use licensed media. *(Preferred, and the only supported path.)*
2. If you're testing with a modified image in a lab:
   - Confirm the index you'll use is **Desktop Experience**: `dism /Get-WimInfo /WimFile:...\install.wim /Index:2`
   - Remove or rename `sources\ei.cfg` on the copied media (it pins Setup to the Evaluation channel)
3. Run the compatibility scan with an explicit key and index:
   ```cmd
   setup.exe /Auto Upgrade /Compat ScanOnly /PKey <TARGET_EDITION_KEY> /ImageIndex 2 /DynamicUpdate Disable /Quiet /NoReboot
   ```
   Or use [`Invoke-UpgradeCompatScan.ps1`](scripts/Invoke-UpgradeCompatScan.ps1), which also decodes the exit code:
```powershell
.\scripts\Invoke-UpgradeCompatScan.ps1 -MediaRoot D:\ -ImageIndex 2 -ProductKey <TARGET_EDITION_KEY>
```

### Full upgrade sequence
1. **Pre-checks** (version, edition, install type, disk space, pending reboot, roles, DC, BitLocker, agents):
   ```powershell
   .\scripts\Test-UpgradeReadiness.ps1 -MinFreeGB 40
   ```
   Domain controllers: replace rather than upgrade in place; see [`docs/domain-controller-upgrade.md`](docs/domain-controller-upgrade.md). Hyper-V, file, print, IIS, RDS, SQL and agents: [`docs/role-specific-notes.md`](docs/role-specific-notes.md).
2. **Baseline before** (roles, services, ports, shares, tasks, IP config, apps):
   ```powershell
   .\scripts\Export-ServerBaseline.ps1 -Path \\fileserver\it\baselines\APP01-before.json
   ```
3. **Snapshot / backup**, then the compatibility scan above. Continue only on `0xC1900210`.
4. **Upgrade** in the change window: the same `setup.exe` line without `/Compat ScanOnly` and `/NoReboot`.
5. **Baseline after** and compare:
   ```powershell
   .\scripts\Export-ServerBaseline.ps1 -Path \\fileserver\it\baselines\APP01-after.json
   .\scripts\Compare-ServerBaseline.ps1 -Before .\APP01-before.json -After .\APP01-after.json
   ```

---

## 5. Validation & testing
| Exit code | Meaning |
|---|---|
| `0xC1900210` | **No compatibility issues.** Safe to run the real upgrade on the clone |
| `0xC1900208` | Incompatible app found; check `CompatData_*.xml` |
| `0xC1900204` | Migration choice not available (edition/language/install-type mismatch) |
| `0xC1900215` | No valid upgrade edition (key / index / ei.cfg / Eval media) |

After the real upgrade: `winver`, `slmgr /dlv`, roles/features present, event logs clean, application smoke test.

---

## 6. Rollback
Within the rollback window, Setup can roll back automatically if the upgrade fails. In practice, **revert the VM snapshot / restore the backup**. Never run an unscanned upgrade on production.

---

## 7. Findings & exceptions
| # | Finding | Action |
|---|---|---|
| F1 | Evaluation ISO used against a licensed Standard install | Root cause of `0xC1900215` |
| F2 | DISM `/Set-Edition` on the offline image changed index 2 to ServerStandard, but Setup **still failed** | The command line still lacked `/PKey` + `/ImageIndex`, and `ei.cfg` still pinned the Eval channel |
| F3 | Offline-editing an Evaluation image | **Not a Microsoft-supported upgrade path.** Lab or diagnosis only |
| F4 | GVLK treated as "the license" | A GVLK only selects the edition; production needs proper licensing (KMS host key, or MAK/retail via `slmgr /ipk` + `slmgr /ato`) |

## 8. Lessons learned
1. Read `setupact.log` for **SkuLib** lines first. Edition-selection failures show up before any compatibility work starts.
2. Always pass `/PKey` and `/ImageIndex` explicitly on multi-image media.
3. Source licensed media at project kickoff, not on upgrade night.

## 9. Close-out
- [ ] Compatibility scan result and the chosen image index recorded
- [ ] Licensing record (media source, key type, activation status from `slmgr /dlv`)
- [ ] Before/after baselines and the comparison saved
- [ ] Post-upgrade checklist signed off; snapshot removed after the agreed period

---

## Symptoms and error messages this guide helps with

If you searched for one of these, you're in the right place:

- **In-place upgrade Windows Server 2016, 2019 or 2022 to 2025**: Supported paths and prechecks.
- **Windows Server setup compatibility report blocks the upgrade**: Reading the report.
- **In-place upgrade of a domain controller**: AD prep and safer alternatives.
- **Rollback plan if a Windows Server upgrade fails**: Backups and snapshots.

## References
**Microsoft Learn**
- [Install, upgrade or migrate Windows Server](https://learn.microsoft.com/windows-server/get-started/install-upgrade-migrate) · [Perform an in-place upgrade](https://learn.microsoft.com/windows-server/get-started/upgrade-in-place)
- [Upgrade and conversion options (incl. Evaluation → retail)](https://learn.microsoft.com/windows-server/get-started/upgrade-conversion-options)
- [Windows Setup command-line options](https://learn.microsoft.com/windows-hardware/manufacture/desktop/windows-setup-command-line-options)
- [Edition configuration and product ID files (EI.cfg, PID.txt)](https://learn.microsoft.com/windows-hardware/manufacture/desktop/windows-setup-edition-configuration-and-product-id-files--eicfg-and-pidtxt)
- [Take an inventory of an image with DISM](https://learn.microsoft.com/windows-hardware/manufacture/desktop/take-inventory-of-an-image-or-component-using-dism)
- [Resolve Windows upgrade errors](https://learn.microsoft.com/windows/deployment/upgrade/resolve-windows-upgrade-errors) · [Upgrade error codes](https://learn.microsoft.com/troubleshoot/windows-client/setup-upgrade-and-drivers/windows-10-upgrade-error-codes) · [Setup log files](https://learn.microsoft.com/windows/deployment/upgrade/log-files)
- [KMS client activation keys (GVLKs)](https://learn.microsoft.com/windows-server/get-started/kms-client-activation-keys) · [slmgr.vbs options](https://learn.microsoft.com/windows-server/get-started/activation-slmgr-vbs-options)
- [Upgrade domain controllers](https://learn.microsoft.com/windows-server/identity/ad-ds/deploy/upgrade-domain-controllers)
- [Windows Server release information](https://learn.microsoft.com/windows/release-health/windows-server-release-info)
