{
  "name": "Azure API Management",
  "slug": "azure-api-management",
  "type": "dependency",
  "unique": false,
  "assignable_to": "any",
  "use_default_actions": true,
  "available_actions": [],
  "available_links": [
    "connect"
  ],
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
      "required": [],
      "properties": {
        "path": {
          "type": "string",
          "title": "Path",
          "description": "Public path of the API in the gateway: the paths of every linked application answer under <gateway URL>/<path>. The gateway removes it before forwarding. It must not start nor continue the path of another API of the instance (with orders in use, orders/v1 is refused). Letters, digits, '.', '_', '-' and '/', for example apis or sales/v1",
          "pattern": "^(?!.*(^|/)\\.{1,2}(/|$))/?[A-Za-z0-9]([A-Za-z0-9._/-]*[A-Za-z0-9])?/?$",
          "maxLength": 400,
          "editableOn": [
            "create",
            "update"
          ],
          "visibleOn": [
            "create",
            "update",
            "read"
          ],
          "order": 1
        },
        "product_id": {
          "type": "string",
          "title": "Product",
          "description": "Optional identifier of a product of the instance the API is added to, to take its policies and subscriptions. Only the products the platform lists can be chosen. Empty uses the platform's default product, if it set one",
          "pattern": "^$|^[A-Za-z0-9]([A-Za-z0-9_-]{0,254}[A-Za-z0-9])?$",
          "editableOn": [
            "create",
            "update"
          ],
          "visibleOn": [
            "create",
            "update",
            "read"
          ],
          "order": 2
        },
        "subscription_required": {
          "type": "boolean",
          "title": "Subscription required",
          "description": "Whether calling the API takes a subscription key of the instance",
          "default": true,
          "editableOn": [
            "create",
            "update"
          ],
          "visibleOn": [
            "create",
            "update",
            "read"
          ],
          "order": 3
        },
        "display_name": {
          "type": "string",
          "title": "Display name",
          "description": "Name of the API as the instance shows it. Empty uses the service name",
          "maxLength": 300,
          "editableOn": [
            "create",
            "update"
          ],
          "visibleOn": [
            "create",
            "update",
            "read"
          ],
          "order": 4
        },
        "api_url": {
          "type": "string",
          "title": "API URL",
          "description": "<gateway URL>/<path>: each link adds its own paths after it",
          "visibleOn": [
            "read"
          ],
          "editableOn": [],
          "order": 5
        },
        "effective_product_id": {
          "type": "string",
          "title": "Product in use",
          "description": "The product the API is in: the one chosen, or the platform's default",
          "visibleOn": [
            "read"
          ],
          "editableOn": [],
          "order": 6
        },
        "api_name": {
          "type": "string",
          "title": "API",
          "description": "Identifier of the API and of its backend in the instance: <service slug>-<first 8 characters of the service id>",
          "visibleOn": [
            "read"
          ],
          "editableOn": [],
          "order": 7
        },
        "api_id": {
          "type": "string",
          "title": "API resource id",
          "visibleOn": [
            "read"
          ],
          "editableOn": [],
          "order": 8
        },
        "gateway_url": {
          "type": "string",
          "title": "Gateway URL",
          "visibleOn": [
            "read"
          ],
          "editableOn": [],
          "order": 9
        },
        "api_management_name": {
          "type": "string",
          "title": "API Management instance",
          "visibleOn": [
            "read"
          ],
          "editableOn": [],
          "order": 10
        },
        "resource_group_name": {
          "type": "string",
          "title": "Resource group",
          "visibleOn": [
            "read"
          ],
          "editableOn": [],
          "order": 11
        }
      }
    },
    "values": {
      "subscription_required": true
    }
  }
}
