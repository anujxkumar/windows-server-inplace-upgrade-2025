# Role-specific notes

| Role | Before | After |
|---|---|---|
| **Hyper-V host** | Shut down or move VMs; note VM configuration versions; cluster nodes → use cluster OS rolling upgrade instead | Update VM configuration version **only** after the whole cluster is upgraded and you won't go back (`Update-VMVersion`) |
| **File server** | Export shares (`Get-SmbShare`, `Get-SmbShareAccess`), DFS-N/DFS-R state, FSRM quotas | Shares and permissions present; DFS-R backlog `dfsrdiag backlog` normal; SMB signing changes in 2025 can affect old clients/NAS |
| **Print server** | Export with `PrintBrm -B`; list drivers (type 3 vs 4) | Re-add drivers if missing; test print from each client OS |
| **IIS** | `appcmd list site / apppool`; export certificates with private keys | Bindings and certs present; app pool identities still work |
| **RDS** | RDS licensing server version must be ≥ session hosts; CAL type | Licensing mode, collection settings, RemoteApp list |
| **SQL Server** | Check the SQL version is supported on Windows Server 2025 (older SQL versions are not); backup all databases | SQL services start; connect from the app; Agent jobs run |
| **Third-party agents** | AV/EDR, backup, monitoring, RMM: vendor-approved version for 2025 | Reinstall or update; check they report in |

## Common pitfalls (from documentation)
- Windows Server 2025 requires **SMB signing** by default in more cases. Old NAS devices or scanners using SMB may stop working; test before.
- Some removed/deprecated features disappear on upgrade; check the "removed or no longer developed features" list for 2025.
