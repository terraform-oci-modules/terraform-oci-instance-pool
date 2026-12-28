locals {
  create_instance_configuration = var.create && var.create_instance_configuration

  instance_configuration_id = var.create_instance_configuration ? one(oci_core_instance_configuration.this[*].id) : var.instance_configuration_id

  # Whichever pool exists. Not try(): it makes the whole pool unknown when one
  # attribute is, and an unknown pool ID replaces the autoscaling configuration.
  pool = one(concat(oci_core_instance_pool.this, oci_core_instance_pool.ignore_size))

  shape_is_flex = endswith(var.shape, ".Flex")

  metadata = merge(
    var.extended_metadata,
    var.ssh_authorized_keys != null ? { ssh_authorized_keys = var.ssh_authorized_keys } : {},
    var.user_data != null ? { user_data = var.user_data } : {},
  )

  # Resolve availability domain numbers (1/2/3) to the tenancy-specific names.
  placement_configurations = [
    for p in var.placement_configurations : merge(p, {
      availability_domain = data.oci_identity_availability_domains.this.availability_domains[p.availability_domain - 1].name
    })
  ]

  create_autoscaling = length(var.scaling_policies) + length(var.schedules) > 0
  autoscaling_resizes_pool = length(var.scaling_policies) > 0 || anytrue([
    for s in values(var.schedules) : s.size != null
  ])
}

data "oci_identity_availability_domains" "this" {
  compartment_id = var.compartment_id
}

################################################################################
# Instance Configuration
################################################################################

# The provider keeps the old value of a launch setting that is removed from the
# configuration and plans no change. Replacing the instance configuration
# whenever one of these optional settings changes makes removal work.
# shortcut: if that replacement fails, the next plan no longer knows a setting was
# removed. Then run apply with -replace on the instance configuration.
resource "terraform_data" "launch_settings" {
  count = local.create_instance_configuration ? 1 : 0

  input = {
    shape_config            = var.shape_config
    boot_volume             = var.boot_volume
    block_volumes           = var.block_volumes
    nsg_ids                 = var.nsg_ids
    cloud_agent_plugins     = var.cloud_agent_plugins
    capacity_reservation_id = var.capacity_reservation_id
    # Key names only: the values can be secret.
    metadata_keys = nonsensitive(keys(local.metadata))
  }
}

resource "oci_core_instance_configuration" "this" {
  count = local.create_instance_configuration ? 1 : 0

  compartment_id = var.compartment_id
  display_name   = var.name

  instance_details {
    instance_type = "compute"

    launch_details {
      compartment_id                      = var.compartment_id
      shape                               = var.shape
      metadata                            = local.metadata
      capacity_reservation_id             = var.capacity_reservation_id
      is_pv_encryption_in_transit_enabled = var.is_pv_encryption_in_transit_enabled

      dynamic "shape_config" {
        for_each = local.shape_is_flex ? [var.shape_config] : []
        content {
          ocpus                     = shape_config.value.ocpus
          memory_in_gbs             = shape_config.value.memory_in_gbs
          baseline_ocpu_utilization = shape_config.value.baseline_ocpu_utilization
        }
      }

      source_details {
        source_type             = "image"
        image_id                = var.image_id
        boot_volume_size_in_gbs = var.boot_volume.size_in_gbs
        boot_volume_vpus_per_gb = var.boot_volume.vpus_per_gb
        kms_key_id              = var.boot_volume.kms_key_id
      }

      # The subnet comes from the pool's placement configurations.
      create_vnic_details {
        assign_public_ip       = var.assign_public_ip # the provider sends true when unset
        nsg_ids                = var.nsg_ids
        skip_source_dest_check = !var.source_dest_check
      }

      agent_config {
        is_monitoring_disabled = var.is_monitoring_disabled
        is_management_disabled = var.is_management_disabled

        dynamic "plugins_config" {
          for_each = var.cloud_agent_plugins
          content {
            name          = plugins_config.key
            desired_state = plugins_config.value
          }
        }
      }

      availability_config {
        recovery_action = var.recovery_action
      }

      instance_options {
        are_legacy_imds_endpoints_disabled = var.metadata_options.is_http_tokens_enabled
      }

      freeform_tags = merge({ "Name" = var.name }, var.tags, var.instance_tags)
      defined_tags  = merge(var.defined_tags, var.instance_defined_tags)
    }

    dynamic "block_volumes" {
      for_each = var.block_volumes
      content {
        create_details {
          compartment_id   = var.compartment_id
          display_name     = block_volumes.key
          size_in_gbs      = block_volumes.value.size_in_gbs
          vpus_per_gb      = block_volumes.value.vpus_per_gb
          kms_key_id       = block_volumes.value.kms_key_id
          backup_policy_id = block_volumes.value.backup_policy_id
        }
        attach_details {
          type                                = block_volumes.value.attachment_type
          display_name                        = block_volumes.key
          is_pv_encryption_in_transit_enabled = block_volumes.value.attachment_type == "paravirtualized" ? var.is_pv_encryption_in_transit_enabled : null
        }
      }
    }
  }

  freeform_tags = merge({ "Name" = var.name }, var.tags)
  defined_tags  = var.defined_tags

  lifecycle {
    # OCI refuses to delete a configuration that a pool still uses.
    create_before_destroy = true
    replace_triggered_by  = [terraform_data.launch_settings]
    ignore_changes        = [defined_tags, freeform_tags]

    precondition {
      condition     = var.image_id != null
      error_message = "image_id is required when the module creates the instance configuration."
    }
    precondition {
      condition     = !local.shape_is_flex || var.shape_config.ocpus != null
      error_message = "shape_config.ocpus is required for the flexible shape ${var.shape}."
    }
    precondition {
      condition     = !var.is_monitoring_disabled || alltrue([for r in values(var.scaling_policies) : r.metric_type == null])
      error_message = "CPU and memory scaling_policies read metrics from the cloud agent: is_monitoring_disabled must be false."
    }
  }
}

