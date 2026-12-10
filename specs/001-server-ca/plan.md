# Implementation Plan: Server and Authority

**Branch**: `001-server-ca` | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-server-ca/spec.md`

## Summary

Ship `zpire-server`. `run -config` creates one trust domain, a self-signed ECDSA P-256 authority, and one JWT signing key, then listens on two private Unix sockets. `healthcheck` and `bundle show` talk to the operator socket. Decisions are in [research.md](./research.md).

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. Parsing and verification of the certificate use `std.crypto.Certificate`. ECDSA P-256 and SHA-256 use `std.crypto`. Unix sockets use `std.posix`. Issuance is a DER writer in this tree, because the standard library does not issue certificates.

**Storage**: A directory at `data_dir`, mode 0700. Private keys are mode 0600. The state file is replaced by writing a temporary file, fsyncing it, and renaming it over the previous state.

**Testing**: `zig build test`. A test starts the server, calls `healthcheck` and `bundle show`, restarts, and compares the bundle. See [quickstart.md](./quickstart.md).

**Target Platform**: Host executable, macOS and Linux. Not freestanding wasm.

**Project Type**: CLI (`zpire-server` only in this wave).

**Performance Goals**: A local `run` answers `healthcheck` within 5 seconds. No throughput target.

**Constraints**: One trust domain. `ec-p256` only. No TCP listener. Unknown config keys, `plugins`, `bind_address`, and `bind_port` fail before the data directory is created. The node socket accepts a connection and closes it until wave 004.

**Scale/Scope**: One server process. Version string `0.0.0`.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The document is the identity | The authority certificate is a pathless SPIFFE ID. The bundle contains only that key and the JWT key. Private keys stay in `data_dir`. | Pass |
| II. The caller is who the kernel says | No workload is issued. The operator socket accepts only the server uid and root. | Pass |
| III. A secret is shown once | No join token yet. The data directory is mode 0700. | Pass |
| IV. An implemented command matches SPIRE | `run`, `healthcheck`, `bundle show`, and `--version` follow the server contract. `token`, `entry`, `agent`, and `federation` exit 1. | Pass |
| V. Nothing is trusted that was not named | The only authority is the one this process writes into the named data directory. No environment variable is read. | Pass |
| Product | Zig 0.16.0, no C library, no TCP, tests in Zig sources. | Pass |
| Development workflow | First wave. Nothing to implement before it. | Pass |

**Post-design re-check**: Passed. The command surface is [contracts/server.md](./contracts/server.md). The operator frame format is part of that contract and is not SPIRE's gRPC API, which this constitution does not adopt.

## Project Structure

### Documentation (this feature)

```text
specs/001-server-ca/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── server.md
└── tasks.md             # later, /speckit-tasks
```

### Source Code (repository root)

```text
build.zig
build.zig.zon            # version 0.0.0, zig 0.16.0, no dependencies
src/
├── server_main.zig      # argv, help, version, process exit
├── config.zig           # server { } subset
├── id.zig               # trust-domain checks
├── asn1.zig             # DER writer for the authority certificate
├── x509.zig             # issue the authority, confirm std can parse it
├── bundle.zig           # PEM and the SPIFFE bundle document
├── store.zig            # atomic state under data_dir
└── operator.zig         # both sockets, healthcheck, bundle show
```

**Structure Decision**: One executable, `zpire-server`. Tests are `test` blocks in these files. There is no `tests/` tree. Later waves add `zpire-agent` and new files. They do not replace this layout.

## Command surface

`zpire-server run -config FILE`

`zpire-server healthcheck [-socketPath PATH]`

`zpire-server bundle show [-socketPath PATH] [-format pem|spiffe]`

The bytes, the config keys, and the error lines are [contracts/server.md](./contracts/server.md). `--version` prints `zpire-server 0.0.0`.

## Complexity Tracking

No constitution violation. A DER writer is required because Zig 0.16 can verify a certificate and cannot issue one. A file store is required because a C datastore is forbidden.
