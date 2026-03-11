# instance-from-volumes module

This module has a `versions.tf` that only declares **required_providers** (oci = oracle/oci). That is correct and does not break `for_each`.

Do **not** add a **provider block** (`provider "oci" { ... }`) or a full `provider.tf` in this directory. Provider *configuration* (auth, region) must live only in the **root** module. If you add a provider block here, Terraform treats this as a "legacy module" and the root cannot use `for_each`, `count`, or `depends_on` when calling it.

## Volume clone tags

OCI does not allow setting tags in the same API request as creating a boot or block volume clone. Use `apply_volume_clone_tags_on_create = false` (default) on the first apply so clones are created without tags; then set `apply_volume_clone_tags_on_create = true` and run apply again to add tags via Terraform update. No OCI CLI required.
