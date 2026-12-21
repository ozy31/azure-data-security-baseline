# Detection rules on the audit logs the other modules send to Log Analytics.
#
# Logs nobody reads are not a control. Each rule below answers one question
# a data security team asks, and pages through one action group.

resource "azurerm_monitor_action_group" "security" {
  name                = "ag-${var.prefix}-data-security"
  resource_group_name = var.resource_group_name
  short_name          = "datasec"

  email_receiver {
    name                    = "security-team"
    email_address           = var.alert_email
    use_common_alert_schema = true
  }

  tags = var.tags
}

# The subscription activity log (control plane: who changed what) goes to the
# same workspace, so rules can join it with data plane logs. Without this the
# AzureActivity table stays empty.
data "azurerm_subscription" "current" {}

resource "azurerm_monitor_diagnostic_setting" "activity_log" {
  count = var.export_activity_log ? 1 : 0

  name                       = "activity-to-law"
  target_resource_id         = data.azurerm_subscription.current.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  dynamic "enabled_log" {
    for_each = ["Administrative", "Security", "Policy", "Alert"]
    content {
      category = enabled_log.value
    }
  }
}

locals {
  rules = {
    # Deleting or purging a CMK makes every dataset encrypted with it unreadable.
    "kv-key-delete" = {
      description = "A key or the vault was deleted, or a purge was attempted."
      severity    = 0
      threshold   = 0
      query       = <<-KQL
        AzureDiagnostics
        | where ResourceProvider == "MICROSOFT.KEYVAULT"
        | where OperationName in ("KeyDelete", "KeyPurge", "VaultDelete", "VaultPurge")
      KQL
    }

    # Many 403s on the vault: a misconfigured app, or someone probing.
    "kv-access-denied" = {
      description = "Spike of denied requests on Key Vault."
      severity    = 2
      threshold   = 20
      query       = <<-KQL
        AzureDiagnostics
        | where ResourceProvider == "MICROSOFT.KEYVAULT"
        | where httpStatusCode_d == 403
      KQL
    }

    # Shared keys and SAS are off, so 403s here mean a caller without RBAC.
    "storage-auth-failures" = {
      description = "Spike of unauthorised requests on storage."
      severity    = 2
      threshold   = 50
      query       = <<-KQL
        StorageBlobLogs
        | where StatusCode == 403
      KQL
    }

    # A valid identity reading far more blobs than usual: possible exfiltration.
    "storage-mass-read" = {
      description = "One identity read an unusual number of blobs in the window."
      severity    = 1
      threshold   = 0
      query       = <<-KQL
        StorageBlobLogs
        | where OperationName == "GetBlob" and StatusCode == 200
        | summarize reads = count() by RequesterObjectId
        | where reads > ${var.mass_read_threshold}
      KQL
    }

    # Entra-only auth means failed logins are tokens for principals without access.
    "sql-failed-logins" = {
      description = "Repeated failed logins on Azure SQL."
      severity    = 2
      threshold   = 10
      query       = <<-KQL
        AzureDiagnostics
        | where Category == "SQLSecurityAuditEvents"
        | where action_name_s has "LOGIN" and succeeded_s == "false"
      KQL
    }

    # Who can decrypt is decided by role assignments. A new grant outside the
    # pipeline (portal, CLI) is how access quietly widens.
    "role-assignment-change" = {
      description = "A role assignment was created or deleted."
      severity    = 2
      threshold   = 0
      query       = <<-KQL
        AzureActivity
        | where CategoryValue == "Administrative"
        | where OperationNameValue in~ ("MICROSOFT.AUTHORIZATION/ROLEASSIGNMENTS/WRITE", "MICROSOFT.AUTHORIZATION/ROLEASSIGNMENTS/DELETE")
        | where ActivityStatusValue == "Success"
      KQL
    }

    # Ransomware operators remove backups before they encrypt. Stopping
    # protection, deleting a policy or changing vault settings (immutability,
    # soft delete) outside the pipeline is the warning sign.
    "backup-protection-change" = {
      description = "Backup protection was removed or backup vault settings changed."
      severity    = 1
      threshold   = 0
      query       = <<-KQL
        AzureActivity
        | where OperationNameValue in~ ("MICROSOFT.DATAPROTECTION/BACKUPVAULTS/BACKUPINSTANCES/DELETE", "MICROSOFT.DATAPROTECTION/BACKUPVAULTS/BACKUPPOLICIES/DELETE", "MICROSOFT.DATAPROTECTION/BACKUPVAULTS/DELETE", "MICROSOFT.DATAPROTECTION/BACKUPVAULTS/WRITE")
        | where ActivityStatusValue == "Success"
      KQL
    }

    # The vault raises its own alert per failed job; this one catches a
    # pattern across vaults in the central workspace, where on-call looks.
    "backup-job-failures" = {
      description = "Backup jobs failed: recovery points are not being created."
      severity    = 2
      threshold   = 0
      query       = <<-KQL
        AddonAzureBackupJobs
        | where JobOperation == "Backup" and JobStatus == "Failed"
      KQL
    }

    # Deleting a diagnostic setting blinds every rule above. An attacker with
    # write access does this first.
    "diagnostic-setting-delete" = {
      description = "A diagnostic setting was deleted: logs from a resource stopped."
      severity    = 1
      threshold   = 0
      query       = <<-KQL
        AzureActivity
        | where OperationNameValue =~ "MICROSOFT.INSIGHTS/DIAGNOSTICSETTINGS/DELETE"
        | where ActivityStatusValue == "Success"
      KQL
    }
  }
}

resource "azurerm_monitor_scheduled_query_rules_alert_v2" "this" {
  for_each = local.rules

  name                 = "${var.prefix}-${each.key}"
  description          = each.value.description
  resource_group_name  = var.resource_group_name
  location             = var.location
  scopes               = [var.log_analytics_workspace_id]
  severity             = each.value.severity
  evaluation_frequency = "PT5M"
  window_duration      = "PT15M"

  criteria {
    query                   = each.value.query
    time_aggregation_method = "Count"
    threshold               = each.value.threshold
    operator                = "GreaterThan"

    failing_periods {
      minimum_failing_periods_to_trigger_alert = 1
      number_of_evaluation_periods             = 1
    }
  }

  action {
    action_groups = [azurerm_monitor_action_group.security.id]
  }

  tags = var.tags
}
