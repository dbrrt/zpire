# Data Model: SVID Rotation

## Generation

- **X.509 certificate and seed**, **JWT seed**, **not-before**, **not-after**.
- **Role**: `current` or `retiring`. At most one of each.
- **Sequence**: integer. Plus one when a successor is added. Plus one when a retiring generation is removed. Never decreases.

`current` is the signer for new leaves and new JWTs. `retiring` still verifies and still appears in the bundle.

## Transitions

1. One generation, `current`, sequence 1. This is wave 001.
2. At half of `ca_ttl`, add a successor as `current` and mark the previous `retiring`. Sequence 2. New leaves chain to the successor.
3. Restart in state 2 loads both. Sequence stays 2.
4. When the retiring certificate's not-after passes, delete that generation's X.509 seed, certificate, and JWT seed. The survivor becomes the only `current`. Sequence 3.

## Bundle view

- PEM `bundle show` prints `current` first during a single-generation period, and prints `retiring` then `current` during overlap, so the original certificate stays first until it disappears.
- SPIFFE JSON lists the same certificates as `x509-svid` keys and both JWT keys as `jwt-svid` keys, in that same order.

## Agent SVID

The agent asks `renew` when half of its leaf life has passed. The SPIFFE ID does not change. `agent list` shows the new expiry.

## Stream update

The second `X509SVIDResponse` includes every entry that matches now, each with a leaf signed by `current`, and the bundle field includes every X.509 authority still in the bundle. An entry that stopped matching is absent from the new message.
