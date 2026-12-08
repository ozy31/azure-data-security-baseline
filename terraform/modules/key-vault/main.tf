# Key Vault that holds customer-managed keys (CMK) for data at rest.
#
# Controls (see docs/controls.md):
#   - RBAC permission model, no access policies
#   - soft delete + purge protection (mandatory for CMK: a purged key = lost data)
#   - public network access disabled, private endpoint only
#   - audit logs to Log Analytics
#   - RSA-HSM key with an automatic rotation policy

data "azurerm_client_config" "current" {}

resource "azurerm_key_vault" "this" {
  name                = var.name
  location            = var.location
  resource_group_name = var.resource_group_name
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = "premium" # premium = HSM-backed keys

  rbac_authorization_enabled    = true
  purge_protection_enabled      = true
  soft_delete_retention_days    = 90
  public_network_access_enabled = false

  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
  }

  tags = var.tags

  lifecycle {
    prevent_destroy = true
  }
}

# The identity running Terraform needs data-plane rights to create keys.
# Scoped to this vault only, never to the subscription.
resource "azurerm_role_assignment" "deployer_crypto_officer" {
  count = var.deployer_object_id == null ? 0 : 1

  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Crypto Officer"
  principal_id         = var.deployer_object_id
}

resource "azurerm_private_endpoint" "vault" {
  name                = "${var.name}-pe"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id

  private_service_connection {
    name                           = "${var.name}-psc"
    private_connection_resource_id = azurerm_key_vault.this.id
    subresource_names              = ["vault"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.private_dns_zone_id] # privatelink.vaultcore.azure.net
  }

  tags = var.tags
}

resource "azurerm_key_vault_key" "cmk" {
  # checkov:skip=CKV_AZURE_40: expiry is enforced by rotation_policy.expire_after; a fixed expiration_date would break automatic rotation
  for_each = toset(var.key_names)

  name         = each.value
  key_vault_id = azurerm_key_vault.this.id
  key_type     = "RSA-HSM"
  key_size     = 3072
  key_opts     = ["wrapKey", "unwrapKey"]

  # Expiry is handled by the rotation policy: a new version is created
  # 30 days before expiry. Consumers reference the versionless key ID,
  # so they pick up the new version without a redeploy.
  rotation_policy {
    expire_after         = var.key_expire_after
    notify_before_expiry = "P30D"

    automatic {
      time_before_expiry = "P30D"
    }
  }

  lifecycle {
    prevent_destroy = true # destroying a CMK makes every dataset encrypted with it unreadable
  }

  depends_on = [
    azurerm_role_assignment.deployer_crypto_officer,
    azurerm_private_endpoint.vault,
  ]
}

resource "azurerm_monitor_diagnostic_setting" "vault" {
  name                       = "audit-to-law"
  target_resource_id         = azurerm_key_vault.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category_group = "audit"
  }
}
