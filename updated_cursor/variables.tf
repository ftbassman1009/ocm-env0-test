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

    # Source volume OCIDs (replicated/source volumes to clone)
    boot_volume_source_ocid   = string
    block_volume_source_ocids = optional(list(string), [])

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
    block_volume_clone_vpus_per_gbs  = optional(list(number), null)    # per volume, same order as block_volume_source_ocids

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