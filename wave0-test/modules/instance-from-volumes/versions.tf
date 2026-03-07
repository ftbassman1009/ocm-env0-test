# Declare that this module needs the OCI provider. Provider *configuration* (auth, region) comes from the root only.
# Do NOT add a provider "oci" { } block here — that would make this a legacy module and break for_each in the root.
terraform {
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = ">= 5.0.0"
    }
  }
}
