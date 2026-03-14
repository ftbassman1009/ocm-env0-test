# -----------------------------------------------------------------------------
# Launch OCI compute instances from cloned boot and block volumes
# Uses Instance Principal when run from an OCI instance (e.g. Oracle Linux)
# -----------------------------------------------------------------------------

module "instance_from_volumes" {
  source   = "./modules/instance-from-volumes"
  for_each = { for i, inst in var.instances : "instance-${i}" => inst }

  compartment_id = var.compartment_id
  instance_key   = each.key
  name_prefix    = var.name_prefix

  boot_volume_source_ocid    = each.value.boot_volume_source_ocid
  block_volume_source_ocids  = coalesce(each.value.block_volume_source_ocids, [])
  block_volume_source_ocids_map = each.value.block_volume_source_ocids_map
  manage_existing_clones     = coalesce(each.value.manage_existing_clones, false)
  boot_volume_clone_id      = each.value.boot_volume_clone_id
  block_volume_clone_ids    = each.value.block_volume_clone_ids
  block_volume_clone_ids_map = each.value.block_volume_clone_ids_map
  block_volume_clone_sizes_in_gbs_map  = each.value.block_volume_clone_sizes_in_gbs_map
  block_volume_clone_vpus_per_gbs_map  = each.value.block_volume_clone_vpus_per_gbs_map
  block_volume_clone_display_names_map = each.value.block_volume_clone_display_names_map
  block_volume_additional_empty_map    = each.value.block_volume_additional_empty_map

  subnet_id        = each.value.subnet_id
  assign_public_ip = coalesce(each.value.assign_public_ip, false)
  nsg_ids          = coalesce(each.value.nsg_ids, [])
  private_ip       = each.value.private_ip
  hostname_label  = each.value.hostname_label

  shape          = coalesce(each.value.shape, "VM.Standard.E4.Flex")
  ocpus          = coalesce(each.value.ocpus, 2)
  memory_in_gbs  = coalesce(each.value.memory_in_gbs, 16)

  display_name = coalesce(each.value.display_name, "instance-from-volume")

  are_legacy_imds_endpoints_disabled = coalesce(each.value.are_legacy_imds_endpoints_disabled, true)

  boot_volume_clone_display_name   = each.value.boot_volume_clone_display_name
  block_volume_clone_display_names = each.value.block_volume_clone_display_names

  boot_volume_clone_size_in_gbs    = each.value.boot_volume_clone_size_in_gbs
  boot_volume_clone_vpus_per_gb    = each.value.boot_volume_clone_vpus_per_gb
  block_volume_clone_size_in_gbs   = each.value.block_volume_clone_size_in_gbs
  block_volume_clone_vpus_per_gb   = each.value.block_volume_clone_vpus_per_gb
  block_volume_clone_sizes_in_gbs  = each.value.block_volume_clone_sizes_in_gbs
  block_volume_clone_vpus_per_gbs  = each.value.block_volume_clone_vpus_per_gbs

  boot_volume_availability_domain   = each.value.boot_volume_availability_domain
  block_volume_availability_domains = each.value.block_volume_availability_domains

  # Per-instance tags override root-level instance_tags and volume_clone_tags when set
  instance_tags     = coalesce(each.value.instance_tags, var.instance_tags)
  volume_clone_tags = coalesce(each.value.volume_clone_tags, var.volume_clone_tags)

  apply_volume_clone_tags_on_create = var.apply_volume_clone_tags_on_create
}
