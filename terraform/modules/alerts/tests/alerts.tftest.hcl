# Plan-only tests with a mocked provider: no Azure credentials, no cost.

mock_provider "azurerm" {
  mock_data "azurerm_subscription" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000"
    }
  }
}

variables {
  prefix                     = "demo"
  location                   = "westeurope"
  resource_group_name        = "rg-demo"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-demo/providers/Microsoft.OperationalInsights/workspaces/law"
  alert_email                = "security@example.com"
}

run "every_rule_pages_the_security_team" {
  command = plan

  assert {
    condition     = length(azurerm_monitor_scheduled_query_rules_alert_v2.this) == 9
    error_message = "Nine detection rules: key delete, vault 403s, storage 403s, mass read, SQL failed logins, role changes, backup protection removed, backup job failures, logging switched off."
  }

  assert {
    condition     = alltrue([for r in azurerm_monitor_scheduled_query_rules_alert_v2.this : contains(r.scopes, var.log_analytics_workspace_id)])
    error_message = "Rules query the central workspace."
  }
}

run "key_deletion_is_sev0_on_first_event" {
  command = plan

  assert {
    condition     = azurerm_monitor_scheduled_query_rules_alert_v2.this["kv-key-delete"].severity == 0
    error_message = "Deleting a CMK is the most severe event: data becomes unreadable."
  }

  assert {
    condition     = azurerm_monitor_scheduled_query_rules_alert_v2.this["kv-key-delete"].criteria[0].threshold == 0
    error_message = "One key deletion is enough to page."
  }
}

run "mass_read_threshold_is_tunable" {
  command = plan

  variables {
    mass_read_threshold = 1200
  }

  assert {
    condition     = strcontains(azurerm_monitor_scheduled_query_rules_alert_v2.this["storage-mass-read"].criteria[0].query, "reads > 1200")
    error_message = "The mass-read threshold comes from the variable."
  }
}

run "activity_log_reaches_the_workspace" {
  command = plan

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.activity_log) == 1
    error_message = "The activity log is exported by default."
  }

  assert {
    condition     = contains([for l in azurerm_monitor_diagnostic_setting.activity_log[0].enabled_log : l.category], "Administrative")
    error_message = "Administrative events (role assignments, deletes) are exported."
  }
}

run "losing_logs_is_sev1" {
  command = plan

  assert {
    condition     = azurerm_monitor_scheduled_query_rules_alert_v2.this["diagnostic-setting-delete"].severity == 1
    error_message = "A deleted diagnostic setting blinds detection and pages at sev 1."
  }
}

run "backup_removal_pages_on_first_event" {
  command = plan

  assert {
    condition     = azurerm_monitor_scheduled_query_rules_alert_v2.this["backup-protection-change"].criteria[0].threshold == 0
    error_message = "One removed backup instance is enough to page."
  }

  assert {
    condition     = strcontains(azurerm_monitor_scheduled_query_rules_alert_v2.this["backup-protection-change"].criteria[0].query, "BACKUPINSTANCES/DELETE")
    error_message = "Stopping protection on a resource is covered."
  }
}

run "failed_backup_jobs_are_visible" {
  command = plan

  assert {
    condition     = strcontains(azurerm_monitor_scheduled_query_rules_alert_v2.this["backup-job-failures"].criteria[0].query, "JobStatus == \"Failed\"")
    error_message = "Failed backup jobs reach on-call through the central workspace."
  }
}
