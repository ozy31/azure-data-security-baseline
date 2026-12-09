output "id" {
  value = azurerm_databricks_workspace.this.id
}

output "workspace_url" {
  description = "Resolves to the front-end private endpoint inside the VNet."
  value       = azurerm_databricks_workspace.this.workspace_url
}

output "access_connector_id" {
  description = "Use as the storage credential in Unity Catalog."
  value       = azurerm_databricks_access_connector.this.id
}
