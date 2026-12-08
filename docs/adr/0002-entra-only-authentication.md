# ADR 0002: Entra ID only, no keys or passwords

## Status
Accepted

## Context
Storage account keys and database passwords are long-lived secrets with broad
access. They end up in config files, CI variables and chat messages.

## Decision
Disable shared key access on storage and password authentication on
PostgreSQL. Applications use managed identities (Workload Identity in AKS);
humans use an Entra group with PIM. Terraform uses Entra for storage
data-plane calls.

## Consequences
- Nothing to rotate or leak; every access is tied to an identity and audited.
- Tools that only support account keys or SQL logins must be updated or replaced.
- Each application needs a database principal created once
  (`pgaadauth_create_principal`).
