# Instance Principal only (no API keys). Run Terraform from an OCI compute instance
# (e.g. Oracle Linux); the instance's dynamic group must have the required IAM policies.
provider "oci" {
  auth   = "InstancePrincipal"
  region = var.region
}