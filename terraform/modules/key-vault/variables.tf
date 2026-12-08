variable "name" {
  description = "Key Vault name (globally unique, 3-24 chars)."
  type        = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "private_endpoint_subnet_id" {
  description = "Subnet for the vault's private endpoint."
  type        = string
}

variable "private_dns_zone_id" {
  description = "ID of the privatelink.vaultcore.azure.net zone, usually owned by the hub."
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "Workspace that receives the vault's audit logs."
  type        = string
}

variable "deployer_object_id" {
  description = "Object ID of the identity running Terraform. Gets Key Vault Crypto Officer on this vault only. Null if granted elsewhere."
  type        = string
  default     = null
}

variable "key_names" {
  description = "One CMK per data service keeps blast radius and rotation independent."
  type        = list(string)
  default     = ["storage-cmk", "postgres-cmk"]
}

variable "key_expire_after" {
  description = "ISO 8601 duration after which a key version expires (rotation happens 30 days earlier)."
  type        = string
  default     = "P1Y"
}

variable "tags" {
  type    = map(string)
  default = {}
}
