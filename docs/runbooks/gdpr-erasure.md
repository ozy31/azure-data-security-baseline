# Runbook: GDPR erasure request

Article 17 gives a person the right to have their personal data erased
"without undue delay", in practice within one month. This runbook covers the
data platform side. Legal decides whether the request is valid and whether a
retention duty (tax, anti-money-laundering) overrides it.

## 0. Before you start

- The request has a ticket, a verified identity and legal sign-off.
- You have the person's **pseudonymous customer ID**. Never put the email or
  name in commands, logs or commit messages.

## 1. Find every copy

Use lineage, not memory.

| Where | How to find it |
|---|---|
| Lake (raw, curated, consumption) | Unity Catalog lineage from the source table; Purview scan results |
| Azure SQL serving layer | Tables tagged with the customer ID column |
| Event Hubs | Retention is 7 days; events age out on their own |
| Backups, Delta history, replicas | Cannot be rewritten: covered by step 3 |

## 2. Delete the rows

```sql
-- Databricks, every Delta table that holds the customer
DELETE FROM curated.customers WHERE customer_id = :id;
DELETE FROM curated.orders    WHERE customer_id = :id;

-- Old file versions still hold the rows until VACUUM removes them.
-- The default 7-day retention is kept so running jobs do not break.
VACUUM curated.customers;
VACUUM curated.orders;
```

```sql
-- Azure SQL serving layer
DELETE FROM dbo.customers WHERE customer_id = @id;
```

Point-in-time restore (35 days) and long-term retention backups still hold
the rows. That is why step 3 exists.

## 3. Crypto-shred the customer key

The customer's personal fields were encrypted with a data key wrapped by
their own key in `modules/customer-keys`. Removing the key makes every copy
unreadable: backups, Delta history, exports.

1. Open a pull request that removes the customer ID from `customer_ids`.
2. The plan must show **one** `azurerm_key_vault_key` to destroy and nothing
   else. Anything more: stop and ask.
3. After review, the erasure pipeline (the only identity with Key Vault
   Crypto Officer) applies it.
4. The key stays soft-deleted for the vault's retention (7 days for the
   customer-key vault), so a mistake can still be undone. After that it is
   gone for good.

The `kv-key-delete` alert fires on this deletion. That is expected: link the
ticket in the alert so the on-call engineer can close it.

## 4. Prove it

- Query each table from step 1 with the customer ID: zero rows.
- Try to unwrap one of the customer's data keys after the retention period:
  the call fails with `KeyNotFound`.
- Attach both results and the merged pull request to the ticket.

## 5. Do not

- Restore a backup into production without re-running this runbook for every
  erasure since the backup was taken.
- Copy production data into dev or test: it escapes this process entirely.
