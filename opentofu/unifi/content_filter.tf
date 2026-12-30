# Block PlayStation update and telemetry hosts for the PS5 only. This keeps
# psn/store/remoteplay domains reachable (no broad playstation.com/net block), so
# the console can still use PSN and Remote Play while firmware updates, game
# updates and tracking endpoints are refused by the gateway DNS content filter.
# Hosts from the community lists cjrb007/ps5-dns-block and
# kreesty/ps5-gameupdate-dnsblock; remoteplay.dl.playstation.net is deliberately
# absent, as are the PSN sign-in/service hosts.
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

    # System software update hosts
    "playstation.org",
    "update.playstation.org",
    "update.playstation.org.edgesuite.net",
    "a01.cdn.update.playstation.org.edgesuite.net",
    "playstation.sony.akadns.net",
    "update.net.playstation.net",
    "update.playstation.net",
    "oss.dl.playstation.net",
    "ps5.update.playstation.net",
    "dau01.ps5.update.playstation.net",
    "dbr01.ps5.update.playstation.net",
    "dcn01.ps5.update.playstation.net",
    "deu01.ps5.update.playstation.net",
    "dhk01.ps5.update.playstation.net",
    "djp01.ps5.update.playstation.net",
    "dkr01.ps5.update.playstation.net",
    "dmx01.ps5.update.playstation.net",
    "dru01.ps5.update.playstation.net",
    "dsa01.ps5.update.playstation.net",
    "dtw01.ps5.update.playstation.net",
    "duk01.ps5.update.playstation.net",
    "dus01.ps5.update.playstation.net",
    "fau01.ps5.update.playstation.net",
    "fbr01.ps5.update.playstation.net",
    "fcn01.ps5.update.playstation.net",
    "feu01.ps5.update.playstation.net",
    "fhk01.ps5.update.playstation.net",
    "fjp01.ps5.update.playstation.net",
    "fkr01.ps5.update.playstation.net",
    "fmx01.ps5.update.playstation.net",
    "fru01.ps5.update.playstation.net",
    "fsa01.ps5.update.playstation.net",
    "ftw01.ps5.update.playstation.net",
    "fuk01.ps5.update.playstation.net",
    "fus01.ps5.update.playstation.net",
    "hau01.ps5.update.playstation.net",
    "hbr01.ps5.update.playstation.net",
    "hcn01.ps5.update.playstation.net",
    "heu01.ps5.update.playstation.net",
    "hhk01.ps5.update.playstation.net",
    "hjp01.ps5.update.playstation.net",
    "hkr01.ps5.update.playstation.net",
    "hmx01.ps5.update.playstation.net",
    "hru01.ps5.update.playstation.net",
    "hsa01.ps5.update.playstation.net",
    "htw01.ps5.update.playstation.net",
    "huk01.ps5.update.playstation.net",
    "hus01.ps5.update.playstation.net",

    # Game update and content CDN hosts
    "a0.ww.np.dl.playstation.net",
    "a1.ww.np.dl.playstation.net",
    "a2.ww.np.dl.playstation.net",
    "b0.ww.np.dl.playstation.net",
    "b0.ww.np.dl.playstation.net.edgesuite.net",
    "gs-sec.ww.np.dl.playstation.net",
    "gs.ww.np.dl.playstation.net",
    "gs.ww.np.dl.playstation.net.edgesuite.net",
    "gs2.ww.prod.dl.playstation.net",
    "gs2.ww.prod.dl.playstation.net.edgesuite.net",
    "gst.prod.dl.playstation.net",
    "gst.prod.dl.playstation.net.edgesuite.net",
    "sgst.prod.dl.playstation.net",
    "sgst.prod.dl.playstation.net.edgesuite.net",
  ]
}
