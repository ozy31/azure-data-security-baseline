# Plan-only tests with a mocked provider: no Azure credentials, no cost.

mock_provider "azurerm" {}

variables {
  security_contact_email = "security@example.com"
}

run "data_plans_are_on" {
  command = plan

  assert {
    condition = alltrue([
      azurerm_security_center_subscription_pricing.storage.tier == "Standard",
      azurerm_security_center_subscription_pricing.sql.tier == "Standard",
      azurerm_security_center_subscription_pricing.open_source_db.tier == "Standard",
      azurerm_security_center_subscription_pricing.key_vault.tier == "Standard",
      azurerm_security_center_subscription_pricing.cspm.tier == "Standard",
    ])
    error_message = "Every data plan runs on the Standard (paid) tier; Free has no threat detection."
  }

  assert {
    condition     = azurerm_security_center_subscription_pricing.storage.subplan == "DefenderForStorageV2"
    error_message = "Storage uses the per-account plan with malware scanning."
  }

  assert {
    condition     = contains([for e in azurerm_security_center_subscription_pricing.storage.extension : e.name], "SensitiveDataDiscovery")
    error_message = "Sensitive data discovery finds PII in blobs."
  }
}

run "malware_scanning_cost_is_capped" {
  command = plan

  variables {
    malware_scanning_cap_gb = 1000
  }

  assert {
    condition = anytrue([
      for e in azurerm_security_center_subscription_pricing.storage.extension :
      e.name == "OnUploadMalwareScanning" && e.additional_extension_properties["CapGBPerMonthPerStorageAccount"] == "1000"
    ])
    error_message = "The monthly scanning cap comes from the variable."
  }
}

run "alerts_reach_the_team" {
  command = plan

  assert {
    condition     = azurerm_security_center_contact.this.alert_notifications == true
    error_message = "Security contacts get alert notifications."
  }
}
