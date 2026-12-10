# Feature Specification: Server and Authority

**Feature Branch**: `001-server-ca`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "First wave of a Zig SPIRE: start zpire-server for one trust domain, create a self-signed X.509 authority and a JWT signing key, and show the bundle."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Open a trust domain (Priority: P1)

An operator names a config file and starts the server. The server creates
its data directory, a self-signed X.509 authority for that trust domain,
and one JWT signing key. It then answers a health check.

**Why this priority**: Without a trust domain there is no SPIRE server.

**Independent Test**: Start the server with a temporary config and run
`healthcheck` against its operator socket.

**Acceptance Scenarios**:

1. **Given** a config whose trust domain is `example.org`, **When** the operator starts the server, **Then** `healthcheck` prints `Server is healthy.` and exits 0.
2. **Given** a data directory that does not exist yet, **When** the server starts, **Then** that directory exists and is not readable or writable by other users.
3. **Given** a running server, **When** the operator starts a second server on the same data directory, **Then** the second start fails and the first server is unchanged.

---

### User Story 2 - Read the bundle (Priority: P1)

An operator prints the authority material the rest of the system will
trust. PEM is the default. The SPIFFE bundle document is available on
request. A restart does not mint a new authority.

**Why this priority**: Agents and workloads cannot be checked against an
authority the operator cannot see.

**Independent Test**: Run `bundle show` and `bundle show -format spiffe`,
restart the server, and compare the documents.

**Acceptance Scenarios**:

1. **Given** a healthy server, **When** the operator runs `bundle show`, **Then** standard output is one PEM certificate, the signing certificate for `spiffe://example.org` with no path, and the exit is 0.
2. **Given** a healthy server, **When** the operator runs `bundle show -format spiffe`, **Then** the document has sequence 1, one key with use `x509-svid` carrying that certificate, and one key with use `jwt-svid`.
3. **Given** a server that was stopped after story 1, **When** it is started again on the same data directory, **Then** both documents are unchanged and the sequence is still 1.

---

### User Story 3 - Refuse a config this wave does not accept (Priority: P1)

An operator who passes an unknown key, a `plugins` block, a bad trust
domain, or no config gets an error before the server listens and before a
data directory is created.

**Why this priority**: Ignoring a SPIRE key would claim a behavior this
wave does not have.

**Independent Test**: Point `-config` at a file that contains `plugins` and
confirm the process exits 1 without creating the data directory.

**Acceptance Scenarios**:

1. **Given** no `-config`, **When** the operator runs `run`, **Then** the exit is 1 and nothing is created.
2. **Given** a trust domain with a port, an empty host, uppercase letters, or a character outside letters, digits, dots, dashes, and underscores, **When** the operator starts the server, **Then** the exit is 1 and nothing is created.
3. **Given** `bind_address`, `bind_port`, `plugins`, or any other key this wave does not list, **When** the operator starts the server, **Then** the exit is 1 and nothing is created.
4. **Given** `ca_key_type` set to anything other than `ec-p256`, **When** the operator starts the server, **Then** the exit is 1.

---

### User Story 4 - Ask who this is (Priority: P2)

An operator can ask for help or the version. The server prints it and
exits 0 without creating a data directory.

**Why this priority**: The binary has to be identifiable before later waves
add commands.

**Independent Test**: Run `--help` and `--version`.

**Acceptance Scenarios**:

1. **Given** `--help`, **When** the operator runs it, **Then** the exit is 0, the text names `zpire-server` and the commands this wave accepts, and no directory is created.
2. **Given** `--version`, **When** the operator runs it, **Then** the exit is 0 and the text is `zpire-server 0.0.0`.

---

### Edge Cases

- The trust domain host is at most 255 bytes. `example.org` is accepted.
- `ca_ttl`, `default_x509_svid_ttl`, and `default_jwt_svid_ttl` accept a
  number of seconds or a unit of `s`, `m`, or `h`. The defaults are 24
  hours, 1 hour, and 5 minutes.
- A zero or negative duration is rejected.
- `socket_path` and `node_socket_path` default to
  `/tmp/spire-server/private/api.sock` and
  `/tmp/spire-server/private/node.sock`. The directory that holds them is
  not accessible to other users. The sockets are not accessible to other
  users.
- A missing `trust_domain` or `data_dir` is a startup error.
- `healthcheck` against a socket with no server exits 1 and does not print
  `Server is healthy.`
- Success prints no `zpire-server:` line. Failure prints one, on standard
  error.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-101**: `zpire-server run -config <file>` MUST start one server for the trust domain in that file, create the authority material, and listen on the operator socket and the node socket.
- **FR-102**: The X.509 authority MUST be a self-signed signing certificate whose SPIFFE ID is `spiffe://<trust-domain>` with no path. The key type MUST be `ec-p256`.
- **FR-103**: The server MUST create one JWT signing key of the same type and MUST include both keys in the SPIFFE bundle.
- **FR-104**: `bundle show` MUST print the X.509 authority as PEM. `bundle show -format spiffe` MUST print the SPIFFE bundle document at sequence 1. A restart MUST keep the same keys and the same sequence.
- **FR-105**: `healthcheck` MUST print `Server is healthy.` and exit 0 when the operator socket answers. Otherwise it MUST exit 1.
- **FR-106**: The data directory and both sockets MUST be private to the user that started the server, and root MAY connect to the sockets. Another user MUST NOT read the data directory.
- **FR-107**: An unknown command, an unknown flag, an unknown config key, a `plugins` block, `bind_address`, and `bind_port` MUST exit 1 before a data directory is created. `ca_key_type` other than `ec-p256` MUST exit 1.
- **FR-108**: A trust domain that breaks the SPIFFE ID host rules MUST be rejected. The server MUST NOT lowercase an invalid host in order to accept it.
- **FR-109**: `--help` and `--version` MUST exit 0 without creating a data directory. `--version` MUST print `zpire-server 0.0.0`.
- **FR-110**: This wave MUST NOT accept `token`, `entry`, `agent`, or `federation` commands. Each of those MUST exit 1.

### Key Entities

- **Trust domain**: The host in `spiffe://<trust-domain>`. One server has one.
- **X.509 authority**: The self-signed signing certificate and its private key.
- **JWT signing key**: The private key whose public half is the `jwt-svid` key in the bundle.
- **Bundle**: The public keys of this trust domain, plus a sequence number. Sequence 1 at creation.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-101**: An operator can start a server and see `Server is healthy.` within 5 seconds on a local machine.
- **SC-102**: After a restart, `bundle show -format spiffe` is byte-for-byte the same document, still at sequence 1.
- **SC-103**: A config this wave does not accept exits 1 and leaves no data directory behind.
- **SC-104**: A user other than the owner and root cannot read the data directory or connect to either socket.

## Assumptions

- The binary is `zpire-server`. Its version string is `0.0.0`.
- One trust domain per server. A second trust domain is a later concern.
- The operator socket and the node socket are Unix sockets on this host. TCP is out of scope.
- PEM and the SPIFFE bundle document are the two formats. No other `-format` value is accepted.
- Join tokens, registration entries, and agents arrive in later waves. The node socket is created now so those waves have an address to use.
- The config file is the file named by `-config`. No default path is read.
- Defaults for the socket paths match SPIRE's private directory under `/tmp/spire-server/private`.
