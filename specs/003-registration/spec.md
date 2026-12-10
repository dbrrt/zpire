# Feature Specification: Registration Entries

**Feature Branch**: `003-registration`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Third wave: entry create, show, and delete. Store parent ID, SPIFFE ID, Unix selectors, and TTLs. Do not evaluate selectors yet."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Register a workload (Priority: P1)

An operator creates a registration entry: a parent ID, a SPIFFE ID, one or
more Unix selectors, and how long an issued document should live. The
server prints the entry and keeps it across a restart.

**Why this priority**: The agent has nothing to issue until an entry exists.

**Independent Test**: Create an entry against a healthy server and read it
back with `entry show`.

**Acceptance Scenarios**:

1. **Given** a parent `spiffe://example.org/spire/agent/join_token/11111111-1111-1111-1111-111111111111` and a SPIFFE ID `spiffe://example.org/myservice` and `-selector unix:uid:501`, **When** the operator runs `entry create`, **Then** the exit is 0 and the output contains an entry ID, those two SPIFFE IDs, `TTL: 3600`, and `Selector: unix:uid:501`.
2. **Given** that entry, **When** the operator runs `entry show`, **Then** the same fields are printed.
3. **Given** a server restart, **When** the operator runs `entry show`, **Then** the entry is still there with the same entry ID.
4. **Given** `-x509SVIDTTL 120` and `-jwtSVIDTTL 30`, **When** the operator creates an entry, **Then** those lives are stored and shown.

---

### User Story 2 - Reject an identity that is not a SPIFFE ID (Priority: P1)

An operator who passes a broken SPIFFE ID, a foreign trust domain, or a
selector type this program does not know gets an error and no new entry.

**Why this priority**: A stored ID that breaks the SPIFFE ID rules would be
issued later as if it were valid.

**Independent Test**: Pass a SPIFFE ID with a trailing slash and confirm
exit 1 and an unchanged `entry show`.

**Acceptance Scenarios**:

1. **Given** a path with a trailing slash, an empty segment, `.` or `..`, a percent character, a query, a fragment, or a segment character outside letters, digits, dots, dashes, and underscores, **When** the operator creates an entry, **Then** the exit is 1 and no entry is stored.
2. **Given** a parent or a SPIFFE ID whose trust domain is not the server's, **When** the operator creates an entry, **Then** the exit is 1 and no entry is stored.
3. **Given** a trust domain that is not already lowercase, **When** the operator creates an entry, **Then** the exit is 1. The server MUST NOT rewrite it to lowercase and accept it.
4. **Given** a selector that does not start with `unix:uid:`, `unix:gid:`, `unix:user:`, `unix:group:`, or `unix:path:`, **When** the operator creates an entry, **Then** the exit is 1 and no entry is stored.

---

### User Story 3 - Remove an entry (Priority: P1)

An operator deletes one entry by its entry ID. The others remain. Deleting
an ID that does not exist fails.

**Why this priority**: A wrong registration has to be removable before any
agent can honor it.

**Independent Test**: Create two entries, delete one, and show that only
the other remains.

**Acceptance Scenarios**:

1. **Given** two entries, **When** the operator deletes one by entry ID, **Then** `entry show` prints only the other.
2. **Given** an entry ID that does not exist, **When** the operator deletes it, **Then** the exit is 1 and the stored entries are unchanged.
3. **Given** no entries, **When** the operator runs `entry show`, **Then** the exit is 0 and standard output has no entry block.

---

### User Story 4 - Refuse flags this wave does not implement (Priority: P2)

Flags that would grant admin, name a DNS name, or federate are rejected.
No entry is stored.

**Why this priority**: Accepting `-federatesWith` and ignoring it would
tell the operator the workload is federated when it is not.

**Independent Test**: Pass `-federatesWith example.com` and confirm exit 1
and no new entry.

**Acceptance Scenarios**:

1. **Given** `-admin`, `-dns`, `-federatesWith`, `-storeSVID`, `-node`, `-downstream`, or `-data`, **When** the operator creates an entry, **Then** the exit is 1 and no entry is stored.
2. **Given** an unknown subcommand under `entry`, **When** the operator runs it, **Then** the exit is 1.

---

### Edge Cases

- `-selector` may be repeated. Each value is one selector. At least one is
  required.
- `-ttl` sets both document lives unless `-x509SVIDTTL` or `-jwtSVIDTTL`
  overrides that one. The default `-ttl` is 3600. The default JWT life,
  when `-ttl` is omitted and `-jwtSVIDTTL` is omitted, is the server's
  `default_jwt_svid_ttl` (5 minutes). The default X.509 life is the
  server's `default_x509_svid_ttl` (1 hour), which matches the default
  `-ttl`.
- A SPIFFE ID longer than 2048 bytes is rejected. A trust domain longer
  than 255 bytes is rejected.
- Two entries MAY share a SPIFFE ID. They get different entry IDs.
- The parent does not have to be an attested agent yet. The entry is
  stored anyway.
- Selectors are stored as written. They are not checked against a process
  in this wave.
- `-hint` MAY be set. It is shown when set. A hint longer than 1024 bytes
  is rejected.
- Path selectors are case-sensitive. User and group selectors are stored
  as written.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-301**: `entry create` MUST store one entry and print its entry ID, SPIFFE ID, parent ID, TTL, and each selector. The exit MUST be 0.
- **FR-302**: `entry show` MUST list every stored entry. With no entries it MUST exit 0 and print no entry block. `entry delete -entryID` MUST remove that entry, and only that entry.
- **FR-303**: Parent ID and SPIFFE ID MUST be valid SPIFFE IDs in the server's trust domain. The SPIFFE ID MUST have a non-root path. The parent ID MAY be the server's own `spiffe://<trust-domain>` only if it has a path; a pathless ID is rejected for both fields.
- **FR-304**: Each selector MUST be one of `unix:uid`, `unix:gid`, `unix:user`, `unix:group`, and `unix:path`, with a non-empty value. `unix:uid` and `unix:gid` values MUST be decimal integers.
- **FR-305**: Entries, including hints and TTLs, MUST survive a restart. Entry IDs MUST NOT change.
- **FR-306**: `-admin`, `-dns`, `-federatesWith`, `-storeSVID`, `-node`, `-downstream`, `-data`, and any unknown flag MUST exit 1 and MUST NOT store an entry.
- **FR-307**: This wave MUST NOT issue an SVID and MUST NOT open a Workload API socket. Creating an entry MUST NOT change the bundle sequence.

### Key Entities

- **Registration entry**: Entry ID, SPIFFE ID, parent ID, selectors, X.509 TTL, JWT TTL, optional hint.
- **Selector**: A type and a value. All of an entry's selectors will have to match a process before an SVID is issued. This wave only stores them.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-301**: An operator can create an entry and read the same entry ID back after a restart.
- **SC-302**: An entry with a trailing-slash SPIFFE ID is not stored.
- **SC-303**: Deleting one of two entries leaves exactly one.
- **SC-304**: `-federatesWith` stores nothing and exits 1.

## Assumptions

- The server from wave 001 is running. Tokens from wave 002 are not required to create an entry.
- SPIRE's `entry update` is not this wave. The operator deletes and creates.
- Evaluation of selectors is wave 005 and wave 006. Federation on an entry is wave 010, which is when `-federatesWith` becomes legal.
- Output labels are the words SPIRE prints for these fields (`Entry ID`, `SPIFFE ID`, `Parent ID`, `TTL`, `Selector`). Tests may parse on the colon and do not depend on column padding.
- A pathless parent is rejected because every parent this program will honor is an agent identity, and an agent identity has a path.
