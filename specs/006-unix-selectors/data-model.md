# Data Model: Unix Selectors

## Peer facts

- **Uid**: integer from the kernel.
- **Gid**: primary gid from the kernel.
- **User**: name from the account database, or absent.
- **Group**: name for the primary gid, or absent.
- **Path**: absolute executable path, or absent if the kernel cannot answer. Absent does not match `unix:path`.

## Selector truth

| Selector | True when |
|----------|-----------|
| `unix:uid:N` | peer uid equals N |
| `unix:gid:N` | peer gid equals N |
| `unix:user:NAME` | peer user is present and equal to NAME |
| `unix:group:NAME` | peer group is present and equal to NAME |
| `unix:path:PATH` | peer path is present and equal to PATH |

Comparison is byte-for-byte. No case folding. No symlink resolution beyond what the kernel's executable-path call already did.

## Match

Parent is this agent, and every selector row is true. Entries that match are sorted by SPIFFE ID, then entry ID, as in wave 005.

## Hint

On create, if `hint` is non-empty and another stored entry with the same parent has that hint, the create fails and the new entry is not stored. Different parents may repeat a hint.

## Unchanged

The leaf profile, the file names, the security header, and the server `sign` check. The server still does not see the peer path. The agent only asks `sign` for an entry that matched.
