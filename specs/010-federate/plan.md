# Implementation Plan: Federate

**Branch**: `010-federate` | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/010-federate/spec.md`

## Summary

`federation create`, `list`, `show`, `delete`, and `refresh` record one foreign trust domain and fetch its bundle with `std.crypto.tls.Client`. `-federatesWith` on an entry controls which workloads receive that bundle. Validation of a foreign X.509-SVID and JWT-SVID uses the fetched keys.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. HTTPS uses `std.crypto.tls.Client` and `std.crypto.Certificate.Bundle`. When `SSL_CERT_FILE` is set, those PEM roots are added before the dial. The system store is still loaded.

**Storage**: The state file gains federation records: trust domain, URL, profile, last bundle JSON, last sequence. Entries gain a list of federated trust domain names.

**Testing**: Two servers. The foreign one is wave 009. `SSL_CERT_FILE` points at the test root. See [quickstart.md](./quickstart.md).

**Target Platform**: macOS and Linux.

**Project Type**: CLI plus a fetch on the server.

**Performance Goals**: A refresh against loopback returns within 5 seconds. No background-poll requirement beyond storing `spiffe_refresh_hint`.

**Constraints**: `https` and `https_web` only. Lower sequence does not replace. Same sequence with different keys does not replace. This server does not issue foreign SVIDs. `federation update` and `-data` exit 1. A config relationship and a dynamic relationship for the same domain fail startup.

**Scale/Scope**: One foreign domain in the tests. The commands accept a list.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The document is the identity | A foreign leaf is checked with the X.509-SVID rules against the fetched anchors. A foreign JWT uses the fetched `jwt-svid` keys only. | Pass |
| II. The caller is who the kernel says | `-federatesWith` does not change who matches. It changes which bundles a match receives. | Pass |
| III. A secret is shown once | The fetched document is public keys. It is stored. Tokens and seeds are not. | Pass |
| IV. An implemented command matches SPIRE | The five federation commands and `-federatesWith` follow the federation contract. `https_spiffe`, `update`, and `-data` exit 1. | Pass |
| V. Nothing is trusted that was not named | No fetch happens until `federation create` or a `federates_with` block. `SSL_CERT_FILE` is the constitution's only environment trust input. | Pass |
| Product | The client is the standard-library TLS client. Tests set `SSL_CERT_FILE` and do not touch the system store. | Pass |
| Development workflow | Depends on wave 009. Last of the first ten waves. | Pass |

**Post-design re-check**: Passed. [contracts/federation.md](./contracts/federation.md).

## Project Structure

### Documentation (this feature)

```text
specs/010-federate/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── federation.md
└── tasks.md             # later, /speckit-tasks
```

### Source Code (repository root)

```text
src/
├── federate.zig         # HTTPS GET, sequence rules, SSL_CERT_FILE
├── operator.zig         # federation commands, -federatesWith
├── workload.zig         # attach foreign bundles for matching entries
├── jwt.zig              # validate against the subject's trust domain
└── store.zig            # relationship records
```

**Structure Decision**: The fetch runs in the server process, not the CLI, so the stored bundle survives after the command exits. The CLI only sends operator frames. An open X.509 stream gets a new message when a relationship is deleted, reusing the wave 008 "full response on change" path.

## Command surface

```text
zpire-server federation create -trustDomain <host> -bundleEndpointURL <https-url> -bundleEndpointProfile https_web [-socketPath <path>]
zpire-server federation list [-socketPath <path>]
zpire-server federation show -trustDomain <host> [-socketPath <path>]
zpire-server federation delete -id spiffe://<host> [-socketPath <path>]
zpire-server federation refresh -id spiffe://<host> [-socketPath <path>]
zpire-server entry create ... -federatesWith <host> [-federatesWith <host> ...]
```

## Complexity Tracking

No constitution violation. `SSL_CERT_FILE` is the exception Principle V names, used because Zig 0.16's system-store scan on macOS does not honor that variable by itself and the tests must not install a root into the system store.
