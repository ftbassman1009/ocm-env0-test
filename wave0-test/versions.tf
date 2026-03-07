terraform {
  required_version = ">= 1.5.0"

  required_providers {
    # Must be oracle/oci (not hashicorp/oci). If you see "hashicorp/oci" in errors, delete .terraform and .terraform.lock.hcl and run terraform init -upgrade.
    oci = {
      source  = "oracle/oci"
      version = "~> 7.30.0"
    }
  }
}