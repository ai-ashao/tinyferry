# TinyFerry

TinyFerry is a small, local-first bridge for moving screenshots, photos, videos, and files between Android and macOS. Share a file from Android to the Mac, or queue files on the Mac and receive them while TinyFerry is open on Android.

[简体中文](README.zh-CN.md)

> [!IMPORTANT]
> TinyFerry is under active development. The protocol and app packaging may change before the first stable release.

## Why TinyFerry?

- Send from Android's system share sheet or file picker.
- Queue files from the lightweight macOS menu bar app, then receive them on Android.
- Keep transfers on your local network—no account and no cloud relay.
- Pair once with a QR code, then transfer in either direction without pairing again.
- Find recent files quickly and drag them into Codex or another app.

## How it works

- **Android → Mac:** share or select files in Android. They are saved under `Downloads/TinyFerry/YYYY-MM-DD` on the Mac.
- **Mac → Android:** choose or drag files into TinyFerry's menu, open TinyFerry on Android, and tap **Receive Mac files**. Images go to `Pictures/TinyFerry`, videos to `Movies/TinyFerry`, audio to `Music/TinyFerry`, and other files to `Downloads/TinyFerry`.

The Mac outbox is intentionally temporary: it keeps references to the original files in memory, clears when the Mac app exits, and removes an item after Android confirms it was saved.

Current implementation status is tracked in [docs/FEATURE_STATUS.md](docs/FEATURE_STATUS.md), system boundaries in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), and the wire contract in [docs/protocol.md](docs/protocol.md).

## Repository layout

```text
android/   Android sender and foreground receiver
macos/     macOS menu bar receiver and outbox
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
