terraform {
  required_version = ">= 1.5.0"

  required_providers {
    truenas = {
      source  = "truenas/truenas"
      version = "1.11.1"
    }
  }
}
