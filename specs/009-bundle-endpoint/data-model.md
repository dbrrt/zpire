# Data Model: Bundle Endpoint

## Endpoint config

- **Address**: required. Tests use `127.0.0.1`.
- **Port**: required. The test binds port 0 only inside the test harness by writing the chosen port into the config before `run`. The server itself does not invent a port.
- **Refresh hint**: duration, default 5 minutes. Stored as seconds in `spiffe_refresh_hint`.
- **Profile**: `https_web` only.
- **Cert file** and **key file**: PEM paths. The certificate's SAN must include the address (IP SAN if the address is an IP, DNS SAN otherwise).

Absent block: no listener. The rest of the server is wave 008.

## Served document

The SPIFFE bundle at the current sequence, including every generation wave 008 still publishes, plus `spiffe_refresh_hint`. No private key. No `x5c` for a `jwt-svid` key.

## Rejected at startup

- `acme` present
- profile `https_spiffe`
- certificate does not parse, or does not name the bind address
- key does not match the certificate
- unknown key in the block
- address or port missing

The data directory from a previous successful start is left as it was. The endpoint port is not opened.

## Concurrency

A fetch during an overlap returns the overlap document. A fetch does not itself bump the sequence.
