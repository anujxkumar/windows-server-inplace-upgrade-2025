# Domain controllers

## Recommended: replace, don't upgrade in place
1. Build a new 2025 server → join → **promote** as DC (adprep for forest/domain runs automatically when the first 2025 DC is promoted, if you have the rights: Schema + Enterprise Admins).
2. Check replication: `repadmin /replsummary`, `dcdiag /v`.
3. Move FSMO roles if the old DC held them: `Move-ADDirectoryServerOperationMasterRole -Identity NEWDC -OperationMasterRole 0,1,2,3,4`.
4. Update DHCP/static DNS server settings to the new DC; move other services (DNS forwarders, NTP source on PDC).
5. Demote the old DC; clean up metadata and DNS.
6. Raise domain/forest functional level **only** when every DC is 2025 and you've checked app support (it's one-way).

## If you must upgrade a DC in place
- Run `adprep /forestprep` and `adprep /domainprep` from the 2025 media's `support\adprep` **before** the upgrade (Setup blocks otherwise).
- SYSVOL must be on **DFSR** (FRS isn't supported on recent versions): `dfsrmig /getglobalstate` → *Eliminated*.
- Health first: `dcdiag /v`, `repadmin /showrepl * /csv` clean; recent system-state backup.
- One DC at a time; wait for replication and health checks between DCs.

## Common pitfalls (from documentation)
- 2025 DCs bring an optional **32k database page** feature; once enabled forest-wide it can't be turned off and needs all DCs on 2025.
- Older third-party tools that read the AD database or hook LSASS may not support 2025 DCs. Check with the vendor.
