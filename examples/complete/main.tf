provider "oci" {
  region = local.region
}

locals {
  name   = "ex-complete"
  region = "us-ashburn-1"

  vcn_cidr     = "10.0.0.0/16"
  public_cidr  = cidrsubnet(local.vcn_cidr, 8, 1)
  private_cidr = cidrsubnet(local.vcn_cidr, 8, 2)

  app_port = 8080

  user_data = <<-EOT
    #!/bin/bash
    mkdir -p /srv/www
    hostname > /srv/www/index.html
    firewall-cmd --permanent --add-port=${local.app_port}/tcp
    firewall-cmd --reload
    systemd-run --unit=web --working-directory=/srv/www python3 -m http.server ${local.app_port}
  EOT

  tags = {
    Example    = local.name
    GithubRepo = "terraform-oci-instance-pool"
    GithubOrg  = "terraform-oci-modules"
  }
}

################################################################################
# VCN (supporting resource)
################################################################################

module "vcn" {
  source  = "terraform-oci-modules/vcn/oci"
  version = "~> 0.8"

  name           = local.name
  compartment_id = var.compartment_id
  vcn_cidr_block = local.vcn_cidr

  public_subnets  = [local.public_cidr]
  private_subnets = [local.private_cidr]

  # The cloud agent sends the CPU metrics autoscaling reads to an OCI service, so
  # the private subnet needs a way out. The VCN module adds the service gateway
  # route to private subnets only together with a NAT gateway.
  enable_nat_gateway     = true
  single_nat_gateway     = true
  create_service_gateway = true

  # The VCN module locks the default security list down, so open what is needed.
  public_dedicated_security_list = true
  public_inbound_security_rules = [
    {
      protocol    = "6" # TCP
      source      = "0.0.0.0/0"
      description = "Load balancer listener on 80"
      tcp_options = { min = 80, max = 80 }
    },
  ]
  private_dedicated_security_list = true
  private_inbound_security_rules = [
    {
      protocol    = "6" # TCP
      source      = local.public_cidr
      description = "Load balancer to the instances"
      tcp_options = { min = local.app_port, max = local.app_port }
    },
  ]

  tags = local.tags
}

################################################################################
# Load balancer (supporting resource) - the pool registers its own backends
################################################################################

module "lb" {
  source  = "terraform-oci-modules/load-balancer/oci"
  version = "~> 0.2"

  name           = local.name
  compartment_id = var.compartment_id
  subnet_ids     = module.vcn.public_subnets

  backend_sets = {
    web = {
      policy         = "ROUND_ROBIN"
      health_checker = { protocol = "HTTP", port = local.app_port, url_path = "/" }
    }
  }

  listeners = {
    http = { port = 80, protocol = "HTTP", backend_set_key = "web" }
  }

  tags = local.tags
}

################################################################################
# Image - latest Oracle Linux 9 for the shape
################################################################################

data "oci_core_images" "oracle_linux" {
  compartment_id           = var.compartment_id
  operating_system         = "Oracle Linux"
  operating_system_version = "9"
  shape                    = "VM.Standard.E4.Flex"
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
}

################################################################################
# Instance Pool Module
################################################################################

module "instance_pool" {
  source = "../../"

  name           = local.name
  compartment_id = var.compartment_id

  # Instance configuration
  image_id     = data.oci_core_images.oracle_linux.images[0].id
  shape        = "VM.Standard.E4.Flex"
  shape_config = { ocpus = 1, memory_in_gbs = 8 }
  user_data    = base64encode(local.user_data)

  boot_volume = { size_in_gbs = 50, vpus_per_gb = 10 }
  block_volumes = {
    data = { size_in_gbs = 50 }
  }

  # Pool: spread over two availability domains
  size                = 2
  ignore_size_changes = true # autoscaling owns the size
  placement_configurations = [
    for ad in [1, 2] : { availability_domain = ad, subnet_id = module.vcn.private_subnets[0] }
  ]
  instance_display_name_formatter = "${local.name}-$${launchCount}"

  load_balancers = {
    web = {
      load_balancer_id = module.lb.id
      backend_set_name = module.lb.backend_sets["web"].name
      port             = local.app_port
    }
  }

  # Autoscaling: 2 to 4 instances on average CPU
  min_size = 2
  max_size = 4
  scaling_policies = {
    cpu-high = { value = 1, metric_type = "CPU_UTILIZATION", operator = "GT", threshold = 70 }
    cpu-low  = { value = -1, metric_type = "CPU_UTILIZATION", operator = "LT", threshold = 20 }
  }

  tags = local.tags
}
