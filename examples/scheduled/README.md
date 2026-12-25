# Instance pool with scheduled scaling

Configuration in this directory creates a VCN with one private subnet and a pool
that grows to two instances at 07:00 UTC on weekdays and shrinks to one at 19:00
UTC.

A schedule can also start or stop the whole pool: set `action = "STOP"` instead
of `size`.

## Usage

```bash
$ terraform init
$ terraform plan
$ terraform apply
```

Set `TF_VAR_compartment_id`. The example runs in `us-ashburn-1` and creates
instances that cost money: run `terraform destroy` when you are done.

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

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_instance_pool"></a> [instance\_pool](#module\_instance\_pool) | ../../ | n/a |
| <a name="module_vcn"></a> [vcn](#module\_vcn) | terraform-oci-modules/vcn/oci | ~> 0.8 |

## Resources

| Name | Type |
| ---- | ---- |
| [oci_core_images.oracle_linux](https://registry.terraform.io/providers/oracle/oci/latest/docs/data-sources/core_images) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_compartment_id"></a> [compartment\_id](#input\_compartment\_id) | The OCID of the compartment to create the VCN and instance pool in | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_autoscaling_configuration_id"></a> [autoscaling\_configuration\_id](#output\_autoscaling\_configuration\_id) | OCID of the autoscaling configuration |
| <a name="output_id"></a> [id](#output\_id) | OCID of the instance pool |
| <a name="output_instance_configuration_id"></a> [instance\_configuration\_id](#output\_instance\_configuration\_id) | OCID of the instance configuration |
<!-- END_TF_DOCS -->
