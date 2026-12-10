# Contract: zpire-server, wave 001

## Commands

```text
zpire-server --help
zpire-server --version
zpire-server run -config <file>
zpire-server healthcheck [-socketPath <path>]
zpire-server bundle show [-socketPath <path>] [-format pem|spiffe]
```

`--version` prints `zpire-server 0.0.0` and exits 0.

`--help` prints the commands above and exits 0. It does not create a directory.

Any other command, including `token`, `entry`, `agent`, and `federation`, exits 1.

Exit 0 is success. Exit 1 is failure. Failure prints one `zpire-server:` line on standard error. Success prints no such line.

## Config

The file is one block:

```text
server {
    data_dir = ".data/server"
    trust_domain = "example.org"
    socket_path = "/tmp/spire-server/private/api.sock"
    node_socket_path = "/tmp/spire-server/private/node.sock"
    ca_ttl = "24h"
    ca_key_type = "ec-p256"
    default_x509_svid_ttl = "1h"
    default_jwt_svid_ttl = "5m"
}
```

Required: `data_dir`, `trust_domain`.

Defaults: `socket_path` `/tmp/spire-server/private/api.sock`, `node_socket_path` `/tmp/spire-server/private/node.sock`, `ca_ttl` `24h`, `ca_key_type` `ec-p256`, `default_x509_svid_ttl` `1h`, `default_jwt_svid_ttl` `5m`.

`ca_key_type` accepts only `ec-p256`.

A duration is a positive integer, optionally followed by `s`, `m`, or `h`. Zero, a negative number, and any other unit are errors.

`bind_address`, `bind_port`, a `plugins` block, and any key not in the list above are errors. The data directory is not created.

The socket directory is created mode 0700. Both sockets are mode 0600.

## Operator frames

The CLI dials `socket_path`. Each message is a 4-byte big-endian length and then that many bytes of UTF-8 JSON. The length must be at most 1 MiB.

Requests:

```json
{"cmd":"healthcheck"}
{"cmd":"bundle","format":"pem"}
{"cmd":"bundle","format":"spiffe"}
```

Responses:

```json
{"ok":true}
{"ok":true,"pem":"<one PEM certificate>"}
{"ok":true,"spiffe":"<bundle json>"}
{"ok":false,"error":"<text>"}
```

`healthcheck` prints `Server is healthy.` when `ok` is true. Otherwise it exits 1 and does not print that sentence.

`bundle show` with no `-format`, or with `-format pem`, prints the PEM. `-format spiffe` prints the bundle JSON. Any other format exits 1.

A peer uid that is neither the server uid nor root receives no JSON body. The CLI exits 1.

## SPIFFE bundle document

```json
{
  "keys": [
    {
      "kty": "EC",
      "crv": "P-256",
      "x": "<base64url>",
      "y": "<base64url>",
      "use": "x509-svid",
      "x5c": ["<base64 DER>"],
      "kid": "<thumbprint>"
    },
    {
      "kty": "EC",
      "crv": "P-256",
      "x": "<base64url>",
      "y": "<base64url>",
      "use": "jwt-svid",
      "kid": "<thumbprint>"
    }
  ],
  "spiffe_sequence": 1
}
```

`x5c` is standard base64 of the DER certificate, one element. `x` and `y` are base64url without padding. The authority PEM is the `x5c` certificate.

## Authority certificate

- Version 3, self-signed, signature ECDSA with SHA-256.
- Subject and issuer are the trust domain string. The SPIFFE ID is the URI SAN, not the subject.
- Basic constraints critical, `cA` true.
- Key usage critical, `keyCertSign`.
- One URI SAN: `spiffe://<trust-domain>`.
- `std.crypto.Certificate.parse` and `verify` accept it as a self-signed certificate.
