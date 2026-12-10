# Research: Bundle Endpoint

## Decision: TLS 1.3 server, one suite

**Rationale**: Zig 0.16's `std/crypto/tls/Client.zig` is a client. The endpoint has to be the server. The constitution already limits the handshake to TLS 1.3, `TLS_AES_128_GCM_SHA256`, and X25519. The record layer is what that suite needs: ClientHello, ServerHello, EncryptedExtensions, Certificate, CertificateVerify, Finished, then HTTP bytes as application data. No 0-RTT. No renegotiation. No TLS 1.2. A client that offers none of that suite fails the handshake, which is the spec.

**Alternatives considered**: OpenSSL is forbidden. Terminating TLS in a sidecar is a second program the spec does not name. Serving HTTP would not be a SPIFFE bundle endpoint.

## Decision: SPIRE's serving_cert_file block, reject ACME

**Rationale**: SPIRE's `profile "https_web" { serving_cert_file { cert_file_path, key_file_path } }` is the operator-facing shape. The certificate must include the bind address as an IP SAN or a DNS SAN. `acme` needs a public CA and is rejected at startup with the port unopened. Profile `https_spiffe` is rejected the same way. Unknown keys inside the block are rejected.

**Alternatives considered**: Inventing a zpire-only config key would break Principle IV for a block SPIRE already has. Accepting `acme` and failing at runtime would open a listener this wave cannot complete.

## Decision: Any GET path returns the bundle

**Rationale**: SPIRE's endpoint URL is whatever the operator puts in `bundle_endpoint_url`. This listener has no path router. Every GET returns the document. Other methods get status 405 and an empty body. The document is `bundle show -format spiffe` with `spiffe_refresh_hint` set from `refresh_hint` (default 5 minutes, written in seconds).

**Alternatives considered**: Serving only `/.well-known/spiffe/bundle.json` would break an operator whose SPIRE URL has no path.

## Decision: Tests mint a web leaf with the existing DER writer

**Rationale**: The test needs a certificate for `127.0.0.1` that `std.crypto.tls.Client` will accept when the test root is the trust anchor. The wave 001 writer gains a leaf profile with an IP SAN and `cA` false. That helper is for tests and for nothing the server issues as a SPIFFE SVID. The server under test loads the PEM files; it does not special-case the test.

**Alternatives considered**: Using the system trust store would require a public certificate. Skipping TLS in the test would not exercise the handshake the spec requires.
