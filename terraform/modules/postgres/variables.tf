variable "name" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "postgres_version" {
  type    = string
  default = "16"
}

variable "sku_name" {
  type    = string
  default = "GP_Standard_D2ds_v5"
}

variable "storage_mb" {
  type    = number
  default = 65536
}

variable "delegated_subnet_id" {
  description = "Subnet delegated to Microsoft.DBforPostgreSQL/flexibleServers."
  type        = string
}

variable "private_dns_zone_id" {
  description = "ID of the privatelink.postgres.database.azure.com zone, linked to the VNet."
  type        = string
}

variable "key_vault_id" {
  type = string
}

variable "cmk_versionless_key_id" {
  type = string

  validation {
    condition     = can(regex("/keys/[^/]+$", var.cmk_versionless_key_id))
    error_message = "Pass the versionless key ID (ending in /keys/<name>)."
  }
}

variable "geo_backup_key_id" {
  description = "CMK in the paired region. Setting it enables geo-redundant backup."
  type        = string
  default     = null
}

variable "geo_backup_identity_id" {
  description = "User-assigned identity in the paired region with access to geo_backup_key_id."
  type        = string
  default     = null
}

variable "admin_group_object_id" {
  description = "Entra group that administers the server."
  type        = string
}

variable "admin_group_name" {
  type = string
}

variable "log_analytics_workspace_id" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
