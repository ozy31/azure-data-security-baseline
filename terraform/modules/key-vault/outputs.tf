output "id" {
  value = azurerm_key_vault.this.id
}

output "vault_uri" {
  value = azurerm_key_vault.this.vault_uri
}

output "versionless_key_ids" {
  description = "Use these, not versioned IDs, so automatic rotation is picked up."
  value       = { for k, v in azurerm_key_vault_key.cmk : k => v.versionless_id }
}

output "key_ids" {
  value = { for k, v in azurerm_key_vault_key.cmk : k => v.id }
}
