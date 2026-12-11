output "versionless_key_ids" {
  description = "Per-customer key IDs for wrap/unwrap, keyed by customer ID."
  value       = { for k, v in azurerm_key_vault_key.customer : k => v.versionless_id }
}
