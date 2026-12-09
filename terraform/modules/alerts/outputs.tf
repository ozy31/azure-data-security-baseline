output "action_group_id" {
  value = azurerm_monitor_action_group.security.id
}

output "rule_ids" {
  value = { for k, v in azurerm_monitor_scheduled_query_rules_alert_v2.this : k => v.id }
}
