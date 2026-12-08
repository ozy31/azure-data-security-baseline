output "id" {
  value = azurerm_storage_account.this.id
}

output "name" {
  value = azurerm_storage_account.this.name
}

output "cmk_identity_principal_id" {
  value = azurerm_user_assigned_identity.cmk.principal_id
}
