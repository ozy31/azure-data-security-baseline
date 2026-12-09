variable "name" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "processing_units" {
  description = "Premium processing units (1, 2, 4, 8, 16)."
  type        = number
  default     = 1
}

variable "topics" {
  description = "Event hubs (Kafka topics). Principals are managed identity object IDs."
  type = map(object({
    partitions             = optional(number, 4)
    retention_days         = optional(number, 7)
    producer_principal_ids = optional(list(string), [])
    consumer_principal_ids = optional(list(string), [])
  }))
  default = {}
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

variable "private_endpoint_subnet_id" {
  type = string
}

variable "private_dns_zone_id" {
  description = "ID of the privatelink.servicebus.windows.net zone."
  type        = string
}

variable "log_analytics_workspace_id" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
