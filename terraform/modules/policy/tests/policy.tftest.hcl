# Plan-only tests with a mocked provider: no Azure credentials, no cost.

mock_provider "azurerm" {}

variables {
  management_group_id = "/providers/Microsoft.Management/managementGroups/mg-landing-zones"
}

run "every_definition_file_is_in_the_initiative" {
  command = plan

  assert {
    condition     = length(azurerm_policy_definition.this) == length(fileset("${path.module}/definitions", "*.json"))
    error_message = "Every JSON file under definitions/ becomes a policy definition."
  }

  assert {
    condition     = length(azurerm_management_group_policy_set_definition.data_security.policy_definition_reference) == length(azurerm_policy_definition.this)
    error_message = "Every definition is referenced by the initiative."
  }

  assert {
    condition     = alltrue([for k, d in azurerm_policy_definition.this : d.name == "ds-${k}"])
    error_message = "Definitions keep the ds- prefix."
  }
}

run "rollout_starts_in_audit" {
  command = plan

  assert {
    condition     = jsondecode(azurerm_management_group_policy_assignment.data_security.parameters).effect.value == "Audit"
    error_message = "The default effect is Audit; Deny comes after review (ADR 0003)."
  }

  assert {
    condition     = azurerm_management_group_policy_assignment.data_security.enforce == true
    error_message = "The assignment is enforced."
  }
}

run "rejects_unknown_effect" {
  command = plan

  variables {
    effect = "Block"
  }

  expect_failures = [var.effect]
}

run "initiative_is_scoped_to_the_management_group" {
  command = plan

  assert {
    condition     = azurerm_management_group_policy_set_definition.data_security.management_group_id == var.management_group_id
    error_message = "The initiative lives at the management group, so every subscription below inherits it."
  }

  assert {
    condition     = alltrue([for d in azurerm_policy_definition.this : d.management_group_id == var.management_group_id])
    error_message = "Definitions sit at the same scope as the initiative that references them."
  }
}
