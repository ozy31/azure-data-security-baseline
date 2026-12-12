# Security policy

## Reporting a problem

If you find a weakness in these modules (a control that does not do what the
docs say, a missing setting, a policy that can be bypassed), please open a
[private security advisory](https://github.com/ozy31/azure-data-security-baseline/security/advisories/new)
instead of a public issue.

Please include the module, the setting, and how the gap could be used.

## Scope

- Terraform modules, policy definitions and CI in this repository.
- Not in scope: Azure services themselves; report those to Microsoft (MSRC).

## What this repository does not contain

No subscription IDs, tenant IDs, keys or state files. Examples use
placeholders. CI runs gitleaks over the full history on every push.
