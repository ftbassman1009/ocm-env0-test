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

# --- Create mode: source volumes (will be cloned). Omit when manage_existing_clones = true ---

variable "boot_volume_source_ocid" {
  description = "OCID of the source boot volume to clone. Required when manage_existing_clones = false; omit or null when manage_existing_clones = true."
  type        = string
  default     = null
}

variable "block_volume_source_ocids" {
  description = "List of source block volume OCIDs to clone and attach. Use when create mode with list (index-based keys). Use block_volume_source_ocids_map for create mode with labels from the start (no state mv when switching to manage mode)."
  type        = list(string)
  default     = []
}

# --- Create mode (map by label): use same labels from first apply so switching to manage mode needs no state mv ---

variable "block_volume_source_ocids_map" {
  description = "Map of label -> source block volume OCID. When set in create mode, block clones are keyed by these labels from the first apply. Use the same labels in block_volume_clone_ids_map when switching to manage mode so no state migration is needed. Optional *_map vars (sizes, VPUs, display names) use the same keys."
  type        = map(string)
  default     = null
}

# --- Manage mode: existing clone OCIDs (no source reference). Use after migration so you can drop source OCIDs. ---

variable "manage_existing_clones" {
  description = "When true, manage existing boot/block volume clones by their clone OCIDs (boot_volume_clone_id, block_volume_clone_ids). No source lookups; use for the rest of the lifecycle after initial create. Requires one-time migration (see docs)."
  type        = bool
  default     = false
}

variable "boot_volume_clone_id" {
  description = "OCID of the existing boot volume clone. Required when manage_existing_clones = true. Omit when creating from source."
  type        = string
  default     = null
}

variable "block_volume_clone_ids" {
  description = "List of existing block volume clone OCIDs (same order as original block volumes). Use when manage_existing_clones = true with list mode. Prefer block_volume_clone_ids_map for 5+ volumes (label-based, no index)."
  type        = list(string)
  default     = null
}

# --- Manage mode (map by label): stable labels instead of index; recommended for 5+ block volumes ---

variable "block_volume_clone_ids_map" {
  description = "Map of label -> existing block volume clone OCID. When set with manage_existing_clones = true, block volumes are keyed by label (e.g. \"data-1\", \"log\"); use *_map vars for size/VPU/display_name. No index; same labels in per-volume maps."
  type        = map(string)
  default     = null
}

variable "block_volume_clone_sizes_in_gbs_map" {
  description = "Map of label -> size in GB for block clones. Use when block_volume_clone_ids_map is set; keys must match that map."
  type        = map(number)
  default     = null
}

variable "block_volume_clone_vpus_per_gbs_map" {
  description = "Map of label -> VPUs per GB for block clones. Use when block_volume_clone_ids_map is set; keys must match that map."
  type        = map(number)
  default     = null
}

variable "block_volume_clone_display_names_map" {
  description = "Map of label -> display name for block clones. Use when block_volume_clone_ids_map is set; keys must match that map."
  type        = map(string)
  default     = null
}

# --- Manage mode only: create and attach new empty block volumes (not from source) ---

variable "block_volume_additional_empty_map" {
  description = "When manage_existing_clones = true, optional map of label -> { size_in_gbs, vpus_per_gb, display_name (optional) } to create and attach new empty block volumes to the instance. Same AD as instance."
  type = map(object({
    size_in_gbs  = number
    vpus_per_gb  = number
    display_name = optional(string)
  }))
  default = null
}

# --- Optional: use when source volumes are gone (avoids reading deleted sources on plan/apply) ---

variable "boot_volume_availability_domain" {
  description = "Optional availability domain for the boot volume clone. When set, the module does not look up the source boot volume (use after source is deleted). You must also set boot_volume_clone_size_in_gbs and boot_volume_clone_vpus_per_gb when using this."
  type        = string
  default     = null
}

variable "block_volume_availability_domains" {
  description = "Optional list of availability domains for block volume clones, one per entry in block_volume_source_ocids. When set, the module does not look up source block volumes (use after sources are deleted). Set size/VPU via block_volume_clone_* vars when using this."
  type        = list(string)
  default     = null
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
  description = "Tags to apply to boot and block volume clones. OCI does not allow tags in the clone request; use apply_volume_clone_tags_on_create = false on first apply, then true and apply again to add tags."
  type = object({
    freeform_tags = optional(map(string), {})
    defined_tags  = optional(map(string), {})
  })
  default = { freeform_tags = {}, defined_tags = {} }
}

variable "apply_volume_clone_tags_on_create" {
  description = "If false (default), clone resources are created without tags (OCI rejects tags in the clone request). Set to true and run apply again to add volume_clone_tags via an update. Use two applies: first with false to create clones, then set to true to apply tags."
  type        = bool
  default     = false
}