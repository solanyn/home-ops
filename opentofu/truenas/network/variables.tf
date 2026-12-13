variable "truenas_host" {
  description = "TrueNAS host reachable from the tofu-controller runner."
  type        = string
  default     = "nas.internal"
}

variable "truenas_api_port" {
  description = "TrueNAS HTTPS and WebSocket UI port."
  type        = number
  default     = 10443
}

variable "truenas_api_key" {
  description = "TrueNAS API key for WebSocket authentication."
  type        = string
  sensitive   = true
}
