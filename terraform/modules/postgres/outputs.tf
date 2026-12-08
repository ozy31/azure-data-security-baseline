output "id" {
  value = azurerm_postgresql_flexible_server.this.id
}

output "fqdn" {
  description = "Resolves to a private IP through the private DNS zone."
  value       = azurerm_postgresql_flexible_server.this.fqdn
}
