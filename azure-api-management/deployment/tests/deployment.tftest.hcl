mock_provider "azurerm" {
  mock_data "azurerm_api_management" {
    defaults = {
      gateway_url = "https://apim-example.azure-api.net"
    }
  }
}

variables {
  subscription_id     = "00000000-0000-0000-0000-000000000000"
  resource_group_name = "rg-example"
  api_management_name = "apim-example"
  api_name            = "orders-5d1e7c2a"
  display_name        = "orders"
  path                = "orders/v1"
  backend_url         = "https://orders.internal.example.com"
  service_id          = "5d1e7c2a-0000-0000-0000-000000000000"
}

run "routes_become_one_operation_per_method" {
  command = plan
  variables {
    operations = [
      { id = "get-orders-0a1b2c3d", method = "GET", path = "/orders" },
      { id = "post-orders-1a1b2c3d", method = "post", path = "/orders" },
      { id = "get-orders-id-items-item-id-2a1b2c3d", method = "GET", path = "/orders/{id}/items/{item_id}" },
      { id = "get-files-3a1b2c3d", method = "GET", path = "/files/*" },
    ]
  }
  assert {
    condition     = length(azurerm_api_management_api_operation.this) == 4
    error_message = "operations: ${join(", ", keys(azurerm_api_management_api_operation.this))}"
  }
  assert {
    condition     = one([for op in azurerm_api_management_api_operation.this : op.method if op.url_template == "/orders" && op.method == "POST"]) == "POST"
    error_message = "methods are sent in upper case"
  }
  assert {
    condition     = one([for op in azurerm_api_management_api_operation.this : [for p in op.template_parameter : p.name] if op.url_template == "/orders/{id}/items/{item_id}"]) == ["id", "item_id"]
    error_message = "every {parameter} of the URL template is declared"
  }
  assert {
    condition     = one([for op in azurerm_api_management_api_operation.this : length(op.template_parameter) if op.url_template == "/files/*"]) == 0
    error_message = "a wildcard declares no parameter"
  }
  assert {
    condition     = length(azurerm_api_management_api.this.import) == 0
    error_message = "routes do not import a contract"
  }
}

run "duplicate_operation_ids_are_rejected" {
  command = plan
  variables {
    operations = [
      { id = "get-a-b", method = "GET", path = "/a/b" },
      { id = "get-a-b", method = "GET", path = "/a-b" },
    ]
  }
  expect_failures = [var.operations]
}

run "openapi_imports_the_contract_and_manages_no_operation" {
  command = plan
  variables {
    definition_type       = "openapi"
    openapi_format        = "openapi"
    openapi_specification = "openapi: 3.0.1\ninfo:\n  title: orders\n  version: '1'\npaths: {}\n"
    operations            = [{ id = "get-ignored", method = "GET", path = "/ignored" }]
  }
  assert {
    condition     = length(azurerm_api_management_api_operation.this) == 0
    error_message = "the import owns the operations"
  }
  assert {
    condition     = one(azurerm_api_management_api.this.import).content_format == "openapi" && startswith(one(azurerm_api_management_api.this.import).content_value, "openapi: 3.0.1")
    error_message = "the contract is imported as given"
  }
}

run "openapi_without_a_contract_is_rejected" {
  command = plan
  variables {
    definition_type = "openapi"
  }
  expect_failures = [azurerm_api_management_api.this]
}

run "routes_without_an_operation_are_rejected" {
  command         = plan
  expect_failures = [azurerm_api_management_api.this]
}

run "the_api_goes_to_its_backend_and_keeps_the_host" {
  command = plan
  variables {
    operations = [{ id = "get-root", method = "GET", path = "/" }]
  }
  assert {
    condition     = azurerm_api_management_backend.this.url == "https://orders.internal.example.com" && azurerm_api_management_backend.this.protocol == "http" && azurerm_api_management_backend.this.name == "orders-5d1e7c2a"
    error_message = "backend"
  }
  assert {
    condition     = strcontains(azurerm_api_management_api_policy.this.xml_content, "<set-backend-service backend-id=\"orders-5d1e7c2a\" />") && !strcontains(azurerm_api_management_api_policy.this.xml_content, "set-header")
    error_message = "the policy only selects the backend"
  }
  assert {
    condition     = azurerm_api_management_api.this.path == "orders/v1" && azurerm_api_management_api.this.subscription_required && azurerm_api_management_api.this.protocols == toset(["https"])
    error_message = "api"
  }
  assert {
    condition     = length(azurerm_api_management_product_api.this) == 0
    error_message = "no product unless asked"
  }
  assert {
    condition     = output.api_url == "https://apim-example.azure-api.net/orders/v1"
    error_message = "api_url: ${output.api_url}"
  }
}

run "product_subscription_and_gateway_url" {
  command = plan
  variables {
    operations            = [{ id = "get-root", method = "GET", path = "/" }]
    product_id            = "internal-apis"
    subscription_required = false
    gateway_url           = "https://api.example.com/"
  }
  assert {
    condition     = azurerm_api_management_product_api.this[0].product_id == "internal-apis" && azurerm_api_management_product_api.this[0].api_name == "orders-5d1e7c2a"
    error_message = "the API is added to the product"
  }
  assert {
    condition     = azurerm_api_management_api.this.subscription_required == false
    error_message = "subscription_required"
  }
  assert {
    condition     = output.api_url == "https://api.example.com/orders/v1" && output.gateway_url == "https://api.example.com"
    error_message = "api_url: ${output.api_url}"
  }
}

run "a_path_with_slashes_around_is_rejected" {
  command = plan
  variables {
    path       = "/orders/"
    operations = [{ id = "get-root", method = "GET", path = "/" }]
  }
  expect_failures = [var.path]
}
