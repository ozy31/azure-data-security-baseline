# ADR 0005: Private DNS zones are owned by the hub

## Status
Accepted

## Context
Every private endpoint needs a `privatelink.*` record so the service's public
name resolves to a private IP. If each spoke creates its own zone, two zones
with the same name exist, each VNet sees only one of them, and resolution
depends on which VNet the client sits in. On-premises clients, which resolve
through the hub's DNS resolver, see neither.

## Decision
The hub creates one zone per service once (`modules/private-dns`) and links
it to every spoke VNet. Spokes only add records, through
`private_dns_zone_group` on their private endpoints. Auto-registration stays
off. On-premises DNS forwards `privatelink.*` to the hub's Private DNS
Resolver inbound endpoint.

## Consequences
- One place to look when a name resolves to a public IP.
- Spoke pipelines need `Private DNS Zone Contributor` on the hub zones only,
  not on the hub resource group.
- A new spoke must be linked before its private endpoints work; the landing
  zone vending process does that.
- The lakehouse example uses one VNet for both roles to stay self-contained.
