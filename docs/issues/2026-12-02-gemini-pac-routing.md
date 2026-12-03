# Gemini 专用 PAC 代理配置

- 日期：2026-12-02
- 状态：已完成，后续由 `GEM-002` 补充守护
- 关键词：Gemini、PAC、18097、17897、Google、分流
- 相关：`GEM-002`、`GEM-003`

## 背景

Antigravity 使用专用 mihomo 代理：

```text
127.0.0.1:17897
```

Gemini 需要访问 Google 域名，但主 Clash 的 `7897` 不是 Gemini 的目标出口，也不希望把全部系统流量切到 17897。

因此采用系统 PAC 做最小分流：

- Google 相关域名走 `127.0.0.1:17897`
- 其他域名保持 `DIRECT`

## 方案

### PAC 内容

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

匹配范围：

- `goog`
- `gstatic`
- `ggpht`
- `googleapis`
- `gmail`

### PAC HTTP 服务

`E:\Gemini\pac-server.js` 在本地监听：

```text
127.0.0.1:18097
```

系统 PAC 地址：

```text
http://127.0.0.1:18097/gemini-proxy.pac
```

### 系统设置

```powershell
$key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
Set-ItemProperty -LiteralPath $key -Name AutoConfigUrl -Value 'http://127.0.0.1:18097/gemini-proxy.pac'
Set-ItemProperty -LiteralPath $key -Name ProxyEnable -Value 0
```

`ProxyEnable=0` 是故意的：使用 PAC，不使用固定系统代理。

## 启动与恢复入口

```text
E:\Gemini\Ensure-GeminiProxy.vbs
  -> E:\Gemini\Ensure-GeminiProxy.cmd
    -> E:\Gemini\Ensure-GeminiProxy.ps1
```

`Ensure-GeminiProxy.ps1` 会：

1. 调用 `E:\Antigravity\proxy\Start-Proxy.ps1`
2. 确认 PAC 服务监听 18097
3. 写入 `AutoConfigURL`
4. 刷新 WinINet
5. 如 Gemini 未运行则启动 Gemini

## 验证

### PAC 服务

```powershell
(Invoke-WebRequest 'http://127.0.0.1:18097/gemini-proxy.pac' -UseBasicParsing).Content
```

### 系统设置

```powershell
(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings').AutoConfigURL
```

应返回：

```text
http://127.0.0.1:18097/gemini-proxy.pac
```

### Gemini 连通性

```powershell
curl.exe -x http://127.0.0.1:17897 -I -sS --max-time 20 https://gemini.google.com/
```

应返回：

```text
HTTP/1.1 200 OK
```

## 备选方案

| 方案 | 优点 | 缺点 | 是否采用 |
|---|---|---|---|
| 系统 PAC 分流 | 只影响 Google 域名，配置简单 | PAC 可能被其他代理软件覆盖 | 已采用 |
| 全系统代理 17897 | 配置最简单 | 影响所有流量，不符合分流目标 | 未采用 |
| 主 Clash 7897 直接承载 Gemini | 不增加端口 | 出口和节点策略不符合需求 | 未采用 |
| hosts + 本地 SNI 转发 | 可控性强 | 需要额外 TLS 中转，维护复杂 | 未采用 |
| 浏览器插件代理 | 只覆盖浏览器 | Gemini 桌面端不生效 | 未采用 |

## 回滚

```powershell
$key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
Set-ItemProperty -LiteralPath $key -Name AutoConfigUrl -Value ''
```

停止 PAC 服务：

```powershell
Get-CimInstance Win32_Process -Filter "Name='node.exe'" |
  Where-Object { $_.CommandLine -match 'pac-server\.js' } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
```

如果还需要停止 17897：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "E:\Gemini\Stop-Gemini-Proxy.ps1"
```

## 相关文件

- `E:\Gemini\gemini-proxy.pac`
- `E:\Gemini\pac-server.js`
- `E:\Gemini\Ensure-GeminiProxy.ps1`
- `E:\Gemini\Ensure-GeminiProxy.cmd`
- `E:\Gemini\Ensure-GeminiProxy.vbs`
- `E:\Gemini\Start-Gemini.ps1`
- `E:\Gemini\Stop-Gemini-Proxy.ps1`
- `E:\Antigravity\proxy\config.yaml`

## 后续问题

2026-12-03 再次出现 Gemini 无法联网，确认是系统 PAC 被清空，处理记录见：

- [GEM-002：系统 PAC 被清空](2026-12-03-gemini-pac-cleared.md)
- [GEM-003：VBS 启动不稳定](2026-12-03-gemini-vbs-launch.md)
