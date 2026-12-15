{
  "name": "GCP Pub/Sub Topic",
  "slug": "gcp-pubsub-topic",
  "type": "dependency",
  "unique": false,
  "assignable_to": "any",
  "use_default_actions": true,
  "available_links": ["connect"],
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
          { "type": "Control", "label": "Topic", "scope": "#/properties/mode" },
          {
            "type": "Control",
            "label": "Existing Topic",
            "scope": "#/properties/existing_topic",
            "rule": { "effect": "SHOW", "condition": { "scope": "#/properties/mode", "schema": { "const": "import" } } }
          },
          {
            "type": "Control",
            "label": "Topic Retention (days)",
            "scope": "#/properties/message_retention_days",
            "rule": { "effect": "SHOW", "condition": { "scope": "#/properties/mode", "schema": { "const": "create" } } }
          },
          {
            "type": "Control",
            "label": "Keep Messages in the Region",
            "scope": "#/properties/restrict_to_region",
            "rule": { "effect": "SHOW", "condition": { "scope": "#/properties/mode", "schema": { "const": "create" } } }
          },
          { "type": "Control", "label": "Topic Name", "scope": "#/properties/topic_id" }
        ]
      },
      "properties": {
        "mode": {
          "type": "string",
          "title": "Topic",
          "default": "create",
          "oneOf": [
            { "const": "create", "title": "Create a new topic" },
            { "const": "import", "title": "Use an existing topic" }
          ],
          "description": "Create a topic this service owns, or connect apps to a topic that already exists (possibly in another project). Deleting an imported service never touches the topic.",
          "editableOn": ["create"],
          "order": 1
        },
        "existing_topic": {
          "type": "string",
          "title": "Existing Topic",
          "default": "",
          "pattern": "^(projects/[a-z][a-z0-9-]{4,28}[a-z0-9]/topics/[A-Za-z][A-Za-z0-9._~+%-]{2,254})?$",
          "description": "Full name of the topic, projects/<project>/topics/<name>. Its owner has to let the platform attach subscriptions (subscribe links) and grant publisher (publish links) on it.",
          "editableOn": ["create"],
          "order": 2
        },
        "message_retention_days": {
          "type": "integer",
          "title": "Topic Retention (days)",
          "default": 0,
          "minimum": 0,
          "maximum": 31,
          "description": "Keep published messages on the topic so a subscription can replay them, even after they were acknowledged. 0: off.",
          "editableOn": ["create", "update"],
          "order": 3
        },
        "restrict_to_region": {
          "type": "boolean",
          "title": "Keep Messages in the Region",
          "default": true,
          "description": "Store messages only in the platform's region. Off: Google may store them in any region.",
          "editableOn": ["create", "update"],
          "order": 4
        },
        "topic_id": {
          "type": "string",
          "title": "Topic Name",
          "export": { "type": "environment_variable", "target": "PUBSUB_TOPIC", "secret": false },
          "visibleOn": ["read"],
          "editableOn": [],
          "description": "projects/<project>/topics/<name> (auto-populated, delivered as PUBSUB_TOPIC)",
          "order": 5
        },
        "topic_project": {
          "type": "string",
          "title": "Topic Project",
          "visibleOn": ["read"],
          "editableOn": [],
          "order": 6
        },
        "project_id": {
          "type": "string",
          "title": "Project",
          "export": { "type": "environment_variable", "target": "PUBSUB_PROJECT_ID", "secret": false },
          "visibleOn": ["read"],
          "editableOn": [],
          "description": "Project of the links' subscriptions (auto-populated, delivered as PUBSUB_PROJECT_ID)",
          "order": 7
        }
      }
    },
    "values": {}
  }
}
