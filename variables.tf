################################################################################
# Core / Control
################################################################################

variable "create" {
  description = "Controls if resources should be created (master switch - affects all resources)"
  type        = bool
  default     = true
  nullable    = false
}

variable "name" {
  description = "Display name of the instance pool, its instance configuration and its autoscaling configuration"
  type        = string
}

variable "compartment_id" {
  description = "The OCID of the compartment where all resources will be created"
  type        = string

  validation {
    condition     = can(regex("^ocid1\\.(compartment|tenancy)\\.", var.compartment_id))
    error_message = "compartment_id must be a valid OCI OCID starting with ocid1.compartment or ocid1.tenancy."
  }
}

variable "tags" {
  description = "A map of freeform tags to add to all resources and to the instances the pool launches"
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "defined_tags" {
  description = "A map of defined tags (namespace.key = value) to add to all resources and to the instances the pool launches"
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "timeouts" {
  description = "Timeouts for instance pool create, update and delete (e.g. \"30m\"). The provider default is 1h each"
  type = object({
    create = optional(string)
    update = optional(string)
    delete = optional(string)
  })
  default  = {}
  nullable = false
}

################################################################################
# Instance Configuration
################################################################################

variable "create_instance_configuration" {
  description = "Whether to create the instance configuration. Set to false to use an existing one with `instance_configuration_id`; the launch settings (image, shape, volumes, ...) are then ignored"
  type        = bool
  default     = true
  nullable    = false
}

variable "instance_configuration_id" {
  description = "OCID of an existing instance configuration. Required when `create_instance_configuration = false`"
  type        = string
  default     = null
}

variable "image_id" {
  description = "OCID of the image the instances boot from. Required when the module creates the instance configuration"
  type        = string
  default     = null
}

variable "shape" {
  description = "Shape of the instances. Shapes ending in `.Flex` also need `shape_config`"
  type        = string
  default     = "VM.Standard.E4.Flex"
  nullable    = false
}

variable "shape_config" {
  description = <<-EOT
    OCPUs and memory for flexible shapes. Ignored for fixed shapes.

      ocpus                     : number of OCPUs. Required for a flexible shape.
      memory_in_gbs             : memory in GB. OCI picks a default when null.
      baseline_ocpu_utilization : BASELINE_1_1 (not burstable), BASELINE_1_2 or
                                  BASELINE_1_8.
  EOT
  type = object({
    ocpus                     = optional(number)
    memory_in_gbs             = optional(number)
    baseline_ocpu_utilization = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["BASELINE_1_1", "BASELINE_1_2", "BASELINE_1_8"], coalesce(var.shape_config.baseline_ocpu_utilization, "BASELINE_1_1"))
    error_message = "shape_config.baseline_ocpu_utilization must be BASELINE_1_1, BASELINE_1_2 or BASELINE_1_8."
  }
}

variable "boot_volume" {
  description = <<-EOT
    Boot volume of each instance.

      size_in_gbs : size in GB. The image's size when null.
      vpus_per_gb : performance level: 10 balanced, 20 higher performance,
                    30 to 120 ultra high performance.
      kms_key_id  : OCID of the Vault key that encrypts the volume. Oracle-managed
                    key when null.
  EOT
  type = object({
    size_in_gbs = optional(number)
    vpus_per_gb = optional(number)
    kms_key_id  = optional(string)
  })
  default  = {}
  nullable = false
}

variable "block_volumes" {
  description = <<-EOT
    Map of block volumes to create and attach to **each** instance. The key is
    the volume's display name.

      size_in_gbs      : size in GB.
      vpus_per_gb      : 0 lower cost, 10 balanced (default), 20 higher
                         performance, 30 to 120 ultra high performance.
      attachment_type  : paravirtualized (default) or iscsi.
      kms_key_id       : OCID of the Vault key that encrypts the volume.
      backup_policy_id : OCID of a volume backup policy.
  EOT
  type = map(object({
    size_in_gbs      = number
    vpus_per_gb      = optional(number, 10)
    attachment_type  = optional(string, "paravirtualized")
    kms_key_id       = optional(string)
    backup_policy_id = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for v in values(var.block_volumes) : contains(["paravirtualized", "iscsi"], v.attachment_type)])
    error_message = "block_volumes[*].attachment_type must be paravirtualized or iscsi."
  }
}

variable "assign_public_ip" {
  description = "Whether each instance gets an ephemeral public IP. Needs a public subnet"
  type        = bool
  default     = false
  nullable    = false
}

variable "nsg_ids" {
  description = "OCIDs of existing network security groups to attach to the primary VNIC of each instance. The module never creates NSGs"
  type        = list(string)
  default     = []
  nullable    = false
}

variable "source_dest_check" {
  description = "Whether the source/destination check is on for the primary VNIC. Set to false for instances that route or NAT traffic"
  type        = bool
  default     = true
  nullable    = false
}

variable "ssh_authorized_keys" {
  description = "SSH public keys to install on each instance, one per line"
  type        = string
  default     = null
  sensitive   = true
}

variable "user_data" {
  description = "Base64-encoded cloud-init user data. Use `base64encode()` on the script"
  type        = string
  default     = null
}

variable "extended_metadata" {
  description = "Extra key-value pairs merged into the instance metadata, next to `ssh_authorized_keys` and `user_data`"
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "metadata_options" {
  description = "Instance metadata service options. `is_http_tokens_enabled` (default true) allows only the token-based v2 endpoints and turns the legacy v1 endpoints off"
  type = object({
    is_http_tokens_enabled = optional(bool, true)
  })
  default  = {}
  nullable = false
}

variable "is_pv_encryption_in_transit_enabled" {
  description = "Whether traffic between the instances and their paravirtualized boot and block volumes is encrypted"
  type        = bool
  default     = true
  nullable    = false
}

variable "is_monitoring_disabled" {
  description = "Whether to turn off the cloud agent's monitoring plugins. CPU and memory `scaling_policies` need them on"
  type        = bool
  default     = false
  nullable    = false
}

variable "is_management_disabled" {
  description = "Whether to turn off the cloud agent's management plugins"
  type        = bool
  default     = false
  nullable    = false
}

variable "cloud_agent_plugins" {
  description = "Map of cloud agent plugin name (as OCI spells it, e.g. `\"Bastion\"`) to `ENABLED` or `DISABLED`. List the names an image offers with `oci instance-agent available-plugins get`"
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for v in values(var.cloud_agent_plugins) : contains(["ENABLED", "DISABLED"], v)])
    error_message = "cloud_agent_plugins values must be ENABLED or DISABLED."
  }
}

