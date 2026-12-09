variable "name" {
  description = "Storage account name (3-24 lowercase alphanumerics)."
  type        = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "replication_type" {
  description = "GZRS keeps a copy in the paired region; ZRS if data must stay in one region."
  type        = string
  default     = "GZRS"
}

variable "key_vault_id" {
  description = "Vault holding the CMK. The CMK identity gets a role scoped to this vault only."
  type        = string
}

variable "cmk_versionless_key_id" {
  description = "Versionless key ID so automatic key rotation needs no redeploy."
  type        = string

  validation {
    condition     = can(regex("/keys/[^/]+$", var.cmk_versionless_key_id))
    error_message = "Pass the versionless key ID (ending in /keys/<name>), not a versioned one."
  }
}

variable "private_endpoint_subnet_id" {
  type = string
}

variable "private_dns_zone_id" {
  description = "ID of the privatelink.blob.core.windows.net zone."
  type        = string
}

variable "hns_enabled" {
  description = "Enable the hierarchical namespace (ADLS Gen2) for lakehouse workloads."
  type        = bool
  default     = false
}

variable "private_dns_zone_id_dfs" {
  description = "ID of the privatelink.dfs.core.windows.net zone. Required when hns_enabled is true."
  type        = string
  default     = null
}

variable "log_analytics_workspace_id" {
  type = string
}

variable "soft_delete_days" {
  type    = number
  default = 30
}

variable "immutability_days" {
  description = "Account-level WORM retention in days. Null disables it."
  type        = number
  default     = null
}

variable "tags" {
  type    = map(string)
  default = {}
}
