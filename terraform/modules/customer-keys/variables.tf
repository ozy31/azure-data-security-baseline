variable "key_vault_id" {
  description = "Dedicated vault for customer keys (purge protection on, short soft-delete retention)."
  type        = string
}

variable "customer_ids" {
  description = "Pseudonymous customer IDs. Removing an ID deletes that customer's key (crypto-shredding)."
  type        = list(string)
  default     = []

  # Key names appear in logs and the portal: never an email or a name.
  validation {
    condition     = alltrue([for id in var.customer_ids : can(regex("^[a-z0-9-]{1,40}$", id))])
    error_message = "Use opaque IDs (lowercase letters, digits, hyphens), never emails or names."
  }
}

variable "app_principal_ids" {
  description = "Managed identities that wrap and unwrap DEKs."
  type        = list(string)
  default     = []
}

variable "erasure_principal_id" {
  description = "Identity of the erasure pipeline, the only one allowed to delete keys."
  type        = string
  default     = null
}

variable "key_expire_after" {
  type    = string
  default = "P1Y"
}

variable "tags" {
  type    = map(string)
  default = {}
}
