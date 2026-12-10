# Research: SVID Rotation

## Decision: Half-life, checked about once a second

**Rationale**: The spec uses `ca_ttl` and the SVID TTLs as the only clocks. The server computes `not_before + ca_ttl/2`. When `now` passes that instant and no successor exists, it mints one and bumps the sequence in the same state rewrite. The agent does the same with its leaf's not-before and not-after. A 1-second poll is enough for a 4-second test TTL and does not need a new config key.

**Alternatives considered**: Rotating only at process start would miss an overlap while the process stays up, which is the case the stream test holds open. A `rotate now` command is not a SPIRE command this spec listed.

## Decision: The successor is signed by the current authority

**Rationale**: During overlap the bundle has two certificates. The new one is signed by the old authority key so a verifier that still holds only the old bundle can verify the new certificate's signature, and a verifier that has fetched the new bundle can verify it as a second anchor. Leaves issued after publication chain to the successor (leaf, successor). Verifiers that use the bundle as a set of anchors accept either root. When the old certificate's not-after passes, that key and the paired JWT key are removed and the sequence bumps again.

**Alternatives considered**: A second self-signed root would not chain to the key verifiers already hold. Keeping the old key forever would fail the retirement scenario.

## Decision: The X.509 stream stays open

**Rationale**: Wave 005 allowed the handler to close after the first message. This wave does not. It waits, and when the cached leaf crosses half-life, or the match set changes, it writes another gRPC message on the same stream. The message contains the full set. The CLI in wave 005 still reads one message and exits; the rotation test speaks HTTP/2 itself and reads two.

**Alternatives considered**: Making `api fetch x509` block until rotation would change the wave 005 command, which returns as soon as the first SVID is written.

## Decision: One successor slot

**Rationale**: If the process restarts in the overlap, it loads both generations and does not mint a third. If it restarts after retirement, it loads the survivor. The sequence is a field in the state file, not recomputed from the number of keys.

**Alternatives considered**: Minting on every start would break the spec's restart scenario.
