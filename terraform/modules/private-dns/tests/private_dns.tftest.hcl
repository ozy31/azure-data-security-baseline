# Plan-only tests with a mocked provider: no Azure credentials, no cost.

mock_provider "azurerm" {}

variables {
  resource_group_name = "rg-hub-dns"
  services            = ["blob", "dfs", "sql"]
  vnet_ids = {
    hub        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/virtualNetworks/vnet-hub"
    spoke-data = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/virtualNetworks/vnet-spoke-data"
  }
}

run "one_zone_per_service_linked_to_every_vnet" {
  command = plan

  assert {
    condition     = length(azurerm_private_dns_zone.this) == 3
    error_message = "One zone per requested service."
  }

  assert {
    condition     = length(azurerm_private_dns_zone_virtual_network_link.this) == 6
    error_message = "Every zone is linked to every VNet."
  }

  assert {
    condition     = azurerm_private_dns_zone.this["dfs"].name == "privatelink.dfs.core.windows.net"
    error_message = "dfs maps to the ADLS Gen2 privatelink zone."
  }

  assert {
    condition     = alltrue([for l in azurerm_private_dns_zone_virtual_network_link.this : l.registration_enabled == false])
    error_message = "Auto-registration stays off: zones hold endpoint records only."
  }
}

run "rejects_unknown_service" {
  command = plan

  variables {
    services = ["blob", "cosmos"]
  }

  expect_failures = [var.services]
}
