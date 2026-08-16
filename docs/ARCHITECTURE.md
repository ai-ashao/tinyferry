# TinyFerry 技术架构

TinyFerry 是 Android 与 macOS 之间的本地优先双向文件桥。协议契约见 `protocol.md`。

## 系统组成

| 组件 | 责任 |
|---|---|
| macOS menu bar app | 生成配对信息、监听局域网请求、保存 Android 上传文件、暴露临时 outbox |
| Android app | 扫码保存一个 Mac、接收系统分享/文件选择、上传文件、拉取 Mac outbox |
| HTTP protocol v1 | 状态检查、上传、outbox 列表、下载和确认删除 |
| Bonjour | 广播 `_tinyferry._tcp`；QR 中的 host/port 是发现失败时的权威回退 |

## macOS 分层

- `AppModel` 协调菜单状态、最近传输、配对码、服务器和 outbox。
- `TransferServer` 使用 Network.framework 解析最小 HTTP 协议并执行授权。
- `FileStore` 清理文件名、分配不冲突路径，并将完整上传移入 `Downloads/TinyFerry/YYYY-MM-DD`。
- `OutgoingFileStore` 只保存原文件引用，应用退出即清空；Android 确认保存后移除条目。
- `PairingTokenStore` 将随机 token 保存在 Keychain，`QRCodeRenderer` 生成配对二维码。

## Android 分层

- `MainActivity` 处理扫码、文件选择、`SEND`/`SEND_MULTIPLE` 和传输 UI 状态。
- `PairingStore` 在本机保存一个已配对 Mac；新配对覆盖旧值。
- `FileSender` 读取 Content URI，检查接收端并逐文件上传。
- `MacReceiver` 列出 outbox，流式保存到对应 MediaStore/公共目录，完成后发送确认。

## 传输与一致性

所有请求使用同一个 bearer token。上传先写临时文件，只有收齐声明长度后才移动到收件目录。Mac → Android 下载只有在 Android 完整保存后才确认；若保存成功但确认中断，重试可能产生重复文件，Mac 原文件永不删除。

## 安全边界

- 无账号、云中继或遥测，文件只在局域网传输。
- v1 未提供端到端加密，只应在可信网络使用。
- 文件名必须清理，长度必须校验，临时文件在失败时清理。
- outbox 是临时引用队列，不复制、修改或删除用户原文件。
