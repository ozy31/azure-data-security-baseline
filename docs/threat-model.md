# Threat model (STRIDE) for the data path

Scope: an application in AKS or App Service reads and writes customer data in
PostgreSQL and Blob Storage, with keys in Key Vault.

```
[app (managed identity)] --TLS 1.2--> [private endpoint / private access] --> [PostgreSQL | Blob]
                                                                                   |
                                                                          wrap/unwrap (CMK)
                                                                                   v
                                                                             [Key Vault]
Trust boundaries: app <-> data service, data service <-> Key Vault, operators <-> everything
```

| Threat | Example | Control in this baseline |
|---|---|---|
| **S**poofing | Stolen storage account key or DB password used from outside | No keys or passwords exist: Entra ID only, managed identities, shared keys disabled |
| **T**ampering | Backup or blob modified or encrypted by ransomware | Versioning, soft delete, immutability (WORM), purge protection; copies in a separate immutable, soft-deleted backup vault that an owner of the data resource cannot remove early (ADR 0007), with an alert when protection is removed; weakening the vault needs a second person through a Resource Guard (ADR 0008) |
| **R**epudiation | "Nobody touched that table" | pgaudit (write, ddl, role), blob and Key Vault audit logs and the subscription activity log in Log Analytics; alert when a diagnostic setting is deleted |
| **I**nformation disclosure | Data read over the internet or from a stolen disk | No public endpoints, TLS 1.2+, CMK at rest, double encryption |
| **D**enial of service | Key deleted or vault unreachable, so data cannot be decrypted | Purge protection, `prevent_destroy`, one key per service, zone-redundant HA |
| **E**levation of privilege | A data service identity used to read other keys | Each service has its own identity with Crypto Service Encryption User on one vault; deployer role scoped to the vault; alert on role assignment changes |
| **I**nformation disclosure (exfiltration) | A valid identity copies a zone, or data is replicated to another tenant | `storage-mass-read` alert ([runbook](runbooks/mass-read-alert.md)), cross-tenant replication blocked by module and policy, per-container RBAC limits the blast radius |

## Residual risks (not covered here)

- **Privileged insiders with database access** can still read plaintext: needs
  column-level encryption in the application.
- **Application bugs** (injection, broken access control) bypass all of the
  above: covered by the SAST/SCA/DAST pipeline, see `appsec-tooling.md`.
- **Data classification** depends on Purview scans running and being
  reviewed: `modules/purview` deploys the account and scanner access, but scan
  rule sets and schedules are configured in Purview itself.
- **Restores** are only as good as the last drill: the quarterly restore in
  `runbooks/restore-from-backup-vault.md` is a process, not something this
  repo can enforce.
- **Erasure** relies on per-customer keys being in place from the first write
  (ADR 0004); data written before that is only covered by DELETE + VACUUM.
