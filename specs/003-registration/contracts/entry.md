# Contract: entry

Extends the wave 001 operator socket. Peer check unchanged.

## Commands

```text
zpire-server entry create -parentID <spiffe-id> -spiffeID <spiffe-id> \
    -selector <selector> [-selector <selector> ...] \
    [-ttl <seconds>] [-x509SVIDTTL <seconds>] [-jwtSVIDTTL <seconds>] \
    [-hint <text>] [-socketPath <path>]

zpire-server entry show [-socketPath <path>]

zpire-server entry delete -entryID <uuid> [-socketPath <path>]
```

Rejected flags, exit 1, nothing stored: `-admin`, `-dns`, `-federatesWith`, `-storeSVID`, `-node`, `-downstream`, `-data`, and any flag not listed.

`entry update` is an unknown subcommand and exits 1.

## Create output

One field per line, label and value separated by a colon:

```text
Entry ID: <uuid>
SPIFFE ID: spiffe://example.org/myservice
Parent ID: spiffe://example.org/spire/agent/join_token/<token>
TTL: 3600
JWT-SVID TTL: 300
Selector: unix:uid:501
Hint: internal
```

`JWT-SVID TTL` is printed only when it differs from `TTL`. `Hint` is printed only when set. One `Selector` line per selector, in the order given.

## Show output

The same block per entry, create order, with a blank line between blocks. No entries: empty stdout, exit 0.

## Delete

Exit 0 and no entry block on success. Exit 1 if the ID is absent.

## Operator frame

```json
{"cmd":"entry-create","parent_id":"...","spiffe_id":"...","selectors":["unix:uid:501"],"x509_ttl":3600,"jwt_ttl":300,"hint":"internal"}
{"cmd":"entry-show"}
{"cmd":"entry-delete","entry_id":"<uuid>"}
```

`hint` is omitted when empty.

Create response includes the stored entry. Show response is `{"ok":true,"entries":[...]}`. Delete response is `{"ok":true}`.

## SPIFFE ID failures

Exit 1 and store nothing when the ID:

- is not `spiffe://`
- has a userinfo, a port, a query, or a fragment
- has a host that is empty, not lowercase, longer than 255 bytes, or outside `[a-z0-9._-]`
- has a trailing slash, an empty segment, `.`, `..`, `%`, or a segment outside `[A-Za-z0-9._-]`
- has a different host from the server
- has no path
- is longer than 2048 bytes
