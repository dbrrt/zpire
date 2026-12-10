# Feature Specification: Bundle Endpoint

**Feature Branch**: `009-bundle-endpoint`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Ninth wave: serve this trust domain's SPIFFE bundle over HTTPS with the https_web profile and a serving certificate file."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Serve the bundle (Priority: P1)

An operator turns on the bundle endpoint with a certificate file and a key
file. A client that trusts that certificate can fetch the SPIFFE bundle
over HTTPS and receive the same document as `bundle show -format spiffe`.

**Why this priority**: Another trust domain cannot federate until this one
will hand over its bundle.

**Independent Test**: Configure the endpoint on `127.0.0.1` with a
certificate for that address, fetch the URL, and compare the body to
`bundle show -format spiffe`.

**Acceptance Scenarios**:

1. **Given** `federation.bundle_endpoint` with profile `https_web` and a serving certificate whose name is the host in the URL, **When** a client GETs that URL, **Then** the status is 200, the body is the current SPIFFE bundle, and the content type is `application/json`.
2. **Given** that body, **When** it is compared to `bundle show -format spiffe`, **Then** the keys and the sequence match.
3. **Given** an overlap from wave 008, **When** the client fetches again, **Then** the body includes both generations and the new sequence.

---

### User Story 2 - Refuse a profile this wave does not serve (Priority: P1)

ACME and the `https_spiffe` serving profile are rejected at startup. A
certificate that does not match the listen address is rejected. HTTP on
that port is not offered.

**Why this priority**: ACME would reach the public internet, which these
tests do not have, and a silent fallback to HTTP would not be a SPIFFE
bundle endpoint.

**Independent Test**: Add an `acme` block and confirm the server exits 1
without opening the port.

**Acceptance Scenarios**:

1. **Given** an `acme` block or profile `https_spiffe` on the serving endpoint, **When** the server starts, **Then** the exit is 1 and the port is not opened.
2. **Given** a serving certificate whose names do not include the address the endpoint binds, **When** the server starts, **Then** the exit is 1.
3. **Given** a client that speaks plain HTTP to that port, **When** it requests the bundle, **Then** it does not receive the bundle document.
4. **Given** a TLS client that cannot negotiate the one suite this program offers, **When** it connects, **Then** the handshake fails and no bundle is sent.

---

### User Story 3 - Keep the operator socket private (Priority: P2)

The endpoint port is the only new listener. It serves the bundle and
nothing else. The operator socket is unchanged.

**Why this priority**: Publishing the data directory, or the operator API,
on the bundle port would expose tokens and entries.

**Independent Test**: Request a path on the endpoint and confirm the body
is the bundle; send an entry command to that port and confirm it is not
accepted as an operator command.

**Acceptance Scenarios**:

1. **Given** a GET of any path on the endpoint, **When** the server answers, **Then** the body is the bundle. A method other than GET is rejected.
2. **Given** the endpoint port, **When** a client sends `entry show` or `token generate` at it, **Then** the server does not perform that command.
3. **Given** no `federation` block, **When** the server starts, **Then** it behaves as in wave 008 and opens no bundle port.

---

### Edge Cases

- The listen address and port are required when the block is present.
  `refresh_hint` defaults to 5 minutes and is written into the document as
  `spiffe_refresh_hint` in seconds.
- The serving certificate is a web certificate named by
  `cert_file_path` and `key_file_path` under profile `https_web`. It is not
  a SPIFFE SVID.
- The URL has no userinfo. Clients in wave 010 will use `https`.
- The bundle bytes change when the sequence changes. They do not change
  because a client fetched them.
- A restart keeps serving the same bundle at the same sequence.
- The handshake is TLS 1.3 with the one suite the constitution names. This
  is narrower than the Mozilla intermediate set, and the server does not
  pretend otherwise.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-901**: A `federation.bundle_endpoint` block with profile `https_web` and `serving_cert_file` MUST serve the current SPIFFE bundle on HTTPS at the configured address and port.
- **FR-902**: Every GET MUST return status 200, content type `application/json`, and the same keys and sequence as `bundle show -format spiffe`, including `spiffe_refresh_hint`. Any other method MUST be rejected without that body.
- **FR-903**: The serving certificate MUST be presented, and its names MUST include the address the endpoint binds. A mismatch MUST prevent startup.
- **FR-904**: ACME and profile `https_spiffe` MUST be rejected at startup. The port MUST NOT be opened.
- **FR-905**: The listener MUST offer TLS 1.3 with `TLS_AES_128_GCM_SHA256` and X25519, and MUST NOT answer in cleartext.
- **FR-906**: The endpoint MUST NOT perform operator commands and MUST NOT return private keys.
- **FR-907**: Omitting the federation block MUST leave waves 001 through 008 unchanged.

### Key Entities

- **Bundle endpoint**: An address, a port, a refresh hint, and a web serving certificate.
- **Served bundle**: The public SPIFFE bundle document at the current sequence.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-901**: A client that trusts the serving certificate can fetch a bundle whose sequence and keys match `bundle show -format spiffe`.
- **SC-902**: A server config that asks for ACME exits 1 and does not open the port.
- **SC-903**: A cleartext request to the port does not receive the bundle.
- **SC-904**: During an overlap, a second fetch shows the successor and the higher sequence.

## Assumptions

- The certificate file is PEM. The test creates a local web certificate for `127.0.0.1` and does not use a public certificate authority.
- SPIRE also supports ACME on this block. zpire rejects it until a specification adds it. The key is not ignored.
- Any path returns the bundle, which matches a server whose configured URL may or may not include a path.
- How a foreign server authenticates this endpoint is wave 010. This wave only serves.
