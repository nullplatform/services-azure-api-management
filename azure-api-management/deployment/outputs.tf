output "api_id" {
  description = "Azure resource id of the API"
  value       = azurerm_api_management_api.this.id
}

output "backend_id" {
  description = "Azure resource id of the backend"
  value       = azurerm_api_management_backend.this.id
}

output "gateway_url" {
  description = "Base URL of the gateway the API answers on"
  value       = local.gateway_url
}

output "api_url" {
  description = "Public URL of the API: the gateway URL and the API's path"
  value       = "${local.gateway_url}/${var.path}"
}

output "operations" {
  description = "Identifiers of the operations this module manages (none with definition_type openapi: the import owns them)"
  value       = sort(keys(local.operations))
}
