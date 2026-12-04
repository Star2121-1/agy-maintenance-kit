# Troubleshooting

> 先看问题总索引：[docs/INDEX.md](INDEX.md)

## 快速检查

```powershell
# SNI relay
netstat -ano | Select-String ":443\s" | Select-String "LISTENING"

# hosts block
Get-Content "C:\Windows\System32\drivers\etc\hosts" | Select-String "antigravity-sni-proxy|127.0.0.2 aicode"

# relay log
Get-Content ".\proxy\sni-proxy.log" -Tail 20

# guard log
Get-Content ".\proxy\hosts-guard.log" -Tail 20

# Steam++ bridge log
Get-Content ".\proxy\steampp-bridge.log" -Tail 20

# start log
Get-Content ".\proxy\start.log" -Tail 30
```

## 常见错误

| 现象 | 可能原因 | 处理 |
|---|---|---|
| 界面是英文 | Host I18n 语言包或状态丢失 | 检查 `state.json`，确认 `locale=zh-CN`、`depth=deep`，重新放入语言包 |
| 登录无法完成 | 后端补丁失效 | 退出客户端，运行 `Post-Update.ps1` 或 `patch-language-server.py` |
| `User location is not supported` | hosts 未生效、SNI 未监听、代理端口不可用 | 检查 hosts 段、`127.0.0.2:443`、`127.0.0.1:17897` |
| `EOF` / 请求超时 | 当前节点不可用 | 切换节点后重试，不一定是补丁问题 |
| `hosts file is locked` | Steam++ 正在写 hosts | 等 guard 重试；持续失败则关闭 Steam++ |
| `443` 被占用 | Steam++ 监听 `0.0.0.0:443` | 运行 `Set-SteamPP-Coexist.ps1`，把监听 IP 改为 `127.0.0.1` |
| Steam++ 监听 `127.0.0.1:444`，但 GitHub/Steam 访问失败 | 443 已被占用，Steam++ 回退到 444；hosts 仍指向 443 | 运行 `Start-SteamPP-Bridge.ps1`，建立 443 -> 444 本地桥接 |
| 桥接启动后立即退出 | 444 上游不存在，或 443 已被其他程序占用 | 先确认 Steam++ 加速已启动，且 `127.0.0.1:444` 在监听 |
| `gh` / `git` 报 `certificate signed by unknown authority` | Steam++ 对 GitHub 做了本地 TLS 代理，Go/Git 不信任它的证书 | 给命令设置本地代理 `HTTPS_PROXY=http://127.0.0.1:17897`，或临时关闭 Steam++ 加速 |
| 补丁脚本报 `signature count is not 1` | 客户端版本变化或二进制已被改过 | 不要猜偏移；更新签名或恢复原始备份 |
| `language_server.exe not found` | 仓库没有放在 Antigravity 根目录 | 放到 `app` 同级目录，或修改脚本路径 |
| `zh-CN pack backup not found` | 没有保存语言包备份 | 安装 usage-monitor，下载语言包，复制到 `backup\host-i18n\zh-CN.json` |
| Start Menu 快捷方式没有更新 | 权限或 COM 组件问题 | 不影响主流程，可手动创建快捷方式 |

## 端口与地址

```text
127.0.0.1:17897   local SOCKS5 / mixed proxy
127.0.0.2:443     local SNI relay
127.0.0.1:443     Steam++ accelerator, or local bridge
127.0.0.1:444     Steam++ accelerator fallback port
```

不要让 Steam++ 回到 `0.0.0.0:443`，否则会和 `127.0.0.2:443` 冲突。

## 回滚顺序

1. 退出 Antigravity 和 `language_server`。
2. 恢复 `language_server.exe` 备份。
3. 删除 hosts 中的 Antigravity 段。
4. 停止 `sni-proxy.js` 和 `hosts-guard.ps1`。
5. 恢复 Steam++ 的 `ProxySettings.json.bak-antigravity`；如果不存在，使用最近的 `ProxySettings.json.bak-antigravity-*`。
6. 重启 Steam++。

`Start-Antigravity.ps1` 和 `hosts-guard.ps1` 在改写 hosts 前会把备份写入 `proxy\hosts-backups\`。回滚时可从这里恢复最近的 hosts 备份。
