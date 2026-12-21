# Trade-offs

Every control has a cost. This page records what was chosen and what it costs,
so the decision can be revisited when the context changes.

## Keys

### Platform-managed key (PMK) vs customer-managed key (CMK)

| | PMK | CMK (chosen) |
|---|---|---|
| Who holds the key | Microsoft | Us, in Key Vault |
| Effort | None | Vault, identity, role, rotation, monitoring |
| Revoke access to the data | Not possible | Disable the key: data becomes unreadable (crypto-shredding) |
| Audit of key use | No | Every wrap/unwrap is in Key Vault audit logs |
| Risk | Low | **If the key is purged or access breaks, the data is gone or unavailable** |

CMK is chosen because the data is regulated and we need revocation and key-use
audit. The risk is handled with purge protection, `prevent_destroy`, one key
per service, and alerts on Key Vault availability.

### Key Vault Premium (HSM-backed keys) vs Managed HSM

Premium gives HSM-protected keys in a multi-tenant HSM at low cost. Managed HSM
is single-tenant and FIPS 140-3 Level 3, but costs much more and needs its own
security domain ceremony. Premium is enough unless a regulator asks for a
dedicated HSM.

### Fixed expiration date vs rotation policy

A fixed `expiration_date` looks safer to scanners, but the key simply stops
working on that date. A rotation policy creates a new version 30 days before
expiry, and consumers using the **versionless** key ID move to it on their own.
Chosen: rotation policy (Checkov CKV_AZURE_40 skipped with this reason).

### One key per service vs one shared key

One key per data service limits blast radius (disabling the storage key does not
take PostgreSQL down) and lets each key rotate on its own schedule. The cost is
more keys and role assignments, which the module handles.

## Encryption inside the database

| | Protects against | DBA can read data? | App changes |
|---|---|---|---|
| TDE / storage encryption | Stolen disks or backups | Yes | None |
| Always Encrypted (SQL) / app-level encryption | Privileged insiders, compromised DB | **No** | Driver + key access in the app; no range queries on encrypted columns |
| Dynamic Data Masking | Casual exposure in queries and tools | Yes (masking is not encryption) | None |
| Row-Level Security | Users seeing other tenants' rows | Depends on policy | Session context |

This repo covers the first row. For card numbers or national IDs, add
column-level encryption in the application, because TDE alone does not stop
someone with database access.

## Network

### Private endpoint vs service endpoint

| | Private endpoint (chosen) | Service endpoint |
|---|---|---|
| What it is | A private IP for the service inside your VNet | Your subnet's traffic reaches the service's public endpoint over the backbone |
| Public endpoint | Can be disabled completely | Still exists, restricted by firewall rules |
| Data exfiltration | Bound to one specific resource | Subnet can reach any account of that type unless a service endpoint policy is added |
| On-prem access | Works over VPN/ExpressRoute | No |
| Cost / DNS | Per-endpoint cost; needs private DNS zones | Free; no DNS change |

### PostgreSQL: private access (VNet integration) vs private endpoint

Both remove the public endpoint. Private access puts the server in a delegated
subnet; it is simpler and is what this module uses. Private endpoint is more
flexible (reachable from peered VNets and on-prem without subnet delegation,
works with hub-spoke DNS the same way as other services). The choice is made
at creation and cannot be switched later, so pick based on the landing zone.

## Identity

### Entra-only authentication vs passwords / shared keys

No passwords or account keys means nothing long-lived to leak, rotate or find
in a repo. The costs: older tools that only speak SAS or SQL logins need
updating, the Terraform provider must use Entra for storage data-plane calls
(`storage_use_azuread = true`), and every app needs a managed identity and a
database user (`pgaadauth_create_principal` in PostgreSQL).

### User delegation SAS vs account SAS

If a SAS is unavoidable, a user delegation SAS is signed with Entra credentials,
is short-lived and can be revoked by revoking the delegation key. An account SAS
is signed with the account key, which is disabled here.

## Backups

### Geo-redundant backup with CMK

Geo backup protects against a regional outage, but with CMK it needs a second
key and identity in the paired region. It is opt-in so a single-region team is
not blocked, and the Checkov finding is skipped with this reason.

### Immutability: unlocked vs locked

A **locked** immutability policy cannot be shortened or removed, not even by an
owner, which is what stops ransomware. It also means a wrong retention period is
permanent and you pay for it. The module starts **unlocked**; lock it after the
retention period is agreed.

### Built-in backups vs a separate backup vault

| | Built-in (versioning, soft delete, PITR) | Backup vault |
|---|---|---|
| Restore speed | Minutes, in place | Hours, to a new target |
| Survives deleting the resource | No | Yes |
| Survives an owner of the resource | No | Yes, while immutability and soft delete hold |
| Cost | Included or small | One more copy, geo-replicated |

