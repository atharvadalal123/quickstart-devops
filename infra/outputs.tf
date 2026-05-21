output "gateway_public_ip" {
  description = "Public IP of the API gateway — use this in your curl command"
  value       = aws_instance.gateway.public_ip
}

output "gateway_public_dns" {
  description = "Public DNS of the API gateway"
  value       = aws_instance.gateway.public_dns
}

output "worker_a_private_ip" {
  description = "Private IP of Worker A (Python model host)"
  value       = aws_instance.worker_a.private_ip
}

output "worker_b_private_ip" {
  description = "Private IP of Worker B (TypeScript middleware)"
  value       = aws_instance.worker_b.private_ip
}

output "worker_c_private_ip" {
  description = "Private IP of Worker C (TypeScript orchestrator)"
  value       = aws_instance.worker_c.private_ip
}

output "curl_command" {
  description = "Ready-to-run curl command to test the API"
  value       = "curl -X POST http://${aws_instance.gateway.public_ip}/infer -H 'Content-Type: application/json' -d '{\"prompt\": \"What is the capital of France?\", \"max_tokens\": 128}'"
}
