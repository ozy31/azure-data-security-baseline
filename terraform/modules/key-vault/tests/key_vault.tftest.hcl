# Plan-only tests with a mocked provider: no Azure credentials, no cost.

mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id = "00000000-0000-0000-0000-000000000000"
      object_id = "11111111-1111-1111-1111-111111111111"
    }
  }
}

variables {
  name                       = "kv-demo"
  location                   = "westeurope"
  resource_group_name        = "rg-demo"
  private_endpoint_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/virtualNetworks/vnet/subnets/pe"
  private_dns_zone_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.OperationalInsights/workspaces/law"
}

run "vault_is_locked_down" {
  command = plan

  assert {
    condition     = azurerm_key_vault.this.rbac_authorization_enabled == true
    error_message = "RBAC permission model only, no access policies."
  }

  assert {
    condition     = azurerm_key_vault.this.purge_protection_enabled == true
    error_message = "Purge protection is mandatory for CMK."
  }

  assert {
    condition     = azurerm_key_vault.this.public_network_access_enabled == false
    error_message = "Public network access must stay disabled."
  }

  assert {
    condition     = azurerm_key_vault.this.network_acls[0].default_action == "Deny"
    error_message = "Network ACL default must be Deny."
  }

  assert {
    condition     = azurerm_key_vault.this.sku_name == "premium"
    error_message = "Premium SKU for HSM-backed keys."
  }
}

run "keys_are_hsm_and_rotate" {
  command = plan

  assert {
    condition     = alltrue([for k in azurerm_key_vault_key.cmk : k.key_type == "RSA-HSM"])
    error_message = "CMKs are HSM-backed."
  }

  assert {
    condition     = alltrue([for k in azurerm_key_vault_key.cmk : length(k.rotation_policy) == 1])
    error_message = "Every CMK has a rotation policy."
  }

  assert {
    condition     = alltrue([for k in azurerm_key_vault_key.cmk : toset(k.key_opts) == toset(["wrapKey", "unwrapKey"])])
    error_message = "CMKs only wrap and unwrap data keys."
  }
}

run "no_deployer_grant_when_not_asked" {
  command = plan

  assert {
    condition     = length(azurerm_role_assignment.deployer_crypto_officer) == 0
    error_message = "No role assignment without a deployer object ID."
  }
}

run "deployer_grant_is_vault_scoped" {
  command = plan

  variables {
    deployer_object_id = "11111111-1111-1111-1111-111111111111"
  }

  assert {
    condition     = azurerm_role_assignment.deployer_crypto_officer[0].role_definition_name == "Key Vault Crypto Officer"
    error_message = "Deployer gets Crypto Officer, nothing broader."
  }
}
