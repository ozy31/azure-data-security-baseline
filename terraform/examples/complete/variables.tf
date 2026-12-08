variable "prefix" {
  description = "Short lowercase prefix, e.g. 'payments'."
  type        = string
  default     = "demo"
}

variable "location" {
  type    = string
  default = "westeurope"
}

variable "address_space" {
  type    = string
  default = "10.42.0.0/20"
}

variable "db_admin_group_object_id" {
  description = "Entra group that administers PostgreSQL."
  type        = string
}

variable "db_admin_group_name" {
  type    = string
  default = "sg-postgres-admins"
}

variable "management_group_id" {
  description = "Full ID, e.g. /providers/Microsoft.Management/managementGroups/landing-zones."
  type        = string
}
