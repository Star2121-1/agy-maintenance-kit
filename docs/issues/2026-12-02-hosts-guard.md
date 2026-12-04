# hosts 被覆盖与 Antigravity 段丢失

- ID：AGY-003
- 日期：2026-12-02
- 状态：已修复；2026-12-04 完成写入安全加固，待下次启动做运行态复核
- 最后验证：2026-12-04
- 关键词：hosts、Steam++、SNI、127.0.0.2、443、hosts-guard、写入被锁
- 相关：AGY-001、AGY-002

## 现象

Antigravity 运行一段时间或重启 Steam++ 后，出现以下一种或多种情况：

- `hosts` 中的 `# antigravity-sni-proxy start/end` 段消失。
- 9 个 Google API 域名不再指向 `127.0.0.2`。
- `127.0.0.2:443` 没有监听，API 请求直连后返回地域错误。
- 写入 `hosts` 时报文件被锁定，重试后才恢复。
- Steam++ 与 Antigravity 的域名段互相覆盖。

## 影响范围

- Antigravity 登录和模型 API 请求。
- Steam++ 加速的 GitHub / Steam 等域名。
- 所有依赖系统 `hosts` 的本地工具。

## 排查过程

1. 检查 hosts 段：

   ```powershell
   Get-Content "C:\Windows\System32\drivers\etc\hosts" |
     Select-String "antigravity-sni-proxy|127.0.0.2"
   ```

2. 检查 443 监听：

   ```powershell
   Get-NetTCPConnection -State Listen -LocalPort 443 |
     Select-Object LocalAddress,LocalPort,OwningProcess
   ```

3. 检查 guard 日志：

   ```powershell
   Get-Content ".\proxy\hosts-guard.log" -Tail 30
   ```

4. 发现 Steam++ 写入自己的 hosts 段时会短暂锁定文件；其默认 `0.0.0.0:443` 还会与 `127.0.0.2:443` 冲突。

5. 2026-12-04 自检发现：`Start-Antigravity.ps1` 在读取 hosts 失败时把内容当成空字符串，随后整文件写回，存在清空其他 hosts 条目的风险。

## 根因

- Steam++ 和 Antigravity 共用系统 hosts，双方都会读改写。
- Steam++ 监听 `0.0.0.0:443` 时覆盖所有 IPv4 地址，SNI 中转无法绑定 `127.0.0.2:443`。
- 原写入逻辑只重试写入，没有在读取失败时中止，也没有写前备份和写后校验。

## 修复

1. Steam++ 监听地址改为 `127.0.0.1`，Antigravity SNI 使用 `127.0.0.2`，避免 443 冲突。
2. `hosts-guard.ps1` 在 Antigravity 运行期间每 5 秒检查并补回 Antigravity 段。
3. `Start-SteamPP-Bridge.ps1` 在 Steam++ 回退到 444 时建立 `127.0.0.1:443 -> 127.0.0.1:444` 桥接。
4. 2026-12-04 加固：
   - hosts 读取失败立即中止，不再按空文件处理。
   - 写入前备份到 `proxy\hosts-backups\hosts-<时间戳>.bak`。
   - 写入后回读校验，不一致则重试并最终报错。
   - guard 的 PID 文件只有在命令行匹配 `hosts-guard.ps1` 时才结束旧进程。

## 验证

2026-12-02 运行态验证：

- hosts 中 9 个域名均指向 `127.0.0.2`。
- `127.0.0.2:443` 和 `127.0.0.1:443` 可同时监听。
- guard 能在 hosts 段丢失后补回。

2026-12-04 静态验证：

- PowerShell 5.1 和 PowerShell 7 Parser 均为 0 错误。
- 本次审查未重启 Antigravity；新增加固逻辑待下次启动时做运行态复核。

## 备选方案

| 方案 | 优点 | 缺点 | 是否采用 | 未采用原因 |
|---|---|---|---|---|
| 关闭 Steam++ | 立即消除 hosts 和 443 冲突 | 失去 Steam/GitHub 加速 | 否 | 用户需要两者共存 |
| 只改 Steam++ 端口 | 改动少 | hosts 仍可能被其他工具重写 | 否 | 不能解决长期覆盖 |
| 两个回环地址 + guard | 可共存，能自动恢复 | guard 需要常驻 | 是 | 运行态验证通过 |
| 统一 hosts 管理器 | 彻底避免多进程写冲突 | 改动大，需要接管所有工具 | 否 | 当前收益不足，后续评估 |

## 回滚

1. 停止 `hosts-guard.ps1`。
2. 删除 hosts 中的 `# antigravity-sni-proxy start/end` 段。
3. 如需恢复 hosts，使用 `proxy\hosts-backups\` 中最近的备份。
4. 恢复 Steam++ 的 `ProxySettings.json.bak-antigravity` 或最近的 `ProxySettings.json.bak-antigravity-*`。
5. 重启 Steam++。

## 相关文件

- `Start-Antigravity.ps1`
- `hosts-guard.ps1`
- `Set-SteamPP-Coexist.ps1`
- `Start-SteamPP-Bridge.ps1`
- `steampp-port-bridge.js`
- `docs/issues/2026-12-02-steampp-443-bridge.md`

## 时间线

- 2026-12-02：Antigravity 登录和 API 出现地区错误；确认 hosts 段丢失、443 冲突。
- 2026-12-02：改为双回环地址，新增 hosts guard 和 443 → 444 桥接。
- 2026-12-03：补充问题索引和文档体系。
- 2026-12-04：自检发现 hosts 读失败覆盖风险；增加备份、回读校验和 PID 校验。
