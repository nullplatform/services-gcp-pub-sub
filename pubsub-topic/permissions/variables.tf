variable "project_id" {
  type        = string
  description = "Project of the service: holds the link's subscription and the GKE cluster's Workload Identity pool (<project_id>.svc.id.goog)."
}

variable "topic_id" {
  type        = string
  description = "Full topic name, projects/<project>/topics/<name>, read from the service's own state. Another project when the topic is imported."
  validation {
    condition     = can(regex("^projects/[a-z][a-z0-9-]{4,28}[a-z0-9]/topics/[A-Za-z][A-Za-z0-9._~+%-]{2,254}$", var.topic_id))
    error_message = "topic_id must be projects/<project>/topics/<name>."
  }
}

variable "access" {
  type        = string
  default     = "publish"
  description = "publish: publisher on the topic. subscribe: a subscription of the link's own. publish-subscribe: both."
  validation {
    condition     = contains(["publish", "subscribe", "publish-subscribe"], var.access)
    error_message = "access must be publish, subscribe or publish-subscribe."
  }
}

variable "workload_identities" {
  type = list(object({
    namespace       = string
    service_account = string
  }))
  default     = []
  description = "Kubernetes service accounts of the scopes the link covers: each scope's own (np-scope-<scope id>, IAM.IDENTITY scope) or the app's shared one in the scope's environment (np-<application id>-<environment>), created by the scopes with IAM.MODE gke. Empty on unlink: destroy works from the state."
}

variable "subscription_name" {
  type        = string
  default     = ""
  description = "Name of the link's subscription, derived by build_context. Required when access includes subscribe."
}

variable "delivery" {
  type        = string
  default     = "pull"
  description = "pull: the app asks for messages. push: Pub/Sub POSTs each message to push_endpoint."
  validation {
    condition     = contains(["pull", "push"], var.delivery)
    error_message = "delivery must be pull or push."
  }
}

variable "push_endpoint" {
  type        = string
  default     = ""
  description = "HTTPS URL Pub/Sub POSTs messages to (delivery push)."
  validation {
    condition     = var.push_endpoint == "" || can(regex("^https://[^\\s]+$", var.push_endpoint))
    error_message = "push_endpoint must be an https:// URL."
  }
}

variable "push_service_account" {
  type        = string
  default     = ""
  description = "Google service account whose OIDC token Pub/Sub attaches to push requests, so the endpoint can verify them. Empty: push requests carry no token."
}

variable "ack_deadline_seconds" {
  type    = number
  default = 60
  validation {
    condition     = var.ack_deadline_seconds >= 10 && var.ack_deadline_seconds <= 600
    error_message = "ack_deadline_seconds must be from 10 to 600."
  }
}

variable "message_retention_days" {
  type        = number
  default     = 7
  description = "How long the subscription keeps unacknowledged messages, in days (1-7)."
  validation {
    condition     = var.message_retention_days >= 1 && var.message_retention_days <= 7 && floor(var.message_retention_days) == var.message_retention_days
    error_message = "message_retention_days must be a whole number from 1 to 7."
  }
}

variable "filter" {
  type        = string
  default     = ""
  description = "Attribute filter, e.g. attributes.type = \"order\". Fixed at creation: changing it recreates the subscription and drops its backlog."
}

variable "enable_message_ordering" {
  type        = bool
  default     = false
  description = "Deliver messages with the same ordering key in order. Fixed at creation."
}

variable "enable_exactly_once_delivery" {
  type        = bool
  default     = false
  description = "Acknowledged messages are never redelivered. Pull only."
}

variable "dead_letter_max_attempts" {
  type        = number
  default     = 0
  description = "Move a message to the link's dead-letter subscription after this many delivery attempts (5-100). 0 turns it off."
  validation {
    condition     = var.dead_letter_max_attempts == 0 || (var.dead_letter_max_attempts >= 5 && var.dead_letter_max_attempts <= 100)
    error_message = "dead_letter_max_attempts must be 0 (off) or from 5 to 100."
  }
}

variable "labels" {
  type    = map(string)
  default = {}
}

variable "kms_key_name" {
  type        = string
  default     = ""
  description = "Cloud KMS key for the link's dead-letter topic (CMEK), the same as the service's topics. Empty: Google-managed encryption."
  validation {
    condition     = var.kms_key_name == "" || can(regex("^projects/[a-z][a-z0-9-]{4,28}[a-z0-9]/locations/[a-z0-9-]+/keyRings/[A-Za-z0-9_-]{1,63}/cryptoKeys/[A-Za-z0-9_-]{1,63}$", var.kms_key_name))
    error_message = "kms_key_name must be projects/<project>/locations/<location>/keyRings/<ring>/cryptoKeys/<key>."
  }
}
