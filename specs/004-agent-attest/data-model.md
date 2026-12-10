# Data Model: Agent Attestation

## Agent record (server)

- **SPIFFE ID**: `spiffe://<trust-domain>/spire/agent/join_token/<uuid>`.
- **Alias**: copied from the token record. Absent if the token had none.
- **Attestation type**: `join_token`.
- **Expiry**: not-after of the current agent leaf.
- **Public key**: the agent's current P-256 public key, so a reconnect can be recognized.

Created only after the nonce verifies and the token hash matches an unconsumed, unexpired record. The token's `consumed` flag becomes true in the same state rewrite as the insert.

## Agent disk (agent)

- **Seed**: mode 0600.
- **SPIFFE ID**: the join-token ID.
- **Leaf**: last certificate, so healthcheck can answer before a refresh returns.
- **Lock**: a second `run` on the same directory exits 1.

## Token transitions used here

- Unconsumed and unexpired, proof ok → consumed, agent record created.
- Consumed → refuse, no second record.
- Expired → refuse, stay unconsumed so the operator can see it failed, and the record may be dropped on the next load.
- Proof failed → token flag unchanged, no connection proceeds to the token message.

## Leaf

Same X.509-SVID authentication profile as a workload leaf, specified in wave 005's contract and issued here for the agent ID. Life is `default_x509_svid_ttl`. Chain is leaf then the current root. The private key never enters the server state file.

## Config identity

The agent's `trust_domain` must equal the server's. The comparison is on the strings after both have passed the host rules. The agent does not learn the trust domain from the certificate.
