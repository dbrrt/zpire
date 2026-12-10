# Quickstart: Workload JWT

## Prerequisites

- Zig 0.16.0. No public network.
- A matching `unix:uid` entry, as in wave 005.

## Run

```sh
zig build test
```

## What the tests show

1. `api fetch jwt -audience reports` prints the SPIFFE ID and a token. The token's `sub`, `aud`, and `exp` match the entry. `alg` is `ES256`.
2. `api validate jwt -audience reports -svid` prints the same SPIFFE ID. `-audience other` exits 1.
3. A token with `alg` `none`, a flipped signature byte, or a foreign `sub` exits 1 on validate.
4. `-jwtSVIDTTL 1`: validate succeeds, sleep two seconds, validate exits 1.
5. No `-audience` prints no token.
6. `FetchJWTBundles` contains a `jwt-svid` key and no `x509-svid` key. The token verifies against that set.
7. `api fetch x509 -write` still writes a leaf. This wave does not replace it.
