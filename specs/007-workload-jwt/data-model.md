# Data Model: Workload JWT

## Token

- **Header**: `alg` `ES256`, `kid` thumbprint, `typ` `JWT`.
- **Payload**: `sub` SPIFFE ID, `aud` array of one or more strings, `exp` integer.
- **TTL**: the entry's JWT TTL, measured from the mint time. Default comes from wave 003's stored value.
- **Signature**: ECDSA P-256 SHA-256, JOSE base64url of the R and S integers, 32 bytes each.

The token is not stored. A later fetch mints another one.

## Validation inputs

- The compact token.
- The audience the caller asked to check. It must be an element of `aud`.
- The local bundle's `jwt-svid` keys. `kid`, when present, selects one. When absent, each key may be tried. A key with `use` `x509-svid` is not tried.
- Current time must be less than `exp`. No skew window.

## Failures

Rejected, and the CLI exits 1, when any of these hold:

- `alg` is not `ES256`
- `sub` is missing or is not a SPIFFE ID in the local trust domain
- `aud` is missing, empty, or does not contain the requested audience
- `exp` is missing or not in the future
- the signature does not verify
- the caller of `FetchJWTSVID` has no matching entry, or named a `-spiffeID` that did not match

## Bundles response

Map keyed by `spiffe://<trust-domain>`. The value is a JWK Set whose keys all have `use` `jwt-svid`. The X.509 authority is not in that set.

## Order

Several tokens follow the wave 006 sort of the entries they came from.
