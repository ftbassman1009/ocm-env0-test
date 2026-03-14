output "instance_id" {
  description = "OCID of the compute instance."
  value       = oci_core_instance.this.id
}

output "instance_private_ip" {
  description = "Private IP of the primary VNIC (if available)."
  value       = oci_core_instance.this.private_ip
}

output "boot_volume_clone_id" {
  description = "OCID of the boot volume clone used for this instance."
  value       = oci_core_boot_volume.clone.id
}

output "block_volume_clone_ids" {
  description = "Map of volume key (e.g. vol-instance-0-0 or label) to block volume clone OCID."
  value       = { for k, v in oci_core_volume.block_clones : k => v.id }
}

output "block_volume_additional_empty_ids" {
  description = "Map of label to OCID for additional empty block volumes (manage mode only)."
  value       = { for k, v in oci_core_volume.block_additional_empty : k => v.id }
}

output "availability_domain" {
  description = "Availability domain where the instance and volumes are placed."
  value       = oci_core_instance.this.availability_domain
}