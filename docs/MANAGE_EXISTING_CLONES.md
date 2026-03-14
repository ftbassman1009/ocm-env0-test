# Managing Existing Clones (Disassociate from Sources)

After you have created instances and volume clones from source volumes, you can switch the module to **manage existing clones** by their clone OCIDs.

**Avoid state migration (RMS/env0):** Use **labels from the first apply** so you never need `terraform state mv`. In create mode, set **`block_volume_source_ocids_map`** (e.g. `{ "data-1" = "source-ocid-1", "data-2" = "source-ocid-2" }`) instead of `block_volume_source_ocids`. Block clones are then keyed by those labels in state. When you switch to manage mode, use the **same labels** in `block_volume_clone_ids_map`; Terraform state keys already match, so no state migration is required. This works well with RMS and env0, where running custom `state mv` commands is awkward (see below).

**Upgrading from an older version:** If your state was created with a version that keyed block volume clones by **source OCID** (e.g. `block_clones["ocid1.volume..."]`), you must run the state migration in step 3 below **even if you are not yet switching to manage mode**, so that block clone keys become index-based (`vol-instance-0-0`, etc.). Otherwise the next plan would show destroy/recreate of block volumes. In this mode:

- **Block sources removed** – You remove `block_volume_source_ocids` (and `block_volume_source_ocids_map` if used) from tfvars. You **keep** `boot_volume_source_ocid` set to the original source boot volume OCID so the boot volume resource is not destroyed/recreated (see doc below).
- **Same lifecycle** – You continue to manage the instance, boot volume clone, and block volume clones (tags, size, VPU, etc.) with Terraform for the rest of their lifecycle.
- **Source volumes can be deleted** – Once you have switched, the source volumes can be terminated without affecting plan/apply.

## Create with labels (no state mv when switching)

On your **first apply**, use **`block_volume_source_ocids_map`** instead of `block_volume_source_ocids` so block clones are keyed by labels from the start:

```json
"block_volume_source_ocids_map": {
  "data-1": "ocid1.volume.oc1.region....",
  "data-2": "ocid1.volume.oc1.region...."
},
"block_volume_clone_display_names_map": {
  "data-1": "myapp-data-1",
  "data-2": "myapp-data-2"
}
```

Optionally set `block_volume_clone_sizes_in_gbs_map` and `block_volume_clone_vpus_per_gbs_map` with the same keys. You can add or change these maps **after** the first apply as well—Terraform will update existing clones in place (resize/VPU where OCI allows). When you later switch to manage mode, use the **same labels** in `block_volume_clone_ids_map` (and the *_map vars). No `terraform state mv` is required.

## When to switch

Switch after:

1. Clones and the instance have been created (at least one successful `terraform apply`).
2. You have saved the **clone OCIDs** from Terraform outputs (or from the OCI Console):
   - `boot_volume_clone_id` – from output `boot_volume_clone_ids` (per instance).
   - `block_volume_clone_ids` – from output `block_volume_clone_ids` (list in same order as your block volumes).

## Clarification: changing size/VPU and source OCIDs

**If you are still in create mode** (`manage_existing_clones = false`): You can change block volume size or VPU after the first apply by updating **only** the list vars in tfvars (e.g. `block_volume_clone_sizes_in_gbs`, `block_volume_clone_vpus_per_gbs`). **Keep** `boot_volume_source_ocid` and `block_volume_source_ocids`; the module still needs them.

**If you switch to manage mode** (e.g. map form with labels): To change size/VPU and fully disassociate from sources, you **add** to tfvars (or `terraform.tfvars.json`):

- `manage_existing_clones = true`
- `boot_volume_clone_id` = boot volume **clone** OCID
- `block_volume_clone_ids_map` = `{ "data-1" = "ocid...", "data-2" = "ocid...", "log" = "ocid..." }` (label → clone OCID)
- `block_volume_clone_sizes_in_gbs_map` and `block_volume_clone_vpus_per_gbs_map` (and optionally `block_volume_clone_display_names_map`) with the **same labels**, so Terraform can update size/VPU in place.

You **should remove or null out** `block_volume_source_ocids` and **`block_volume_source_ocids_map`** (if you used it in create mode). **Exception – boot volume:** keep **`boot_volume_source_ocid`** in tfvars set to the **original source** boot volume OCID (the one you cloned from). The module uses it only for the boot volume’s `source_details` block so Terraform does not change that attribute; if you remove it or set it to the clone OCID, Terraform will try to destroy and recreate the boot volume. The module does not read the source boot volume in manage mode; this is only to satisfy the provider and avoid recreation.

