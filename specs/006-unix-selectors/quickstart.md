# Quickstart: Unix Selectors

## Prerequisites

- Zig 0.16.0. No public network.
- The test prints its own executable path, uid, gid, user name, and group name, and registers those.

## Run

```sh
zig build test
```

## What the tests show

1. Each of `unix:gid`, `unix:user`, `unix:group`, and `unix:path` succeeds alone for the test process and fails for a wrong value.
2. `unix:uid` of the caller plus a wrong path writes nothing. Both corrected, the fetch succeeds.
3. `unix:uid` alone still succeeds from this executable, with no path selector.
4. Two entries with SPIFFE IDs `spiffe://example.org/a` and `spiffe://example.org/b` write `svid.0` for `a` and `svid.1` for `b`, with hints `internal` and `external`.
5. A second entry for the same parent with hint `internal` is rejected.
6. If the platform returns no user name, the test skips the name assertion and still runs the numeric and path assertions. The skip is reported. It is not a pass of the name selector.
