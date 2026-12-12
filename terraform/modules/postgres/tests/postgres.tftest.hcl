# Plan-only tests with a mocked provider: no Azure credentials, no cost.

mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id = "00000000-0000-0000-0000-000000000000"
    }
  }
}

variables {
  name                       = "psql-demo"
  location                   = "westeurope"
  resource_group_name        = "rg-demo"
  delegated_subnet_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/virtualNetworks/vnet/subnets/postgres"
  private_dns_zone_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/privateDnsZones/privatelink.postgres.database.azure.com"
  key_vault_id               = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.KeyVault/vaults/kv-demo"
  cmk_versionless_key_id     = "https://kv-demo.vault.azure.net/keys/postgres-cmk"
  admin_group_object_id      = "22222222-2222-2222-2222-222222222222"
  admin_group_name           = "sg-pg-admins"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.OperationalInsights/workspaces/law"
}

run "server_is_private_and_passwordless" {
  command = plan

  assert {
    condition     = azurerm_postgresql_flexible_server.this.public_network_access_enabled == false
    error_message = "Public network access must stay disabled."
  }

  assert {
    condition     = azurerm_postgresql_flexible_server.this.authentication[0].password_auth_enabled == false
    error_message = "Password authentication must stay disabled."
  }

  assert {
    condition     = azurerm_postgresql_flexible_server.this.authentication[0].active_directory_auth_enabled == true
    error_message = "Entra ID authentication is the only way in."
  }

  assert {
    condition     = azurerm_postgresql_flexible_server_active_directory_administrator.admins.principal_type == "Group"
    error_message = "The admin is an Entra group, not a person."
  }
}

run "recoverable_and_highly_available" {
  command = plan

  assert {
    condition     = azurerm_postgresql_flexible_server.this.backup_retention_days == 35
    error_message = "35 days of point-in-time restore."
  }

  assert {
    condition     = azurerm_postgresql_flexible_server.this.high_availability[0].mode == "ZoneRedundant"
    error_message = "High availability is zone redundant."
  }

  assert {
    condition     = azurerm_postgresql_flexible_server.this.geo_redundant_backup_enabled == false
    error_message = "Geo backup stays off until a paired-region key is given."
  }
}

run "tls_and_pgaudit_without_pii" {
  command = plan

  assert {
    condition     = azurerm_postgresql_flexible_server_configuration.this["require_secure_transport"].value == "on"
    error_message = "Secure transport is required."
  }

  assert {
    condition     = azurerm_postgresql_flexible_server_configuration.this["pgaudit.log_parameter"].value == "off"
    error_message = "Query parameters can contain PII and stay out of the audit log."
  }
}

run "geo_backup_follows_the_paired_key" {
  command = plan

  variables {
    geo_backup_key_id      = "https://kv-demo-ne.vault.azure.net/keys/postgres-cmk"
    geo_backup_identity_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.ManagedIdentity/userAssignedIdentities/psql-geo"
  }

  assert {
    condition     = azurerm_postgresql_flexible_server.this.geo_redundant_backup_enabled == true
    error_message = "A paired-region key turns geo-redundant backup on."
  }
}
