################################################################################
# Mock unit tests: fast, free, no real OCI resources.
#
# Exercises input->config mapping against the module root with a mocked OCI
# provider. Every validation block and every precondition has a reject case.
#   terraform test -filter=tests/unit_mappings.tftest.hcl
################################################################################

mock_provider "oci" {
  mock_data "oci_identity_availability_domains" {
    defaults = {
      availability_domains = [
        { name = "AD-1", id = "ocid1.availabilitydomain.mock.AD-1", compartment_id = "ocid1.tenancy.mock" },
        { name = "AD-2", id = "ocid1.availabilitydomain.mock.AD-2", compartment_id = "ocid1.tenancy.mock" },
        { name = "AD-3", id = "ocid1.availabilitydomain.mock.AD-3", compartment_id = "ocid1.tenancy.mock" },
      ]
    }
  }
}

variables {
  name           = "unit"
  compartment_id = "ocid1.compartment.oc1..aaaaaaaaunitcompartment"
  image_id       = "ocid1.image.oc1.iad.aaaaaaaaunitimage"
  shape_config   = { ocpus = 1, memory_in_gbs = 8 }
  placement_configurations = [
    { availability_domain = 1, subnet_id = "ocid1.subnet.oc1.iad.aaaaaaaaunitsubnet" },
  ]
}

# --- mapping -----------------------------------------------------------------

run "defaults" {
  command = plan

  assert {
    condition     = length(oci_core_instance_pool.this) == 1 && length(oci_core_instance_pool.ignore_size) == 0 && length(oci_autoscaling_auto_scaling_configuration.this) == 0
    error_message = "The default must be one pool with a managed size and no autoscaling."
  }

  assert {
    condition     = oci_core_instance_pool.this[0].size == 1 && oci_core_instance_pool.this[0].display_name == "unit"
    error_message = "size must default to 1 and name must map to display_name."
  }

  assert {
    condition     = oci_core_instance_pool.this[0].placement_configurations[0].availability_domain == "AD-1" && oci_core_instance_pool.this[0].placement_configurations[0].primary_vnic_subnets[0].subnet_id == "ocid1.subnet.oc1.iad.aaaaaaaaunitsubnet"
    error_message = "The availability domain number must resolve to its name, with the subnet on the primary VNIC."
  }

  assert {
    condition     = oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].create_vnic_details[0].assign_public_ip == false && oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].create_vnic_details[0].skip_source_dest_check == false
    error_message = "Instances must get no public IP and keep the source/destination check by default."
  }

  assert {
    condition     = oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].instance_options[0].are_legacy_imds_endpoints_disabled == true && oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].is_pv_encryption_in_transit_enabled == true
    error_message = "Legacy metadata endpoints must be off and in-transit encryption on by default."
  }

  assert {
    condition     = oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].source_details[0].source_type == "image" && oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].source_details[0].image_id == var.image_id
    error_message = "image_id must map to an image source."
  }

  assert {
    condition     = oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].availability_config[0].recovery_action == "RESTORE_INSTANCE"
    error_message = "Recovery must default to RESTORE_INSTANCE."
  }
}

