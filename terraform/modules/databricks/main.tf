# Azure Databricks workspace with no public surface.
#
# Databricks is split like AKS: Databricks runs the control plane (web UI,
# REST API, job scheduler); clusters run in a data plane inside our VNet.
#
# Controls (see docs/controls.md):
#   Restrict - VNet injection (clusters in our subnets, under our NSGs),
#              Secure Cluster Connectivity (no public IPs on cluster nodes),
#              front-end private endpoint for UI/API, public network access off
#   Identity - Access Connector (managed identity) for Unity Catalog to reach
#              ADLS Gen2: no storage keys or service principal secrets in notebooks
#   Encrypt  - infrastructure (double) encryption on DBFS root, optional CMK
#              for managed services and managed disks
#   Govern   - Premium SKU, required for Unity Catalog (grants, row filters,
#              column masks, lineage) and audit logs
#   Monitor  - workspace diagnostic logs to Log Analytics

resource "azurerm_subnet" "host" {
  name                 = "snet-${var.name}-host"
  resource_group_name  = var.vnet_resource_group_name
  virtual_network_name = var.vnet_name
  address_prefixes     = [var.host_subnet_cidr]

  delegation {
    name = "databricks"
    service_delegation {
      name = "Microsoft.Databricks/workspaces"
      actions = [
        "Microsoft.Network/virtualNetworks/subnets/join/action",
        "Microsoft.Network/virtualNetworks/subnets/prepareNetworkPolicies/action",
        "Microsoft.Network/virtualNetworks/subnets/unprepareNetworkPolicies/action",
      ]
    }
  }
}

resource "azurerm_subnet" "container" {
  name                 = "snet-${var.name}-container"
  resource_group_name  = var.vnet_resource_group_name
  virtual_network_name = var.vnet_name
  address_prefixes     = [var.container_subnet_cidr]

  delegation {
    name = "databricks"
    service_delegation {
      name = "Microsoft.Databricks/workspaces"
      actions = [
        "Microsoft.Network/virtualNetworks/subnets/join/action",
        "Microsoft.Network/virtualNetworks/subnets/prepareNetworkPolicies/action",
        "Microsoft.Network/virtualNetworks/subnets/unprepareNetworkPolicies/action",
      ]
    }
  }
}

# Databricks manages the rules it needs inside this NSG. With
# NoAzureDatabricksRules it adds none for the public control plane path,
# because traffic to the control plane goes through private endpoints.
resource "azurerm_network_security_group" "databricks" {
  name                = "nsg-${var.name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_subnet_network_security_group_association" "host" {
  subnet_id                 = azurerm_subnet.host.id
  network_security_group_id = azurerm_network_security_group.databricks.id
}

resource "azurerm_subnet_network_security_group_association" "container" {
  subnet_id                 = azurerm_subnet.container.id
  network_security_group_id = azurerm_network_security_group.databricks.id
}

resource "azurerm_databricks_workspace" "this" {
  # checkov:skip=CKV2_AZURE_48: business data lives in our ADLS Gen2 (CMK) through Unity Catalog, not in the DBFS root; DBFS root has double encryption (docs/tradeoffs.md)
  name                        = var.name
  location                    = var.location
  resource_group_name         = var.resource_group_name
  sku                         = "premium"
  managed_resource_group_name = "${var.resource_group_name}-${var.name}-managed"

  public_network_access_enabled         = false
  network_security_group_rules_required = "NoAzureDatabricksRules"
  infrastructure_encryption_enabled     = true

  managed_services_cmk_key_vault_key_id               = var.managed_services_cmk_key_id
  managed_disk_cmk_key_vault_key_id                   = var.managed_disk_cmk_key_id
  managed_disk_cmk_rotation_to_latest_version_enabled = var.managed_disk_cmk_key_id == null ? null : true

  custom_parameters {
    no_public_ip                                         = true # Secure Cluster Connectivity
    virtual_network_id                                   = var.vnet_id
    public_subnet_name                                   = azurerm_subnet.host.name
    private_subnet_name                                  = azurerm_subnet.container.name
    public_subnet_network_security_group_association_id  = azurerm_subnet_network_security_group_association.host.id
    private_subnet_network_security_group_association_id = azurerm_subnet_network_security_group_association.container.id
  }

  tags = var.tags

  lifecycle {
    prevent_destroy = true # notebooks, jobs and workspace config live here
  }
}

# Front-end private endpoint: users and CI reach the UI and REST API privately.
resource "azurerm_private_endpoint" "ui_api" {
  name                = "${var.name}-ui-api-pe"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id

  private_service_connection {
    name                           = "${var.name}-ui-api-psc"
    private_connection_resource_id = azurerm_databricks_workspace.this.id
    subresource_names              = ["databricks_ui_api"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.private_dns_zone_id] # privatelink.azuredatabricks.net
  }

  tags = var.tags
}

# Unity Catalog reaches ADLS Gen2 through this managed identity. Nobody
# copies a storage key or a service principal secret into a notebook.
resource "azurerm_databricks_access_connector" "this" {
  name                = "${var.name}-ac"
  location            = var.location
  resource_group_name = var.resource_group_name

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}

resource "azurerm_role_assignment" "access_connector" {
  for_each = toset(var.lake_container_ids)

  scope                = each.value
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_databricks_access_connector.this.identity[0].principal_id
}

resource "azurerm_monitor_diagnostic_setting" "workspace" {
  name                       = "logs-to-law"
  target_resource_id         = azurerm_databricks_workspace.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category_group = "allLogs"
  }
}
