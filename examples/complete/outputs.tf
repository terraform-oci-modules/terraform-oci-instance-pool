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

output "load_balancer_ip_addresses" {
  description = "IP addresses of the load balancer. Open http://<public ip>/ once the instances are healthy"
  value       = module.lb.ip_address_details
}
