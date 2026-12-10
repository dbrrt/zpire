# Feature Specification: Join Token

**Feature Branch**: `002-join-token`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Second wave: zpire-server token generate prints a one-time join token, stores only a hash, and can record an alias SPIFFE ID."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Mint a join token (Priority: P1)

An operator asks a running server for a join token. The command prints the
token once and exits. The default life is 10 minutes.

**Why this priority**: An agent cannot attest until the operator can hand it
a token.

**Independent Test**: Run `token generate` against a healthy server and
read the `Token:` line.

**Acceptance Scenarios**:

1. **Given** a healthy server, **When** the operator runs `token generate`, **Then** standard output contains one line `Token: <uuid>` and the exit is 0.
2. **Given** that command without `-ttl`, **When** it succeeds, **Then** the token's life is 600 seconds from the moment it was issued.
3. **Given** `-ttl 60`, **When** the operator generates a token, **Then** the life is 60 seconds and the printed shape is unchanged.
4. **Given** a server that is not running, **When** the operator generates a token, **Then** the exit is 1 and no `Token:` line is printed.

---

### User Story 2 - Keep the token off the disk (Priority: P1)

After the command exits, the token string cannot be recovered from the
server data directory, and no command prints it again.

**Why this priority**: A join token is a bearer secret. Leaving it on disk
in the clear would let a later reader attest as that agent.

**Independent Test**: Generate a token, search the data directory for that
string, and confirm it is absent.

**Acceptance Scenarios**:

1. **Given** a token that was just printed, **When** the data directory is searched for that string, **Then** it does not appear.
2. **Given** a generated token, **When** the operator runs every `zpire-server` command this wave accepts, **Then** none of them print the token again.
3. **Given** a restart of the server, **When** the operator runs `bundle show`, **Then** the bundle is unchanged and the token is still not printed.

---

### User Story 3 - Attach an alias (Priority: P2)

An operator can name an extra SPIFFE ID while generating the token. The ID
must be in this trust domain and must have a path. The alias is recorded
for the agent that will present the token. It is not itself a secret.

**Why this priority**: SPIRE operators use `-spiffeID` so workload entries
can name a stable parent.

**Independent Test**: Generate a token with `-spiffeID spiffe://example.org/myagent` and confirm the command succeeds. Generate another with a foreign trust domain and confirm it fails.

**Acceptance Scenarios**:

1. **Given** `-spiffeID spiffe://example.org/myagent` on a server for `example.org`, **When** the operator generates a token, **Then** the exit is 0 and the output is still only the `Token:` line.
2. **Given** a SPIFFE ID in another trust domain, with no path, or that breaks the SPIFFE ID path rules, **When** the operator passes it as `-spiffeID`, **Then** the exit is 1 and no token is issued.
3. **Given** a successful alias, **When** the server is restarted, **Then** the alias is still recorded for that token.

---

### Edge Cases

- `-ttl 0` and a negative `-ttl` exit 1 and issue no token.
- The token is a lowercase UUID. The agent SPIFFE ID that a later wave will
  use is `spiffe://<trust-domain>/spire/agent/join_token/<token>`.
- Two generations produce two different tokens.
- `-socketPath` selects the operator socket. The default is the server's
  `socket_path`.
- An unknown flag exits 1 and issues no token.
- How the agent presents the token, and the rejection of a replay or an
  expired token, are wave 004. This wave defines the life and the one-time
  rule so that wave does not invent them.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-201**: `zpire-server token generate` MUST print exactly one `Token: <uuid>` line on success and MUST exit 0.
- **FR-202**: The default life MUST be 600 seconds. `-ttl` MUST set the life in seconds. A value that is not a positive integer MUST exit 1 with no token issued.
- **FR-203**: The token string MUST NOT be recoverable from the server data after the command exits. The server MAY store a hash. It MUST NOT store the token in the clear.
- **FR-204**: No command MUST print a token that was already issued.
- **FR-205**: `-spiffeID` MUST record that SPIFFE ID as the alias for the token. The ID MUST be in the server's trust domain and MUST have a non-root path. A rejected alias MUST NOT issue a token.
- **FR-206**: A token and its alias MUST still be recorded after a restart, for as long as the token has not expired and has not been consumed.
- **FR-207**: An unknown flag MUST exit 1 and MUST NOT issue a token. The server MUST be the one from wave 001. This command MUST NOT change the bundle sequence.

### Key Entities

- **Join token**: A UUID shown once, a hash at rest, an expiry time, and an optional alias SPIFFE ID. Consuming it is wave 004.
- **Alias**: A SPIFFE ID in this trust domain that will name the same agent as the join-token identity.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-201**: An operator with a healthy server receives a `Token:` line in one command, and a second command does not show that token.
- **SC-202**: A search of the data directory after generation finds none of the token characters in order.
- **SC-203**: A foreign or pathless `-spiffeID` issues no token and exits 1.
- **SC-204**: A token generated with `-ttl 60` is defined to expire 60 seconds after issue. Wave 004 is what demonstrates the refusal.

## Assumptions

- The server from wave 001 is already running. This wave does not add a second process.
- "One-time" and expiry are properties of the token now. The agent that presents it does not exist until wave 004, so those two refusals are demonstrated there.
- The alias is not printed at generation time. Wave 004 shows it once the agent has attested.
- SPIRE's default of 600 seconds is the default here. No other unit is accepted on `-ttl`; the value is seconds, as in SPIRE's `-ttl` flag.
