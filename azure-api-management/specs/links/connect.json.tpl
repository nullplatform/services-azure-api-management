{
  "name": "Connect",
  "slug": "connect",
  "unique": false,
  "assignable_to": "any",
  "use_default_actions": true,
  "selectors": {
    "category": "Networking",
    "imported": false,
    "provider": "Azure",
    "sub_category": "API Gateway"
  },
  "attributes": {
    "schema": {
      "type": "object",
      "$schema": "http://json-schema.org/draft-07/schema#",
      "required": [
        "routes"
      ],
      "properties": {
        "routes": {
          "type": "array",
          "title": "Routes",
          "description": "Paths of this application exposed on the service's API. Add one item per path.",
          "minItems": 1,
          "editableOn": [
            "create",
            "update"
          ],
          "visibleOn": [
            "create",
            "update",
            "read"
          ],
          "order": 1,
          "items": {
            "type": "object",
            "required": [
              "path"
            ],
            "properties": {
              "path": {
                "type": "string",
                "title": "Path",
                "pattern": "^/([a-zA-Z0-9_\\-\\.:\\*{}/]*)?$",
                "maxLength": 300,
                "description": "Path after the API's own, starting with /. Examples: /orders, /orders/:id, /files/* (* only as the last segment). A path and method another link already exposes on this API is refused"
              },
              "methods": {
                "type": "array",
                "title": "Verbs",
                "description": "HTTP methods exposed on this path. Defaults to ALL (any of them); pick specific verbs to expose only those.",
                "items": {
                  "type": "string",
                  "enum": [
                    "ALL",
                    "GET",
                    "POST",
                    "PUT",
                    "PATCH",
                    "DELETE",
                    "HEAD",
                    "OPTIONS"
                  ]
                },
                "uniqueItems": true,
                "default": [
                  "ALL"
                ]
              },
              "scope": {
                "type": "string",
                "title": "Scope",
                "pattern": "^$|^[a-z0-9]([a-z0-9-]*[a-z0-9])?$",
                "description": "Slug of the scope of this application that receives the traffic of this path, at its domain. Leave empty to use the application's scope in the link's dimensions: its only active one, or its only one when none is active. Required when that is ambiguous."
              }
            }
          }
        },
        "endpoints": {
          "type": "array",
          "title": "Endpoints",
          "description": "URL of every path this link exposes",
          "items": {
            "type": "string"
          },
          "editableOn": [],
          "visibleOn": [
            "read"
          ],
          "order": 2
        },
        "apim_api_url": {
          "type": "string",
          "title": "API URL",
          "description": "<gateway URL>/<path of the API>, exported as <SERVICE_SLUG>_APIM_API_URL",
          "export": true,
          "visibleOn": [
            "read"
          ],
          "editableOn": [],
          "order": 3
        },
        "apim_subscription_required": {
          "type": "boolean",
          "title": "Subscription required",
          "description": "Whether calling the API takes a subscription key; not exported",
          "visibleOn": [
            "read"
          ],
          "editableOn": [],
          "order": 4
        },
        "managed": {
          "type": "object",
          "title": "Managed",
          "description": "Identifiers of the operations and backends this link owns in the instance",
          "editableOn": [],
          "visibleOn": []
        }
      }
    },
    "values": {}
  }
}
