# mode create: this service owns the topic. mode import: it only reads an
# existing topic, which may live in another project; a destroy then removes
# nothing, so deleting the service never touches the topic.

locals {
  create = var.mode == "create"
}

resource "google_pubsub_topic" "this" {
  count = local.create ? 1 : 0

  name    = var.topic_name
  project = var.project_id

  # Empty string: no topic retention. Otherwise whole days, in seconds.
  message_retention_duration = var.message_retention_days == 0 ? null : "${var.message_retention_days * 86400}s"

  dynamic "message_storage_policy" {
    for_each = var.restrict_to_region ? [var.location] : []
    content {
      allowed_persistence_regions = [message_storage_policy.value]
    }
  }

  # CMEK from the platform configuration. Set at creation only: Pub/Sub does
  # not re-encrypt stored messages, and replacing the topic would detach every
  # subscription, so a later change of the configured key is ignored here.
  kms_key_name = var.kms_key_name == "" ? null : var.kms_key_name

  lifecycle {
    ignore_changes = [kms_key_name]
  }

  labels = merge(var.labels, {
    managed-by              = "nullplatform"
    nullplatform-service-id = lower(var.service_id)
  })
}

# Fails the action when the topic does not exist or the worker cannot read it,
# so an import never succeeds against a typo.
data "google_pubsub_topic" "imported" {
  count = local.create ? 0 : 1

  project = split("/", var.existing_topic)[1]
  name    = split("/", var.existing_topic)[3]
}

locals {
  topic_id      = local.create ? google_pubsub_topic.this[0].id : data.google_pubsub_topic.imported[0].id
  topic_project = local.create ? var.project_id : split("/", var.existing_topic)[1]
  topic_name    = local.create ? google_pubsub_topic.this[0].name : split("/", var.existing_topic)[3]
}
