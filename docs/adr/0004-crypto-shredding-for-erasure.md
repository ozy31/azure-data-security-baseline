# ADR 0004: Crypto-shredding for GDPR erasure

## Status
Accepted

## Context
An erasure request must reach every copy of a person's data. `DELETE` and
Delta `VACUUM` clean live tables, but point-in-time restore (35 days),
long-term retention backups, Delta history and exports still hold the rows.
Rewriting backups is not possible, and waiting for them to expire can take
longer than GDPR's one-month window.

## Decision
Encrypt each customer's personal fields with a data key (DEK) wrapped by a
key for that customer (`modules/customer-keys`). Erasure deletes the rows
and then deletes the customer's key, which makes every remaining copy
unreadable. The keys live in a dedicated vault with purge protection and a
short soft-delete retention (7 days), separate from the service CMKs.

## Consequences
- Covers backups and copies we cannot rewrite.
- Must be in place from the first write: data written before a customer has a
  key is not covered.
- One more key lookup per read; cache unwrapped DEKs in memory for minutes,
  never on disk.
- Key count grows with customers. Above Key Vault limits, move to Managed HSM
  or wrap per-customer DEKs with a small set of keys and store them in a table
  that is itself erasable.
- Deleting a key is irreversible after the retention ends, so only the erasure
  pipeline holds Crypto Officer, and the plan must show exactly one key to
  destroy (docs/runbooks/gdpr-erasure.md).
