# Envoy edge ingress

Production Envoy edge proxy, pinned to the same Envoy version as the in-cluster
gateways.

## Shape

- Publishes TCP `80` and `443`.
- Terminates TLS for the local hostnames from the shared `envoy-certs` volume:
  `towonel`, `bao`, `edge-doco-cd`, `id`, `headscale`, `headplane` (with `/` ->
  `/admin/` 302) and `edge-gatus`.
- Any other TLS SNI is passed through to `towonel-hub:4443` with an upstream
  PROXY protocol v2 header.
- Port `80` sends `/.well-known/acme-challenge/` to lego's internal HTTP
  responder and redirects everything else to HTTPS with a `308`.
- The `lego-acme` service manages certificates with HTTP-01 on internal `:8080`
  using the provider-independent ACME flow, so it does not depend on a DNS
  provider API. It checks and renews certificates every 12 hours and stores them
  in the shared `lego-data` volume.
- `cert-sync` copies lego's flat certificate files into `envoy-certs` under
  per-host directories owned by Envoy's runtime user (uid `101`).
- When `cert-sync` sees a renewed certificate or key it calls the Envoy admin
  `/quitquitquit` endpoint; Docker restarts the container and Envoy reloads the
  new certificates. The admin listener is restricted to `/quitquitquit` and is
  not published on the host.
- Every HTTP connection manager sets `forward_client_cert_details:
  SANITIZE_SET` and forwards the certificate in the
  `X-Forwarded-Client-Cert` header so the OpenBao client-certificate path can be
  enabled later. Client certificate validation is not enabled yet because the
  OpenBao device PKI CA does not exist; add a `validation_context` to the
  `bao.goyangi.io` filter chain once it does, and configure OpenBao's listener
  with `x_forwarded_for_client_cert_header = "X-Forwarded-Client-Cert"` and
  decoders `["Envoy", "PEM"]`.

## Test

From the trusted workstation:

```sh
curl -sS -o /dev/null -w '%{http_code}\n' https://bao.goyangi.io/v1/sys/health
curl -sS -o /dev/null -w '%{http_code} %{redirect_url}\n' https://headplane.goyangi.io/
curl -sS -o /dev/null -w '%{http_code} %{redirect_url}\n' http://edge-gatus.goyangi.io/
openssl s_client -connect 139.99.135.40:443 -servername foo.goyangi.io </dev/null
```

The first response should be `200`, the second a `302` to `/admin/`, the third a
`308` to HTTPS and the last should negotiate against Towonel's certificate
through the passthrough filter chain.

## Rollback

The previous Caddy ACME setup is retained in Git history. To roll back,
restore the `caddy-acme` service and Caddy volumes and revert the `lego-acme`
changes in one commit; Doco-CD reconciles the stack and reloads Envoy.
