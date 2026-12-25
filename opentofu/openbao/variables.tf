variable "openbao_address" {
  type        = string
  description = "OpenBao API address reachable by the tofu-controller runner."
  default     = "https://bao.goyangi.io"
}

variable "openbao_jwt_file" {
  type        = string
  description = "Path to the projected Kubernetes service-account JWT used for OpenBao JWT auth."
  default     = "/var/run/secrets/openbao/token"
}
