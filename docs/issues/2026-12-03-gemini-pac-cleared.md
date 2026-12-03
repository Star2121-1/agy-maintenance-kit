# Gemini 再次无法联网：系统 PAC 被清空

- 日期：2026-12-03
- 状态：已修复，已加自动恢复
- 关键词：Gemini、PAC、AutoConfigURL、Clash Verge、proxy_guard、18097、17897
- 相关：`GEM-001`、`GEM-003`

## 现象

Gemini 浏览器页面无法联网。此前已经配置过 Gemini 专用 PAC，代理端口和 PAC 服务也都在运行，但问题再次出现。

## 快速结论

不是 Gemini、节点或 17897 代理挂了，而是 Windows 的自动代理配置被清空：

```text
AutoConfigURL = 空
ProxyEnable   = 0
ProxyServer   = 127.0.0.1:7897
```

因此 `gemini.google.com` 等 Google 域名走了直连，直连超时。

高度怀疑是 Clash Verge 在切换或守护系统代理时覆盖了 Windows Internet Settings，把 Gemini 的 PAC 删掉了。

## 影响范围

- Gemini 网页和依赖系统 PAC 的 Gemini 客户端
- 其他依赖 `AutoConfigURL` 的 Google 域名
- 不影响 Antigravity 的 SNI 中转和 17897 代理本身

## 排查过程

### 1. 确认端口

```powershell
Get-NetTCPConnection -State Listen -LocalPort 17897,18097,9097,7897 |
  Sort-Object LocalPort |
  Select-Object LocalAddress,LocalPort,OwningProcess
```

结果：

```text
127.0.0.1:17897  Antigravity 专用 mihomo
127.0.0.1:18097  Gemini PAC HTTP 服务
127.0.0.1:9097   mihomo 控制端口
127.0.0.1:7897   主 Clash Verge
```

### 2. 检查系统代理

```powershell
Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' |
  Format-List ProxyEnable,ProxyServer,AutoConfigURL
```

结果：

```text
ProxyEnable   : 0
ProxyServer   : 127.0.0.1:7897
AutoConfigURL : 空
```

### 3. 检查 PAC 服务

```powershell
(Invoke-WebRequest 'http://127.0.0.1:18097/gemini-proxy.pac' -UseBasicParsing).Content
```

PAC 服务正常，内容是：

```javascript
function FindProxyForURL(url, host) {
  if (host.indexOf('goog') !== -1 || host.indexOf('gstatic') !== -1 ||
      host.indexOf('ggpht') !== -1 || host.indexOf('googleapis') !== -1 ||
      host.indexOf('gmail') !== -1) {
    return 'PROXY 127.0.0.1:17897; DIRECT';
  }
  return 'DIRECT';
}
```

### 4. 对比代理和直连

```powershell
curl.exe -x http://127.0.0.1:17897 -I -sS --max-time 20 https://gemini.google.com/
curl.exe -I -sS --max-time 12 https://gemini.google.com/
```

结果：

```text
走 17897：HTTP/1.1 200 OK
直连：curl: (28) Connection timed out
```

说明代理链路正常，问题在系统没有把 Gemini 流量交给代理。

### 5. 检查 Clash Verge 证据

`verge.yaml` 中的相关配置：

```yaml
enable_system_proxy: false
enable_proxy_guard: true
proxy_guard_duration: 30
proxy_auto_config: false
```

同时观察到：

- `ProxyServer = 127.0.0.1:7897` 是 Clash Verge 的代理端口，不是 Gemini 的 17897
- `verge.yaml` 最后修改时间约为 `22:33`
- 约 `22:46` 检查时 `AutoConfigURL` 已经为空

这组状态高度符合“Clash Verge 切换/守护系统代理时清掉 PAC”的特征。

### 证据强度

- 直接原因“PAC 被清空”是确定的，已通过注册表和 curl 对比确认。
- 触发程序“Clash Verge”是高置信度推断，不是抓到了注册表写入进程。
- 没有做 Procmon/注册表审计级别的归因；结论依据是状态签名、配置项和修改时间。

## 根因

### 直接原因

Windows 的 `AutoConfigURL` 被清空，Gemini 域名没有走 `127.0.0.1:17897`。

### 触发原因

最可能是 Clash Verge 的系统代理管理或 `proxy_guard` 覆盖了 Internet Settings。  
Steam++ 也有系统代理能力，但当前留下的 `ProxyServer=127.0.0.1:7897` 更符合 Clash Verge。

### 为什么没有自动恢复

Gemini 登录自启脚本原来直接通过 VBS 启动 PowerShell。实测这条路径不稳定、可能延迟或不执行，导致开机后没有及时补回 PAC。详见 `GEM-003`。

## 修复

### 1. 立即恢复 PAC

```powershell
$key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
$pac = 'http://127.0.0.1:18097/gemini-proxy.pac'

Set-ItemProperty -LiteralPath $key -Name AutoConfigUrl -Value $pac
Set-ItemProperty -LiteralPath $key -Name ProxyEnable -Value 0
```

刷新 WinINet：

