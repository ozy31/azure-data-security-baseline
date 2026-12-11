# One key per customer, for GDPR erasure by crypto-shredding.
#
# The app encrypts each customer's personal data with a data key (DEK) that is
# wrapped by that customer's key here (envelope encryption). Copies of the data
# end up in places a DELETE cannot reach quickly: backups, Delta history,
# replicas. Deleting the customer's key makes all of those copies unreadable.
#
# Erasure = remove the customer ID from var.customer_ids and apply.
#
# These keys are meant to be destroyed, so unlike the service CMKs in
# modules/key-vault they have no prevent_destroy. Keep them in their own vault:
#   - purge protection on, with a short soft-delete retention (e.g. 7 days):
#     a key deleted by mistake can be recovered, and the shred completes when
#     the retention ends, well inside GDPR's one-month window
#   - nobody but the erasure pipeline may delete keys (Crypto Officer)
#   - the app can only wrap and unwrap (Crypto User), never read key material
#
# See docs/pii.md and docs/runbooks/gdpr-erasure.md.

resource "azurerm_key_vault_key" "customer" {
  # checkov:skip=CKV_AZURE_40: expiry is enforced by rotation_policy.expire_after, as for the service CMKs
  # tflint-ignore: azurerm_resources_missing_prevent_destroy
  for_each = toset(var.customer_ids)

  name         = "cust-${each.value}"
  key_vault_id = var.key_vault_id
  key_type     = "RSA-HSM"
  key_size     = 3072
  key_opts     = ["wrapKey", "unwrapKey"]

  # Old versions stay usable for unwrap, so rotation never breaks old data.
  rotation_policy {
    expire_after         = var.key_expire_after
    notify_before_expiry = "P30D"

    automatic {
      time_before_expiry = "P30D"
    }
  }

  tags = merge(var.tags, { purpose = "crypto-shredding" })
}

# The app wraps and unwraps DEKs; it cannot delete keys or export them.
resource "azurerm_role_assignment" "app_crypto_user" {
  for_each = toset(var.app_principal_ids)

  scope                = var.key_vault_id
  role_definition_name = "Key Vault Crypto User"
  principal_id         = each.value
}

# Only the erasure pipeline may delete keys.
resource "azurerm_role_assignment" "erasure_crypto_officer" {
  count = var.erasure_principal_id == null ? 0 : 1

  scope                = var.key_vault_id
  role_definition_name = "Key Vault Crypto Officer"
  principal_id         = var.erasure_principal_id
}
