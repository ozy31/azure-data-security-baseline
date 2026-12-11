# Personal data (PII): classify, minimise, protect, erase

PII (personally identifiable information) is any data that identifies a
person directly (name, email, national ID) or indirectly (device ID, IP
address, a combination of postcode and birth date). Under GDPR, pseudonymised
data is **still personal data**: if a key or lookup table can reverse it, the
rules still apply.

## 1. Classify

| Label | Example | Where it may live |
|---|---|---|
| restricted | card numbers, health data, national IDs | raw zone only, tokenised before curated |
| confidential | name, email, phone, address | raw and curated, masked for analysts |
| internal | order totals, product IDs | any zone |
| public | published catalogue | any zone |

- The `data-lake` module stores the label as container metadata.
- Microsoft Purview scans the lake and databases and tags columns.
- `defender` turns on sensitive data discovery for storage, so PII in an
  unexpected place shows up as a finding.

## 2. Minimise at ingest

The cheapest PII to protect is the PII you never store. The ingestion job
(Event Hubs -> raw) drops fields nobody needs, and the raw -> curated job
replaces direct identifiers before engineers and analysts see the data.

## 3. Four ways to protect a field

| Technique | Reversible? | Keeps format / joins? | Use it for |
|---|---|---|---|
| **Masking** (show `j***@example.com`) | Not by the viewer; the real value is still stored | Display only | Support screens, analyst views. Dynamic data masking in Azure SQL and Unity Catalog column masks are access controls, **not encryption** |
| **Hashing** with a secret salt (HMAC) | No | Joins yes (same input -> same hash) | Counting and joining on email or user ID without knowing it |
| **Tokenisation** (value -> random token, vault keeps the map) | Yes, through the token vault only | Joins yes | Card numbers, national IDs: the lake holds tokens, one small service can detokenise |
| **Encryption** (application-level or Always Encrypted) | Yes, with the key | Deterministic: equality only. Randomised: nothing | Fields that must be read back by one application |

Storage-level encryption (TDE, storage service encryption with CMK) protects
against stolen disks and backups. It does **not** stop a user with read
access from seeing PII; that is the job of the four techniques above plus
access control.

## 4. Restrict

- Zone access per group (`data-lake`), folder ACLs for narrower grants.
- Unity Catalog grants, row filters and column masks in Databricks.
- Row-level security and dynamic data masking in Azure SQL.
- No production PII in dev or test: use synthetic data or masked copies.

## 5. Erase (right to be forgotten)

| Approach | How | Catch |
|---|---|---|
| Delete the rows | Delta `DELETE` + `VACUUM`; SQL `DELETE` | Delta time travel and backups still hold the old files until `VACUUM` and backup retention expire |
| **Crypto-shredding** | Encrypt each person's PII with their own key; to erase, delete the key | Needs per-person keys from day one; key management at scale |

Crypto-shredding is the only approach that also covers backups and copies
you cannot rewrite. The account-level version of the same idea is already in
this repo: disabling a CMK makes everything encrypted with it unreadable.
The per-customer version is `terraform/modules/customer-keys`, and the steps
are in [runbooks/gdpr-erasure.md](runbooks/gdpr-erasure.md).

## 6. Retain only as long as needed

Retention is a per-zone decision written next to the classification: raw
landing files are deleted after the curated copy is verified; curated and
consumption follow the legal retention for that data type.
