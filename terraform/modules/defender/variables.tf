variable "security_contact_email" {
  description = "Shared mailbox or distribution list of the security team, not a person."
  type        = string
}

variable "malware_scanning_cap_gb" {
  description = "Monthly scanning cap per storage account, to keep malware scanning cost predictable."
  type        = number
  default     = 5000
}
