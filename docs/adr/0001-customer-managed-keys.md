# ADR 0001: Customer-managed keys for data at rest

## Status
Accepted

## Context
Storage and PostgreSQL are encrypted at rest by default with platform-managed
keys. For regulated data we need to prove who used the key, and to be able to
make data unreadable by revoking the key.

## Decision
Use customer-managed keys in Key Vault Premium (RSA-HSM 3072), one key per data
service, referenced by **versionless** key ID, with an automatic rotation policy
(new version 30 days before a 1-year expiry).

## Consequences
- Key use is audited, and revocation (crypto-shredding) is possible.
- Losing the key means losing the data, so purge protection, `prevent_destroy`
  and alerting are mandatory, not optional.
- PostgreSQL CMK can only be set at creation; existing servers need a migration.
- Geo-redundant backup needs a second key in the paired region.
