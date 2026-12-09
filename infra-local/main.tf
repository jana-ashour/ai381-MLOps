# Lab 4, local path: my Lab 3 churn API, described as code, running on my own Docker.
# Three resources: a network, the image (pulled from GHCR) and the container that runs it.
# Run: terraform fmt, terraform validate, terraform plan, terraform apply.
# Provider docs: https://registry.terraform.io/providers/kreuzwerker/docker/latest/docs

locals {
  # Every resource gets these labels (course rule: owner, course and lab on everything).
  labels = {
    owner  = var.owner
    course = "AI381"
    lab    = "lab4"
  }
}

# A private network for the API, named from a variable and labelled.
resource "docker_network" "lab" {
  name = "net-${var.prefix}"

  dynamic "labels" {
    for_each = local.labels
    content {
      label = labels.key
      value = labels.value
    }
  }
}

# The image: my Lab 3 champion image, built and published to GHCR by CI and tagged with its commit SHA.
# Changing var.image_tag is how a new model version gets deployed.
resource "docker_image" "api" {
  name = "${var.image}:${var.image_tag}"

  # On destroy, remove the container but keep the downloaded image, so a rebuild does not pull it again.
  keep_locally = true
}

# The container that runs the API.
resource "docker_container" "api" {
  name  = "api-${var.prefix}"
  image = docker_image.api.image_id

  # Local self-healing: Docker restarts the API if it crashes, but not after I stop it on purpose.
  restart = "unless-stopped"

  # A hard memory cap and no extra swap (the local version of choosing a container size in the cloud).
  memory      = var.memory_mb
  memory_swap = var.memory_mb

  ports {
    internal = var.container_port
    external = var.host_port
  }

  networks_advanced {
    name = docker_network.lab.name
  }

  # Docker calls /health inside the container. The image has no curl, so the check uses Python.
  healthcheck {
    test           = ["CMD", "python", "-c", "import urllib.request; urllib.request.urlopen('http://localhost:${var.container_port}${var.health_path}', timeout=2)"]
    interval       = "10s"
    timeout        = "3s"
    start_period   = "10s"
    start_interval = "2s" # check every 2 s while starting, so a fresh container turns healthy fast
    retries        = 3
  }

  # terraform apply finishes only when the API is healthy, not just when the container has started.
  wait         = true
  wait_timeout = 90

  dynamic "labels" {
    for_each = local.labels
    content {
      label = labels.key
      value = labels.value
    }
  }
}
