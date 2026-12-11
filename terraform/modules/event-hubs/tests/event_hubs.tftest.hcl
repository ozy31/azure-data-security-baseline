# Plan-only tests with a mocked provider: no Azure credentials, no cost.

mock_provider "azurerm" {}

variables {
  name                       = "evh-demo"
  location                   = "westeurope"
  resource_group_name        = "rg-demo"
  key_vault_id               = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.KeyVault/vaults/kv-demo"
  cmk_versionless_key_id     = "https://kv-demo.vault.azure.net/keys/eventhubs-cmk"
  private_endpoint_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/virtualNetworks/vnet/subnets/pe"
  private_dns_zone_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/privateDnsZones/privatelink.servicebus.windows.net"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.OperationalInsights/workspaces/law"

  topics = {
    orders = {
      producer_principal_ids = ["33333333-3333-3333-3333-333333333333"]
      consumer_principal_ids = ["44444444-4444-4444-4444-444444444444", "55555555-5555-5555-5555-555555555555"]
    }
  }
}

run "namespace_has_no_keys_and_no_public_surface" {
  command = plan

  assert {
    condition     = azurerm_eventhub_namespace.this.local_authentication_enabled == false
    error_message = "SAS keys (connection strings) must stay disabled."
  }

  assert {
    condition     = azurerm_eventhub_namespace.this.public_network_access_enabled == false
    error_message = "Public network access must stay disabled."
  }

  assert {
    condition     = azurerm_eventhub_namespace.this.minimum_tls_version == "1.2"
    error_message = "TLS 1.2 is the minimum."
  }

  assert {
    condition     = azurerm_eventhub_namespace_customer_managed_key.this.infrastructure_encryption_enabled == true
    error_message = "CMK with infrastructure (double) encryption."
  }
}

run "kafka_acls_become_topic_scoped_rbac" {
  command = plan

  assert {
    condition     = length(azurerm_role_assignment.topic) == 3
    error_message = "One role assignment per principal per topic."
  }

  assert {
    condition     = azurerm_role_assignment.topic["orders-send-33333333-3333-3333-3333-333333333333"].role_definition_name == "Azure Event Hubs Data Sender"
    error_message = "Producers get Data Sender only."
  }

  assert {
    condition     = azurerm_role_assignment.topic["orders-recv-44444444-4444-4444-4444-444444444444"].role_definition_name == "Azure Event Hubs Data Receiver"
    error_message = "Consumers get Data Receiver only."
  }
}

run "rejects_versioned_key_id" {
  command = plan

  variables {
    cmk_versionless_key_id = "https://kv-demo.vault.azure.net/keys/eventhubs-cmk/0123456789abcdef0123456789abcdef"
  }

  expect_failures = [var.cmk_versionless_key_id]
}
