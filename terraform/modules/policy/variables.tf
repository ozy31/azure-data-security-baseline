variable "management_group_id" {
  description = "Management group where definitions live and the initiative is assigned (e.g. the landing-zones MG)."
  type        = string
}

variable "effect" {
  description = "Start with Audit; move to Deny once compliance is reviewed."
  type        = string
  default     = "Audit"

  validation {
    condition     = contains(["Audit", "Deny", "Disabled"], var.effect)
    error_message = "effect must be Audit, Deny or Disabled."
  }
}