run "launch_settings_pass_through" {
  command = plan

  variables {
    shape_config            = { ocpus = 2, memory_in_gbs = 16, baseline_ocpu_utilization = "BASELINE_1_2" }
    boot_volume             = { size_in_gbs = 100, vpus_per_gb = 20, kms_key_id = "ocid1.key.oc1.iad.unit" }
    nsg_ids                 = ["ocid1.networksecuritygroup.oc1.iad.unit"]
    assign_public_ip        = true
    source_dest_check       = false
    ssh_authorized_keys     = "ssh-ed25519 AAAA unit"
    user_data               = "dW5pdA=="
    extended_metadata       = { role = "web" }
    metadata_options        = { is_http_tokens_enabled = false }
    cloud_agent_plugins     = { Bastion = "ENABLED" }
    recovery_action         = "STOP_INSTANCE"
    capacity_reservation_id = "ocid1.capacityreservation.oc1.iad.unit"
    tags                    = { Team = "unit" }
    instance_tags           = { Role = "web" }
  }

  assert {
    condition     = oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].shape_config[0].ocpus == 2 && oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].shape_config[0].memory_in_gbs == 16 && oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].shape_config[0].baseline_ocpu_utilization == "BASELINE_1_2"
    error_message = "shape_config must pass through."
  }

  assert {
    condition     = oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].source_details[0].boot_volume_size_in_gbs == "100" && oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].source_details[0].boot_volume_vpus_per_gb == "20" && oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].source_details[0].kms_key_id == "ocid1.key.oc1.iad.unit"
    error_message = "boot_volume must pass through."
  }

  assert {
    condition     = contains(oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].create_vnic_details[0].nsg_ids, "ocid1.networksecuritygroup.oc1.iad.unit") && oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].create_vnic_details[0].assign_public_ip && oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].create_vnic_details[0].skip_source_dest_check
    error_message = "VNIC settings must pass through, with source_dest_check inverted."
  }

  assert {
    condition     = nonsensitive(oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].metadata["ssh_authorized_keys"]) == "ssh-ed25519 AAAA unit" && nonsensitive(oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].metadata["user_data"]) == "dW5pdA==" && nonsensitive(oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].metadata["role"]) == "web"
    error_message = "Keys, user data and extra metadata must be merged."
  }

  assert {
    condition     = oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].instance_options[0].are_legacy_imds_endpoints_disabled == false
    error_message = "metadata_options must control the legacy endpoints."
  }

  assert {
    condition     = oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].agent_config[0].plugins_config[0].name == "Bastion" && oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].agent_config[0].plugins_config[0].desired_state == "ENABLED"
    error_message = "cloud_agent_plugins must map to plugins_config."
  }


  assert {
    condition     = oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].capacity_reservation_id == "ocid1.capacityreservation.oc1.iad.unit" && oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].availability_config[0].recovery_action == "STOP_INSTANCE"
    error_message = "Reservation and recovery action must pass through."
  }

  assert {
    condition     = oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].freeform_tags["Team"] == "unit" && oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].freeform_tags["Role"] == "web" && !contains(keys(oci_core_instance_configuration.this[0].freeform_tags), "Role")
    error_message = "instance_tags must reach the instances only."
  }
}

run "fixed_shape_has_no_shape_config" {
  command = plan

  variables {
    shape        = "VM.Standard2.1"
    shape_config = {}
  }

  assert {
    condition     = length(oci_core_instance_configuration.this[0].instance_details[0].launch_details[0].shape_config) == 0
    error_message = "A fixed shape must not send shape_config."
  }
}

run "block_volumes_map" {
  command = plan

  variables {
    block_volumes = {
      data = { size_in_gbs = 50 }
      logs = { size_in_gbs = 60, vpus_per_gb = 0, attachment_type = "iscsi" }
    }
  }

  assert {
    condition     = oci_core_instance_configuration.this[0].instance_details[0].block_volumes[0].create_details[0].display_name == "data" && oci_core_instance_configuration.this[0].instance_details[0].block_volumes[0].create_details[0].size_in_gbs == "50" && oci_core_instance_configuration.this[0].instance_details[0].block_volumes[0].create_details[0].vpus_per_gb == "10"
    error_message = "The key must be the volume name, with balanced performance by default."
  }

  assert {
    condition     = oci_core_instance_configuration.this[0].instance_details[0].block_volumes[0].attach_details[0].type == "paravirtualized" && oci_core_instance_configuration.this[0].instance_details[0].block_volumes[0].attach_details[0].is_pv_encryption_in_transit_enabled == true
    error_message = "Volumes must be paravirtualized and encrypted in transit by default."
  }

  assert {
    condition     = oci_core_instance_configuration.this[0].instance_details[0].block_volumes[1].attach_details[0].type == "iscsi" && oci_core_instance_configuration.this[0].instance_details[0].block_volumes[1].create_details[0].vpus_per_gb == "0"
    error_message = "iscsi and the lower cost level must pass through."
  }
}

