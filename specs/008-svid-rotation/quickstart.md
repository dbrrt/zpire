# Quickstart: SVID Rotation

## Prerequisites

- Zig 0.16.0. No public network.
- Server config sets `ca_ttl` to `4s` and `default_x509_svid_ttl` to `4s`. The entry uses that X.509 TTL.

## Run

```sh
zig build test
```

The rotation tests take on the order of 10 seconds because they wait for real expiries.

## What the tests show

1. Before 2 seconds, the bundle has sequence 1 and one X.509 key. After the half-life, sequence 2 and two X.509 keys and two JWT keys.
2. A leaf fetched before the overlap still verifies against the overlap bundle.
3. A leaf fetched during the overlap chains to the successor and verifies.
4. An HTTP/2 client that stays on `FetchX509SVID` reads a second message with a different leaf before the first leaf's not-after.
5. After the original 4 seconds, the first certificate is gone, sequence is 3, and the saved pre-overlap leaf fails verification.
6. A restart during the overlap keeps sequence 2 and exactly two X.509 keys.
7. `api fetch jwt` during the overlap verifies under the successor key.
