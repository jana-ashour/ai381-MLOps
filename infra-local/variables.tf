variable "owner" {
  description = "Your name or GitHub user, used in the labels"
  type        = string
}

variable "prefix" {
  description = "Short prefix for every resource name, for example ai381-talomari"
  type        = string
  default     = "ai381-lab4"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{2,30}$", var.prefix))
    error_message = "prefix must be 3 to 31 lowercase letters, digits or dashes."
  }
}

variable "image" {
  description = "Container image to run, for example ghcr.io/<user>/<your-image-name> (your Lab 3 image)"
  type        = string
}

variable "image_tag" {
  description = "Image tag: the short commit SHA built by CI"
  type        = string

  validation {
    condition     = var.image_tag != "latest"
    error_message = "Pin the image to a commit SHA, not 'latest', so every deployment is reproducible."
  }
}

variable "host_port" {
  description = "Port on your laptop where the API answers"
  type        = number
  default     = 8000
}

variable "container_port" {
  description = "Port the API listens on inside the container"
  type        = number
  default     = 8000
}

variable "memory_mb" {
  description = "Memory limit for the container, in MB"
  type        = number
  default     = 384

  validation {
    condition     = var.memory_mb >= 256 && var.memory_mb <= 2048
    error_message = "memory_mb must be between 256 and 2048: the API uses about 125 MB, and this is a laptop."
  }
}

variable "health_path" {
  description = "Health check path of your API"
  type        = string
  default     = "/health"
}

variable "docker_host" {
  description = "Docker engine address. Leave the default on Linux, macOS and WSL; on Windows use npipe:////./pipe/docker_engine"
  type        = string
  default     = "unix:///var/run/docker.sock"
}
