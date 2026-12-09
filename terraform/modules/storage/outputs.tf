output "id" {
  value = azurerm_storage_account.this.id
}

output "name" {
  value = azurerm_storage_account.this.name
}

output "cmk_identity_principal_id" {
  value = azurerm_user_assigned_identity.cmk.principal_id
}

output "dfs_endpoint" {
  description = "ADLS Gen2 endpoint (abfss://<container>@<account>.dfs.core.windows.net). Null on flat-namespace accounts."
  value       = var.hns_enabled ? azurerm_storage_account.this.primary_dfs_endpoint : null
}
