# TinyFerry

TinyFerry 是一个轻量、局域网优先的 Android 到 macOS 文件投递工具。在 Android 中分享截图、照片、视频或普通文件，选择 TinyFerry，文件便会进入 Mac 上按日期整理的文件夹。

[English](README.md)

> [!IMPORTANT]
> TinyFerry 正在开发中。首个稳定版本发布前，协议和应用打包方式仍可能变化。

## 为什么做 TinyFerry？

- 从 Android 系统分享菜单直接发送。
- 通过轻量的 macOS 菜单栏应用接收。
- 文件只走局域网，无账号、无云端中转。
- 首次扫码配对，之后一键发送到可信 Mac。
- 在 Mac 上快速找到最近文件，并拖入 Codex 或其他应用。

## 仓库结构

```text
android/   Android 发送端
macos/     macOS 菜单栏接收端
docs/      协议与架构说明
```

## 开发

### macOS

需要 macOS 14+、Xcode 16+ 和 XcodeGen。

```bash
xcodegen generate
xcodebuild -project TinyFerry.xcodeproj -scheme TinyFerry -configuration Debug build
```

### Android

需要 JDK 17+、Android SDK 35 和 Android Build Tools 35。

```bash
cd android
./gradlew assembleDebug
```

## 安全模型

Mac 会生成随机配对令牌并显示为二维码。Android 在本地保存 Mac 地址和令牌，每次传输都必须携带该令牌。流量只在局域网内传输，但当前开发版协议尚未提供端到端加密，因此请仅在可信网络中使用。

详细信息参见 [docs/protocol.md](docs/protocol.md) 和 [SECURITY.md](SECURITY.md)。

## 参与贡献

欢迎提交 Issue 和 Pull Request。请先阅读 [CONTRIBUTING.md](CONTRIBUTING.md)。

## 许可证

MIT © TinyFerry contributors

