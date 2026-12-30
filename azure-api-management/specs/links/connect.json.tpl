{
  "name": "Connect",
  "slug": "connect",
  "unique": true,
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
      "required": [],
      "properties": {
        "apim_api_url": {
          "type": "string",
          "title": "API URL",
          "description": "<gateway URL>/<path>, exported as <SERVICE_SLUG>_APIM_API_URL",
          "export": true,
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 1
        },
        "apim_api_path": {
          "type": "string",
          "title": "Path",
          "description": "Public path of the API in the gateway, exported as <SERVICE_SLUG>_APIM_API_PATH",
          "export": true,
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 2
        },
        "apim_subscription_required": {
          "type": "boolean",
          "title": "Subscription required",
          "description": "Whether calling the API takes a subscription key; not exported",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 3
        }
      }
    },
    "values": {}
  }
}
