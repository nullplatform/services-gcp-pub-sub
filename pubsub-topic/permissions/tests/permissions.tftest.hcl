# Plan-only checks of what a link creates, with a mocked google provider.

mock_provider "google" {
  mock_data "google_project" {
    defaults = { number = "123456789012" }
  }
}

variables {
  project_id          = "acme-project"
  topic_id            = "projects/acme-project/topics/np-ps-orders-3f887d63"
  subscription_name   = "np-ps-orders-3f887d63-9a1b2c3d"
  workload_identities = [{ namespace = "nullplatform", service_account = "np-123-development" }]
}

run "publish_grants_publisher_only" {
  command = plan
  variables { access = "publish" }

  assert {
    condition     = length(google_pubsub_topic_iam_member.publisher) == 1 && length(google_pubsub_subscription.this) == 0
    error_message = "publish must grant publisher on the topic and create no subscription"
  }
  assert {
    condition     = google_pubsub_topic_iam_member.publisher["nullplatform/np-123-development"].member == "principal://iam.googleapis.com/projects/123456789012/locations/global/workloadIdentityPools/acme-project.svc.id.goog/subject/ns/nullplatform/sa/np-123-development"
    error_message = "publisher must go to the app's Workload Identity principal"
  }
}

run "subscribe_creates_a_pull_subscription_that_never_expires" {
  command = plan
  variables { access = "subscribe" }

  assert {
    condition     = length(google_pubsub_topic_iam_member.publisher) == 0 && length(google_pubsub_subscription.this) == 1
    error_message = "subscribe must create the link's subscription and grant nothing on the topic"
  }
  assert {
    condition     = google_pubsub_subscription.this[0].expiration_policy[0].ttl == "" && length(google_pubsub_subscription.this[0].push_config) == 0
    error_message = "the subscription must be pull and never expire"
  }
  assert {
    condition     = length(google_pubsub_subscription_iam_member.subscriber) == 1 && length(google_pubsub_topic.dead_letter) == 0
    error_message = "subscriber on the subscription, no dead letter by default"
  }
}

run "push_with_oidc_and_no_exactly_once" {
  command = plan
  variables {
    access                       = "subscribe"
    delivery                     = "push"
    push_endpoint                = "https://orders.example.com/pubsub"
    push_service_account         = "pubsub-push@acme-project.iam.gserviceaccount.com"
    enable_exactly_once_delivery = true
  }

  assert {
    condition     = google_pubsub_subscription.this[0].push_config[0].oidc_token[0].service_account_email == "pubsub-push@acme-project.iam.gserviceaccount.com"
    error_message = "push must sign with the configured service account"
  }
  assert {
    condition     = google_pubsub_subscription.this[0].enable_exactly_once_delivery == false
    error_message = "exactly-once must stay off on push"
  }
}

run "dead_letter_creates_topic_subscription_and_service_agent_grants" {
  command = plan
  variables {
    access                   = "publish-subscribe"
    dead_letter_max_attempts = 5
  }

  assert {
    condition     = length(google_pubsub_topic.dead_letter) == 1 && length(google_pubsub_subscription.dead_letter) == 1
    error_message = "dead letter needs its topic and a subscription on it"
  }
  assert {
    condition     = google_pubsub_topic_iam_member.dead_letter_publisher[0].member == "serviceAccount:service-123456789012@gcp-sa-pubsub.iam.gserviceaccount.com"
    error_message = "the Pub/Sub service agent must publish to the dead-letter topic"
  }
  assert {
    condition     = length(google_pubsub_topic_iam_member.publisher) == 1
    error_message = "publish-subscribe must also grant publisher"
  }
}

run "imported_topic_in_another_project" {
  command = plan
  variables {
    access   = "publish"
    topic_id = "projects/other-project/topics/payments"
  }

  assert {
    condition     = google_pubsub_topic_iam_member.publisher["nullplatform/np-123-development"].project == "other-project" && google_pubsub_topic_iam_member.publisher["nullplatform/np-123-development"].topic == "payments"
    error_message = "publisher must be granted on the imported topic, in its own project"
  }
}

run "invalid_dead_letter_attempts_fail" {
  command = plan
  variables {
    access                   = "subscribe"
    dead_letter_max_attempts = 3
  }
  expect_failures = [var.dead_letter_max_attempts]
}

run "dead_letter_topic_uses_the_platform_key" {
  command = plan
  variables {
    access                   = "subscribe"
    dead_letter_max_attempts = 5
    kms_key_name             = "projects/acme-security/locations/us-east1/keyRings/pubsub/cryptoKeys/topics"
  }

  assert {
    condition     = google_pubsub_topic.dead_letter[0].kms_key_name == "projects/acme-security/locations/us-east1/keyRings/pubsub/cryptoKeys/topics"
    error_message = "the dead-letter topic must use the same key"
  }
}
