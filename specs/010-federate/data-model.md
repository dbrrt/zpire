# Data Model: Federate

## Relationship

- **Trust domain**: host rules from wave 001. Not this server's own trust domain.
- **URL**: `https`, no userinfo. Host must match the serving certificate.
- **Profile**: `https_web` only.
- **Bundle**: the last accepted SPIFFE document.
- **Sequence**: the `spiffe_sequence` of that document. Missing sequence on a fetched document is treated as 0 and is accepted only when nothing is stored.
- **Source**: `config` or `dynamic`.

A domain cannot have both sources. Create against an existing domain fails. Delete removes the record and the bundle.

## Entry field

- **Federates with**: a list of trust-domain hosts. Each must have a stored relationship at create time. The flag may be repeated.

Wave 003's other rejected flags stay rejected.

## Workload view

For a matching entry, the foreign X.509 anchors and the foreign JWT keys are included for each named domain. For a non-matching caller, foreign bundles are omitted. The local domain remains.

Deleting a relationship removes those keys from the next stream message.

## Issuance

`sign` and `mint-jwt` still require a SPIFFE ID in the server's own trust domain. A foreign ID is refused. Federation does not create a local entry in the foreign domain.

## Fetch result

- Higher sequence, certificate checks passed: replace bundle and sequence.
- Equal sequence, same keys: success, no write.
- Equal sequence, different keys: error, no write.
- Lower sequence: error, no write.
- TLS or HTTP failure: error, no write. Create does not leave a relationship behind. Refresh leaves the previous relationship in place.
