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

The Android app stores one paired Mac locally. Scanning another valid payload replaces it. The same bearer token authorizes transfers in both directions.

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

## Mac outbox

Files selected or dropped on the Mac are exposed through an in-memory outbox. The outbox keeps references to the original files; it does not copy them, and it is cleared when the Mac app exits.

### List pending files

```http
GET /v1/outbox HTTP/1.1
Authorization: Bearer <token>
```

Successful response:

```json
[
  {
    "id": "021edb24-77b6-40d7-844d-9069e046a7e5",
    "name": "photo.png",
    "size": 12345,
    "mimeType": "image/png"
  }
]
```

### Download a pending file

```http
GET /v1/outbox/021edb24-77b6-40d7-844d-9069e046a7e5 HTTP/1.1
Authorization: Bearer <token>
```

The Mac responds with the file MIME type, exact `Content-Length`, and raw bytes. Android saves the complete response to the appropriate public media or download collection. If the referenced source file is changed before download starts, the Mac refreshes its advertised size.

### Confirm a saved file

Android confirms only after the complete file has been saved successfully:

```http
DELETE /v1/outbox/021edb24-77b6-40d7-844d-9069e046a7e5 HTTP/1.1
Authorization: Bearer <token>
```

The Mac then removes the item from the outbox. If confirmation is interrupted after Android has saved the file, a later retry can produce a duplicate; the original file on the Mac is never deleted.

## Error responses

- `400 Bad Request`: malformed request or invalid metadata
- `401 Unauthorized`: missing or incorrect pairing token
- `404 Not Found`: unsupported endpoint or missing outbox item
- `409 Conflict`: the receiver cannot allocate a destination filename
- `413 Content Too Large`: file exceeds the configured limit
- `500 Internal Server Error`: write or receiver failure

## Discovery

The receiver advertises `_tinyferry._tcp` using Bonjour. The QR payload is the authoritative fallback when multicast discovery is unavailable.
