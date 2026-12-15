# Storage account for sensitive data.
#
# Controls (see docs/controls.md):
#   Encrypt  - CMK from Key Vault (versionless key -> automatic rotation),
#              infrastructure (double) encryption, TLS 1.2 minimum, HTTPS only
#   Restrict - shared keys disabled (Entra ID + RBAC only), public network access
#              disabled, no anonymous blob access, private endpoint
#   Recover  - blob versioning, soft delete, optional immutability (WORM)
#   Monitor  - blob audit logs to Log Analytics
#
# hns_enabled = true turns the account into ADLS Gen2 (hierarchical namespace)
# for lakehouse workloads. ADLS Gen2 needs a second private endpoint for the
# dfs sub-resource, and blob versioning / account-level WORM are not used there
# (see docs/tradeoffs.md#adls-gen2-hierarchical-namespace).

resource "azurerm_user_assigned_identity" "cmk" {
  name                = "${var.name}-cmk-id"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

# Least privilege: this identity can only wrap/unwrap with keys in this vault.
resource "azurerm_role_assignment" "cmk_crypto_user" {
  scope                = var.key_vault_id
  role_definition_name = "Key Vault Crypto Service Encryption User"
  principal_id         = azurerm_user_assigned_identity.cmk.principal_id
}

resource "azurerm_storage_account" "this" {
  # checkov:skip=CKV_AZURE_33: blob-only account, queue service is not used; blob audit logs go to Log Analytics via diagnostic settings
  # checkov:skip=CKV_AZURE_59: Checkov 3.4.14 reads the deprecated public_network_access_enabled; public_network_access = "Disabled" is enforced by CKV2_DSB_1 in .checkov/
  name                     = var.name
  location                 = var.location
  resource_group_name      = var.resource_group_name
  account_kind             = "StorageV2"
  account_tier             = "Standard"
  account_replication_type = var.replication_type
  is_hns_enabled           = var.hns_enabled

  # Encrypt
  min_tls_version                   = "TLS1_2"
  https_traffic_only_enabled        = true
  infrastructure_encryption_enabled = true

  # Restrict
  shared_access_key_enabled        = false
  default_to_oauth_authentication  = true
  public_network_access            = "Disabled"
  allow_nested_items_to_be_public  = false
  cross_tenant_replication_enabled = false
  local_user_enabled               = false # SFTP / local users authenticate with passwords or SSH keys, outside Entra ID
  sftp_enabled                     = false # no second protocol endpoint; data moves over HTTPS with Entra ID tokens

  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.cmk.id]
  }

  customer_managed_key {
    key_vault_key_id          = var.cmk_versionless_key_id
    user_assigned_identity_id = azurerm_user_assigned_identity.cmk.id
  }

  # Recover
  blob_properties {
    # Versioning and change feed are flat-namespace features; on ADLS Gen2
    # recovery relies on soft delete plus table-format time travel (Delta).
    versioning_enabled  = !var.hns_enabled
    change_feed_enabled = !var.hns_enabled

    delete_retention_policy {
      days = var.soft_delete_days
    }

    container_delete_retention_policy {
      days = var.soft_delete_days
    }
  }

  dynamic "immutability_policy" {
    for_each = var.immutability_days == null ? [] : [var.immutability_days]
    content {
      state                         = "Unlocked" # lock only after a review: a locked policy cannot be shortened
      period_since_creation_in_days = immutability_policy.value
      allow_protected_append_writes = false
    }
  }

  tags = var.tags

  lifecycle {
    prevent_destroy = true

    precondition {
      condition     = !(var.hns_enabled && var.immutability_days != null)
      error_message = "Account-level WORM needs blob versioning, which is off on ADLS Gen2. Use container-level immutability instead."
    }

    precondition {
      condition     = !var.hns_enabled || var.private_dns_zone_id_dfs != null
      error_message = "ADLS Gen2 needs private_dns_zone_id_dfs (privatelink.dfs.core.windows.net) for the dfs private endpoint."
    }
  }

  depends_on = [azurerm_role_assignment.cmk_crypto_user]
}

resource "azurerm_private_endpoint" "blob" {
  name                = "${var.name}-blob-pe"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id

  private_service_connection {
    name                           = "${var.name}-blob-psc"
    private_connection_resource_id = azurerm_storage_account.this.id
    subresource_names              = ["blob"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.private_dns_zone_id] # privatelink.blob.core.windows.net
  }

  tags = var.tags
}

# ADLS Gen2 clients (Spark, Databricks, Synapse) talk to the dfs endpoint.
# Without this second private endpoint they would resolve the public dfs
# address and fail, because public network access is disabled.
resource "azurerm_private_endpoint" "dfs" {
  count = var.hns_enabled ? 1 : 0

  name                = "${var.name}-dfs-pe"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id

  private_service_connection {
    name                           = "${var.name}-dfs-psc"
    private_connection_resource_id = azurerm_storage_account.this.id
    subresource_names              = ["dfs"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.private_dns_zone_id_dfs] # privatelink.dfs.core.windows.net
  }

  tags = var.tags
}

resource "azurerm_monitor_diagnostic_setting" "blob" {
  name                       = "audit-to-law"
  target_resource_id         = "${azurerm_storage_account.this.id}/blobServices/default"
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category_group = "audit"
  }
}
