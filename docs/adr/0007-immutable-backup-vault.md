# ADR 0007: Backups live in a separate immutable vault

## Status
Accepted

## Context
Every data service here already has its own recovery: blob versioning and
soft delete, 35-day PostgreSQL PITR, Azure SQL backups, Key Vault purge
protection. All of these live **inside** the resource they protect. An
identity with owner rights on the storage account or the server can delete
the resource, and its built-in backups go with it. That is the path a
ransomware operator takes: get owner, delete or encrypt the backups, then
encrypt the data and ask for money.

`prevent_destroy` only stops Terraform. It does nothing against the portal,
the CLI or a stolen token.

## Decision
- Copies of sensitive data go to an Azure Backup vault
  (`modules/backup`) that is a separate resource with its own access.
- The vault is always immutable. It starts `Unlocked` and is switched to
  `Locked` once retention periods are agreed; `Disabled` is rejected by a
  variable validation and audited by policy `backup-vault-immutability`.
- Soft delete is on (14 days by default), so deleting a backup instance
  does not remove its recovery points at once. Policy:
  `backup-vault-soft-delete`.
- Vault data is encrypted with its own CMK (`backup-cmk`), so revoking the
  key also covers the copies (ADR 0001, ADR 0004). Policy: `backup-vault-cmk`.
- Geo-redundant by default with cross-region restore.
- The vault reads the protected resources as its managed identity with the
  backup roles only: Storage Account Backup Contributor on storage, the LTR
  backup role plus Reader on PostgreSQL. No keys, no data owner roles.
- Removing protection or changing vault settings pages the security team
  (`alerts`: `backup-protection-change`).

## Consequences
- Storage and backup cost goes up: one more copy, geo-replicated. Vault
  retention (90 days blob, 12 months PostgreSQL) is the main cost lever.
- A `Locked` vault cannot be made less strict. A wrong retention period is
  paid for until it expires, which is why locking is a separate, reviewed step.
- Erasure: crypto-shredding still works for vaulted copies because they are
  encrypted with per-customer keys at the application layer before they are
  written; the vault CMK covers the rest (see `runbooks/gdpr-erasure.md`).
- Restores are a practice, not a hope: see
  [restore-from-backup-vault.md](../runbooks/restore-from-backup-vault.md).
