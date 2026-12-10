# Quickstart: Registration Entries

## Prerequisites

- Zig 0.16.0. No public network. Tests start their own server.

## Run

```sh
zig build test
```

## What the tests show

1. Create with a parent, a SPIFFE ID, and `unix:uid:501` prints an entry ID and `TTL: 3600`. Show returns the same ID. A restart keeps it.
2. A trailing slash, a foreign trust domain, an uppercase host, and `unix:docker:x` store nothing.
3. Two entries, delete one, show prints the other. Delete of a missing ID exits 1.
4. `-federatesWith other.test` and `-admin` exit 1.
5. `-hint` longer than 1024 bytes exits 1. A short hint is shown and survives restart.
6. The bundle sequence is unchanged.
