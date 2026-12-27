# Block PlayStation update and telemetry hosts for the PS5 only. This keeps
# psn/store domains reachable (no broad playstation.com/net block), so the
# console can still use PSN while firmware updates and tracking endpoints are
# refused by the gateway DNS content filter.
resource "unifi_content_filter" "ps5_playstation_updates_telemetry" {
  name        = "PS5 - PlayStation updates and telemetry"
  client_macs = [unifi_client.ps5.mac]
  categories  = ["MALWARE"]

  block_list = [
    # Telemetry / tracking (Money/PlayStation data collection)
    "ribob01.net",
    "api-p014.ribob01.net",
    "apicdn-p014.ribob01.net",
    "artcdnsecure.ribob01.net",

    # Update domains
    "playstation.org",
    "update.playstation.org",
    "update.playstation.org.edgesuite.net",
    "a01.cdn.update.playstation.org.edgesuite.net",
    "playstation.sony.akadns.net",
    "update.net.playstation.net",
    "ps5.update.playstation.net",
    "duk01.ps5.update.playstation.net",
    "fuk01.ps5.update.playstation.net",
    "dus01.ps5.update.playstation.net",
    "fus01.ps5.update.playstation.net",
    "feu01.ps5.update.playstation.net",
    "dau01.ps5.update.playstation.net",
    "fau01.ps5.update.playstation.net",
    "djp01.ps5.update.playstation.net",
    "fjp01.ps5.update.playstation.net",
    "fsa01.ps5.update.playstation.net",
    "dsa01.ps5.update.playstation.net",
  ]
}
