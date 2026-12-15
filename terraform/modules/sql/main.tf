# Azure SQL Database for sensitive data.
#
# Controls (see docs/controls.md):
#   Encrypt  - TDE with a customer-managed key; auto_rotation_enabled makes the
#              server follow new key versions (the API needs a versioned ID),
#              TLS 1.2 minimum. Column-level protection (Always Encrypted, dynamic
#              data masking) is a schema decision; see docs/pii.md.
#   Restrict - no public endpoint, private endpoint only, Entra ID authentication
#              only (no SQL logins), Entra group as admin
#   Recover  - point-in-time restore, long-term retention, zone redundancy,
#              optional ledger tables for tamper evidence
#   Monitor  - auditing to Log Analytics, Defender for SQL alerts

data "azurerm_client_config" "current" {}

resource "azurerm_user_assigned_identity" "sql" {
  name                = "${var.name}-id"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_role_assignment" "cmk_crypto_user" {
  scope                = var.key_vault_id
  role_definition_name = "Key Vault Crypto Service Encryption User"
  principal_id         = azurerm_user_assigned_identity.sql.principal_id
}

resource "azurerm_mssql_server" "this" {
  name                = var.name
  location            = var.location
  resource_group_name = var.resource_group_name
  version             = "12.0"

  # Encrypt
  minimum_tls_version = "1.2"

  # Restrict
  public_network_access_enabled        = false
  outbound_network_restriction_enabled = true

  azuread_administrator {
    login_username              = var.admin_group_name
    object_id                   = var.admin_group_object_id
    tenant_id                   = data.azurerm_client_config.current.tenant_id
    azuread_authentication_only = true # no SQL logins, no passwords
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.sql.id]
  }
  primary_user_assigned_identity_id = azurerm_user_assigned_identity.sql.id

  tags = var.tags

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [azurerm_role_assignment.cmk_crypto_user]
}

# TDE protector. Unlike storage, Azure SQL takes a versioned key ID; with
# auto_rotation_enabled it checks the vault and moves to the newest version
# itself, so the key's rotation policy still needs no redeploy.
resource "azurerm_mssql_server_transparent_data_encryption" "this" {
  server_id             = azurerm_mssql_server.this.id
  key_vault_key_id      = var.cmk_key_id
  auto_rotation_enabled = true

  depends_on = [azurerm_role_assignment.cmk_crypto_user]
}

resource "azurerm_mssql_database" "this" {
  # checkov:skip=CKV_AZURE_224: ledger is irreversible and adds storage and write cost; opt-in per database via ledger_enabled (docs/tradeoffs.md)
  for_each = toset(var.databases)

  name           = each.value
  server_id      = azurerm_mssql_server.this.id
  sku_name       = var.sku_name
  zone_redundant = true

  # Ledger makes tables tamper-evident (cryptographic digest of every change).
  # It can only be set at creation and cannot be turned off.
  ledger_enabled = var.ledger_enabled

  short_term_retention_policy {
    retention_days = 35
  }

  long_term_retention_policy {
    weekly_retention  = "P12W"
    monthly_retention = "P12M"
  }

  tags = var.tags

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_private_endpoint" "sql" {
  name                = "${var.name}-pe"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id

  private_service_connection {
    name                           = "${var.name}-psc"
    private_connection_resource_id = azurerm_mssql_server.this.id
    subresource_names              = ["sqlServer"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.private_dns_zone_id] # privatelink.database.windows.net
  }

  tags = var.tags
}

# Server-level auditing covers every database. Events go to Azure Monitor
# through a diagnostic setting on the master database.
resource "azurerm_mssql_server_extended_auditing_policy" "this" {
  server_id              = azurerm_mssql_server.this.id
  log_monitoring_enabled = true
  retention_in_days      = 90
}

resource "azurerm_monitor_diagnostic_setting" "audit" {
  name                       = "audit-to-law"
  target_resource_id         = "${azurerm_mssql_server.this.id}/databases/master"
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "SQLSecurityAuditEvents"
  }

  depends_on = [azurerm_mssql_server_extended_auditing_policy.this]
}

# Defender for SQL: alerts on SQL injection patterns, unusual logins and
# data exfiltration. Billing is enabled per subscription (see modules/defender).
resource "azurerm_mssql_server_security_alert_policy" "this" {
  # checkov:skip=CKV_AZURE_26: alerts are routed through Defender for Cloud security contacts and Log Analytics, not per-server email lists
  # checkov:skip=CKV_AZURE_27: Checkov 3.4.14 reads the azurerm 4 name email_account_admins; the azurerm 5 field email_account_admins_enabled is set below and checked by CKV2_DSB_2 in .checkov/
  resource_group_name          = var.resource_group_name
  server_name                  = azurerm_mssql_server.this.name
  state                        = "Enabled"
  email_account_admins_enabled = true
  email_addresses              = var.security_alert_emails
}
