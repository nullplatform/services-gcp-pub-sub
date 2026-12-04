variable "service_id" {
  type        = string
  description = "nullplatform service id; labels the topic."
}

variable "mode" {
  type        = string
  default     = "create"
  description = "create: this service owns a new topic. import: it references an existing topic and never changes or deletes it."
  validation {
    condition     = contains(["create", "import"], var.mode)
    error_message = "mode must be create or import."
  }
}

variable "topic_name" {
  type        = string
  default     = ""
  description = "Name of the topic to create (mode create), derived once by build_context and then pinned."
  validation {
    condition     = var.topic_name == "" || (can(regex("^[A-Za-z][A-Za-z0-9._~+%-]{2,254}$", var.topic_name)) && !startswith(lower(var.topic_name), "goog"))
    error_message = "topic_name must be 3-255 characters, start with a letter, use letters, digits and . _ ~ + % -, and not start with goog."
  }
}

variable "existing_topic" {
  type        = string
  default     = ""
  description = "Full name of the topic to reference (mode import): projects/<project>/topics/<name>."
  validation {
    condition     = var.existing_topic == "" || can(regex("^projects/[a-z][a-z0-9-]{4,28}[a-z0-9]/topics/[A-Za-z][A-Za-z0-9._~+%-]{2,254}$", var.existing_topic))
    error_message = "existing_topic must be projects/<project>/topics/<name>."
  }
}

variable "project_id" {
  type        = string
  description = "Project the created topic lives in."
}

variable "location" {
  type        = string
  description = "Region the messages are stored in when restrict_to_region is on."
}

variable "message_retention_days" {
  type        = number
  default     = 0
  description = "Keep published messages on the topic, acknowledged or not, so a subscription can seek back to them. 0 turns it off; up to 31."
  validation {
    condition     = var.message_retention_days >= 0 && var.message_retention_days <= 31 && floor(var.message_retention_days) == var.message_retention_days
    error_message = "message_retention_days must be a whole number from 0 to 31."
  }
}

variable "restrict_to_region" {
  type        = bool
  default     = true
  description = "Store messages only in location (message storage policy). Off: Google picks the regions."
}

variable "labels" {
  type    = map(string)
  default = {}
}

variable "kms_key_name" {
  type        = string
  default     = ""
  description = "Cloud KMS key that encrypts the topic's messages (CMEK). Empty: Google-managed encryption. Applies when the topic is created; an existing topic keeps its key."
  validation {
    condition     = var.kms_key_name == "" || can(regex("^projects/[a-z][a-z0-9-]{4,28}[a-z0-9]/locations/[a-z0-9-]+/keyRings/[A-Za-z0-9_-]{1,63}/cryptoKeys/[A-Za-z0-9_-]{1,63}$", var.kms_key_name))
    error_message = "kms_key_name must be projects/<project>/locations/<location>/keyRings/<ring>/cryptoKeys/<key>."
  }
}
