# Runbook: suspected customer-managed key compromise

A CMK never leaves Key Vault (HSM-backed, wrap/unwrap only), so "compromise"
almost always means **an identity that can use the key is compromised**, not
that the key material leaked. The response is about access first, key second.

## 1. Contain the identity (minutes)

- Find who used the key: Key Vault `AuditEvent` logs, operations `WrapKey`,
  `UnwrapKey`, filtered by key name, last 7 days.
- Unknown or unexpected caller: remove its role assignment on the vault and,
  for a managed identity, stop the workload that owns it.
- For a user: revoke sessions in Entra ID and require a new sign-in.

## 2. Rotate the key (minutes)

```bash
az keyvault key rotate --vault-name <vault> --name <key>
```

- Services that use the **versionless** key ID (storage, Event Hubs,
  PostgreSQL) or auto rotation (Azure SQL TDE) move to the new version on
  their own, usually within 24 hours. Check each service's encryption
  settings shows the new version.
- Rotation re-wraps data keys; data is not re-encrypted and there is no
  downtime.

## 3. Decide whether to disable the old version (hours)

Disabling a key version makes data wrapped by it unreadable until it is
re-enabled. Only disable once every service shows the new version, and never
purge: purge protection exists so this step can be undone.

## 4. Look for impact

- Storage: `StorageBlobLogs` reads by the identity from step 1; the
  `storage-mass-read` alert window.
- SQL: audit log queries by that principal.
- Defender for Cloud alerts on Key Vault, storage and SQL for the same period.

## 5. Close

- Root cause: how did the identity get access? Check the
  `role-assignment-change` alert history.
- If personal data was read: legal assesses a GDPR breach notification
  (72 hours from awareness).
