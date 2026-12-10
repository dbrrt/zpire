# Implementation Plan: Unix Selectors

**Branch**: `006-unix-selectors` | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/006-unix-selectors/spec.md`

## Summary

Extend the wave 005 matcher. The peer now contributes gid, user name, primary group name, and executable path. An entry matches only when every selector matches. Hint uniqueness is enforced at `entry create`.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. Names use the platform account database through the libc calls Zig already links on a host build (`getpwuid`, `getgrgid`). Paths use `readlink` of `/proc/<pid>/exe` on Linux and `proc_pidpath` on macOS.

**Storage**: Entries gain no new field. `entry create` reads existing hints for the same parent before it appends.

**Testing**: `zig build test`. Path tests use the test binary's own path. See [quickstart.md](./quickstart.md).

**Target Platform**: macOS and Linux.

**Project Type**: CLI and matcher.

**Performance Goals**: A fetch stays within the wave 005 bound. Name lookup is one call per connection.

**Constraints**: Conjunction only. No supplementary groups. Relative paths rejected at create. JWT still unavailable.

**Scale/Scope**: The five selector types. No new RPC.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The document is the identity | Each matching entry still produces one leaf with one URI SAN. | Pass |
| II. The caller is who the kernel says | Path, uid, and gid come from the peer. Names are the system names for those ids. | Pass |
| III. A secret is shown once | No new secret. Key files stay mode 0600. | Pass |
| IV. An implemented command matches SPIRE | The five `unix:` selectors match SPIRE's Unix attestor for those names. Supplementary groups are not implemented and there is no flag that pretends they are. | Pass |
| V. Nothing is trusted that was not named | A selector value in the gRPC request is ignored. | Pass |
| Product | No new dependency. | Pass |
| Development workflow | Depends on wave 005. Does not implement wave 007. | Pass |

**Post-design re-check**: Passed.

## Project Structure

### Documentation (this feature)

```text
specs/006-unix-selectors/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── selectors.md
└── tasks.md             # later, /speckit-tasks
```

### Source Code (repository root)

```text
src/
├── peer.zig             # gid, names, executable path
├── workload.zig         # conjunction
└── operator.zig         # hint uniqueness on entry create
```

**Structure Decision**: The sort from wave 005 stays. This wave fills in the peer facts that sort already assumed.

## Complexity Tracking

No constitution violation. The sort order is a zpire rule, recorded in the spec, because SPIRE leaves the list order unspecified.
