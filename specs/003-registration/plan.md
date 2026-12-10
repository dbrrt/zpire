# Implementation Plan: Registration Entries

**Branch**: `003-registration` | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/003-registration/spec.md`

## Summary

Add `entry create`, `entry show`, and `entry delete`. Entries live in the wave 001 state file. Selectors are stored and not matched. SPIFFE ID checks gain the path rules `id.zig` did not need for a pathless authority.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None.

**Storage**: The state file gains an entry list. Entry IDs are UUIDs and do not change across a rewrite of the file.

**Testing**: `zig build test`. See [quickstart.md](./quickstart.md).

**Target Platform**: Host executable, macOS and Linux.

**Project Type**: CLI.

**Performance Goals**: Show returns a local list. No pagination in this wave.

**Constraints**: Same trust domain. At least one selector. Reject the flags in the entry contract. Do not open a Workload API socket. Do not bump the bundle sequence.

**Scale/Scope**: Entries are an append-only list until delete. A few dozen in tests.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The document is the identity | Parent and SPIFFE ID pass the SPIFFE ID rules before they are stored. No SVID is minted. | Pass |
| II. The caller is who the kernel says | Selectors are not evaluated. Nothing is issued from a uid in the command. | Pass |
| III. A secret is shown once | Entry IDs are not secrets. Token records are untouched. | Pass |
| IV. An implemented command matches SPIRE | `entry create`, `show`, and `delete` follow the entry contract. `-federatesWith` and the other deferred flags exit 1. | Pass |
| V. Nothing is trusted that was not named | A parent in another trust domain is rejected. | Pass |
| Product | No new dependency. | Pass |
| Development workflow | Depends on wave 001. Does not require wave 002. | Pass |

**Post-design re-check**: Passed. `-federatesWith` stays illegal until wave 010, where the contract adds it.

## Project Structure

### Documentation (this feature)

```text
specs/003-registration/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── entry.md
└── tasks.md             # later, /speckit-tasks
```

### Source Code (repository root)

```text
src/
├── server_main.zig      # entry argv
├── id.zig               # path rules added
├── operator.zig         # cmd "entry"
└── store.zig            # entry list
```

**Structure Decision**: Path checks belong in `id.zig` so wave 004's agent ID and wave 005's issued SAN use the same function. No matcher module until wave 005.

## Command surface

```text
zpire-server entry create -parentID <id> -spiffeID <id> -selector <type:value> [...]
    [-ttl <seconds>] [-x509SVIDTTL <seconds>] [-jwtSVIDTTL <seconds>] [-hint <text>]
    [-socketPath <path>]
zpire-server entry show [-socketPath <path>]
zpire-server entry delete -entryID <uuid> [-socketPath <path>]
```

Fields and refusals are [contracts/entry.md](./contracts/entry.md).

## Complexity Tracking

No constitution violation.
