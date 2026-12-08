# ADR 0003: Enforce with Policy, roll out Audit before Deny

## Status
Accepted

## Context
Modules make the secure path easy, but resources are also created from the
portal, scripts and other pipelines. Switching straight to Deny breaks teams
with existing resources.

## Decision
Publish the controls as one Azure Policy initiative with a single `effect`
parameter. Assign it at the landing-zones management group with Audit, review
compliance, fix or exempt (with an expiry), then switch to Deny. The same rules
run as Checkov checks on pull requests.

## Consequences
- Developers get feedback in the PR; Policy is the guardrail nobody can skip.
- Policy aliases can change; `make aliases` checks them against Azure.
- Exemptions need an owner and an expiry date, like scanner exceptions.
