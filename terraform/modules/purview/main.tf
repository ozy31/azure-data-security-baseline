# Microsoft Purview account: the Classify step of the baseline.
#
# Purview scans the lake and databases, finds personal data with built-in
# classifiers (names, emails, IBANs, national IDs) and builds the data map
# and lineage that erasure requests depend on (docs/runbooks/gdpr-erasure.md).
#
# Controls:
#   Restrict - public network access off, account private endpoint
#   Identity - system-assigned managed identity scans the sources; it gets
#              read-only data roles on each source, no keys or passwords
#   Monitor  - scan and data map audit logs to Log Analytics

resource "azurerm_purview_account" "this" {
  name                        = var.name
  location                    = var.location
  resource_group_name         = var.resource_group_name
  managed_resource_group_name = "${var.resource_group_name}-${var.name}-managed"

  public_network_enabled = false

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}

resource "azurerm_private_endpoint" "account" {
  name                = "${var.name}-account-pe"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id

  private_service_connection {
    name                           = "${var.name}-account-psc"
    private_connection_resource_id = azurerm_purview_account.this.id
    subresource_names              = ["account"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.private_dns_zone_id] # privatelink.purview.azure.com
  }

  tags = var.tags
}

# Scanning reads data to classify it, so the identity needs a data reader
# role on each source. Read only: the scanner never writes.
resource "azurerm_role_assignment" "scan_reader" {
  for_each = var.scan_storage_account_ids

  scope                = each.value
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = azurerm_purview_account.this.identity[0].principal_id
}

resource "azurerm_monitor_diagnostic_setting" "account" {
  name                       = "logs-to-law"
  target_resource_id         = azurerm_purview_account.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category_group = "allLogs"
  }
}
