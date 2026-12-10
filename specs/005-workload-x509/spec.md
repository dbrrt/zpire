# Feature Specification: Workload X.509

**Feature Branch**: `005-workload-x509`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Fifth wave: the agent serves the X.509 Workload API. A process whose uid matches unix:uid receives an X.509-SVID. api fetch x509 writes the leaf, the key, and the bundle."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Fetch an X.509-SVID (Priority: P1)

A workload whose uid matches a registration entry receives an X.509-SVID
for that entry's SPIFFE ID, the private key for that leaf, and the trust
bundle. The operator can do this with `api fetch x509`.

**Why this priority**: This is the first identity a workload can present.

**Independent Test**: Create an entry whose parent is the attested agent and
whose selector is `unix:uid` of the current user, then run `api fetch x509
-write` and check the leaf against the bundle.

**Acceptance Scenarios**:

1. **Given** an attested agent and one matching `unix:uid` entry, **When** that user runs `api fetch x509 -write <dir>`, **Then** the directory contains `svid.0.pem`, `svid.0.key`, and `bundle.0.pem`, and the exit is 0.
2. **Given** those files, **When** the leaf is checked against `bundle.0.pem`, **Then** it authenticates as the entry's SPIFFE ID and the leaf life is the entry's X.509 TTL.
3. **Given** a matching entry, **When** a caller asks only for bundles, **Then** the local trust domain's X.509 bundle is returned and no private key is returned.

---

### User Story 2 - Refuse a process that does not match (Priority: P1)

A process with a different uid gets no SVID and no private key. An entry
whose selector is not `unix:uid` does not match in this wave, even if the
uid would have matched an added selector.

**Why this priority**: Issuing on a selector this wave does not evaluate
would give the wrong process an identity.

**Independent Test**: Use `unix:uid` of a uid the caller does not have, and
confirm `api fetch x509` exits 1 and writes no key file.

**Acceptance Scenarios**:

1. **Given** an entry for a different uid, **When** the current user fetches, **Then** the exit is 1, no SVID file is written, and no private key is written.
2. **Given** an entry that has `unix:gid` or `unix:path` and no `unix:uid`, **When** any user fetches, **Then** the exit is 1 and nothing is written.
3. **Given** an entry whose parent is some other agent, **When** a user of the matching uid fetches from this agent, **Then** the exit is 1 and nothing is written.
4. **Given** a client that does not send the Workload API security header, **When** it calls any method, **Then** the call is refused and no SVID is returned.

---

### User Story 3 - Leave JWT and other profiles alone (Priority: P2)

JWT commands are still rejected. A WIT method is unimplemented. The X.509
response's revocation list is empty.

**Why this priority**: A JWT command that exits 0 without a token would
claim wave 007 early.

**Independent Test**: Run `api fetch jwt` and confirm exit 1 and that the
X.509 files from story 1 are unchanged.

**Acceptance Scenarios**:

1. **Given** a healthy agent, **When** the operator runs `api fetch jwt` or `api validate jwt`, **Then** the exit is 1.
2. **Given** a Workload API client that calls a WIT method, **When** the agent answers, **Then** the method is unimplemented.
3. **Given** a successful X.509 fetch, **When** the response is inspected, **Then** the revocation list is empty and no foreign bundle is included.

---

### Edge Cases

- The first response on a stream arrives without the caller having to ask
  a second time. This wave's fetch reads that first response and then
  stops. A later update on the same stream is wave 008.
- The private key in the response is unencrypted and belongs to the leaf.
  The key file is not readable by other users.
- The on-the-wire certificate and key are DER. The files written by
  `api fetch x509 -write` are PEM.
- The leaf is the first certificate in the chain. The chain also contains
  the trust domain root.
- Two entries that both match produce two SVIDs only in wave 006. This
  wave returns the one matching `unix:uid` entry. If two `unix:uid` entries
  match, this wave already returns both, ordered as wave 006 will define
  (by SPIFFE ID, then entry ID). The files are `svid.0`, `svid.1`, and so
  on, and `bundle.0.pem` is the local bundle.
- The agent socket directory is reachable by other users so they can
  connect. Authorization is the uid check, not the directory mode. The
  socket itself allows connection by other users.
- `-socketPath` selects the agent socket. The default is the agent's
  `socket_path`.
- A hint stored in wave 003 is returned with that SVID. Hints are not
  required to be unique until wave 006, because this wave can already
  return two uid matches. If two hints are equal, both are still returned
  and the CLI does not drop one.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-501**: The agent MUST serve the X.509 Workload API methods `FetchX509SVID` and `FetchX509Bundles` on its socket.
- **FR-502**: `FetchX509SVID` MUST return an SVID only for entries whose parent is this agent (the join-token ID or its alias) and whose every selector is a `unix:uid` that equals the connecting process's uid. Any other selector means the entry does not match.
- **FR-503**: Each returned SVID MUST include the SPIFFE ID, a DER chain with the leaf first, an unencrypted private key, and the local X.509 bundle. The leaf MUST pass X.509-SVID authentication against that bundle.
- **FR-504**: `zpire-agent api fetch x509 -write <dir>` MUST write `svid.N.pem`, `svid.N.key`, and `bundle.0.pem` for the returned identities, in list order, and MUST exit 0.
- **FR-505**: A caller with no matching entry MUST be refused. No partial key file is written. A caller that omits the security header `workload.spiffe.io: true` MUST be refused.
- **FR-506**: The uid MUST be the kernel's peer credential for that connection. A uid inside the request MUST be ignored.
- **FR-507**: `FetchX509Bundles` MUST include the local trust domain and MUST NOT include a private key. The revocation list MUST be empty. Foreign bundles MUST NOT be included.
- **FR-508**: JWT CLI commands MUST exit 1. WIT methods MUST report unimplemented. This wave MUST NOT change registration entries or the bundle sequence, except that issued leaves are signed by the current authority.

### Key Entities

- **Workload call**: One connection to the agent socket, the peer uid, and the method.
- **Issued X.509-SVID**: The leaf for one matching entry, its private key, and the bundle used to check it.
- **Security header**: `workload.spiffe.io` set to `true`. Required on every Workload API call.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-501**: A user with a matching `unix:uid` entry can write a leaf, a key, and a bundle in one command, and the leaf checks out against that bundle.
- **SC-502**: A user who does not match receives no key file.
- **SC-503**: A client that omits the security header receives no SVID.
- **SC-504**: `api fetch jwt` exits 1 on an agent that has just served an X.509-SVID.

## Assumptions

- The caller of `api fetch x509` is the workload. The test process's own uid is the selector value.
- "This agent" means the attested identity from wave 004, including an alias from wave 002.
- Entries with selectors other than `unix:uid` wait for wave 006. They are stored and they do not match.
- The stream stays open in the API. The CLI in this wave takes the first message. Rotation pushes a later message in wave 008.
- SPIRE's file names `svid.0.pem`, `svid.0.key`, and `bundle.0.pem` are the names this command writes.
