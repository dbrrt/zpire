# Contract: Workload JWT

Extends the wave 005 HTTP/2 rules, including the security header.

## Paths

- `/SpiffeWorkloadAPI/FetchJWTSVID` — one response message, not a stream
- `/SpiffeWorkloadAPI/ValidateJWTSVID` — one response
- `/SpiffeWorkloadAPI/FetchJWTBundles` — a stream; this wave sends one message and may end it

Missing header: status 7. No matching entry on `FetchJWTSVID`: status 7. Bad token on validate: status 3 (`INVALID_ARGUMENT`). `FetchJWTBundles` with no matching entry still returns status 0 and the local set.

## Messages

`JWTSVIDRequest`:

- field 1, repeated string `audience` (at least one)
- field 2, string `spiffe_id` (optional)

`JWTSVIDResponse`:

- field 1, repeated message `svids`

`JWTSVID`:

- field 1, string `spiffe_id`
- field 2, string `svid` (the compact token)
- field 3, string `hint` (omitted when empty)

`ValidateJWTSVIDRequest`:

- field 1, string `audience`
- field 2, string `svid`

`ValidateJWTSVIDResponse`:

- field 1, string `spiffe_id`
- field 2, string `claims` — JSON object text containing at least `sub`, `aud`, and `exp`

`JWTBundlesResponse`:

- field 1, map string to bytes, keyed by the trust-domain SPIFFE ID. Bytes are a JWK Set.

## CLI

```text
zpire-agent api fetch jwt -audience reports [-audience more] [-spiffeID <id>] [-socketPath <path>]
```

One block per token, in sort order:

```text
SPIFFE ID: spiffe://example.org/myservice
Token: <compact jwt>
```

A blank line between blocks when there are two.

```text
zpire-agent api validate jwt -audience reports -svid <compact> [-socketPath <path>]
```

Success prints one line:

```text
SPIFFE ID: spiffe://example.org/myservice
```

No `-audience`, a missing `-svid`, or a bad token: exit 1, and that success line is not printed.

## Node frame

```json
{"cmd":"mint-jwt","spiffe_id":"spiffe://example.org/myservice","audience":["reports"],"ttl":300}
```

Response:

```json
{"ok":true,"token":"<compact>"}
```

The server mints only for an entry parented by the calling agent. It does not write the token to its log.
