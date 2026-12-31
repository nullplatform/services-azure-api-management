variable "subscription_id" {
  description = "Azure subscription of the API Management instance"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group of the API Management instance"
  type        = string
}

variable "api_management_name" {
  description = "Name of the existing API Management instance the API is published in"
  type        = string
}

variable "api_name" {
  description = "Identifier of the API and of its backend in the instance"
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9]([a-zA-Z0-9-]{0,78}[a-zA-Z0-9])?$", var.api_name))
    error_message = "api_name must be 1 to 80 letters, digits and dashes, starting and ending with a letter or digit."
  }
}

variable "display_name" {
  description = "Name of the API as the instance shows it"
  type        = string
}

variable "path" {
  description = "Public path of the API in the gateway (its URL suffix), without leading or trailing slash"
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9]([A-Za-z0-9._/-]*[A-Za-z0-9])?$", var.path)) && !strcontains(var.path, "//") && !strcontains("/${var.path}/", "/./") && !strcontains("/${var.path}/", "/../")
    error_message = "path must be a relative path of letters, digits, '.', '_', '-' and single '/', without leading or trailing slash, and no '.' or '..' segment."
  }
}

variable "backend_url" {
  description = "URL the gateway forwards to, without trailing slash: https://<domain of the scope>"
  type        = string

  validation {
    condition     = can(regex("^https?://[^/\\s]+(/\\S*)?$", var.backend_url)) && !endswith(var.backend_url, "/")
    error_message = "backend_url must be an http or https URL without trailing slash."
  }
}

variable "backend_validate_certificate" {
  description = "Whether the gateway validates the certificate chain and name of the backend"
  type        = bool
  default     = true
}

variable "definition_type" {
  description = "How the operations are defined: routes (var.operations) or openapi (var.openapi_specification)"
  type        = string
  default     = "routes"

  validation {
    condition     = contains(["routes", "openapi"], var.definition_type)
    error_message = "definition_type must be routes or openapi."
  }
}

variable "operations" {
  description = "With definition_type routes: the operations, one per method of each route. The scripts derive each id from the method and the path"
  type = list(object({
    id              = string
    method          = string
    path            = string
    policy_fragment = optional(string, "")
  }))
  default = []

  validation {
    condition     = alltrue([for o in var.operations : can(regex("^[a-z0-9]([a-z0-9-]{0,78}[a-z0-9])?$", o.id))])
    error_message = "Each operation id must be 1 to 80 lowercase letters, digits and dashes."
  }

  validation {
    condition     = length(distinct([for o in var.operations : o.id])) == length(var.operations)
    error_message = "Operation ids must be unique."
  }

  validation {
    condition     = alltrue([for o in var.operations : startswith(o.path, "/")])
    error_message = "Each operation path must start with /."
  }
}

variable "openapi_specification" {
  description = "With definition_type openapi: the contract the operations are imported from"
  type        = string
  default     = ""
}

variable "openapi_format" {
  description = "Format of openapi_specification: openapi (OpenAPI 3 YAML), openapi+json (OpenAPI 3 JSON) or swagger-json (Swagger 2 JSON)"
  type        = string
  default     = "openapi+json"

  validation {
    condition     = contains(["openapi", "openapi+json", "swagger-json"], var.openapi_format)
    error_message = "openapi_format must be openapi, openapi+json or swagger-json."
  }
}

variable "product_id" {
  description = "Identifier of an existing product the API is added to. Empty adds it to none"
  type        = string
  default     = ""
}

variable "policy_fragment" {
  description = "Identifier of an existing policy fragment included in the API's inbound policy. Empty includes none"
  type        = string
  default     = ""

  validation {
    condition     = can(regex("^$|^[A-Za-z0-9]([A-Za-z0-9_-]{0,78}[A-Za-z0-9])?$", var.policy_fragment))
    error_message = "policy_fragment must be the identifier of a policy fragment, or empty."
  }
}

variable "operation_policies" {
  description = "Operations that take their own policy fragment instead of var.policy_fragment: the operation id and the identifier of an existing policy fragment"
  type = list(object({
    id              = string
    policy_fragment = string
  }))
  default = []

  validation {
    condition     = alltrue([for o in var.operation_policies : can(regex("^[A-Za-z0-9][A-Za-z0-9_-]{0,79}$", o.id))])
    error_message = "Each operation id must be 1 to 80 letters, digits, dashes and underscores."
  }

  validation {
    condition     = alltrue([for o in var.operation_policies : can(regex("^[A-Za-z0-9]([A-Za-z0-9_-]{0,78}[A-Za-z0-9])?$", o.policy_fragment))])
    error_message = "Each policy_fragment must be the identifier of a policy fragment."
  }

  validation {
    condition     = length(distinct([for o in var.operation_policies : o.id])) == length(var.operation_policies)
    error_message = "An operation takes one policy."
  }
}

variable "subscription_required" {
  description = "Whether calling the API takes a subscription key"
  type        = bool
  default     = true
}

variable "gateway_url" {
  description = "Public base URL of the gateway. Empty uses the instance's own gateway URL"
  type        = string
  default     = ""
}

variable "service_id" {
  description = "nullplatform service id, written in the descriptions of the API and the backend"
  type        = string
}
