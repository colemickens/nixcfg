output "webhook_endpoint" {
  value = module.runners.webhook.endpoint
}

output "webhook_secret" {
  value     = random_id.webhook_secret.hex
  sensitive = true
}
