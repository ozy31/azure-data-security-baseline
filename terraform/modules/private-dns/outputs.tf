output "zone_ids" {
  description = "Zone IDs keyed by service (e.g. zone_ids[\"blob\"]), for private_dns_zone_group."
  value       = { for k, z in azurerm_private_dns_zone.this : k => z.id }
}
