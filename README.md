# OCI Compute from Replicated Boot and Block Volumes

Terraform modules to launch OCI compute instances from **cloned** boot and block volumes (e.g. replicated/source volumes). Uses **Instance Principal only** (no API keys): Terraform must be run from an **OCI compute instance** (e.g. Oracle Linux).

## Features

- **Boot volume clone**: One source boot volume OCID per instance → clone → launch instance from clone
- **Block volume clones**: List of source block volume OCIDs → clone each → attach to the instance
- **Tags**: Apply `freeform_tags` and `defined_tags` to instances and to boot/block volume clones (volume clone tags use a two-apply step — see [Volume clone tags](#volume-clone-tags) below)
- **Networking**: Subnet, NSGs, optional private IP and hostname for primary VNIC
- **Shape**: Configurable shape (e.g. `VM.Standard.E4.Flex`) with OCPUs and memory
- **Compartment**: All resources (instance + volume clones) created in a single compartment
- **Instance Principal only**: No API keys; run from an OCI instance with a dynamic group and IAM policies

## Prerequisites

1. **Runner**: Terraform must run on an **OCI compute instance** (e.g. Oracle Linux 9) in the same region as the target resources. See [Install on Oracle Linux 9](docs/INSTALL_ORACLE_LINUX.md).
2. **Dynamic group**: An OCI dynamic group that matches this instance (e.g. by instance OCID or compartment).
3. **IAM policies**: The dynamic group must be allowed to:
   - Manage compute instances, boot volumes, block volumes, volume attachments
   - Read boot/block volumes (for cloning) and subnets/NSGs
   - Use VNIC and networking as needed

Example policy (adjust compartment/group names):

```hcl
Allow dynamic-group <dynamic_group_name> to manage instance-family in compartment <compartment_name>
Allow dynamic-group <dynamic_group_name> to manage volume-family in compartment <compartment_name>
Allow dynamic-group <dynamic_group_name> to manage virtual-network-family in compartment <compartment_name>
Allow dynamic-group <dynamic_group_name> to read boot-volumes in compartment <compartment_name>
Allow dynamic-group <dynamic_group_name> to read volumes in compartment <compartment_name>
```

## Layout

```
terraform/
  main.tf                 # Root: calls instance-from-volumes per instance
  variables.tf            # Root variables (instances list, tags, compartment, etc.)
  outputs.tf              # Instance IDs, IPs, volume clone IDs
  provider.tf             # OCI provider config (root only; do not copy into module)
  versions.tf             # Terraform and provider version constraints (root only)
  terraform.rc             # Excludes legacy hashicorp/oci so oracle/oci is used
  init.sh                 # One-time init script: use this so oracle/oci is selected
  terraform.tfvars.example
  terraform.tfvars.single-instance.template   # minimal one-instance template for each run
  docs/
    CREATING_TFVARS.md   # how to create tfvars repeatedly for different runs
    MANAGE_EXISTING_CLONES.md  # disassociate clones from sources for rest of lifecycle
    CICD_TWO_REPOS.md    # CI/CD: modules in one repo, tfvars in another (e.g. GitHub)
    RMS_STACK.md         # Run as an OCI Resource Manager stack (variables via JSON import)
    RMS_GITHUB.md        # RMS with GitHub: private repos, two-repo (root vs modules)
    INSTALL_ORACLE_LINUX.md   # Install on OCI instance (Oracle Linux 9)
    INSTALL_WINDOWS_SERVER.md # No API keys: use an OCI instance; see Oracle Linux doc
  modules/
    instance-from-volumes/
      main.tf             # Boot clone, block clones, instance, attachments
      variables.tf
      outputs.tf
      versions.tf         # required_providers only (no provider block — that would break for_each)
```

## Usage

1. **Create a var file for this run** (use one of these):
   - **Minimal (one instance):** copy `terraform.tfvars.single-instance.template` to `terraform.tfvars` or `run-<name>.tfvars`, then replace the OCID and subnet placeholders.
   - **Full example:** copy `terraform.tfvars.example` to `terraform.tfvars` and edit.
   - For multiple runs (e.g. different DR batches), use separate var files and pass `-var-file=run-1.tfvars`, `-var-file=run-2.tfvars`, etc. See [Creating tfvars for each run](docs/CREATING_TFVARS.md).
- For **CI/CD with modules in one repo and tfvars in another** (e.g. GitHub): use a separate "config" repo that holds root Terraform and tfvars and references this module via a Git source. See [CI/CD: modules in one repo, tfvars in another](docs/CICD_TWO_REPOS.md).

2. From the **terraform root** on your OCI instance (Instance Principal), run the init script once so Terraform uses **oracle/oci** (not the legacy hashicorp/oci), then plan/apply:

   ```bash
   cd terraform
   chmod +x init.sh
   ./init.sh
   terraform plan -var-file=terraform.tfvars
   terraform apply -var-file=terraform.tfvars
   ```

   **Important:** Keep `provider.tf` and `versions.tf` only in this root directory. The module has a `versions.tf` that declares `required_providers` (oracle/oci) only — do **not** add a `provider "oci" { }` block or `provider.tf` inside the module, or you will get "Module is incompatible with for_each".

3. Outputs: `instance_ids`, `instance_private_ips`, `boot_volume_clone_ids`, `block_volume_clone_ids`.

**Running as an OCI Resource Manager (RMS) stack:** See [Run as an OCI RMS stack](docs/RMS_STACK.md). For **GitHub** (private repos, or root in one repo and modules in another), see [RMS with GitHub](docs/RMS_GITHUB.md). Use `stack-variables.example.json` or `terraform.tfvars.json` in the stack source for variables.

## Variables (root)

| Variable | Description |
|----------|-------------|
| `region` | OCI region (e.g. `us-phoenix-1`). |
| `compartment_id` | Compartment OCID for instances and volume clones. |
| `instances` | List of instance objects (see below). |
| `instance_tags` | Tags applied to each compute instance. |
| `volume_clone_tags` | Tags applied to boot and block volume clones (see [Volume clone tags](#volume-clone-tags)). |
| `name_prefix` | Prefix for boot/block volume clone display names. Use `""` for no prefix. |
| `apply_volume_clone_tags_on_create` | If `false` (default), clones are created without tags (OCI rejects tags in the clone request). Set to `true` and run apply again to add `volume_clone_tags`. |

Each element of `instances` can include:

| Field | Required | Description |
|-------|----------|-------------|
| `display_name` | No | Instance display name (default `instance-from-volume`). |
| `boot_volume_source_ocid` | Yes | Source boot volume OCID. In manage mode **keep** set to the **original source** OCID so the boot volume is not recreated; block sources can be removed. |
| `block_volume_source_ocids` | No | List of source block volume OCIDs to clone and attach (index-based keys). Omit when using map or manage mode. |
| `block_volume_source_ocids_map` | No | Map **label → source OCID** for create mode. Use so block clones are keyed by labels from first apply; then no state mv when switching to manage mode. Same labels in `block_volume_clone_ids_map` later. |
| `manage_existing_clones` | No | When `true`, manage existing clones by clone OCIDs (no source reference). Set `boot_volume_clone_id` and `block_volume_clone_ids`. See [MANAGE_EXISTING_CLONES.md](docs/MANAGE_EXISTING_CLONES.md). |
| `boot_volume_clone_id` | Yes (manage) | Existing boot volume **clone** OCID. Required when `manage_existing_clones = true`. |
| `block_volume_clone_ids` | Yes (manage, list) | List of existing block volume **clone** OCIDs (same order as original). Use when not using map form. |
| `block_volume_clone_ids_map` | No (manage, map) | Map **label → clone OCID** (e.g. `"data-1" = "ocid..."`). Recommended for 5+ volumes; use with `*_map` vars for size/VPU/display_name. See [MANAGE_EXISTING_CLONES.md](docs/MANAGE_EXISTING_CLONES.md). |
| `block_volume_clone_sizes_in_gbs_map` | No | Map label → size in GB; use when `block_volume_clone_ids_map` is set. |
| `block_volume_clone_vpus_per_gbs_map` | No | Map label → VPUs per GB; use when `block_volume_clone_ids_map` is set. |
| `block_volume_clone_display_names_map` | No | Map label → display name; use when `block_volume_clone_ids_map` is set. |
| `block_volume_additional_empty_map` | No (manage) | When `manage_existing_clones = true`, map of label → `{ size_in_gbs, vpus_per_gb, display_name (optional) }` to create and attach new **empty** block volumes. See [MANAGE_EXISTING_CLONES.md](docs/MANAGE_EXISTING_CLONES.md). |
| `subnet_id` | Yes | Subnet OCID for primary VNIC. |
| `assign_public_ip` | No | Set to `true` if the primary VNIC should get a public IP (default `false`). |
| `nsg_ids` | No | NSG OCIDs for primary VNIC. Omit or leave empty if none (can avoid VNIC errors). |
| `shape` | No | Shape (default `VM.Standard.E4.Flex`). |
| `ocpus` | No | OCPUs for flex shape (default `2`). |
| `memory_in_gbs` | No | Memory in GB for flex shape (default `16`). |
| `availability_domain` | No | Not used; AD comes from source boot volume. |
| `private_ip` | No | Optional private IP for primary VNIC. |
| `hostname_label` | No | Optional hostname for primary VNIC. |
| `are_legacy_imds_endpoints_disabled` | No | Set to `true` to enforce IMDSv2 only (default). Use `false` only if you need legacy metadata endpoints. |
| `boot_volume_clone_display_name` | No | Display name for the boot volume clone. If omitted, a name is generated (e.g. `dr-bv-instance-0`). |
| `block_volume_clone_display_names` | No | List of display names for block volume clones, one per volume **by index** (same order as `block_volume_source_ocids` or `block_volume_clone_ids`). Not by display name. |
| `boot_volume_clone_size_in_gbs` | No | Size in GB for the boot volume clone. Omit to use source size; set to expand (or change later). |
| `boot_volume_clone_vpus_per_gb` | No | VPUs per GB for boot volume clone (e.g. 0, 10, 20). Omit to use source; set to change performance tier. |
| `block_volume_clone_size_in_gbs` | No | Size in GB for all block volume clones (single value). Ignored if `block_volume_clone_sizes_in_gbs` is set. |
| `block_volume_clone_vpus_per_gb` | No | VPUs per GB for all block volume clones (single value). Ignored if `block_volume_clone_vpus_per_gbs` is set. |
| `block_volume_clone_sizes_in_gbs` | No | List of sizes in GB, one per block volume **by index** (same order as `block_volume_source_ocids` or `block_volume_clone_ids`). Not by display name. |
| `block_volume_clone_vpus_per_gbs` | No | List of VPUs per GB, one per block volume **by index** (same order as above). Not by display name. |
| `boot_volume_availability_domain` | No | When set, the module does not look up the source boot volume (use after source is deleted). You must also set `boot_volume_clone_size_in_gbs` and `boot_volume_clone_vpus_per_gb`. |
| `block_volume_availability_domains` | No | List of ADs for block clones, one per `block_volume_source_ocids`. When set, the module does not look up source block volumes (use after sources are deleted). Set size/VPU via block_volume_clone_* vars. |
| `instance_tags` | No | **Per-instance** tags (freeform_tags + defined_tags) for this instance. When set, overrides root-level `instance_tags`. Omit to use root-level tags. |
| `volume_clone_tags` | No | **Per-instance** tags (freeform_tags + defined_tags) for this instance's boot and block volume clones. When set, overrides root-level `volume_clone_tags`. Omit to use root-level tags. |

### Volume clone tags

OCI does **not** allow setting tags in the same API request as creating a boot or block volume clone. Use a **two-apply** workflow:

1. **First apply:** Leave `apply_volume_clone_tags_on_create = false` (default). Terraform creates the clones without sending tags, so the create succeeds.
2. **Second apply:** Set `apply_volume_clone_tags_on_create = true` in your tfvars (and ensure `volume_clone_tags` is set). Run `terraform apply` again; Terraform updates the existing clone resources to add the tags.

No OCI CLI or extra tooling is required; tags stay in Terraform state and are applied via the normal update path.

### Tag namespaces (defined_tags)

Root-level `instance_tags` and `volume_clone_tags` apply to all instances and volume clones. You can override them **per instance** by setting `instance_tags` and `volume_clone_tags` on each instance object (see table above). Both support **defined_tags** using OCI tag namespaces: each key is `"Namespace.TagKey"` and the value is the tag value. Use namespace and tag key names that exist in your tenancy.

**HCL (terraform.tfvars):**

```hcl
instance_tags = {
  freeform_tags = { Environment = "dr" }
  defined_tags = {
    "Oracle-Tags.CreatedBy"  = "terraform"
    "Oracle-Tags.CostCenter" = "dr"
  }
}
```

**JSON (terraform.tfvars.json / stack import):** same keys and values in the `defined_tags` object, e.g. `"Oracle-Tags.CreatedBy": "terraform"`. See `terraform.tfvars.example` and `stack-variables.example.json` for full examples.

## Changing volume size and performance

You can set clone size and VPU at creation or **change them later** by editing your `terraform.tfvars` and re-running `terraform plan` / `terraform apply`. When omitted, the clone uses the source volume’s size and VPU. When set, the boot/block clone is created or updated to that size (must be ≥ source) and VPU. OCI allows in-place resize and VPU changes where supported; Terraform will show the update in the plan. For **block volumes**, use the list vars (`block_volume_clone_sizes_in_gbs`, `block_volume_clone_vpus_per_gbs`) to set size or VPU per volume in the same order as `block_volume_source_ocids`; if the list is shorter than the number of volumes, remaining volumes use the single-value vars or source.

## Manage existing clones (disassociate from sources)

You can **disassociate** the clones from the source volumes and use the module for the **rest of the lifecycle** of the instances and volumes—with **no** source OCIDs in your tfvars.

Set **`manage_existing_clones = true`** and provide the **clone** OCIDs (not the source OCIDs):

- **`boot_volume_clone_id`** – OCID of the existing boot volume clone
- **Block volumes:** use **`block_volume_clone_ids_map`** (label → clone OCID, recommended for 5+ volumes) or **`block_volume_clone_ids`** (list in same order as original). With the map form, use `block_volume_clone_sizes_in_gbs_map`, `block_volume_clone_vpus_per_gbs_map`, and optionally `block_volume_clone_display_names_map` (same labels). Optionally add **`block_volume_additional_empty_map`** (label → `{ size_in_gbs, vpus_per_gb, display_name }`) to create and attach new empty block volumes.

Then remove **`block_volume_source_ocids`** (and `block_volume_source_ocids_map` if used). **Keep** **`boot_volume_source_ocid`** set to the **original source** boot volume OCID so the boot volume resource is not destroyed/recreated. The module manages the existing clones by their clone OCIDs. You can delete the source block volumes; keep the source boot volume OCID in tfvars (or the boot volume may be recreated).

A **one-time migration** is required (save clone OCIDs from outputs, update tfvars, and optionally run state mv if you had block clones keyed by index). **To avoid state mv** (e.g. with RMS or env0): in create mode use **`block_volume_source_ocids_map`** (e.g. `{ "data-1" = "source-ocid-1", "data-2" = "source-ocid-2" }`) instead of `block_volume_source_ocids`; then when switching to manage mode use the **same labels** in `block_volume_clone_ids_map` so no state migration is needed. See **[Manage existing clones (migration)](docs/MANAGE_EXISTING_CLONES.md)** for step-by-step instructions.

## Source volumes deleted after cloning (without switching to manage mode)

If you do **not** switch to `manage_existing_clones = true`, the module keeps using **data sources** to read the source boot and block volumes on every `plan`/`apply`. If those sources are **terminated or deleted**, the next run will **fail** unless you use overrides:

- **Boot volume:** Set `boot_volume_availability_domain` (and size/VPU if needed). When set, the module does not look up the source boot volume.
- **Block volumes:** Set `block_volume_availability_domains` (one per block volume, same order) and size/VPU if needed. When set, the module does not look up the source block volumes.

**Keep** `boot_volume_source_ocid` and `block_volume_source_ocids` in tfvars when using overrides (they are still required for the clone resources). See [TROUBLESHOOTING.md](TROUBLESHOOTING.md#source-volumes-deleted-after-cloning) for details.

## Notes

- **Availability domain**: The boot volume clone is created in the same AD as the source boot volume. The instance is launched in that AD so it can use the cloned boot volume. Subnet should be regional or in the same AD.
- **Cloning**: Clones are created in the same region and tenancy as the source volumes; cross-compartment cloning requires IAM permission to read the source.
- **Instance Principal**: Run Terraform only from an OCI instance. Ensure that instance is in the dynamic group and that the dynamic group has the policies above.

## Troubleshooting

If you see **"Provider registry.terraform.io/hashicorp/oci"** or **"did not find a proper configuration for tenancy"**, Terraform is using the legacy OCI provider. **Fix:** set `TF_CLI_CONFIG_FILE` to the project’s `terraform.rc`, then delete `.terraform` and `.terraform.lock.hcl` and run `terraform init -upgrade`. Full steps: [TROUBLESHOOTING.md](TROUBLESHOOTING.md).
