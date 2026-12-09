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

  lifecycle {
    prevent_destroy = true # removing a zone from var.zones must not delete its data
  }
}

resource "azurerm_role_assignment" "zone" {
  for_each = local.role_assignments

  scope                = azurerm_storage_container.zone[each.value.zone].id
  role_definition_name = each.value.role
  principal_id         = each.value.principal
  principal_type       = "Group"
}

# Folder-level access with POSIX ACLs.
#
# RBAC is checked first: if a group already has a data role on the container,
# ACLs cannot take that access away. ACLs are for narrower grants, e.g. one
# team may read curated/finance but not the rest of curated.
#
# Every entry is written twice: "access" applies to the folder itself,
# "default" is inherited by children created later. ACLs are NOT applied
# retroactively to existing files, so set them before data lands.
#
# This uses the dfs data plane, so the runner needs network access to the
# private endpoint and Storage Blob Data Owner on the account. Off by default.
locals {
  base_ace = [
    { type = "user", permissions = "rwx" },
    { type = "group", permissions = "r-x" },
    { type = "mask", permissions = "rwx" },
    { type = "other", permissions = "---" },
  ]
}

resource "azurerm_storage_data_lake_gen2_path" "folder" {
  for_each = var.folders

  storage_account_id = var.storage_account_id
  filesystem_name    = azurerm_storage_container.zone[each.value.zone].name
  path               = each.value.path
  resource           = "directory"

  dynamic "ace" {
    for_each = flatten([for scope in ["access", "default"] : [
      for e in concat(
        local.base_ace,
        [for g in each.value.read_group_ids : { type = "group", id = g, permissions = "r-x" }],
        [for g in each.value.write_group_ids : { type = "group", id = g, permissions = "rwx" }],
      ) : merge(e, { scope = scope })
    ]])
    content {
      scope       = ace.value.scope
      type        = ace.value.type
      id          = lookup(ace.value, "id", null)
      permissions = ace.value.permissions
    }
  }
}
