# Contract: Bundle endpoint

## Config

```text
server {
    data_dir = ".data/server"
    trust_domain = "example.org"
    federation {
        bundle_endpoint {
            address = "127.0.0.1"
            port = 8443
            refresh_hint = "5m"
            profile "https_web" {
                serving_cert_file {
                    cert_file_path = "endpoint.pem"
                    key_file_path = "endpoint.key"
                }
            }
        }
    }
}
```

`refresh_hint` may be omitted. `acme` inside the profile is a startup error. A second profile is a startup error.

## TLS

- Version: TLS 1.3 only.
- Cipher suite: `TLS_AES_128_GCM_SHA256`.
- Key exchange: X25519.
- Certificate: the serving file. `CertificateVerify` uses that key.
- A ClientHello that does not offer this suite does not receive the bundle.

Cleartext bytes on the port do not produce an HTTP response.

## HTTP

Request: `GET <any path> HTTP/1.1` inside the TLS application data. The host is ignored for routing.

Response:

```text
HTTP/1.1 200 OK
Content-Type: application/json

<bundle document>
```

Any other method:

```text
HTTP/1.1 405 Method Not Allowed
Content-Length: 0
```

The JSON is the wave 001 bundle document, at the current sequence, with both generations when wave 008 says they are both current, and with:

```json
"spiffe_refresh_hint": 300
```

The default 300 is 5 minutes.

## Not on this port

`entry show`, `token generate`, and any operator frame. A client that sends them either fails the handshake (if it was not TLS) or receives the bundle or a 405, and the server does not change entries or tokens.
