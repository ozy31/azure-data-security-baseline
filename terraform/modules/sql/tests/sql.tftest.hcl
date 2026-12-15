# Plan-only tests with a mocked provider: no Azure credentials, no cost.

mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id = "00000000-0000-0000-0000-000000000000"
    }
  }
}

variables {
  name                       = "sql-demo"
  location                   = "westeurope"
  resource_group_name        = "rg-demo"
  key_vault_id               = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.KeyVault/vaults/kv-demo"
  cmk_key_id                 = "https://kv-demo.vault.azure.net/keys/sql-cmk/0123456789abcdef0123456789abcdef"
  admin_group_object_id      = "22222222-2222-2222-2222-222222222222"
  admin_group_name           = "sg-sql-admins"
  private_endpoint_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/virtualNetworks/vnet/subnets/pe"
  private_dns_zone_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/privateDnsZones/privatelink.database.windows.net"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.OperationalInsights/workspaces/law"
}

run "server_is_private_and_entra_only" {
  command = plan

  assert {
    condition     = azurerm_mssql_server.this.public_network_access_enabled == false
    error_message = "Public network access must stay disabled."
  }

  assert {
    condition     = azurerm_mssql_server.this.azuread_administrator[0].azuread_authentication_only == true
    error_message = "Entra ID only: no SQL logins."
  }

  assert {
    condition     = azurerm_mssql_server.this.minimum_tls_version == "1.2"
    error_message = "TLS 1.2 is the minimum."
  }

  assert {
    condition     = azurerm_mssql_server.this.outbound_network_restriction_enabled == true
    error_message = "Outbound restriction blocks data exfiltration from the server."
  }
}

run "databases_are_recoverable" {
  command = plan

  assert {
    condition     = alltrue([for d in azurerm_mssql_database.this : d.short_term_retention_policy[0].retention_days == 35])
    error_message = "35 days of point-in-time restore."
  }

  assert {
    condition     = alltrue([for d in azurerm_mssql_database.this : d.zone_redundant])
    error_message = "Databases are zone redundant."
  }
}

run "tde_uses_cmk_and_follows_rotation" {
  command = plan

  assert {
    condition     = azurerm_mssql_server_transparent_data_encryption.this.key_vault_key_id == var.cmk_key_id
    error_message = "TDE protector is the customer-managed key."
  }

  assert {
    condition     = azurerm_mssql_server_transparent_data_encryption.this.auto_rotation_enabled == true
    error_message = "TDE must follow new key versions automatically."
  }
}

run "auditing_is_on" {
  command = plan

  assert {
    condition     = azurerm_mssql_server_extended_auditing_policy.this.log_monitoring_enabled == true
    error_message = "Audit events must reach Azure Monitor."
  }
}

run "rejects_versionless_key_id" {
  command = plan

  variables {
    cmk_key_id = "https://kv-demo.vault.azure.net/keys/sql-cmk"
  }

  expect_failures = [var.cmk_key_id]
}

run "defender_alerts_reach_account_admins" {
  command = plan

  assert {
    condition     = azurerm_mssql_server_security_alert_policy.this.state == "Enabled"
    error_message = "Defender for SQL alerting is on."
  }

  assert {
    condition     = azurerm_mssql_server_security_alert_policy.this.email_account_admins_enabled == true
    error_message = "Alerts also go to subscription admins (azurerm 5 field name)."
  }
}
