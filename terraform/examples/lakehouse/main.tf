# Lakehouse example: streaming ingest -> ADLS Gen2 zones -> Databricks -> SQL
# serving layer, all private, all Entra ID, all CMK.
#
#   producers --Kafka/OAUTHBEARER--> Event Hubs --> raw zone (ADLS Gen2)
#   Databricks (Unity Catalog, Access Connector) --> curated --> consumption
#   consumption --> Azure SQL (serving) --> BI / apps
#   Purview scans the lake: PII classification + lineage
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

# In a landing zone the hub owns these zones (see terraform-azure-landing-zone)
# and links them to each spoke; here one VNet stands in for both.
module "private_dns" {
  source = "../../modules/private-dns"

  resource_group_name = azurerm_resource_group.this.name
  services            = ["vault", "blob", "dfs", "servicebus", "sql", "databricks", "purview"]
  vnet_ids            = { lakehouse = azurerm_virtual_network.this.id }
}

module "key_vault" {
  source = "../../modules/key-vault"

  name                       = "kv-${var.prefix}-lake"
  location                   = var.location
  resource_group_name        = azurerm_resource_group.this.name
  private_endpoint_subnet_id = azurerm_subnet.private_endpoints.id
  private_dns_zone_id        = module.private_dns.zone_ids["vault"]
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  deployer_object_id         = data.azurerm_client_config.current.object_id
  key_names                  = ["lake-cmk", "eventhubs-cmk", "sql-cmk", "backup-cmk"]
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
  private_dns_zone_id        = module.private_dns.zone_ids["blob"]
  private_dns_zone_id_dfs    = module.private_dns.zone_ids["dfs"]
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
}

module "data_lake" {
  source = "../../modules/data-lake"

  storage_account_id   = module.lake_storage.id
  storage_account_name = module.lake_storage.name

  zones = {
    raw = {
      classification    = "confidential"
      writer_group_ids  = [var.ingestion_group_object_id]
      delete_after_days = 7 # deleted once the curated copy is verified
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

# Lake zones go to the immutable vault. raw is left out on purpose: it is
# deleted after 7 days by design (storage limitation), and a 30-day copy
# would quietly undo that. Curated is rebuilt from raw only within that
# window, so curated and consumption are what need a copy.
module "backup" {
  source = "../../modules/backup"

  name                       = "bv-${var.prefix}-lake"
  location                   = var.location
  resource_group_name        = azurerm_resource_group.this.name
  key_vault_id               = module.key_vault.id
  cmk_versionless_key_id     = module.key_vault.versionless_key_ids["backup-cmk"]
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id

  data_lake_backups = {
    lake = {
      storage_account_id = module.lake_storage.id
      container_names    = [for z in keys(module.data_lake.container_ids) : z if z != "raw"]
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
  private_dns_zone_id        = module.private_dns.zone_ids["servicebus"]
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
  private_dns_zone_id        = module.private_dns.zone_ids["databricks"]
  lake_container_ids         = values(module.data_lake.container_ids)
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
}

module "sql" {
  source = "../../modules/sql"

  name                       = "sql-${var.prefix}-serving"
  location                   = var.location
  resource_group_name        = azurerm_resource_group.this.name
  key_vault_id               = module.key_vault.id
  cmk_key_id                 = module.key_vault.key_ids["sql-cmk"]
  admin_group_object_id      = var.db_admin_group_object_id
  admin_group_name           = var.db_admin_group_name
  private_endpoint_subnet_id = azurerm_subnet.private_endpoints.id
  private_dns_zone_id        = module.private_dns.zone_ids["sql"]
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
}

# Classify: Purview scans the lake, finds PII and keeps the lineage that
# erasure requests follow.
module "purview" {
  source = "../../modules/purview"

  name                       = "pview-${var.prefix}"
  location                   = var.location
  resource_group_name        = azurerm_resource_group.this.name
  private_endpoint_subnet_id = azurerm_subnet.private_endpoints.id
  private_dns_zone_id        = module.private_dns.zone_ids["purview"]
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  scan_storage_account_ids   = { lake = module.lake_storage.id }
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
