# Backup vault for sensitive data: the Recover step that survives ransomware.
#
# Versioning, soft delete and PITR in the data services protect against
# mistakes. They do not protect against someone with owner rights on the
# storage account or the server, because that person can delete the
# resource and its built-in backups together. A separate vault with
# immutability and soft delete keeps a copy that the same identity cannot
# remove early.
#
# Controls:
#   Encrypt  - backup data encrypted with a CMK from Key Vault (versionless
#              key, so rotation is automatic), not only the platform key
#   Recover  - immutable vault (Unlocked, then Locked), soft delete that
#              cannot be skipped, geo-redundant copies by default
#   Approve  - optional Resource Guard: critical operations need a second
#              person from another subscription (multi-user authorization)
#   Monitor  - backup jobs, policies and protected items to Log Analytics

resource "azurerm_data_protection_backup_vault" "this" {
  name                = var.name
  location            = var.location
  resource_group_name = var.resource_group_name
  datastore_type      = "VaultStore"
  redundancy          = var.redundancy

  # Restore into the paired region when the primary is down. Only possible
  # with geo-redundant storage.
  cross_region_restore_enabled = var.redundancy == "GeoRedundant"

  immutability               = var.immutability
  soft_delete                = "On"
  retention_duration_in_days = var.soft_delete_days

  alerts_for_all_job_failures_enabled = true

  # The vault reads the protected resources and the CMK as itself: no keys.
  identity {
    type = "SystemAssigned"
  }

  tags = var.tags

  lifecycle {
    prevent_destroy = true
  }
}

# Multi-user authorization: the guard lives in a subscription the backup
# admins do not control, so a single compromised admin cannot weaken the
# vault on their own (docs/adr/0008-multi-user-authorization-for-backups.md).
resource "azurerm_data_protection_backup_vault_resource_guard_association" "this" {
  count = var.resource_guard_id == null ? 0 : 1

  data_protection_backup_vault_id   = azurerm_data_protection_backup_vault.this.id
  data_protection_resource_guard_id = var.resource_guard_id
}

# Least privilege: the vault identity can only wrap/unwrap with keys in this
# Key Vault. Backups are copies of the data, so they get the same CMK
# treatment as the data itself (docs/adr/0001-customer-managed-keys.md).
resource "azurerm_role_assignment" "cmk_crypto_user" {
  scope                = var.key_vault_id
  role_definition_name = "Key Vault Crypto Service Encryption User"
  principal_id         = azurerm_data_protection_backup_vault.this.identity[0].principal_id
}

resource "azurerm_data_protection_backup_vault_customer_managed_key" "this" {
  data_protection_backup_vault_id = azurerm_data_protection_backup_vault.this.id
  key_vault_key_id                = var.cmk_versionless_key_id

  depends_on = [azurerm_role_assignment.cmk_crypto_user]
}

resource "azurerm_monitor_diagnostic_setting" "vault" {
  name                       = "logs-to-law"
  target_resource_id         = azurerm_data_protection_backup_vault.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category_group = "allLogs"
  }
}

# Blob: operational backup restores inside the account (fast, but deleted
# with the account); the vaulted copy lives here and survives that.
resource "azurerm_data_protection_backup_policy_blob_storage" "this" {
  count = length(var.blob_backups) > 0 ? 1 : 0

  name                                   = "${var.name}-blob"
  vault_id                               = azurerm_data_protection_backup_vault.this.id
  operational_default_retention_duration = var.blob_operational_retention
  vault_default_retention_duration       = var.blob_vault_retention
  backup_repeating_time_intervals        = ["R/2026-01-01T02:00:00+00:00/P1D"]
  time_zone                              = "UTC"
}

# The vault reads blobs as itself: shared keys are off on every account.
resource "azurerm_role_assignment" "blob_backup" {
  for_each = var.blob_backups

  scope                = each.value.storage_account_id
  role_definition_name = "Storage Account Backup Contributor"
  principal_id         = azurerm_data_protection_backup_vault.this.identity[0].principal_id
}

