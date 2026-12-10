# Feature Specification: SVID Rotation

**Feature Branch**: `008-svid-rotation`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Eighth wave: overlap the trust domain authority with its successor, refresh the agent SVID, and push a new Workload API response before the old documents expire."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Publish the next authority (Priority: P1)

When half of the authority's life remains, the server adds the successor
X.509 authority and the successor JWT key to the bundle and bumps the
sequence. Documents signed by the current key still verify. New documents
are signed by the successor.

**Why this priority**: A hard cutover drops every workload that has not
refreshed at the same instant.

**Independent Test**: Start a server with `ca_ttl` of 4 seconds, wait until
the sequence increases, and confirm `bundle show -format spiffe` contains
two `x509-svid` keys and two `jwt-svid` keys.

**Acceptance Scenarios**:

1. **Given** a server whose authority is inside the second half of `ca_ttl`, **When** the operator runs `bundle show -format spiffe`, **Then** the sequence is greater than 1 and both the current and the successor X.509 keys are present, and the same for JWT.
2. **Given** that overlap, **When** a leaf signed before the overlap is checked, **Then** it still verifies.
3. **Given** that overlap, **When** a workload fetches a new X.509-SVID and a new JWT-SVID, **Then** both verify under the successor and also under the bundle as a whole.

---

### User Story 2 - Refresh the agent and the workload (Priority: P1)

The agent replaces its own SVID before half of that SVID's life has passed.
A workload that is already waiting on the X.509 stream receives a second
response with the new leaf and the new bundle, without reconnecting.

**Why this priority**: A fetch that only works once leaves long-lived
workloads on an expiring document.

**Independent Test**: Hold an X.509 stream open across the half-life of a
short SVID TTL and read a second message whose leaf is not the first leaf.

**Acceptance Scenarios**:

1. **Given** an agent SVID inside the second half of its life, **When** the operator lists the agent, **Then** the expiry has moved forward and the SPIFFE ID is unchanged.
2. **Given** an open X.509 stream, **When** the workload SVID crosses its half-life, **Then** a second response arrives without a new call, the leaf is new, and the private key matches that leaf.
3. **Given** that second response, **When** it is compared to the first, **Then** it is a full response. An identity that was present and still matches is included. An identity that no longer matches is absent.

---

### User Story 3 - Drop the expired authority (Priority: P1)

After the old authority certificate expires, it is no longer in the bundle.
A leaf signed only by that old authority no longer verifies. The successor
remains.

**Why this priority**: An overlap that never ends would trust a key the
operator expected to retire.

**Independent Test**: Wait out a 4-second `ca_ttl` and confirm the first
certificate is gone from `bundle show` and that a leaf saved from before
the overlap no longer verifies.

**Acceptance Scenarios**:

1. **Given** an old authority whose certificate has expired, **When** the operator shows the bundle, **Then** that certificate is absent, the successor remains, and the sequence has increased again.
2. **Given** a leaf that chains only to the removed authority, **When** it is checked against the new bundle, **Then** verification fails.
3. **Given** a JWT that has not reached `exp` and was signed by the old JWT key, **When** it is validated after that key has left the bundle, **Then** validation fails.

---

### Edge Cases

- The overlap starts at half of `ca_ttl`, measured from the authority's
  not-before. The agent refreshes at half of its own SVID life. Workload
  SVIDs refresh at half of the entry's X.509 TTL.
- Tests set `ca_ttl` and the SVID TTLs to a few seconds. There is no
  separate clock flag.
- Sequence increases by one when the successor is added and by one when
  the old key is removed. It does not reset on restart.
- During overlap, `bundle show` PEM contains both certificates. After
  retirement, it contains the successor only.
- A restart during overlap comes back with both keys and the same sequence.
- JWT and X.509 rotate together on `ca_ttl`. This wave does not grow a
  separate JWT-key lifetime.
- A fetch that starts during overlap receives the successor, not a new
  document signed by the key that is about to expire.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-801**: When half of `ca_ttl` remains on the current X.509 authority, the server MUST add a successor authority and a successor JWT key to the bundle and MUST increase `spiffe_sequence` by one.
- **FR-802**: Until the old authority certificate expires, both X.509 keys and both JWT keys MUST remain in the bundle, and documents signed by either key MUST verify.
- **FR-803**: Documents issued after the successor is published MUST be signed by the successor. The agent MUST replace its own SVID before half of that SVID's life has passed, keeping the same SPIFFE ID.
- **FR-804**: An open `FetchX509SVID` stream MUST receive a new full response when the workload documents rotate or when a match is gained or lost. The client MUST NOT need to reconnect to see it.
- **FR-805**: When the old authority certificate expires, the server MUST remove that X.509 key and the paired old JWT key and MUST increase the sequence by one. Later verification against the removed key MUST fail.
- **FR-806**: A restart MUST NOT mint a third key and MUST NOT move the sequence backwards.
- **FR-807**: This wave MUST NOT change selector matching, the security header, or which commands exist.

### Key Entities

- **Authority generation**: The current signing certificate and JWT key, and at most one successor of each, with a shared sequence.
- **Stream update**: A later X.509 response on the same call, containing the full set of SVIDs and the current bundle.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-801**: With `ca_ttl` of 4 seconds, an operator sees the sequence increase and two X.509 keys appear without restarting the server.
- **SC-802**: A client that keeps the X.509 stream open observes a second leaf before the first leaf expires.
- **SC-803**: After the original `ca_ttl` has elapsed, the original certificate is absent and a leaf that chains only to it fails verification.
- **SC-804**: A restart in the middle of the overlap does not change the sequence or drop the successor.

## Assumptions

- Half-life is the rotation point for the authority, the agent SVID, and the workload SVID. Operators who need a different fraction wait for a later specification.
- Short TTLs are the test clock. A 4-second authority is valid for a test and is not rejected by a minimum.
- The old JWT key retires with the old X.509 authority even if a JWT signed by it has not yet reached `exp`. Those tokens stop verifying, which is the conservative choice.
- PEM `bundle show` during overlap prints the current certificate and then the successor. Order is stable across a restart.