Built-in recovery handles mistakes; the vault handles an attacker with owner
rights. This repo uses both: built-in for the everyday restore, the vault for
the day the resource itself cannot be trusted (ADR 0007).

### Operational vs vaulted blob backup

Operational backup is point-in-time restore inside the account: cheap and
fast, but it lives in the account and goes with it. Vaulted backup copies the
selected containers to the vault on a schedule. The module turns on both:
30 days operational for quick fixes, 90 days vaulted for disasters. Only
containers listed in `container_names` are vaulted, so new containers are a
conscious choice, not a silent gap.

### Backup vault immutability: Unlocked vs Locked

Same logic as storage WORM above, with one difference: a locked vault also
blocks reducing retention in a backup policy and stopping protection with
data deletion. The
module rejects `Disabled` outright and starts `Unlocked`; lock it after the
first restore drill has proven the retention periods are right.

### Resource Guard: one subscription or two

A guard in the same subscription as the vault is better than nothing, but
the subscription owner can remove both. The value comes from putting it in a
subscription the backup admins have no role on. That costs a second
subscription and a PIM approval flow, so it is optional in the module and
reported by policy, not required by a variable validation.

### Backing up a zone that is deleted by design

`raw` is deleted after 7 days to meet storage limitation. A 30-day vaulted
copy would keep it four times longer than the policy says. The lakehouse
example leaves `raw` out of the vault; if `curated` is lost, it is rebuilt
from `raw` while `raw` still exists, and from the vaulted `curated` after.

## Enforcement

### Azure Policy Deny vs Audit vs DeployIfNotExists

| Effect | When to use |
|---|---|
| Audit | First rollout: see what is non-compliant without breaking anyone |
| Deny | Once teams have fixed or exempted findings; blocks new violations at ARM |
| DeployIfNotExists | When the fix is additive and safe to automate (diagnostic settings, private DNS records) |

The initiative takes one `effect` parameter and starts with Audit.

### Policy vs shift-left scanning (Checkov)

Checkov runs on the pull request, so developers see the problem in minutes and
nothing reaches Azure. Policy runs at the Azure Resource Manager (ARM) layer, so
it also catches the portal, scripts and other pipelines. Both are needed: Checkov
for fast feedback, Policy as the guardrail that cannot be skipped.

## ADLS Gen2 (hierarchical namespace)

| | Flat namespace (blob) | ADLS Gen2 (`hns_enabled = true`) |
|---|---|---|
| Access control | RBAC at account / container | RBAC at container **plus** POSIX ACLs per folder and file |
| Renames and directory moves | Copy + delete, slow | Atomic, needed by Spark and Delta commits |
| Blob versioning, change feed | Yes | Not used by this module |
| Account-level WORM | Yes | No; use container-level immutability |
| Private endpoints | `blob` | `blob` **and** `dfs` |

ADLS Gen2 is the right choice for a lakehouse because table formats such as
Delta Lake depend on fast, atomic renames, and folder-level ACLs let one
container hold zones with different readers. The cost is weaker built-in
recovery: soft delete plus Delta time travel replace blob versioning, and
immutability moves to the container level.

## Azure SQL ledger tables

Ledger keeps a cryptographic digest of every change, so tampering by a DBA or
an attacker with admin rights can be proven. It cannot be turned off, it
adds history tables (storage) and a small write cost. It is opt-in per
database (`ledger_enabled`) for tables that need non-repudiation, such as
payments or audit trails.

## Databricks: where the data lives

| | DBFS root | ADLS Gen2 through Unity Catalog (chosen) |
|---|---|---|
| Who owns the storage | Databricks-managed resource group | Us, with the `storage` module controls |
| Access control | Workspace-wide | Unity Catalog grants, row filters, column masks |
| Encryption | Double encryption; CMK is an extra setting | CMK from our Key Vault |
| Lineage and audit | Limited | Unity Catalog lineage + storage audit logs |

The DBFS root is treated as scratch space. Tables are external or managed
tables on our own lake containers, reached through the Access Connector's
managed identity.

## When Checkov lags the provider

| | Pin azurerm until Checkov catches up | Skip the check | Skip + custom check (chosen) |
|---|---|---|---|
| Provider fixes and features | Delayed | Current | Current |
| Control coverage | Kept | **Lost** silently | Kept, on the new field |
| Maintenance | Grows with every release skipped | None, until an audit asks | One small YAML file, removed later |

After azurerm 5, CKV_AZURE_59 and CKV_AZURE_27 read argument names that no
longer exist. The inline skip says why, and `.checkov/` holds the replacement
check. See [ADR 0006](adr/0006-provider-major-upgrades.md).
