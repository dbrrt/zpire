# Contract: agent attestation

Server operator commands extend the wave 001 frame format. The node socket uses the same length-prefixed JSON, on `node_socket_path`, with the same uid check.

## Agent config

```text
agent {
    data_dir = ".data/agent"
    trust_domain = "example.org"
    server_socket_path = "/tmp/spire-server/private/node.sock"
    trust_bundle_path = "./bootstrap.pem"
    socket_path = "/tmp/spire-agent/public/api.sock"
}
```

Required: `data_dir`, `trust_domain`, `server_socket_path`, `trust_bundle_path`.

Default `socket_path`: `/tmp/spire-agent/public/api.sock`. The directory is created mode 0755 so that wave 005 can expose the socket. This wave does not listen for Workload API calls. If something connects, the agent accepts and closes.

Rejected keys, exit 1, token not sent: `server_address`, `server_port`, `insecure_bootstrap`, `plugins`, and any key not listed.

## Commands

```text
zpire-agent run -config <file> [-joinToken <token>]
zpire-agent healthcheck [-socketPath <path>]
zpire-agent --version
zpire-server agent list [-socketPath <path>]
```

`agent ban` and `agent evict` exit 1.

`healthcheck` prints `Agent is healthy.` when the agent process holds an SVID and its `socket_path` accepts a connection. Otherwise exit 1.

`--version` prints `zpire-agent 0.0.0`.

## Node frames

1. Agent → server: `{"cmd":"hello","nonce":"<base64 of 32 bytes>"}`
2. Server → agent: `{"ok":true,"signature":"<base64>","chain":["<base64 DER>", ...]}`  
   The signature is ECDSA P-256 SHA-256 over the raw nonce, using the current authority key. `chain[0]` is that authority certificate.
3. Agent verifies `chain[0]` against `trust_bundle_path` and verifies the signature. On failure it closes without step 4.
4. First attest: `{"cmd":"join","token":"<uuid>","public_key":"<base64 SPKI>"}`  
   Reconnect: `{"cmd":"renew","spiffe_id":"spiffe://...","public_key":"<base64 SPKI>"}`
5. Server → agent: `{"ok":true,"spiffe_id":"...","leaf":"<base64 DER>","chain":["<leaf>","<root>"]}`  
   or `{"ok":false,"error":"<text>"}`.

The agent writes the leaf and keeps the seed it generated. It does not log the token.

## agent list

One block per agent, create order:

```text
SPIFFE ID: spiffe://example.org/spire/agent/join_token/<uuid>
Attestation type: join_token
Expiration time: <unix seconds>
Alias: spiffe://example.org/myagent
```

`Alias` is omitted when there is none. No agents: empty stdout, exit 0.

The operator frame is `{"cmd":"agent-list"}` and the response is `{"ok":true,"agents":[...]}`.

## Refusals that do not consume the token

- Bootstrap file is not PEM and not a SPIFFE bundle.
- Signature or chain check fails.
- Trust domain mismatch, checked before the token is sent.
- Unknown config key.

## Refusals that do not create an agent

- Token hash is unknown, consumed, or expired. Consumed and expired are errors. Unknown is an error. None of these insert an agent record. Expired does not flip a different token to consumed.
