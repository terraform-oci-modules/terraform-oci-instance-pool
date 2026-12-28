# OCI Instance Pool Terraform Module

Terraform module which creates a **compute instance pool** on Oracle Cloud
Infrastructure (OCI): the instance configuration its instances are launched
from, the pool, its load balancer attachments, and metric-based or scheduled
autoscaling.

## Usage

```hcl
module "web" {
  source  = "terraform-oci-modules/instance-pool/oci"
  version = "~> 0.1"

  name           = "web"
  compartment_id = var.compartment_id

  image_id     = var.image_id
  shape        = "VM.Standard.E4.Flex"
  shape_config = { ocpus = 1, memory_in_gbs = 8 }
  user_data    = base64encode(file("cloud-init.sh"))

  size                = 2
  ignore_size_changes = true # autoscaling owns the size
  placement_configurations = [
    for ad in [1, 2, 3] : { availability_domain = ad, subnet_id = var.private_subnet_id }
  ]

  load_balancers = {
    web = { load_balancer_id = var.load_balancer_id, backend_set_name = "web", port = 8080 }
  }

  min_size = 2
  max_size = 6
  scaling_policies = {
    cpu-high = { value = 1, metric_type = "CPU_UTILIZATION", operator = "GT", threshold = 70 }
    cpu-low  = { value = -1, metric_type = "CPU_UTILIZATION", operator = "LT", threshold = 20 }
  }

  tags = { Terraform = "true" }
}
```

For a pool of a fixed size, leave out everything from `min_size` down and
`ignore_size_changes`.

## Changing the instance configuration

An OCI instance configuration cannot be edited. When you change the image, shape,
user data or another launch setting, the module creates a new configuration,
points the pool at it and deletes the old one.

**Running instances are not touched.** Only instances launched afterwards use the
new settings. To roll a change out, replace the instances yourself, for example
by terminating them a few at a time, or with OCI's instance pool refresh
operation. The OCI provider has no resource that starts a refresh.

`tags` and `instance_tags` are launch settings too: changing them creates a new
instance configuration.

To launch from a configuration you manage elsewhere, set
`create_instance_configuration = false` and `instance_configuration_id`.

## Autoscaling

OCI allows one autoscaling configuration per pool, holding **either** one
metric-based policy **or** up to 50 schedules:

| Input | Changes the pool | Example |
| --- | --- | --- |
| `scaling_policies` with `min_size`, `max_size` | when a metric crosses a threshold: CPU, memory, or any metric through `query` | [complete](examples/complete) |
| `schedules` | at a set time (UTC): resize it, or start / stop / reset its instances | [scheduled](examples/scheduled) |

**`ignore_size_changes` must be true** when autoscaling changes the size, or each
apply would set the pool back to `size`. The plan fails with an explanation if it
is missing. A Terraform `lifecycle` setting cannot depend on a variable, so the
module has two pool resources and this input picks one. Adding autoscaling to an
existing pool would therefore replace the pool, unless you move it first:

```bash
terraform state mv \
  'module.web.oci_core_instance_pool.this[0]' \
  'module.web.oci_core_instance_pool.ignore_size[0]'
```

**With `scaling_policies`, changing a rule, `size`, `min_size` or `max_size` resets
the pool to `size`.** OCI cannot edit policies in place, so Terraform recreates the
autoscaling configuration, and OCI then scales the pool to its initial number of
instances, which is `size`. If the pool has grown beyond that, the extra instances
are terminated. Set `size` to the current number of instances in the same apply.
Renaming the module and pausing with `is_autoscaling_enabled` do not reset it.

The old configuration is deleted before the new one is created. If OCI rejects the
new one, the pool keeps its size but has no autoscaling until an apply succeeds.

