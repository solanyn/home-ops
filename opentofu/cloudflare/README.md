# Cloudflare OpenTofu

This root manages Cloudflare resources that are declared in code. Some resources
are intentionally managed outside OpenTofu, including the initial `opentofu-state`
R2 bucket and credentials used to authenticate the provider.
