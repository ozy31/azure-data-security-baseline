output "enabled_plans" {
  value = [
    azurerm_security_center_subscription_pricing.storage.resource_type,
    azurerm_security_center_subscription_pricing.sql.resource_type,
    azurerm_security_center_subscription_pricing.open_source_db.resource_type,
    azurerm_security_center_subscription_pricing.key_vault.resource_type,
    azurerm_security_center_subscription_pricing.cspm.resource_type,
  ]
}
