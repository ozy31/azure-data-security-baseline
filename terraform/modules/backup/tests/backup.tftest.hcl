# Plan-only tests with a mocked provider: no Azure credentials, no cost.

mock_provider "azurerm" {}

variables {
  name                       = "bv-demo"
  location                   = "westeurope"
  resource_group_name        = "rg-demo"
  key_vault_id               = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.KeyVault/vaults/kv-demo"
  cmk_versionless_key_id     = "https://kv-demo.vault.azure.net/keys/backup-cmk"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.OperationalInsights/workspaces/law"
  blob_backups = {
    data = {
      storage_account_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Storage/storageAccounts/stdemodata"
      container_names    = ["raw", "curated"]
    }
  }
  data_lake_backups = {
    lake = {
      storage_account_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Storage/storageAccounts/stdemolake"
      container_names    = ["raw", "curated", "consumption"]
    }
  }
  postgres_backups = {
    app = {
      server_id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.DBforPostgreSQL/flexibleServers/psql-demo"
      resource_group_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo"
    }
  }
}

run "vault_is_immutable_with_soft_delete" {
  command = plan

  assert {
    condition     = azurerm_data_protection_backup_vault.this.immutability == "Unlocked"
    error_message = "Immutability starts Unlocked and is locked after review."
  }

  assert {
    condition     = azurerm_data_protection_backup_vault.this.soft_delete == "On"
    error_message = "Soft delete keeps deleted backups recoverable."
  }

  assert {
    condition     = azurerm_data_protection_backup_vault.this.cross_region_restore_enabled == true
    error_message = "Geo-redundant vaults can restore in the paired region."
  }
}

run "immutability_cannot_be_disabled" {
  command = plan

  variables {
    immutability = "Disabled"
  }

  expect_failures = [var.immutability]
}

run "soft_delete_window_is_bounded" {
  command = plan

  variables {
    soft_delete_days = 7
  }

  expect_failures = [var.soft_delete_days]
}

run "local_redundancy_turns_off_cross_region_restore" {
  command = plan

  variables {
    redundancy = "LocallyRedundant"
  }

  assert {
    condition     = azurerm_data_protection_backup_vault.this.cross_region_restore_enabled == false
    error_message = "Cross-region restore needs geo-redundant storage."
  }
}

run "vault_uses_its_own_identity_and_a_cmk" {
  command = plan

  assert {
    condition     = azurerm_data_protection_backup_vault.this.identity[0].type == "SystemAssigned"
    error_message = "The vault reads data and keys as a managed identity."
  }

  assert {
    condition     = azurerm_role_assignment.cmk_crypto_user.role_definition_name == "Key Vault Crypto Service Encryption User"
    error_message = "The vault can only wrap and unwrap with the CMK."
  }

  assert {
    condition     = azurerm_data_protection_backup_vault_customer_managed_key.this.key_vault_key_id == var.cmk_versionless_key_id
    error_message = "A versionless key ID keeps rotation automatic."
  }
}

run "each_protected_resource_gets_least_privilege" {
  command = plan

  assert {
    condition     = azurerm_role_assignment.blob_backup["data"].role_definition_name == "Storage Account Backup Contributor"
    error_message = "Blob backup uses the backup role, not a data owner role."
  }

  assert {
    condition     = azurerm_role_assignment.postgres_backup["app"].role_definition_name == "PostgreSQL Flexible Server Long Term Retention Backup Role"
    error_message = "PostgreSQL backup uses the LTR backup role."
  }

  assert {
    condition     = azurerm_role_assignment.postgres_rg_reader["app"].role_definition_name == "Reader"
    error_message = "Reader on the resource group, nothing wider."
  }
}

run "retention_defaults" {
  command = plan

  assert {
    condition     = azurerm_data_protection_backup_policy_blob_storage.this[0].vault_default_retention_duration == "P90D"
    error_message = "Vaulted blob copies are kept 90 days by default."
  }

  assert {
    condition     = azurerm_data_protection_backup_policy_postgresql_flexible_server.this[0].default_retention_rule[0].life_cycle[0].duration == "P12M"
    error_message = "Weekly PostgreSQL copies are kept 12 months by default."
  }
}

run "no_policies_without_protected_resources" {
  command = plan

  variables {
    blob_backups      = {}
    data_lake_backups = {}
    postgres_backups  = {}
  }

  assert {
    condition     = length(azurerm_data_protection_backup_policy_blob_storage.this) == 0 && length(azurerm_data_protection_backup_policy_data_lake_storage.this) == 0 && length(azurerm_data_protection_backup_policy_postgresql_flexible_server.this) == 0
    error_message = "Policies are only created when something uses them."
  }
}

run "no_resource_guard_by_default" {
  command = plan

  assert {
    condition     = length(azurerm_data_protection_backup_vault_resource_guard_association.this) == 0
    error_message = "Labs run without a second subscription; the guard is opt-in."
  }
}

run "resource_guard_is_associated_when_given" {
  command = plan

  variables {
    resource_guard_id = "/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg-security/providers/Microsoft.DataProtection/resourceGuards/rg-backup"
  }

  assert {
    condition     = azurerm_data_protection_backup_vault_resource_guard_association.this[0].data_protection_resource_guard_id == var.resource_guard_id
    error_message = "The vault is protected by the guard from the security subscription."
  }
}

run "lake_zones_are_vaulted_daily" {
  command = plan

  assert {
    condition     = azurerm_data_protection_backup_instance_data_lake_storage.this["lake"].storage_container_names == toset(["raw", "curated", "consumption"])
    error_message = "Every listed lake zone is copied to the vault."
  }

  assert {
    condition     = azurerm_data_protection_backup_policy_data_lake_storage.this[0].default_retention_duration == "P30D"
    error_message = "Lake copies are kept 30 days by default."
  }

  assert {
    condition     = azurerm_role_assignment.data_lake_backup["lake"].role_definition_name == "Storage Account Backup Contributor"
    error_message = "The vault reads the lake with the backup role only."
  }
}
