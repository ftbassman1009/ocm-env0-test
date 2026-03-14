# ----- Create mode: resolve from source boot volume (skip when overrides set or when manage_existing_clones) -----
data "oci_core_boot_volume" "source_boot" {
  count = (!var.manage_existing_clones && (var.boot_volume_availability_domain == null || var.boot_volume_availability_domain == "") && var.boot_volume_source_ocid != null) ? 1 : 0

  boot_volume_id = var.boot_volume_source_ocid
}

# ----- Manage mode: resolve from existing boot volume clone by ID (no source reference) -----
data "oci_core_boot_volume" "clone_boot" {
  count = var.manage_existing_clones && var.boot_volume_clone_id != null ? 1 : 0

  boot_volume_id = var.boot_volume_clone_id
}

locals {
  # When manage_existing_clones: use clone data; else use source data or overrides
  boot_availability_domain = var.manage_existing_clones ? (var.boot_volume_clone_id != null ? data.oci_core_boot_volume.clone_boot[0].availability_domain : null) : ((var.boot_volume_availability_domain != null && var.boot_volume_availability_domain != "") ? var.boot_volume_availability_domain : (length(data.oci_core_boot_volume.source_boot) > 0 ? data.oci_core_boot_volume.source_boot[0].availability_domain : null))
  boot_size_in_gbs         = var.manage_existing_clones ? (var.boot_volume_clone_id != null ? coalesce(var.boot_volume_clone_size_in_gbs, data.oci_core_boot_volume.clone_boot[0].size_in_gbs) : var.boot_volume_clone_size_in_gbs) : ((var.boot_volume_availability_domain != null && var.boot_volume_availability_domain != "") ? var.boot_volume_clone_size_in_gbs : (length(data.oci_core_boot_volume.source_boot) > 0 ? coalesce(var.boot_volume_clone_size_in_gbs, data.oci_core_boot_volume.source_boot[0].size_in_gbs) : var.boot_volume_clone_size_in_gbs))
  boot_vpus_per_gb         = var.manage_existing_clones ? (var.boot_volume_clone_id != null ? coalesce(var.boot_volume_clone_vpus_per_gb, data.oci_core_boot_volume.clone_boot[0].vpus_per_gb) : var.boot_volume_clone_vpus_per_gb) : ((var.boot_volume_availability_domain != null && var.boot_volume_availability_domain != "") ? var.boot_volume_clone_vpus_per_gb : (length(data.oci_core_boot_volume.source_boot) > 0 ? coalesce(var.boot_volume_clone_vpus_per_gb, data.oci_core_boot_volume.source_boot[0].vpus_per_gb) : var.boot_volume_clone_vpus_per_gb))
  # Stable list for block volumes: sources in create mode, clone IDs in manage mode
  block_volume_ocids = var.manage_existing_clones ? coalesce(var.block_volume_clone_ids, []) : var.block_volume_source_ocids
}

# -----------------------------------------------------------------------------
# Boot volume clone: create from source, or manage existing (no source_details when manage_existing_clones).
# -----------------------------------------------------------------------------
resource "oci_core_boot_volume" "clone" {
  availability_domain = local.boot_availability_domain
  compartment_id      = var.compartment_id
  display_name        = var.boot_volume_clone_display_name != null && var.boot_volume_clone_display_name != "" ? var.boot_volume_clone_display_name : "${var.name_prefix != "" ? "${var.name_prefix}-" : ""}bv-${var.instance_key}"

  size_in_gbs = local.boot_size_in_gbs
  vpus_per_gb = local.boot_vpus_per_gb

  # source_details: provider requires at least one block. Use original source OCID so Terraform does not see a change (avoids destroy/recreate). In manage mode keep boot_volume_source_ocid set to the original source boot volume OCID in tfvars for this reason only.
  dynamic "source_details" {
    for_each = var.boot_volume_source_ocid != null ? [1] : []
    content {
      type = "bootVolume"
      id   = var.boot_volume_source_ocid
    }
  }

  freeform_tags = var.apply_volume_clone_tags_on_create || var.manage_existing_clones ? var.volume_clone_tags.freeform_tags : {}
  defined_tags  = var.apply_volume_clone_tags_on_create || var.manage_existing_clones ? var.volume_clone_tags.defined_tags : {}
}

