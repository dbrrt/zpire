# Feature Specification: Unix Selectors

**Feature Branch**: `006-unix-selectors`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Sixth wave: evaluate unix gid, user, group, and path. An entry matches only when every selector matches. Return every matching identity, with hints."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Match more than a uid (Priority: P1)

An operator can select a workload by gid, by user name, by group name, or
by executable path. A process that matches receives the X.509-SVID. A
process that does not match receives nothing.

**Why this priority**: Uid-only registration cannot name a binary or a
group, which is how operators usually narrow an identity.

**Independent Test**: Register `unix:path` of the test binary, fetch, and
confirm the leaf's SPIFFE ID. Register a different path and confirm the
fetch fails.

**Acceptance Scenarios**:

1. **Given** a selector `unix:gid` equal to the caller's gid, **When** that caller fetches X.509, **Then** the leaf's SPIFFE ID is the entry's SPIFFE ID.
2. **Given** `unix:user` equal to the caller's user name, **When** that caller fetches, **Then** the fetch succeeds.
3. **Given** `unix:group` equal to the caller's group name, **When** that caller fetches, **Then** the fetch succeeds.
4. **Given** `unix:path` equal to the caller's executable path, **When** that caller fetches, **Then** the fetch succeeds. A different path on that entry fails the fetch.

---

### User Story 2 - Require every selector (Priority: P1)

An entry with two selectors matches only when both match. One match is not
enough. Selectors the process has and the entry did not ask for do not
matter.

**Why this priority**: Treating selectors as alternatives would issue an
identity to every process that met only the wide half of the entry.

**Independent Test**: Register `unix:uid` of the caller plus a wrong
`unix:path`, and confirm the fetch fails. Fix the path and confirm it
succeeds.

**Acceptance Scenarios**:

1. **Given** `unix:uid` of the caller and a `unix:path` that is not the caller's executable, **When** the caller fetches, **Then** the exit is 1 and no key is written.
2. **Given** both of those selectors corrected, **When** the caller fetches, **Then** the fetch succeeds.
3. **Given** an entry with only `unix:uid`, **When** a caller of that uid fetches from a different executable, **Then** the fetch still succeeds.

---

### User Story 3 - Return every identity (Priority: P1)

A process that matches two entries receives two SVIDs. The list is ordered
by SPIFFE ID, then by entry ID. The first is the default. Hints on that
response are unique.

**Why this priority**: Workloads that hold two identities need a stable
default and a way to tell the documents apart.

**Independent Test**: Create two matching entries with different SPIFFE IDs
and hints `internal` and `external`, fetch, and confirm `svid.0` is the
earlier SPIFFE ID and the hints differ.

**Acceptance Scenarios**:

1. **Given** two matching entries, **When** the caller fetches, **Then** two leaf files are written, in SPIFFE ID order, and `bundle.0.pem` is the local bundle.
2. **Given** hints `internal` and `external`, **When** the caller fetches, **Then** each SVID carries its hint and the two hints differ.
3. **Given** two entries whose hints are the same non-empty string, **When** the operator created the second, **Then** the create fails if the first is still stored for the same parent. An empty hint does not take part in that rule.
4. **Given** a fetch with no hint on an entry, **When** the SVID is returned, **Then** that SVID has no hint.

---

### Edge Cases

- `unix:user` and `unix:group` compare to the names the system reports for
  the peer uid and gid. If the system has no name for that id, an entry
  that selects by that name does not match. The numeric selectors still
  can.
- Name comparison is case-sensitive. Path comparison is case-sensitive and
  uses the executable path the kernel reports, not the argv the process
  wrote.
- Supplementary groups are not selectors in this wave. A `unix:group` must
  match the primary group.
- A `unix:path` value must be absolute. `entry create` rejects a relative
  path.
- The uid rule from wave 005 still holds. A request body cannot supply the
  path, the user, or the group.
- Duplicate hints are rejected at `entry create` and at `entry` time when
  a second entry for the same parent would repeat a non-empty hint. Entries
  with different parents may reuse a hint string.
- Order is part of the result a caller sees. SPIRE does not promise an
  order. zpire does, so a caller can tell which file is the default.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-601**: The agent MUST evaluate `unix:uid`, `unix:gid`, `unix:user`, `unix:group`, and `unix:path` from the kernel's view of the connecting process.
- **FR-602**: An entry MUST match only when every selector matches. Entries that do not match MUST NOT contribute an SVID.
- **FR-603**: When several entries match, `FetchX509SVID` MUST return all of them, ordered by SPIFFE ID bytes and then by entry ID. The first is the default identity. `api fetch x509 -write` MUST number the files in that order.
- **FR-604**: A non-empty hint MUST be unique among entries that share a parent. `entry create` MUST reject a repeat. Empty hints are allowed on any number of entries.
- **FR-605**: `unix:user` and `unix:group` MUST use the system names for the peer uid and primary gid. A missing name MUST NOT match a name selector. `unix:path` MUST be absolute and MUST be the kernel's executable path.
- **FR-606**: This wave MUST NOT add selector types. A type outside the five Unix selectors is still rejected at `entry create`, as in wave 003.
- **FR-607**: JWT issuance is unchanged. This wave does not make `api fetch jwt` succeed.

### Key Entities

- **Peer facts**: Uid, gid, user name if the system has one, primary group name if the system has one, and executable path.
- **Match**: An entry whose parent is this agent and whose selector list is a subset of those facts.
- **Hint**: The optional label stored on the entry and copied onto the SVID.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-601**: A path selector for the calling executable succeeds, and a path selector for a different executable fails, with no key written on the failure.
- **SC-602**: An entry that asks for a uid and a path fails when only the uid matches.
- **SC-603**: Two matching entries produce two files, and `svid.0.pem` is the lexicographically earlier SPIFFE ID.
- **SC-604**: A second non-empty hint equal to an existing hint for the same parent is not stored.

## Assumptions

- The primary gid is the gid the kernel reports for the socket peer, not a group the process can claim later.
- Hint uniqueness is per parent, which is the agent the workload will connect to. Two agents may both use the hint `internal`.
- The stated sort order is a zpire rule so tests and callers have a default. It is narrower than SPIRE, which leaves the order unspecified, and it does not change the documents themselves.
- Relative paths are rejected at registration rather than treated as matching nothing, so the operator finds out at `entry create`.
