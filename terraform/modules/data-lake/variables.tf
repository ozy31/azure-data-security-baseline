variable "storage_account_id" {
  description = "ID of an ADLS Gen2 account, e.g. module.storage.id with hns_enabled = true."
  type        = string
}

variable "zones" {
  description = "One container per zone. Groups are Entra object IDs; access is granted at container scope only."
  type = map(object({
    classification    = string
    reader_group_ids  = optional(list(string), [])
    writer_group_ids  = optional(list(string), [])
    delete_after_days = optional(number)
  }))

  default = {
    raw         = { classification = "confidential" }
    curated     = { classification = "internal" }
    consumption = { classification = "internal" }
  }

  validation {
    condition     = alltrue([for z in values(var.zones) : contains(["public", "internal", "confidential", "restricted"], z.classification)])
    error_message = "classification must be public, internal, confidential or restricted."
  }

  validation {
    condition     = alltrue([for z in values(var.zones) : z.delete_after_days == null ? true : z.delete_after_days >= 1])
    error_message = "delete_after_days must be at least 1, or null to keep data."
  }

  validation {
    condition     = alltrue([for k in keys(var.zones) : can(regex("^[a-z0-9](?:[a-z0-9-]{1,61}[a-z0-9])$", k))])
    error_message = "Zone names become container names: 3-63 lowercase letters, digits and hyphens."
  }
}

variable "storage_account_name" {
  description = "Used only to build abfss:// paths in the outputs."
  type        = string
}

variable "folders" {
  description = "Folders with their own ACLs, e.g. { finance = { zone = \"curated\", path = \"finance\", read_group_ids = [...] } }. Needs data-plane access from the runner."
  type = map(object({
    zone            = string
    path            = string
    read_group_ids  = optional(list(string), [])
    write_group_ids = optional(list(string), [])
  }))
  default = {}
}
