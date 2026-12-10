# Research: Workload JWT

## Decision: ES256 with the wave 001 key

**Rationale**: The bundle already publishes one P-256 `jwt-svid` key. ES256 is ECDSA P-256 with SHA-256, which `std.crypto` signs. The header is `{"alg":"ES256","kid":"<thumbprint>","typ":"JWT"}`. `kid` is the RFC 7638 thumbprint already stored on the JWK. Validators that ignore `kid` still try the one key.

**Alternatives considered**: RS256 needs an RSA signer the constitution did not adopt. `EdDSA` would be a second key type beside `ec-p256`.

## Decision: Claims are the three the JWT-SVID spec requires

**Rationale**: `sub` is the SPIFFE ID. `aud` is an array even when there is one audience, so a verifier does not have to accept both a string and an array. `exp` is Unix seconds. No `nbf`, no `jti`, no extra private claims. A token with `alg` other than `ES256`, including `none`, is rejected before verification. The signature covers the ASCII of `base64url(header).base64url(payload)`.

**Alternatives considered**: Adding `iat` is allowed by the JWT-SVID spec and is not required. Leaving it out keeps the comparison in tests exact.

## Decision: The server mints, the agent matches

**Rationale**: The JWT private key never leaves the server data directory. The agent sends `mint-jwt` only after the wave 006 match. The server refuses a SPIFFE ID whose entry parent is not this agent. `ValidateJWTSVID` can run on the agent: it has the bundle from the server and does not need the private key. `FetchJWTBundles` does not require a match, as the spec says.

**Alternatives considered**: Minting inside the agent would copy the JWT seed to every host. Validating only on the server would add a round trip the agent can do locally, and the spec's CLI talks to the agent socket.

## Decision: Expiry tests sleep

**Rationale**: `-jwtSVIDTTL 1` is a real one-second life. The test fetches, validates immediately, sleeps two seconds, and validates again. There is no clock injection.

**Alternatives considered**: A fake clock in the server would be an unscheduled input.
