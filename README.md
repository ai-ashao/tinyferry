# TinyFerry

TinyFerry is a small, local-first bridge for sending screenshots, photos, videos, and files from Android to macOS. Share a file on Android, choose TinyFerry, and it arrives in a dated folder on your Mac.

[简体中文](README.zh-CN.md)

> [!IMPORTANT]
> TinyFerry is under active development. The protocol and app packaging may change before the first stable release.

## Why TinyFerry?

- Send directly from Android's system share sheet.
- Receive from a lightweight macOS menu bar app.
- Keep transfers on your local network—no account and no cloud relay.
- Pair once with a QR code, then send to the trusted Mac in one tap.
- Find recent files quickly and drag them into Codex or another app.

## Repository layout

```text
android/   Android sender
macos/     macOS menu bar receiver
docs/      protocol and architecture notes
```

## Development

### macOS

Requirements: macOS 14+, Xcode 16+, and XcodeGen.

```bash
xcodegen generate
xcodebuild -project TinyFerry.xcodeproj -scheme TinyFerry -configuration Debug build
```

### Android

Requirements: JDK 17+, Android SDK 35, and Android Build Tools 35.

```bash
cd android
./gradlew assembleDebug
```

## Security model

The Mac generates a random pairing token and displays it inside a QR code. Android stores the paired Mac address and token locally. Every transfer must present that token. Traffic stays on the LAN, but the current development protocol is not end-to-end encrypted; only use TinyFerry on a network you trust.

See [docs/protocol.md](docs/protocol.md) and [SECURITY.md](SECURITY.md) for details.

## Contributing

Issues and pull requests are welcome. Please read [CONTRIBUTING.md](CONTRIBUTING.md) first.

## License

MIT © TinyFerry contributors

