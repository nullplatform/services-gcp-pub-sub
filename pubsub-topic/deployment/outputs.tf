output "topic_id" {
  description = "Full topic name, projects/<project>/topics/<name>."
  value       = local.topic_id
}

output "topic_name" {
  value = local.topic_name
}

output "topic_project" {
  value = local.topic_project
}

output "mode" {
  value = var.mode
}

output "project_id" {
  description = "Project of the service: where the links create their subscriptions."
  value       = var.project_id
}