################################################################################
# Instance Pool - standard (Terraform manages the size)
################################################################################

resource "oci_core_instance_pool" "this" {
  count = var.create && !var.ignore_size_changes ? 1 : 0

  compartment_id                  = var.compartment_id
  display_name                    = var.name
  instance_configuration_id       = local.instance_configuration_id
  size                            = var.size
  instance_display_name_formatter = var.instance_display_name_formatter
  instance_hostname_formatter     = var.instance_hostname_formatter

  dynamic "placement_configurations" {
    for_each = local.placement_configurations
    content {
      availability_domain = placement_configurations.value.availability_domain
      fault_domains       = placement_configurations.value.fault_domains

      primary_vnic_subnets {
        subnet_id        = placement_configurations.value.subnet_id
        is_assign_ipv6ip = placement_configurations.value.assign_ipv6ip
      }
    }
  }

  dynamic "load_balancers" {
    for_each = var.load_balancers
    content {
      load_balancer_id = load_balancers.value.load_balancer_id
      backend_set_name = load_balancers.value.backend_set_name
      port             = load_balancers.value.port
      vnic_selection   = load_balancers.value.vnic_selection
    }
  }

  dynamic "lifecycle_management" {
    for_each = var.pre_termination_action[*]
    content {
      lifecycle_actions {
        pre_termination {
          is_enabled = lifecycle_management.value.is_enabled
          timeout    = lifecycle_management.value.timeout
          on_timeout {
            preserve_boot_volume_mode  = lifecycle_management.value.preserve_boot_volume_mode
            preserve_block_volume_mode = lifecycle_management.value.preserve_block_volume_mode
          }
        }
      }
    }
  }

  freeform_tags = merge({ "Name" = var.name }, var.tags)
  defined_tags  = var.defined_tags

  timeouts {
    create = var.timeouts.create
    update = var.timeouts.update
    delete = var.timeouts.delete
  }

  lifecycle {
    ignore_changes = [defined_tags, freeform_tags]

    precondition {
      condition     = var.create_instance_configuration || var.instance_configuration_id != null
      error_message = "instance_configuration_id is required when create_instance_configuration = false."
    }
    precondition {
      condition     = !local.autoscaling_resizes_pool
      error_message = "scaling_policies and schedules with a size change the pool size, so ignore_size_changes must be true. On an existing pool, move it in the state first or it is replaced: see \"Autoscaling\" in the README."
    }
  }
}

################################################################################
# Instance Pool - size changes ignored (autoscaling manages the size)
################################################################################

