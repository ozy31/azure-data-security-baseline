output "id" {
  value = azurerm_eventhub_namespace.this.id
}

output "kafka_bootstrap_server" {
  description = "Kafka clients use SASL_SSL + OAUTHBEARER against this address."
  value       = "${azurerm_eventhub_namespace.this.name}.servicebus.windows.net:9093"
}
