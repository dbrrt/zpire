<!--
Sync Impact Report
- Version change: (unratified template) → 1.0.0
- Modified principles:
  - [PRINCIPLE_1_NAME] → I. The Document Is the Identity
  - [PRINCIPLE_2_NAME] → II. The Caller Is Who the Kernel Says
  - [PRINCIPLE_3_NAME] → III. A Secret Is Shown Once
  - [PRINCIPLE_4_NAME] → IV. An Implemented Command Matches SPIRE
  - [PRINCIPLE_5_NAME] → V. Nothing Is Trusted That Was Not Named
- Added sections:
  - Product
  - Development Workflow
- Removed sections: none (template placeholders replaced)
- Product: server and agent share a host and a Unix socket. SPIRE's private
  gRPC API is not spoken. The bundle endpoint, when specified, offers TLS 1.3
  with one suite, which is narrower than the Mozilla intermediate set.
  https_web trusts the system store, plus SSL_CERT_FILE when that variable
  is set.
- Follow-up TODOs: none
-->

# zpire Constitution

## Core Principles

### I. The Document Is the Identity

A SPIFFE ID that zpire issues or accepts is carried in an X.509-SVID or a
JWT-SVID. The checks are the SPIFFE specifications for that document. zpire
MUST reject a document that fails them. An X.509-SVID used to authenticate
MUST contain exactly one URI SAN, and that SAN MUST be a SPIFFE ID with a
non-root path. A JWT-SVID MUST include `sub`, `aud`, and `exp`, and `sub`
MUST be a SPIFFE ID. The only authorities for a trust domain are the keys in
that domain's bundle. A private key MUST NOT appear in a log, and MUST NOT
be written anywhere except to the process that owns that identity or into
the server data directory.

### II. The Caller Is Who the Kernel Says

A workload SVID is issued only when a registration entry matches the process
that connected to the Workload API. The uid, the gid, and the executable
path are the values the kernel reports for that connection. zpire MUST NOT
trust a uid, gid, user, group, or path written in the request. An entry
matches only when every selector on it matches. No matching entry means no
SVID.

### III. A Secret Is Shown Once

A join token is printed once, stored only as a hash, and MUST fail if it is
presented again or after it has expired. The server data directory and the
agent data directory MUST be readable and writable only by the user that
owns the process. The server's operator socket and node socket MUST be
reachable only by that user and by root. Logs MUST NOT contain an unused
join token, a private key, or a JWT-SVID.

### IV. An Implemented Command Matches SPIRE

Where zpire implements a `spire-server` or `spire-agent` command, the
spelling and the observable result match SPIRE for that command. A command,
a flag, or a config key this program does not implement MUST be rejected.
It MUST NOT be ignored, and it MUST NOT be given a different meaning. A
Workload API method zpire implements matches the SPIFFE Workload API
specification, including the security header.

### V. Nothing Is Trusted That Was Not Named

The server trusts the authority it created in the data directory the config
names. The agent trusts the server only through the bootstrap bundle file
the config names. A foreign trust domain is trusted only after the operator
configured that domain and a fetch of its bundle succeeded. zpire MUST NOT
read cloud metadata, a kubelet, Docker, or proxy variables, and it MUST NOT
add an attestor the specification did not name. `insecure_bootstrap` is not
implemented and MUST be rejected.

The one environment variable that adds trust is `SSL_CERT_FILE`. It applies
only to the `https_web` profile, and only when it is set. Unset, `https_web`
uses the system trust store alone.

## Product

zpire is a SPIRE server and a SPIRE agent. The binaries are `zpire-server`
and `zpire-agent`. The language is Zig. The compiler is the version pinned
in `build.zig.zon` (0.16.0). X.509-SVIDs and JWT-SVIDs use ECDSA P-256 and
SHA-256 from the Zig standard library. Where a wave speaks TLS, the
handshake is TLS 1.3 with `TLS_AES_128_GCM_SHA256` and X25519, also from
that library. The program MUST NOT link OpenSSL, another C TLS stack, a C
datastore, or a third-party protobuf or gRPC library.

The first ten waves run the server and the agent on one host. They talk
through a Unix socket the config names. They do not open a TCP port for
that channel, and they do not speak SPIRE's private server API. A stock
`spire-agent` cannot join `zpire-server`, and `zpire-agent` cannot join a
stock `spire-server`, until a later specification says so. A Workload API
client that speaks the SPIFFE Workload API can use `zpire-agent`.

Leaves issued in these waves are signed by the trust domain's self-signed
root. The chain is that leaf and that root. SPIRE often inserts an
intermediate. A document zpire issues still has to pass the X.509-SVID
checks.

The bundle endpoint, once a wave specifies it, is HTTPS. The one suite
above is a subset of the Mozilla intermediate requirements in the SPIFFE
Federation specification. That gap is accepted here. A later wave widens
the handshake only by specifying it.

A behavior a wave claims MUST be demonstrated by a test that starts the
processes it needs. `zig build test` MUST pass with no route to the public
internet. Tests live in the Zig sources. For `https_web`, a test sets
`SSL_CERT_FILE` to a root it created instead of installing that root into
the system store.

The version string is `0.0.0` until a specification changes it.

## Development Workflow

Work follows Spec Kit: constitution, specification, plan, tasks, then
implementation. Waves are sequential specifications. A later wave MUST NOT
be implemented before the waves it depends on. The first ten waves edit the
same two programs, so they are not implemented in parallel. Order is fixed
in `specs/ROADMAP.md`.

A change is acceptable only when all of the following hold:

- It complies with Principles I–V.
- `zig build test` passes.
- The command contract for each implemented wave still matches.
- A SPIRE command was specified before the program accepted it.

Reviewers reject a change that issues an SVID to a process whose selectors
do not all match, accepts a join token twice, trusts a trust domain the
operator did not name, ignores an unknown command or config key, or links
OpenSSL or a C datastore.

## Governance

This constitution supersedes informal SPIRE compatibility and style
preferences. Specs, plans, and tasks MUST be checked against it before
implementation. If a proposal conflicts with a principle, the principle
wins unless this document is amended first.

Amendments are pull requests that change this file, state the version bump,
and list which principles changed. Versioning is semantic:

- MAJOR: a principle is removed or redefined so existing decisions no
  longer comply.
- MINOR: a new principle or a materially expanded rule.
- PATCH: wording that does not change what is required.

Ratification and amendment dates use ISO `YYYY-MM-DD`. Compliance is
reviewed when a wave is planned and again when it is implemented. The
behavior reference for an implemented command is SPIRE's documented result
for that command. The SPIFFE specifications are the reference for an
identity document and for the Workload API. SPIRE's private gRPC APIs are
not a reference until a specification adopts them.

Where SPIRE and a SPIFFE specification disagree about a document, the
SPIFFE specification wins. Where this constitution and SPIRE disagree about
a command zpire has specified, the specification states the difference, and
this file is amended first if a principle would otherwise break.

**Version**: 1.0.0 | **Ratified**: 2026-12-10 | **Last Amended**: 2026-12-10
