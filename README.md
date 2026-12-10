<h1 align="center">zpire</h1>

<p align="center">
<b>A SPIRE server for one trust domain.</b>
</p>

<p align="center">
  <a href="https://ziglang.org/download/"><img alt="Zig 0.16.0" src="https://img.shields.io/badge/zig-0.16.0-f7a41d.svg" /></a>
</p>

<p align="center">
<a href="https://dbrrt.github.io/zpire/">Docs</a> ·
<a href="#install">Install</a> ·
<a href="#features">Features</a> ·
<a href="#quick-start">Quick start</a> ·
<a href="#usage">Usage</a> ·
<a href="#build-from-source">Build from source</a> ·
<a href="#security">Security</a>
</p>

```sh
cat > server.conf <<'EOF'
server {
    data_dir = ".data/server"
    trust_domain = "example.org"
}
EOF
zpire-server run -config server.conf
```

## Install

Zig 0.16.0.

```bash
zig build
```

The binary is `zig-out/bin/zpire-server`.

## Features

- The first start creates the authority. A later start on the same directory keeps it.
- A second start while that directory is in use exits.
- An unknown command is rejected.

## Docs

[https://dbrrt.github.io/zpire/](https://dbrrt.github.io/zpire/)

## Quick start

With `run` still in the foreground, `healthcheck` prints `Server is healthy.` and `bundle show` prints the authority.

Health

```bash
zpire-server healthcheck
```

Bundle

```bash
zpire-server bundle show
```

## Usage

`zpire-server --version` prints `zpire-server 0.0.0`.

`-socketPath <path>` on `healthcheck` or `bundle show` connects there. The default is `socket_path`.

`bundle show -format pem` prints the authority. `-format spiffe` prints the bundle document.

`data_dir` and `trust_domain` are required. A trust domain is lowercase letters, digits, `.`, `-`, and `_`. A duration is a positive integer with an optional `s`, `m`, or `h`. Any other key is rejected, and no directory is created.

| Name | What it does |
| --- | --- |
| `socket_path` | Where `healthcheck` and `bundle show` connect. Default `/tmp/spire-server/private/api.sock`. |
| `node_socket_path` | Opened with the server. An accepted connection is closed. Default `/tmp/spire-server/private/node.sock`. |
| `ca_ttl` | Authority lifetime. Default `24h`. |
| `ca_key_type` | Accepts `ec-p256`. |
| `default_x509_svid_ttl` | Recorded with the authority. Default `1h`. |
| `default_jwt_svid_ttl` | Recorded with the authority. Default `5m`. |

## Build from source

Clone the repo. Tasks use Zig 0.16.0.

| Task | Description |
| --- | --- |
| `zig build` | Install `zpire-server` under `zig-out/bin` |
| `zig build test` | Run the tests. Each test starts its own server |

## Security

`healthcheck` and `bundle show` answer only for the user that started the server or for root, so run them as that user.
