{
  "name": "create Azure API Management",
  "slug": "create-azure-api-management",
  "type": "create",
  "retryable": false,
  "external": {
    "action": "list-apim-policy-fragments",
    "output_schema": {
      "type": "object",
      "properties": {
        "fragments": {
          "type": "array",
          "items": {
            "type": "string"
          }
        }
      },
      "required": ["fragments"]
    }
  },
  "parameters": {
    "schema": {
      "type": "object",
      "$schema": "http://json-schema.org/draft-07/schema#",
      "required": [],
      "properties": {
        "path": {
          "type": "string",
          "title": "Path",
          "description": "Public path of the API in the gateway: the API answers on <gateway URL>/<path>. The gateway removes it before forwarding. It must not start nor continue the path of another API of the instance (with orders in use, orders/v1 is refused). Letters, digits, '.', '_', '-' and '/', for example orders or sales/orders/v1",
          "pattern": "^(?!.*(^|/)\\.{1,2}(/|$))/?[A-Za-z0-9]([A-Za-z0-9._/-]*[A-Za-z0-9])?/?$",
          "maxLength": 400,
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 1
        },
        "scope": {
          "type": "string",
          "title": "Scope",
          "description": "Scope of this application the API forwards to, at its domain. Leave empty only to give a backend URL instead",
          "additionalKeywords": {
            "oneOf": "if .scopes == null then [{}] else ([.scopes[]?.slug] | if length == 0 then [{const: \"No scopes available for selected environment\"}] else map({const: ., title: .}) end) end"
          },
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 2
        },
        "backend_url": {
          "type": "string",
          "title": "Backend URL",
          "description": "Instead of a scope, and only where the platform allows it and for the domains it lists: the URL the API forwards to, for example https://orders.example.com. A host name, never an IP address. Leave empty when a scope is chosen",
          "pattern": "^$|^https?://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/[A-Za-z0-9._~/-]*)?$",
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 3
        },
        "definition_type": {
          "type": "string",
          "title": "Definition",
          "description": "How the operations of the API are given. routes: the list of routes below. openapi: the OpenAPI contract below, imported whole. Fixed after creation",
          "enum": ["routes", "openapi"],
          "default": "routes",
          "editableOn": ["create"],
          "visibleOn": ["create", "read"],
          "order": 4
        },
        "routes": {
          "type": "array",
          "title": "Routes",
          "description": "With the routes definition: each path of the API and the methods it accepts. Every route goes to the same backend",
          "items": {
            "type": "object",
            "required": ["path", "methods"],
            "properties": {
              "path": {
                "type": "string",
                "title": "Path",
                "description": "URL template, relative to the API's path. Must start with /. Examples: /, /orders, /orders/{id}, /files/*",
                "pattern": "^/[A-Za-z0-9_.\\-{}/*]*$"
              },
              "methods": {
                "type": "array",
                "title": "Methods",
                "items": {
                  "type": "string",
                  "enum": ["GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"]
                },
                "uniqueItems": true,
                "minItems": 1
              },
              "policy_fragment": {
                "type": "string",
                "title": "Policy",
                "description": "Optional policy fragment for the operations of this route, in place of the API's default policy",
                "pattern": "^$|[A-Za-z0-9]([A-Za-z0-9_-]{0,78}[A-Za-z0-9])?$",
                "additionalKeywords": {
                  "oneOf": "if (.external.fragments | type) != \"array\" then [{}] else ([{const: \"\", title: \"None\"}] + (.external.fragments | map({const: ., title: .}))) end"
                }
              }
            }
          },
          "default": [],
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 5
        },
        "openapi_specification": {
          "type": "string",
          "title": "OpenAPI contract",
          "description": "With the openapi definition: the contract, as OpenAPI 3 (JSON or YAML) or Swagger 2 (JSON). Each update replaces every operation of the API with the contract's. In a JSON contract an operation may name its own policy with x-apim-policy (it needs an operationId)",
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 6
        },
        "product_id": {
          "type": "string",
          "title": "Product",
          "description": "Optional identifier of a product of the instance the API is added to, to take its policies and subscriptions. Only the products the platform lists can be chosen. Empty uses the platform's default product, if it set one",
          "pattern": "^$|^[A-Za-z0-9]([A-Za-z0-9_-]{0,254}[A-Za-z0-9])?$",
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 7
        },
        "policy_fragment": {
          "type": "string",
          "title": "Policy",
          "description": "Optional default policy of the API: a policy fragment of the instance applied to every operation that declares none of its own, after the policies of the instance and of the product. The form lists the ones a service may choose. Empty applies none",
          "pattern": "^$|^[A-Za-z0-9]([A-Za-z0-9_-]{0,78}[A-Za-z0-9])?$",
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 8,
          "additionalKeywords": {
            "oneOf": "if (.external.fragments | type) != \"array\" then [{}] else ([{const: \"\", title: \"None\"}] + (.external.fragments | map({const: ., title: .}))) end"
          }
        },
        "subscription_required": {
          "type": "boolean",
          "title": "Subscription required",
          "description": "Whether calling the API takes a subscription key of the instance",
          "default": true,
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 9
        },
        "display_name": {
          "type": "string",
          "title": "Display name",
          "description": "Name of the API as the instance shows it. Empty uses the service name",
          "maxLength": 300,
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 10
        },
        "api_url": {
          "type": "string",
          "title": "API URL",
          "description": "<gateway URL>/<path>",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 11
        },
        "backend_service_url": {
          "type": "string",
          "title": "Forwards to",
          "description": "The URL of the backend: the domain of the scope, or the backend URL given",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 12
        },
        "effective_product_id": {
          "type": "string",
          "title": "Product in use",
          "description": "The product the API is in: the one chosen, or the platform's default",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 13
        },
        "api_name": {
          "type": "string",
          "title": "API",
          "description": "Identifier of the API and of its backend in the instance: <service slug>-<first 8 characters of the service id>",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 14
        },
        "api_id": {
          "type": "string",
          "title": "API resource id",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 15
        },
        "backend_id": {
          "type": "string",
          "title": "Backend resource id",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 16
        },
        "scope_id": {
          "type": "string",
          "title": "Scope id",
          "description": "The scope the API forwards to, when one is chosen",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 17
        },
        "gateway_url": {
          "type": "string",
          "title": "Gateway URL",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 18
        },
        "api_management_name": {
          "type": "string",
          "title": "API Management instance",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 19
        },
        "resource_group_name": {
          "type": "string",
          "title": "Resource group",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 20
        }
      }
    },
    "values": {}
  },
  "results": {
    "schema": {
      "type": "object",
      "$schema": "http://json-schema.org/draft-07/schema#",
      "required": [],
      "properties": {
        "path": {
          "type": "string",
          "title": "Path",
          "description": "Public path of the API in the gateway: the API answers on <gateway URL>/<path>. The gateway removes it before forwarding. It must not start nor continue the path of another API of the instance (with orders in use, orders/v1 is refused). Letters, digits, '.', '_', '-' and '/', for example orders or sales/orders/v1",
          "pattern": "^(?!.*(^|/)\\.{1,2}(/|$))/?[A-Za-z0-9]([A-Za-z0-9._/-]*[A-Za-z0-9])?/?$",
          "maxLength": 400,
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 1,
          "target": "path"
        },
        "scope": {
          "type": "string",
          "title": "Scope",
          "description": "Scope of this application the API forwards to, at its domain. Leave empty only to give a backend URL instead",
          "additionalKeywords": {
            "enum": "[.scopes[]?.slug] | if length == 0 then [\"No scopes available for selected environment\"] else . end"
          },
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 2,
          "target": "scope"
        },
        "backend_url": {
          "type": "string",
          "title": "Backend URL",
          "description": "Instead of a scope, and only where the platform allows it and for the domains it lists: the URL the API forwards to, for example https://orders.example.com. A host name, never an IP address. Leave empty when a scope is chosen",
          "pattern": "^$|^https?://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/[A-Za-z0-9._~/-]*)?$",
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 3,
          "target": "backend_url"
        },
        "definition_type": {
          "type": "string",
          "title": "Definition",
          "description": "How the operations of the API are given. routes: the list of routes below. openapi: the OpenAPI contract below, imported whole. Fixed after creation",
          "enum": ["routes", "openapi"],
          "default": "routes",
          "editableOn": ["create"],
          "visibleOn": ["create", "read"],
          "order": 4,
          "target": "definition_type"
        },
        "routes": {
          "type": "array",
          "title": "Routes",
          "description": "With the routes definition: each path of the API and the methods it accepts. Every route goes to the same backend",
          "items": {
            "type": "object",
            "required": ["path", "methods"],
            "properties": {
              "path": {
                "type": "string",
                "title": "Path",
                "description": "URL template, relative to the API's path. Must start with /. Examples: /, /orders, /orders/{id}, /files/*",
                "pattern": "^/[A-Za-z0-9_.\\-{}/*]*$"
              },
              "methods": {
                "type": "array",
                "title": "Methods",
                "items": {
                  "type": "string",
                  "enum": ["GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"]
                },
                "uniqueItems": true,
                "minItems": 1
              },
              "policy_fragment": {
                "type": "string",
                "title": "Policy",
                "description": "Optional policy fragment for the operations of this route, in place of the API's default policy",
                "pattern": "^$|[A-Za-z0-9]([A-Za-z0-9_-]{0,78}[A-Za-z0-9])?$"
              }
            }
          },
          "default": [],
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 5,
          "target": "routes"
        },
        "openapi_specification": {
          "type": "string",
          "title": "OpenAPI contract",
          "description": "With the openapi definition: the contract, as OpenAPI 3 (JSON or YAML) or Swagger 2 (JSON). Each update replaces every operation of the API with the contract's. In a JSON contract an operation may name its own policy with x-apim-policy (it needs an operationId)",
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 6,
          "target": "openapi_specification"
        },
        "product_id": {
          "type": "string",
          "title": "Product",
          "description": "Optional identifier of a product of the instance the API is added to, to take its policies and subscriptions. Only the products the platform lists can be chosen. Empty uses the platform's default product, if it set one",
          "pattern": "^$|^[A-Za-z0-9]([A-Za-z0-9_-]{0,254}[A-Za-z0-9])?$",
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 7,
          "target": "product_id"
        },
        "policy_fragment": {
          "type": "string",
          "title": "Policy",
          "description": "Optional default policy of the API: a policy fragment of the instance applied to every operation that declares none of its own, after the policies of the instance and of the product. The form lists the ones a service may choose. Empty applies none",
          "pattern": "^$|^[A-Za-z0-9]([A-Za-z0-9_-]{0,78}[A-Za-z0-9])?$",
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 8,
          "target": "policy_fragment"
        },
        "subscription_required": {
          "type": "boolean",
          "title": "Subscription required",
          "description": "Whether calling the API takes a subscription key of the instance",
          "default": true,
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 9,
          "target": "subscription_required"
        },
        "display_name": {
          "type": "string",
          "title": "Display name",
          "description": "Name of the API as the instance shows it. Empty uses the service name",
          "maxLength": 300,
          "editableOn": ["create", "update"],
          "visibleOn": ["create", "update", "read"],
          "order": 10,
          "target": "display_name"
        },
        "api_url": {
          "type": "string",
          "title": "API URL",
          "description": "<gateway URL>/<path>",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 11,
          "target": "api_url"
        },
        "backend_service_url": {
          "type": "string",
          "title": "Forwards to",
          "description": "The URL of the backend: the domain of the scope, or the backend URL given",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 12,
          "target": "backend_service_url"
        },
        "effective_product_id": {
          "type": "string",
          "title": "Product in use",
          "description": "The product the API is in: the one chosen, or the platform's default",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 13,
          "target": "effective_product_id"
        },
        "api_name": {
          "type": "string",
          "title": "API",
          "description": "Identifier of the API and of its backend in the instance: <service slug>-<first 8 characters of the service id>",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 14,
          "target": "api_name"
        },
        "api_id": {
          "type": "string",
          "title": "API resource id",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 15,
          "target": "api_id"
        },
        "backend_id": {
          "type": "string",
          "title": "Backend resource id",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 16,
          "target": "backend_id"
        },
        "scope_id": {
          "type": "string",
          "title": "Scope id",
          "description": "The scope the API forwards to, when one is chosen",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 17,
          "target": "scope_id"
        },
        "gateway_url": {
          "type": "string",
          "title": "Gateway URL",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 18,
          "target": "gateway_url"
        },
        "api_management_name": {
          "type": "string",
          "title": "API Management instance",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 19,
          "target": "api_management_name"
        },
        "resource_group_name": {
          "type": "string",
          "title": "Resource group",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 20,
          "target": "resource_group_name"
        }
      }
    },
    "values": {}
  }
}
