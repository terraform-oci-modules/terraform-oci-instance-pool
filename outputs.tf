output "id" {
  description = "OCID of the instance pool"
  value       = try(local.pool.id, null)
}

output "state" {
  description = "State of the instance pool"
  value       = try(local.pool.state, null)
}

output "size" {
  description = "Size of the instance pool when Terraform last read it. Autoscaling can have changed it since"
  value       = try(local.pool.actual_size, null)
}

output "load_balancers" {
  description = "Load balancer attachments of the pool: id, load_balancer_id, backend_set_name, port, vnic_selection, state"
  value       = try(local.pool.load_balancers, [])
}

output "instance_configuration_id" {
  description = "OCID of the instance configuration the pool launches instances from"
  value       = var.create ? local.instance_configuration_id : null
}

output "autoscaling_configuration_id" {
  description = "OCID of the autoscaling configuration. Null without scaling_policies or schedules"
  value       = one(oci_autoscaling_auto_scaling_configuration.this[*].id)
}
