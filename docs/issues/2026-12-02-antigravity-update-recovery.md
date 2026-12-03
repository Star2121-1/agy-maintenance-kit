# Antigravity 更新后综合故障恢复

- 日期：2026-12-02
- 状态：已完成并验证
- 关键词：Antigravity、2.37.0、汉化、登录、API、User location、SNI、Steam++、hosts
- 完整过程：[WORKLOG](../WORKLOG.md)

## 现象

Antigravity 更新后出现多个问题：

1. 界面回到英文
2. 登录无法完成，日志出现授权/网络错误
3. API 返回地区限制：

```text
HTTP 400: User location is not supported for the API use.
Detected location: CN.
```

4. 登录后模型不可用或界面异常
5. Antigravity 的 SNI 中转与 Steam++ 的 443 监听冲突
6. Steam++ 写 hosts 时覆盖 Antigravity 段

## 影响范围

- Antigravity 客户端主流程
- 语言包和登录状态
- Google API 访问
- Steam++ 共存
- hosts 稳定性

## 根因

| 问题 | 根因 |
|---|---|
| 界面英文 | usage-monitor 更新后 Host I18n 语言包或状态丢失 |
| 登录失败 | `language_server.exe` 被更新覆盖，旧二进制补丁失效 |
| API 地区限制 | 直连 Google API 被识别为 CN，需要 SNI 中转 |
| 443 冲突 | Steam++ 监听 `0.0.0.0:443`，与 SNI 的 `127.0.0.2:443` 冲突 |
| hosts 丢失 | Steam++ 会重写 hosts，可能覆盖 Antigravity 段 |

## 修复阶段

### 1. 恢复语言包

- 确认 Host I18n 扩展已安装
- 恢复 `zh-CN` 语言包
- 写入 `state.json`：

```json
{"schemaVersion":1,"locale":"zh-CN","depth":"deep","updatedAtMs":0}
```

语言包校验：

```text
sha256 eafe85eb13e5d22fc07c0b2682187e4268af2f360492b905c16a230f52990a1d
bytes 605784
```

### 2. 恢复登录补丁

- 退出 Antigravity
- 备份原始 `language_server.exe`
- 使用签名扫描，不写死固定偏移
- 只修改唯一匹配
- 修改后再次扫描，确认原始签名消失

2.37.0 使用过的签名：

```text
80 78 08 00 74 ? 48 8b ? 24 ? 48 89 ? 60
```

2.37.0 的偏移曾为：

```text
0x324f4aa
```

偏移会随版本变化，不能作为长期依据。

### 3. 建立 SNI 中转

- 启动 `sni-proxy.js`
- 监听 `127.0.0.2:443`
- 解析 TLS ClientHello 的 SNI
- 通过 SOCKS5 `127.0.0.1:17897` 连接目标
- hosts 把 Google API 域名指向 `127.0.0.2`

验证：

```powershell
curl.exe -s -o NUL -w "%{http_code}`n" --max-time 20 `
  -X POST -H "Content-Type: application/json" -d "{}" `
  https://daily-cloudcode-pa.googleapis.com/v1internal:loadCodeAssist
```

`401` 表示 TLS 链路已通，只是没有凭证。

### 4. Steam++ 共存

- 把 Steam++ 监听地址改为 `127.0.0.1`
- Antigravity SNI 使用 `127.0.0.2`
- 如果 Steam++ 回退到 444，启动 443 → 444 桥接

详见：

- [Steam++ 443 → 444 桥接](2026-12-02-steampp-443-bridge.md)

### 5. hosts guard

- `hosts-guard.ps1` 每 5 秒检查
- Antigravity 运行时缺失段落自动补回
- 客户端退出约 30 秒后自动清理
- 与 Steam++ 的 hosts 段分开，不互相覆盖

详见：

- [Troubleshooting](../TROUBLESHOOTING.md)

## 验证

- 界面为中文
- 登录可完成
- API 不再返回 `User location is not supported`
- `127.0.0.1:443` 和 `127.0.0.2:443` 可同时监听
- GitHub 经 Steam++ 返回 `200`
- hosts 段在 Steam++ 重写后可恢复

## 备选方案

| 问题 | 方案 | 取舍 |
|---|---|---|
| 登录补丁 | 固定偏移 | 版本更新即失效，不采用 |
| 登录补丁 | 字节签名扫描 | 更稳，已采用 |
| 地区限制 | 直接改系统代理 | 影响面大，不采用 |
| 地区限制 | SNI 中转 + hosts | 只影响目标域名，已采用 |
| 443 冲突 | 关闭 Steam++ | 不能共存，不采用 |
| 443 冲突 | 改监听 IP + 444 桥接 | 可共存，已采用 |
| hosts | 手动维护 | 易丢失，不采用 |
| hosts | guard 周期恢复 | 稳定，已采用 |

## 回滚

1. 退出 Antigravity 和 `language_server`
2. 恢复 `language_server.exe` 备份
3. 删除 hosts 中的 Antigravity 段
4. 停止 `sni-proxy.js` 和 `hosts-guard.ps1`
5. 恢复 Steam++ 的 `ProxySettings.json.bak-antigravity`
6. 重启 Steam++

## 相关文件

- `E:\Antigravity\Post-Update.ps1`
- `E:\Antigravity\patch-language-server.py`
- `E:\Antigravity\Start-Antigravity.ps1`
- `E:\Antigravity\sni-proxy.js`
- `E:\Antigravity\hosts-guard.ps1`
- `E:\Antigravity\Start-SteamPP-Bridge.ps1`
- `E:\Antigravity\steampp-port-bridge.js`
- `E:\Antigravity\backup\host-i18n\zh-CN.json`
- `C:\Windows\System32\drivers\etc\hosts`

## 相关文档

- [完整维护记录](../WORKLOG.md)
- [Troubleshooting](../TROUBLESHOOTING.md)
- [Steam++ 443 → 444 桥接](2026-12-02-steampp-443-bridge.md)
