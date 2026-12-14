# Plan-only tests with a mocked provider: no Azure credentials, no cost.

mock_provider "azurerm" {}

variables {
  name                       = "dbw-demo"
  location                   = "westeurope"
  resource_group_name        = "rg-demo"
  vnet_id                    = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/virtualNetworks/vnet"
  vnet_name                  = "vnet"
  vnet_resource_group_name   = "rg-demo"
  host_subnet_cidr           = "10.44.2.0/24"
  container_subnet_cidr      = "10.44.3.0/24"
  private_endpoint_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/virtualNetworks/vnet/subnets/pe"
  private_dns_zone_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/privateDnsZones/privatelink.azuredatabricks.net"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.OperationalInsights/workspaces/law"
  lake_container_ids = [
    "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Storage/storageAccounts/stdemolake/blobServices/default/containers/raw",
    "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Storage/storageAccounts/stdemolake/blobServices/default/containers/curated",
  ]
}

run "workspace_has_no_public_surface" {
  command = plan

  assert {
    condition     = azurerm_databricks_workspace.this.public_network_access_enabled == false
    error_message = "Public network access must stay disabled."
  }

  assert {
    condition     = azurerm_databricks_workspace.this.custom_parameters[0].no_public_ip == true
    error_message = "Secure Cluster Connectivity: no public IPs on cluster nodes."
  }

  assert {
    condition     = azurerm_databricks_workspace.this.network_security_group_rules_required == "NoAzureDatabricksRules"
    error_message = "Control plane traffic goes through private endpoints."
  }

  assert {
    condition     = azurerm_databricks_workspace.this.sku == "premium"
    error_message = "Premium SKU is required for Unity Catalog."
  }

  assert {
    condition     = azurerm_databricks_workspace.this.infrastructure_encryption_enabled == true
    error_message = "DBFS root uses double encryption."
  }
}

run "access_connector_is_scoped_per_container" {
  command = plan

  assert {
    condition     = length(azurerm_role_assignment.access_connector) == 2
    error_message = "One role assignment per lake container, never the whole account."
  }

  assert {
    condition     = alltrue([for r in azurerm_role_assignment.access_connector : !endswith(r.scope, "stdemolake")])
    error_message = "The Access Connector must not get account-wide access."
  }
}

run "subnets_are_delegated" {
  command = plan

  assert {
    condition     = azurerm_subnet.host.delegation[0].service_delegation[0].name == "Microsoft.Databricks/workspaces"
    error_message = "Host subnet is delegated to Databricks."
  }

  assert {
    condition     = azurerm_subnet.container.delegation[0].service_delegation[0].name == "Microsoft.Databricks/workspaces"
    error_message = "Container subnet is delegated to Databricks."
  }
}

run "cmk_is_opt_in" {
  command = plan

  assert {
    condition     = azurerm_databricks_workspace.this.managed_disk_cmk_key_vault_key_id == null
    error_message = "Without a key, managed disks use platform keys."
  }
}

run "managed_disk_cmk_follows_rotation" {
  command = plan

  variables {
    managed_disk_cmk_key_id     = "https://kv-demo.vault.azure.net/keys/dbw-disk-cmk/0123456789abcdef0123456789abcdef"
    managed_services_cmk_key_id = "https://kv-demo.vault.azure.net/keys/dbw-services-cmk/0123456789abcdef0123456789abcdef"
  }

  assert {
    condition     = azurerm_databricks_workspace.this.managed_disk_cmk_rotation_to_latest_version_enabled == true
    error_message = "Cluster disks move to the newest key version on rotation."
  }

  assert {
    condition     = azurerm_databricks_workspace.this.managed_services_cmk_key_vault_key_id == var.managed_services_cmk_key_id
    error_message = "Notebooks, secrets and queries in the control plane use the CMK."
  }
}