CPU and memory rules read metrics from the Oracle Cloud Agent. The image must
include it, and the instances need a route to OCI services: a service gateway,
NAT gateway or public IP. Without one, no metrics arrive and the rules never fire,
with no error anywhere. With
[terraform-oci-modules/vcn](https://registry.terraform.io/modules/terraform-oci-modules/vcn/oci),
private subnets get the service gateway route only when `enable_nat_gateway` is
true.

## Load balancers

`load_balancers` attaches the pool to existing backend sets, on a load balancer
or a network load balancer. The pool adds and removes the backends as it scales,
so leave them out of the load balancer's own configuration. With
[terraform-oci-modules/load-balancer](https://registry.terraform.io/modules/terraform-oci-modules/load-balancer/oci),
declare the backend set without `backends`.

## Network access and permissions

The module attaches existing network security groups (`nsg_ids`) and creates none.
To let the instances call OCI APIs, create a dynamic group that matches them and a
policy for it, for example with
[terraform-oci-modules/iam](https://registry.terraform.io/modules/terraform-oci-modules/iam/oci).

## Tags

`tags` become freeform tags and `defined_tags` defined tags, on every resource and
on the instances. On the pool, instance configuration and autoscaling
configuration themselves they are applied at create time and later changes are
ignored, matching the sibling OCI modules.

## Examples

- [simple](examples/simple) - Two instances in a private subnet
- [scheduled](examples/scheduled) - A pool that grows and shrinks at set times
- [complete](examples/complete) - A web tier behind a load balancer, over two availability domains, scaled on CPU

## Wrappers

- [wrappers](wrappers) - Terragrunt-style `for_each` wrapper for the root module

## Testing

The suite runs against a mocked OCI provider: no credentials, no real resources,
no cost. See [docs/testing.md](docs/testing.md).

## Coming from AWS

The interface is meant to feel familiar to users of
[terraform-aws-modules/autoscaling/aws](https://github.com/terraform-aws-modules/terraform-aws-autoscaling).
An instance configuration is the launch template, the instance pool is the Auto
Scaling group, and autoscaling is a separate object. See
[docs/feature_parity.md](docs/feature_parity.md) for the full comparison.

## Disclaimer

This is an independent community module and is **not affiliated with, endorsed by, or supported by Oracle Corporation**. Oracle Cloud Infrastructure (OCI) is a trademark of Oracle Corporation. This module uses the publicly available [OCI Terraform provider](https://registry.terraform.io/providers/oracle/oci/latest) under its Mozilla Public License 2.0.

## License

[Apache 2.0](LICENSE)

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.7 |
| <a name="requirement_oci"></a> [oci](#requirement\_oci) | >= 8.13.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_oci"></a> [oci](#provider\_oci) | >= 8.13.0 |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [oci_autoscaling_auto_scaling_configuration.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/autoscaling_auto_scaling_configuration) | resource |
| [oci_core_instance_configuration.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_instance_configuration) | resource |
| [oci_core_instance_pool.ignore_size](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_instance_pool) | resource |
| [oci_core_instance_pool.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/resources/core_instance_pool) | resource |
| [terraform_data.launch_settings](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |
| [oci_identity_availability_domains.this](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/identity_availability_domains) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_assign_public_ip"></a> [assign\_public\_ip](#input\_assign\_public\_ip) | Whether each instance gets an ephemeral public IP. Needs a public subnet | `bool` | `false` | no |
| <a name="input_block_volumes"></a> [block\_volumes](#input\_block\_volumes) | Map of block volumes to create and attach to **each** instance. The key is<br/>the volume's display name.<br/><br/>  size\_in\_gbs      : size in GB.<br/>  vpus\_per\_gb      : 0 lower cost, 10 balanced (default), 20 higher<br/>                     performance, 30 to 120 ultra high performance.<br/>  attachment\_type  : paravirtualized (default) or iscsi.<br/>  kms\_key\_id       : OCID of the Vault key that encrypts the volume.<br/>  backup\_policy\_id : OCID of a volume backup policy. | <pre>map(object({<br/>    size_in_gbs      = number<br/>    vpus_per_gb      = optional(number, 10)<br/>    attachment_type  = optional(string, "paravirtualized")<br/>    kms_key_id       = optional(string)<br/>    backup_policy_id = optional(string)<br/>  }))</pre> | `{}` | no |
| <a name="input_boot_volume"></a> [boot\_volume](#input\_boot\_volume) | Boot volume of each instance.<br/><br/>  size\_in\_gbs : size in GB. The image's size when null.<br/>  vpus\_per\_gb : performance level: 10 balanced, 20 higher performance,<br/>                30 to 120 ultra high performance.<br/>  kms\_key\_id  : OCID of the Vault key that encrypts the volume. Oracle-managed<br/>                key when null. | <pre>object({<br/>    size_in_gbs = optional(number)<br/>    vpus_per_gb = optional(number)<br/>    kms_key_id  = optional(string)<br/>  })</pre> | `{}` | no |
| <a name="input_capacity_reservation_id"></a> [capacity\_reservation\_id](#input\_capacity\_reservation\_id) | OCID of the compute capacity reservation to launch the instances in | `string` | `null` | no |
| <a name="input_cloud_agent_plugins"></a> [cloud\_agent\_plugins](#input\_cloud\_agent\_plugins) | Map of cloud agent plugin name (as OCI spells it, e.g. `"Bastion"`) to `ENABLED` or `DISABLED`. List the names an image offers with `oci instance-agent available-plugins get` | `map(string)` | `{}` | no |
| <a name="input_compartment_id"></a> [compartment\_id](#input\_compartment\_id) | The OCID of the compartment where all resources will be created | `string` | n/a | yes |
| <a name="input_cool_down_in_seconds"></a> [cool\_down\_in\_seconds](#input\_cool\_down\_in\_seconds) | Minimum time between two `scaling_policies` actions. OCI does not accept less than 300 | `number` | `300` | no |
| <a name="input_create"></a> [create](#input\_create) | Controls if resources should be created (master switch - affects all resources) | `bool` | `true` | no |
| <a name="input_create_instance_configuration"></a> [create\_instance\_configuration](#input\_create\_instance\_configuration) | Whether to create the instance configuration. Set to false to use an existing one with `instance_configuration_id`; the launch settings (image, shape, volumes, ...) are then ignored | `bool` | `true` | no |
| <a name="input_defined_tags"></a> [defined\_tags](#input\_defined\_tags) | A map of defined tags (namespace.key = value) to add to all resources and to the instances the pool launches | `map(string)` | `{}` | no |
| <a name="input_extended_metadata"></a> [extended\_metadata](#input\_extended\_metadata) | Extra key-value pairs merged into the instance metadata, next to `ssh_authorized_keys` and `user_data` | `map(string)` | `{}` | no |
| <a name="input_ignore_size_changes"></a> [ignore\_size\_changes](#input\_ignore\_size\_changes) | Whether Terraform leaves the pool size alone after creation. Must be true when<br/>autoscaling changes the size; otherwise every apply would undo it.<br/><br/>Changing this on an existing pool **replaces the pool**, unless you move it in<br/>the state first (see "Autoscaling" in the README). | `bool` | `false` | no |
| <a name="input_image_id"></a> [image\_id](#input\_image\_id) | OCID of the image the instances boot from. Required when the module creates the instance configuration | `string` | `null` | no |
| <a name="input_instance_configuration_id"></a> [instance\_configuration\_id](#input\_instance\_configuration\_id) | OCID of an existing instance configuration. Required when `create_instance_configuration = false` | `string` | `null` | no |
| <a name="input_instance_defined_tags"></a> [instance\_defined\_tags](#input\_instance\_defined\_tags) | Additional defined tags for the instances only | `map(string)` | `{}` | no |
| <a name="input_instance_display_name_formatter"></a> [instance\_display\_name\_formatter](#input\_instance\_display\_name\_formatter) | Pattern for the display names of new instances. Must contain the token `${launchCount}`, written `$${launchCount}` in Terraform. Once set, it can be changed but not removed | `string` | `null` | no |
| <a name="input_instance_hostname_formatter"></a> [instance\_hostname\_formatter](#input\_instance\_hostname\_formatter) | Pattern for the host names of new instances. Must contain the token `${launchCount}`, written `$${launchCount}` in Terraform. Once set, it can be changed but not removed | `string` | `null` | no |
| <a name="input_instance_tags"></a> [instance\_tags](#input\_instance\_tags) | Additional freeform tags for the instances only | `map(string)` | `{}` | no |
| <a name="input_is_autoscaling_enabled"></a> [is\_autoscaling\_enabled](#input\_is\_autoscaling\_enabled) | Whether the autoscaling configuration is active. Set to false to pause `scaling_policies` or `schedules` without deleting them | `bool` | `true` | no |
| <a name="input_is_management_disabled"></a> [is\_management\_disabled](#input\_is\_management\_disabled) | Whether to turn off the cloud agent's management plugins | `bool` | `false` | no |
| <a name="input_is_monitoring_disabled"></a> [is\_monitoring\_disabled](#input\_is\_monitoring\_disabled) | Whether to turn off the cloud agent's monitoring plugins. CPU and memory `scaling_policies` need them on | `bool` | `false` | no |
| <a name="input_is_pv_encryption_in_transit_enabled"></a> [is\_pv\_encryption\_in\_transit\_enabled](#input\_is\_pv\_encryption\_in\_transit\_enabled) | Whether traffic between the instances and their paravirtualized boot and block volumes is encrypted | `bool` | `true` | no |
| <a name="input_load_balancers"></a> [load\_balancers](#input\_load\_balancers) | Map of load balancer or network load balancer backend sets the pool registers<br/>its instances with. The key is a Terraform key only.<br/><br/>  load\_balancer\_id : OCID of the load balancer or network load balancer.<br/>  backend\_set\_name : name of an existing backend set on it.<br/>  port             : port the instances listen on.<br/>  vnic\_selection   : PrimaryVnic (default), or the display name of a secondary<br/>                     VNIC in an existing instance configuration. | <pre>map(object({<br/>    load_balancer_id = string<br/>    backend_set_name = string<br/>    port             = number<br/>    vnic_selection   = optional(string, "PrimaryVnic")<br/>  }))</pre> | `{}` | no |
| <a name="input_max_size"></a> [max\_size](#input\_max\_size) | Largest size `scaling_policies` may grow the pool to. Required with `scaling_policies` | `number` | `null` | no |
| <a name="input_metadata_options"></a> [metadata\_options](#input\_metadata\_options) | Instance metadata service options. `is_http_tokens_enabled` (default true) allows only the token-based v2 endpoints and turns the legacy v1 endpoints off | <pre>object({<br/>    is_http_tokens_enabled = optional(bool, true)<br/>  })</pre> | `{}` | no |
| <a name="input_min_size"></a> [min\_size](#input\_min\_size) | Smallest size `scaling_policies` may shrink the pool to. Required with `scaling_policies` | `number` | `null` | no |
| <a name="input_name"></a> [name](#input\_name) | Display name of the instance pool, its instance configuration and its autoscaling configuration | `string` | n/a | yes |
| <a name="input_nsg_ids"></a> [nsg\_ids](#input\_nsg\_ids) | OCIDs of existing network security groups to attach to the primary VNIC of each instance. The module never creates NSGs | `list(string)` | `[]` | no |
| <a name="input_placement_configurations"></a> [placement\_configurations](#input\_placement\_configurations) | Where the pool places its instances: one entry per availability domain. To<br/>spread over several availability domains with one regional subnet, repeat the<br/>subnet in each entry.<br/><br/>  availability\_domain : 1, 2 or 3. The module looks the full name up.<br/>  subnet\_id           : OCID of the subnet for the primary VNIC.<br/>  fault\_domains       : e.g. ["FAULT-DOMAIN-1", "FAULT-DOMAIN-2"]. OCI makes a<br/>                        best effort over all of them when null. Once set,<br/>                        removing it changes nothing: list all three instead.<br/>  assign\_ipv6ip       : also assign an IPv6 address from the subnet. | <pre>list(object({<br/>    availability_domain = number<br/>    subnet_id           = string<br/>    fault_domains       = optional(list(string))<br/>    assign_ipv6ip       = optional(bool, false)<br/>  }))</pre> | n/a | yes |
| <a name="input_pre_termination_action"></a> [pre\_termination\_action](#input\_pre\_termination\_action) | Holds an instance before the pool terminates it, so it can drain or save its<br/>data. To turn it off again set `is_enabled = false`: removing the input leaves<br/>the setting as it was.<br/><br/>  is\_enabled                 : default true.<br/>  timeout                    : seconds to wait, 0 to 7200.<br/>  preserve\_boot\_volume\_mode  : DELETE\_ALWAYS (default), PRESERVE\_ON\_TIMEOUT or<br/>                               PRESERVE\_ALWAYS.<br/>  preserve\_block\_volume\_mode : same values and default. | <pre>object({<br/>    is_enabled                 = optional(bool, true)<br/>    timeout                    = number<br/>    preserve_boot_volume_mode  = optional(string, "DELETE_ALWAYS")<br/>    preserve_block_volume_mode = optional(string, "DELETE_ALWAYS")<br/>  })</pre> | `null` | no |
| <a name="input_recovery_action"></a> [recovery\_action](#input\_recovery\_action) | State of an instance after OCI infrastructure maintenance: `RESTORE_INSTANCE` (as it was before) or `STOP_INSTANCE` | `string` | `"RESTORE_INSTANCE"` | no |
| <a name="input_scaling_policies"></a> [scaling\_policies](#input\_scaling\_policies) | Map of metric rules that change the pool size between `min_size` and<br/>`max_size`. The key is the rule's name. OCI requires at least one rule that<br/>scales out and one that scales in. Cannot be combined with `schedules` (an OCI<br/>limit). Needs `ignore_size_changes = true`.<br/><br/>  value            : instances to add (positive) or remove (negative).<br/>  pending\_duration : how long the condition must hold, in whole<br/>                     minutes: PT3M (default) to PT60M, or PT1H.<br/><br/>For a CPU or memory rule:<br/>  metric\_type      : CPU\_UTILIZATION or MEMORY\_UTILIZATION.<br/>  operator         : GT, GTE, LT or LTE.<br/>  threshold        : percentage to compare with.<br/><br/>For a rule on any other metric, set `query` instead:<br/>  query                 : Monitoring Query Language expression with its own<br/>                          threshold, e.g. "QueueDepth[1m].mean() > 100".<br/>  namespace             : metric namespace. Required with query.<br/>  resource\_group        : metric resource group.<br/>  metric\_compartment\_id : compartment of the metric. Defaults to<br/>                          `compartment_id`. | <pre>map(object({<br/>    value                 = number<br/>    pending_duration      = optional(string, "PT3M")<br/>    metric_type           = optional(string)<br/>    operator              = optional(string)<br/>    threshold             = optional(number)<br/>    query                 = optional(string)<br/>    namespace             = optional(string)<br/>    resource_group        = optional(string)<br/>    metric_compartment_id = optional(string)<br/>  }))</pre> | `{}` | no |
| <a name="input_schedules"></a> [schedules](#input\_schedules) | Map of scheduled actions on the pool. The key is the schedule's name. Cannot<br/>be combined with `scaling_policies` (an OCI limit). Set exactly one of `size`<br/>and `action`.<br/><br/>  expression : Quartz cron expression, in UTC, with 0 as the seconds:<br/>               "<second> <minute> <hour> <day of month> <month> <day of week><br/>               <year>", e.g. "0 0 8 ? * MON-FRI *".<br/>  size       : size to scale the pool to. Needs `ignore_size_changes = true`.<br/>  action     : START, STOP, SOFTSTOP, RESET or SOFTRESET every instance.<br/>  is\_enabled : default true. | <pre>map(object({<br/>    expression = string<br/>    size       = optional(number)<br/>    action     = optional(string)<br/>    is_enabled = optional(bool, true)<br/>  }))</pre> | `{}` | no |
| <a name="input_shape"></a> [shape](#input\_shape) | Shape of the instances. Shapes ending in `.Flex` also need `shape_config` | `string` | `"VM.Standard.E4.Flex"` | no |
| <a name="input_shape_config"></a> [shape\_config](#input\_shape\_config) | OCPUs and memory for flexible shapes. Ignored for fixed shapes.<br/><br/>  ocpus                     : number of OCPUs. Required for a flexible shape.<br/>  memory\_in\_gbs             : memory in GB. OCI picks a default when null.<br/>  baseline\_ocpu\_utilization : BASELINE\_1\_1 (not burstable), BASELINE\_1\_2 or<br/>                              BASELINE\_1\_8. | <pre>object({<br/>    ocpus                     = optional(number)<br/>    memory_in_gbs             = optional(number)<br/>    baseline_ocpu_utilization = optional(string)<br/>  })</pre> | `{}` | no |
| <a name="input_size"></a> [size](#input\_size) | Number of instances in the pool. With `scaling_policies`, the number autoscaling starts from | `number` | `1` | no |
| <a name="input_source_dest_check"></a> [source\_dest\_check](#input\_source\_dest\_check) | Whether the source/destination check is on for the primary VNIC. Set to false for instances that route or NAT traffic | `bool` | `true` | no |
| <a name="input_ssh_authorized_keys"></a> [ssh\_authorized\_keys](#input\_ssh\_authorized\_keys) | SSH public keys to install on each instance, one per line | `string` | `null` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | A map of freeform tags to add to all resources and to the instances the pool launches | `map(string)` | `{}` | no |
| <a name="input_timeouts"></a> [timeouts](#input\_timeouts) | Timeouts for instance pool create, update and delete (e.g. "30m"). The provider default is 1h each | <pre>object({<br/>    create = optional(string)<br/>    update = optional(string)<br/>    delete = optional(string)<br/>  })</pre> | `{}` | no |
| <a name="input_user_data"></a> [user\_data](#input\_user\_data) | Base64-encoded cloud-init user data. Use `base64encode()` on the script | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_autoscaling_configuration_id"></a> [autoscaling\_configuration\_id](#output\_autoscaling\_configuration\_id) | OCID of the autoscaling configuration. Null without scaling\_policies or schedules |
| <a name="output_id"></a> [id](#output\_id) | OCID of the instance pool |
| <a name="output_instance_configuration_id"></a> [instance\_configuration\_id](#output\_instance\_configuration\_id) | OCID of the instance configuration the pool launches instances from |
| <a name="output_load_balancers"></a> [load\_balancers](#output\_load\_balancers) | Load balancer attachments of the pool: id, load\_balancer\_id, backend\_set\_name, port, vnic\_selection, state |
| <a name="output_size"></a> [size](#output\_size) | Size of the instance pool when Terraform last read it. Autoscaling can have changed it since |
| <a name="output_state"></a> [state](#output\_state) | State of the instance pool |
<!-- END_TF_DOCS -->
