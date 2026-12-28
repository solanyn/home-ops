variable "openbao_address" {
  type        = string
  description = "OpenBao API address reachable by the tofu-controller runner."
  default     = "http://192.168.42.9:8200"
}

variable "openbao_jwt_file" {
  type        = string
  description = "Path to the projected Kubernetes service-account JWT used for OpenBao JWT auth."
  default     = "/var/run/secrets/openbao/token"
}
