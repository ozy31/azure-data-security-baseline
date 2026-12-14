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

run "no_lifecycle_policy_without_retention" {
  command = plan

  assert {
    condition     = length(azurerm_storage_management_policy.retention) == 0
    error_message = "No retention set means no lifecycle policy."
  }
}

run "raw_is_deleted_after_its_retention" {
  command = plan

  variables {
    zones = {
      raw     = { classification = "confidential", delete_after_days = 7 }
      curated = { classification = "internal" }
    }
  }

  assert {
    condition     = length(azurerm_storage_management_policy.retention[0].rule) == 1
    error_message = "Only zones with a retention get a rule."
  }

  assert {
    condition     = azurerm_storage_management_policy.retention[0].rule[0].filters[0].prefix_match == toset(["raw/"])
    error_message = "The rule is scoped to the raw container."
  }

  assert {
    condition     = azurerm_storage_management_policy.retention[0].rule[0].actions[0].base_blob[0].delete_after_days_since_modification_greater_than == 7
    error_message = "Raw files are deleted after 7 days."
  }
}

run "rejects_zero_retention" {
  command = plan

  variables {
    zones = { raw = { classification = "confidential", delete_after_days = 0 } }
  }

  expect_failures = [var.zones]
}
