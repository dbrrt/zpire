# zpire waves

zpire is a SPIRE server and a SPIRE agent, `zpire-server` and `zpire-agent`.
The first ten waves are specified and planned. Wave 001 is tasked in
`specs/001-server-ca/tasks.md`. Nothing in this repository implements a
wave yet. Each wave depends on the ones in its row. They edit the same two
programs, so they are implemented in order, one at a time.

`.specify/feature.json` points at `specs/001-server-ca`. The next Spec Kit
command is `/speckit-implement` on that wave.

A SPIRE command, flag, or config key that no specified wave accepts is
rejected. It is not ignored.

## Order

| Wave | Directory | Depends on | Delivers |
|------|-----------|------------|----------|
| 001 | `specs/001-server-ca` | — | `zpire-server run`. One trust domain, a self-signed X.509 authority, a JWT signing key, and `bundle show`. |
| 002 | `specs/002-join-token` | 001 | `token generate`. A one-time join token, shown once, with a default life of 600 seconds. |
| 003 | `specs/003-registration` | 001 | `entry create`, `entry show`, and `entry delete`. Selectors are stored and not yet evaluated. |
| 004 | `specs/004-agent-attest` | 002, 003 | `zpire-agent run -joinToken`. The agent attests with the token and holds an agent X.509-SVID. `agent list`. |
| 005 | `specs/005-workload-x509` | 004 | Workload API X.509 profile for `unix:uid`. `api fetch x509` writes the leaf, the key, and the bundle. |
| 006 | `specs/006-unix-selectors` | 005 | `unix:gid`, `unix:user`, `unix:group`, and `unix:path`. Selectors are combined. Several identities can be returned, with hints. |
| 007 | `specs/007-workload-jwt` | 005 | JWT-SVID profile. `api fetch jwt` and `api validate jwt`. Audience is required. |
| 008 | `specs/008-svid-rotation` | 006, 007 | The authority overlaps with its successor. The agent and the workload stream pick up the new documents before the old ones expire. |
| 009 | `specs/009-bundle-endpoint` | 008 | This trust domain serves its bundle over HTTPS with the `https_web` profile. |
| 010 | `specs/010-federate` | 009 | `federation create` and `federation refresh`. A named foreign trust domain is fetched, and a workload that federates with it can validate that domain's documents. |

002 and 003 both depend only on 001. 004 needs a token and a place to put
the alias entry, so it comes after both. 006 and 007 both sit on the
Workload API from 005 and do not need each other. 008 needs both, because
it rotates X.509 and JWT documents. Do not implement 006 and 007 together.

## What each wave keeps

### 001 — Server and authority

The server starts from a config file the operator names. It creates the
trust domain, a self-signed signing certificate whose SPIFFE ID has no
path, and one JWT signing key. `healthcheck` prints `Server is healthy.`
`bundle show` prints the X.509 authority as PEM. `bundle show -format
spiffe` prints the SPIFFE bundle, sequence 1, with one `x509-svid` key and
one `jwt-svid` key. A restart keeps both keys and does not bump the
sequence. A bad trust domain, an unknown config key, and `plugins` fail
before any directory is created.

### 002 — Join token

`token generate` prints `Token:` and a UUID once. The default life is 600
seconds. `-ttl` sets that life. `-spiffeID` records an alias in this trust
domain. After the command exits, the token string is not recoverable from
the server data. There is no command to print it again.

### 003 — Registration

`entry create` stores a parent ID, a SPIFFE ID, Unix selectors, and TTLs.
`entry show` lists them. `entry delete` removes one by entry ID. The
SPIFFE ID rules (scheme, trust domain, path, length) are enforced here.
Selectors are not compared to a process yet. Flags this wave does not
implement, including `-admin`, `-dns`, and `-federatesWith`, are rejected.

### 004 — Agent attestation

