terraform {
  required_version = ">= 1.6.0"
  required_providers {
    google = {
      source = "hashicorp/google"
      # Same range as the other services' requirements: they are applied from
      # infrastructure layers that may still run 5.x.
      version = ">= 5.40, < 7.0"
    }
  }
}
