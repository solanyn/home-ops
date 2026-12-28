# nas.internal is provided by UniFi Device Local DNS (client "nas" +
# "internal" network domain), so no static DNS record is needed.

resource "unifi_dns_record" "ps5" {
  name        = "manuals.playstation.net"
  record_type = "A"
  value       = "192.168.69.130"
  ttl         = "5m0s"
}
