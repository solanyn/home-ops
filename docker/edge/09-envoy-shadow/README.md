# Envoy edge shadow

Non-production shadow of a standalone Envoy edge proxy, pinned to the same
Envoy version as the in-cluster gateways. It runs alongside Caddy without
owning port 443, DNS or any production route.

## Shape

- Listens on `127.0.0.1:10443` only. Reach it through an SSH tunnel from the
  trusted workstation; no firewall or DNS change is required.
- `cert-sync` copies the certificates and keys Caddy issues and renews in its
  `03-caddy-l4_caddy-data` volume into the shared `envoy-certs` volume, owned by
  Envoy's runtime user (uid `101`). Caddy stores them under root-only
  `0700`/`0600` permissions.
- Terminates TLS for the current local hostnames from `envoy-certs` and mirrors
  the Caddy site routes: `towonel`, `bao`, `edge-doco-cd`, `id`, `headscale`,
  `headplane` (with `/` -> `/admin/` 302) and `edge-gatus`.
- Any other TLS SNI is passed through to `towonel-hub:4443` with an upstream
  PROXY protocol v2 header, matching Caddy's layer-4 path.
- Every HTTP connection manager sets `forward_client_cert_details:
  SANITIZE_SET` and forwards the certificate in the
  `X-Forwarded-Client-Cert` header so the OpenBao client-certificate path can
  be exercised later. Client certificate validation is not enabled yet because
  the OpenBao device PKI CA does not exist; add a `validation_context` to the
  `bao.goyangi.io` filter chain once it does, and configure OpenBao's listener
  with `x_forwarded_for_client_cert_header = "X-Forwarded-Client-Cert"` and
  decoders `["Envoy", "PEM"]`.

## Test

From the trusted workstation:

```sh
ssh -N -p 22222 -i ~/.ssh/edge_ssh \
  -L 10443:127.0.0.1:10443 ubuntu@139.99.135.40
```

Then, in another terminal:

```sh
curl --resolve bao.goyangi.io:10443:127.0.0.1 \
  https://bao.goyangi.io:10443/v1/sys/health
curl --resolve headplane.goyangi.io:10443:127.0.0.1 \
  -I https://headplane.goyangi.io:10443/
openssl s_client -connect 127.0.0.1:10443 -servername foo.goyangi.io </dev/null
```

The first two requests must match Caddy's responses. The last should negotiate
against Towonel's certificate through the passthrough filter chain.

## Limitations

- Caddy remains the ACME issuer and certificate store. `cert-sync` refreshes
  the converted copies every five minutes, but Envoy loads certificates only at
  startup, so restart the shadow Envoy container after Caddy renews. A
  production cutover needs a certificate distribution/reload design (for
  example Envoy SDS with a control plane or a cert sync sidecar that triggers
  reload).
- Cutover of port 443, ACME and certificate renewal is out of scope; this
  shadow exists to validate routing parity and the client-certificate path
  first.
