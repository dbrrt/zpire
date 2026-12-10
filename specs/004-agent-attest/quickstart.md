# Quickstart: Agent Attestation

## Prerequisites

- Zig 0.16.0. No public network.
- Tests start one `zpire-server` and one or two `zpire-agent` processes, each with its own temporary directory.

## Run

```sh
zig build test
```

## What the tests show

1. `bundle show` is written to a file. `token generate` feeds `-joinToken`. The agent prints nothing secret. `healthcheck` prints `Agent is healthy.` `agent list` shows the join-token SPIFFE ID.
2. The leaf verifies against that bootstrap file and has exactly one URI SAN.
3. A second agent with the same token exits 1 and `agent list` still has one row.
4. `-ttl 1`, a short sleep, then `run` exits 1 and lists no agent.
5. A bootstrap file of a different authority exits 1. A following run with the real file succeeds, which shows the token was not consumed.
6. `insecure_bootstrap = true` and `server_address = "127.0.0.1"` each exit 1 before the token is consumed.
7. After both processes are killed, starting them again on the same directories becomes healthy without `-joinToken`.
8. `api fetch x509` exits 1. That command is wave 005.
