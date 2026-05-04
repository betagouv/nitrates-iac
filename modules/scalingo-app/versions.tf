terraform {
  required_version = ">= 1.11"

  required_providers {
    scalingo = {
      source  = "Scalingo/scalingo"
      version = "~> 2.7"
    }
  }
}
