# Research: Server and Authority

## Decision: Zig 0.16.0 and no dependencies

**Rationale**: The constitution pins the compiler in `build.zig.zon` at 0.16.0. `std.crypto.ecdsa` signs and verifies P-256. `std.crypto.Certificate` parses and verifies a certificate. `std.posix` opens a Unix socket. That is the whole stack this wave needs.

**Alternatives considered**: Zig 0.17 is installed on this machine and has `std.http.Server`, which this wave does not use. OpenSSL can issue certificates and was rejected by the constitution.

## Decision: Issue the authority with a local DER writer

**Rationale**: `std.crypto.Certificate` has `parse` and `verify` and no issuer. The authority is one self-signed profile: version 3, ECDSA P-256, SHA-256, basic constraints `cA` true and critical, key usage `keyCertSign` and critical, subject key identifier, and one URI SAN `spiffe://<trust-domain>` with no path. The test gate is that `Certificate.parse` accepts the bytes and `Certificate.verify` accepts the certificate as its own issuer.

**Alternatives considered**: A third-party X.509 library would violate the no-dependency rule. Skipping the URI SAN on the authority would leave the bundle without the SPIFFE ID the X.509-SVID spec asks a signing certificate to carry.

## Decision: One JWT key is generated now and not used to sign

**Rationale**: `bundle show -format spiffe` must already contain one `jwt-svid` key. Minting a JWT-SVID is wave 007. The key is ECDSA P-256. Its JWK uses `kty` `EC`, `crv` `P-256`, and `use` `jwt-svid`. `kid` is the RFC 7638 thumbprint. The private half stays in `data_dir`.

**Alternatives considered**: Omitting the JWT key until wave 007 would make the wave 001 bundle document incomplete. RSA was rejected because the standard library's convenient signer for this work is ECDSA P-256, and `ca_key_type` accepts only `ec-p256`.

## Decision: A private directory, replaced atomically

**Rationale**: Principle III requires the data directory to be private to the owner. One state file plus two key files is enough for one trust domain. The state file is written to a temporary sibling, fsynced, and renamed. A crash during the write leaves the previous state.

**Alternatives considered**: SQLite is the SPIRE default and is a C library, which the constitution forbids. Keeping the bundle only in memory would fail the restart scenario.

## Decision: Operator and node sockets use a length-prefixed JSON frame

**Rationale**: Only zpire will speak these sockets. SPIRE's private gRPC is explicitly out of the constitution. A frame is a 4-byte big-endian length and a JSON object, maximum 1 MiB. Wave 001 handles `healthcheck` and `bundle`. The node socket is bound so the path exists, and the process accepts a connection and closes it until wave 004.

**Alternatives considered**: Speaking SPIRE's gRPC Registration API would require HTTP/2 and SPIRE's private protos, which later waves still do not adopt. An HTTP server on the Unix socket would invent a second public API.

## Decision: Reject unknown HCL keys in a small reader

**Rationale**: The config is SPIRE-shaped: a `server { key = "value" }` block, comments with `#`, and durations `Ns`, `Nm`, `Nh`, or a bare number of seconds. The reader accepts only the keys in the server contract. Anything else, including a nested `plugins` block, is a startup error before `mkdir` of `data_dir`.

**Alternatives considered**: A full HCL library is a dependency and accepts constructs this wave would then have to ignore. Ignoring unknown keys breaks Principle IV.
