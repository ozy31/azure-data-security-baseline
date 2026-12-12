variable "prefix" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "log_analytics_workspace_id" {
  description = "Workspace that receives Key Vault, storage and SQL audit logs."
  type        = string
}

variable "alert_email" {
  description = "Shared security mailbox."
  type        = string
}

variable "mass_read_threshold" {
  description = "Blob reads by one identity in 15 minutes that count as unusual. Tune from a baseline."
  type        = number
  default     = 5000
}

variable "export_activity_log" {
  description = "Send the subscription activity log to the workspace. Turn off if the platform team already exports it."
  type        = bool
  default     = true
}

variable "tags" {
  type    = map(string)
  default = {}
}