run "pool_settings_pass_through" {
  command = plan

  variables {
    size = 3
    placement_configurations = [
      { availability_domain = 3, subnet_id = "ocid1.subnet.oc1.iad.unit3", fault_domains = ["FAULT-DOMAIN-1"], assign_ipv6ip = true },
      { availability_domain = 1, subnet_id = "ocid1.subnet.oc1.iad.unit1" },
    ]
    instance_display_name_formatter = "web-$${launchCount}"
    instance_hostname_formatter     = "web-$${launchCount}"
    load_balancers = {
      web = { load_balancer_id = "ocid1.loadbalancer.oc1.iad.unit", backend_set_name = "web", port = 8080 }
    }
    pre_termination_action = { timeout = 300, preserve_block_volume_mode = "PRESERVE_ON_TIMEOUT" }
    timeouts               = { create = "20m" }
  }

  assert {
    condition     = oci_core_instance_pool.this[0].size == 3 && oci_core_instance_pool.this[0].placement_configurations[0].availability_domain == "AD-3" && oci_core_instance_pool.this[0].placement_configurations[1].availability_domain == "AD-1"
    error_message = "Size and placement order must pass through."
  }

  assert {
    condition     = oci_core_instance_pool.this[0].placement_configurations[0].fault_domains[0] == "FAULT-DOMAIN-1" && oci_core_instance_pool.this[0].placement_configurations[0].primary_vnic_subnets[0].is_assign_ipv6ip
    error_message = "Fault domains and IPv6 must pass through."
  }

  assert {
    condition     = oci_core_instance_pool.this[0].instance_display_name_formatter == "web-$${launchCount}" && oci_core_instance_pool.this[0].instance_hostname_formatter == "web-$${launchCount}"
    error_message = "Formatters must pass through."
  }

  assert {
    condition     = one(oci_core_instance_pool.this[0].load_balancers).backend_set_name == "web" && one(oci_core_instance_pool.this[0].load_balancers).port == 8080 && one(oci_core_instance_pool.this[0].load_balancers).vnic_selection == "PrimaryVnic"
    error_message = "load_balancers must attach the primary VNIC by default."
  }

  assert {
    condition     = oci_core_instance_pool.this[0].lifecycle_management[0].lifecycle_actions[0].pre_termination[0].is_enabled && oci_core_instance_pool.this[0].lifecycle_management[0].lifecycle_actions[0].pre_termination[0].timeout == 300 && oci_core_instance_pool.this[0].lifecycle_management[0].lifecycle_actions[0].pre_termination[0].on_timeout[0].preserve_block_volume_mode == "PRESERVE_ON_TIMEOUT" && oci_core_instance_pool.this[0].lifecycle_management[0].lifecycle_actions[0].pre_termination[0].on_timeout[0].preserve_boot_volume_mode == "DELETE_ALWAYS"
    error_message = "pre_termination_action must map to lifecycle_management."
  }

  assert {
    condition     = oci_core_instance_pool.this[0].timeouts.create == "20m"
    error_message = "timeouts must pass through."
  }
}

run "ignore_size_pool_has_the_same_settings" {
  command = plan

  variables {
    size                = 3
    ignore_size_changes = true
    placement_configurations = [
      { availability_domain = 2, subnet_id = "ocid1.subnet.oc1.iad.unit2", fault_domains = ["FAULT-DOMAIN-2"], assign_ipv6ip = true },
    ]
    instance_display_name_formatter = "web-$${launchCount}"
    instance_hostname_formatter     = "web-$${launchCount}"
    load_balancers = {
      web = { load_balancer_id = "ocid1.loadbalancer.oc1.iad.unit", backend_set_name = "web", port = 8080 }
    }
    pre_termination_action = { is_enabled = false, timeout = 60 }
    timeouts               = { delete = "20m" }
  }

  assert {
    condition     = length(oci_core_instance_pool.this) == 0 && length(oci_core_instance_pool.ignore_size) == 1
    error_message = "ignore_size_changes must select the ignore_size pool."
  }

  assert {
    condition     = oci_core_instance_pool.ignore_size[0].size == 3 && oci_core_instance_pool.ignore_size[0].placement_configurations[0].availability_domain == "AD-2" && oci_core_instance_pool.ignore_size[0].placement_configurations[0].fault_domains[0] == "FAULT-DOMAIN-2" && oci_core_instance_pool.ignore_size[0].placement_configurations[0].primary_vnic_subnets[0].is_assign_ipv6ip
    error_message = "Size and placement must pass through."
  }

  assert {
    condition     = oci_core_instance_pool.ignore_size[0].instance_display_name_formatter == "web-$${launchCount}" && oci_core_instance_pool.ignore_size[0].instance_hostname_formatter == "web-$${launchCount}" && one(oci_core_instance_pool.ignore_size[0].load_balancers).port == 8080
    error_message = "Formatters and load balancers must pass through."
  }

  assert {
    condition     = oci_core_instance_pool.ignore_size[0].lifecycle_management[0].lifecycle_actions[0].pre_termination[0].is_enabled == false && oci_core_instance_pool.ignore_size[0].timeouts.delete == "20m"
    error_message = "pre_termination_action and timeouts must pass through."
  }
}

