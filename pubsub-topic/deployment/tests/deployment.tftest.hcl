# Plan-only checks of the topic module, with a mocked google provider.

mock_provider "google" {}

variables {
  service_id = "3f887d63-bed5-4dbb-a522-861c854cfd6d"
  project_id = "acme-project"
  location   = "us-east1"
}

run "create_keeps_messages_in_the_region" {
  command = plan
  variables {
    topic_name             = "np-ps-orders-3f887d63"
    message_retention_days = 7
  }

  assert {
    condition     = length(google_pubsub_topic.this) == 1 && length(data.google_pubsub_topic.imported) == 0
    error_message = "create must own a topic and read none"
  }
  assert {
    condition     = google_pubsub_topic.this[0].message_storage_policy[0].allowed_persistence_regions == toset(["us-east1"]) && google_pubsub_topic.this[0].message_retention_duration == "604800s"
    error_message = "region restriction and retention in seconds"
  }
}

run "import_creates_nothing" {
  command = plan
  variables {
    mode           = "import"
    existing_topic = "projects/other-project/topics/payments"
  }

  assert {
    condition     = length(google_pubsub_topic.this) == 0 && output.topic_project == "other-project" && output.topic_name == "payments"
    error_message = "import must create no topic and point at the existing one"
  }
}

run "cmek_from_the_platform" {
  command = plan
  variables {
    topic_name   = "np-ps-orders-3f887d63"
    kms_key_name = "projects/acme-security/locations/us-east1/keyRings/pubsub/cryptoKeys/topics"
  }

  assert {
    condition     = google_pubsub_topic.this[0].kms_key_name == "projects/acme-security/locations/us-east1/keyRings/pubsub/cryptoKeys/topics"
    error_message = "the topic must use the platform's key"
  }
}
