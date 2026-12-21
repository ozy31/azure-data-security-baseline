# Controls map

The baseline follows four steps: **Classify, Encrypt, Restrict, Monitor**.
Each control below lists where it is implemented (module), where it is
enforced (policy) and where it is checked before merge (CI).

## Classify

| Control | Where | Notes |
|---|---|---|
| Know which stores hold personal or card data | `purview`: private account with a read-only scanner identity (scan rules and schedules live in Purview); `defender` turns on sensitive data discovery for storage | Classification decides which stores need CMK and immutability. This repo assumes the data is sensitive. |

## Encrypt

| Control | Module | Policy | CI |
|---|---|---|---|
| TLS 1.2+ for storage | `storage`: `min_tls_version = "TLS1_2"`, HTTPS only | `storage-min-tls-12` | Checkov |
| TLS 1.2+ for Azure SQL | `sql`: `minimum_tls_version = "1.2"` | `sql-min-tls-12` | Checkov |
| CMK + double encryption for Event Hubs | `event-hubs`: Premium, `customer_managed_key` with infrastructure encryption | – | – |
| TLS 1.2+ for Event Hubs (Kafka) | `event-hubs`: `minimum_tls_version = "1.2"` | `eventhub-min-tls-12` | – |
| Per-customer keys for erasure (crypto-shredding) | `customer-keys`: one RSA-HSM key per customer, app can only wrap/unwrap | – | Tests: `customer-keys` |
| TLS 1.2+ and secure transport for PostgreSQL | `postgres`: `require_secure_transport`, `ssl_min_protocol_version` | – | – |
| Customer-managed key (CMK) for storage | `storage`: `customer_managed_key` with a versionless key ID | `storage-cmk-required` | Checkov |
| TDE with CMK for Azure SQL | `sql`: `azurerm_mssql_server_transparent_data_encryption` with `auto_rotation_enabled` | – | Checkov |
| CMK for PostgreSQL | `postgres`: `customer_managed_key` (only possible at creation) | – | Checkov |
| Double encryption for storage | `storage`: `infrastructure_encryption_enabled` | `storage-infrastructure-encryption` | Checkov |
| CMK for backup copies | `backup`: `azurerm_data_protection_backup_vault_customer_managed_key`, own `backup-cmk` | `backup-vault-cmk` | Tests: `backup` |
| HSM-backed keys with automatic rotation | `key-vault`: premium SKU, `RSA-HSM` 3072, `rotation_policy` | – | Checkov (skip with reason, see below) |

## Restrict

| Control | Module | Policy | CI |
|---|---|---|---|
| No public endpoint on Key Vault | `key-vault`: `public_network_access_enabled = false` + private endpoint | `keyvault-public-network-disabled` | Checkov |
| No public endpoint on storage | `storage`: public access off, network rules `Deny`, private endpoint | `storage-public-network-disabled` | Checkov |
| No public endpoint on PostgreSQL | `postgres`: private access (delegated subnet) | `postgres-flex-public-network-disabled` | Checkov |
| No shared keys on storage | `storage`: `shared_access_key_enabled = false`, OAuth default | `storage-shared-key-disabled` | Checkov |
| No local users (SFTP) on storage | `storage`: `local_user_enabled = false` | `storage-local-users-disabled` | Checkov |
| No SFTP endpoint on storage | `storage`: `sftp_enabled = false` | `storage-sftp-disabled` | Tests: `storage` |
| No anonymous blob access | `storage`: `allow_nested_items_to_be_public = false` | `storage-blob-public-access-disabled` | Checkov |
| No replication to other tenants | `storage`: `cross_tenant_replication_enabled = false` | `storage-cross-tenant-replication-disabled` | Checkov |
| Lake access per zone, groups only | `data-lake`: Reader / Contributor at container scope for Entra groups | – | – |
| Folder-level access inside a zone | `data-lake`: POSIX ACLs (access + default entries) on `folders` | – | – |
| No public endpoint on Azure SQL | `sql`: public access off, private endpoint, outbound restriction | `sql-public-network-disabled` | Checkov |
| No SQL logins on Azure SQL | `sql`: `azuread_authentication_only = true`, Entra group as admin | `sql-entra-only-auth` | Checkov |
| No SAS keys on Event Hubs (Kafka) | `event-hubs`: `local_authentication_enabled = false`; Kafka clients use SASL OAUTHBEARER with managed identities | `eventhub-local-auth-disabled` | – |
| Topic-level access on Event Hubs | `event-hubs`: Data Sender / Data Receiver scoped to one event hub | – | – |
| No public endpoint on Event Hubs | `event-hubs`: public access off, network rules `Deny`, private endpoint | `eventhub-public-network-disabled` | – |
| Private endpoints resolve privately | `private-dns`: one privatelink zone per service, linked to every VNet, no auto-registration, strict NXDOMAIN by default (`resolution_policy`) | – | Tests: `private-dns` |
| Databricks without public surface | `databricks`: VNet injection, no public IP (Secure Cluster Connectivity), front-end private endpoint, public access off | `databricks-no-public-ip`, `databricks-public-network-disabled`, `databricks-premium-sku` | Checkov |
| No storage keys in notebooks | `databricks`: Access Connector (managed identity) with Data Contributor on lake containers only | – | – |
| No passwords on PostgreSQL | `postgres`: Entra ID auth only, Entra group as admin | `postgres-flex-password-auth-disabled` | – |
| Key Vault RBAC, least privilege | `key-vault`: RBAC model; deployer gets Crypto Officer on this vault only; each data service gets its own identity with Crypto Service Encryption User | `keyvault-rbac-authorization` | Tests: `key-vault` |
| NSGs on data subnets | `examples/complete` | – | Checkov |

