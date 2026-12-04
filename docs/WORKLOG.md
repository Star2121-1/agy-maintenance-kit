# 维护工作记录

记录日期：2026-12-02  
客户端版本：Antigravity 2.37.0  
插件版本：usage-monitor 1.5.8  
语言包：zh-CN 1.0.5

## 背景

一次客户端版本更新后，出现以下现象：

1. 界面语言回到英文。
2. 登录流程无法完成，日志出现资格/地区相关提示。
3. 登录后模型请求出现地域错误。
4. 本地 SNI 转发与 Steam++ 的 443 监听冲突。
5. Steam++ 写 hosts 时可能覆盖本地映射。

目标是把这些问题拆开、定位、修复，并整理成可重复执行的流程。

## 根因分析

### 界面语言

宿主翻译由 `usage-monitor` 的 Host I18n 提供。更新后插件数据目录中的语言包和状态可能丢失。

### 登录状态

`language_server.exe` 被更新覆盖，之前基于字节签名的本地兼容补丁失效。

### 地域错误

后端请求仍然直连 API。即使登录检查通过，API 仍可能返回：

```text
HTTP 400: User location is not supported for the API use.
Detected location: CN.
```

### 443 冲突

Steam++ 默认监听 `0.0.0.0:443`，覆盖所有 IPv4 地址。本地 SNI 转发无法再绑定 `127.0.0.2:443`。

### hosts 覆盖

Steam++ 会写入自己的 hosts 段。某些情况下会短暂锁定 hosts，或在重启后重写。

## 处理过程

### 阶段 1：恢复语言包

1. 确认汉化来自 `usage-monitor` 的 Host I18n，而不是独立插件。
2. 确认语言包路径和状态文件。
3. 从插件下载 `zh-CN` 语言包。
4. 写入 `state.json`：

```json
{"schemaVersion":1,"locale":"zh-CN","depth":"deep","updatedAtMs":0}
```

5. 写入 `installed-meta.json`。
6. 重启 sidecar / 客户端。
7. 界面恢复中文。

验证哈希：

```text
sha256 eafe85eb13e5d22fc07c0b2682187e4268af2f360492b905c16a230f52990a1d
bytes 605784
```

### 阶段 2：后端兼容补丁

1. 备份 `language_server.exe`。
2. 用签名扫描原始指令序列。
3. 只在唯一匹配时写入。
4. 写入后再次扫描，确认已打补丁且原始签名消失。
5. 登录流程恢复正常。

脚本不会猜偏移。签名数量不是 1 时直接拒绝修改。

### 阶段 3：本地 SNI 转发

1. 新增 `sni-proxy.js`。
2. 监听 `127.0.0.2:443`。
3. 解析 TLS ClientHello 的 SNI。
4. 通过本地 SOCKS5 `127.0.0.1:17897` 连接目标域名。
5. hosts 把 API 域名指向 `127.0.0.2`。

验证：

```powershell
curl.exe -s -o NUL -w "%{http_code}`n" --max-time 20 `
  -X POST -H "Content-Type: application/json" -d "{}" `
  https://daily-cloudcode-pa.googleapis.com/v1internal:loadCodeAssist
```

结果：`401`。说明 TLS 和转发链路正常，只是没有携带凭证。

### 阶段 4：Steam++ 共存

1. 确认 Steam++ 的监听 IP 是 `0.0.0.0`。
2. 改为 `127.0.0.1`。
3. 本地 SNI 转发保持 `127.0.0.2`。
4. 实测两个地址可以同时监听。

验证：

```text
127.0.0.1:443   Steam++
127.0.0.2:443   SNI relay
```

### 阶段 5：hosts guard

1. 新增 `hosts-guard.ps1`。
2. 客户端运行期间每 5 秒检查 hosts。
3. 缺少 Antigravity 段时自动补回。
4. 客户端退出约 30 秒后自动结束。
5. 实测手动删除 hosts 段后，7 秒内恢复。

### 阶段 6：Steam++ 回退端口桥接

实际测试发现：如果 Antigravity 的 SNI 中转先占用了 443，Steam++ 启动加速时可能退到 `127.0.0.1:444`，但 hosts 仍然只能指向 `127.0.0.1`，导致访问失败。

处理方式：

1. 新增 `steampp-port-bridge.js`。
2. 监听 `127.0.0.1:443`，转发到 `127.0.0.1:444`。
3. 新增 `Start-SteamPP-Bridge.ps1`，只在 443 空闲且 444 存在时启动。
4. `Start-Antigravity.ps1` 和 `hosts-guard.ps1` 自动检测并启动桥接。
5. 上游 444 消失后，桥接自动退出。

验证：

```powershell
curl.exe -I --ssl-no-revoke --max-time 15 https://github.com
```

结果：`HTTP/1.1 200 OK`，响应头包含 `Server: WattToolkit`。

