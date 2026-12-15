output "initiative_id" {
  value = azurerm_management_group_policy_set_definition.data_security.id
}

output "assignment_id" {
  value = azurerm_management_group_policy_assignment.data_security.id
}
