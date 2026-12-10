# Contract: Federation

Extends the operator socket and the entry command.

## Commands

```text
zpire-server federation create -trustDomain other.test \
    -bundleEndpointURL https://127.0.0.1:8443 \
    -bundleEndpointProfile https_web [-socketPath <path>]

zpire-server federation list [-socketPath <path>]
zpire-server federation show -trustDomain other.test [-socketPath <path>]
zpire-server federation delete -id spiffe://other.test [-socketPath <path>]
zpire-server federation refresh -id spiffe://other.test [-socketPath <path>]
```

`federation update` and `-data` exit 1 and store nothing.

`-bundleEndpointProfile https_spiffe` exits 1. A URL that does not start with `https://` exits 1. A URL with userinfo exits 1.

Create fetches before it prints success. A failed fetch stores nothing.

## Output

`show` and each `list` item:

```text
Trust domain: other.test
Bundle endpoint URL: https://127.0.0.1:8443
Bundle endpoint profile: https_web
Bundle sequence: 1
```

`list` separates items with a blank line. Empty list: empty stdout, exit 0.

## Config

```text
federation {
    federates_with "other.test" {
        bundle_endpoint_url = "https://127.0.0.1:8443"
        bundle_endpoint_profile "https_web" {}
    }
}
```

This is inside the wave 009 `server { federation { } }` block. The server fetches at startup. If the state file already has a dynamic relationship for `other.test`, startup exits 1 and does not overwrite it.

`endpoint_spiffe_id` and `bootstrap_bundle_path` are rejected. They belong to `https_spiffe`.

## Entry

`-federatesWith other.test` is now legal. The domain must already be stored. It may be repeated. The show output gains one line per domain:

```text
Federates with: other.test
```

## Workload API

For a caller with a matching entry that lists `other.test`:

- `FetchX509SVID` field `federated_bundles` includes key `spiffe://other.test`
- `FetchX509Bundles` includes that key and the local key
- `FetchJWTBundles` includes the foreign JWK Set of `jwt-svid` keys only, and the local JWT set

For a caller whose matching entries do not list it, those maps do not include `other.test`.

`ValidateJWTSVID` of a token whose `sub` is in `other.test` succeeds only for a caller that federates with `other.test` and only when the signature, `aud`, and `exp` hold against the stored foreign JWT keys.

An X.509 leaf presented to a test helper, not to a new CLI, verifies only against the stored foreign `x509-svid` anchors and only under the same federates-with rule when the helper is asked to act as that workload. There is no new `api` subcommand for X.509 validation. The X.509 check is the library the agent already uses, called from the test with that workload's allowed bundles.

## Environment

`SSL_CERT_FILE`, when set, is a PEM file of extra roots for this fetch only. When unset, it is not read. No other variable adds a root.
