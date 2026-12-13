provider "truenas" {
  endpoint = "wss://${var.truenas_host}:${var.truenas_api_port}/api/current"
  api_key  = var.truenas_api_key
  insecure = true
}
