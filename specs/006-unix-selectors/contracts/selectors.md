# Contract: Unix selectors

No new CLI. `api fetch x509 -write` gains these results.

## Create

`unix:path` must begin with `/`. Otherwise `entry create` exits 1 and stores nothing.

A non-empty `-hint` that equals a stored hint of the same parent exits 1 and stores nothing.

## Fetch

Given peer facts from the workload contract's socket:

- Every selector on the entry is evaluated.
- All must match.
- Two matches write `svid.0.*` and `svid.1.*` in SPIFFE ID order, then entry ID order.
- The hint, when set, is field 5 of that `X509SVID`.

A caller that matches nothing still gets gRPC status 7 and no files.

## What is not a selector

`unix:supplementary_gid`, `unix:uid` with a range, and any other type. They remain create-time errors from wave 003.
