# Custom Checkov checks

Checkov's built-in Azure checks trail the azurerm provider. After the move to
azurerm 5, two built-in checks read argument names that no longer exist, so they
fail on correct code. Each one is skipped inline with a reason, and the check
here enforces the same control on the new argument name, so coverage is kept,
not dropped.

| Custom check | Replaces | Field it reads |
|---|---|---|
| CKV2_DSB_1 | CKV_AZURE_59 | `azurerm_storage_account.public_network_access` |
| CKV2_DSB_2 | CKV_AZURE_27 | `azurerm_mssql_server_security_alert_policy.email_account_admins_enabled` |

Remove a custom check and its inline skip once the pinned Checkov version
reads the new field.

## Checks with no built-in equivalent

Checkov has no built-in checks for Azure Backup vaults. These keep the pull
request layer level with the policy initiative:

| Custom check | Field it reads | Policy that enforces the same |
|---|---|---|
| CKV2_DSB_3 | `azurerm_data_protection_backup_vault.immutability` in `Unlocked`, `Locked` | `backup-vault-immutability` |
| CKV2_DSB_4 | `azurerm_data_protection_backup_vault.soft_delete` in `On`, `AlwaysOn` | `backup-vault-soft-delete` |

`"On"` is quoted in the YAML on purpose: unquoted, YAML 1.1 reads it as a
boolean and the check would never match.

These stay until Checkov ships equivalent built-in checks.
