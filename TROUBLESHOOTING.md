# Troubleshooting

## "A problem occurred while preparing the instance's VNIC" (instance launch fails after boot volume clone succeeds)

This is a VNIC-level error during instance create. Common causes and fixes:

1. **assign_public_ip** – Terraform now sets this explicitly (default **false**). If your subnet is private or you don't want a public IP, ensure `assign_public_ip = false` in your instance config (it's the default). If you need a public IP, set `assign_public_ip = true` for that instance in `terraform.tfvars`.

2. **Empty nsg_ids** – The module now sends `nsg_ids` only when the list is non-empty, to avoid API quirks. If you use NSGs, pass them as usual; if you have none, omit `nsg_ids` or leave it `[]`.

3. **Subnet vs instance AD** – The instance is placed in the same availability domain as the boot volume clone. Use a **regional** subnet (spans ADs) or a subnet in that same AD. A subnet in a different AD can cause VNIC preparation to fail.

4. **hostname_label** – If set, it must be unique within the subnet's DNS zone and valid. Try omitting it to see if the launch succeeds.

5. **private_ip** – If set, it must be free and within the subnet CIDR. Try omitting it to let OCI assign an IP.

6. **Retry** – The error sometimes is transient. Run `terraform apply` again once.

**Matching a working OCI CLI launch:** If you have a working CLI command like:

```bash
oci compute instance launch --availability-domain "kOpt:US-ASHBURN-AD-1" \
  --compartment-id "ocid1.compartment..." --shape "VM.Standard.E6.Flex" \
  --shape-config '{"ocpus": 1, "memoryInGBs": 16}' \
  --subnet-id "ocid1.subnet..." \
  --source-details '{"sourceType": "bootVolume", "bootVolumeId": "ocid1.bootvolume..."}' \
  --instance-options '{"areLegacyImdsEndpointsDisabled": true}' \
  --assign-public-ip false
```

then your Terraform instance config should match: **no** `nsg_ids`, **no** `hostname_label`, **no** `private_ip`, and **`assign_public_ip = false`** (the default). Example:

```hcl
instances = [
  {
    display_name              = "my-instance"
    boot_volume_source_ocid   = "ocid1.bootvolume..."
    block_volume_source_ocids = []
    subnet_id                 = "ocid1.subnet..."
    shape                     = "VM.Standard.E6.Flex"
    ocpus                     = 1
    memory_in_gbs             = 16
    assign_public_ip          = false
    # Omit nsg_ids, hostname_label, private_ip to match the CLI
  }
]
```

The module now defaults `assign_public_ip` to false and only sends `nsg_ids` when the list is non-empty so the request aligns with this CLI usage.

---

## "Provider registry.terraform.io/hashicorp/oci requires explicit configuration" / "did not find a proper configuration for tenancy"

Terraform is using the **legacy** OCI provider (`hashicorp/oci`) instead of **oracle/oci**. Force the correct provider with the steps below.

### Fix on your OCI Oracle Linux instance

Run these commands **from the directory that contains `versions.tf` and `provider.tf`** (your Terraform project root on the instance):

**Step 1 – Use the project’s CLI config** so the legacy `hashicorp/oci` provider is excluded:

```bash
cd /path/to/terraform   # e.g. /home/opc/terraform or wherever your .tf files are
export TF_CLI_CONFIG_FILE="$(pwd)/terraform.rc"
```

**Step 2 – Remove cache and lock file, then re-init:**

```bash
rm -rf .terraform .terraform.lock.hcl
terraform init -upgrade
```

**Step 3 – Confirm the lock file uses oracle/oci:**

```bash
grep "registry.terraform.io" .terraform.lock.hcl
```

You should see `oracle/oci`, not `hashicorp/oci`.

**Step 4 – Run plan (keep the same shell so `TF_CLI_CONFIG_FILE` is still set):**

```bash
terraform plan -var-file=terraform.tfvars
```

**Step 5 – For future runs**, either set the env var again or add it to your shell profile:

```bash
# So you don't have to export every time (optional)
echo 'export TF_CLI_CONFIG_FILE="/path/to/terraform/terraform.rc"' >> ~/.bashrc
source ~/.bashrc
```

### If you don’t have `terraform.rc` in the project

Ensure the repo (or copy of it) on the instance includes the file `terraform/terraform.rc`. That file tells Terraform to exclude `hashicorp/oci` so only `oracle/oci` is used.

### Why this happens

The old OCI provider was published as `hashicorp/oci`; the current one is `oracle/oci`. Terraform can still resolve the legacy source. Using `terraform.rc` with `exclude = ["registry.terraform.io/hashicorp/oci"]` prevents the legacy provider from being used so `oracle/oci` (from `versions.tf`) is used instead.

---

## "Module is incompatible with count, for_each, and depends_on" / "legacy module which contains its own local provider configurations"

This happens if you put a **provider block** (e.g. `provider "oci" { ... }`) or a **`provider.tf`** file inside the module folder (`modules/instance-from-volumes/`). Terraform then treats the module as a "legacy" module and the root cannot use `for_each` when calling it.

**Fix:** Remove only **`provider.tf`** (or any file that contains `provider "oci" { }`) from the module. The module **may** have a `versions.tf` that contains only `required_providers` (no provider block)—that is correct and does not break `for_each`.

```bash
# On your OCI instance, from the terraform root (directory that contains main.tf and provider.tf):
rm -f modules/instance-from-volumes/provider.tf
# Do NOT remove modules/instance-from-volumes/versions.tf if it only has required_providers
terraform plan -var-file=terraform.tfvars
```

Provider *configuration* (auth, region) must live only in the root. The module inherits the provider from the root.

---

## Volume clone tags not applied

OCI does not allow setting tags in the same API request as creating a boot or block volume clone. Use a **two-apply** workflow:

1. **First apply:** Keep `apply_volume_clone_tags_on_create = false` (default). Clones are created without tags.
2. **Second apply:** Set `apply_volume_clone_tags_on_create = true` in your tfvars (with `volume_clone_tags` set), then run `terraform apply` again. Terraform updates the existing clone resources to add the tags. No OCI CLI or extra tooling is required.

---

## Source volumes deleted after cloning

On every `plan` and `apply`, the module uses **data sources** to read the source boot and block volumes (for availability domain and, when not overridden, size/VPU). If those source volumes have been **terminated or deleted**, the data source lookups fail and Terraform errors (e.g. "not found" or 404).

To allow **plan/apply to succeed after the sources are gone**, set the optional overrides so the module does not look up the sources:

1. **Boot volume:** In the instance object, set:
   - **`boot_volume_availability_domain`** – copy from the boot volume clone in the Console (or from Terraform state/output), e.g. `"kOpt:US-ASHBURN-AD-1"`.
   - **`boot_volume_clone_size_in_gbs`** and **`boot_volume_clone_vpus_per_gb`** – required when using this override (use the clone’s current values).

2. **Block volumes:** In the instance object, set:
   - **`block_volume_availability_domains`** – list of availability domain names, one per block volume in the same order as `block_volume_source_ocids`.
   - Size/VPU via **`block_volume_clone_size_in_gbs`** / **`block_volume_clone_vpus_per_gb`** or the per-volume lists so each clone has values (required when using this override).

After setting these, the module skips the source-volume data lookups and uses your values instead, so plan/apply can run without the source volumes. **Do not remove** `boot_volume_source_ocid` or `block_volume_source_ocids` from your tfvars; they must stay so Terraform can continue to manage the clone resources.
