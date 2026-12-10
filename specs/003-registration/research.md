# Research: Registration Entries

## Decision: Extend `id.zig` with the path rules

**Rationale**: Wave 001 only checked a trust-domain host. An entry has a path. The SPIFFE ID spec forbids a query, a fragment, a trailing slash, an empty segment, `.`, `..`, percent-encoding, and a segment outside `[A-Za-z0-9._-]`. The host must already be lowercase. The whole ID is at most 2048 bytes. The same function returns the trust domain and the path so later waves do not re-parse.

**Alternatives considered**: Checking only "starts with spiffe://" would store IDs that wave 005 would then have to refuse at issue time, after the operator thought the entry was valid.

## Decision: Selectors are an ordered list of type and value

**Rationale**: SPIRE treats the list as a conjunction. Order is preserved for `entry show` so the operator sees the selectors they typed. Types are the five Unix selectors. `unix:uid` and `unix:gid` must be decimal integers with no sign and no leading junk. `unix:path` must be absolute. The value is not resolved against the system in this wave.

**Alternatives considered**: Evaluating `unix:user` at create time would reject an entry for a user that does not exist yet, which SPIRE does not do. Matching is wave 006.

## Decision: TTLs are three stored integers

**Rationale**: The X.509 life and the JWT life can differ. `-ttl` sets both. `-x509SVIDTTL` and `-jwtSVIDTTL` override one side. When `-ttl` is omitted, the X.509 life is `default_x509_svid_ttl` and the JWT life is `default_jwt_svid_ttl` from the server config. The printed `TTL:` line is the X.509 life, which is what SPIRE's quickstart shows as `TTL`.

**Alternatives considered**: One TTL field would make `-jwtSVIDTTL` a lie. Printing only the flag the user passed would hide the life the server will actually use.

## Decision: Hint uniqueness waits until wave 006

**Rationale**: This spec allows a hint and limits it to 1024 bytes. Uniqueness across a parent is a matching rule, specified when more than one SVID can be returned with a hint the caller relies on. Storing a duplicate hint now does not issue a document.

**Alternatives considered**: Enforcing uniqueness early is harmless but belongs with the wave that defines the failure the caller sees.
