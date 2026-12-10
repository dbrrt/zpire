# Research: Join Token

## Decision: Store SHA-256 of the UUID, never the UUID

**Rationale**: Principle III says the token is shown once and is not recoverable from the server data. The operator sees `Token: <uuid>` on standard output. The state file stores 32 bytes of SHA-256 and the expiry. A test scans the data directory for the UUID text and for the 16 raw bytes.

**Alternatives considered**: Encryption of the token at rest would still be recoverable by the server process and would fail the "search the directory" scenario if the ciphertext sat next to a known nonce. SPIRE stores a hash of the join token; this matches that outcome.

## Decision: The UUID is the path segment

**Rationale**: SPIRE's agent identity is `spiffe://<trust-domain>/spire/agent/join_token/<token>`, and the token `token generate` prints is that path segment. Wave 004 will build the SPIFFE ID from the same UUID. The hash is of the canonical lowercase UUID text, not of the raw 16 bytes, so the lookup string is the string the agent will send.

**Alternatives considered**: A separate random SPIFFE ID path would diverge from SPIRE's `agent list` output. Hashing the raw bytes would make wave 004's lookup depend on a second encoding.

## Decision: Alias is stored in the clear

**Rationale**: The alias is a SPIFFE ID, not a secret. It has to survive restart and be visible after attestation. It is checked with the wave 001 ID rules plus "same trust domain" and "non-root path" before the token record is appended. A failed check writes nothing, including no hash.

**Alternatives considered**: Hiding the alias until wave 004 would make the restart scenario in this spec untestable without the agent.

## Decision: Expiry is wall-clock seconds

**Rationale**: `-ttl` is seconds, as in SPIRE. The record stores the absolute expiry. There is no test clock. Wave 004 sleeps for a 1-second token. This wave checks that `-ttl 0` and a negative value never append a record.

**Alternatives considered**: An environment variable that freezes time would be a trust input the constitution does not name.
