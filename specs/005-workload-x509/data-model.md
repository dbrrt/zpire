# Data Model: Workload X.509

## Peer

- **Uid**: from the kernel, for this connection. Not taken from the request.
- **Gid and path**: read in wave 006. This wave may read them and must not use them for matching.

## Match

An entry matches when all of the following hold:

- `parent_id` is the agent's join-token SPIFFE ID or its alias
- every selector is `unix:uid:<n>` and each `n` equals the peer uid
- there is at least one selector

Any `unix:gid`, `unix:user`, `unix:group`, or `unix:path` selector makes the entry not match, even if a `unix:uid` on the same entry matches.

## Issued leaf

- **SPIFFE ID**: the entry's SPIFFE ID. One URI SAN.
- **Chain**: leaf first, then the current root. DER.
- **Key**: PKCS#8, unencrypted, generated for this issuance. File mode 0600 when the CLI writes it.
- **Life**: the entry's X.509 TTL.
- **Basic constraints**: `cA` false.
- **Key usage**: `digitalSignature`. No `keyCertSign`. No `cRLSign`.
- **Extended key usage**: `serverAuth` and `clientAuth`.
- **Bundle**: the current X.509 authorities of the local trust domain, DER concatenation in the protobuf `bundle` field.

## Response order

Sort matching entries by SPIFFE ID bytes, then by entry ID. That order is already the wave 006 order so this wave does not invent a second one. File index `N` follows the sort.

## What the response does not carry

- A CRL
- A foreign bundle
- A JWT
- A second URI SAN

## Stream

This wave writes one `X509SVIDResponse` and may end the stream. The message is the full set, not a delta.
