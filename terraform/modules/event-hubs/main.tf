# Event Hubs namespace for streaming data, reachable with Kafka clients.
#
# Event Hubs speaks the Kafka protocol on port 9093, so producers and
# consumers keep their Kafka client. The Kafka security trio maps like this:
#   TLS   - always on (SASL_SSL), minimum TLS 1.2
#   SASL  - OAUTHBEARER with an Entra ID token from a managed identity;
#           SAS keys (SASL PLAIN with a connection string) are disabled
#   ACLs  - Azure RBAC per event hub (topic): Data Sender / Data Receiver
#
# Controls (see docs/controls.md):
#   Encrypt  - CMK with infrastructure (double) encryption; Premium tier
#   Restrict - local (SAS) auth off, public network access off, private endpoint
#   Monitor  - runtime audit logs to Log Analytics

resource "azurerm_user_assigned_identity" "cmk" {
  name                = "${var.name}-cmk-id"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_role_assignment" "cmk_crypto_user" {
  scope                = var.key_vault_id
  role_definition_name = "Key Vault Crypto Service Encryption User"
  principal_id         = azurerm_user_assigned_identity.cmk.principal_id
}

resource "azurerm_eventhub_namespace" "this" {
  name                = var.name
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "Premium" # CMK and private endpoints with isolation need Premium or Dedicated
  capacity            = var.processing_units

  # Restrict
  local_authentication_enabled  = false # no SAS keys / connection strings
  public_network_access_enabled = false
  minimum_tls_version           = "1.2"

  network_rulesets {
    default_action                 = "Deny"
    public_network_access_enabled  = false
    trusted_service_access_enabled = true
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.cmk.id]
  }

  tags = var.tags

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_eventhub_namespace_customer_managed_key" "this" {
  eventhub_namespace_id             = azurerm_eventhub_namespace.this.id
  key_vault_key_ids                 = [var.cmk_versionless_key_id]
  user_assigned_identity_id         = azurerm_user_assigned_identity.cmk.id
  infrastructure_encryption_enabled = true

  depends_on = [azurerm_role_assignment.cmk_crypto_user]
}

resource "azurerm_eventhub" "topic" {
  for_each = var.topics

  name              = each.key
  namespace_id      = azurerm_eventhub_namespace.this.id
  partition_count   = each.value.partitions
  message_retention = each.value.retention_days
}

# Kafka ACLs become RBAC role assignments, scoped to one topic.
locals {
  topic_roles = merge([
    for topic, cfg in var.topics : merge(
      { for p in cfg.producer_principal_ids : "${topic}-send-${p}" => { topic = topic, principal = p, role = "Azure Event Hubs Data Sender" } },
      { for p in cfg.consumer_principal_ids : "${topic}-recv-${p}" => { topic = topic, principal = p, role = "Azure Event Hubs Data Receiver" } },
    )
  ]...)
}

resource "azurerm_role_assignment" "topic" {
  for_each = local.topic_roles

  scope                = azurerm_eventhub.topic[each.value.topic].id
  role_definition_name = each.value.role
  principal_id         = each.value.principal
}

resource "azurerm_private_endpoint" "namespace" {
  name                = "${var.name}-pe"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id

  private_service_connection {
    name                           = "${var.name}-psc"
    private_connection_resource_id = azurerm_eventhub_namespace.this.id
    subresource_names              = ["namespace"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.private_dns_zone_id] # privatelink.servicebus.windows.net
  }

  tags = var.tags
}

resource "azurerm_monitor_diagnostic_setting" "namespace" {
  name                       = "logs-to-law"
  target_resource_id         = azurerm_eventhub_namespace.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category_group = "allLogs"
  }
}