resource "oci_core_instance_pool" "ignore_size" {
  count = var.create && var.ignore_size_changes ? 1 : 0

  compartment_id                  = var.compartment_id
  display_name                    = var.name
  instance_configuration_id       = local.instance_configuration_id
  size                            = var.size
  instance_display_name_formatter = var.instance_display_name_formatter
  instance_hostname_formatter     = var.instance_hostname_formatter

  dynamic "placement_configurations" {
    for_each = local.placement_configurations
    content {
      availability_domain = placement_configurations.value.availability_domain
      fault_domains       = placement_configurations.value.fault_domains

      primary_vnic_subnets {
        subnet_id        = placement_configurations.value.subnet_id
        is_assign_ipv6ip = placement_configurations.value.assign_ipv6ip
      }
    }
  }

  dynamic "load_balancers" {
    for_each = var.load_balancers
    content {
      load_balancer_id = load_balancers.value.load_balancer_id
      backend_set_name = load_balancers.value.backend_set_name
      port             = load_balancers.value.port
      vnic_selection   = load_balancers.value.vnic_selection
    }
  }

  dynamic "lifecycle_management" {
    for_each = var.pre_termination_action[*]
    content {
      lifecycle_actions {
        pre_termination {
          is_enabled = lifecycle_management.value.is_enabled
          timeout    = lifecycle_management.value.timeout
          on_timeout {
            preserve_boot_volume_mode  = lifecycle_management.value.preserve_boot_volume_mode
            preserve_block_volume_mode = lifecycle_management.value.preserve_block_volume_mode
          }
        }
      }
    }
  }

  freeform_tags = merge({ "Name" = var.name }, var.tags)
  defined_tags  = var.defined_tags

  timeouts {
    create = var.timeouts.create
    update = var.timeouts.update
    delete = var.timeouts.delete
  }

  lifecycle {
    ignore_changes = [defined_tags, freeform_tags, size]

    precondition {
      condition     = var.create_instance_configuration || var.instance_configuration_id != null
      error_message = "instance_configuration_id is required when create_instance_configuration = false."
    }
  }
}

################################################################################
# Autoscaling
################################################################################

resource "oci_autoscaling_auto_scaling_configuration" "this" {
  count = var.create && local.create_autoscaling ? 1 : 0

  compartment_id       = var.compartment_id
  display_name         = var.name
  is_enabled           = var.is_autoscaling_enabled
  cool_down_in_seconds = var.cool_down_in_seconds

  auto_scaling_resources {
    id   = local.pool.id
    type = "instancePool"
  }

  # OCI allows one metric-based policy, so every scaling rule goes into it.
  dynamic "policies" {
    for_each = length(var.scaling_policies) > 0 ? [1] : []
    content {
      policy_type  = "threshold"
      display_name = "scaling-policies" # not var.name: a change here recreates the configuration
      is_enabled   = true

      capacity {
        initial = var.size
        min     = var.min_size
        max     = var.max_size
      }

      dynamic "rules" {
        for_each = var.scaling_policies
        content {
          display_name = rules.key

          action {
            type  = "CHANGE_COUNT_BY"
            value = rules.value.value
          }

          metric {
            metric_source         = rules.value.query != null ? "CUSTOM_QUERY" : "COMPUTE_AGENT"
            pending_duration      = rules.value.pending_duration
            metric_type           = rules.value.metric_type
            query                 = rules.value.query
            namespace             = rules.value.namespace
            resource_group        = rules.value.resource_group
            metric_compartment_id = rules.value.query != null ? coalesce(rules.value.metric_compartment_id, var.compartment_id) : null

            dynamic "threshold" {
              for_each = rules.value.query == null ? [1] : []
              content {
                operator = rules.value.operator
                value    = rules.value.threshold
              }
            }
          }
        }
      }
    }
  }

  dynamic "policies" {
    for_each = var.schedules
    content {
      policy_type  = "scheduled"
      display_name = policies.key
      is_enabled   = policies.value.is_enabled

      execution_schedule {
        type       = "cron"
        expression = policies.value.expression
        timezone   = "UTC" # the only value OCI accepts
      }

      dynamic "capacity" {
        for_each = policies.value.size[*]
        content {
          initial = capacity.value
        }
      }

      dynamic "resource_action" {
        for_each = policies.value.action[*]
        content {
          action_type = "power"
          action      = resource_action.value
        }
      }
    }
  }

  freeform_tags = merge({ "Name" = var.name }, var.tags)
  defined_tags  = var.defined_tags

  lifecycle {
    ignore_changes = [defined_tags, freeform_tags]

    precondition {
      condition     = length(var.scaling_policies) == 0 || length(var.schedules) == 0
      error_message = "scaling_policies and schedules cannot be combined: OCI allows one autoscaling configuration per pool, with either one metric-based policy or schedules."
    }
    precondition {
      condition     = length(var.scaling_policies) == 0 || (var.min_size != null && var.max_size != null)
      error_message = "min_size and max_size are required with scaling_policies."
    }
    precondition {
      condition     = length(var.scaling_policies) == 0 || (coalesce(var.min_size, var.size) <= var.size && var.size <= coalesce(var.max_size, var.size))
      error_message = "size must be between min_size and max_size."
    }
  }
}
