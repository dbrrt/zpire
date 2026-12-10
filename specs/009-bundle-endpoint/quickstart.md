# Quickstart: Bundle Endpoint

## Prerequisites

- Zig 0.16.0. No public network.
- The test writes a CA and a leaf for IP `127.0.0.1` into PEM files and points `serving_cert_file` at them.

## Run

```sh
zig build test
```

## What the tests show

1. `GET /` over TLS returns 200 and `application/json`. The keys and `spiffe_sequence` match `bundle show -format spiffe`. `spiffe_refresh_hint` is 300 when the config omits `refresh_hint`.
2. `GET /any/path` returns the same document.
3. `POST /` returns 405 and an empty body.
4. A cleartext `GET` does not return the JSON.
5. A config with `acme { domain_name = "example.org" email = "a@b.c" }` exits 1 and the port is closed.
6. Profile `https_spiffe` exits 1.
7. A serving certificate for a different IP exits 1.
8. With `ca_ttl` of 4 seconds, a fetch after the half-life shows two `x509-svid` keys and the higher sequence.
