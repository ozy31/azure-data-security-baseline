mock_provider "azurerm" {}

variables {
  storage_account_id   = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.Storage/storageAccounts/stdemolake"
  storage_account_name = "stdemolake"
  zones = {
    raw     = { classification = "confidential", writer_group_ids = ["11111111-1111-1111-1111-111111111111"] }
    curated = { classification = "internal", reader_group_ids = ["22222222-2222-2222-2222-222222222222"] }
  }
}

run "access_is_per_container_and_group" {
  command = plan

  assert {
    condition     = length(azurerm_role_assignment.zone) == 2
    error_message = "One role assignment per group per zone."
  }

  assert {
    condition     = azurerm_role_assignment.zone["raw-writer-11111111-1111-1111-1111-111111111111"].role_definition_name == "Storage Blob Data Contributor"
    error_message = "Writers get Contributor on their zone only."
  }

  assert {
    condition     = alltrue([for r in azurerm_role_assignment.zone : r.principal_type == "Group"])
    error_message = "Access goes to groups, never to individual users."
  }

  assert {
    condition     = alltrue([for c in azurerm_storage_container.zone : c.container_access_type == "private"])
    error_message = "Containers are never public."
  }
}

run "rejects_unknown_classification" {
  command = plan

  variables {
    zones = { raw = { classification = "secret-ish" } }
  }

  expect_failures = [var.zones]
}