```powershell
Add-Type -Namespace WinInet -Name ProxyRefresh -MemberDefinition @'
[DllImport("wininet.dll", SetLastError=true)]
public static extern bool InternetSetOption(IntPtr hInternet, int dwOption, IntPtr lpvBuffer, int dwBufferLength);
'@

[WinInet.ProxyRefresh]::InternetSetOption([IntPtr]::Zero, 39, [IntPtr]::Zero, 0)
[WinInet.ProxyRefresh]::InternetSetOption([IntPtr]::Zero, 38, [IntPtr]::Zero, 0)
```

也可以直接运行现有的完整恢复入口：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "E:\Gemini\Ensure-GeminiProxy.ps1"
```

### 2. 增加 PAC 守护

新增轻量脚本：

```text
E:\Gemini\Ensure-GeminiPac.ps1
```

逻辑：

- 读取 `AutoConfigURL`
- 只有为空时才写回 PAC
- 写回后刷新 WinINet
- 结果记录到 `E:\Gemini\ensure.log`

计划任务：

```text
任务名：Gemini PAC Guard
触发：登录后 30 秒；之后每 1 分钟重复
动作：powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass
      -File "E:\Gemini\Ensure-GeminiPac.ps1"
```

任务只做“为空则补回”，不会覆盖用户主动设置的其他 PAC。

### 3. 修复自启动入口

VBS 改为经过 cmd 中转：

```text
VBS -> cmd -> powershell.exe -> Ensure-GeminiProxy.ps1
```

详见 `GEM-003`。

## 验证

### 代理链路

```powershell
curl.exe -x http://127.0.0.1:17897 -I -sS --max-time 20 https://gemini.google.com/
```

返回：

```text
HTTP/1.1 200 OK
```

### 浏览器

打开：

```text
https://gemini.google.com/
```

- 标题：`Google Gemini`
- 页面正常加载
- `navigator.onLine = true`

### 守护任务

手动清空 `AutoConfigURL` 后执行：

```powershell
Start-ScheduledTask -TaskName 'Gemini PAC Guard'
```

等待数秒，PAC 自动恢复，日志出现：

```text
PAC restored by guard
```

## 备选方案

| 方案 | 优点 | 缺点 | 是否采用 |
|---|---|---|---|
| 关闭 Clash Verge 的 `enable_proxy_guard` | 从源头减少覆盖 | 改动主 Clash 行为，可能影响其他代理保护逻辑 | 未采用，先观察 |
| 把 Gemini 路由写进 Clash Verge 的 PAC | 由 Clash 统一管理 | 需要改主 Clash 配置，升级/重置可能丢失 | 未采用 |
| 常驻 PowerShell 每 10 秒检查 | 恢复窗口更短 | 需要常驻进程，增加维护面 | 未采用 |
| 计划任务每分钟检查 | 无常驻进程，恢复窗口约 1 分钟 | 极端情况下最多约 1 分钟不可用 | 已采用 |
| 每次手动重设 PAC | 简单 | 容易忘记，问题会反复 | 未采用 |
| 全系统代理走 17897 | 配置简单 | 会影响非 Google 流量，不符合当前分流设计 | 未采用 |

## 回滚

如果不再需要 Gemini PAC 守护：

```powershell
Unregister-ScheduledTask -TaskName 'Gemini PAC Guard' -Confirm:$false
Remove-Item 'E:\Gemini\Ensure-GeminiPac.ps1' -Force
```

如果需要恢复 VBS 直接启动 PowerShell，可改回：

```vbscript
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -File ""E:\Gemini\Ensure-GeminiProxy.ps1""", 0, False
```

不建议回滚，直连启动路径在当前环境不稳定。

## 相关文件

- `E:\Gemini\Ensure-GeminiProxy.ps1`：完整启动/恢复入口
- `E:\Gemini\Ensure-GeminiProxy.cmd`：VBS 到 PowerShell 的中转
- `E:\Gemini\Ensure-GeminiProxy.vbs`：登录自启入口
- `E:\Gemini\Ensure-GeminiPac.ps1`：PAC 守护脚本
- `E:\Gemini\pac-server.js`：本地 PAC HTTP 服务
- `E:\Gemini\gemini-proxy.pac`：PAC 内容
- `E:\Gemini\ensure.log`：恢复和守护日志
- `E:\Antigravity\proxy\config.yaml`：17897 专用代理配置
- `C:\Users\<用户>\AppData\Roaming\io.github.clash-verge-rev.clash-verge-rev\verge.yaml`：Clash Verge 配置

## 时间线

```text
2026-12-02 22:50  恢复 PAC，日志记录 system PAC set
2026-12-02 22:52  再次确认 PAC 已设置
2026-12-03 22:33  verge.yaml 被修改
2026-12-03 22:46  检查发现 AutoConfigURL 为空
2026-12-03 22:47  直接运行 Ensure-GeminiProxy.ps1，恢复 PAC
2026-12-03 22:52  验证守护脚本可恢复 PAC
2026-12-03 23:07  验证 VBS -> cmd -> PowerShell 路径
2026-12-04 00:03  守护任务改为每分钟检查
```

## 后续观察

- 如果 Clash Verge 再次切换系统代理，守护任务应在约 1 分钟内补回 PAC
- 如果一个月内没有再出现，可考虑关闭 Clash Verge 的 `proxy_guard` 作为长期方案
- 不要提交 `ensure.log`、PAC 备份或任何账号信息到公开仓库
