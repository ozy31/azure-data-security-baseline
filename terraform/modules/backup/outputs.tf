output "id" {
  value = azurerm_data_protection_backup_vault.this.id
}

output "principal_id" {
  description = "Vault identity: it needs backup roles on every protected resource."
  value       = azurerm_data_protection_backup_vault.this.identity[0].principal_id
}
