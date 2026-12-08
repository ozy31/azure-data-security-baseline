# azure-data-security-baseline

[![ci](https://github.com/ozy31/azure-data-security-baseline/actions/workflows/ci.yml/badge.svg)](https://github.com/ozy31/azure-data-security-baseline/actions/workflows/ci.yml)

Terraform modules and an Azure Policy initiative that protect sensitive data on
Azure, plus the reasoning behind each choice.

The baseline follows four steps: **Classify, Encrypt, Restrict, Monitor**.

| Step | What this repo does |
|---|---|
| Classify | Assumes the data is sensitive (Purview scanning is the next step) |
| Encrypt | TLS 1.2+, customer-managed keys (CMK) in Key Vault with automatic rotation, double encryption on storage |
| Restrict | No public endpoints, no shared keys, no database passwords: Entra ID and managed identities only |
| Monitor | Key Vault, blob and pgaudit logs in Log Analytics; policy compliance |

## What's inside

```
terraform/
  modules/
    key-vault/   Premium vault, RBAC, purge protection, private endpoint, RSA-HSM keys with rotation policy
    storage/     CMK, shared keys off, public access off, versioning, soft delete, optional WORM
    postgres/    Flexible Server: private access, Entra-only auth, CMK, zone-redundant HA, pgaudit
    policy/      8 custom policy definitions + initiative, assigned with Audit first
  examples/
    complete/    All of the above in one spoke, with private DNS and NSGs
docs/
  controls.md        Every control: where it is implemented, enforced and checked
  tradeoffs.md       PMK vs CMK, TDE vs column encryption, private endpoint vs service endpoint, Audit vs Deny, ...
  appsec-tooling.md  SAST / SCA / DAST: what each finds, tools chosen and why
  threat-model.md    STRIDE on the data path, and what is still not covered
  adr/               Decisions: CMK, Entra-only auth, Policy rollout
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
| Lint, including the azurerm ruleset | tflint | CI, `make lint` |
| IaC security scan | Checkov | CI, `make scan` |
| Policy definitions | jq schema check in CI; `make aliases` checks aliases against Azure (needs `az login`) | |
| Secrets | gitleaks | CI |

Every Checkov skip carries its reason inline and is listed in
[docs/controls.md](docs/controls.md#checkov-skips-each-with-a-reason).

## Status

The modules and example are validated in CI (fmt, validate, tflint, Checkov).
They are not applied from this repository: applying needs a runner with private
network access, because the Key Vault has no public endpoint.

## Related

- [k8s-supply-chain-security](https://github.com/ozy31/k8s-supply-chain-security):
  the application-security side (SAST, SCA, DAST, signing, admission policies).
- [terraform-azure-landing-zone](https://github.com/ozy31/terraform-azure-landing-zone): hub-spoke networking and private DNS
  that the private endpoints here plug into.

## License

MIT
