# Research: Unix Selectors

## Decision: One peer record, then a conjunction

**Rationale**: Read uid, gid, and path once per connection. Resolve `getpwuid` and `getgrgid` once. An entry matches when every selector is true of that record and the parent is this agent. Missing name: the name selectors are false, the numeric selectors still work. This is SPIRE's "all selectors must match" rule for the Unix attestor.

**Alternatives considered**: OR-ing selectors would issue an identity when only the wide selector matched. Re-reading the path after the process execs is the kernel's job at accept time; the peer is fixed for the connection.

## Decision: Executable path, not argv

**Rationale**: `unix:path` is the binary the kernel is running. On Linux that is `readlink("/proc/<pid>/exe")`. On macOS that is `proc_pidpath`. argv[0] is not consulted. A relative selector is rejected at `entry create` so the operator finds out before a fetch.

**Alternatives considered**: Comparing argv[0] would let the workload name its own path and would break Principle II.

## Decision: Primary group only

**Rationale**: The spec says supplementary groups are not selectors. `unix:group` and `unix:gid` use the socket peer's gid. SPIRE can also emit `unix:supplementary_gid`. zpire does not, and `entry create` already rejects unknown types, so that string cannot be stored.

**Alternatives considered**: Adding supplementary groups in this wave would widen the spec after it was written.

## Decision: Hint uniqueness is per parent, at create

**Rationale**: The Workload API says hints in one response are unique. Two entries with different parents are never in the same response. The check loads entries with the same parent and refuses a repeated non-empty hint. Empty hints are not compared.

**Alternatives considered**: Unique across the whole server would reject a hint SPIRE would accept on a different agent.
