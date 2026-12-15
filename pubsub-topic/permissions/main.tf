# A link gives the linked app's Kubernetes service account in the link's
# environment, np-<application id>-<environment>, access through Workload
# Identity: no Google service account and no key. The scopes create that
# service account when they run with IAM.MODE gke, and every scope of the app in
# that environment runs as it. The binding may precede it: GCP accepts a
# principal that does not exist yet, and access starts when the scopes use it.
#
# publish:   roles/pubsub.publisher on the topic.
# subscribe: a subscription of the link's own, in the service's project, and
#            roles/pubsub.subscriber on that subscription only.

data "google_project" "this" {
  project_id = var.project_id
}

locals {
  publish   = contains(["publish", "publish-subscribe"], var.access)
  subscribe = contains(["subscribe", "publish-subscribe"], var.access)
  push      = local.subscribe && var.delivery == "push"
  dlq       = local.subscribe && var.dead_letter_max_attempts > 0

  principals = {
    for wi in var.workload_identities : "${wi.namespace}/${wi.service_account}" => format(
      "principal://iam.googleapis.com/projects/%s/locations/global/workloadIdentityPools/%s.svc.id.goog/subject/ns/%s/sa/%s",
      data.google_project.this.number, var.project_id, wi.namespace, wi.service_account,
    )
  }

  # Moves messages to the dead-letter topic and acknowledges them on the
  # subscription: it needs publisher on the one and subscriber on the other.
  pubsub_service_agent = "serviceAccount:service-${data.google_project.this.number}@gcp-sa-pubsub.iam.gserviceaccount.com"

  link_labels = merge(var.labels, { managed-by = "nullplatform" })
}

# --- publish ----------------------------------------------------------------

# On an imported topic of another project this needs pubsub.topics.setIamPolicy
# there, which only the topic's owner can give; build_permissions_context
# checks it first and fails with what to ask for.
resource "google_pubsub_topic_iam_member" "publisher" {
  for_each = local.publish ? local.principals : {}

  project = split("/", var.topic_id)[1]
  topic   = split("/", var.topic_id)[3]
  role    = "roles/pubsub.publisher"
  member  = each.value
}

# --- subscribe --------------------------------------------------------------

resource "google_pubsub_subscription" "this" {
  count = local.subscribe ? 1 : 0

  name    = var.subscription_name
  project = var.project_id
  topic   = var.topic_id

  ack_deadline_seconds         = var.ack_deadline_seconds
  message_retention_duration   = "${var.message_retention_days * 86400}s"
  filter                       = var.filter
  enable_message_ordering      = var.enable_message_ordering
  enable_exactly_once_delivery = local.push ? false : var.enable_exactly_once_delivery

  # Never expire: by default a subscription with no activity for 31 days is
  # deleted, which would break the link silently.
  expiration_policy {
    ttl = ""
  }

  # Redeliveries back off instead of retrying at once.
  retry_policy {
    minimum_backoff = "10s"
    maximum_backoff = "600s"
  }

  dynamic "push_config" {
    for_each = local.push ? [var.push_endpoint] : []
    content {
      push_endpoint = push_config.value
      dynamic "oidc_token" {
        for_each = var.push_service_account == "" ? [] : [var.push_service_account]
        content {
          service_account_email = oidc_token.value
          audience              = push_config.value
        }
      }
    }
  }

  dynamic "dead_letter_policy" {
    for_each = local.dlq ? [google_pubsub_topic.dead_letter[0].id] : []
    content {
      dead_letter_topic     = dead_letter_policy.value
      max_delivery_attempts = var.dead_letter_max_attempts
    }
  }

  labels = local.link_labels
}

resource "google_pubsub_subscription_iam_member" "subscriber" {
  for_each = local.subscribe ? local.principals : {}

  project      = var.project_id
  subscription = google_pubsub_subscription.this[0].name
  role         = "roles/pubsub.subscriber"
  member       = each.value
}

# --- dead letter ------------------------------------------------------------
# A topic of the link's own, plus a subscription on it: a topic with no
# subscription drops what it receives. The app can read and acknowledge the
# dead letters from <subscription>-dlq.

resource "google_pubsub_topic" "dead_letter" {
  count = local.dlq ? 1 : 0

  name         = "${var.subscription_name}-dlq"
  project      = var.project_id
  kms_key_name = var.kms_key_name == "" ? null : var.kms_key_name
  labels       = local.link_labels

  lifecycle {
    ignore_changes = [kms_key_name]
  }
}

resource "google_pubsub_subscription" "dead_letter" {
  count = local.dlq ? 1 : 0

  name                       = "${var.subscription_name}-dlq"
  project                    = var.project_id
  topic                      = google_pubsub_topic.dead_letter[0].id
  message_retention_duration = "604800s"

  expiration_policy {
    ttl = ""
  }

  labels = local.link_labels
}

resource "google_pubsub_topic_iam_member" "dead_letter_publisher" {
  count = local.dlq ? 1 : 0

  project = var.project_id
  topic   = google_pubsub_topic.dead_letter[0].name
  role    = "roles/pubsub.publisher"
  member  = local.pubsub_service_agent
}

resource "google_pubsub_subscription_iam_member" "dead_letter_forwarder" {
  count = local.dlq ? 1 : 0

  project      = var.project_id
  subscription = google_pubsub_subscription.this[0].name
  role         = "roles/pubsub.subscriber"
  member       = local.pubsub_service_agent
}

resource "google_pubsub_subscription_iam_member" "dead_letter_reader" {
  for_each = local.dlq ? local.principals : {}

  project      = var.project_id
  subscription = google_pubsub_subscription.dead_letter[0].name
  role         = "roles/pubsub.subscriber"
  member       = each.value
}
