output "instance_ids" {
  description = "Map of instance key to OCID for each launched instance."
  value       = { for k, m in module.instance_from_volumes : k => m.instance_id }
}

output "instance_private_ips" {
  description = "Map of instance key to primary VNIC private IP."
  value       = { for k, m in module.instance_from_volumes : k => m.instance_private_ip }
}

output "boot_volume_clone_ids" {
  description = "Map of instance key to boot volume clone OCID."
  value       = { for k, m in module.instance_from_volumes : k => m.boot_volume_clone_id }
}

output "block_volume_clone_ids" {
  description = "Map of instance key to map of block volume clone OCIDs."
  value       = { for k, m in module.instance_from_volumes : k => m.block_volume_clone_ids }
}