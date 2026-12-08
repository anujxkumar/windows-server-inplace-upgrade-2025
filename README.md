# Windows Server 2016 → 2025 in-place upgrade fails with 0xC1900215

> **Use this when:** Setup fails early (before the compatibility scan or file copy) on an in-place upgrade, especially with an **Evaluation** ISO.
> **Platforms:** Windows Server 2016 Standard (14393) → Windows Server 2025  ·  **Effort:** 1–3 h  ·  **Risk:** Medium (always test on a clone)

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
Find out why Setup can't choose an upgrade target, fix the media/command line, and run a **compatibility scan only** before any real upgrade.

---

## 2. Review / discovery

### Logs to collect
`C:\$WINDOWS.~BT\Sources\Panther\` → `setupact.log`, `setuperr.log`, `diagerr.xml`, `ActionList.xml`, `DeviceInventory.xml`

```powershell
Select-String -Path 'C:\$WINDOWS.~BT\Sources\Panther\setupact.log' -Pattern 'SkuLib|0xC1900215|EditionID|ImageIndex|EI.cfg' | Select -Last 50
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
   Or use [`Invoke-UpgradeCompatScan.ps1`](scripts/Invoke-UpgradeCompatScan.ps1), which also decodes the exit code.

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

## 9. Handover
Scan result, chosen image index, licensing record, post-upgrade checklist.
