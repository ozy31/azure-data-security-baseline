variable "name" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "vnet_id" {
  type = string
}

variable "vnet_name" {
  type = string
}

variable "vnet_resource_group_name" {
  type = string
}

variable "host_subnet_cidr" {
  description = "Host (\"public\") subnet. With no_public_ip it has no public addresses; the name is historical."
  type        = string
}

variable "container_subnet_cidr" {
  description = "Container (\"private\") subnet."
  type        = string
}

variable "private_endpoint_subnet_id" {
  type = string
}

variable "private_dns_zone_id" {
  description = "ID of the privatelink.azuredatabricks.net zone."
  type        = string
}

variable "lake_container_ids" {
  description = "ADLS Gen2 containers Unity Catalog may use (e.g. module.data_lake.container_ids). Access is per container, not per account."
  type        = list(string)
  default     = []
}

variable "managed_services_cmk_key_id" {
  description = "Optional CMK for notebooks, secrets and queries stored in the control plane. The AzureDatabricks app needs wrap/unwrap on the vault."
  type        = string
  default     = null
}

variable "managed_disk_cmk_key_id" {
  description = "Optional CMK for cluster managed disks."
  type        = string
  default     = null
}

variable "log_analytics_workspace_id" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
