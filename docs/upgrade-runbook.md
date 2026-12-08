# In-place upgrade runbook (2016 / 2019 → 2025)

## 0. Is in-place the right choice?
| Prefer in-place | Prefer new server + migrate |
|---|---|
| App server with hard-to-reinstall software and vendor support for 2025 | Domain controllers (see [domain-controller-upgrade.md](domain-controller-upgrade.md)) |
| File server with complex ACLs/shares | Server already unhealthy, years of cruft |
| Short window, few roles | Changing from Server Core ↔ Desktop Experience (not possible in place) |

**Supported path:** Windows Server 2025 can be upgraded in place from 2012 R2, 2016, 2019 and 2022, same or higher edition, same install type, same language. Check the current Microsoft upgrade matrix for your exact source.

## 1. Two weeks before
- [ ] Vendor support confirmed for 2025 for every app and agent (AV/EDR, backup agent, RMM, monitoring).
- [ ] Licensed 2025 media + key for the target edition (see README §3).
- [ ] Clone the VM (or restore last backup to an isolated network) → run the **compat scan** and a **full test upgrade** on the clone.
- [ ] `Test-UpgradeReadiness.ps1` on production → all PASS or accepted.

## 2. Upgrade night: before
| # | Step | Check |
|---|---|---|
| 1 | Change approved; users notified | |
| 2 | Full backup verified **and** VM checkpoint/snapshot | Backup job success time noted |
| 3 | `Export-ServerBaseline.ps1 -Path before.json` | File saved off the server |
| 4 | Apply latest cumulative update on the **source**; reboot; no pending reboot | |
| 5 | Suspend BitLocker for 2 reboots: `Suspend-BitLocker -MountPoint C: -RebootCount 3` | |
| 6 | Uninstall/disable agents the vendor says to remove (some AV/EDR block Setup) | |
| 7 | Stop app services cleanly; disconnect users | |

## 3. Upgrade
~~~cmd
setup.exe /Auto Upgrade /PKey <TARGET_EDITION_KEY> /ImageIndex <n> /DynamicUpdate Enable /ShowOOBE None /EULA Accept
~~~
(or run `setup.exe` interactively: **Upgrade** → *Keep files, settings and apps*). Expect 45–120 min with several reboots. Watch from the hypervisor console, not RDP.

## 4. After
| # | Check | Expected |
|---|---|---|
| 1 | `winver` / `Get-ComputerInfo OsName, OsBuildNumber` | Windows Server 2025 |
| 2 | `slmgr /dlv` | Licensed (activate if needed: `slmgr /ipk` + `slmgr /ato`) |
| 3 | `Export-ServerBaseline.ps1 -Path after.json` → `Compare-ServerBaseline.ps1 before.json after.json` | Only expected differences |
| 4 | Event logs System/Application: new errors since boot | None unexplained |
| 5 | App smoke test by the app owner | Signed off |
| 6 | Reinstall/re-enable agents; backup job runs | Success |
| 7 | Windows Update on the new OS | Latest CU installed |
| 8 | Delete the checkpoint **after** sign-off (don't run on a checkpoint for days) | |

## 5. Rollback
- During Setup: failures roll back automatically to the old OS.
- After a "successful" upgrade with broken apps: revert the checkpoint (fast) or restore the backup. Revert **before** users write new data, or plan how to carry that data back.
- Built-in OS rollback is not something to rely on for servers.
