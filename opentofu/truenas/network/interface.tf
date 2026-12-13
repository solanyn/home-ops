import {
  to = truenas_network_interface.physical
  id = "enp0s31f6"
}

# The host NIC previously used 9000-byte frames. Everything else on the
# network runs 1500, so keep the NAS at the standard MTU.
resource "truenas_network_interface" "physical" {
  name = "enp0s31f6"
  type = "PHYSICAL"
  mtu  = 1500
}
