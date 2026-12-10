# Data Model: Join Token

## Token record

- **Hash**: SHA-256 of the lowercase UUID text, including hyphens.
- **Expiry**: Unix seconds. `issued_at + ttl`. Default ttl 600. Must be a positive integer.
- **Alias**: optional SPIFFE ID. Same trust domain as the server. Non-root path. Valid under the SPIFFE ID path rules. At most 2048 bytes for the whole ID.
- **Consumed**: false on create. Wave 004 sets it true. This wave never sets it true.
- **Created at**: Unix seconds, for the expiry test and for logs that must not include the token.

The raw UUID is not a field.

## Validation

- A second `token generate` appends another record. Hashes differ.
- Restart loads every record whose consumed flag is false. Expired records may be dropped on load. Dropping them must not require the raw token.
- The bundle sequence, the authority, and the JWT key are not fields this wave writes.

## State transitions

1. **Issued**: hash stored, consumed false, expiry in the future.
2. **Expired**: `now >= expiry`. Wave 004 refuses it. This wave does not present it.
3. **Consumed**: set only by wave 004 after a successful attest. A consumed token is refused on a second presentation.

## What is not stored

The UUID text, the UUID bytes, and any command history that would reprint the token.
