# Implementation Plan: Join Token

**Branch**: `002-join-token` | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/002-join-token/spec.md`

## Summary

Add `zpire-server token generate`. The server stores a SHA-256 of the UUID, an expiry, and an optional alias. The CLI prints the UUID once. The bundle sequence does not change.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. The hash is `std.crypto.hash.sha2.Sha256`. The UUID is 16 bytes from `std.crypto.random`.

**Storage**: The wave 001 state file gains a list of token records. The raw UUID is not a field.

**Testing**: `zig build test`. See [quickstart.md](./quickstart.md).

**Target Platform**: Host executable, macOS and Linux.

**Project Type**: CLI, still `zpire-server` only.

**Performance Goals**: One generate returns within 1 second on a local socket.

**Constraints**: Positive `-ttl` in seconds. Alias must pass `id.zig`. No new listener. Restart keeps unexpired, unconsumed records.

**Scale/Scope**: The token list is the only new state. Presentation is wave 004.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The document is the identity | No SVID is issued. The alias is checked with the SPIFFE ID rules. | Pass |
| II. The caller is who the kernel says | The operator socket peer check from wave 001 is unchanged. | Pass |
| III. A secret is shown once | The state stores SHA-256 only. The CLI prints the UUID once. | Pass |
| IV. An implemented command matches SPIRE | `token generate`, `-ttl`, `-spiffeID`, and `-socketPath` match the token contract. Unknown flags exit 1. | Pass |
| V. Nothing is trusted that was not named | The token is not read from the environment. | Pass |
| Product | No new dependency. Tests in Zig sources. | Pass |
| Development workflow | Depends on wave 001. Does not start wave 003. | Pass |

**Post-design re-check**: Passed. Replay and expiry are stored now and enforced in [wave 004](../004-agent-attest/contracts/agent.md).

## Project Structure

### Documentation (this feature)

```text
specs/002-join-token/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── token.md
└── tasks.md             # later, /speckit-tasks
```

### Source Code (repository root)

```text
src/
├── server_main.zig      # token generate argv
├── operator.zig         # cmd "token"
└── store.zig            # token records
```

**Structure Decision**: No new executable. `id.zig` from wave 001 checks the alias. A consumed flag exists on the record so wave 004 does not invent a second store.

## Command surface

`zpire-server token generate [-socketPath PATH] [-ttl SECONDS] [-spiffeID SPIFFE_ID]`

The output line and the stored fields are [contracts/token.md](./contracts/token.md).

## Complexity Tracking

No constitution violation.
