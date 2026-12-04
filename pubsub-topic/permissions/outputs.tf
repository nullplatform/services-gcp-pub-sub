output "granted_to" {
  value = sort(values(local.principals))
}

output "roles" {
  description = "What the link granted, as <role> on <resource>."
  value = concat(
    local.publish ? ["roles/pubsub.publisher on ${var.topic_id}"] : [],
    local.subscribe ? ["roles/pubsub.subscriber on ${try(google_pubsub_subscription.this[0].id, "")}"] : [],
  )
}

output "subscription" {
  description = "Full subscription name, projects/<project>/subscriptions/<name>. Empty without subscribe."
  value       = try(google_pubsub_subscription.this[0].id, "")
}

output "dead_letter_subscription" {
  value = try(google_pubsub_subscription.dead_letter[0].id, "")
}