variable "recovery_action" {
  description = "State of an instance after OCI infrastructure maintenance: `RESTORE_INSTANCE` (as it was before) or `STOP_INSTANCE`"
  type        = string
  default     = "RESTORE_INSTANCE"
  nullable    = false

  validation {
    condition     = contains(["RESTORE_INSTANCE", "STOP_INSTANCE"], var.recovery_action)
    error_message = "recovery_action must be RESTORE_INSTANCE or STOP_INSTANCE."
  }
}

variable "capacity_reservation_id" {
  description = "OCID of the compute capacity reservation to launch the instances in"
  type        = string
  default     = null
}

variable "instance_tags" {
  description = "Additional freeform tags for the instances only"
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "instance_defined_tags" {
  description = "Additional defined tags for the instances only"
  type        = map(string)
  default     = {}
  nullable    = false
}

################################################################################
# Instance Pool
################################################################################

variable "placement_configurations" {
  description = <<-EOT
    Where the pool places its instances: one entry per availability domain. To
    spread over several availability domains with one regional subnet, repeat the
    subnet in each entry.

      availability_domain : 1, 2 or 3. The module looks the full name up.
      subnet_id           : OCID of the subnet for the primary VNIC.
      fault_domains       : e.g. ["FAULT-DOMAIN-1", "FAULT-DOMAIN-2"]. OCI makes a
                            best effort over all of them when null. Once set,
                            removing it changes nothing: list all three instead.
      assign_ipv6ip       : also assign an IPv6 address from the subnet.
  EOT
  type = list(object({
    availability_domain = number
    subnet_id           = string
    fault_domains       = optional(list(string))
    assign_ipv6ip       = optional(bool, false)
  }))

  validation {
    condition     = length(var.placement_configurations) > 0
    error_message = "placement_configurations needs at least one entry."
  }
  validation {
    condition     = alltrue([for p in var.placement_configurations : contains([1, 2, 3], p.availability_domain)])
    error_message = "placement_configurations[*].availability_domain must be 1, 2 or 3."
  }
  validation {
    condition     = length(distinct(var.placement_configurations[*].availability_domain)) == length(var.placement_configurations)
    error_message = "placement_configurations accepts one entry per availability domain."
  }
  validation {
    condition     = alltrue(flatten([for p in var.placement_configurations : [for f in coalesce(p.fault_domains, []) : contains(["FAULT-DOMAIN-1", "FAULT-DOMAIN-2", "FAULT-DOMAIN-3"], f)]]))
    error_message = "placement_configurations[*].fault_domains entries must be FAULT-DOMAIN-1, FAULT-DOMAIN-2 or FAULT-DOMAIN-3."
  }
  validation {
    condition     = alltrue([for p in var.placement_configurations : length(coalesce(p.fault_domains, ["any"])) > 0])
    error_message = "placement_configurations[*].fault_domains cannot be empty (an OCI limit). Leave it out, or list all three."
  }
}

variable "size" {
  description = "Number of instances in the pool. With `scaling_policies`, the number autoscaling starts from"
  type        = number
  default     = 1
  nullable    = false

  validation {
    condition     = var.size >= 0 && floor(var.size) == var.size
    error_message = "size must be a whole number, 0 or more."
  }
}

variable "ignore_size_changes" {
  description = <<-EOT
    Whether Terraform leaves the pool size alone after creation. Must be true when
    autoscaling changes the size; otherwise every apply would undo it.

    Changing this on an existing pool **replaces the pool**, unless you move it in
    the state first (see "Autoscaling" in the README).
  EOT
  type        = bool
  default     = false
  nullable    = false
}

variable "instance_display_name_formatter" {
  description = "Pattern for the display names of new instances. Must contain the token `$${launchCount}`, written `$$${launchCount}` in Terraform. Once set, it can be changed but not removed"
  type        = string
  default     = null

  validation {
    condition     = strcontains(coalesce(var.instance_display_name_formatter, "$${launchCount}"), "$${launchCount}")
    error_message = "instance_display_name_formatter must contain the token $${launchCount} (written with a double $ in Terraform)."
  }
}

variable "instance_hostname_formatter" {
  description = "Pattern for the host names of new instances. Must contain the token `$${launchCount}`, written `$$${launchCount}` in Terraform. Once set, it can be changed but not removed"
  type        = string
  default     = null

  validation {
    condition     = strcontains(coalesce(var.instance_hostname_formatter, "$${launchCount}"), "$${launchCount}")
    error_message = "instance_hostname_formatter must contain the token $${launchCount} (written with a double $ in Terraform)."
  }
}

variable "load_balancers" {
  description = <<-EOT
    Map of load balancer or network load balancer backend sets the pool registers
    its instances with. The key is a Terraform key only.

      load_balancer_id : OCID of the load balancer or network load balancer.
      backend_set_name : name of an existing backend set on it.
      port             : port the instances listen on.
      vnic_selection   : PrimaryVnic (default), or the display name of a secondary
                         VNIC in an existing instance configuration.
  EOT
  type = map(object({
    load_balancer_id = string
    backend_set_name = string
    port             = number
    vnic_selection   = optional(string, "PrimaryVnic")
  }))
  default  = {}
  nullable = false
}

variable "pre_termination_action" {
  description = <<-EOT
    Holds an instance before the pool terminates it, so it can drain or save its
    data. To turn it off again set `is_enabled = false`: removing the input leaves
    the setting as it was.

      is_enabled                 : default true.
      timeout                    : seconds to wait, 0 to 7200.
      preserve_boot_volume_mode  : DELETE_ALWAYS (default), PRESERVE_ON_TIMEOUT or
                                   PRESERVE_ALWAYS.
      preserve_block_volume_mode : same values and default.
  EOT
  type = object({
    is_enabled                 = optional(bool, true)
    timeout                    = number
    preserve_boot_volume_mode  = optional(string, "DELETE_ALWAYS")
    preserve_block_volume_mode = optional(string, "DELETE_ALWAYS")
  })
  default = null

  validation {
    condition     = alltrue([for a in var.pre_termination_action[*] : a.timeout >= 0 && a.timeout <= 7200])
    error_message = "pre_termination_action.timeout must be between 0 and 7200 seconds."
  }
  validation {
    condition = alltrue(flatten([for a in var.pre_termination_action[*] : [
      for m in [a.preserve_boot_volume_mode, a.preserve_block_volume_mode] : contains(["DELETE_ALWAYS", "PRESERVE_ON_TIMEOUT", "PRESERVE_ALWAYS"], m)
    ]]))
    error_message = "pre_termination_action preserve modes must be DELETE_ALWAYS, PRESERVE_ON_TIMEOUT or PRESERVE_ALWAYS."
  }
}

################################################################################
# Autoscaling
################################################################################

variable "scaling_policies" {
  description = <<-EOT
    Map of metric rules that change the pool size between `min_size` and
    `max_size`. The key is the rule's name. OCI requires at least one rule that
    scales out and one that scales in. Cannot be combined with `schedules` (an OCI
    limit). Needs `ignore_size_changes = true`.

      value            : instances to add (positive) or remove (negative).
      pending_duration : how long the condition must hold, in whole
                         minutes: PT3M (default) to PT60M, or PT1H.

    For a CPU or memory rule:
      metric_type      : CPU_UTILIZATION or MEMORY_UTILIZATION.
      operator         : GT, GTE, LT or LTE.
      threshold        : percentage to compare with.

    For a rule on any other metric, set `query` instead:
      query                 : Monitoring Query Language expression with its own
                              threshold, e.g. "QueueDepth[1m].mean() > 100".
      namespace             : metric namespace. Required with query.
      resource_group        : metric resource group.
      metric_compartment_id : compartment of the metric. Defaults to
                              `compartment_id`.
  EOT
  type = map(object({
    value                 = number
    pending_duration      = optional(string, "PT3M")
    metric_type           = optional(string)
    operator              = optional(string)
    threshold             = optional(number)
    query                 = optional(string)
    namespace             = optional(string)
    resource_group        = optional(string)
    metric_compartment_id = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for r in values(var.scaling_policies) : r.value != 0])
    error_message = "scaling_policies[*].value must be positive (scale out) or negative (scale in), not 0."
  }
  validation {
    condition     = length(var.scaling_policies) == 0 || (anytrue([for r in values(var.scaling_policies) : r.value > 0]) && anytrue([for r in values(var.scaling_policies) : r.value < 0]))
    error_message = "scaling_policies needs at least one scale-out rule (positive value) and one scale-in rule (negative value)."
  }
  validation {
    condition     = alltrue([for r in values(var.scaling_policies) : can(regex("^PT(([3-9]|[1-5][0-9]|60)M|1H)$", coalesce(r.pending_duration, "PT3M")))])
    error_message = "scaling_policies[*].pending_duration must be PT3M to PT60M, or PT1H."
  }
  validation {
    condition = alltrue([for r in values(var.scaling_policies) :
      r.query != null
      ? r.namespace != null && r.metric_type == null && r.operator == null && r.threshold == null
      : r.namespace == null && r.resource_group == null && r.metric_compartment_id == null && r.metric_type != null && r.operator != null && r.threshold != null
    ])
    error_message = "Each scaling_policies entry sets either metric_type, operator and threshold, or query and namespace (with optional resource_group and metric_compartment_id)."
  }
  validation {
    condition     = alltrue([for r in values(var.scaling_policies) : contains(["CPU_UTILIZATION", "MEMORY_UTILIZATION"], coalesce(r.metric_type, "CPU_UTILIZATION"))])
    error_message = "scaling_policies[*].metric_type must be CPU_UTILIZATION or MEMORY_UTILIZATION."
  }
  validation {
    condition     = alltrue([for r in values(var.scaling_policies) : contains(["GT", "GTE", "LT", "LTE"], coalesce(r.operator, "GT"))])
    error_message = "scaling_policies[*].operator must be GT, GTE, LT or LTE."
  }
}

variable "min_size" {
  description = "Smallest size `scaling_policies` may shrink the pool to. Required with `scaling_policies`"
  type        = number
  default     = null

  validation {
    condition     = coalesce(var.min_size, 0) >= 0 && floor(coalesce(var.min_size, 0)) == coalesce(var.min_size, 0)
    error_message = "min_size must be a whole number, 0 or more."
  }
}

variable "max_size" {
  description = "Largest size `scaling_policies` may grow the pool to. Required with `scaling_policies`"
  type        = number
  default     = null

  validation {
    condition     = coalesce(var.max_size, 1) >= 1 && floor(coalesce(var.max_size, 1)) == coalesce(var.max_size, 1)
    error_message = "max_size must be a whole number, 1 or more."
  }
}

variable "cool_down_in_seconds" {
  description = "Minimum time between two `scaling_policies` actions. OCI does not accept less than 300"
  type        = number
  default     = 300
  nullable    = false

  validation {
    condition     = var.cool_down_in_seconds >= 300
    error_message = "cool_down_in_seconds must be 300 or more."
  }
}

variable "schedules" {
  description = <<-EOT
    Map of scheduled actions on the pool. The key is the schedule's name. Cannot
    be combined with `scaling_policies` (an OCI limit). Set exactly one of `size`
    and `action`.

      expression : Quartz cron expression, in UTC, with 0 as the seconds:
                   "<second> <minute> <hour> <day of month> <month> <day of week>
                   <year>", e.g. "0 0 8 ? * MON-FRI *".
      size       : size to scale the pool to. Needs `ignore_size_changes = true`.
      action     : START, STOP, SOFTSTOP, RESET or SOFTRESET every instance.
      is_enabled : default true.
  EOT
  type = map(object({
    expression = string
    size       = optional(number)
    action     = optional(string)
    is_enabled = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for s in values(var.schedules) : (s.size == null) != (s.action == null)])
    error_message = "Each schedules entry sets exactly one of size and action."
  }
  validation {
    condition     = alltrue([for s in values(var.schedules) : coalesce(s.size, 0) >= 0 && floor(coalesce(s.size, 0)) == coalesce(s.size, 0)])
    error_message = "schedules[*].size must be a whole number, 0 or more."
  }
  validation {
    condition     = alltrue([for s in values(var.schedules) : contains(["START", "STOP", "SOFTSTOP", "RESET", "SOFTRESET"], coalesce(s.action, "START"))])
    error_message = "schedules[*].action must be START, STOP, SOFTSTOP, RESET or SOFTRESET."
  }
  validation {
    condition     = alltrue([for s in values(var.schedules) : can(regex("^0(\\s+\\S+){5,6}$", s.expression))])
    error_message = "schedules[*].expression must be a Quartz cron expression of 6 or 7 fields whose first field (seconds) is 0."
  }
}

variable "is_autoscaling_enabled" {
  description = "Whether the autoscaling configuration is active. Set to false to pause `scaling_policies` or `schedules` without deleting them"
  type        = bool
  default     = true
  nullable    = false
}
