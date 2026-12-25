terraform {
  required_version = ">= 1.7"

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = ">= 8.13.0" # detaching the last load balancer from a pool
    }
  }
}
