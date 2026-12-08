output "key_vault_uri" {
  value = module.key_vault.vault_uri
}

output "storage_account" {
  value = module.storage.name
}

output "postgres_fqdn" {
  value = module.postgres.fqdn
}
