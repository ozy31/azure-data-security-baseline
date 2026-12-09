output "container_ids" {
  value = { for k, v in azurerm_storage_container.zone : k => v.id }
}

output "abfss_paths" {
  description = "Zone root paths for Spark / Databricks, e.g. abfss://curated@<account>.dfs.core.windows.net/"
  value       = { for k, v in azurerm_storage_container.zone : k => "abfss://${k}@${var.storage_account_name}.dfs.core.windows.net/" }
}
