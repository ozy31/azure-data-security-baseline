# Complete example: one spoke with a Key Vault, a storage account and a
# PostgreSQL server, all private, all encrypted with CMKs, plus the policy
# initiative at management-group level.
#
# This example is validated in CI (fmt, validate, tflint, checkov). It is not
# applied from this repo: apply needs a runner with private network access to
# the vault, because the vault has no public endpoint.

data "azurerm_client_config" "current" {}

resource "azurerm_resource_group" "this" {
  name     = "rg-${var.prefix}-data"
  location = var.location
}

resource "azurerm_log_analytics_workspace" "this" {
  name                = "law-${var.prefix}-data"
  location            = var.location
  resource_group_name = azurerm_resource_group.this.name
  sku                 = "PerGB2018"
  retention_in_days   = 90
}

resource "azurerm_virtual_network" "this" {
  name                = "vnet-${var.prefix}-data"
  location            = var.location
  resource_group_name = azurerm_resource_group.this.name
  address_space       = [var.address_space]
}

resource "azurerm_subnet" "private_endpoints" {
  name                 = "snet-private-endpoints"
  resource_group_name  = azurerm_resource_group.this.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [cidrsubnet(var.address_space, 4, 0)]

  private_endpoint_network_policies = "Enabled" # NSGs and UDRs apply to private endpoints
}

resource "azurerm_subnet" "postgres" {
  name                 = "snet-postgres"
  resource_group_name  = azurerm_resource_group.this.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [cidrsubnet(var.address_space, 4, 1)]

  delegation {
    name = "postgres"
    service_delegation {
      name    = "Microsoft.DBforPostgreSQL/flexibleServers"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

# In a hub-spoke landing zone these zones live in the hub and are linked
# to every spoke. They are created here only to keep the example standalone.
resource "azurerm_private_dns_zone" "zones" {
  for_each = toset([
    "privatelink.vaultcore.azure.net",
    "privatelink.blob.core.windows.net",
    "privatelink.postgres.database.azure.com",
  ])

  name                = each.value
  resource_group_name = azurerm_resource_group.this.name
}

resource "azurerm_private_dns_zone_virtual_network_link" "links" {
  for_each = azurerm_private_dns_zone.zones

  name                = "link-${azurerm_virtual_network.this.name}"
  private_dns_zone_id = each.value.id
  virtual_network_id  = azurerm_virtual_network.this.id
}

module "key_vault" {
  source = "../../modules/key-vault"

  name                       = "kv-${var.prefix}-data"
  location                   = var.location
  resource_group_name        = azurerm_resource_group.this.name
  private_endpoint_subnet_id = azurerm_subnet.private_endpoints.id
  private_dns_zone_id        = azurerm_private_dns_zone.zones["privatelink.vaultcore.azure.net"].id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  deployer_object_id         = data.azurerm_client_config.current.object_id
  key_names                  = ["storage-cmk", "postgres-cmk", "backup-cmk"]
}

module "storage" {
  source = "../../modules/storage"

  name                       = "st${var.prefix}data"
  location                   = var.location
  resource_group_name        = azurerm_resource_group.this.name
  key_vault_id               = module.key_vault.id
  cmk_versionless_key_id     = module.key_vault.versionless_key_ids["storage-cmk"]
  private_endpoint_subnet_id = azurerm_subnet.private_endpoints.id
  private_dns_zone_id        = azurerm_private_dns_zone.zones["privatelink.blob.core.windows.net"].id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  immutability_days          = 30
}

module "postgres" {
  source = "../../modules/postgres"

  name                       = "psql-${var.prefix}-data"
  location                   = var.location
  resource_group_name        = azurerm_resource_group.this.name
  delegated_subnet_id        = azurerm_subnet.postgres.id
  private_dns_zone_id        = azurerm_private_dns_zone.zones["privatelink.postgres.database.azure.com"].id
  key_vault_id               = module.key_vault.id
  cmk_versionless_key_id     = module.key_vault.versionless_key_ids["postgres-cmk"]
  admin_group_object_id      = var.db_admin_group_object_id
  admin_group_name           = var.db_admin_group_name
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id

  depends_on = [azurerm_private_dns_zone_virtual_network_link.links]
}

# Created through the management plane: shared keys are off on the account.
resource "azurerm_storage_container" "records" {
  name                  = "records"
  storage_account_id    = module.storage.id
  container_access_type = "private"

  lifecycle {
    prevent_destroy = true
  }
}

# Copies of the storage and database data that an owner of those resources
# cannot delete early (docs/adr/0007-immutable-backup-vault.md).
module "backup" {
  source = "../../modules/backup"

  name                       = "bv-${var.prefix}-data"
  location                   = var.location
  resource_group_name        = azurerm_resource_group.this.name
  key_vault_id               = module.key_vault.id
  cmk_versionless_key_id     = module.key_vault.versionless_key_ids["backup-cmk"]
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id

  blob_backups = {
    data = {
      storage_account_id = module.storage.id
      container_names    = [azurerm_storage_container.records.name]
    }
  }

  postgres_backups = {
    data = {
      server_id         = module.postgres.id
      resource_group_id = azurerm_resource_group.this.id
    }
  }
}

module "policy" {
  source = "../../modules/policy"

  management_group_id = var.management_group_id
  effect              = "Audit"
}

# NSGs on both subnets. Private endpoint traffic respects NSGs because
# private_endpoint_network_policies is enabled on that subnet.
resource "azurerm_network_security_group" "private_endpoints" {
  name                = "nsg-${var.prefix}-private-endpoints"
  location            = var.location
  resource_group_name = azurerm_resource_group.this.name

  security_rule {
    name                       = "allow-https-from-vnet"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "443"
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

resource "azurerm_network_security_group" "postgres" {
  name                = "nsg-${var.prefix}-postgres"
  location            = var.location
  resource_group_name = azurerm_resource_group.this.name

  security_rule {
    name                       = "allow-postgres-from-vnet"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "5432"
    source_address_prefix      = "VirtualNetwork"
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "private_endpoints" {
  subnet_id                 = azurerm_subnet.private_endpoints.id
  network_security_group_id = azurerm_network_security_group.private_endpoints.id
}

resource "azurerm_subnet_network_security_group_association" "postgres" {
  subnet_id                 = azurerm_subnet.postgres.id
  network_security_group_id = azurerm_network_security_group.postgres.id
}
