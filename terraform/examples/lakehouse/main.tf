# Lakehouse example: streaming ingest -> ADLS Gen2 zones -> Databricks -> SQL
# serving layer, all private, all Entra ID, all CMK.
#
#   producers --Kafka/OAUTHBEARER--> Event Hubs --> raw zone (ADLS Gen2)
#   Databricks (Unity Catalog, Access Connector) --> curated --> consumption
#   consumption --> Azure SQL (serving) --> BI / apps
#
# Like examples/complete it is validated in CI, not applied from this repo.

data "azurerm_client_config" "current" {}

resource "azurerm_resource_group" "this" {
  name     = "rg-${var.prefix}-lakehouse"
  location = var.location
}

resource "azurerm_log_analytics_workspace" "this" {
  name                = "law-${var.prefix}-lakehouse"
  location            = var.location
  resource_group_name = azurerm_resource_group.this.name
  sku                 = "PerGB2018"
  retention_in_days   = 90
}

resource "azurerm_virtual_network" "this" {
  name                = "vnet-${var.prefix}-lakehouse"
  location            = var.location
  resource_group_name = azurerm_resource_group.this.name
  address_space       = [var.address_space]
}

resource "azurerm_subnet" "private_endpoints" {
  name                 = "snet-private-endpoints"
  resource_group_name  = azurerm_resource_group.this.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [cidrsubnet(var.address_space, 4, 0)]

  private_endpoint_network_policies = "Enabled"
}

resource "azurerm_network_security_group" "private_endpoints" {
  name                = "nsg-${var.prefix}-private-endpoints"
  location            = var.location
  resource_group_name = azurerm_resource_group.this.name

  security_rule {
    name                       = "allow-from-vnet"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["443", "1433", "9093"] # HTTPS, SQL, Kafka
    source_address_prefix      = "VirtualNetwork"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "deny-all-inbound"
    priority                   = 4096
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "private_endpoints" {
  subnet_id                 = azurerm_subnet.private_endpoints.id
  network_security_group_id = azurerm_network_security_group.private_endpoints.id
}

# In a landing zone these live in the hub (see terraform-azure-landing-zone).
resource "azurerm_private_dns_zone" "zones" {
  for_each = toset([
    "privatelink.vaultcore.azure.net",
    "privatelink.blob.core.windows.net",
    "privatelink.dfs.core.windows.net",
    "privatelink.servicebus.windows.net",
    "privatelink.database.windows.net",
    "privatelink.azuredatabricks.net",
  ])

  name                = each.value
  resource_group_name = azurerm_resource_group.this.name
}

resource "azurerm_private_dns_zone_virtual_network_link" "links" {
  for_each = azurerm_private_dns_zone.zones

  name                  = "link-${azurerm_virtual_network.this.name}"
  resource_group_name   = azurerm_resource_group.this.name
  private_dns_zone_name = each.value.name
  virtual_network_id    = azurerm_virtual_network.this.id
}

module "key_vault" {
  source = "../../modules/key-vault"

  name                       = "kv-${var.prefix}-lake"
  location                   = var.location
  resource_group_name        = azurerm_resource_group.this.name
  private_endpoint_subnet_id = azurerm_subnet.private_endpoints.id
  private_dns_zone_id        = azurerm_private_dns_zone.zones["privatelink.vaultcore.azure.net"].id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  deployer_object_id         = data.azurerm_client_config.current.object_id
  key_names                  = ["lake-cmk", "eventhubs-cmk", "sql-cmk"]
}

module "lake_storage" {
  source = "../../modules/storage"

  name                       = "st${var.prefix}lake"
  location                   = var.location
  resource_group_name        = azurerm_resource_group.this.name
  hns_enabled                = true
  key_vault_id               = module.key_vault.id
  cmk_versionless_key_id     = module.key_vault.versionless_key_ids["lake-cmk"]
  private_endpoint_subnet_id = azurerm_subnet.private_endpoints.id
  private_dns_zone_id        = azurerm_private_dns_zone.zones["privatelink.blob.core.windows.net"].id
  private_dns_zone_id_dfs    = azurerm_private_dns_zone.zones["privatelink.dfs.core.windows.net"].id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
}

module "data_lake" {
  source = "../../modules/data-lake"

  storage_account_id   = module.lake_storage.id
  storage_account_name = module.lake_storage.name

  zones = {
    raw = {
      classification   = "confidential"
      writer_group_ids = [var.ingestion_group_object_id]
    }
    curated = {
      classification   = "internal"
      reader_group_ids = [var.engineering_group_object_id]
    }
    consumption = {
      classification   = "internal"
      reader_group_ids = [var.analyst_group_object_id]
    }
  }
}

module "event_hubs" {
  source = "../../modules/event-hubs"

  name                       = "evh-${var.prefix}-ingest"
  location                   = var.location
  resource_group_name        = azurerm_resource_group.this.name
  key_vault_id               = module.key_vault.id
  cmk_versionless_key_id     = module.key_vault.versionless_key_ids["eventhubs-cmk"]
  private_endpoint_subnet_id = azurerm_subnet.private_endpoints.id
  private_dns_zone_id        = azurerm_private_dns_zone.zones["privatelink.servicebus.windows.net"].id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id

  topics = {
    orders = { partitions = 8 }
  }
}

module "databricks" {
  source = "../../modules/databricks"

  name                       = "dbw-${var.prefix}"
  location                   = var.location
  resource_group_name        = azurerm_resource_group.this.name
  vnet_id                    = azurerm_virtual_network.this.id
  vnet_name                  = azurerm_virtual_network.this.name
  vnet_resource_group_name   = azurerm_resource_group.this.name
  host_subnet_cidr           = cidrsubnet(var.address_space, 4, 2)
  container_subnet_cidr      = cidrsubnet(var.address_space, 4, 3)
  private_endpoint_subnet_id = azurerm_subnet.private_endpoints.id
  private_dns_zone_id        = azurerm_private_dns_zone.zones["privatelink.azuredatabricks.net"].id
  lake_container_ids         = values(module.data_lake.container_ids)
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
}

module "sql" {
  source = "../../modules/sql"

  name                       = "sql-${var.prefix}-serving"
  location                   = var.location
  resource_group_name        = azurerm_resource_group.this.name
  key_vault_id               = module.key_vault.id
  cmk_versionless_key_id     = module.key_vault.versionless_key_ids["sql-cmk"]
  admin_group_object_id      = var.db_admin_group_object_id
  admin_group_name           = var.db_admin_group_name
  private_endpoint_subnet_id = azurerm_subnet.private_endpoints.id
  private_dns_zone_id        = azurerm_private_dns_zone.zones["privatelink.database.windows.net"].id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
}

module "defender" {
  source = "../../modules/defender"

  security_contact_email = var.security_email
}

module "alerts" {
  source = "../../modules/alerts"

  prefix                     = var.prefix
  location                   = var.location
  resource_group_name        = azurerm_resource_group.this.name
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  alert_email                = var.security_email
}
