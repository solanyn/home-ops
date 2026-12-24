import {
  to = unifi_setting.global_switch
  id = "default"
}

resource "unifi_setting" "global_switch" {
  site = var.unifi_site

  global_switch = {
    acl_device_isolation   = []
    dhcp_snoop             = false
    dot1x_portctrl_enabled = false
    jumboframe_enabled     = false
    stp_version            = "rstp"
  }

  mgmt = {
    auto_upgrade = {
      enabled = false
      hour    = 3
    }
  }
}
