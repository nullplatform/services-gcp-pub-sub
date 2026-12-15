variable "project_id" {
  type        = string
  description = "Project the topics and the links' subscriptions are created in."
}

variable "role_id" {
  type        = string
  default     = "nullplatformPubsubManager"
  description = "ID of the worker's custom role. Unique per project, and a deleted one stays reserved for weeks: set a prefixed one when several installs share a project."

  validation {
    condition     = can(regex("^[a-zA-Z0-9_.]{3,64}$", var.role_id))
    error_message = "role_id: 3 to 64 letters, digits, underscores or dots."
  }
}

variable "agent_namespace" {
  type        = string
  default     = "nullplatform-tools"
  description = "Namespace of the agent's Kubernetes service account."
}

variable "agent_service_account" {
  type        = string
  default     = "nullplatform-agent"
  description = "Kubernetes service account the worker runs as."
}

variable "grant_tfstate_access" {
  type        = bool
  default     = true
  description = "Grant the worker object access on tfstate_bucket. Turn it off when another service install already grants the same principal the same role on that bucket: two owners of one binding means removing either install revokes it for both."
}

variable "tfstate_bucket" {
  type        = string
  description = "EXISTING bucket for the service's OpenTofu state. Shared with other services; this module only grants object access on it."
}

variable "push_service_account" {
  type        = string
  default     = ""
  description = "Email of the Google service account push subscriptions sign their OIDC token with (values.yaml push_service_account). Empty: no push authentication, nothing granted."
}

variable "imported_topics" {
  type = list(object({
    topic           = string
    allow_publish   = optional(bool, false)
    allow_subscribe = optional(bool, true)
  }))
  default     = []
  description = <<-EOT
    Topics outside this install (projects/<project>/topics/<name>) that services may import.
    allow_subscribe grants the worker pubsub.topics.attachSubscription on the topic (roles/pubsub.subscriber), so links can hang their subscriptions on it.
    allow_publish (opt-in, off by default) grants it roles/pubsub.admin on the topic, so publish links can grant publisher on it. That role can also change or delete the topic: no narrower predefined role sets a topic's IAM policy, and a custom role must live in the topic's project.
    Apply this only with credentials that can set IAM on those topics; otherwise the topic's owner grants the same roles to worker_principal.
  EOT
}

variable "kms_key_name" {
  type        = string
  default     = ""
  description = "Cloud KMS key the topics are encrypted with (values.yaml kms_key_name). Grants Pub/Sub's service agent of project_id encrypt and decrypt on it. Empty: Google-managed encryption, nothing granted."
}
