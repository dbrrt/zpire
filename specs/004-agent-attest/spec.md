# Feature Specification: Agent Attestation

**Feature Branch**: `004-agent-attest`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Fourth wave: zpire-agent joins the server with a join token and a bootstrap bundle, receives an agent X.509-SVID, and shows up in agent list."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Attest an agent (Priority: P1)

An operator starts an agent with a join token and a bootstrap bundle taken
from the server. The agent becomes healthy and holds an X.509-SVID whose
SPIFFE ID is the join-token identity. The server lists that agent.

**Why this priority**: Workloads have no agent to ask until one has attested.

**Independent Test**: Generate a token, write `bundle show` to a file, start
the agent with that token and that file, and run both health checks.

**Acceptance Scenarios**:

1. **Given** a live token and a bootstrap bundle that is the server's current bundle, **When** the operator starts the agent with `-joinToken`, **Then** `zpire-agent healthcheck` prints `Agent is healthy.` and exits 0.
2. **Given** that agent, **When** the operator runs `zpire-server agent list`, **Then** the output contains `spiffe://<trust-domain>/spire/agent/join_token/<token>` and the attestation type `join_token`.
3. **Given** a healthy agent, **When** the operator reads the agent's SVID back through the server, **Then** the leaf authenticates as that SPIFFE ID against the bootstrap bundle, and the leaf's life is the server's default X.509 SVID life.

---

### User Story 2 - Spend the token once (Priority: P1)

The same token does not attest a second agent. An expired token does not
attest. A bootstrap bundle that is not the server's bundle does not attest.

**Why this priority**: A reusable token, or a server the agent did not pin,
would admit an agent the operator did not approve.

**Independent Test**: Attest once, start a second agent with the same token,
and confirm it never becomes healthy.

**Acceptance Scenarios**:

1. **Given** a token that has already attested an agent, **When** another agent presents it, **Then** that agent exits 1, is not healthy, and `agent list` still shows one agent.
2. **Given** a token generated with `-ttl 1`, **When** an agent presents it more than one second later, **Then** the agent exits 1 and `agent list` does not show it.
3. **Given** a bootstrap bundle from a different trust domain, **When** the agent starts, **Then** the agent exits 1 and the token is not consumed.
4. **Given** a failed attempt that did not consume the token, **When** the operator starts the agent with the real bundle, **Then** attestation succeeds.

---

### User Story 3 - Keep the alias (Priority: P2)

A token that was generated with `-spiffeID` gives that agent a second
identity. A registration entry may name either identity as its parent.
The alias is visible after attestation.

**Why this priority**: Wave 003 stored the alias. Operators need to see that
it belongs to this agent before they point workloads at it.

**Independent Test**: Generate a token with `-spiffeID spiffe://example.org/myagent`, attest, and confirm `agent list` shows both identities.

**Acceptance Scenarios**:

1. **Given** an alias on the token, **When** the agent attests, **Then** `agent list` shows the join-token SPIFFE ID and the alias.
2. **Given** no `-spiffeID` at generation, **When** the agent attests, **Then** `agent list` shows only the join-token SPIFFE ID.
3. **Given** an attested alias, **When** the server restarts and the agent reconnects with the same data directory and no new token, **Then** the agent becomes healthy again and the token is not required a second time.

---

### User Story 4 - Refuse what is not a join (Priority: P2)

The agent rejects a config that names a TCP server, turns on insecure
bootstrap, or includes a `plugins` block. An unknown agent command fails.

**Why this priority**: Dialing an address this wave does not open would look
like a remote join that never happens.

**Independent Test**: Set `insecure_bootstrap` in the agent config and
confirm the agent exits 1 before presenting the token.

**Acceptance Scenarios**:

1. **Given** `server_address`, `server_port`, `insecure_bootstrap`, or `plugins` in the agent config, **When** the agent starts, **Then** the exit is 1 and the token is not consumed.
2. **Given** no `-joinToken` and no existing attestation in the agent data directory, **When** the agent starts, **Then** the exit is 1.
3. **Given** `--version`, **When** the operator runs it, **Then** the exit is 0 and the text is `zpire-agent 0.0.0`.

---

### Edge Cases

- The agent config names `trust_domain`, `server_socket_path`,
  `trust_bundle_path`, `data_dir`, and `socket_path`. A missing one of the
  first four is a startup error. `socket_path` defaults to
  `/tmp/spire-agent/public/api.sock`. The Workload API is not served on it
  until wave 005. The directory is created so the path is stable.
- The agent data directory is private to the user that started the agent.
- The agent's trust domain must equal the server's. A mismatch exits 1 and
  does not consume the token.
- The server proves it holds the current X.509 authority key before the
  agent sends the token. A failed proof does not consume the token.
- `agent list` on a server with no agents exits 0 and prints no agent block.
- `agent ban` and `agent evict` are rejected.
- A second agent process using the same agent data directory fails while
  the first holds it.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-401**: `zpire-agent run -config <file> -joinToken <token>` MUST attest to the server named by `server_socket_path`, check the server against `trust_bundle_path`, and become healthy only after it holds an agent X.509-SVID.
- **FR-402**: The agent SPIFFE ID MUST be `spiffe://<trust-domain>/spire/agent/join_token/<token>`. The leaf MUST pass X.509-SVID authentication against the bootstrap bundle.
- **FR-403**: A token MUST be rejected after it has been used or after its life, as defined in wave 002. A rejected presentation MUST NOT create an agent. A presentation that fails before the token is checked MUST NOT consume it.
- **FR-404**: `zpire-server agent list` MUST show each attested agent, its join-token SPIFFE ID, its attestation type `join_token`, and its expiry. An alias from wave 002 MUST be listed on that agent.
- **FR-405**: After a successful attest, a later start of the same agent data directory MUST become healthy without a new token. A new token MUST NOT be required on server restart.
- **FR-406**: `insecure_bootstrap`, `server_address`, `server_port`, `plugins`, and any unknown config key MUST exit 1 and MUST NOT consume a token.
- **FR-407**: `zpire-agent healthcheck` MUST print `Agent is healthy.` only when the agent holds an SVID and answers its socket. `--version` MUST print `zpire-agent 0.0.0`.
- **FR-408**: This wave MUST NOT issue a workload SVID. `api` commands MUST exit 1.

### Key Entities

- **Attested agent**: The join-token SPIFFE ID, optional alias, expiry of the agent SVID, and attestation type `join_token`.
- **Bootstrap bundle**: The file the operator copied from `bundle show`. It is the only authority the agent uses to recognize the server.
- **Agent SVID**: An X.509-SVID for the join-token SPIFFE ID. The private key stays with the agent.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-401**: An operator can go from a new token to `Agent is healthy.` and one row in `agent list` in one local run.
- **SC-402**: A second presentation of that token never becomes healthy and does not add a second row.
- **SC-403**: A wrong bootstrap bundle never becomes healthy and leaves the token usable.
- **SC-404**: After both processes restart, the same agent is healthy without a new token.

## Assumptions

- Server and agent run as the same user on one host, so the agent can connect to the node socket. Root may also connect, as in wave 001.
- The bootstrap file is PEM from `bundle show`, or a SPIFFE bundle document. Both MUST be accepted. A file that contains neither is a startup error and does not consume the token.
- The node protocol itself is specified in the wave plan. The operator-visible result is this spec.
- Reconnection without a token is how the agent survives a restart. It is not a second join, and it does not mint a second identity.
- Workload sockets are created empty so wave 005 can serve them. Connecting to the agent socket in this wave does not return an SVID.
