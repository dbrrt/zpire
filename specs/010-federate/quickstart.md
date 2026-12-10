# Quickstart: Federate

## Prerequisites

- Zig 0.16.0. No public network.
- Two servers, trust domains `example.org` and `other.test`, on separate data directories.
- `other.test` serves wave 009 on `127.0.0.1` with a certificate that chains to a root the test writes.
- The test sets `SSL_CERT_FILE` to that root for the `example.org` server process only.

## Run

```sh
zig build test
```

## What the tests show

1. `federation create -trustDomain other.test -bundleEndpointURL https://127.0.0.1:<port> -bundleEndpointProfile https_web` exits 0. `federation show` prints sequence 1.
2. With `SSL_CERT_FILE` unset, the same create against that private root exits 1 and `federation list` is empty.
3. A second fetch served with `spiffe_sequence` 0 exits 1 and show still prints sequence 1. A fetch with sequence 2 updates show.
4. An entry with `-federatesWith other.test` sees `other.test` in `FetchX509Bundles`. An entry without the flag does not.
5. A JWT minted by `other.test` validates for the federated uid and fails for the other uid.
6. A leaf from `other.test` verifies against the fetched anchors for the federated workload and is not checked against `example.org`'s authority.
7. `federation delete -id spiffe://other.test` removes the row. A later bundle fetch omits `other.test`.
8. `https_spiffe` and `http://127.0.0.1/bundle` exit 1.
9. `example.org` still refuses to mint a SPIFFE ID in `other.test`.
