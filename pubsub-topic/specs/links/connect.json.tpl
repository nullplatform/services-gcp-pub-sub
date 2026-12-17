{
  "name": "Connect",
  "slug": "connect",
  "unique": false,
  "assignable_to": "any",
  "use_default_actions": true,
  "selectors": {
    "category": "Messaging",
    "imported": false,
    "provider": "GCP",
    "sub_category": "Pub/Sub"
  },
  "attributes": {
    "schema": {
      "type": "object",
      "$schema": "http://json-schema.org/draft-07/schema#",
      "required": [],
      "uiSchema": {
        "type": "VerticalLayout",
        "elements": [
          { "type": "Control", "label": "Access", "scope": "#/properties/access" },
          {
            "type": "Group",
            "label": "Subscription",
            "rule": { "effect": "SHOW", "condition": { "scope": "#/properties/access", "schema": { "enum": ["subscribe", "publish-subscribe"] } } },
            "elements": [
              { "type": "Control", "label": "Delivery", "scope": "#/properties/delivery" },
              {
                "type": "Control",
                "label": "Push Endpoint",
                "scope": "#/properties/push_endpoint",
                "rule": { "effect": "SHOW", "condition": { "scope": "#/properties/delivery", "schema": { "const": "push" } } }
              },
              { "type": "Control", "label": "Ack Deadline (seconds)", "scope": "#/properties/ack_deadline_seconds" },
              { "type": "Control", "label": "Retention (days)", "scope": "#/properties/message_retention_days" },
              { "type": "Control", "label": "Filter", "scope": "#/properties/filter" },
              { "type": "Control", "label": "Ordered Delivery", "scope": "#/properties/enable_message_ordering" },
              {
                "type": "Control",
                "label": "Exactly-Once Delivery",
                "scope": "#/properties/enable_exactly_once_delivery",
                "rule": { "effect": "SHOW", "condition": { "scope": "#/properties/delivery", "schema": { "const": "pull" } } }
              },
              { "type": "Control", "label": "Dead Letter After (attempts)", "scope": "#/properties/dead_letter_max_attempts" }
            ]
          },
          { "type": "Control", "label": "Subscription", "scope": "#/properties/subscription" },
          { "type": "Control", "label": "Dead-Letter Subscription", "scope": "#/properties/dead_letter_subscription" },
          { "type": "Control", "label": "Granted To", "scope": "#/properties/granted_to" },
          { "type": "Control", "label": "Roles", "scope": "#/properties/roles" }
        ]
      },
      "properties": {
        "access": {
          "type": "string",
          "title": "Access",
          "default": "publish",
          "oneOf": [
            { "const": "publish", "title": "Publish" },
            { "const": "subscribe", "title": "Subscribe" },
            { "const": "publish-subscribe", "title": "Publish and subscribe" }
          ],
          "description": "Publish grants roles/pubsub.publisher on the topic. Subscribe creates a subscription of this link's own and grants roles/pubsub.subscriber on it. Granted to the app's Kubernetes service account in the link's environment, np-<application id>-<environment> (Workload Identity; the scopes need IAM.MODE gke).",
          "editableOn": ["create", "update"],
          "order": 1
        },
        "delivery": {
          "type": "string",
          "title": "Delivery",
          "default": "pull",
          "oneOf": [
            { "const": "pull", "title": "Pull: the app asks for messages" },
            { "const": "push", "title": "Push: Pub/Sub sends each message to an HTTPS endpoint" }
          ],
          "editableOn": ["create", "update"],
          "order": 2
        },
        "push_endpoint": {
          "type": "string",
          "title": "Push Endpoint",
          "default": "",
          "pattern": "^(https://\\S+)?$",
          "description": "Public HTTPS URL that receives a POST per message and answers 2xx to acknowledge it.",
          "editableOn": ["create", "update"],
          "order": 3
        },
        "ack_deadline_seconds": {
          "type": "integer",
          "title": "Ack Deadline (seconds)",
          "default": 60,
          "minimum": 10,
          "maximum": 600,
          "description": "Time the app has to acknowledge a message before Pub/Sub delivers it again.",
          "editableOn": ["create", "update"],
          "order": 4
        },
        "message_retention_days": {
          "type": "integer",
          "title": "Retention (days)",
          "default": 7,
          "minimum": 1,
          "maximum": 7,
          "description": "How long unacknowledged messages wait in the subscription.",
          "editableOn": ["create", "update"],
          "order": 5
        },
        "filter": {
          "type": "string",
          "title": "Filter",
          "default": "",
          "description": "Deliver only messages whose attributes match, e.g. attributes.type = \"order\". Set at creation only.",
          "editableOn": ["create"],
          "order": 6
        },
        "enable_message_ordering": {
          "type": "boolean",
          "title": "Ordered Delivery",
          "default": false,
          "description": "Deliver messages that share an ordering key in the order they were published. The publisher has to set the key. Set at creation only.",
          "editableOn": ["create"],
          "order": 7
        },
        "enable_exactly_once_delivery": {
          "type": "boolean",
          "title": "Exactly-Once Delivery",
          "default": false,
          "description": "An acknowledged message is never delivered again. Pull only; adds latency.",
          "editableOn": ["create", "update"],
          "order": 8
        },
        "dead_letter_max_attempts": {
          "type": "integer",
          "title": "Dead Letter After (attempts)",
          "default": 0,
          "minimum": 0,
          "maximum": 100,
          "description": "After this many failed deliveries (5-100) a message moves to this link's dead-letter subscription. 0: off.",
          "editableOn": ["create", "update"],
          "order": 9
        },
        "subscription": {
          "type": "string",
          "title": "Subscription",
          "export": { "type": "environment_variable", "target": "PUBSUB_SUBSCRIPTION", "secret": false },
          "visibleOn": ["read"],
          "editableOn": [],
          "description": "projects/<project>/subscriptions/<name> (auto-populated, delivered as PUBSUB_SUBSCRIPTION)",
          "order": 10
        },
        "dead_letter_subscription": {
          "type": "string",
          "title": "Dead-Letter Subscription",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 11
        },
        "granted_to": {
          "type": "array",
          "items": { "type": "string" },
          "title": "Granted To",
          "visibleOn": ["read"],
          "editableOn": [],
          "description": "Workload Identity principals that got the access (auto-populated)",
          "order": 12
        },
        "roles": {
          "type": "array",
          "items": { "type": "string" },
          "title": "Roles",
          "visibleOn": ["read"],
          "editableOn": [],
          "description": "Roles granted and where (auto-populated)",
          "order": 13
        }
      }
    },
    "values": {}
  }
}
