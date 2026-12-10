# Quickstart: Workload X.509

## Prerequisites

- Zig 0.16.0. No public network.
- The test process knows its own uid and uses that as `unix:uid`.

## Run

```sh
zig build test
```

## What the tests show

1. Server, token, agent, and one entry for the test uid. `api fetch x509 -write` creates `svid.0.pem`, `svid.0.key`, and `bundle.0.pem`. The leaf verifies and the SAN is the entry's SPIFFE ID.
2. An entry for a different uid writes nothing and exits 1.
3. An entry that uses only `unix:path` writes nothing.
4. An entry parented by a different SPIFFE ID writes nothing.
5. A client that omits `workload.spiffe.io: true` receives gRPC status 7 and no key.
6. A WIT path receives gRPC status 12.
7. `api fetch jwt` exits 1.
8. The key file mode is 0600.
