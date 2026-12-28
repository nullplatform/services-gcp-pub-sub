# Roles the worker needs, granted to the agent's Kubernetes service account
# through Workload Identity (no Google service account in between).

data "google_project" "this" {
  project_id = var.project_id
}

locals {
  worker_principal = format(
    "principal://iam.googleapis.com/projects/%s/locations/global/workloadIdentityPools/%s.svc.id.goog/subject/ns/%s/sa/%s",
    data.google_project.this.number, var.project_id, var.agent_namespace, var.agent_service_account,
  )
}

# Topics and subscriptions in the install's project: create, update, delete and
# set their IAM policy (the links grant on them), attach subscriptions to the
# topics, publish on the links' dead-letter topics (a subscription with a
# dead-letter policy needs it from its caller), and read the project number for
# the Workload Identity principals.
# Not limited by name (np-ps-*): pending to confirm that Pub/Sub honors
# resource.name IAM conditions before adding one.
resource "google_project_iam_custom_role" "pubsub_manager" {
  project     = var.project_id
  role_id     = var.role_id
  title       = "nullplatform Pub/Sub manager"
  description = "Manage the topics and subscriptions of the nullplatform Pub/Sub service and the access its links grant."
  permissions = [
    "pubsub.topics.create",
    "pubsub.topics.delete",
    "pubsub.topics.get",
    "pubsub.topics.update",
    "pubsub.topics.getIamPolicy",
    "pubsub.topics.setIamPolicy",
    "pubsub.topics.attachSubscription",
    "pubsub.topics.publish",
    "pubsub.subscriptions.create",
    "pubsub.subscriptions.delete",
    "pubsub.subscriptions.get",
    "pubsub.subscriptions.update",
    "pubsub.subscriptions.getIamPolicy",
    "pubsub.subscriptions.setIamPolicy",
    "resourcemanager.projects.get",
  ]
}

resource "google_project_iam_member" "pubsub_manager" {
  project = var.project_id
  role    = google_project_iam_custom_role.pubsub_manager.name
  member  = local.worker_principal
}

# Push subscriptions with authentication: the worker sets this service account
# on them (actAs). Pub/Sub's service agent mints the token; projects created
# after April 2021 already grant it that.
resource "google_service_account_iam_member" "push_act_as" {
  count = var.push_service_account == "" ? 0 : 1

  service_account_id = "projects/${var.project_id}/serviceAccounts/${var.push_service_account}"
  role               = "roles/iam.serviceAccountUser"
  member             = local.worker_principal
}

# CMEK: Pub/Sub's service agent encrypts and decrypts the messages with the
# key; without this grant, creating a topic with the key fails. The agent
# exists once the Pub/Sub API is enabled in the project.
resource "google_kms_crypto_key_iam_member" "pubsub_cmek" {
  count = var.kms_key_name == "" ? 0 : 1

  crypto_key_id = var.kms_key_name
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:service-${data.google_project.this.number}@gcp-sa-pubsub.iam.gserviceaccount.com"
}

# Imported topics: what the worker needs on a topic this install does not own.
resource "google_pubsub_topic_iam_member" "imported_attach" {
  for_each = { for t in var.imported_topics : t.topic => t if t.allow_subscribe }

  project = split("/", each.key)[1]
  topic   = split("/", each.key)[3]
  role    = "roles/pubsub.subscriber"
  member  = local.worker_principal
}

resource "google_pubsub_topic_iam_member" "imported_set_iam" {
  for_each = { for t in var.imported_topics : t.topic => t if t.allow_publish }

  project = split("/", each.key)[1]
  topic   = split("/", each.key)[3]
  role    = "roles/pubsub.admin"
  member  = local.worker_principal
}

# The tfstate bucket is shared with other services: objects only under this
# service's prefix (pubsub-topic/), plus the bucket itself so the backend can list.
resource "google_storage_bucket_iam_member" "tfstate" {
  count  = var.grant_tfstate_access ? 1 : 0
  bucket = var.tfstate_bucket
  role   = "roles/storage.objectAdmin"
  member = local.worker_principal

  condition {
    title       = "nullplatform-pubsub-topic-state"
    description = "Only this service's state, under pubsub-topic/."
    expression  = "resource.type == 'storage.googleapis.com/Bucket' || resource.name.startsWith('projects/_/buckets/${var.tfstate_bucket}/objects/pubsub-topic/')"
  }
}