run "existing_instance_configuration" {
  command = plan

  variables {
    create_instance_configuration = false
    instance_configuration_id     = "ocid1.instanceconfiguration.oc1.iad.unit"
    image_id                      = null
  }

  assert {
    condition     = length(oci_core_instance_configuration.this) == 0 && oci_core_instance_pool.this[0].instance_configuration_id == "ocid1.instanceconfiguration.oc1.iad.unit"
    error_message = "The pool must use the given instance configuration."
  }

  assert {
    condition     = output.instance_configuration_id == "ocid1.instanceconfiguration.oc1.iad.unit"
    error_message = "The output must echo the configuration in use."
  }
}

run "create_false" {
  command = plan

  variables {
    create              = false
    ignore_size_changes = true
    min_size            = 1
    max_size            = 4
    scaling_policies    = { cpu-high = { value = 1, metric_type = "CPU_UTILIZATION", operator = "GT", threshold = 70 }, scale-in = { value = -1, metric_type = "CPU_UTILIZATION", operator = "LT", threshold = 20 } }
  }

  assert {
    condition     = length(oci_core_instance_configuration.this) + length(oci_core_instance_pool.this) + length(oci_core_instance_pool.ignore_size) + length(oci_autoscaling_auto_scaling_configuration.this) + length(terraform_data.launch_settings) == 0
    error_message = "create = false must create nothing."
  }

  assert {
    condition     = output.id == null && output.instance_configuration_id == null && output.autoscaling_configuration_id == null
    error_message = "Outputs must be null."
  }
}

# --- autoscaling -------------------------------------------------------------

run "scheduled_autoscaling" {
  command = plan

  variables {
    ignore_size_changes    = true
    is_autoscaling_enabled = false
    schedules = {
      evening = { expression = "0 0 19 ? * MON-FRI *", action = "STOP", is_enabled = false }
      morning = { expression = "0 0 7 ? * MON-FRI *", size = 5 }
    }
  }

  assert {
    condition     = length(oci_autoscaling_auto_scaling_configuration.this[0].policies) == 2 && oci_autoscaling_auto_scaling_configuration.this[0].is_enabled == false
    error_message = "Each schedule must be a policy, and is_autoscaling_enabled must pause them."
  }

  assert {
    condition     = oci_autoscaling_auto_scaling_configuration.this[0].policies[0].resource_action[0].action == "STOP" && oci_autoscaling_auto_scaling_configuration.this[0].policies[0].resource_action[0].action_type == "power" && oci_autoscaling_auto_scaling_configuration.this[0].policies[0].is_enabled == false
    error_message = "An action must map to a power action."
  }

  assert {
    condition     = oci_autoscaling_auto_scaling_configuration.this[0].policies[1].capacity[0].initial == 5 && oci_autoscaling_auto_scaling_configuration.this[0].policies[1].execution_schedule[0].expression == "0 0 7 ? * MON-FRI *" && oci_autoscaling_auto_scaling_configuration.this[0].policies[1].execution_schedule[0].timezone == "UTC"
    error_message = "A size must map to capacity.initial, in UTC."
  }
}

run "power_schedules_keep_the_managed_size" {
  command = plan

  variables {
    schedules = { evening = { expression = "0 0 19 ? * * *", action = "STOP" } }
  }

  assert {
    condition     = length(oci_core_instance_pool.this) == 1 && length(oci_autoscaling_auto_scaling_configuration.this) == 1
    error_message = "Schedules that only start or stop instances must not require ignore_size_changes."
  }
}

# --- validation --------------------------------------------------------------

