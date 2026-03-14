# Creating terraform.tfvars for Each Run

Use this guide to create `terraform.tfvars` (or separate var files) **for each run** when launching instances from boot and block volume clones—e.g. different DR runs, test runs, or batches of instances.

---

## Option 1: One var file per run (recommended)

Keep multiple var files and pass the one you want at plan/apply time:

```bash
# Run 1: DR launch for batch A
terraform plan -var-file=run-dr-batch-a.tfvars
terraform apply -var-file=run-dr-batch-a.tfvars

# Run 2: DR launch for batch B (different source volumes / instances)
terraform plan -var-file=run-dr-batch-b.tfvars
terraform apply -var-file=run-dr-batch-b.tfvars
```

Create each file by copying the template below (or `terraform.tfvars.example`), then fill in the OCIDs and options for that run.

---

## Option 2: Single terraform.tfvars (overwrite each run)

For one active run at a time:

```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with this run's OCIDs and instance list
terraform plan -var-file=terraform.tfvars
terraform apply -var-file=terraform.tfvars
```

Next run: edit `terraform.tfvars` again or overwrite it from another template.

---

## Minimal template: one instance (copy and fill)

Copy this block into a new `.tfvars` file and replace the placeholders. Add more objects to the `instances` list for multiple instances.

```hcl
region         = "us-ashburn-1"   # or us-phoenix-1, etc.
compartment_id = "ocid1.compartment.oc1..aaaaaaa..."
name_prefix    = ""              # optional, e.g. "dr" or ""

instances = [
  {
    display_name             = "my-instance"
    boot_volume_source_ocid   = "ocid1.bootvolume.oc1.iad.xxxxx..."
    block_volume_source_ocids = []   # or ["ocid1.volume...", "ocid1.volume..."]
    subnet_id                 = "ocid1.subnet.oc1.iad.xxxxx..."
    assign_public_ip          = false
    shape                     = "VM.Standard.E6.Flex"
    ocpus                     = 1
    memory_in_gbs             = 16
  }
]

instance_tags = {
  freeform_tags = {}
  defined_tags  = {}
}

volume_clone_tags = {
  freeform_tags = {}
  defined_tags  = {}
}
```

**Required per instance:** `display_name`, `boot_volume_source_ocid`, `subnet_id`. Everything else has defaults or can be omitted.

**Optional per instance (volume clones):** `boot_volume_clone_size_in_gbs`, `boot_volume_clone_vpus_per_gb` for boot; for block volumes use either the single-value `block_volume_clone_size_in_gbs` / `block_volume_clone_vpus_per_gb` (same for all) or the lists `block_volume_clone_sizes_in_gbs` / `block_volume_clone_vpus_per_gbs` (one per block volume, same order as `block_volume_source_ocids`). Resize/VPU updates apply in-place where OCI allows.

---

## Minimal template: multiple instances

Same as above, but add one object per instance. Each instance gets its own boot volume source and optional list of block volume sources.

```hcl
region         = "us-ashburn-1"
compartment_id = "ocid1.compartment.oc1..aaaaaaa..."
name_prefix    = "dr"

instances = [
  {
    display_name             = "app-1"
    boot_volume_source_ocid   = "ocid1.bootvolume.oc1.iad.aaa..."
    block_volume_source_ocids = ["ocid1.volume.oc1.iad.bbb..."]
    subnet_id                 = "ocid1.subnet.oc1.iad.xxx..."
    assign_public_ip          = false
    shape                     = "VM.Standard.E6.Flex"
    ocpus                     = 1
    memory_in_gbs             = 16
  },
  {
    display_name             = "app-2"
    boot_volume_source_ocid   = "ocid1.bootvolume.oc1.iad.ccc..."
    block_volume_source_ocids = []
    subnet_id                 = "ocid1.subnet.oc1.iad.xxx..."
    assign_public_ip          = false
  }
]

instance_tags     = { freeform_tags = {}, defined_tags = {} }
volume_clone_tags = { freeform_tags = {}, defined_tags = {} }
```

---

## Optional fields (add only when needed)

| Field | When to use |
|-------|-------------|
| `nsg_ids` | Instance must be in specific NSG(s). Omit or `[]` if none. |
| `assign_public_ip` | Set `true` only if the primary VNIC needs a public IP (default `false`). |
| `private_ip` | When you need a specific private IP in the subnet. |
| `hostname_label` | When you use the subnet's DNS and want a hostname. |
| `boot_volume_clone_display_name` | Custom display name for the boot volume clone. |
| `block_volume_clone_display_names` | List of display names for block clones (same order as `block_volume_source_ocids`). |
| `name_prefix` | Prefix for auto-generated clone names (e.g. `dr-bv-instance-0`). |

---

## Checklist for each new run

1. **Source volumes** – Boot volume OCID(s) and, per instance, block volume OCID(s) to clone.
2. **Target compartment** – Where instances and clones will be created.
3. **Subnet** – Same region (and ideally regional or same AD as sources).
4. **Shape / OCPUs / memory** – Per instance if different from defaults.
5. **Tags** – Same or different per run (`instance_tags`, `volume_clone_tags`).
6. **Var file** – New file (e.g. `run-20250305.tfvars`) or overwrite `terraform.tfvars`.

Then run: `terraform plan -var-file=<your-file>.tfvars` and `terraform apply -var-file=<your-file>.tfvars`.
