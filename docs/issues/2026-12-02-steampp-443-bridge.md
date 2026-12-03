# Steam++ 443 冲突与 443 → 444 本地桥接

- 日期：2026-12-02
- 状态：已完成并验证
- 关键词：Steam++、443、444、SNI、hosts、GitHub、WattToolkit
- 相关：AGY-001、AGY-003

## 现象

Antigravity 的 SNI 中转和 Steam++ 都需要使用本机 `443` 端口。

Steam++ 默认监听：

```text
0.0.0.0:443
```

这会与 Antigravity 的：

```text
127.0.0.2:443
```

发生冲突，导致：

- SNI 中转无法监听
- Antigravity API 无法通过中转
- Steam++ 在 443 被占用时可能回退到 `127.0.0.1:444`
- hosts 仍指向 `127.0.0.1`，但 443 没有服务，GitHub/Steam 访问失败

## 根因

Windows 允许不同 IP 使用同一端口，但不允许 `0.0.0.0:443` 与 `127.0.0.2:443` 同时存在。

Steam++ 的加速器监听地址需要从 `0.0.0.0` 改成 `127.0.0.1`，并且当它回退到 444 时，需要在 443 上增加一个本地桥接。

## 修复

### 1. 修改 Steam++ 监听地址

配置文件：

```text
%LOCALAPPDATA%\Steam++\Plugins\Accelerator\Settings\ProxySettings.json
```

关键设置：

```json
{
  "SystemProxyIp": "127.0.0.1"
}
```

修改前已备份：

```text
ProxySettings.json.bak-antigravity
```

这样 Steam++ 监听 `127.0.0.1:443`，Antigravity SNI 使用 `127.0.0.2:443`，两者不冲突。

### 2. 增加 443 → 444 桥接

文件：

```text
E:\Antigravity\steampp-port-bridge.js
E:\Antigravity\Start-SteamPP-Bridge.ps1
```

逻辑：

- 检查 `127.0.0.1:444` 是否有 Steam++ 监听
- 如果 443 没有服务且 444 有服务，启动本地 TCP 桥接
- 443 收到的连接转发到 444
- 444 消失后桥接自动退出

### 3. 接入启动流程

`Start-Antigravity.ps1` 和 `hosts-guard.ps1` 会自动检测并拉起桥接。

### 4. hosts

Steam++ 的 hosts 段与 Antigravity 段分开维护：

- Steam++：GitHub、HuggingFace、Docker、GreasyFork 等
- Antigravity：Google API 域名指向 `127.0.0.2`

不要让 Steam++ 覆盖 Antigravity 段。

## 验证

### 端口

```powershell
Get-NetTCPConnection -State Listen -LocalPort 443,444 |
  Sort-Object LocalPort |
  Select-Object LocalAddress,LocalPort,OwningProcess
```

预期：

```text
127.0.0.1:443   Steam++ 或本地桥接
127.0.0.1:444   Steam++ 加速器
127.0.0.2:443   Antigravity SNI
```

### GitHub

```powershell
curl.exe -I --ssl-no-revoke --max-time 15 https://github.com
```

预期：

```text
HTTP/1.1 200 OK
```

响应头可能出现：

```text
Server: WattToolkit
```

### Antigravity API

```powershell
curl.exe -s -o NUL -w "%{http_code}`n" --max-time 20 `
  -X POST -H "Content-Type: application/json" -d "{}" `
  https://daily-cloudcode-pa.googleapis.com/v1internal:loadCodeAssist
```

`401` 说明 TLS 和 SNI 链路已经通，只是没有带凭证。

## 备选方案

| 方案 | 优点 | 缺点 | 是否采用 |
|---|---|---|---|
| Steam++ 改监听 `127.0.0.1` | 从根源避免 443 冲突 | 需要改 Steam++ 配置 | 已采用 |
| Antigravity 改用其他 IP | 不动 Steam++ | 需要改 hosts 和 SNI 绑定 | 已采用 `127.0.0.2` |
| 关闭 Steam++ 再启动 Antigravity | 简单 | 不能同时使用，用户不接受 | 未采用 |
| Steam++ 回退 444 后手动改 hosts | 不改 Steam++ | 每次失败都要手动改，易忘 | 未采用 |
| 443 → 444 本地桥接 | 两者可以共存 | 多一个本地进程 | 已采用 |
| 使用 TUN 模式 | 不依赖端口 | 影响范围大，配置复杂 | 未采用 |

## 回滚

1. 停止桥接进程
2. 删除 `Start-SteamPP-Bridge.ps1` 的启动调用
3. 恢复 Steam++ 原 `ProxySettings.json.bak-antigravity`
4. 重启 Steam++

不建议在 Antigravity 运行时让 Steam++ 回到 `0.0.0.0:443`。

## 相关文件

- `E:\Antigravity\steampp-port-bridge.js`
- `E:\Antigravity\Start-SteamPP-Bridge.ps1`
- `E:\Antigravity\Start-Antigravity.ps1`
- `E:\Antigravity\hosts-guard.ps1`
- `E:\Antigravity\Set-SteamPP-Coexist.ps1`
- `%LOCALAPPDATA%\Steam++\Plugins\Accelerator\Settings\ProxySettings.json`
- `C:\Windows\System32\drivers\etc\hosts`

## 已知限制

- Steam++ 当前只写入部分 GitHub/HuggingFace 相关 hosts，Steam 商店/社区未勾选时仍可能直连
- `gh` / `git` 在 Steam++ MITM 开启时可能报证书错误，可临时使用：

```powershell
$env:HTTPS_PROXY = 'http://127.0.0.1:17897'
$env:HTTP_PROXY = 'http://127.0.0.1:17897'
```
