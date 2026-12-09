terraform {
  required_version = ">= 1.9"

  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 3.6"
    }
  }

  # State: on the local path the state is a file on my laptop (infra-local/terraform.tfstate).
  # .gitignore keeps it out of Git: it can hold secrets, and two copies of it in Git would disagree.
  # A team keeps state remotely with locking (the Azure path uses Azure Storage; the blob lease is the lock),
  # so two people cannot apply at the same time and everyone plans against the same state.
}

# The provider talks to Docker Desktop on this computer. WSL, Linux and macOS use the default socket.
# On Windows (PowerShell or Git Bash), set in terraform.tfvars:  docker_host = "npipe:////./pipe/docker_engine"
provider "docker" {
  host = var.docker_host
}
