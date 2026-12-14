# Plan-only tests with a mocked provider: no Azure credentials, no cost.

mock_provider "azurerm" {}

variables {
  name                       = "pview-demo"
  location                   = "westeurope"
  resource_group_name        = "rg-demo"
  private_endpoint_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/virtualNetworks/vnet/subnets/pe"
  private_dns_zone_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/privateDnsZones/privatelink.purview.azure.com"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.OperationalInsights/workspaces/law"
  scan_storage_account_ids = {
    lake = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Storage/storageAccounts/stdemolake"
  }
}

run "account_is_private" {
  command = plan

  assert {
    condition     = azurerm_purview_account.this.public_network_enabled == false
    error_message = "Public network access must stay disabled."
  }

  assert {
    condition     = azurerm_purview_account.this.identity[0].type == "SystemAssigned"
    error_message = "Scans run as a managed identity, not with keys."
  }
}

run "scanner_only_reads" {
  command = plan

  assert {
    condition     = alltrue([for r in azurerm_role_assignment.scan_reader : r.role_definition_name == "Storage Blob Data Reader"])
    error_message = "The scanner gets read-only data access."
  }

  assert {
    condition     = length(azurerm_role_assignment.scan_reader) == 1
    error_message = "One role assignment per scanned account."
  }
}
