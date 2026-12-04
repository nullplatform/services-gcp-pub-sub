output "worker_principal" {
  description = "The worker's identity. Owners of imported topics grant it roles/pubsub.subscriber (subscribe links) and roles/pubsub.admin (publish links) on their topic."
  value       = local.worker_principal
}