# Create mode with list: look up source block volumes (skip when overrides, manage mode, or create-map mode).
locals {
  use_create_map = !var.manage_existing_clones && length(coalesce(var.block_volume_source_ocids_map, {})) > 0
}

data "oci_core_volume" "source_block" {
  for_each = (!var.manage_existing_clones && !local.use_create_map && length(coalesce(var.block_volume_availability_domains, [])) == 0) ? toset(var.block_volume_source_ocids) : toset([])

  volume_id = each.value
}

# Create mode with map: look up source block volumes by label (same keys as block_volume_source_ocids_map).
data "oci_core_volume" "source_block_map" {
  for_each = local.use_create_map ? var.block_volume_source_ocids_map : {}

  volume_id = each.value
}

# Manage mode list vs map.
locals {
  use_map_mode = var.manage_existing_clones && length(coalesce(var.block_volume_clone_ids_map, {})) > 0
}

data "oci_core_volume" "clone_block" {
  for_each = (var.manage_existing_clones && !local.use_map_mode) ? { for i, id in coalesce(var.block_volume_clone_ids, []) : "vol-${var.instance_key}-${i}" => id } : {}

  volume_id = each.value
}

# Manage mode map: look up by label (no index; keys = stable labels, e.g. "data-1", "log").
data "oci_core_volume" "clone_block_map" {
  for_each = local.use_map_mode ? var.block_volume_clone_ids_map : {}

  volume_id = each.value
}

locals {
  # Index-based keys so state is stable when switching from create to manage mode.
  block_indices     = range(length(local.block_volume_ocids))
  block_key_to_ocid = { for i in local.block_indices : "vol-${var.instance_key}-${i}" => local.block_volume_ocids[i] }
  block_key_to_index = { for i in local.block_indices : "vol-${var.instance_key}-${i}" => i }
  # List-path for_each uses OCID as value so type matches create-map and manage-map (map(string)).
  block_list_for_each = { for i in local.block_indices : "vol-${var.instance_key}-${i}" => local.block_volume_ocids[i] }
  # Per–block availability_domain, size, VPU: from clone data (manage), overrides, or source data (create).
  block_ad = var.manage_existing_clones ? [for i in local.block_indices : data.oci_core_volume.clone_block["vol-${var.instance_key}-${i}"].availability_domain] : (length(coalesce(var.block_volume_availability_domains, [])) > 0 ? var.block_volume_availability_domains : [for ocid in var.block_volume_source_ocids : data.oci_core_volume.source_block[ocid].availability_domain])
  block_size = var.manage_existing_clones ? [for i in local.block_indices : coalesce(try(var.block_volume_clone_sizes_in_gbs[i], null), var.block_volume_clone_size_in_gbs, data.oci_core_volume.clone_block["vol-${var.instance_key}-${i}"].size_in_gbs)] : (length(coalesce(var.block_volume_availability_domains, [])) > 0 ? [for i in local.block_indices : coalesce(try(var.block_volume_clone_sizes_in_gbs[i], null), var.block_volume_clone_size_in_gbs)] : [for ocid in var.block_volume_source_ocids : coalesce(try(var.block_volume_clone_sizes_in_gbs[index(var.block_volume_source_ocids, ocid)], null), var.block_volume_clone_size_in_gbs, data.oci_core_volume.source_block[ocid].size_in_gbs)])
  block_vpu = var.manage_existing_clones ? [for i in local.block_indices : coalesce(try(var.block_volume_clone_vpus_per_gbs[i], null), var.block_volume_clone_vpus_per_gb, data.oci_core_volume.clone_block["vol-${var.instance_key}-${i}"].vpus_per_gb)] : (length(coalesce(var.block_volume_availability_domains, [])) > 0 ? [for i in local.block_indices : coalesce(try(var.block_volume_clone_vpus_per_gbs[i], null), var.block_volume_clone_vpus_per_gb)] : [for ocid in var.block_volume_source_ocids : coalesce(try(var.block_volume_clone_vpus_per_gbs[index(var.block_volume_source_ocids, ocid)], null), var.block_volume_clone_vpus_per_gb, data.oci_core_volume.source_block[ocid].vpus_per_gb)])
}

