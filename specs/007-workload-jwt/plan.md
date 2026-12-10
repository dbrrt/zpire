# Implementation Plan: Workload JWT

**Branch**: `007-workload-jwt` | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/007-workload-jwt/spec.md`

## Summary

Serve `FetchJWTSVID`, `ValidateJWTSVID`, and `FetchJWTBundles`. The server signs ES256 tokens with the JWT key from wave 001. The agent matches the caller the same way as wave 006, then asks the server to mint. Validation uses the local bundle only.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. JWT is compact serialization: base64url, a JSON object, and `std.crypto.ecdsa` P-256 SHA-256. JSON numbers for `exp` are integers.

**Storage**: No new secret on disk. The signing seed remains the wave 001 JWT key. Issued tokens are not stored.

**Testing**: `zig build test`. Expiry uses `-jwtSVIDTTL 1` and a short sleep. See [quickstart.md](./quickstart.md).

**Target Platform**: macOS and Linux.

**Project Type**: CLI and three more RPCs on the existing HTTP/2 stack.

**Performance Goals**: A local fetch and a local validate each return within 2 seconds, ignoring the expiry sleep.

**Constraints**: Audience required. `alg` `ES256` only. `none` rejected. Foreign trust domains rejected. Tokens are not logged. X.509 behavior is unchanged.

**Scale/Scope**: One JWT key. One audience in the default test. Repeated `-audience` is supported.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The document is the identity | `sub`, `aud`, and `exp` are required. `sub` is a SPIFFE ID. `alg` is checked before the signature. | Pass |
| II. The caller is who the kernel says | The matcher is wave 006. `-spiffeID` only filters; it does not grant. | Pass |
| III. A secret is shown once | The CLI prints the token because the operator asked for it. The agent log does not. The server log does not. | Pass |
| IV. An implemented command matches SPIRE | `api fetch jwt -audience` and `api validate jwt -audience -svid` follow the JWT contract. | Pass |
| V. Nothing is trusted that was not named | Validation uses the local `jwt-svid` key only. Another trust domain fails. | Pass |
| Product | No JWT library. ES256 matches `ec-p256`. | Pass |
| Development workflow | Depends on wave 005's socket and wave 006's matcher. Rotation of this key is wave 008. | Pass |

**Post-design re-check**: Passed. [contracts/workload-jwt.md](./contracts/workload-jwt.md).

## Project Structure

### Documentation (this feature)

```text
specs/007-workload-jwt/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── workload-jwt.md
└── tasks.md             # later, /speckit-tasks
```

### Source Code (repository root)

```text
src/
├── jwt.zig              # ES256 compact JWT, claims check
├── proto.zig            # JWT request and response messages
├── workload.zig         # FetchJWTSVID, Validate, FetchJWTBundles
├── agent_main.zig       # api fetch jwt, api validate jwt
└── node.zig             # cmd "mint-jwt" and the server signer
```

**Structure Decision**: The server holds the only JWT private key. The agent sends the SPIFFE ID, the audiences, and the TTL. The server checks the entry the same way `sign` checks a parent, and returns the compact token.

## Command surface

```text
zpire-agent api fetch jwt [-socketPath <path>] -audience <value> [-audience <value> ...] [-spiffeID <id>]
zpire-agent api validate jwt [-socketPath <path>] -audience <value> -svid <token>
```

## Complexity Tracking

No constitution violation.
