# Contract: Workload X.509

## Socket

`agent.socket_path`, default `/tmp/spire-agent/public/api.sock`. Directory mode 0755. Socket mode 0666.

## HTTP/2

Prior knowledge. Client preface `PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n`, then SETTINGS. gRPC request:

- `:method` `POST`
- `:scheme` `http`
- `:path` `/SpiffeWorkloadAPI/FetchX509SVID` or `/SpiffeWorkloadAPI/FetchX509Bundles`
- `content-type` `application/grpc`
- `workload.spiffe.io` `true`
- `te` `trailers`

The body is a gRPC length-prefixed message: 1 flag byte (0), 4-byte big-endian length, then protobuf. The response uses the same framing. Trailers include `grpc-status` and `grpc-message`.

Status codes used here:

| Code | When |
|------|------|
| 0 | One full response was sent |
| 7 | Header missing, or no entry matched |
| 12 | A WIT path (`/SpiffeWorkloadAPI/FetchWITSVID`, `/SpiffeWorkloadAPI/FetchWITBundles`, and any other `WIT` path) |

## Protobuf fields that must round-trip

`X509SVIDResponse`:

- field 1, repeated message `svids`
- field 2, repeated bytes `crl` (empty, so omitted)
- field 3, map `federated_bundles` (empty, so omitted)

`X509SVID`:

- field 1, string `spiffe_id`
- field 2, bytes `x509_svid` (DER chain, leaf first)
- field 3, bytes `x509_svid_key` (PKCS#8)
- field 4, bytes `bundle` (DER bundle of the local trust domain)
- field 5, string `hint` (omitted when empty)

`X509BundlesResponse`:

- field 1, repeated bytes `crl` (omitted)
- field 2, map string to bytes `bundles`, keyed by `spiffe://<trust-domain>`

`X509SVIDRequest` and `X509BundlesRequest` are empty messages.

## CLI

```text
zpire-agent api fetch x509 [-socketPath <path>] -write <dir>
```

Writes `svid.N.pem`, `svid.N.key`, and `bundle.0.pem`. PEM certificates use the usual `BEGIN CERTIFICATE` block. The key uses `BEGIN PRIVATE KEY`. Exit 0 only when at least one SVID was written. Exit 1 writes none of those files.

```text
zpire-agent api fetch jwt
zpire-agent api validate jwt
```

Exit 1. They do not open a successful gRPC call that returns a token.

## Node frame added

Agent → server, after the wave 004 hello:

```json
{"cmd":"sign","spiffe_id":"spiffe://example.org/myservice","public_key":"<base64 SPKI>","ttl":3600}
```

Server → agent:

```json
{"ok":true,"leaf":"<base64 DER>","chain":["<leaf>","<root>"]}
```

The server signs only if the caller is an attested agent and `spiffe_id` is one that agent is allowed to issue under this wave's match rules. The server does not learn the uid. The agent is responsible for the match, and the server checks that the SPIFFE ID and parent are an entry whose parent is that agent. A `unix:uid` value is not re-checked on the server, because the server cannot see the peer of the Workload API socket. The agent's match is the authorization. The server's check stops an agent from asking for an entry parented by someone else.

## Leaf checks the test must perform

`Certificate.parse` and `Certificate.verify` against the root succeed. Exactly one URI SAN. `cA` is false. `keyCertSign` is unset. The SPIFFE ID has a non-root path.