run "rejects_compartment_id" {
  command = plan

  variables {
    compartment_id = "nope"
  }

  expect_failures = [var.compartment_id]
}

run "rejects_baseline" {
  command = plan

  variables {
    shape_config = { ocpus = 1, baseline_ocpu_utilization = "BASELINE_1_4" }
  }

  expect_failures = [var.shape_config]
}

run "rejects_attachment_type" {
  command = plan

  variables {
    block_volumes = { data = { size_in_gbs = 50, attachment_type = "nvme" } }
  }

  expect_failures = [var.block_volumes]
}

run "rejects_plugin_state" {
  command = plan

  variables {
    cloud_agent_plugins = { Bastion = "ON" }
  }

  expect_failures = [var.cloud_agent_plugins]
}

run "rejects_recovery_action" {
  command = plan

  variables {
    recovery_action = "REBOOT"
  }

  expect_failures = [var.recovery_action]
}

run "rejects_no_placement" {
  command = plan

  variables {
    placement_configurations = []
  }

  expect_failures = [var.placement_configurations]
}

run "rejects_placement_ad" {
  command = plan

  variables {
    placement_configurations = [{ availability_domain = 4, subnet_id = "ocid1.subnet.oc1.iad.unit" }]
  }

  expect_failures = [var.placement_configurations]
}

run "rejects_duplicate_ad" {
  command = plan

  variables {
    placement_configurations = [{ availability_domain = 1, subnet_id = "ocid1.subnet.oc1.iad.unit" }, { availability_domain = 1, subnet_id = "ocid1.subnet.oc1.iad.unit" }]
  }

  expect_failures = [var.placement_configurations]
}

run "rejects_fault_domain" {
  command = plan

  variables {
    placement_configurations = [{ availability_domain = 1, subnet_id = "ocid1.subnet.oc1.iad.unit", fault_domains = ["FD-1"] }]
  }

  expect_failures = [var.placement_configurations]
}

run "rejects_empty_fault_domains" {
  command = plan

  variables {
    placement_configurations = [{ availability_domain = 1, subnet_id = "ocid1.subnet.oc1.iad.unit", fault_domains = [] }]
  }

  expect_failures = [var.placement_configurations]
}

run "rejects_negative_size" {
  command = plan

  variables {
    size = -1
  }

  expect_failures = [var.size]
}

run "rejects_display_name_formatter" {
  command = plan

  variables {
    instance_display_name_formatter = "web"
  }

  expect_failures = [var.instance_display_name_formatter]
}

run "rejects_hostname_formatter" {
  command = plan

  variables {
    instance_hostname_formatter = "web"
  }

  expect_failures = [var.instance_hostname_formatter]
}

run "rejects_pre_termination_timeout" {
  command = plan

  variables {
    pre_termination_action = { timeout = 7201 }
  }

  expect_failures = [var.pre_termination_action]
}

run "rejects_pre_termination_mode" {
  command = plan

  variables {
    pre_termination_action = { timeout = 60, preserve_boot_volume_mode = "KEEP" }
  }

  expect_failures = [var.pre_termination_action]
}

run "rejects_scaling_without_scale_in" {
  command = plan

  variables {
    ignore_size_changes = true
    min_size            = 1
    max_size            = 4
    scaling_policies = {
      out = { value = 1, metric_type = "CPU_UTILIZATION", operator = "GT", threshold = 70 }
    }
  }

  expect_failures = [var.scaling_policies]
}

run "rejects_scaling_without_scale_out" {
  command = plan

  variables {
    ignore_size_changes = true
    min_size            = 1
    max_size            = 4
    scaling_policies = {
      in = { value = -1, metric_type = "CPU_UTILIZATION", operator = "LT", threshold = 20 }
    }
  }

  expect_failures = [var.scaling_policies]
}

run "rejects_pending_duration_format" {
  command = plan

  variables {
    ignore_size_changes = true
    min_size            = 1
    max_size            = 4
    scaling_policies = {
      out = { value = 1, metric_type = "CPU_UTILIZATION", operator = "GT", threshold = 70, pending_duration = "5m" }
      in  = { value = -1, metric_type = "CPU_UTILIZATION", operator = "LT", threshold = 20 }
    }
  }

  expect_failures = [var.scaling_policies]
}

