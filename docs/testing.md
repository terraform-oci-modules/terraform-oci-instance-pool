# Testing

The automated suite runs against a **mocked OCI provider**: no credentials, no
real resources, no cost. Mocks check the module's logic, not OCI's behaviour, so
a real apply and destroy is run by hand before a release.

CI (`.github/workflows/test.yml`) runs every file below on the lowest Terraform
that `versions.tf` allows, the latest Terraform and the latest OpenTofu.

```bash
terraform init
terraform test -filter=tests/unit_mappings.tftest.hcl
terraform test -filter=tests/simple.tftest.hcl
terraform test -filter=tests/scheduled.tftest.hcl
terraform test -filter=tests/complete.tftest.hcl
```

| File | Against | Checks |
| --- | --- | --- |
| `tests/unit_mappings.tftest.hcl` | the module root | input mapping for both pool resources, defaults, autoscaling, `create = false`, and a reject case for every validation and precondition |
| `tests/<example>.tftest.hcl` | `examples/<example>` | the example applies as a whole |

## Running a real apply by hand

Instances and load balancers bill while they exist.

```bash
cd examples/complete
export TF_VAR_compartment_id="ocid1.compartment.oc1..aaaa"
terraform init
terraform apply
terraform plan -detailed-exitcode # exit 0 = no changes, 2 = drift (a bug)
terraform plan -destroy           # review before deleting
terraform destroy
```

Mocks accept anything the provider schema accepts, so in a live run check that the
second plan is empty after each change, and compare the settings with the API
(`oci compute-management instance-pool get`).

## Last live run

`examples/complete`, us-ashburn-1, provider 10.1.0. Applied cleanly with an empty
second plan, and both instances answered through the load balancer. Then, on the
same pool:

- Resizing it outside Terraform, as autoscaling does, left the plan empty.
- Changing launch settings created a new instance configuration, updated the pool
  in place and deleted the old configuration. Removed settings
  (`boot_volume.size_in_gbs`, `block_volumes`) were gone from the new one.
- A new `subnet_id`, `pre_termination_action` on and off, and detaching and
  re-attaching the only load balancer all reached the pool.
- Editing a metric rule scaled the pool from 3 back to `size` (2).
- `schedules` with a size, with an action and disabled were stored as configured.
- A CPU rule scaled the pool from 2 to 3 by itself, and Terraform's plan stayed
  empty.
- An instance detached and terminated outside Terraform was replaced by a new one
  with the current instance configuration, which joined the backend set.
- Destroy was clean, with nothing left in the compartment.

Three bugs found and fixed:

- Any launch change also replaced the autoscaling configuration, which reset the
  pool size (now a mock test).
- OCI rejects preemptible instances in an instance configuration, so that input was
  removed.
- The example's private subnet had no route to OCI services, so no metrics arrived
  and CPU rules could not fire (the example now has a NAT gateway).

A smaller pool with metric rules then covered edits to a pool that had grown beyond
`size`:

- Renaming it, and pausing and resuming autoscaling, kept its size.
- Upgrading from 0.1.0 with metric rules reset it to `size` once, because the policy
  got a fixed name.
- OCI rejected a policy without a scale-out or a scale-in rule, and an empty
  `fault_domains`. Both now fail in the plan. Listing all three fault domains undoes
  a narrower choice.

Not run live: scaling in on low CPU, `query` rules, IPv6 (`assign_ipv6ip`), network
load balancers, capacity reservations and customer encryption keys.
