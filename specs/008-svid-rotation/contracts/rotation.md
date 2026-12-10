# Contract: Rotation

No new command and no new flag.

## When

- Authority overlap begins at `not_before + ca_ttl/2` of the `current` generation, if no successor exists.
- The retiring generation is removed when `now >= not_after` of its certificate.
- The agent sends `renew` at the half-life of its leaf.
- The workload stream writes a new message at the half-life of the issued leaf, and also when the match set changes.

The check interval is at most 1 second.

## Bundle

During overlap, `bundle show` prints two PEM certificates. `bundle show -format spiffe` has `spiffe_sequence` increased by one from the pre-overlap value, two `x509-svid` keys, and two `jwt-svid` keys.

After removal, one certificate and one `jwt-svid` key remain, and the sequence has increased by one again.

A leaf saved before the overlap verifies during the overlap and fails after removal.

A JWT minted before the overlap verifies during the overlap if `exp` has not passed, including against the old key. After that key is removed, validation fails even if `exp` has not passed.

## Stream

The second gRPC message on `/SpiffeWorkloadAPI/FetchX509SVID` is a full `X509SVIDResponse`. The client does not send a second request. `grpc-status` is not written until the client or the agent closes.

## Restart

Killing the server during overlap and starting it on the same `data_dir` does not change the sequence and does not add a third key.
