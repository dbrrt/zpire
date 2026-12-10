# Research: Workload X.509

## Decision: Prior-knowledge HTTP/2 on the Unix socket

**Rationale**: The SPIFFE Workload API is gRPC. gRPC on a Unix socket is HTTP/2 with prior knowledge: the client sends the connection preface and SETTINGS, then HEADERS and DATA. There is no TLS and no `h2c` upgrade. Zig 0.16 does not provide this. The agent implements the preface, SETTINGS, PING, HEADERS (HPACK static table plus literal headers, no Huffman required), DATA, and trailers. One stream at a time per connection is enough for the CLI and for the tests. Flow control windows are updated and not otherwise tuned.

**Alternatives considered**: A C gRPC library is forbidden. A JSON Workload API would not be the SPIFFE API, so a go-spiffe client could not connect. Requiring HTTP/2 multiplexing of many streams is real gRPC and is not needed for these tests.

## Decision: Hand-written protobuf for the messages this wave returns

**Rationale**: The X.509 messages are a fixed proto3 schema: `FetchX509SVID`, `FetchX509Bundles`, and the WIT methods, which return unimplemented without a body. Encoding is the proto3 wire format for the fields in the contract. The agent does not link a code generator and does not vendor `workloadapi.proto`. Unknown fields in a request are skipped. The request body of `FetchX509SVID` is empty.

**Alternatives considered**: Generating C from protoc would be a C dependency at build time. Implementing every SPIFFE message, including WIT, is unnecessary when unimplemented is the specified status.

## Decision: Security header is an HTTP/2 header

**Rationale**: The Workload API requires metadata `workload.spiffe.io` = `true` on every call. In gRPC that metadata is an HTTP/2 header. The agent refuses the stream with gRPC status 7 (`PERMISSION_DENIED`) when the header is missing or has another value. The CLI always sends it.

**Alternatives considered**: Treating the header as optional would accept a client the spec tells servers to reject.

## Decision: Peer uid, and the server signs the leaf

**Rationale**: On Linux, `getsockopt(SO_PEERCRED)` yields uid, gid, and pid. On macOS, `getsockopt(LOCAL_PEERCRED)` yields the `xucred` uid and gid, and `LOCAL_PEERPID` yields the pid used for `proc_pidpath`. The two branches are `comptime` on the OS tag. `getpwuid` is only the name lookup in wave 006. The agent generates the P-256 key, sends `sign` on the node socket with the public key and the SPIFFE ID, and the server checks that this agent is attested and that the SPIFFE ID is an entry this wave would match. The server returns the leaf. The seed never crosses the node socket.

**Alternatives considered**: Letting the workload choose its SPIFFE ID in the protobuf would break Principle II. Signing inside the agent would require the agent to hold the authority key, which it does not.

## Decision: First stream message only

**Rationale**: The spec says this wave's CLI reads the first `X509SVIDResponse` and stops. The handler can close the stream after that message. Wave 008 keeps the stream open and writes a second message. Closing early still satisfies "the first response is sent immediately."

**Alternatives considered**: Holding every stream open now would implement half of rotation without its spec.
