resource "unifi_dns_record" "nas" {
  name        = "nas.internal"
  record_type = "A"
  value       = "192.168.42.9"
  ttl         = "5m0s"
}

resource "unifi_dns_record" "ps5" {
  name        = "manuals.playstation.net"
  record_type = "A"
  value       = "192.168.69.130"
  ttl         = "5m0s"
}