**If the source boot volume is later terminated:** The module does not look up the source in manage mode, so plan/apply will not fail for a missing data source. The OCID in tfvars is only used as the `source_details.id` value. On **updates** to the boot volume (e.g. resize, VPU), some provider/API behavior may re-send or validate that ID; in practice many update APIs do not re-validate the source, so you can often leave the (now-deleted) source OCID in tfvars as a placeholder and updates still succeed. If an update ever fails with a “source not found”–style error, you would need to avoid changing the boot volume in Terraform after the source is gone, or use a different workflow.

### Additional empty block volumes (manage mode only)

When `manage_existing_clones = true`, you can create and attach **new empty** block volumes (not cloned from source) by setting **`block_volume_additional_empty_map`**: a map of label → `{ size_in_gbs, vpus_per_gb, display_name (optional) }`. Each entry creates one new empty volume in the same availability domain as the instance and attaches it. Example (HCL):

```hcl
block_volume_additional_empty_map = {
  "log"    = { size_in_gbs = 100, vpus_per_gb = 10, display_name = "myapp-log" }
  "backup" = { size_in_gbs = 500, vpus_per_gb = 10 }
}
```

In JSON (e.g. `terraform.tfvars.json`): use the same keys; `display_name` is optional. Outputs: use `block_volume_additional_empty_ids` (per instance, label → OCID).

### Block volume display names in manage mode

- **Map form** (`block_volume_clone_ids_map`): You can set `block_volume_clone_display_names_map` (same labels as the IDs map) to control display names. If you **omit** it (or omit a label), Terraform uses the **current display name** of each existing clone (read from OCI), so names already on the volumes are preserved. If you **set** the map, the next apply updates any volume whose map value differs from its current name.
- **List form** (`block_volume_clone_ids`): Use `block_volume_clone_display_names` (list, same order as the clone IDs). If you omit it, Terraform uses a generated name (`name_prefix` + `vol-` + instance key + index). To keep existing names, set the list to the current names in order before switching, or leave the list out and accept the generated names.

## One-time migration

### Running state mv with RMS or env0

RMS and env0 do not offer a built-in “run custom Terraform command” in the UI. To run `terraform state mv` you must run Terraform CLI against the **same state** (e.g. the same OCI Object Storage or backend that RMS/env0 use). Options: (1) Configure Terraform locally with the same backend and run `state mv` from your machine; (2) Use a one-off job or shell step in your pipeline that runs `terraform state mv` with the same backend. Prefer **using labels from the first apply** (see above) so state mv is not needed.

### Runbook: switch to manage mode (map form) after first apply

If you **did not** use `block_volume_source_ocids_map` on first apply and want to switch to manage mode with the **map form** (labels like `data-1`, `data-2`):

1. **Update tfvars** – Set `manage_existing_clones = true`, add `boot_volume_clone_id` and `block_volume_clone_ids_map` (label → clone OCID from outputs). **Keep** `boot_volume_source_ocid` set to the **original source** boot volume OCID. Remove `block_volume_source_ocids` (and `block_volume_source_ocids_map` if used). Optionally add `block_volume_clone_display_names_map` (same labels). See `terraform.tfvars.manage-mode.example.json` in the terraform root for a full example.
2. **State migration (required)** – Your state currently has block clone keys `vol-instance-0-0`, `vol-instance-0-1`. The new config uses label keys `data-1`, `data-2`. Run the following so Terraform keeps tracking the same resources (adjust instance key and labels if different):

   ```bash
   terraform state mv \
     'module.instance_from_volumes["instance-0"].oci_core_volume.block_clones["vol-instance-0-0"]' \
     'module.instance_from_volumes["instance-0"].oci_core_volume.block_clones["data-1"]'
   terraform state mv \
     'module.instance_from_volumes["instance-0"].oci_core_volume.block_clones["vol-instance-0-1"]' \
     'module.instance_from_volumes["instance-0"].oci_core_volume.block_clones["data-2"]'
   terraform state mv \
     'module.instance_from_volumes["instance-0"].oci_core_volume_attachment.block["vol-instance-0-0"]' \
     'module.instance_from_volumes["instance-0"].oci_core_volume_attachment.block["data-1"]'
   terraform state mv \
     'module.instance_from_volumes["instance-0"].oci_core_volume_attachment.block["vol-instance-0-1"]' \
     'module.instance_from_volumes["instance-0"].oci_core_volume_attachment.block["data-2"]'
   ```

