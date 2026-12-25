provider "oci" {
  region = local.region
}

locals {
  name   = "ex-simple"
  region = "us-ashburn-1"

  vcn_cidr = "10.0.0.0/16"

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

  private_subnets = [cidrsubnet(local.vcn_cidr, 8, 1)]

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
# Instance Pool Module - two instances in one private subnet
################################################################################

module "instance_pool" {
  source = "../../"

  name           = local.name
  compartment_id = var.compartment_id

  image_id     = data.oci_core_images.oracle_linux.images[0].id
  shape        = "VM.Standard.E4.Flex"
  shape_config = { ocpus = 1, memory_in_gbs = 8 }

  size = 2
  placement_configurations = [
    { availability_domain = 1, subnet_id = module.vcn.private_subnets[0] },
  ]

  tags = local.tags
}
