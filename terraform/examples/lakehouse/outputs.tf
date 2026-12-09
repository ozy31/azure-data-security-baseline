output "kafka_bootstrap_server" {
  value = module.event_hubs.kafka_bootstrap_server
}

output "lake_paths" {
  value = module.data_lake.abfss_paths
}

output "databricks_url" {
  value = module.databricks.workspace_url
}

output "sql_fqdn" {
  value = module.sql.fqdn
}
