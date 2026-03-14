# -----------------------------------------------------------------------------
# Root module variables: drive one or more instances from cloned boot/block volumes
# -----------------------------------------------------------------------------

# Ignored; kept so existing tfvars with oci_use_instance_principal do not cause a warning. This project uses Instance Principal only.
variable "oci_use_instance_principal" {
  description = "Deprecated and ignored; project uses Instance Principal only. Safe to remove from tfvars."
  type        = bool
  default     = true
}

variable "region" {
  description = "OCI region (e.g. us-phoenix-1, us-ashburn-1)."
  type        = string
}

variable "compartment_id" {
  description = "OCID of the compartment where instances and volume clones are created."
  type        = string
}

variable "instances" {
  description = "List of instance definitions. Each uses one boot volume (cloned) and optional block volumes (cloned)."
  type = list(object({
    display_name = optional(string, "instance-from-volume")

    # Create mode: source volume OCIDs. Omit when manage_existing_clones = true (use boot_volume_clone_id / block_volume_clone_ids instead).
    boot_volume_source_ocid   = optional(string, null)
    block_volume_source_ocids = optional(list(string), [])
    block_volume_source_ocids_map = optional(map(string), null)  # create mode with labels from first apply (no state mv when switching to manage mode)

    # Manage mode: existing clone OCIDs (disassociate from sources for rest of lifecycle). See docs/MANAGE_EXISTING_CLONES.md.
    manage_existing_clones = optional(bool, false)
    boot_volume_clone_id   = optional(string, null)    # required when manage_existing_clones = true
    block_volume_clone_ids = optional(list(string), null)  # list form (index-based); prefer block_volume_clone_ids_map for 5+ volumes
    block_volume_clone_ids_map = optional(map(string), null)  # map form: label -> clone OCID (e.g. "data-1" = "ocid..."); use *_map vars for size/VPU/display_name
    block_volume_clone_sizes_in_gbs_map  = optional(map(number), null)
    block_volume_clone_vpus_per_gbs_map  = optional(map(number), null)
    block_volume_clone_display_names_map = optional(map(string), null)
    block_volume_additional_empty_map = optional(map(object({
      size_in_gbs  = number
      vpus_per_gb  = number
      display_name = optional(string)
    })), null)

    # Placement and networking
    subnet_id         = string
    assign_public_ip  = optional(bool, false)
    nsg_ids           = optional(list(string), [])

    # Shape: use a flex shape (e.g. VM.Standard.E4.Flex) when setting ocpus/memory
    shape = optional(string, "VM.Standard.E4.Flex")
    ocpus = optional(number, 2)
    memory_in_gbs = optional(number, 16)

    # Optional: availability_domain; if not set, subnet's AD is used
    availability_domain = optional(string, null)

    # Optional: private IP
    private_ip = optional(string, null)

    # Optional: hostname for primary VNIC
    hostname_label = optional(string, null)

    # Optional: enforce IMDSv2 only (disables legacy metadata endpoints). Default true for policy compliance.
    are_legacy_imds_endpoints_disabled = optional(bool, true)

    # Optional: display names for volume clones (otherwise auto-generated from name_prefix and instance key)
    boot_volume_clone_display_name   = optional(string, null)
    block_volume_clone_display_names = optional(list(string), null)

    # Optional: size and performance for volume clones (set at create or change later; OCI allows in-place resize/VPU change)
    boot_volume_clone_size_in_gbs    = optional(number, null)
    boot_volume_clone_vpus_per_gb    = optional(number, null)
    block_volume_clone_size_in_gbs   = optional(number, null)
    block_volume_clone_vpus_per_gb   = optional(number, null)
    block_volume_clone_sizes_in_gbs  = optional(list(number), null)   # per volume, same order as block_volume_source_ocids
    block_volume_clone_vpus_per_gbs  = optional(list(number), null)   # per volume, same order as block_volume_source_ocids

    # Optional: use when source volumes are deleted so plan/apply does not try to read them (set AD and size/VPU from clone values)
    boot_volume_availability_domain   = optional(string, null)
    block_volume_availability_domains = optional(list(string), null)  # one per block_volume_source_ocids, same order

    # Optional: unique tags per instance (override root-level instance_tags and volume_clone_tags when set)
    instance_tags = optional(object({
      freeform_tags = optional(map(string), {})
      defined_tags  = optional(map(string), {})
    }), null)
    volume_clone_tags = optional(object({
      freeform_tags = optional(map(string), {})
      defined_tags  = optional(map(string), {})
    }), null)
  }))
}

variable "instance_tags" {
  description = "Tags applied to each compute instance (freeform_tags and/or defined_tags)."
  type = object({
    freeform_tags = optional(map(string), {})
    defined_tags  = optional(map(string), {})
  })
  default = { freeform_tags = {}, defined_tags = {} }
}

variable "volume_clone_tags" {
  description = "Tags applied to boot and block volume clones (freeform_tags and/or defined_tags)."
  type = object({
    freeform_tags = optional(map(string), {})
    defined_tags  = optional(map(string), {})
  })
  default = { freeform_tags = {}, defined_tags = {} }
}

variable "name_prefix" {
  description = "Prefix for display names of boot/block volume clones (e.g. 'dr' or 'clone'). Leave blank for no prefix."
  type        = string
  default     = ""
}

variable "apply_volume_clone_tags_on_create" {
  description = "If false (default), clones are created without tags (OCI rejects tags in the clone request). Set to true and run apply again to add volume_clone_tags. Two-step: first apply with false, then set to true and apply again."
  type        = bool
  default     = false
}