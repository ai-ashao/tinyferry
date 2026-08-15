# TinyFerry protocol v1

TinyFerry v1 deliberately uses a small HTTP protocol so the Android and macOS implementations remain easy to audit.

## Pairing payload

The macOS receiver renders this JSON object as a QR code:

```json
{
  "version": 1,
  "name": "Alice's Mac",
  "host": "192.168.1.20",
  "port": 53317,
  "token": "base64url-random-token"
}
```

The Android sender stores one paired receiver locally. Scanning another valid payload replaces it.

## Health check

```http
GET /v1/status HTTP/1.1
Authorization: Bearer <token>
```

Successful response:

```http
HTTP/1.1 200 OK
Content-Type: application/json

{"name":"Alice's Mac","version":1}
```

## File upload

Files are sent one request at a time, including when Android shares multiple items.

```http
POST /v1/files HTTP/1.1
Authorization: Bearer <token>
Content-Type: application/octet-stream
Content-Length: 12345
X-TinyFerry-Name: screenshot.png
X-TinyFerry-Mime: image/png
```

The filename and MIME type header values are URL encoded. The receiver sanitizes the filename, refuses missing or invalid lengths, and writes through a temporary file before moving the completed upload into the dated inbox folder.

Successful response:

```http
HTTP/1.1 201 Created
Content-Type: application/json

{"ok":true,"name":"screenshot.png"}
```

## Error responses

- `400 Bad Request`: malformed request or invalid metadata
- `401 Unauthorized`: missing or incorrect pairing token
- `404 Not Found`: unsupported endpoint
- `409 Conflict`: the receiver cannot allocate a destination filename
- `413 Content Too Large`: file exceeds the configured limit
- `500 Internal Server Error`: write or receiver failure

## Discovery

The receiver advertises `_tinyferry._tcp` using Bonjour. The QR payload is the authoritative fallback when multicast discovery is unavailable.

