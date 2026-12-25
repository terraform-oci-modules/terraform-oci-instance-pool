output "id" {
  description = "OCID of the instance pool"
  value       = module.instance_pool.id
}

output "instance_configuration_id" {
  description = "OCID of the instance configuration"
  value       = module.instance_pool.instance_configuration_id
}

output "autoscaling_configuration_id" {
  description = "OCID of the autoscaling configuration"
  value       = module.instance_pool.autoscaling_configuration_id
}
