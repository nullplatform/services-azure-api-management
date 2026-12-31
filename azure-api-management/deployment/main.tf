# The API Management instance is a prerequisite: this module only reads it. Each service
# instance owns one backend and one API in it, both named var.api_name. Products,
# subscriptions and the policies of the instance or of its products are not managed here.
data "azurerm_api_management" "this" {
  name                = var.api_management_name
  resource_group_name = var.resource_group_name
}

locals {
  operations = var.definition_type == "routes" ? { for o in var.operations : o.id => o } : {}

  operation_policies = { for o in var.operation_policies : o.id => o.policy_fragment }
  # "|id|id|": what the API policy looks an operation id up in.
  own_policy_operations = "|${join("|", keys(local.operation_policies))}|"

  gateway_url = trimsuffix(var.gateway_url != "" ? var.gateway_url : data.azurerm_api_management.this.gateway_url, "/")
}

resource "azurerm_api_management_backend" "this" {
  name                = var.api_name
  resource_group_name = data.azurerm_api_management.this.resource_group_name
  api_management_name = data.azurerm_api_management.this.name
  protocol            = "http"
  url                 = var.backend_url
  description         = "Managed by nullplatform (service ${var.service_id})"

  tls {
    validate_certificate_chain = var.backend_validate_certificate
    validate_certificate_name  = var.backend_validate_certificate
  }
}

resource "azurerm_api_management_api" "this" {
  name                  = var.api_name
  resource_group_name   = data.azurerm_api_management.this.resource_group_name
  api_management_name   = data.azurerm_api_management.this.name
  revision              = "1"
  display_name          = var.display_name
  description           = "Managed by nullplatform (service ${var.service_id})"
  path                  = var.path
  protocols             = ["https"]
  subscription_required = var.subscription_required

  # An import replaces every operation of the API with the contract's.
  dynamic "import" {
    for_each = var.definition_type == "openapi" ? [1] : []

    content {
      content_format = var.openapi_format
      content_value  = var.openapi_specification
    }
  }

  lifecycle {
    precondition {
      condition     = var.definition_type != "openapi" || trimspace(var.openapi_specification) != ""
      error_message = "definition_type openapi needs openapi_specification."
    }
    precondition {
      condition     = var.definition_type != "routes" || length(local.operations) > 0
      error_message = "definition_type routes needs at least one operation."
    }
  }
}

resource "azurerm_api_management_api_operation" "this" {
  for_each = local.operations

  operation_id        = each.key
  api_name            = azurerm_api_management_api.this.name
  resource_group_name = azurerm_api_management_api.this.resource_group_name
  api_management_name = azurerm_api_management_api.this.api_management_name
  display_name        = "${upper(each.value.method)} ${each.value.path}"
  method              = upper(each.value.method)
  url_template        = each.value.path

  # The gateway rejects a URL template whose {parameters} are not declared.
  dynamic "template_parameter" {
    for_each = distinct(flatten(regexall("\\{\\*?([A-Za-z0-9_-]+)\\}", each.value.path)))

    content {
      name     = template_parameter.value
      required = true
      type     = "string"
    }
  }
}

# Every operation goes to the service's backend. The Host header is left alone: the
# gateway sends the backend's host name, which is what routes the request inside the
# cluster. The gateway removes the API's path before forwarding. The policy fragment the
# service chose, if any, runs after the instance's and the product's policies; it is the
# default, skipped for the operations that take their own (local.operation_policies).
resource "azurerm_api_management_api_policy" "this" {
  api_name            = azurerm_api_management_api.this.name
  resource_group_name = azurerm_api_management_api.this.resource_group_name
  api_management_name = azurerm_api_management_api.this.api_management_name

  xml_content = <<-XML
    <policies>
      <inbound>
        <base />%{if var.policy_fragment != "" && length(local.operation_policies) == 0}
        <include-fragment fragment-id="${var.policy_fragment}" />%{endif}%{if var.policy_fragment != "" && length(local.operation_policies) > 0}
        <choose>
          <when condition="@(!&quot;${local.own_policy_operations}&quot;.Contains(&quot;|&quot; + context.Operation.Id + &quot;|&quot;))">
            <include-fragment fragment-id="${var.policy_fragment}" />
          </when>
        </choose>%{endif}
        <set-backend-service backend-id="${azurerm_api_management_backend.this.name}" />
      </inbound>
      <backend>
        <base />
      </backend>
      <outbound>
        <base />
      </outbound>
      <on-error>
        <base />
      </on-error>
    </policies>
  XML
}

resource "azurerm_api_management_product_api" "this" {
  count = var.product_id != "" ? 1 : 0

  api_name            = azurerm_api_management_api.this.name
  product_id          = var.product_id
  resource_group_name = azurerm_api_management_api.this.resource_group_name
  api_management_name = azurerm_api_management_api.this.api_management_name
}

# The policy an operation declares for itself, in place of the service's default. With a
# contract the operations come from the import, so the operation is named by its operationId.
resource "azurerm_api_management_api_operation_policy" "this" {
  for_each = local.operation_policies

  operation_id        = each.key
  api_name            = azurerm_api_management_api.this.name
  resource_group_name = azurerm_api_management_api.this.resource_group_name
  api_management_name = azurerm_api_management_api.this.api_management_name

  xml_content = <<-XML
    <policies>
      <inbound>
        <base />
        <include-fragment fragment-id="${each.value}" />
      </inbound>
      <backend>
        <base />
      </backend>
      <outbound>
        <base />
      </outbound>
      <on-error>
        <base />
      </on-error>
    </policies>
  XML

  depends_on = [azurerm_api_management_api_operation.this, azurerm_api_management_api_policy.this]
}
