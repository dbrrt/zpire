# Data Model: Registration Entries

## Entry

- **ID**: lowercase UUID, assigned at create, never reused.
- **SPIFFE ID**: valid, same trust domain as the server, non-root path, at most 2048 bytes.
- **Parent ID**: same checks. A pathless ID is rejected for both fields.
- **Selectors**: one or more of:
  - `unix:uid:<decimal>`
  - `unix:gid:<decimal>`
  - `unix:user:<name>`
  - `unix:group:<name>`
  - `unix:path:<absolute path>`
- **X.509 TTL**: seconds, positive. Default `default_x509_svid_ttl`.
- **JWT TTL**: seconds, positive. Default `default_jwt_svid_ttl` when `-ttl` is omitted; otherwise the `-ttl` value unless `-jwtSVIDTTL` is set.
- **Hint**: optional, at most 1024 bytes. Omitted from output when empty.
- **Federates with**: not a field yet. The flag is rejected.

Two entries may share a SPIFFE ID. They must not share an entry ID.

## Validation

- At least one `-selector`.
- A relative `unix:path` is rejected.
- Delete of an unknown ID changes nothing and returns an error.
- Show with an empty list returns success and an empty entry array.

## State transitions

1. **Stored**: create appends.
2. **Removed**: delete drops that ID. Other entries stay.
3. Restart preserves IDs, order, selectors, TTLs, and hints.

Create, show, and delete do not modify token records, the authority, or `spiffe_sequence`.

## Output order

`entry show` prints entries in create order. Wave 006's SVID order is a different sort and does not reorder this list.
