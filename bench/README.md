# Authority check benchmark

Compares the time to check one self-signed ECDSA P-256 authority and discard
the result. The certificate is issued once, outside the timed loop, from seed
`0x11` for `example.org`, not before `1700000000`, with a 24 hour lifetime.
Every library reads that same `bench/authority.der`. The clock inside the
check is fixed at `1700000001`.

zpire calls `std.crypto.Certificate.verify` on the certificate as its own
issuer. That check accepts the issuer name, the validity window, and the
signature. The other columns are libraries performing those three checks on
the same bytes:

| Library | What is timed |
| --- | --- |
| zpire | `Certificate.verify` of the certificate as its own issuer |
| OpenSSL | `d2i_X509`, issuer and subject name compare, `ASN1_TIME_cmp_time_t`, `X509_verify`, then `X509_free` |
| crypto/x509 | `ParseCertificate`, raw issuer and subject compare, `NotBefore` / `NotAfter`, `CheckSignature` |
| node:crypto | `new X509Certificate`, issuer and subject compare, `validFromDate` / `validToDate`, `verify(publicKey)` |
| cryptography | `load_der_x509_certificate`, issuer and subject compare, `not_valid_before_utc` / `not_valid_after_utc`, `verify_directly_issued_by` |

go-spiffe is not timed. Its X.509-SVID verify takes a leaf whose SPIFFE ID has
a path. This certificate is the authority, `spiffe://example.org`, and has no
path. The `openssl verify` command is a program, so it is not timed. A server
health check is a different operation.

5,000 iterations per sample, 1,000 warmup iterations, five samples. The
printed `ns_per_op` is the median sample. zpire is built `ReleaseFast`. OpenSSL
is `-O3` and frees the parsed certificate on every iteration. zpire's check
does not allocate. The Go numbers include allocation. The JavaScript and
Python numbers include whatever garbage collection ran during the sample.
node:crypto and cryptography verify the signature through OpenSSL. zpire and
crypto/x509 use their own implementations. The timed value is kept, so the
compiler cannot delete the check.

These figures are the cost of one local check. They are not a server round
trip, and they are not a claim about production throughput. The README table
is from one run of this script on darwin arm64, with Zig 0.16.0, Go 1.27.4,
Node 24.19.0, Python 3.15.2, and OpenSSL 4.1.1.

## Run

From the repository root:

```sh
./bench/run.sh
```

The script installs `bench/py/.venv` on first use. That directory is
gitignored, as is `bench/authority.der` and the OpenSSL binary `bench/c/check`.
Zig 0.16.0, Go, Node, Python 3, a C compiler, and OpenSSL headers are required.

`zig build bench` runs only the zpire column. It is always ReleaseFast, so a
debug `-Doptimize` does not change it.
