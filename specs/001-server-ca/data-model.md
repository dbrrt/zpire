# Data Model: Server and Authority

## Trust domain

- **Host**: the `trust_domain` string. Lowercase letters, digits, `.`, `-`, `_`. No empty host, no port, no userinfo, no percent-encoding. At most 255 bytes.
- **SPIFFE ID of the authority**: `spiffe://<host>` with no path, no query, and no fragment.

## X.509 authority

- **Certificate**: DER bytes of the self-signed signing certificate.
- **Private key**: 32-byte P-256 seed, stored separately, mode 0600.
- **Not-before / not-after**: not-before is the time of first start. Life is `ca_ttl` (default 24 hours).
- **Identity**: one URI SAN, the authority SPIFFE ID. `cA` true. `keyCertSign` set. `keyCertSign` is not a leaf use; this certificate is not an authentication SVID.

## JWT signing key

- **Private key**: 32-byte P-256 seed, mode 0600.
- **Public JWK**: `kty` `EC`, `crv` `P-256`, `x`, `y`, `use` `jwt-svid`, `kid` thumbprint.
- **Life**: the key does not expire on its own in this wave. It is retired with the X.509 authority in wave 008.

## Bundle

- **Sequence**: integer, starts at 1. Unchanged by restart.
- **Keys**: exactly one `x509-svid` (the authority, with `x5c` holding one certificate) and one `jwt-svid`.
- **Refresh hint**: absent until wave 009 sets `spiffe_refresh_hint`.

## Server state file

Fields: trust domain, bundle sequence, paths of the two key files, certificate DER, not-before, not-after, the three TTL settings.

Validation: the file is readable only inside a 0700 directory. A second `run` on the same directory exits 1 while the first process holds the lock. The lock is a lock file in the directory, released on exit.

## State transitions

1. **Absent** → **created**: first `run` on an empty or missing directory. Sequence 1.
2. **created** → **created**: restart loads the same certificate and the same JWT key. Sequence stays 1.
3. No transition in this wave deletes or rotates either key.

## Operator socket peer

The peer uid must be the server's effective uid or 0. Any other uid is disconnected before a command runs.
