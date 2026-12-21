# azure-data-security-baseline

[![ci](https://github.com/ozy31/azure-data-security-baseline/actions/workflows/ci.yml/badge.svg)](https://github.com/ozy31/azure-data-security-baseline/actions/workflows/ci.yml)

Terraform modules and an Azure Policy initiative that protect sensitive data on
Azure, plus the reasoning behind each choice.

The baseline follows four steps: **Classify, Encrypt, Restrict, Monitor**.

| Step | What this repo does |
|---|---|
| Classify | Purview scanning (PII classification + lineage), zone labels on lake containers, Defender sensitive data discovery, retention per zone; PII handling in [docs/pii.md](docs/pii.md) |
| Encrypt | TLS 1.2+, customer-managed keys (CMK) in Key Vault with automatic rotation, double encryption on storage |
| Restrict | No public endpoints, no shared keys or SAS keys, no database passwords: Entra ID and managed identities only |
| Monitor | Key Vault, blob, SQL and pgaudit logs in Log Analytics; KQL alerts; Defender for Cloud; policy compliance |

Under all four sits **Recover**: built-in versioning, soft delete and PITR for
mistakes, plus a separate immutable backup vault for the day an attacker has
owner rights on the data itself ([ADR 0007](docs/adr/0007-immutable-backup-vault.md)),
guarded so that weakening it takes two people ([ADR 0008](docs/adr/0008-multi-user-authorization-for-backups.md)).

## What's inside

```
terraform/
  modules/
    key-vault/   Premium vault, RBAC, purge protection, private endpoint, RSA-HSM keys with rotation policy
    storage/     CMK, shared keys off, public access off, versioning, soft delete, optional WORM, optional ADLS Gen2
    data-lake/   raw / curated / consumption zones, group RBAC per container, folder ACLs
    postgres/    Flexible Server: private access, Entra-only auth, CMK, zone-redundant HA, pgaudit
    sql/         Azure SQL: Entra-only auth, private endpoint, TDE with CMK (auto rotation), auditing, optional ledger
    event-hubs/  Kafka endpoint: no SAS keys (OAUTHBEARER), topic-level RBAC, CMK, private endpoint
    databricks/  VNet injection, no public IP, private UI/API, Access Connector for Unity Catalog
    defender/    Defender for Cloud plans for storage, SQL, PostgreSQL, Key Vault, CSPM
    alerts/      activity log export + KQL rules (key deletion, 403 spikes, mass reads, failed logins, role changes, backup protection removed, failed backup jobs, logging switched off)
    private-dns/ privatelink zones per data service, linked to every VNet
    customer-keys/ one key per customer, for GDPR erasure by crypto-shredding
    purview/     Purview account: private, read-only scanner identity, PII classification + lineage
    backup/      immutable backup vault (soft delete, geo-redundant, CMK, optional Resource Guard): blob, ADLS Gen2 and PostgreSQL copies an owner cannot delete early
    policy/      29 custom policy definitions + initiative, assigned with Audit first
  examples/
    complete/    Key Vault, storage, PostgreSQL and policy in one spoke, with private DNS and NSGs
    lakehouse/   Event Hubs -> ADLS Gen2 zones -> Databricks -> Azure SQL, all private
docs/
  controls.md        Every control: where it is implemented, enforced and checked
  tradeoffs.md       PMK vs CMK, TDE vs column encryption, private endpoint vs service endpoint, Audit vs Deny, ...
  appsec-tooling.md  SAST / SCA / DAST: what each finds, tools chosen and why
  threat-model.md    STRIDE on the data path, and what is still not covered
  pii.md             Classify, minimise, mask / hash / tokenise / encrypt, erasure and crypto-shredding
  data-flows.md      Step by step: a database query and a data lake read, with the control at each step
  runbooks/          GDPR erasure, suspected CMK compromise, storage mass-read alert, provider upgrade, restore from the backup vault, locking a backup vault
  adr/               Decisions: CMK, Entra-only auth, Policy rollout, crypto-shredding, hub-owned private DNS, provider major upgrades, immutable backup vault, two-person approval for backups
```

## Defence in depth: three layers

```
pull request          ->  Azure Resource Manager  ->  running resources
Checkov + tflint          Azure Policy initiative     audit logs in Log Analytics
(fast feedback)           (cannot be skipped)         (who used which key / table)
```

The modules make the secure path the easy path. Policy catches anything created
outside them. Checkov catches the same problems earlier, in the pull request.

## Checks

| Check | Tool | Where |
|---|---|---|
| Formatting and validation | `terraform fmt`, `terraform validate` | CI, `make fmt validate` |
| Module tests (mocked provider, no Azure access) | `terraform test` in every module | CI, `make test` |
| Every module is in CI | `hack/check-matrix.sh` | CI, `make coverage` |
| One azurerm constraint in every directory | `hack/check-provider-pins.sh` | CI, `make coverage` |
| Every example data store has a vaulted backup | `hack/check-backup-coverage.sh` | CI, `make coverage` |
| Lint, including the azurerm ruleset | tflint | CI, `make lint` |
| IaC security scan | Checkov, plus custom checks in `.checkov/` for azurerm 5 field names and Backup vaults (no built-in checks) | CI, `make scan` |
| Policy definitions | jq schema check in CI; `make aliases` checks aliases against Azure (needs `az login`) | |
| Secrets | gitleaks | CI |
| Same checks before each commit | pre-commit (`.pre-commit-config.yaml`) | local |
| Pinned versions kept current | Dependabot (Actions, azurerm 5.x); majors follow [the upgrade runbook](docs/runbooks/provider-upgrade.md) | weekly PRs |

Every Checkov skip carries its reason inline and is listed in
[docs/controls.md](docs/controls.md#checkov-skips-each-with-a-reason).

## Status

The modules and examples are validated in CI (fmt, validate, test, tflint, Checkov).
They are not applied from this repository: applying needs a runner with private
network access, because the Key Vault has no public endpoint.

## Related

- [k8s-supply-chain-security](https://github.com/ozy31/k8s-supply-chain-security):
  the application-security side (SAST, SCA, DAST, signing, admission policies).
- [terraform-azure-landing-zone](https://github.com/ozy31/terraform-azure-landing-zone): hub-spoke networking and private DNS
  that the private endpoints here plug into.

## License

MIT
