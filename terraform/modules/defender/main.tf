# Microsoft Defender for Cloud plans for data services, per subscription.
#
# Prevention lives in the other modules and the policy initiative. Defender is
# the detection layer: it alerts on what prevention cannot stop, such as a
# valid identity reading unusual volumes of data.
#
#   StorageAccounts                - unusual access, malware on upload,
#                                    sensitive data discovery (finds PII in blobs)
#   SqlServers                     - SQL injection patterns, brute force,
#                                    anomalous queries, vulnerability assessment
#   OpenSourceRelationalDatabases  - PostgreSQL / MySQL threat detection
#   KeyVaults                      - unusual secret or key access
#   CloudPosture (Defender CSPM)   - attack paths and sensitive data map
#
# Alerts flow to the security contacts below and to Log Analytics / Sentinel.

resource "azurerm_security_center_subscription_pricing" "storage" {
  tier          = "Standard"
  resource_type = "StorageAccounts"
  subplan       = "DefenderForStorageV2"

  extension {
    name = "OnUploadMalwareScanning"
    additional_extension_properties = {
      CapGBPerMonthPerStorageAccount = tostring(var.malware_scanning_cap_gb)
    }
  }

  extension {
    name = "SensitiveDataDiscovery"
  }
}

resource "azurerm_security_center_subscription_pricing" "sql" {
  tier          = "Standard"
  resource_type = "SqlServers"
}

resource "azurerm_security_center_subscription_pricing" "open_source_db" {
  tier          = "Standard"
  resource_type = "OpenSourceRelationalDatabases"
}

resource "azurerm_security_center_subscription_pricing" "key_vault" {
  tier          = "Standard"
  resource_type = "KeyVaults"
  subplan       = "PerKeyVault"
}

resource "azurerm_security_center_subscription_pricing" "cspm" {
  tier          = "Standard"
  resource_type = "CloudPosture"

  extension {
    name = "SensitiveDataDiscovery"
  }
}

resource "azurerm_security_center_contact" "this" {
  # checkov:skip=CKV_AZURE_20: alerts go to a shared mailbox and Sentinel; the on-call phone rota lives in the paging tool, not in Azure
  name                = "data-security"
  email               = var.security_contact_email
  alert_notifications = true
  alerts_to_admins    = true
}