# -----------------------------------------------------------------------------
# Block volume clones: create list (index), create map (label), manage list (index), or manage map (label).
# Use create map (block_volume_source_ocids_map) so state keys are labels from first apply; then no state mv when switching to manage mode.
# -----------------------------------------------------------------------------
resource "oci_core_volume" "block_clones" {
  for_each = local.use_map_mode ? var.block_volume_clone_ids_map : (local.use_create_map ? var.block_volume_source_ocids_map : local.block_list_for_each)

  availability_domain = local.use_map_mode ? data.oci_core_volume.clone_block_map[each.key].availability_domain : (local.use_create_map ? data.oci_core_volume.source_block_map[each.key].availability_domain : local.block_ad[local.block_key_to_index[each.key]])
  compartment_id      = var.compartment_id
  display_name        = local.use_map_mode ? coalesce(try(var.block_volume_clone_display_names_map[each.key], null), data.oci_core_volume.clone_block_map[each.key].display_name, "${var.name_prefix != "" ? "${var.name_prefix}-" : ""}vol-${var.instance_key}-${each.key}") : (local.use_create_map ? coalesce(try(var.block_volume_clone_display_names_map[each.key], null), "${var.name_prefix != "" ? "${var.name_prefix}-" : ""}vol-${var.instance_key}-${each.key}") : (var.block_volume_clone_display_names != null && length(var.block_volume_clone_display_names) > local.block_key_to_index[each.key] && var.block_volume_clone_display_names[local.block_key_to_index[each.key]] != "" ? var.block_volume_clone_display_names[local.block_key_to_index[each.key]] : "${var.name_prefix != "" ? "${var.name_prefix}-" : ""}vol-${var.instance_key}-${local.block_key_to_index[each.key]}"))

  size_in_gbs = local.use_map_mode ? coalesce(try(var.block_volume_clone_sizes_in_gbs_map[each.key], null), data.oci_core_volume.clone_block_map[each.key].size_in_gbs) : (local.use_create_map ? coalesce(try(var.block_volume_clone_sizes_in_gbs_map[each.key], null), data.oci_core_volume.source_block_map[each.key].size_in_gbs) : local.block_size[local.block_key_to_index[each.key]])
  vpus_per_gb = local.use_map_mode ? coalesce(try(var.block_volume_clone_vpus_per_gbs_map[each.key], null), data.oci_core_volume.clone_block_map[each.key].vpus_per_gb) : (local.use_create_map ? coalesce(try(var.block_volume_clone_vpus_per_gbs_map[each.key], null), data.oci_core_volume.source_block_map[each.key].vpus_per_gb) : local.block_vpu[local.block_key_to_index[each.key]])

  dynamic "source_details" {
    for_each = (!var.manage_existing_clones && (local.use_create_map || length(var.block_volume_source_ocids) > 0)) ? [1] : []
    content {
      type = "volume"
      id   = local.use_create_map ? each.value : local.block_key_to_ocid[each.key]
    }
  }

  freeform_tags = (var.apply_volume_clone_tags_on_create || var.manage_existing_clones) ? var.volume_clone_tags.freeform_tags : {}
  defined_tags  = (var.apply_volume_clone_tags_on_create || var.manage_existing_clones) ? var.volume_clone_tags.defined_tags : {}
}

# -----------------------------------------------------------------------------
# Compute instance from boot volume clone
# -----------------------------------------------------------------------------
resource "oci_core_instance" "this" {
  availability_domain = local.boot_availability_domain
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

# -----------------------------------------------------------------------------
# Manage mode only: create new empty block volumes and attach to the instance
# -----------------------------------------------------------------------------
resource "oci_core_volume" "block_additional_empty" {
  for_each = var.manage_existing_clones ? coalesce(var.block_volume_additional_empty_map, {}) : {}

  availability_domain = local.boot_availability_domain
  compartment_id      = var.compartment_id
  display_name       = try(each.value.display_name, null) != null && each.value.display_name != "" ? each.value.display_name : "${var.name_prefix != "" ? "${var.name_prefix}-" : ""}vol-${var.instance_key}-${each.key}"
  size_in_gbs        = each.value.size_in_gbs
  vpus_per_gb        = each.value.vpus_per_gb

  freeform_tags = var.volume_clone_tags.freeform_tags
  defined_tags  = var.volume_clone_tags.defined_tags
}

resource "oci_core_volume_attachment" "block_additional" {
  for_each = oci_core_volume.block_additional_empty

  attachment_type = "paravirtualized"
  instance_id     = oci_core_instance.this.id
  volume_id       = each.value.id
}