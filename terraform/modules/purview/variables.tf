variable "name" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "private_endpoint_subnet_id" {
  type = string
}

variable "private_dns_zone_id" {
  description = "ID of the privatelink.purview.azure.com zone."
  type        = string
}

variable "scan_storage_account_ids" {
  description = "Storage accounts to scan, keyed by a short name. The scanner gets Storage Blob Data Reader on each."
  type        = map(string)
  default     = {}
}

variable "log_analytics_workspace_id" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
