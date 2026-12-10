# Implementation Plan: Workload X.509

**Branch**: `005-workload-x509` | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/005-workload-x509/spec.md`

## Summary

The agent listens on its Workload API socket and serves `FetchX509SVID` and `FetchX509Bundles` as gRPC over a minimal HTTP/2 stack. The peer uid comes from the kernel. Matching entries are `unix:uid` only, parented by this agent. The CLI writes the SPIRE file names.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. HTTP/2 and protobuf for the messages in the workload contract are written in this tree. Zig 0.16's `std.http` has no HTTP/2 server.

**Storage**: The agent caches a leaf per entry ID until wave 008 defines refresh. The private key stays in the agent process and is sent only on the matching connection.

**Testing**: `zig build test` plus the CLI. A second test dials the socket without the security header. See [quickstart.md](./quickstart.md).

**Target Platform**: macOS (`LOCAL_PEERPID`) and Linux (`SO_PEERCRED`).

**Project Type**: Agent CLI and a Unix-socket server.

**Performance Goals**: A local fetch returns the first stream message within 2 seconds. No concurrent-workload target.

**Constraints**: Security header required. Other selector types do not match. JWT CLI exits 1. WIT methods return gRPC status unimplemented (12). Empty CRL. No foreign bundles. Socket mode 0666 inside a 0755 directory.

**Scale/Scope**: One agent, a handful of entries, one stream message per call in this wave.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The document is the identity | The leaf profile is the X.509-SVID authentication profile. One URI SAN. PKCS#8 key is unencrypted and is not logged. | Pass |
| II. The caller is who the kernel says | Uid is `SO_PEERCRED` or `LOCAL_PEERPID`. A uid in the protobuf is ignored. | Pass |
| III. A secret is shown once | The workload key is generated on the agent and written to the caller's `-write` directory mode 0600. It is not stored on the server. | Pass |
| IV. An implemented command matches SPIRE | `api fetch x509 -write` uses SPIRE's file names. The RPC names and the header match the Workload API. `api fetch jwt` exits 1. | Pass |
| V. Nothing is trusted that was not named | The parent must be this agent's ID or its alias. No other agent is consulted. | Pass |
| Product | Protobuf and HTTP/2 are in-tree. No third-party gRPC library. | Pass |
| Development workflow | Depends on wave 004. Selector types other than uid wait for wave 006. | Pass |

**Post-design re-check**: Passed. The wire format is [contracts/workload-x509.md](./contracts/workload-x509.md).

## Project Structure

### Documentation (this feature)

```text
specs/005-workload-x509/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── workload-x509.md
└── tasks.md             # later, /speckit-tasks
```

### Source Code (repository root)

```text
src/
├── agent_main.zig       # api fetch x509
├── peer.zig             # uid from the kernel
├── h2.zig               # prior-knowledge HTTP/2 for one connection
├── proto.zig            # encode and decode the X.509 messages
├── workload.zig         # match unix:uid, mint, serve
└── x509.zig             # workload leaf profile
```

**Structure Decision**: The agent asks the server to sign a public key over the node socket. The server already signs in wave 004. A new node command `sign` reuses that issuer. The Workload API never talks to the server socket directly.

## Command surface

```text
zpire-agent api fetch x509 [-socketPath <path>] -write <dir>
```

`api fetch jwt` and `api validate jwt` exit 1.

## Complexity Tracking

No constitution violation. An in-tree HTTP/2 subset is the smallest way to speak the Workload API without a third-party gRPC stack. The subset is limited to the frames in the contract.
