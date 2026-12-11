# Plan-only tests with a mocked provider: no Azure credentials, no cost.

mock_provider "azurerm" {}

variables {
  key_vault_id         = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.KeyVault/vaults/kv-demo-cust"
  customer_ids         = ["c-1001", "c-1002"]
  app_principal_ids    = ["66666666-6666-6666-6666-666666666666"]
  erasure_principal_id = "77777777-7777-7777-7777-777777777777"
}

run "one_wrap_only_key_per_customer" {
  command = plan

  assert {
    condition     = length(azurerm_key_vault_key.customer) == 2
    error_message = "One key per customer."
  }

  assert {
    condition     = azurerm_key_vault_key.customer["c-1001"].name == "cust-c-1001"
    error_message = "Key names are derived from the opaque customer ID."
  }

  assert {
    condition     = alltrue([for k in azurerm_key_vault_key.customer : toset(k.key_opts) == toset(["wrapKey", "unwrapKey"])])
    error_message = "Customer keys only wrap and unwrap DEKs."
  }
}

run "app_cannot_delete_keys" {
  command = plan

  assert {
    condition     = alltrue([for r in azurerm_role_assignment.app_crypto_user : r.role_definition_name == "Key Vault Crypto User"])
    error_message = "The app gets Crypto User only."
  }

  assert {
    condition     = azurerm_role_assignment.erasure_crypto_officer[0].principal_id == var.erasure_principal_id
    error_message = "Only the erasure pipeline gets Crypto Officer."
  }
}

run "rejects_email_as_customer_id" {
  command = plan

  variables {
    customer_ids = ["jane.doe@example.com"]
  }

  expect_failures = [var.customer_ids]
}
