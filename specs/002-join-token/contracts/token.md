# Contract: token generate

Extends [the wave 001 server contract](../../001-server-ca/contracts/server.md). Frames and the peer check are unchanged.

## Command

```text
zpire-server token generate [-socketPath <path>] [-ttl <seconds>] [-spiffeID <spiffe-id>]
```

Success prints one line and nothing else:

```text
Token: 11111111-1111-4111-8111-111111111111
```

The UUID is lowercase, version nibble 4, and the RFC 4122 variant. Exit 0.

Exit 1, no `Token:` line, and no new record, when:

- the server socket does not answer
- `-ttl` is missing a value, zero, negative, or not an integer
- `-spiffeID` is missing a value, is not a SPIFFE ID, has no path, or has a different trust domain
- an unknown flag is present

`-socketPath` defaults to `/tmp/spire-server/private/api.sock`.

## Operator frame

Request:

```json
{"cmd":"token","ttl":600}
{"cmd":"token","ttl":60,"alias":"spiffe://example.org/myagent"}
```

`ttl` is seconds. `alias` is omitted when `-spiffeID` was not passed.

Response:

```json
{"ok":true,"token":"<uuid>"}
{"ok":false,"error":"<text>"}
```

The CLI prints `Token: <uuid>` and does not write the token to standard error.

## Stored record

The state file's token list gains:

```json
{"hash":"<64 hex chars>","exp":0,"alias":"spiffe://example.org/myagent","consumed":false}
```

`alias` is omitted when there is none. `hash` is SHA-256 of the UUID text. A scan of `data_dir` after the command finds neither the UUID text nor those 16 bytes.

`bundle show -format spiffe` stays at the sequence wave 001 left, including after a restart.
