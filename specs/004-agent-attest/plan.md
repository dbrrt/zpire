# Implementation Plan: Agent Attestation

**Branch**: `004-agent-attest` | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/004-agent-attest/spec.md`

## Summary

Ship `zpire-agent`. It dials the server's node socket, checks a signature against the bootstrap bundle, then presents the join token. The server marks the token consumed and returns an agent X.509-SVID. A later start of the same agent data directory renews that SVID without a new token.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. The agent uses the same `x509.zig`, `bundle.zig`, and `id.zig` as the server. ECDSA verify uses `std.crypto`.

**Storage**: Agent `data_dir` mode 0700 holds the agent private key and the last SVID. The server state gains an agent record and sets the token's consumed flag.

**Testing**: `zig build test` starts both processes. See [quickstart.md](./quickstart.md).

**Target Platform**: Host executable, macOS and Linux. Same user for both processes in the test.

**Project Type**: Two CLIs.

**Performance Goals**: A local attest finishes within 5 seconds, not counting a test that sleeps for a 1-second token.

**Constraints**: No TCP. `insecure_bootstrap` is a hard error before the token is sent. A failed server proof does not consume the token. The Workload API is not served.

**Scale/Scope**: One agent in the tests. `agent list` returns every attested record.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The document is the identity | The agent leaf has one URI SAN, the join-token SPIFFE ID, and verifies against the bootstrap bundle. | Pass |
| II. The caller is who the kernel says | The node socket uses the same uid check as the operator socket. No workload uid is read. | Pass |
| III. A secret is shown once | The token is consumed on success. A second presentation fails. The hash comparison uses the stored SHA-256. | Pass |
| IV. An implemented command matches SPIRE | `agent run -joinToken`, `agent healthcheck`, and `agent list` follow the agent contract. `server_address` and `insecure_bootstrap` exit 1. | Pass |
| V. Nothing is trusted that was not named | The only server trust is `trust_bundle_path`. A signature that does not verify against that file never reaches the token check. | Pass |
| Product | Same-host Unix socket. No SPIRE private gRPC. No C library. | Pass |
| Development workflow | Depends on waves 002 and 003. Alias entries are visible through `entry show`. | Pass |

**Post-design re-check**: Passed. The node frames are [contracts/agent.md](./contracts/agent.md). They are not a SPIRE Node API.

## Project Structure

### Documentation (this feature)

```text
specs/004-agent-attest/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── agent.md
└── tasks.md             # later, /speckit-tasks
```

### Source Code (repository root)

```text
build.zig                # adds zpire-agent
src/
├── agent_main.zig       # agent argv, help, version
├── config.zig           # agent { } subset added
├── node.zig             # client and server side of the node frames
├── x509.zig             # leaf issuance, agent profile
└── store.zig            # agent records, consumed flag
```

**Structure Decision**: `zpire-agent` is the second executable. It links the shared files and does not link a server `main`. The node socket, which wave 001 accepted and closed, now runs the frame handler.

## Command surface

```text
zpire-agent run -config <file> -joinToken <token>
zpire-agent healthcheck [-socketPath <path>]
zpire-agent --version
zpire-server agent list [-socketPath <path>]
```

`zpire-agent --version` prints `zpire-agent 0.0.0`.

## Complexity Tracking

No constitution violation. The node protocol is a new frame set because the constitution forbids SPIRE's private gRPC and also forbids trusting a server the bootstrap bundle did not name.
