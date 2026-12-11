variable "name" {
  description = "Logical server name (globally unique)."
  type        = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "databases" {
  type    = list(string)
  default = ["app"]
}

variable "sku_name" {
  description = "General Purpose or Business Critical; zone redundancy is not available on Basic/Standard."
  type        = string
  default     = "GP_Gen5_2"
}

variable "ledger_enabled" {
  description = "Tamper-evident tables. Set at creation only; cannot be turned off."
  type        = bool
  default     = false
}

variable "key_vault_id" {
  type = string
}

variable "cmk_key_id" {
  description = "Versioned key ID (module.key_vault.key_ids[...]). Auto rotation moves TDE to newer versions."
  type        = string

  validation {
    condition     = can(regex("/keys/[^/]+/[^/]+$", var.cmk_key_id))
    error_message = "Azure SQL needs the versioned key ID (ending in /keys/<name>/<version>)."
  }
}

variable "admin_group_object_id" {
  description = "Entra group that administers the server."
  type        = string
}

variable "admin_group_name" {
  type = string
}

variable "private_endpoint_subnet_id" {
  type = string
}

variable "private_dns_zone_id" {
  description = "ID of the privatelink.database.windows.net zone."
  type        = string
}

variable "log_analytics_workspace_id" {
  type = string
}

variable "security_alert_emails" {
  type    = list(string)
  default = []
}

variable "tags" {
  type    = map(string)
  default = {}
}