3. **Plan and apply** – Use the new tfvars (e.g. `terraform plan -var-file=terraform.tfvars.json`). Plan should show no destroy/recreate of boot or block volumes; apply to confirm.

### 1. Save clone OCIDs

From a run that already created the resources:

```bash
terraform output boot_volume_clone_ids
terraform output block_volume_clone_ids
```

Or from the OCI Console: note the OCIDs of the boot volume clone and each block volume clone for the instance.

### 2. Update tfvars for manage mode

In each instance object in `instances`, set:

- `manage_existing_clones = true`
- `boot_volume_clone_id` = the boot volume **clone** OCID (not the source)
- `block_volume_clone_ids` = list of block volume **clone** OCIDs, in the **same order** as the original `block_volume_source_ocids`

Remove or leave blank the block source fields; **keep** the boot source OCID (see above):

- `boot_volume_source_ocid` – **keep** set to the **original source** boot volume OCID (required so the boot volume is not destroyed/recreated)
- `block_volume_source_ocids` – omit or set to `[]`

Example (HCL):

```hcl
instances = [
  {
    display_name            = "app-server-1"
    manage_existing_clones  = true
    boot_volume_clone_id    = "ocid1.bootvolume.oc1.phx.xxxxx"   # clone OCID from output/Console
    block_volume_clone_ids  = [                                   # clone OCIDs, same order as before
      "ocid1.volume.oc1.phx.yyyyy",
      "ocid1.volume.oc1.phx.zzzzz"
    ]
    subnet_id   = "ocid1.subnet..."
    shape       = "VM.Standard.E4.Flex"
    ocpus       = 2
    memory_in_gbs = 16
    # ... rest unchanged: instance_tags, volume_clone_tags, etc.
  }
]
```

### 3. State migration (block volumes only)

The module uses **index-based keys** for block volume clones (e.g. `vol-instance-0-0`, `vol-instance-0-1`). If your state was created with an older version that keyed block clones by **source OCID**, you must rename the state keys once before switching to manage mode.

Check your state:

```bash
terraform state list | grep block_clones
```

- If you see keys like `module.instance_from_volumes["instance-0"].oci_core_volume.block_clones["ocid1.volume.oc1..."]` (OCIDs), run the state migration below.
- If you see keys like `...block_clones["vol-instance-0-0"]`, you can skip to step 4.

State migration (repeat for each instance and each block volume index):

```bash
# Example: instance-0 had two block volumes, source OCIDs were ocid-A and ocid-B.
# Clone OCIDs are ocid-A-clone and ocid-B-clone. New keys are vol-instance-0-0 and vol-instance-0-1.

terraform state mv \
  'module.instance_from_volumes["instance-0"].oci_core_volume.block_clones["<SOURCE_OCID_1>"]' \
  'module.instance_from_volumes["instance-0"].oci_core_volume.block_clones["vol-instance-0-0"]'

terraform state mv \
  'module.instance_from_volumes["instance-0"].oci_core_volume.block_clones["<SOURCE_OCID_2>"]' \
  'module.instance_from_volumes["instance-0"].oci_core_volume.block_clones["vol-instance-0-1"]'

# Repeat for each instance and each block volume (vol-instance-1-0, vol-instance-1-1, ...).
```

Rename the corresponding volume attachment resources so they match the new block clone keys:

```bash
terraform state mv \
  'module.instance_from_volumes["instance-0"].oci_core_volume_attachment.block["<SOURCE_OCID_1>"]' \
  'module.instance_from_volumes["instance-0"].oci_core_volume_attachment.block["vol-instance-0-0"]'
# ... and so on for each block volume.
```

### 4. Plan and apply

```bash
terraform plan -var-file=terraform.tfvars
terraform apply -var-file=terraform.tfvars
```

- Terraform will no longer reference source volumes; it will read the existing clones by clone OCID and manage them (tags, size, VPU, etc.).
- If the plan shows **destroy/recreate** of the boot volume or block volumes, do **not** apply: the config or state migration is wrong. The resources should be updated in place (e.g. tags), not replaced.

## After migration

- You can delete the source volumes; plan/apply will continue to work.
- Use the same tfvars structure for the rest of the lifecycle (change tags, size, VPU, instance shape, etc. as needed).
- To add more instances later, add new instance objects: use `manage_existing_clones = true` and the new instance’s clone OCIDs if those instances were created outside this config, or use create mode (`manage_existing_clones = false` and source OCIDs) for brand‑new clones.
