# Research: Agent Attestation

## Decision: The server signs a nonce before it sees the token

**Rationale**: Principle V says the agent trusts the bootstrap bundle and nothing else. The agent sends 32 random bytes. The server signs them with the current X.509 authority private key and returns the authority certificate. The agent checks that certificate against the bootstrap bundle and checks the signature. Only then does it send the token. A bad signature closes the connection with the token unsent, so the server cannot mark it consumed.

**Alternatives considered**: TLS would also prove the server key, and Zig 0.16 has no TLS server. Wave 009 adds a small TLS 1.3 listener for the public bundle endpoint. Using it here would pull that work forward and still would not be SPIRE's Node API. `insecure_bootstrap` would skip the proof and is rejected.

## Decision: The agent generates the leaf key

**Rationale**: Principle I says a private key is written only to its owner. The agent generates a P-256 key, sends the public key with the token, and the server returns a leaf. The server does not see the seed. The leaf profile matches what wave 005 will issue for workloads: `cA` false, `digitalSignature`, extended key usage clientAuth and serverAuth, one URI SAN, no `keyCertSign` and no `cRLSign`.

**Alternatives considered**: Generating the key on the server and returning the seed would put the agent's private key in the server data directory.

## Decision: Reconnect uses the stored leaf key, not a new token

**Rationale**: After a successful attest the agent has a key and a SPIFFE ID on disk. On the next start, if `-joinToken` is absent and that key exists, the agent opens the node socket, repeats the nonce proof, and asks for a fresh leaf for the same public key or a new public key it generated. The server finds the agent record by SPIFFE ID. This is not a second consumption of the token. If the data directory is empty, `-joinToken` is required.

**Alternatives considered**: Requiring a new token on every restart would make the spec's restart scenario fail. Treating reconnect as a new agent would mint a second SPIFFE ID.

## Decision: Alias is a second identity on the agent record

**Rationale**: `-spiffeID` at token generation stored an alias. On consume, the server copies that alias onto the agent record and `agent list` prints it. Workload parents in later waves match either ID. The alias is not a second URI SAN on the agent leaf, because an authenticating X.509-SVID has exactly one URI SAN. The leaf carries the join-token ID.

**Alternatives considered**: Putting the alias in the SAN would break Principle I. Creating a second leaf for the alias is unnecessary until a workload needs that ID as a parent, and the parent check can compare strings without a second certificate.

## Decision: Bootstrap file is PEM or a SPIFFE bundle

**Rationale**: Operators copy `bundle show` (PEM) or `bundle show -format spiffe`. The agent accepts both. The PEM path uses the certificates as the only trust anchors. The SPIFFE path uses keys whose `use` is `x509-svid`. A file that parses as neither is a startup error before a connection.

**Alternatives considered**: Accepting only PEM would make the SPIFFE document this program already emits unusable as a bootstrap file.
