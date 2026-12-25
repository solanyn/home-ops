# Envoy edge ingress

Production Envoy edge proxy, pinned to the same Envoy version as the in-cluster
gateways.

## Shape

- Publishes TCP `80` and `443`.
- Terminates TLS for the local hostnames from the shared `envoy-certs` volume and
  mirrors the previous Caddy routes: `towonel`, `bao`, `edge-doco-cd`, `id`,
  `headscale`, `headplane` (with `/` -> `/admin/` 302) and `edge-gatus`.
- Any other TLS SNI is passed through to `towonel-hub:4443` with an upstream
  PROXY protocol v2 header.
- Port `80` sends `/.well-known/acme-challenge/` to Caddy's internal HTTP
  listener and redirects everything else to HTTPS with a `308`.
- TLS-ALPN-01 challenges are passed through to Caddy's internal HTTPS listener.
- Caddy remains the ACME issuer and certificate store in the `caddy-acme` service;
  it no longer publishes ports or proxies production traffic. Its
  `03-caddy-l4_caddy-data` volume is mounted read-only into `cert-sync`, which
  copies certificates and keys into `envoy-certs` owned by Envoy's runtime user
  (uid `101`).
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
curl -I https://bao.goyangi.io/v1/sys/health
curl -I https://headplane.goyangi.io/
curl -I http://edge-gatus.goyangi.io/
openssl s_client -connect 139.99.135.40:443 -servername foo.goyangi.io </dev/null
```

The first two requests must match the application responses, the third must
return a `308` to HTTPS and the last should negotiate against Towonel's
certificate through the passthrough filter chain.

## Rollback

The previous public Caddy listener is retained in Git history. To roll back,
restore the old `03-caddy-l4` stack and remove `03-envoy` in one commit;
Doco-CD cleans up obsolete auto-discovered containers before deploying the
restored stack.
