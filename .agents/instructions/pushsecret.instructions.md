# PushSecret authoring and review

Load this file when creating, changing, or reviewing an ESO PushSecret that writes to OpenBao. The detailed workflow lives in the reusable `pushsecret-openbao` skill; repository-specific policy and bootstrap details are in `opentofu/openbao/README.md`.

## Required invariants

- Every PushSecret pushes exactly one property into an existing flat `kv/<app>` entry. Never use `kv/generated/*`, `kv/<app>-oidc`, or another side path.
- Set `spec.deletionPolicy: None` explicitly.
- OpenBao write permissions are an explicit allowlist of `kv/data/<entry>` and `kv/metadata/<entry>` paths. Never grant wildcard data writes.
- Preserve existing sibling fields. Inspect the target ExternalSecret and source-owning CR/DatabaseRole, check destination collisions, and resolve any value conflict before proceeding.
- Existing KV entries require `custom_metadata: {managed-by: external-secrets}` for ESO v3 PushSecret writes. Put one-time tag commands in the OpenBao bootstrap workflow; do not attempt them with a read-only agent identity.
- Honor the source Secret's actual namespace, name, and key overrides. Exclude public PKCE clients and the OpenBao `bao` client; keep `bao` on its 1Password-backed `clientSecretRef`.

## Validation

- Render and confirm each PushSecret appears exactly once with the intended namespace, source Secret/key, flat target entry/property, and `deletionPolicy: None`.
- Verify live Ready conditions per PushSecret; aggregate metrics are not proof of each object's status.
- For source/destination equality claims, compare only in private memory and emit match/mismatch. Never print or persist secret values or derived artifacts (hashes, encodings, lengths) in terminal output, logs, transcripts, or chat. If execution/output privacy is uncertain, stop and report the specific evidence gap.
- For a merge gate, inspect target field names and metadata before writing; after writing, verify only intended properties changed and sibling values remained unchanged through private boolean-only comparisons.
- Keep merge and deployment approval gates distinct. Do not merge or deploy without explicit approval.
