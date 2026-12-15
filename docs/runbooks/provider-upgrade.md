# Runbook: azurerm provider upgrade

Use for any Dependabot PR that bumps `hashicorp/azurerm`, and for majors in
particular. Decision record: [ADR 0006](../adr/0006-provider-major-upgrades.md).

## 1. Read the failure, not the changelog first
CI's `validate` and `test` jobs list every removed or renamed argument with
file and line. That list is the scope of the work.

## 2. Reproduce locally
```sh
grep -rl '~> OLD' terraform | xargs sed -i '' 's/~> OLD/~> NEW/'
make validate test        # each failing directory, with the exact error
```
Lock files are not committed, so `terraform init -upgrade` picks up the new
provider in every directory.

## 3. Fix in the modules
- Removed argument: find its replacement in the provider's upgrade guide.
- Renamed argument: rename it, and update the plan test that asserts it.
- Resource type changed: note the state address change in the PR description;
  a deployed environment needs `terraform state mv` or an import block.
- Deprecation warning: fix it now, before it becomes a removal.

## 4. Re-run every check
```sh
make all                  # coverage, fmt, validate, test, lint, scan
```
If Checkov flags a correct resource because it reads the old field name:
skip that check inline with the reason, and add a custom check in
`.checkov/` for the new field. Never only skip.

## 5. Merge
One PR, every directory on the same constraint (`hack/check-provider-pins.sh`
enforces it). Close the Dependabot PR if the fix landed on main separately.