run "rejects_pending_duration_too_short" {
  command = plan

  variables {
    ignore_size_changes = true
    min_size            = 1
    max_size            = 4
    scaling_policies = {
      out = { value = 1, metric_type = "CPU_UTILIZATION", operator = "GT", threshold = 70, pending_duration = "PT1M" }
      in  = { value = -1, metric_type = "CPU_UTILIZATION", operator = "LT", threshold = 20 }
    }
  }

  expect_failures = [var.scaling_policies]
}

run "rejects_fractional_min_size" {
  command = plan

  variables {
    ignore_size_changes = true
    min_size            = 0.5
    max_size            = 4
    scaling_policies = {
      out = { value = 1, metric_type = "CPU_UTILIZATION", operator = "GT", threshold = 70 }
      in  = { value = -1, metric_type = "CPU_UTILIZATION", operator = "LT", threshold = 20 }
    }
  }

  expect_failures = [var.min_size]
}

run "rejects_fractional_max_size" {
  command = plan

  variables {
    ignore_size_changes = true
    min_size            = 1
    max_size            = 4.5
    scaling_policies = {
      out = { value = 1, metric_type = "CPU_UTILIZATION", operator = "GT", threshold = 70 }
      in  = { value = -1, metric_type = "CPU_UTILIZATION", operator = "LT", threshold = 20 }
    }
  }

  expect_failures = [var.max_size]
}

run "rejects_negative_schedule_size" {
  command = plan

  variables {
    ignore_size_changes = true
    schedules           = { a = { expression = "0 0 7 ? * * *", size = -1 } }
  }

  expect_failures = [var.schedules]
}

run "rejects_zero_scaling_value" {
  command = plan

  variables {
    ignore_size_changes = true
    min_size            = 1
    max_size            = 4
    scaling_policies    = { cpu-high = { value = 0, metric_type = "CPU_UTILIZATION", operator = "GT", threshold = 70 } }
  }

  expect_failures = [var.scaling_policies]
}

run "rejects_mixed_metric_and_query" {
  command = plan

  variables {
    ignore_size_changes = true
    min_size            = 1
    max_size            = 4
    scaling_policies    = { cpu-high = { value = 1, metric_type = "CPU_UTILIZATION", operator = "GT", threshold = 70, query = "x[1m].mean() > 1", namespace = "app" } }
  }

  expect_failures = [var.scaling_policies]
}

run "rejects_incomplete_metric_rule" {
  command = plan

  variables {
    ignore_size_changes = true
    min_size            = 1
    max_size            = 4
    scaling_policies    = { cpu-high = { value = 1, metric_type = "CPU_UTILIZATION", operator = "GT" } }
  }

  expect_failures = [var.scaling_policies]
}

run "rejects_query_without_namespace" {
  command = plan

  variables {
    ignore_size_changes = true
    min_size            = 1
    max_size            = 4
    scaling_policies    = { cpu-high = { value = 1, query = "x[1m].mean() > 1" } }
  }

  expect_failures = [var.scaling_policies]
}

run "rejects_metric_type" {
  command = plan

  variables {
    ignore_size_changes = true
    min_size            = 1
    max_size            = 4
    scaling_policies    = { cpu-high = { value = 1, metric_type = "DISK", operator = "GT", threshold = 70 } }
  }

  expect_failures = [var.scaling_policies]
}

run "rejects_operator" {
  command = plan

  variables {
    ignore_size_changes = true
    min_size            = 1
    max_size            = 4
    scaling_policies    = { cpu-high = { value = 1, metric_type = "CPU_UTILIZATION", operator = ">", threshold = 70 } }
  }

  expect_failures = [var.scaling_policies]
}

run "rejects_cool_down" {
  command = plan

  variables {
    cool_down_in_seconds = 60
  }

  expect_failures = [var.cool_down_in_seconds]
}

run "rejects_schedule_size_and_action" {
  command = plan

  variables {
    ignore_size_changes = true
    schedules           = { a = { expression = "0 0 7 ? * * *", size = 1, action = "STOP" } }
  }

  expect_failures = [var.schedules]
}

run "rejects_schedule_without_target" {
  command = plan

  variables {
    schedules = { a = { expression = "0 0 7 ? * * *" } }
  }

  expect_failures = [var.schedules]
}