## Recover

| Control | Module | Notes |
|---|---|---|
| Keys cannot be purged | `key-vault`: purge protection, 90-day soft delete, `prevent_destroy` | Policy: `keyvault-purge-protection` |
| Blob versioning + soft delete | `storage` | 30 days by default; policy `storage-blob-soft-delete` |
| Retention per lake zone (storage limitation) | `data-lake`: `delete_after_days` per zone, lifecycle management policy | Tests: `data-lake` |
| Immutable storage (WORM) | `storage`: `immutability_days` | Starts `Unlocked`; lock after review |
| PITR + zone-redundant HA for PostgreSQL | `postgres`: 35-day retention, `ZoneRedundant` HA | Geo backup is opt-in, see trade-offs |
| Backups outside the resource they protect | `backup`: Backup vault with daily vaulted blob copies (90 days) and weekly PostgreSQL LTR (12 months) | ADR 0007; [restore runbook](runbooks/restore-from-backup-vault.md) |
| Backups an owner cannot delete early | `backup`: immutability (`Unlocked`, then `Locked` via [runbook](runbooks/lock-backup-vault.md)), soft delete 14-180 days, geo-redundant with cross-region restore | Policies: `backup-vault-immutability`, `backup-vault-soft-delete`; Checkov: CKV2_DSB_3, CKV2_DSB_4; tests: `backup` |
| Lake zones vaulted, except raw | `backup`: `data_lake_backups`, daily, 30 days; `raw` left out so its 7-day deletion holds | Example: `lakehouse` |
| Two people for critical backup operations | `backup`: `resource_guard_id` (Resource Guard in a security-owned subscription, PIM approval) | Policy `backup-vault-resource-guard`; ADR 0008 |
| Every example data store has a vaulted copy | `hack/check-backup-coverage.sh` | CI coverage job |
| No accidental destroy | `prevent_destroy` on vault, keys, backup vault, storage, lake containers, PostgreSQL, Azure SQL, Event Hubs, Databricks | tflint `azurerm_resources_missing_prevent_destroy` |

## Monitor

| Control | Module |
|---|---|
| Key Vault audit logs (every key use) | `key-vault`: diagnostic setting, `audit` category group |
| Blob audit logs | `storage`: diagnostic setting on `blobServices/default` |
| Azure SQL auditing + Defender alerts | `sql`: server auditing to Log Analytics, security alert policy |
| pgaudit (write, ddl, role) + connections | `postgres`: server parameters + diagnostic setting |
| Threat detection on data services | `defender`: Defender for Storage (malware scanning, sensitive data discovery), SQL, open-source databases, Key Vault, CSPM |
| Alerts on the audit logs | `alerts`: key delete/purge, Key Vault and storage 403 spikes, mass blob reads by one identity, SQL failed logins, role assignment changes, removed backup protection or changed vault settings, failed backup jobs (plus per-vault job failure alerts, policy `backup-vault-job-failure-alerts`), deleted diagnostic settings |
| Control plane log in the same workspace | `alerts`: subscription activity log (Administrative, Security, Policy, Alert) exported to Log Analytics |
| Compliance view | `policy`: initiative assignment (Audit first) |

## Checkov skips, each with a reason

| Check | Why it is skipped |
|---|---|
| CKV_AZURE_40 key expiration date (`key-vault`, `customer-keys`) | Expiry is set through `rotation_policy.expire_after`. A fixed `expiration_date` would stop automatic rotation. |
| CKV_AZURE_136 PostgreSQL geo backup | Geo backup with CMK needs a second key and identity in the paired region. It is opt-in through `geo_backup_key_id`. |
| CKV2_AZURE_57 PostgreSQL private endpoint | The server uses private access (VNet integration). It has no public endpoint at all. |
| CKV_AZURE_33 storage queue logging | Blob-only account; the queue service is not used. |
| CKV_AZURE_224 SQL ledger | Ledger cannot be turned off and costs storage and write time. Opt-in per database with `ledger_enabled`. |
| CKV_AZURE_26 SQL alert emails | Alerts go through Defender for Cloud security contacts and Log Analytics, not per-server email lists. |
| CKV2_AZURE_48 Databricks DBFS root CMK | Business data is stored in our ADLS Gen2 account (CMK) through Unity Catalog; the DBFS root should hold no data and has double encryption. |
| CKV_AZURE_20 security contact phone | Alerts go to a shared mailbox and Sentinel; the on-call rota lives in the paging tool. |
| CKV2_AZURE_21 blob read logging (per container) | Blob audit logs are enabled once per account in the `storage` module; Checkov looks for them on each container. |
| CKV_AZURE_59 storage public access | Checkov 3.4.14 reads the deprecated `public_network_access_enabled`. The azurerm 5 field `public_network_access = "Disabled"` is enforced by custom check CKV2_DSB_1 (`.checkov/`). |
| CKV_AZURE_27 SQL alerts to admins | Checkov 3.4.14 reads the removed `email_account_admins`. The azurerm 5 field `email_account_admins_enabled` is enforced by custom check CKV2_DSB_2 (`.checkov/`). |
