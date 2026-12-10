# Feature Specification: Federate

**Feature Branch**: `010-federate`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Tenth wave: federation create, list, show, delete, and refresh for one foreign trust domain over https_web. Workloads named with federatesWith receive that bundle and can validate its documents."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Name a foreign trust domain (Priority: P1)

An operator records another trust domain, the HTTPS URL of its bundle
endpoint, and the `https_web` profile. The server fetches the bundle.
List and show print the relationship. Delete removes it.

**Why this priority**: Federation starts when an operator names the other
domain. Nothing is trusted before that.

**Independent Test**: Point `federation create` at a second zpire server's
bundle endpoint and confirm `federation show` prints that trust domain
after a successful fetch.

**Acceptance Scenarios**:

1. **Given** a foreign endpoint that serves a SPIFFE bundle, **When** the operator runs `federation create -trustDomain other.test -bundleEndpointURL https://127.0.0.1:<port> -bundleEndpointProfile https_web`, **Then** the exit is 0 and a fetch is stored.
2. **Given** that relationship, **When** the operator runs `federation show -trustDomain other.test` and `federation list`, **Then** both print `other.test`, the URL, and the profile.
3. **Given** `federation delete` for that domain, **When** the operator lists relationships, **Then** it is gone, and workloads no longer receive that bundle.
4. **Given** a URL that is not `https`, or a profile of `https_spiffe`, **When** the operator creates a relationship, **Then** the exit is 1 and nothing is stored.

---

### User Story 2 - Refuse a stale or unauthenticated bundle (Priority: P1)

A fetch that fails certificate checks is not stored. A later document with
a lower sequence does not replace a stored bundle. `federation refresh`
fetches again on demand.

**Why this priority**: A downgraded bundle would make this trust domain
accept identities the foreign domain has already retired.

**Independent Test**: Fetch once, serve a document with a lower sequence,
refresh, and confirm the stored sequence is unchanged.

**Acceptance Scenarios**:

1. **Given** a serving certificate the client does not trust, **When** the operator creates or refreshes, **Then** the exit is 1 and no bundle is stored.
2. **Given** a stored bundle at sequence 2, **When** refresh receives sequence 1, **Then** the stored bundle stays at sequence 2 and the command exits 1.
3. **Given** a stored bundle at sequence 1, **When** refresh receives sequence 2, **Then** the stored bundle becomes sequence 2.
4. **Given** `SSL_CERT_FILE` pointing at the test root, **When** the endpoint certificate chains to that root and names the URL host, **Then** the fetch succeeds. With the variable unset, a private root that is not in the system store fails the fetch.

---

### User Story 3 - Hand the bundle to the right workloads (Priority: P1)

A workload whose entry says `-federatesWith other.test` receives that
domain's bundles and can validate an X.509-SVID and a JWT-SVID from it. A
workload whose entry does not say so does not receive the foreign bundle,
and validation of that domain's token fails.

**Why this priority**: Fetching a bundle must not automatically trust that
domain for every workload.

**Independent Test**: Create two entries, only one with `-federatesWith`,
fetch bundles as each uid, and validate a foreign JWT as each.

**Acceptance Scenarios**:

1. **Given** an entry with `-federatesWith other.test`, **When** that workload fetches X.509 bundles and JWT bundles, **Then** `other.test` is included and the local domain is included.
2. **Given** an entry without `-federatesWith`, **When** that workload fetches bundles, **Then** `other.test` is absent.
3. **Given** a foreign X.509-SVID and a foreign JWT-SVID that chain to the fetched bundle, **When** the federated workload validates them, **Then** both succeed.
4. **Given** the same documents, **When** the non-federated workload validates the JWT, **Then** validation fails.

---

### Edge Cases

- `-federatesWith` may be repeated. Each value is a trust domain name, not
  a SPIFFE ID. The domain must already have a stored bundle, or the entry
  create fails.
- The same block may be written in the server config as
  `federates_with`. A config relationship and a `federation create`
  relationship for the same domain are a startup error, not a silent
  override.
- Refresh on the hint is allowed. `federation refresh` does not wait for
  the hint.
- A same-sequence document with different keys is rejected and the stored
  bundle remains.
- `federation update` and `-data` are rejected.
- Deleting the relationship removes the bundle from later workload
  responses. An open X.509 stream receives a new full response without that
  foreign bundle, as wave 008 defined for a changed response.
- The foreign bundle is not a license to issue identities in that domain.
  This server still issues only for its own trust domain.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-1001**: `federation create` MUST record one foreign trust domain, an `https` URL, and profile `https_web`, and MUST fetch before it reports success.
- **FR-1002**: `federation list` and `federation show` MUST print the stored relationships. `federation delete` MUST remove one. `federation refresh` MUST fetch that one URL again.
- **FR-1003**: `https_web` MUST verify the endpoint certificate against the system trust store, plus the PEM roots in `SSL_CERT_FILE` when that variable is set. The certificate MUST name the URL host. A failed check MUST NOT store a bundle.
- **FR-1004**: A fetched sequence lower than the stored sequence MUST be rejected. An equal sequence with different keys MUST be rejected. A higher sequence MUST replace the stored bundle.
- **FR-1005**: `-federatesWith` MUST be accepted and MUST name a trust domain whose bundle is already stored. A workload MUST receive a foreign bundle only when one of its matching entries names that domain.
- **FR-1006**: A federated workload MUST be able to validate an X.509-SVID and a JWT-SVID that chain to the fetched bundle. A workload that is not federated with that domain MUST fail validation of that domain's JWT-SVID.
- **FR-1007**: Profile `https_spiffe`, a non-`https` URL, `federation update`, and `-data` MUST be rejected and MUST NOT store a relationship.
- **FR-1008**: This server MUST NOT issue an SVID in the foreign trust domain. Config and dynamic relationships for the same domain MUST fail startup rather than override each other.

### Key Entities

- **Federation relationship**: A foreign trust domain name, an endpoint URL, the profile `https_web`, and the last stored bundle and sequence.
- **Federates-with**: The set of foreign trust domains an entry is allowed to see.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-1001**: An operator can create a relationship to a second local server and see that trust domain in `federation show` after one fetch.
- **SC-1002**: A lower sequence does not replace a stored bundle.
- **SC-1003**: A workload marked `-federatesWith` validates a foreign JWT, and a workload without that flag does not.
- **SC-1004**: A serving certificate that is not trusted exits the create command with 1 and stores nothing.

## Assumptions

- The foreign server in the test is another zpire from wave 009, on a different trust domain, with a serving certificate that chains to the file in `SSL_CERT_FILE`.
- `https_web` does not take a SPIFFE ID. `https_spiffe` stays unimplemented.
- Static `federates_with` and `federation create` are both stored. Neither overrides the other.
- The refresh hint is advisory. The test calls `federation refresh` rather than waiting out the default of 5 minutes.
- Entry create grows only `-federatesWith` in this wave. The flags wave 003 rejected, other than this one, stay rejected.
