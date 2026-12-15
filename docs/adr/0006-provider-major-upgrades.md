# ADR 0006: Provider major upgrades go through CI, not around it

## Status
Accepted

## Context
Dependabot opened one grouped PR moving azurerm from `~> 4.81` to `~> 5.16`
in all 15 directories. CI failed in five of them: three arguments this repo
used were removed or renamed in the major release. Checkov then flagged two
correct resources, because its built-in checks still read the azurerm 4
argument names.

Two shortcuts were available: hold azurerm on 4.x with a Dependabot ignore
rule, or skip the failing Checkov checks and move on. The first defers the
same work and grows it. The second silently drops two controls.

## Decision
- Every directory moves to the new major in one change, and
  `hack/check-provider-pins.sh` fails CI if any directory drifts.
- Breaking changes are fixed in the modules, and the plan tests assert the
  new argument names, so a later rename shows up as a failing test.
- When Checkov lags the provider, the built-in check is skipped inline with
  a reason, and a custom check in `.checkov/` enforces the same control on
  the new field. Coverage is replaced, never removed.
- Deprecation warnings are fixed in the same upgrade, not left for the next
  major (storage `public_network_access`).

## Consequences
- An upgrade is a small, reviewable PR with its own runbook
  ([provider-upgrade.md](../runbooks/provider-upgrade.md)).
- The custom checks are temporary; each has a removal condition in
  `.checkov/README.md`.
- A resource type change (the initiative moved to
  `azurerm_management_group_policy_set_definition`) changes the state address.
  An existing deployment needs a state move or import before apply; this repo
  is not deployed, so none was needed here.
