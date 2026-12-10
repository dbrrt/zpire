# Quickstart: Server and Authority

## Prerequisites

- Zig 0.16.0 on `PATH`.
- A writable temporary directory. No public network.

## Run

```sh
zig build test
```

The tests start `zpire-server` themselves. They do not share `/tmp/spire-server` with a server the operator left running. Each test uses its own `data_dir` and socket paths.

## What the tests show

1. A config for `example.org` reaches `Server is healthy.`
2. `bundle show` is one PEM certificate. `bundle show -format spiffe` has sequence 1, one `x509-svid` key, and one `jwt-svid` key.
3. Stopping and starting again on the same directory yields the same document and the same sequence.
4. A second `run` against a live data directory exits 1.
5. `plugins`, `bind_address`, an uppercase trust domain, and `ca_key_type = "rsa-2048"` exit 1 and leave no data directory.
6. A uid that is not the owner and not root cannot connect to the operator socket. The test drops privileges or uses the socket mode, and does not require a second human account when the mode bits already exclude `o+rwx`.
7. `token generate` exits 1.
8. `--version` prints `zpire-server 0.0.0` and does not create a directory.

## After the tests

Nothing is left listening. A failed test removes its temporary directory.
