variable "resource_group_name" {
  description = "Resource group for the zones; in a landing zone, the hub's DNS resource group."
  type        = string
}

variable "services" {
  description = "Data services that need a zone: vault, blob, dfs, servicebus, sql, postgres, databricks, purview."
  type        = list(string)

  validation {
    condition = alltrue([
      for s in var.services : contains(["vault", "blob", "dfs", "servicebus", "sql", "postgres", "databricks", "purview"], s)
    ])
    error_message = "Unknown service. Allowed: vault, blob, dfs, servicebus, sql, postgres, databricks, purview."
  }
}

variable "vnet_ids" {
  description = "VNets that must resolve the endpoints, keyed by a short name (e.g. hub, spoke-data)."
  type        = map(string)
}

variable "resolution_policy" {
  description = "Default (NXDOMAIN when a record is missing) or NxDomainRedirect (fall back to public DNS)."
  type        = string
  default     = "Default"

  validation {
    condition     = contains(["Default", "NxDomainRedirect"], var.resolution_policy)
    error_message = "resolution_policy must be Default or NxDomainRedirect."
  }
}

variable "tags" {
  type    = map(string)
  default = {}
}
