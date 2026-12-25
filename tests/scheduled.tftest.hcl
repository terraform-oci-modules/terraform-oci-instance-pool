# Mock test for examples/scheduled. No real OCI resources, no credentials.
#   terraform test -filter=tests/scheduled.tftest.hcl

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
  mock_data "oci_core_images" {
    defaults = {
      images = [{
        agent_features           = []
        base_image_id            = ""
        billable_size_in_gbs     = "47"
        compartment_id           = ""
        create_image_allowed     = true
        defined_tags             = {}
        display_name             = "Oracle-Linux-9-mock"
        freeform_tags            = {}
        id                       = "ocid1.image.oc1.iad.aaaaaaaamockimage"
        image_source_details     = []
        instance_id              = ""
        launch_mode              = "PARAVIRTUALIZED"
        launch_options           = []
        listing_type             = ""
        operating_system         = "Oracle Linux"
        operating_system_version = "9"
        size_in_mbs              = "47694"
        state                    = "AVAILABLE"
        time_created             = ""
      }]
    }
  }
  mock_resource "oci_core_subnet" {
    defaults = {
      id = "ocid1.subnet.oc1.iad.aaaaaaaamocksubnet"
    }
  }
}

variables {
  compartment_id = "ocid1.compartment.oc1..aaaaaaaamockscheduledexamplecompartment000000000000000000000"
}

run "scheduled_example" {
  command = apply

  module {
    source = "./examples/scheduled"
  }

  assert {
    condition     = output.id != null && output.autoscaling_configuration_id != null
    error_message = "The pool and its autoscaling configuration must be created."
  }
}
