# Implementation Plan: SVID Rotation

**Branch**: `008-svid-rotation` | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/008-svid-rotation/spec.md`

## Summary

At half of `ca_ttl`, publish a successor X.509 authority and a successor JWT key, bump `spiffe_sequence`, and sign new documents with the successor. Keep the old keys until the old certificate expires. The agent refreshes its own leaf at half of its SVID life. An open X.509 stream receives a second full response.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. A timer in the server and the agent checks life at least once a second. Tests use a 4-second `ca_ttl`.

**Storage**: The state file holds up to two X.509 authorities and two JWT keys, each marked current or retiring. The sequence is monotonic across restart.

**Testing**: `zig build test` with short TTLs. One test holds the HTTP/2 stream open. See [quickstart.md](./quickstart.md).

**Target Platform**: macOS and Linux.

**Project Type**: Server and agent lifetime logic.

**Performance Goals**: A successor appears within 2 seconds after the half-life, given a 1-second check interval. No other target.

**Constraints**: At most one successor. New documents use the successor once it exists. Restart does not mint a third key. No new CLI.

**Scale/Scope**: Two generations, then one again after expiry.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The document is the identity | Both generations are real X.509 authorities and real JWT keys. A leaf still has one URI SAN. | Pass |
| II. The caller is who the kernel says | Rotation does not skip the matcher. A stream update re-reads the peer. | Pass |
| III. A secret is shown once | Retiring a key deletes that seed from the state. It is not archived in a log. | Pass |
| IV. An implemented command matches SPIRE | `bundle show` grows a second PEM certificate during overlap and returns to one after expiry. No new flag pretends to be SPIRE's rotation command. | Pass |
| V. Nothing is trusted that was not named | The successor is signed by the current authority, then trusted because it is in the bundle the server itself publishes. No outside key is imported. | Pass |
| Product | No new dependency. | Pass |
| Development workflow | Depends on waves 006 and 007 so both document types rotate. | Pass |

**Post-design re-check**: Passed.

## Project Structure

### Documentation (this feature)

```text
specs/008-svid-rotation/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── rotation.md
└── tasks.md             # later, /speckit-tasks
```

### Source Code (repository root)

```text
src/
├── store.zig            # two generations, sequence
├── x509.zig             # successor certificate
├── workload.zig         # keep the stream, write a second message
└── node.zig             # agent renews before half-life
```

**Structure Decision**: The wave 005 handler stops closing the X.509 stream after the first message. JWT fetch stays a single response; the next fetch picks up the new key. There is no JWT stream in the SPIFFE API for `FetchJWTSVID`.

## Complexity Tracking

No constitution violation. Retiring the JWT key on the X.509 certificate's clock is the spec's rule, not a second lifetime.
