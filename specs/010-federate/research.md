# Research: Federate

## Decision: `std.crypto.tls.Client` plus `SSL_CERT_FILE`

**Rationale**: Wave 009 is the server. This wave is the client. The standard library already verifies a TLS 1.3 server against a `Certificate.Bundle`. The constitution says `https_web` uses the system store, and also trusts `SSL_CERT_FILE` when it is set. The fetch loads the system bundle, then appends PEM certificates from that file if the variable is set. Unset, the file is not opened. The test sets the variable to a root it created. It does not modify the macOS keychain.

**Alternatives considered**: A `-caFile` flag on `federation create` is not a SPIRE flag. Skipping verification would break Principle V. Installing a test root into the system store needs privileges the test does not have.

## Decision: Sequence rules before replace

**Rationale**: The SPIFFE bundle is a document with `spiffe_sequence`. The fetch stores the document only when the sequence is strictly greater than the stored one, or when nothing is stored yet. A lower sequence returns an error and leaves the stored document. An equal sequence whose key set differs returns an error. An equal sequence with the same keys is success and does not rewrite. The compare is on the parsed key material, not on JSON whitespace.

**Alternatives considered**: Always replacing would let a rollback of the foreign server become trusted. Accepting a lower sequence when the keys happen to verify would still be a downgrade.

## Decision: Workload bundles follow the entry

**Rationale**: SPIRE sends federated bundles to workloads whose entries list that trust domain. `FetchX509SVID.federated_bundles`, `FetchX509Bundles`, and `FetchJWTBundles` include `other.test` only when a matching entry lists it. The local domain is always included. `ValidateJWTSVID` of a foreign token succeeds only if that caller's matching entries include the token's trust domain and the fetched JWT key verifies. A caller with no entry still gets the local JWT bundle and not the foreign one.

**Alternatives considered**: Giving every workload every fetched bundle would trust the foreign domain for workloads the operator did not name.

## Decision: Config and dynamic records do not override

**Rationale**: SPIRE's static block overrides the dynamic one. That surprise is a poor fit for Principle IV's "do not give a key a different meaning," and it hides which relationship is live. zpire stores both kinds in one list and refuses startup when the same trust domain appears in the config and in the state file. The operator deletes one. The spec states this difference.

**Alternatives considered**: Matching SPIRE's override would make `federation show` disagree with the file the operator thinks is authoritative, depending on start order.
