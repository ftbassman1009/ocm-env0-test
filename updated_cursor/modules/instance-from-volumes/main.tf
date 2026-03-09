# Resolve availability domain from source boot volume (clone will be in same AD)
data "oci_core_boot_volume" "source_boot" {
  boot_volume_id = var.boot_volume_source_ocid
}

# -----------------------------------------------------------------------------
# Boot volume clone from source
# -----------------------------------------------------------------------------
resource "oci_core_boot_volume" "clone" {
  availability_domain = data.oci_core_boot_volume.source_boot.availability_domain
  compartment_id     = var.compartment_id
  display_name       = var.boot_volume_clone_display_name != null && var.boot_volume_clone_display_name != "" ? var.boot_volume_clone_display_name : "${var.name_prefix != "" ? "${var.name_prefix}-" : ""}bv-${var.instance_key}"

  # Optional: set at create or change later; when null we use source volume size/VPU so you can resize or change VPU via tfvars
  size_in_gbs = coalesce(var.boot_volume_clone_size_in_gbs, data.oci_core_boot_volume.source_boot.size_in_gbs)
  vpus_per_gb = coalesce(var.boot_volume_clone_vpus_per_gb, data.oci_core_boot_volume.source_boot.vpus_per_gb)

  source_details {
    type = "bootVolume"
    id   = var.boot_volume_source_ocid
  }

  freeform_tags = var.volume_clone_tags.freeform_tags
  defined_tags  = var.volume_clone_tags.defined_tags
}

# Look up each source block volume to get its availability domain
data "oci_core_volume" "source_block" {
  for_each  = toset(var.block_volume_source_ocids)
  volume_id = each.value
}

# -----------------------------------------------------------------------------
# Block volume clones from sources
# -----------------------------------------------------------------------------
resource "oci_core_volume" "block_clones" {
  for_each = toset(var.block_volume_source_ocids)

  availability_domain = data.oci_core_volume.source_block[each.value].availability_domain
  compartment_id     = var.compartment_id
  display_name       = var.block_volume_clone_display_names != null && length(var.block_volume_clone_display_names) > index(var.block_volume_source_ocids, each.value) && var.block_volume_clone_display_names[index(var.block_volume_source_ocids, each.value)] != "" ? var.block_volume_clone_display_names[index(var.block_volume_source_ocids, each.value)] : "${var.name_prefix != "" ? "${var.name_prefix}-" : ""}vol-${var.instance_key}-${index(var.block_volume_source_ocids, each.value)}"

  # Optional: per-volume (list by order) or single value for all; when null we use source so you can resize or change VPU via tfvars
  size_in_gbs = coalesce(try(var.block_volume_clone_sizes_in_gbs[index(var.block_volume_source_ocids, each.value)], null), var.block_volume_clone_size_in_gbs, data.oci_core_volume.source_block[each.value].size_in_gbs)
  vpus_per_gb = coalesce(try(var.block_volume_clone_vpus_per_gbs[index(var.block_volume_source_ocids, each.value)], null), var.block_volume_clone_vpus_per_gb, data.oci_core_volume.source_block[each.value].vpus_per_gb)

  source_details {
    type = "volume"
    id   = each.value
  }

  freeform_tags = var.volume_clone_tags.freeform_tags
  defined_tags  = var.volume_clone_tags.defined_tags
}

# -----------------------------------------------------------------------------
# Compute instance from boot volume clone
# -----------------------------------------------------------------------------
resource "oci_core_instance" "this" {
  availability_domain = data.oci_core_boot_volume.source_boot.availability_domain
  compartment_id      = var.compartment_id
  display_name        = var.display_name
  shape               = var.shape

  shape_config {
    ocpus         = var.ocpus
    memory_in_gbs = var.memory_in_gbs
  }

  source_details {
    source_type = "bootVolume"
    source_id   = oci_core_boot_volume.clone.id
  }

  instance_options {
    are_legacy_imds_endpoints_disabled = var.are_legacy_imds_endpoints_disabled
  }

  create_vnic_details {
    subnet_id        = var.subnet_id
    assign_public_ip = var.assign_public_ip
    # Omit optional VNIC attributes when not set so the API request matches typical CLI behavior and avoids "preparing the instance's VNIC" errors.
    nsg_ids       = length(coalesce(var.nsg_ids, [])) > 0 ? var.nsg_ids : null
    private_ip    = var.private_ip
    hostname_label = var.hostname_label
  }

  freeform_tags = var.instance_tags.freeform_tags
  defined_tags  = var.instance_tags.defined_tags
}

# -----------------------------------------------------------------------------
# Attach block volume clones to the instance
# -----------------------------------------------------------------------------
resource "oci_core_volume_attachment" "block" {
  for_each = oci_core_volume.block_clones

  attachment_type = "paravirtualized"
  instance_id     = oci_core_instance.this.id
  volume_id       = each.value.id
}