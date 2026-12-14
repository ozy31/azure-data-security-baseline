# Private DNS zones for the private endpoints of data services.
#
# A private endpoint only works if the service's public name resolves to the
# endpoint's private IP. That is done by a privatelink.* zone linked to every
# VNet that must reach the service. In a hub-spoke landing zone the hub owns
# these zones once and links them to each spoke; spokes never create their own,
# or two zones with the same name split resolution.
#
# Auto-registration stays off: these zones hold only endpoint records, written
# by private_dns_zone_group on each private endpoint.

locals {
  # Zone names per data service, so callers ask for "blob", not for the FQDN.
  zone_names = {
    vault      = "privatelink.vaultcore.azure.net"
    blob       = "privatelink.blob.core.windows.net"
    dfs        = "privatelink.dfs.core.windows.net"
    servicebus = "privatelink.servicebus.windows.net"
    sql        = "privatelink.database.windows.net"
    postgres   = "privatelink.postgres.database.azure.com"
    databricks = "privatelink.azuredatabricks.net"
    purview    = "privatelink.purview.azure.com"
  }

  zones = { for k in var.services : k => local.zone_names[k] }

  links = merge([
    for zone_key in var.services : {
      for vnet_key, vnet_id in var.vnet_ids : "${zone_key}-${vnet_key}" => {
        zone    = zone_key
        vnet_id = vnet_id
        name    = vnet_key
      }
    }
  ]...)
}

resource "azurerm_private_dns_zone" "this" {
  for_each = local.zones

  name                = each.value
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "this" {
  for_each = local.links

  name                  = "link-${each.value.name}"
  resource_group_name   = var.resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.this[each.value.zone].name
  virtual_network_id    = each.value.vnet_id
  registration_enabled  = false
  tags                  = var.tags
}
