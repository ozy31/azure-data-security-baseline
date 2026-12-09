# Lakehouse zones on an ADLS Gen2 account, with access per zone.
#
# One container per zone (raw, curated, consumption by default). Each zone has
# Entra groups for readers and writers, granted at container scope, never at
# account scope. People are added to groups (through PIM / access reviews),
# not to role assignments.
#
#   raw          - landing zone. Only ingestion identities write; few readers.
#   curated      - cleaned, PII masked or tokenised. Engineering reads.
#   consumption  - shaped for BI / ML. Analysts read.
#
# Containers are created through Azure Resource Manager (storage_account_id),
# so this works with shared keys disabled and no data-plane network access.

locals {
  role_assignments = merge([
    for zone, cfg in var.zones : merge(
      { for g in cfg.reader_group_ids : "${zone}-reader-${g}" => { zone = zone, principal = g, role = "Storage Blob Data Reader" } },
      { for g in cfg.writer_group_ids : "${zone}-writer-${g}" => { zone = zone, principal = g, role = "Storage Blob Data Contributor" } },
    )
  ]...)
}

resource "azurerm_storage_container" "zone" {
  # checkov:skip=CKV2_AZURE_21: blob read/write/delete audit logs are enabled once per account by the storage module's diagnostic setting
  for_each = var.zones

  name                  = each.key
  storage_account_id    = var.storage_account_id
  container_access_type = "private"

  metadata = {
    zone           = each.key
    classification = each.value.classification
  }
}

resource "azurerm_role_assignment" "zone" {
  for_each = local.role_assignments

  scope                = azurerm_storage_container.zone[each.value.zone].id
  role_definition_name = each.value.role
  principal_id         = each.value.principal
  principal_type       = "Group"
}