注意：Steam++ 只代理它写进 hosts 的域名。实测当前 hosts 段包含 GitHub、HuggingFace、Docker、GreasyFork 等；Steam 商店/社区域名没有出现，说明对应加速项未勾选，访问这些域名仍会直连。

## 关键决策

| 决策 | 原因 |
|---|---|
| 使用字节签名而不是固定偏移 | 版本更新后偏移会变化，签名更稳，误匹配时能拒绝 |
| SNI 转发使用独立回环地址 | 避免和 Steam++ 的 443 监听直接冲突 |
| Steam++ 改为 `127.0.0.1` | 保留它自己的 Hosts 模式，同时让出 `127.0.0.2` |
| 443 -> 444 本地桥接 | Steam++ 在 443 被占用时会回退到 444，但 hosts 不能写端口 |
| hosts guard 常驻客户端运行期 | Steam++ 或系统工具可能随时重写 hosts |
| 不把语言包和二进制放进仓库 | 体积、许可证和隐私风险 |
| 不提交日志和备份 | 日志可能包含账号、路径或令牌 |

## 踩坑记录

### PowerShell 5.1 编码

Windows PowerShell 5.1 不支持 `Set-Content -Encoding utf8NoBOM`。统一使用：

```powershell
[IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding($false)))
```

### hosts 文件被锁定

Steam++ 写 hosts 时会短暂占用文件。写入逻辑需要重试，不能只写一次。

### hosts 段被误删

强制结束 Steam++ 可能留下它自己的 hosts 段，也可能影响其他段。需要：

- 清理残留的 Steam++ 段
- 用 guard 恢复 Antigravity 段
- 不要整体覆盖 hosts

### 443 不是“端口被占用”这么简单

Windows 允许不同具体 IP 同时监听同一端口，但不允许 `0.0.0.0:443` 和 `127.0.0.2:443` 共存。因此关键是让 Steam++ 绑定 `127.0.0.1`，而不是关闭它。

### 更新后不要复用旧偏移

`language_server.exe` 更新后，偏移会变化。必须重新扫描签名；扫描不到就停止。

## 当前状态

- 中文界面正常。
- 登录流程正常。
- API 请求通过本地 SNI 转发。
- Steam++ 与 SNI 转发使用不同回环地址。
- hosts guard 已启用。
- 仓库不包含任何账号、日志、语言包或二进制。

## 引用

- https://github.com/yuhuan-dev/antigravity-usage-monitor
- https://github.com/trustybird/AvenCores-open-antigravity-patcher
- https://gitlab.com/avencores/open-antigravity-patcher
- https://github.com/QNIX-Dev/eligibility-antigravity-patcher
- https://github.com/BeyondDimension/SteamTools

## 2026-12-03 补充记录

### Gemini PAC 被清空

- 现象：Gemini 无法联网，`AutoConfigURL` 为空，直连超时，走 17897 返回 200。
- 结论：Clash Verge 的系统代理管理/`proxy_guard` 覆盖了 PAC。
- 处理：恢复 PAC，新增 `Ensure-GeminiPac.ps1` 和每分钟运行的 `Gemini PAC Guard` 计划任务。
- 详细记录：`docs/issues/2026-12-03-gemini-pac-cleared.md`

### Gemini 自启动 VBS

- 现象：VBS 直接启动 PowerShell 不稳定，`ensure.log` 不更新。
- 处理：改为 `VBS -> cmd -> PowerShell`。
- 详细记录：`docs/issues/2026-12-03-gemini-vbs-launch.md`

### 节点面板自动监控

- 新增按搜索筛选测速、一次性选最快、阈值保持、定时监控和设置持久化。
- 面板：`http://127.0.0.1:9097/ui/?v=3`
- 详细记录：`docs/issues/2026-12-03-node-panel-auto-monitor.md`

### 文档体系

- 新增 `docs/INDEX.md` 作为问题总索引。
- 新增 `AGENTS.md`，规定每次修复后必须写问题文档、更新索引、记录备选方案并推送仓库。
- 新增问题文档目录 `docs/issues/`。

## 2026-12-04 仓库自检

- 派出 6 个子智能体审查安全、PowerShell、Python/JS、文档、架构和可维护性；安全审查首次空结果后已重跑。
- 评分：安全 6、PowerShell 4、Python/JS 6、文档 7、架构 4、可维护性 5，综合约 5.3/10。
- 修复 P0：`Post-Update.ps1` 改为 UTF-8 with BOM，PowerShell 5.1 解析恢复 0 错误。
- 修复 P1：hosts 读取失败不再按空文件覆盖，写前备份并回读校验；SNI 握手超时清除；Steam++ 备份不覆盖；索引和文档链接修正。
- 增加 SNI 域名白名单、SOCKS5 边界检查、客户端 SNI 超时、IPv4 监听失败退出、补丁备份哈希校验和桥接超时。
- 详细记录：`docs/issues/2026-12-04-repo-self-review.md`、`docs/issues/2026-12-02-hosts-guard.md`。
