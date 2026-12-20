# Runbook: restore from the backup vault

Use this when the in-resource recovery is gone or cannot be trusted: the
storage account or PostgreSQL server was deleted, or an attacker had owner
rights and may have touched versions, soft delete or PITR. If the resource
still exists and only a few blobs or rows are wrong, use blob versioning or
PITR first; they are faster.

Needs the `dataprotection` CLI extension: `az extension add -n dataprotection`.

## 1. Stop the bleeding (minutes)

- If this is an attack, follow the containment steps in
  [key-compromise.md](key-compromise.md) first: remove the compromised
  identity's role assignments and revoke its sessions.
- Do **not** change the vault while the incident is open. Immutability and
  soft delete are what protect the recovery points right now.
- Check the `backup-protection-change` alert history: was protection removed
  or a vault setting changed? Soft-deleted backup instances can be undeleted
  for the soft delete window (14 days by default).

## 2. Pick a clean recovery point (minutes)

```bash
az dataprotection recovery-point list \
  --resource-group <rg> --vault-name <vault> \
  --backup-instance-name <instance>
```

- Pick the last point **before** the first sign of compromise, not the
  latest one. Ransomware often sits for days before it encrypts.
- Note the recovery point ID and time in the incident channel.

## 3. Restore to a new target, never over the original (hours)

Blob (vaulted backup), restore selected containers to a new account:

```bash
az dataprotection backup-instance restore initialize-for-item-recovery \
  --datasource-type AzureBlob --restore-location <region> \
  --source-datastore VaultStore --recovery-point-id <id> \
  --target-resource-id <new-storage-account-id> \
  --container-list <container> > restore.json

az dataprotection backup-instance restore trigger \
  --resource-group <rg> --vault-name <vault> \
  --backup-instance-name <instance> --restore-request-object restore.json
```

PostgreSQL (long-term retention), restore as files to a storage container,
then load into a new Flexible Server created from the `postgres` module:

```bash
az dataprotection backup-instance restore initialize-for-data-recovery-as-files \
  --datasource-type AzureDatabaseForPostgreSQLFlexibleServer \
  --restore-location <region> --source-datastore VaultStore \
  --recovery-point-id <id> --target-blob-container-url <container-url> \
  --target-file-name <prefix> > restore.json

az dataprotection backup-instance restore trigger \
  --resource-group <rg> --vault-name <vault> \
  --backup-instance-name <instance> --restore-request-object restore.json
```

Then `pg_restore` into the new server with an Entra ID admin token.

- The new target is created by Terraform from the same modules, so it gets
  CMK, private access and audit logging before any data lands in it.
- Follow progress: `az dataprotection job list --resource-group <rg> --vault-name <vault>`.
- The paired region is an option for geo-redundant vaults when the primary
  region is down (cross-region restore).

## 4. Verify, then switch (hours)

- Row counts and checksums on a few known tables or blobs against the
  incident timeline.
- Re-run every GDPR erasure since the recovery point
  ([gdpr-erasure.md](gdpr-erasure.md)); restored data can bring back people
  who asked to be deleted.
- Point the application at the new target, then keep the old one (if it
  still exists) read-only for forensics.

## 5. Afterwards

- Post-incident review: how the attacker got owner rights, and why the
  in-resource recovery was not enough.
- Once the incident is closed, if the vault was still `Unlocked`, decide
  whether to lock it.

## Practice

A restore nobody has tried is a hope. Once a quarter, restore one container
and one PostgreSQL recovery point into a scratch resource group, verify them
with step 4 and record the time it took. That number is the real recovery
time objective (RTO).
