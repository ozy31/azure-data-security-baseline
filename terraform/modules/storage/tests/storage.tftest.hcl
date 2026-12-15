# Plan-only tests with a mocked provider: no Azure credentials, no cost.
# They pin the security settings so a refactor cannot silently weaken them.

mock_provider "azurerm" {}

variables {
  name                       = "stdemodata"
  location                   = "westeurope"
  resource_group_name        = "rg-demo"
  key_vault_id               = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.KeyVault/vaults/kv-demo"
  cmk_versionless_key_id     = "https://kv-demo.vault.azure.net/keys/storage-cmk"
  private_endpoint_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/virtualNetworks/vnet/subnets/pe"
  private_dns_zone_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.OperationalInsights/workspaces/law"
}

run "secure_defaults" {
  command = plan

  assert {
    condition     = azurerm_storage_account.this.shared_access_key_enabled == false
    error_message = "Shared keys must stay disabled."
  }

  assert {
    condition     = azurerm_storage_account.this.public_network_access == "Disabled"
    error_message = "Public network access must stay disabled."
  }

  assert {
    condition     = azurerm_storage_account.this.min_tls_version == "TLS1_2"
    error_message = "TLS 1.2 is the minimum."
  }

  assert {
    condition     = azurerm_storage_account.this.local_user_enabled == false
    error_message = "Local users (SFTP) must stay disabled."
  }

  assert {
    condition     = azurerm_storage_account.this.sftp_enabled == false
    error_message = "The SFTP endpoint stays off (matches policy storage-sftp-disabled)."
  }

  assert {
    condition     = length(azurerm_private_endpoint.dfs) == 0
    error_message = "A flat-namespace account needs no dfs endpoint."
  }
}

run "adls_gen2_gets_dfs_endpoint" {
  command = plan

  variables {
    hns_enabled             = true
    private_dns_zone_id_dfs = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/privateDnsZones/privatelink.dfs.core.windows.net"
  }

  assert {
    condition     = length(azurerm_private_endpoint.dfs) == 1
    error_message = "ADLS Gen2 needs a dfs private endpoint."
  }

  assert {
    condition     = azurerm_storage_account.this.blob_properties[0].versioning_enabled == false
    error_message = "Versioning is not used on ADLS Gen2."
  }
}

run "adls_gen2_rejects_account_worm" {
  command = plan

  variables {
    hns_enabled             = true
    private_dns_zone_id_dfs = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/privateDnsZones/privatelink.dfs.core.windows.net"
    immutability_days       = 30
  }

  expect_failures = [azurerm_storage_account.this]
}

run "rejects_versioned_key_id" {
  command = plan

  variables {
    cmk_versionless_key_id = "https://kv-demo.vault.azure.net/keys/storage-cmk/0123456789abcdef0123456789abcdef"
  }

  expect_failures = [var.cmk_versionless_key_id]
}
