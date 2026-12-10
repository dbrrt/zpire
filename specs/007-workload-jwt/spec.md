# Feature Specification: Workload JWT

**Feature Branch**: `007-workload-jwt`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Seventh wave: FetchJWTSVID, FetchJWTBundles, and ValidateJWTSVID. Audience is required. api fetch jwt and api validate jwt."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Fetch a JWT-SVID (Priority: P1)

A workload that already matches an entry can ask for a JWT-SVID for an
audience it names. The token's subject is the SPIFFE ID. The audience
contains the value the caller sent. The token expires.

**Why this priority**: X.509 is not usable by a caller that only has a
bearer token.

**Independent Test**: Fetch a JWT for audience `reports` and confirm `sub`,
`aud`, and `exp` without trusting the signature yet.

**Acceptance Scenarios**:

1. **Given** one matching entry, **When** the caller runs `api fetch jwt -audience reports`, **Then** the exit is 0 and the output contains the SPIFFE ID and one token.
2. **Given** that token, **When** its claims are read, **Then** `sub` is the entry's SPIFFE ID, `aud` contains `reports`, and `exp` is in the future by the entry's JWT TTL.
3. **Given** no `-audience`, **When** the caller fetches a JWT, **Then** the exit is 1 and no token is printed.
4. **Given** two matching entries, **When** the caller fetches for one audience, **Then** one token is returned per entry, in the same order as the X.509 list.

---

### User Story 2 - Validate a JWT-SVID (Priority: P1)

A workload can ask the agent to validate a token for an audience. A good
token yields the SPIFFE ID. The wrong audience, a broken signature, an
unknown trust domain, and an expired token are rejected.

**Why this priority**: The Workload API's validate method exists so a
workload does not have to implement the checks itself.

**Independent Test**: Validate the token from story 1, then validate it
again with a different audience and confirm the second call fails.

**Acceptance Scenarios**:

1. **Given** a token just fetched for `reports`, **When** the caller runs `api validate jwt -audience reports -svid <token>`, **Then** the exit is 0 and the printed SPIFFE ID is the token's `sub`.
2. **Given** the same token, **When** the audience is `other`, **Then** the exit is 1 and no SPIFFE ID is printed as a success.
3. **Given** a token whose signature does not match the local bundle, or whose `sub` is not a SPIFFE ID, or whose `exp` has passed, **When** it is validated, **Then** the exit is 1.
4. **Given** a token for a trust domain that is not this server's, **When** it is validated, **Then** the exit is 1.

---

### User Story 3 - Fetch only JWT keys (Priority: P2)

A caller can fetch the JWT bundle for the local trust domain. That bundle
contains the JWT signing keys and does not contain the X.509 authority.

**Why this priority**: A verifier that already speaks JWT needs the keys
without taking a private key or a certificate.

**Independent Test**: Fetch the JWT bundles and confirm the document has a
`jwt-svid` key and no `x509-svid` key.

**Acceptance Scenarios**:

1. **Given** a healthy agent, **When** a client calls `FetchJWTBundles`, **Then** the local trust domain is present and every key in that set has use `jwt-svid`.
2. **Given** that set, **When** the token from story 1 is checked against it, **Then** the signature holds.
3. **Given** a caller with no matching entry, **When** they call `FetchJWTSVID`, **Then** the call is refused. `FetchJWTBundles` still returns the local JWT bundle.

---

### Edge Cases

- The default JWT life is the server's `default_jwt_svid_ttl` (5 minutes)
  unless the entry set `-jwtSVIDTTL` or `-ttl`.
- `-audience` may be repeated. Each value is one audience element. At least
  one is required. A token with more than one audience validates if the
  requested audience is one of them.
- `-spiffeID` on the fetch, when set, returns only that identity, and only
  if it matched. An identity that did not match is a refusal, not an empty
  success.
- The signing algorithm is `ES256`. A token with a different `alg` is
  rejected, including `none`.
- Validation does not accept a token whose `kid` names a key that is not
  in the bundle. If `kid` is absent, each `jwt-svid` key in the subject's
  trust domain may be tried. This wave has one such key.
- The CLI prints the token. Logs do not.
- X.509 fetch from wave 005 still works and is not replaced by the JWT.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-701**: `FetchJWTSVID` MUST require one or more audiences and MUST return one JWT-SVID per matching entry, or per the requested SPIFFE ID when `-spiffeID` names one that matched.
- **FR-702**: Each token MUST set `sub` to the SPIFFE ID, `aud` to the requested audiences, and `exp` from the entry's JWT TTL. The algorithm MUST be `ES256`. The signature MUST verify against the local `jwt-svid` key.
- **FR-703**: `ValidateJWTSVID` MUST accept a token only when the signature, the SPIFFE ID in `sub`, the audience, and `exp` all hold against the local bundle. Otherwise it MUST reject the token.
- **FR-704**: `api fetch jwt -audience <value>` MUST print the SPIFFE ID and the token for each returned identity and MUST exit 0. `api validate jwt -audience <value> -svid <token>` MUST print the SPIFFE ID on success.
- **FR-705**: `FetchJWTBundles` MUST return the local trust domain's JWT keys only, with use `jwt-svid`, and MUST NOT include an X.509 key or a private key.
- **FR-706**: A caller that omits the security header MUST be refused, as in wave 005. A caller with no matching entry MUST be refused by `FetchJWTSVID` and MUST still receive the local bundle from `FetchJWTBundles`.
- **FR-707**: A token whose trust domain is not the server's MUST be rejected. Foreign bundles are wave 010.
- **FR-708**: Fetching or validating a JWT MUST NOT change the X.509 behavior of waves 005 and 006, and MUST NOT print the token in a log line.

### Key Entities

- **JWT-SVID**: A signed token with `sub`, `aud`, and `exp`, bound to one matching entry.
- **Audience**: The values the caller asked to put in `aud`. Validation succeeds only if the requested audience is among them.
- **JWT bundle**: The `jwt-svid` keys of a trust domain. This wave serves the local domain only.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-701**: A matching caller can fetch a token for `reports` and validate it back to the same SPIFFE ID in two commands.
- **SC-702**: The same token validated for a different audience exits 1.
- **SC-703**: A token signed by a key that is not in the local bundle exits 1 on validate.
- **SC-704**: A fetch with no audience prints no token.

## Assumptions

- The matcher is wave 006. JWT does not grow a new selector.
- One signing key exists until wave 008 adds the overlap. `kid`, when set, is the thumbprint of that key in the bundle.
- `FetchJWTBundles` is allowed without a matching entry because a verifier may hold no identity of its own. `FetchJWTSVID` is not.
- SPIRE's CLI prints the SPIFFE ID and the token. zpire prints those two and does not add a second encoding.
- Expired-token tests use `-jwtSVIDTTL 1` and wait. There is no clock override.
