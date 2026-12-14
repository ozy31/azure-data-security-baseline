output "id" {
  value = azurerm_purview_account.this.id
}

output "principal_id" {
  description = "Scanner identity; grant it read access on SQL databases with a contained user."
  value       = azurerm_purview_account.this.identity[0].principal_id
}
