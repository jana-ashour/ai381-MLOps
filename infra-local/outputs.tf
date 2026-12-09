# What Terraform reports after apply (also: terraform output, terraform output -raw app_url).

output "app_url" {
  description = "Address of the API on this laptop. The smoke test calls it."
  value       = "http://localhost:${var.host_port}"
}

output "health_url" {
  description = "The health endpoint: curl it to check the API is up"
  value       = "http://localhost:${var.host_port}${var.health_path}"
}

output "container_name" {
  description = "Name of the running container (for docker ps, docker logs)"
  value       = docker_container.api.name
}

output "image" {
  description = "The exact image and tag that is running (the tag is the commit SHA that built it)"
  value       = docker_image.api.name
}

output "network" {
  description = "The Docker network the API is attached to"
  value       = docker_network.lab.name
}