run "rejects_schedule_action" {
  command = plan

  variables {
    schedules = { a = { expression = "0 0 7 ? * * *", action = "PAUSE" } }
  }

  expect_failures = [var.schedules]
}

run "rejects_unix_cron" {
  command = plan

  variables {
    schedules = { a = { expression = "0 7 * * 1", action = "STOP" } }
  }

  expect_failures = [var.schedules]
}

run "rejects_schedule_seconds" {
  command = plan

  variables {
    schedules = { a = { expression = "5 0 7 ? * * *", action = "STOP" } }
  }

  expect_failures = [var.schedules]
}

run "rejects_missing_image" {
  command = plan

  variables {
    image_id = null
  }

  expect_failures = [oci_core_instance_configuration.this]
}

run "rejects_flex_without_ocpus" {
  command = plan

  variables {
    shape_config = {}
  }

  expect_failures = [oci_core_instance_configuration.this]
}

run "rejects_cpu_rule_without_monitoring" {
  command = plan

  variables {
    ignore_size_changes    = true
    min_size               = 1
    max_size               = 4
    scaling_policies       = { cpu-high = { value = 1, metric_type = "CPU_UTILIZATION", operator = "GT", threshold = 70 }, scale-in = { value = -1, metric_type = "CPU_UTILIZATION", operator = "LT", threshold = 20 } }
    is_monitoring_disabled = true
  }

  expect_failures = [oci_core_instance_configuration.this]
}

run "rejects_missing_instance_configuration" {
  command = plan

  variables {
    create_instance_configuration = false
  }

  expect_failures = [oci_core_instance_pool.this]
}

run "rejects_missing_instance_configuration_ignore_size" {
  command = plan

  variables {
    create_instance_configuration = false
    ignore_size_changes           = true
  }

  expect_failures = [oci_core_instance_pool.ignore_size]
}

run "rejects_scaling_with_managed_size" {
  command = plan

  variables {
    ignore_size_changes = false
    min_size            = 1
    max_size            = 4
    scaling_policies    = { cpu-high = { value = 1, metric_type = "CPU_UTILIZATION", operator = "GT", threshold = 70 }, scale-in = { value = -1, metric_type = "CPU_UTILIZATION", operator = "LT", threshold = 20 } }
  }

  expect_failures = [oci_core_instance_pool.this]
}

run "rejects_sized_schedule_with_managed_size" {
  command = plan

  variables {
    schedules = { a = { expression = "0 0 7 ? * * *", size = 2 } }
  }

  expect_failures = [oci_core_instance_pool.this]
}

run "rejects_scaling_policies_with_schedules" {
  command = plan

  variables {
    ignore_size_changes = true
    min_size            = 1
    max_size            = 4
    scaling_policies    = { cpu-high = { value = 1, metric_type = "CPU_UTILIZATION", operator = "GT", threshold = 70 }, scale-in = { value = -1, metric_type = "CPU_UTILIZATION", operator = "LT", threshold = 20 } }
    schedules           = { a = { expression = "0 0 7 ? * * *", action = "STOP" } }
  }

  expect_failures = [oci_autoscaling_auto_scaling_configuration.this]
}

run "rejects_scaling_without_limits" {
  command = plan

  variables {
    ignore_size_changes = true
    scaling_policies    = { cpu-high = { value = 1, metric_type = "CPU_UTILIZATION", operator = "GT", threshold = 70 }, scale-in = { value = -1, metric_type = "CPU_UTILIZATION", operator = "LT", threshold = 20 } }
  }

  expect_failures = [oci_autoscaling_auto_scaling_configuration.this]
}

run "rejects_size_outside_limits" {
  command = plan

  variables {
    ignore_size_changes = true
    min_size            = 1
    max_size            = 4
    scaling_policies    = { cpu-high = { value = 1, metric_type = "CPU_UTILIZATION", operator = "GT", threshold = 70 }, scale-in = { value = -1, metric_type = "CPU_UTILIZATION", operator = "LT", threshold = 20 } }
    size                = 5
  }

  expect_failures = [oci_autoscaling_auto_scaling_configuration.this]
}

# --- applied last, so its state does not affect the plans above --------------

