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
  default = "10.44.0.0/20"
}

variable "ingestion_group_object_id" {
  description = "Entra group of ingestion identities; the only writers to the raw zone."
  type        = string
}

variable "engineering_group_object_id" {
  description = "Data engineers; read curated."
  type        = string
}

variable "analyst_group_object_id" {
  description = "Analysts; read consumption only."
  type        = string
}

variable "db_admin_group_object_id" {
  type = string
}

variable "db_admin_group_name" {
  type    = string
  default = "sg-sql-admins"
}

variable "security_email" {
  description = "Shared security mailbox."
  type        = string
}
