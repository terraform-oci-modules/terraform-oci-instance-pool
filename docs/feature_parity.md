# Auto Scaling group (AWS) to instance pool (OCI) feature parity

Comparison against [`terraform-aws-modules/autoscaling`](https://github.com/terraform-aws-modules/terraform-aws-autoscaling)
v9.3.2. The concepts map as follows:

| AWS | OCI |
| --- | --- |
| Launch template (versioned) | Instance configuration (immutable: a change creates a new one) |
| Auto Scaling group | Instance pool |
| Scaling policies and schedules | One autoscaling configuration per pool: one metric-based policy, or up to 50 schedules |
| Target group attachment | Load balancer attachment on the pool |
| Instance profile | Dynamic group and policy (IAM) |

Status values: `mapped`, `mapped (differs)`, `OCI-only`, `n/a` (no OCI
equivalent), `out of scope` (OCI supports it, this module deliberately does not)
and `backlog` (supported by the provider, not exposed yet).

## Core

| Feature | AWS | OCI | Status |
| --- | --- | --- | --- |
| Create toggle | `create` | `create` | mapped |
| Name | `name`, `use_name_prefix` | `name` (a display name: mutable, need not be unique) | mapped |
| Compartment | account (implicit) | `compartment_id` | OCI-only |
| Tags | `tags`, `autoscaling_group_tags`, `launch_template_tags` | `tags`, `defined_tags` | mapped |
| Instance tags | `tag_specifications`, `instance_name` | `instance_tags`, `instance_defined_tags` | mapped |
| Timeouts | `timeouts` | `timeouts` | mapped |

## Launch template / instance configuration

| Feature | AWS | OCI | Status |
| --- | --- | --- | --- |
| Create or bring your own | `create_launch_template`, `launch_template_id` | `create_instance_configuration`, `instance_configuration_id` | mapped |
| Image | `image_id` | `image_id` | mapped |
| Size of an instance | `instance_type`, `cpu_options` | `shape`, `shape_config` | mapped (differs) |
| Burstable CPU | `credit_specification` | `shape_config.baseline_ocpu_utilization` | mapped (differs) |
| Root volume | `block_device_mappings` | `boot_volume` | mapped |
| Data volumes | `block_device_mappings` | `block_volumes` | mapped |
| Security groups | `security_groups` | `nsg_ids` | mapped |
| Public IP, source/destination check | `network_interfaces` | `assign_public_ip`, `source_dest_check` | mapped |
| Secondary interfaces | `network_interfaces`, `secondary_interfaces` | `secondary_vnics` | backlog |
| SSH key | `key_name` | `ssh_authorized_keys` (the key itself) | mapped (differs) |
| User data | `user_data` | `user_data`, `extended_metadata` | mapped |
| IMDSv2 only | `metadata_options` | `metadata_options.is_http_tokens_enabled` | mapped |
| Monitoring | `enable_monitoring` | `is_monitoring_disabled`, `is_management_disabled`, `cloud_agent_plugins` | mapped (differs) |
| Spot | `instance_market_options` | none: OCI rejects preemptible instances in an instance configuration, although the provider has the argument | n/a |
| Capacity reservation | `capacity_reservation_specification` | `capacity_reservation_id` | mapped |
| Recovery after maintenance | `maintenance_options` | `recovery_action` | mapped (differs) |
| In-transit volume encryption | none | `is_pv_encryption_in_transit_enabled` | OCI-only |
| Confidential computing, secure boot | `enclave_options` | `platform_config` | backlog |
| Dedicated hosts, compute clusters | `placement`, `placement_group` | `dedicated_vm_host_id`, `compute_cluster_id` | backlog |
| Instance profile | `create_iam_instance_profile`, `iam_role_*` | dynamic group and policy | out of scope (IAM module) |

## Auto Scaling group / instance pool

| Feature | AWS | OCI | Status |
| --- | --- | --- | --- |
| Desired size | `desired_capacity` | `size` | mapped |
| Leave the size to autoscaling | `ignore_desired_capacity_changes` | `ignore_size_changes` | mapped |
| Limits | `min_size`, `max_size` | `min_size`, `max_size` (part of `scaling_policies`, not of the pool) | mapped (differs) |
| Subnets and zones | `vpc_zone_identifier`, `availability_zones` | `placement_configurations`, with fault domains | mapped (differs) |
| Load balancers | `traffic_source_attachments` | `load_balancers` | mapped |
| Termination hook | `initial_lifecycle_hooks` | `pre_termination_action` | mapped (differs) |
| Launch hook | `initial_lifecycle_hooks` | none | n/a |
| Instance and host names | none | `instance_display_name_formatter`, `instance_hostname_formatter` | OCI-only |
| Several instance types | `mixed_instances_policy` | `override_policy` (ordered shape fallbacks, provider 9.13.0) | backlog |
| Refresh settings | `instance_maintenance_policy` | `instance_maintenance_policy` (provider 9.15.0) | backlog |
| Start a refresh | `instance_refresh` | an API operation without a provider resource | n/a |
| Stop or start the pool | none | `state`; on a schedule with `schedules[*].action` | backlog |
| Warm pool, health check type, instance lifetime, scale-in protection | `warm_pool`, `health_check_type`, `max_instance_lifetime`, `protect_from_scale_in` | none | n/a |

> **Why `override_policy` waits.** It raises the provider floor to 9.13.0 for
> everyone, and the 10.1.0 provider cannot clear a policy once set: it only sends
> the field when it has a value.

## Autoscaling

| Feature | AWS | OCI | Status |
| --- | --- | --- | --- |
| Metric rules | `scaling_policies` | `scaling_policies` (add or remove a number of instances) | mapped (differs) |
| Custom metrics | `scaling_policies` | `scaling_policies[*].query` | mapped |
| Target tracking, step and predictive scaling | `scaling_policies` | none | n/a |
| Schedules | `schedules` | `schedules` (UTC only, Quartz cron) | mapped (differs) |
| Scheduled start, stop, reset | none | `schedules[*].action` | OCI-only |
| Metric rules and schedules together | yes | not allowed by OCI | n/a |
| Cooldown | `default_cooldown` | `cool_down_in_seconds` | mapped |
| Pause | `suspended_processes` | `is_autoscaling_enabled` | mapped (differs) |