run "metric_autoscaling" {
  command = apply # rules is a set: only known after apply

  variables {
    size                = 2
    ignore_size_changes = true
    min_size            = 1
    max_size            = 4
    scaling_policies = {
      cpu-high = { value = 1, metric_type = "CPU_UTILIZATION", operator = "GT", threshold = 70 }
      queue    = { value = -1, query = "QueueDepth[1m].mean() < 1", namespace = "app", pending_duration = "PT5M" }
    }
  }

  assert {
    condition     = length(oci_autoscaling_auto_scaling_configuration.this[0].policies) == 1 && oci_autoscaling_auto_scaling_configuration.this[0].policies[0].policy_type == "threshold" && length(oci_autoscaling_auto_scaling_configuration.this[0].policies[0].rules) == 2 && oci_autoscaling_auto_scaling_configuration.this[0].policies[0].display_name == "scaling-policies"
    error_message = "All rules must go into one threshold policy, named independently of var.name (a new name would reset the pool)."
  }

  assert {
    condition     = oci_autoscaling_auto_scaling_configuration.this[0].policies[0].capacity[0].initial == 2 && oci_autoscaling_auto_scaling_configuration.this[0].policies[0].capacity[0].min == 1 && oci_autoscaling_auto_scaling_configuration.this[0].policies[0].capacity[0].max == 4
    error_message = "Capacity must come from size, min_size and max_size."
  }

  assert {
    condition     = oci_autoscaling_auto_scaling_configuration.this[0].cool_down_in_seconds == 300 && oci_autoscaling_auto_scaling_configuration.this[0].is_enabled && oci_autoscaling_auto_scaling_configuration.this[0].auto_scaling_resources[0].type == "instancePool"
    error_message = "Cooldown must default to 300 on an enabled configuration."
  }

  assert {
    condition     = one([for r in oci_autoscaling_auto_scaling_configuration.this[0].policies[0].rules : r if r.display_name == "cpu-high"]).metric[0].metric_source == "COMPUTE_AGENT" && one([for r in oci_autoscaling_auto_scaling_configuration.this[0].policies[0].rules : r if r.display_name == "cpu-high"]).metric[0].threshold[0].value == 70 && one([for r in oci_autoscaling_auto_scaling_configuration.this[0].policies[0].rules : r if r.display_name == "cpu-high"]).action[0].value == 1
    error_message = "A CPU rule must map to a COMPUTE_AGENT metric with a threshold."
  }

  assert {
    condition     = one([for r in oci_autoscaling_auto_scaling_configuration.this[0].policies[0].rules : r if r.display_name == "queue"]).metric[0].metric_source == "CUSTOM_QUERY" && one([for r in oci_autoscaling_auto_scaling_configuration.this[0].policies[0].rules : r if r.display_name == "queue"]).metric[0].metric_compartment_id == var.compartment_id && length(one([for r in oci_autoscaling_auto_scaling_configuration.this[0].policies[0].rules : r if r.display_name == "queue"]).metric[0].threshold) == 0
    error_message = "A query rule must map to CUSTOM_QUERY in the module compartment, with no threshold."
  }
}

# A changed launch setting replaces the instance configuration, so its ID is unknown
# during the plan. The pool ID must stay known: otherwise the autoscaling
# configuration is replaced too, which resets the pool to its initial size.
# The assertion cannot be evaluated, and fails, when the ID is unknown.
# (Not tested with image_id: mocks do not know which arguments force replacement.)
run "launch_change_keeps_the_autoscaling_configuration" {
  command = plan

  variables {
    shape_config        = { ocpus = 2, memory_in_gbs = 16 }
    size                = 2
    ignore_size_changes = true
    min_size            = 1
    max_size            = 4
    scaling_policies = {
      cpu-high = { value = 1, metric_type = "CPU_UTILIZATION", operator = "GT", threshold = 70 }
      queue    = { value = -1, query = "QueueDepth[1m].mean() < 1", namespace = "app", pending_duration = "PT5M" }
    }
  }

  assert {
    condition     = oci_autoscaling_auto_scaling_configuration.this[0].auto_scaling_resources[0].id != ""
    error_message = "The pool ID must stay known when the instance configuration is replaced."
  }
}
