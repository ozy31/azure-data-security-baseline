# ADR 0008: Critical backup operations need a second person

## Status
Accepted

## Context
ADR 0007 put backups in a separate immutable vault. While the vault is
`Unlocked`, one person with Backup Contributor on it can still disable
immutability, lower the soft delete window or stop protection and delete
the data. A stolen admin token is enough. Locking the vault closes part of
this, but locking is a one-way door and waits for the first restore drill.

## Decision
- Production vaults are associated with an Azure Backup **Resource Guard**
  (`resource_guard_id` in `modules/backup`).
- The guard lives in a separate subscription owned by the security team.
  Backup admins have no role on it.
- Critical operations on the vault (disable soft delete, reduce retention,
  stop protection with data deletion, remove the guard itself) need a
  time-bound role on the guard, granted through Privileged Identity
  Management (PIM) and approved by someone outside the backup team.
- Labs and examples may leave the guard out; policy
  `backup-vault-resource-guard` reports those vaults as non-compliant so
  they are visible.

## Consequences
- An attacker needs two compromised identities in two subscriptions to
  weaken backups, instead of one.
- Changing retention becomes a small ceremony: request, approve, apply. That
  friction is the point, but it must be in the runbook so nobody works
  around it during an incident.
- The guard is a single point of control: if the security subscription is
  lost, critical operations are blocked until access is restored. Normal
  backups and restores keep working.