The agent is configured with the server's node socket, the trust domain,
and a bootstrap bundle file. `-joinToken` presents the token. The server
proves it holds the authority key, the agent checks that proof against the
bootstrap bundle, and the token then fails on a second use or after
expiry. The agent's SPIFFE ID is
`spiffe://<trust-domain>/spire/agent/join_token/<token>`. `agent list`
shows it. `healthcheck` on the agent prints `Agent is healthy.` An alias
from 002 is an extra identity of that agent, and a workload entry may name
either identity as its parent.

### 005 — Workload X.509

The agent serves the Workload API on its socket. A process whose uid
matches a `unix:uid` selector, and whose entry parent is this agent,
receives an X.509-SVID. `api fetch x509 -write` writes `svid.0.pem`,
`svid.0.key`, and `bundle.0.pem`. A caller with no matching entry is
refused. A client that omits the Workload API security header is refused.
Other Unix selector types still do not match. JWT commands are still
rejected.

### 006 — Unix selectors and several identities

`unix:gid`, `unix:user`, `unix:group`, and `unix:path` are evaluated. An
entry matches only when every selector matches. Two matching entries
produce two SVIDs. The list is ordered by SPIFFE ID, then entry ID, and
the first is the default. Hints, when set, are unique in that list. A
missing name for a uid or gid means a `unix:user` or `unix:group` selector
does not match.

### 007 — Workload JWT

`api fetch jwt -audience` returns a JWT-SVID for each matching identity.
`sub` is the SPIFFE ID. `aud` contains the audience the caller named.
`exp` is set. The default life is 5 minutes. `api validate jwt` accepts a
token whose signature, SPIFFE ID, audience, and expiry hold against the
local bundle, and rejects the others. `FetchJWTBundles` returns only
`jwt-svid` keys. A foreign trust domain is not accepted yet.

### 008 — Rotation

When half of the authority lifetime remains, the server publishes the
successor next to the current key and bumps the bundle sequence. Documents
signed by the old key still verify. New documents are signed by the
successor. The agent replaces its own SVID before half of that SVID's life
has passed. An open X.509 stream receives a full new response, not a
delta. When the old authority certificate expires, it leaves the bundle.
The same overlap applies to the JWT signing key. Tests use a short
`ca_ttl` rather than a hidden clock.

### 009 — Bundle endpoint

`federation.bundle_endpoint` with the `https_web` profile and a serving
certificate file makes this trust domain's bundle available at HTTPS. The
body is the SPIFFE bundle document. ACME and the `https_spiffe` serving
profile are rejected. The handshake is the TLS 1.3 suite the constitution
names.

### 010 — Federation

`federation create` records one foreign trust domain, its HTTPS bundle URL,
and the `https_web` profile. `federation refresh` fetches it.
`federation list`, `show`, and `delete` manage that record. A lower
`spiffe_sequence` does not replace a stored bundle. A workload receives
the foreign bundle only when its entry names that trust domain with
`-federatesWith`, which this wave accepts. The workload can then validate
that domain's X.509-SVID and JWT-SVID. `https_spiffe` and ACME stay
rejected.

## Still unscheduled

These wait for their own specification. Until then the program rejects the
command or the key instead of guessing:

- A remote agent. The server does not listen on `bind_address` or
  `bind_port`, and the agent does not dial `server_address`.
- SPIRE's private server and agent gRPC APIs. The two zpire programs speak
  the node protocol in the wave 004 contract. Stock SPIRE binaries are not
  on the other end.
- `insecure_bootstrap`, and any attestor other than the join token and the
  Unix selectors. No Kubernetes, cloud, Docker, or systemd attestor.
- An upstream authority, an intermediate CA, and certificate revocation
  lists.
- The WIT-SVID profile. Those methods stay unimplemented.
- ACME, and the `https_spiffe` bundle profile.
- Nested SPIRE, Envoy SDS, and an OIDC discovery document.
- A SQL datastore, more than one server, and a Windows agent.
- Entry update, agent ban, and registration aliases beyond the join-token
  alias from wave 002.
