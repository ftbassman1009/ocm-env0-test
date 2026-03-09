# -----------------------------------------------------------------------------
# Single instance from one boot volume clone + optional block volume clones
# -----------------------------------------------------------------------------

variable "compartment_id" {
  description = "OCID of the compartment for the instance and volume clones."
  type        = string
}

variable "instance_key" {
  description = "Unique key for this instance (used in names and for dependency ordering)."
  type        = string
}

variable "name_prefix" {
  description = "Prefix for clone display names. Leave blank for no prefix (e.g. 'bv-instance-0' instead of 'dr-bv-instance-0')."
  type        = string
  default     = ""
}

# --- Source volumes (will be cloned) ---

variable "boot_volume_source_ocid" {
  description = "OCID of the source boot volume to clone (replicated/source volume)."
  type        = string
}

variable "block_volume_source_ocids" {
  description = "List of source block volume OCIDs to clone and attach to the instance."
  type        = list(string)
  default     = []
}

# --- Optional display names for volume clones (override auto-generated names) ---

variable "boot_volume_clone_display_name" {
  description = "Optional display name for the boot volume clone. If null or empty, a name is generated from name_prefix and instance_key."
  type        = string
  default     = null
}

variable "block_volume_clone_display_names" {
  description = "Optional list of display names for block volume clones, one per volume in block_volume_source_ocids order. If null or list shorter than volumes, generated names are used for the rest."
  type        = list(string)
  default     = null
}

# --- Optional size and performance for volume clones (set at create or change later; updates apply in-place where OCI allows) ---

variable "boot_volume_clone_size_in_gbs" {
  description = "Optional size in GB for the boot volume clone. If null, uses the source boot volume size. If set (must be >= source size), clone is created/updated to this size."
  type        = number
  default     = null
}

variable "boot_volume_clone_vpus_per_gb" {
  description = "Optional VPUs per GB for the boot volume clone (performance tier). If null, uses default from source/OCI. Common values: 0 (lower cost), 10 (balanced), 20 (higher performance)."
  type        = number
  default     = null
}

variable "block_volume_clone_size_in_gbs" {
  description = "Optional size in GB for all block volume clones (single value). Ignored when block_volume_clone_sizes_in_gbs is set. If both null, each clone uses its source volume size."
  type        = number
  default     = null
}

variable "block_volume_clone_vpus_per_gb" {
  description = "Optional VPUs per GB for all block volume clones (single value). Ignored when block_volume_clone_vpus_per_gbs is set. If both null, uses source. Common values: 0, 10, 20."
  type        = number
  default     = null
}

variable "block_volume_clone_sizes_in_gbs" {
  description = "Optional list of sizes in GB for block volume clones, one per volume in block_volume_source_ocids order. If list is shorter than volumes, remaining use single value or source size."
  type        = list(number)
  default     = null
}

variable "block_volume_clone_vpus_per_gbs" {
  description = "Optional list of VPUs per GB for block volume clones, one per volume in block_volume_source_ocids order. If list is shorter than volumes, remaining use single value or source."
  type        = list(number)
  default     = null
}

# --- Networking ---

variable "subnet_id" {
  description = "OCID of the subnet for the primary VNIC."
  type        = string
}

variable "assign_public_ip" {
  description = "Whether the primary VNIC gets a public IP. Set to false for private subnets / no public IP (common for DR)."
  type        = bool
  default     = false
}

variable "nsg_ids" {
  description = "List of NSG OCIDs to attach to the primary VNIC. Omit or leave empty to avoid sending empty list (can prevent VNIC preparation errors)."
  type        = list(string)
  default     = []
}

variable "private_ip" {
  description = "Optional private IP for the primary VNIC."
  type        = string
  default     = null
}

variable "hostname_label" {
  description = "Optional hostname label for the primary VNIC."
  type        = string
  default     = null
}

# --- Shape ---

variable "shape" {
  description = "Compute shape (e.g. VM.Standard.E4.Flex). Use a flex shape when setting ocpus/memory."
  type        = string
  default     = "VM.Standard.E4.Flex"
}

variable "ocpus" {
  description = "Number of OCPUs (for flex shapes)."
  type        = number
  default     = 2
}

variable "memory_in_gbs" {
  description = "Memory in GB (for flex shapes)."
  type        = number
  default     = 16
}

# --- Instance options (IMDSv2 / policy) ---

variable "are_legacy_imds_endpoints_disabled" {
  description = "Set to true to enforce IMDSv2 only (disables legacy instance metadata endpoints). Required by many security policies."
  type        = bool
  default     = true
}

# --- Display name ---

variable "display_name" {
  description = "Display name for the compute instance."
  type        = string
  default     = "instance-from-volume"
}

# --- Tags ---

variable "instance_tags" {
  description = "Tags to apply to the compute instance."
  type = object({
    freeform_tags = optional(map(string), {})
    defined_tags  = optional(map(string), {})
  })
  default = { freeform_tags = {}, defined_tags = {} }
}

variable "volume_clone_tags" {
  description = "Tags to apply to boot and block volume clones."
  type = object({
    freeform_tags = optional(map(string), {})
    defined_tags  = optional(map(string), {})
  })
  default = { freeform_tags = {}, defined_tags = {} }
}