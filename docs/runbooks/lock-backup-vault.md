# Runbook: lock a backup vault's immutability

Locking is a one-way door. A `Locked` vault can never go back to `Unlocked`
or `Disabled`, retention in its backup policies can only grow, and backup
data cannot be deleted before it expires, not even by an owner. Do it on
purpose, once the numbers are right, not during an incident.

## Before you lock

- [ ] At least one restore drill has passed for every data source in the
      vault ([restore-from-backup-vault.md](restore-from-backup-vault.md)),
      and the measured restore time is written down.
- [ ] Retention per policy is agreed with the data owner and the privacy
      team. Longer is not always safer: personal data kept longer than
      needed is a GDPR problem, and a locked vault cannot shorten it.
- [ ] The monthly cost of the vault at full retention is known and
      accepted. Locked retention is paid until it expires.
- [ ] Erasure is covered: per-customer keys (ADR 0004) make vaulted copies
      of a deleted customer unreadable, so a locked vault does not block
      GDPR erasure.
- [ ] If the vault has a Resource Guard (ADR 0008), the approver is
      available.

## Lock

1. Change `immutability = "Locked"` for the vault in the stack that calls
   `modules/backup`, in its own pull request. The plan shows one in-place
   update on the vault and nothing else.
2. Get a review from someone outside the team that owns the data.
3. Apply. With a Resource Guard, request the time-bound role on the guard
   first.

## After

- `az dataprotection backup-vault show -g <rg> --vault-name <vault>
  --query properties.securitySettings.immutabilitySettings.state` returns
  `Locked`.
- Policy `backup-vault-immutability` stays compliant (it accepts both
  states). Note the date in the controls review.
- The `backup-protection-change` alert fires for the vault write; close it
  with a link to the pull request.

## If retention turns out to be wrong

- Too short: raise it in the policy; increases are allowed.
- Too long: it cannot be lowered for existing recovery points. Create a new
  policy with the right retention for new backups, and let the old points
  expire.
