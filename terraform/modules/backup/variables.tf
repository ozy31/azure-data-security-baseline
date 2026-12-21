variable "name" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "redundancy" {
  description = "GeoRedundant keeps a copy in the paired region; LocallyRedundant or ZoneRedundant keep it in one region."
  type        = string
  default     = "GeoRedundant"

  validation {
    condition     = contains(["GeoRedundant", "LocallyRedundant", "ZoneRedundant"], var.redundancy)
    error_message = "redundancy must be GeoRedundant, LocallyRedundant or ZoneRedundant."
  }
}

variable "immutability" {
  description = "Unlocked blocks early deletion but can still be turned off; Locked cannot be undone. Start Unlocked, lock after review (docs/tradeoffs.md)."
  type        = string
  default     = "Unlocked"

  validation {
    condition     = contains(["Unlocked", "Locked"], var.immutability)
    error_message = "A vault for sensitive data is always immutable: Unlocked or Locked."
  }
}

variable "soft_delete_days" {
  description = "How long deleted backup data is kept before it is really gone (14-180)."
  type        = number
  default     = 14

  validation {
    condition     = var.soft_delete_days >= 14 && var.soft_delete_days <= 180
    error_message = "soft_delete_days must be between 14 and 180."
  }
}

variable "resource_guard_id" {
  description = "Resource Guard in a separate subscription owned by the security team. When set, critical operations (disable soft delete, reduce retention, stop protection with data deletion) need a second person's approval. Null only for labs."
  type        = string
  default     = null
}

variable "key_vault_id" {
  description = "Vault that holds the backup CMK. The vault identity gets Crypto Service Encryption User on it."
  type        = string
}

variable "cmk_versionless_key_id" {
  description = "Versionless key ID, so rotation needs no change here."
  type        = string
}

variable "blob_backups" {
  description = "Storage accounts to back up, keyed by a short name, with the containers to copy into the vault."
  type = map(object({
    storage_account_id = string
    container_names    = list(string)
  }))
  default = {}
}

variable "blob_operational_retention" {
  description = "Operational backup (point-in-time restore inside the account), ISO 8601."
  type        = string
  default     = "P30D"
}

variable "blob_vault_retention" {
  description = "Vaulted copy, kept in the immutable vault, ISO 8601."
  type        = string
  default     = "P90D"
}

variable "data_lake_backups" {
  description = "ADLS Gen2 accounts (hierarchical namespace) to back up, keyed by a short name, with the zone containers to copy."
  type = map(object({
    storage_account_id = string
    container_names    = list(string)
  }))
  default = {}
}

variable "data_lake_vault_retention" {
  description = "How long daily lake copies stay in the vault, ISO 8601."
  type        = string
  default     = "P30D"
}

variable "postgres_backups" {
  description = "PostgreSQL Flexible Servers for long-term retention, keyed by a short name."
  type = map(object({
    server_id         = string
    resource_group_id = string
  }))
  default = {}
}

variable "postgres_vault_retention" {
  description = "How long weekly PostgreSQL backups stay in the vault, ISO 8601. PITR in the server covers the last 35 days."
  type        = string
  default     = "P12M"
}

variable "log_analytics_workspace_id" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
