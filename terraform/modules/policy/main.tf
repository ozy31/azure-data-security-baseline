# Data-security guardrails as an Azure Policy initiative.
#
# Every rule here mirrors a setting the modules already apply. The modules make
# the secure path the easy path; the policy catches anything created outside
# them (portal, other pipelines). The same rules run earlier in the PR via
# Checkov, so a violation is normally caught before it reaches Azure.
#
# Roll-out: assign with effect = "Audit", review compliance, fix or exempt,
# then switch to "Deny". See docs/adr/0003-policy-deny-after-audit.md.

locals {
  definitions = {
    for f in fileset("${path.module}/definitions", "*.json") :
    trimsuffix(f, ".json") => jsondecode(file("${path.module}/definitions/${f}"))
  }
}

resource "azurerm_policy_definition" "this" {
  for_each = local.definitions

  name                = "ds-${each.key}"
  policy_type         = "Custom"
  mode                = each.value.mode
  display_name        = each.value.displayName
  description         = each.value.description
  management_group_id = var.management_group_id
  parameters          = jsonencode(each.value.parameters)
  policy_rule         = jsonencode(each.value.policyRule)

  metadata = jsonencode({ category = "Data Security", version = "1.0.0" })
}

resource "azurerm_management_group_policy_set_definition" "data_security" {
  name                = "data-security-baseline"
  policy_type         = "Custom"
  display_name        = "Data security baseline"
  description         = "Encryption, network isolation and identity-only access for data services."
  management_group_id = var.management_group_id

  parameters = jsonencode({
    effect = {
      type          = "String"
      allowedValues = ["Audit", "Deny", "Disabled"]
      defaultValue  = "Audit"
    }
  })

  dynamic "policy_definition_reference" {
    for_each = azurerm_policy_definition.this
    content {
      policy_definition_id = policy_definition_reference.value.id
      reference_id         = policy_definition_reference.key
      parameter_values     = jsonencode({ effect = { value = "[parameters('effect')]" } })
    }
  }
}

resource "azurerm_management_group_policy_assignment" "data_security" {
  name                 = "data-security"
  display_name         = "Data security baseline (${var.effect})"
  management_group_id  = var.management_group_id
  policy_definition_id = azurerm_management_group_policy_set_definition.data_security.id
  enforce              = true

  parameters = jsonencode({ effect = { value = var.effect } })

  non_compliance_message {
    content = "This resource breaks the data security baseline. See https://github.com/ozy31/azure-data-security-baseline/blob/main/docs/controls.md"
  }
}
