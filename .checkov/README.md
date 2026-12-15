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
