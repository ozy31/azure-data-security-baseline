# PostgreSQL Flexible Server for sensitive data.
#
# Controls (see docs/controls.md):
#   Encrypt  - CMK from Key Vault (must be set at creation, cannot be added later),
#              TLS 1.2 minimum, secure transport required
#   Restrict - private access only (VNet-integrated, delegated subnet), Entra ID
#              authentication only (password auth disabled), Entra group as admin
#   Recover  - 35-day PITR, zone-redundant HA, optional geo-redundant backup
#   Monitor  - pgaudit (write, ddl, role) + server logs to Log Analytics

data "azurerm_client_config" "current" {}

resource "azurerm_user_assigned_identity" "cmk" {
  name                = "${var.name}-cmk-id"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_role_assignment" "cmk_crypto_user" {
  scope                = var.key_vault_id
  role_definition_name = "Key Vault Crypto Service Encryption User"
  principal_id         = azurerm_user_assigned_identity.cmk.principal_id
}

resource "azurerm_postgresql_flexible_server" "this" {
  # checkov:skip=CKV_AZURE_136: geo backup with CMK needs a second key in the paired region; opt-in via geo_backup_key_id (docs/tradeoffs.md)
  # checkov:skip=CKV2_AZURE_57: private access (VNet integration) is used instead of a private endpoint; no public endpoint exists (docs/tradeoffs.md)
  name                = var.name
  location            = var.location
  resource_group_name = var.resource_group_name
  version             = var.postgres_version
  sku_name            = var.sku_name
  storage_mb          = var.storage_mb
  zone                = "1"

  # Restrict: private access. No public endpoint exists at all.
  delegated_subnet_id           = var.delegated_subnet_id
  private_dns_zone_id           = var.private_dns_zone_id # privatelink.postgres.database.azure.com
  public_network_access_enabled = false

  # Restrict: Entra ID only. Apps connect with managed identities, no passwords to leak or rotate.
  authentication {
    active_directory_auth_enabled = true
    password_auth_enabled         = false
    tenant_id                     = data.azurerm_client_config.current.tenant_id
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.cmk.id]
  }

  # Encrypt: CMK. Geo-redundant backup with CMK needs a second key + identity
  # in the paired region, so geo backup is opt-in (see docs/tradeoffs.md).
  customer_managed_key {
    key_vault_key_id                     = var.cmk_versionless_key_id
    primary_user_assigned_identity_id    = azurerm_user_assigned_identity.cmk.id
    geo_backup_key_vault_key_id          = var.geo_backup_key_id
    geo_backup_user_assigned_identity_id = var.geo_backup_identity_id
  }

  backup_retention_days        = 35
  geo_redundant_backup_enabled = var.geo_backup_key_id != null

  high_availability {
    mode                      = "ZoneRedundant"
    standby_availability_zone = "2"
  }

  tags = var.tags

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [azurerm_role_assignment.cmk_crypto_user]
}

resource "azurerm_postgresql_flexible_server_active_directory_administrator" "admins" {
  server_name         = azurerm_postgresql_flexible_server.this.name
  resource_group_name = var.resource_group_name
  tenant_id           = data.azurerm_client_config.current.tenant_id
  object_id           = var.admin_group_object_id
  principal_name      = var.admin_group_name
  principal_type      = "Group" # a group, so access is managed in Entra (with PIM), not per person
}

locals {
  server_parameters = {
    "require_secure_transport" = "on"
    "ssl_min_protocol_version" = "TLSv1.2"
    "azure.extensions"         = "PGAUDIT"
    "shared_preload_libraries" = "pgaudit" # needs a restart to take effect
    "pgaudit.log"              = "write,ddl,role"
    "pgaudit.log_parameter"    = "off" # parameters can contain PII
    "log_connections"          = "on"
    "log_disconnections"       = "on"
  }
}

resource "azurerm_postgresql_flexible_server_configuration" "this" {
  for_each = local.server_parameters

  name      = each.key
  server_id = azurerm_postgresql_flexible_server.this.id
  value     = each.value
}

resource "azurerm_monitor_diagnostic_setting" "server" {
  name                       = "logs-to-law"
  target_resource_id         = azurerm_postgresql_flexible_server.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category_group = "allLogs"
  }
}
