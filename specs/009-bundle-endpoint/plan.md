# Implementation Plan: Bundle Endpoint

**Branch**: `009-bundle-endpoint` | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/009-bundle-endpoint/spec.md`

## Summary

Optional `federation.bundle_endpoint` serves the current SPIFFE bundle on HTTPS. The profile is `https_web` with a serving certificate file. The handshake is TLS 1.3 with one suite, written in this tree because Zig 0.16 has a TLS client and no TLS server.

## Technical Context

**Language/Version**: Zig 0.16.0.

**Primary Dependencies**: None. TLS 1.3 uses `std.crypto` X25519, AES-128-GCM, SHA-256, and the certificates `x509.zig` can already parse. HTTP is a small reader for one request on that connection, not `std.http.Server`, which does not speak TLS 1.3 here.

**Storage**: No new authority. The serving key is the file the operator named. It is not copied into `data_dir` unless the path is already inside it.

**Testing**: `zig build test` mints a local web certificate for `127.0.0.1` with the DER writer, serves the endpoint, and fetches it with `std.crypto.tls.Client` plus that root. See [quickstart.md](./quickstart.md).

**Target Platform**: macOS and Linux. Loopback in the tests.

**Project Type**: A second listener on the server.

**Performance Goals**: A local fetch returns within 2 seconds. No session resumption required.

**Constraints**: No ACME. No `https_spiffe` serving profile. No cleartext. GET only. The body matches `bundle show -format spiffe`, plus `spiffe_refresh_hint`. Operator commands stay on the Unix socket.

**Scale/Scope**: One listener, one trust domain's bundle.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Plan condition | Result |
|------|----------------|--------|
| I. The document is the identity | The body is the public bundle. No private key is in the JSON. | Pass |
| II. The caller is who the kernel says | This port does not issue SVIDs and does not read a peer uid for authorization. | Pass |
| III. A secret is shown once | The serving private key is the operator's file, mode checked only so the server can read it. It is not logged. | Pass |
| IV. An implemented command matches SPIRE | The `federation.bundle_endpoint` keys match SPIRE's `https_web` serving-cert block. `acme` and `https_spiffe` are rejected rather than ignored. | Pass |
| V. Nothing is trusted that was not named | The listener presents the named certificate. It does not fetch a certificate from the network. | Pass |
| Product | TLS 1.3, `TLS_AES_128_GCM_SHA256`, X25519. The Mozilla intermediate gap is the one the constitution states. | Pass |
| Development workflow | Depends on wave 008 so the served document includes an overlap. | Pass |

**Post-design re-check**: Passed. The handshake subset is [contracts/endpoint.md](./contracts/endpoint.md).

## Project Structure

### Documentation (this feature)

```text
specs/009-bundle-endpoint/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── endpoint.md
└── tasks.md             # later, /speckit-tasks
```

### Source Code (repository root)

```text
src/
├── tls13.zig            # one server handshake and one record layer
├── endpoint.zig         # GET, bundle JSON
├── config.zig           # federation.bundle_endpoint
└── x509.zig             # web certificate for tests: DNS/IP SAN, cA false
```

**Structure Decision**: `tls13.zig` is a server only, used by this listener. The agent does not speak TLS. Wave 010's client uses `std.crypto.tls.Client`.

## Complexity Tracking

No constitution violation. A one-suite TLS 1.3 server is required because the SPIFFE bundle endpoint is HTTPS and the standard library does not terminate TLS.