resource "azurerm_data_protection_backup_instance_blob_storage" "this" {
  for_each = var.blob_backups

  name                            = "${var.name}-${each.key}"
  location                        = var.location
  vault_id                        = azurerm_data_protection_backup_vault.this.id
  storage_account_id              = each.value.storage_account_id
  storage_account_container_names = each.value.container_names
  backup_policy_id                = azurerm_data_protection_backup_policy_blob_storage.this[0].id

  depends_on = [azurerm_role_assignment.blob_backup]
}

# ADLS Gen2: blob operational backup does not support hierarchical
# namespace, so lake accounts use the dedicated data lake vaulted backup.
resource "azurerm_data_protection_backup_policy_data_lake_storage" "this" {
  count = length(var.data_lake_backups) > 0 ? 1 : 0

  name                            = "${var.name}-lake"
  data_protection_backup_vault_id = azurerm_data_protection_backup_vault.this.id
  backup_schedule                 = ["R/2026-01-01T03:00:00+00:00/P1D"]
  default_retention_duration      = var.data_lake_vault_retention
  time_zone                       = "UTC"
}

resource "azurerm_role_assignment" "data_lake_backup" {
  for_each = var.data_lake_backups

  scope                = each.value.storage_account_id
  role_definition_name = "Storage Account Backup Contributor"
  principal_id         = azurerm_data_protection_backup_vault.this.identity[0].principal_id
}

resource "azurerm_data_protection_backup_instance_data_lake_storage" "this" {
  for_each = var.data_lake_backups

  name                               = "${var.name}-${each.key}"
  location                           = var.location
  data_protection_backup_vault_id    = azurerm_data_protection_backup_vault.this.id
  storage_account_id                 = each.value.storage_account_id
  storage_container_names            = each.value.container_names
  backup_policy_data_lake_storage_id = azurerm_data_protection_backup_policy_data_lake_storage.this[0].id

  depends_on = [azurerm_role_assignment.data_lake_backup]
}

# PostgreSQL: the server keeps 35 days of PITR, but it goes with the server.
# Weekly long-term copies go to the vault.
resource "azurerm_data_protection_backup_policy_postgresql_flexible_server" "this" {
  count = length(var.postgres_backups) > 0 ? 1 : 0

  name                            = "${var.name}-psql"
  vault_id                        = azurerm_data_protection_backup_vault.this.id
  backup_repeating_time_intervals = ["R/2026-01-04T02:00:00+00:00/P1W"]
  time_zone                       = "UTC"

  default_retention_rule {
    life_cycle {
      data_store_type = "VaultStore"
      duration        = var.postgres_vault_retention
    }
  }
}

# Two grants, both read-only on the data: the backup role on the server and
# Reader on its resource group, which the backup service needs to discover it.
resource "azurerm_role_assignment" "postgres_backup" {
  for_each = var.postgres_backups

  scope                = each.value.server_id
  role_definition_name = "PostgreSQL Flexible Server Long Term Retention Backup Role"
  principal_id         = azurerm_data_protection_backup_vault.this.identity[0].principal_id
}

resource "azurerm_role_assignment" "postgres_rg_reader" {
  for_each = var.postgres_backups

  scope                = each.value.resource_group_id
  role_definition_name = "Reader"
  principal_id         = azurerm_data_protection_backup_vault.this.identity[0].principal_id
}

resource "azurerm_data_protection_backup_instance_postgresql_flexible_server" "this" {
  for_each = var.postgres_backups

  name             = "${var.name}-${each.key}"
  location         = var.location
  vault_id         = azurerm_data_protection_backup_vault.this.id
  server_id        = each.value.server_id
  backup_policy_id = azurerm_data_protection_backup_policy_postgresql_flexible_server.this[0].id

  depends_on = [azurerm_role_assignment.postgres_backup, azurerm_role_assignment.postgres_rg_reader]
}
