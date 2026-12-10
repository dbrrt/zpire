# Quickstart: Join Token

## Prerequisites

- Wave 001's `zig build test` is the shape of a test. This wave's tests start their own server.
- Zig 0.16.0. No public network.

## Run

```sh
zig build test
```

## What the tests show

1. `token generate` prints one `Token:` line and exits 0.
2. The UUID does not appear under `data_dir` as text or as raw bytes. A restart still does not print it.
3. `-ttl 60` is accepted. `-ttl 0` and `-ttl -1` exit 1 and add no record.
4. `-spiffeID spiffe://<server-trust-domain>/myagent` exits 0. A foreign trust domain and `spiffe://example.org` with no path exit 1 and print no token.
5. `bundle show -format spiffe` is unchanged by a generate.
6. `entry create` still exits 1. That command is wave 003.
