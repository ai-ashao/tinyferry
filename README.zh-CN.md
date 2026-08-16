# TinyFerry

TinyFerry 是一个轻量、局域网优先的 Android 与 macOS 双向文件传输工具。你可以从 Android 分享文件到 Mac，也可以在 Mac 上把文件加入待发送列表，再用前台打开的 Android 应用接收。

[English](README.md)

> [!IMPORTANT]
> TinyFerry 正在开发中。首个稳定版本发布前，协议和应用打包方式仍可能变化。

## 为什么做 TinyFerry？

- 从 Android 系统分享菜单或文件选择器发送。
- 在轻量的 macOS 菜单栏应用中加入文件，再由 Android 主动接收。
- 文件只走局域网，无账号、无云端中转。
- 首次扫码配对，之后双向传输都不需要重新配对。
- 在 Mac 上快速找到最近文件，并拖入 Codex 或其他应用。

## 使用方式

- **Android → Mac：**在 Android 中分享或选择文件，文件会保存到 Mac 的 `下载/TinyFerry/YYYY-MM-DD`。
- **Mac → Android：**在 TinyFerry 菜单中选择或拖入文件，前台打开 Android 端并点击“接收 Mac 文件”。图片保存到 `Pictures/TinyFerry`，视频保存到 `Movies/TinyFerry`，音频保存到 `Music/TinyFerry`，其他文件保存到 `Downloads/TinyFerry`。

Mac 待发送列表是临时队列：只在内存中引用原文件，退出 Mac 应用后会清空；Android 保存成功并确认后，对应项目会自动移除。

当前实现状态见 [docs/FEATURE_STATUS.md](docs/FEATURE_STATUS.md)，系统边界见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)，传输契约见 [docs/protocol.md](docs/protocol.md)。

## 仓库结构

```text
android/   Android 发送端与前台接收端
macos/     macOS 菜单栏接收端与待发送队列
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
