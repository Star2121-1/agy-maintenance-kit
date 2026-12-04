# AGY Desktop Maintenance Kit

面向 **Antigravity 2.x 桌面端**的本地维护与兼容性恢复工具集。

这个仓库不是插件市场，也不是代理服务。它只记录并复用一套已经验证过的本地维护流程，用于处理：

- 客户端版本更新后界面语言丢失
- 登录状态检查异常
- API 请求出现地域相关错误
- 本地 SNI 转发与 Steam++（Watt Toolkit）的 443 端口冲突
- Steam++ 在 443 被占用时回退到 444，导致 hosts 指向空端口
- hosts 被其他网络工具改写后失效
- Gemini 专用 PAC 被其他代理软件清空
- Antigravity 节点面板按筛选结果自动选最快、阈值保持和定时监控

> 本仓库仅用于个人环境维护、故障复现和技术学习。
> 不提供账号、订阅、令牌、节点订阅或任何服务端变更。
> 使用前请确认符合软件许可协议和所在地法律。

> 安全提示：脚本会修改 `hosts`、结束正在运行的 Antigravity / `language_server`、给二进制打补丁，部分操作需要管理员权限。运行前请保存工作，并先阅读对应脚本和回滚说明。

## 问题知识库

所有已处理问题都从下面这个索引进入：

- [docs/INDEX.md](docs/INDEX.md)

索引里按 ID、日期、类别、现象关键词和根因列出问题，并链接到对应的详细复盘。
以后遇到问题先搜 `docs/INDEX.md`，不要从头翻聊天记录。

维护规则见：

- [AGENTS.md](AGENTS.md)

## 这个仓库做什么

把一次真实维护过程中用到的脚本、配置示例、排错记录和复刻步骤整理在一起，方便以后：

1. 客户端更新后快速恢复中文界面。
2. 重新应用后端兼容补丁。
3. 恢复本地 SNI 转发和 hosts 映射。
4. 让 Steam++ 和本地 SNI 转发同时工作。
5. 出问题时按文档回滚，不靠记忆。

## 这个仓库不做什么

- 不包含 Antigravity 安装包、`app.asar` 或 `language_server.exe`。
- 不包含账号、Cookie、OAuth token、订阅链接、节点密码或日志。
- 不修改 Google 服务端，也不提供订阅、额度或计费相关变更。
- 不保证适配所有版本。客户端升级后，二进制签名和前端结构都可能变化。

## 仓库结构

```text
.
├─ README.md
├─ AGENTS.md
├─ docs\
│  ├─ INDEX.md
│  ├─ WORKLOG.md
│  ├─ TROUBLESHOOTING.md
│  └─ issues\
│     ├─ 2026-12-02-antigravity-update-recovery.md
│     ├─ 2026-12-02-gemini-pac-routing.md
│     ├─ 2026-12-02-hosts-guard.md
│     ├─ 2026-12-02-steampp-443-bridge.md
│     ├─ 2026-12-03-gemini-pac-cleared.md
│     ├─ 2026-12-03-gemini-vbs-launch.md
│     ├─ 2026-12-03-node-panel-auto-monitor.md
│     └─ 2026-12-04-repo-self-review.md
├─ Start-Antigravity.ps1
├─ Post-Update.ps1
├─ patch-language-server.py
├─ sni-proxy.js
├─ hosts-guard.ps1
├─ steampp-port-bridge.js
├─ Start-SteamPP-Bridge.ps1
├─ Set-SteamPP-Coexist.ps1
└─ examples\
   └─ hosts.antigravity.example
```

## 已验证组合

| 组件 | 版本 |
|---|---|
| 客户端 | Antigravity 2.37.0 |
| 汉化插件 | Usage & Speed Monitor 1.5.8 |
| 中文语言包 | zh-CN 1.0.5 |
| 网络加速 | Watt Toolkit / Steam++ 3.3.0.0 |
| 系统 | Windows 10/11 |
| 运行时 | PowerShell 5.1+、Python 3、Node.js 18+ |

## 涉及的插件与外部工具

| 名称 | 来源 | 作用 | 备注 |
|---|---|---|---|
| Usage & Speed Monitor (`usage-monitor`) | [yuhuan-dev/antigravity-usage-monitor](https://github.com/yuhuan-dev/antigravity-usage-monitor) | 提供用量监控，其中的 **Host I18n** 功能提供宿主界面翻译 | GPL-3.0；本仓库不包含其代码或语言包 |
| Open AG Patcher | [trustybird/AvenCores-open-antigravity-patcher](https://github.com/trustybird/AvenCores-open-antigravity-patcher) / [GitLab 上游](https://gitlab.com/avencores/open-antigravity-patcher) | 提供 `language_server` 字节签名补丁思路和签名 | GPL-3.0；本仓库只引用签名思路，不复制其源码 |
| eligibility-antigravity-patcher | [QNIX-Dev/eligibility-antigravity-patcher](https://github.com/QNIX-Dev/eligibility-antigravity-patcher) | Open AG Patcher 的 manager 补丁上游之一 | MIT；通过 Open AG Patcher README 标注 |
| Watt Toolkit / Steam++ | [BeyondDimension/SteamTools](https://github.com/BeyondDimension/SteamTools) | 网络加速工具；本仓库处理它的 443 监听和 hosts 写入冲突 | GPL-3.0；外部工具，不是本仓库插件 |

## 问题清单

### 1. 更新后中文消失

Antigravity 的汉化来自 `usage-monitor` 的 Host I18n，不是独立汉化插件。更新可能重置：

```text
%USERPROFILE%\.gemini\antigravity\sidecar_data\usage-monitor\panel\data\host-i18n
```

典型现象：

- 界面回到英文
- `host-i18n` 下只剩 `manifest-cache.json`
- `state.json` 缺失或 `locale` 不是 `zh-CN`

### 2. 登录状态检查异常

`language_server.exe` 更新后，旧的兼容补丁失效。日志可能出现：

```text
ineligible
User location is not supported for the API use
```

处理方式是重新按字节签名应用后端兼容补丁。**签名不唯一时必须停止，不能猜偏移。**

### 3. API 请求地域错误

只处理后端登录检查还不够。客户端仍可能直接连接 API，出现：

```text
HTTP 400: User location is not supported for the API use.
Detected location: CN.
```

本仓库使用本地 SNI 透明转发：

- 解析 TLS ClientHello 的 SNI
- 只允许 `Start-Antigravity.ps1` 中列出的 9 个 Google 域名，其他 SNI 直接拒绝
- 通过本地 SOCKS5 代理连接真实域名
- 不替换证书，不拆 TLS

### 4. Steam++ 的 443 冲突

Steam++ 默认监听 `0.0.0.0:443`，会占用所有 IPv4 地址的 443 端口。

解决方式：

- Steam++ 改为监听 `127.0.0.1:443`
- 本地 SNI 转发监听 `127.0.0.2:443`
- 两个监听可以同时存在

### 5. hosts 被改写

Steam++ 或其他网络工具会重写 hosts。`hosts-guard.ps1` 会在 Antigravity 运行期间每 5 秒检查一次，缺失时自动补回 Antigravity 段。

### 6. Steam++ 回退到 444

如果 Steam++ 启动时 443 已被占用，它可能监听 `127.0.0.1:444`。hosts 只能写 IP，不能写端口，所以访问会走到 `127.0.0.1:443` 并失败。

`steampp-port-bridge.js` 在本地建立：

```text
127.0.0.1:443  ->  127.0.0.1:444
```

不关闭 Steam++ 或 Antigravity 也能恢复访问。`Start-Antigravity.ps1` 和 `hosts-guard.ps1` 会自动检测并启动它。

## 复刻流程

### 0. 前置条件

- Windows 10/11
- Antigravity 2.x 桌面端，默认安装目录 `E:\Antigravity`
- PowerShell 5.1 或 PowerShell 7+
- Python 3
- Node.js 18+
- 一个可用的本地 SOCKS5/混合代理端口，默认 `127.0.0.1:17897`
- 可选：Steam++（Watt Toolkit）

目录约定：

```text
E:\Antigravity\
  app\Antigravity.exe
  app\resources\bin\language_server.exe
  Start-Antigravity.ps1
  Post-Update.ps1
  patch-language-server.py
  sni-proxy.js
  hosts-guard.ps1
  Set-SteamPP-Coexist.ps1
  backup\
    language_server-<version>-original.exe
    host-i18n\zh-CN.json
  proxy\
    sni-proxy.log
    hosts-guard.log
    hosts-backups\
```

本仓库的脚本默认放在 Antigravity 根目录，与 `app` 同级。也可以放在其他目录，但需要保证脚本中的 `$PSScriptRoot` 能找到 `app\Antigravity.exe`，或者自行修改路径。

### 1. 安装 usage-monitor

```powershell
$pluginsDir = "$env:USERPROFILE\.gemini\config\plugins"
New-Item -ItemType Directory -Path $pluginsDir -Force | Out-Null
git clone --filter=blob:none --single-branch `
  https://github.com/yuhuan-dev/antigravity-usage-monitor.git `
  "$pluginsDir\usage-monitor"
```

然后在 Antigravity 的 **Customizations → Installed** 中启用 `usage-monitor`。

### 2. 恢复中文

在 `usage-monitor` 的 Host I18n 设置中选择：

```text
语言：简体中文
深度：deep
```

首次使用需要让插件下载 `zh-CN` 语言包。下载完成后，把语言包复制到本仓库的备份目录，供以后离线恢复：

```powershell
$src = "$env:USERPROFILE\.gemini\antigravity\sidecar_data\usage-monitor\panel\data\host-i18n\packs\zh-CN.json"
$dst = "E:\Antigravity\backup\host-i18n\zh-CN.json"
New-Item -ItemType Directory -Path (Split-Path $dst) -Force | Out-Null
Copy-Item $src $dst -Force
```

记录语言包版本和哈希，便于确认：

```powershell
Get-FileHash $dst -Algorithm SHA256
```

本次验证版本：

```text
zh-CN 1.0.5
sha256 eafe85eb13e5d22fc07c0b2682187e4268af2f360492b905c16a230f52990a1d
bytes 605784
```

### 3. 应用后端兼容补丁

先退出 Antigravity 和 `language_server`，然后运行：

```powershell
$Version = ([version]((Get-Item .\app\Antigravity.exe).VersionInfo.ProductVersion)).ToString(3)
python .\patch-language-server.py `
  .\app\resources\bin\language_server.exe `
  ".\backup\language_server-$Version-original.exe"
```

脚本行为：

1. 扫描原始字节签名。
2. 如果已经打过补丁，输出 `already patched`。
3. 如果签名不是唯一匹配，拒绝修改。
4. 首次修改前创建备份；备份大小或哈希与当前文件不一致时拒绝修改。
5. 修改后再次扫描并校验；校验失败时自动恢复备份。

签名参考 Open AG Patcher。**不要手动猜偏移**；版本变化后应更新签名，而不是强行写入。

### 4. 配置本地 SNI 转发

示例 hosts 段见 `examples/hosts.antigravity.example`。写入系统 hosts：

```text
C:\Windows\System32\drivers\etc\hosts
```

需要把以下域名指向 `127.0.0.2`：

```text
aicode.googleapis.com
daily-cloudcode-pa.googleapis.com
cloudcode-pa.googleapis.com
generativelanguage.googleapis.com
oauth2.googleapis.com
www.googleapis.com
play.googleapis.com
lh3.googleusercontent.com
storage.googleapis.com
```

启动转发：

```powershell
node .\sni-proxy.js
```

本地代理端口在 `sni-proxy.js` 顶部配置，默认：

```js
const SOCKS_HOST = '127.0.0.1';
const SOCKS_PORT = 17897;
```

验证：

```powershell
curl.exe -s -o NUL -w "%{http_code}`n" --max-time 20 `
  -X POST -H "Content-Type: application/json" -d "{}" `
  https://daily-cloudcode-pa.googleapis.com/v1internal:loadCodeAssist
```

期望返回 `401`。`401` 表示已经连到 API，只是没有携带凭证。

### 5. Steam++ 共存

先关闭 Steam++，运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Set-SteamPP-Coexist.ps1
```

脚本会把 Steam++ 的 `SystemProxyIp` 改为 `127.0.0.1`。首次运行创建 `ProxySettings.json.bak-antigravity`；如果该备份已存在，后续运行会生成带时间戳的副本，不覆盖原始备份。

也可以在 Steam++ 界面中手动设置：

```text
网络加速 -> 加速设置 -> 代理设置 -> 本机监听IP地址
改为 127.0.0.1
```

验证两个监听可以同时存在：

```powershell
netstat -ano | Select-String ":443\s" | Select-String "LISTENING"
```

期望看到：

```text
127.0.0.1:443   Steam++（或本地 bridge）
127.0.0.1:444   Steam++ 在 443 被占用时的回退端口
127.0.0.2:443   SNI 转发
```

推荐顺序：

1. 先开 Steam++，点“一键加速”。
2. 再启动 Antigravity。

如果 Antigravity 已经运行，而 Steam++ 提示 443 被占用，按顺序重启一次：

```text
退出 Antigravity -> 开 Steam++ 加速 -> 再启动 Antigravity
```

#### Steam++ 退到 444 时

如果 Steam++ 启动时发现 443 已被占用，它可能监听 `127.0.0.1:444`。
但 hosts 只能写 IP，不能写端口，所以访问会走到 `127.0.0.1:443`，表现为连接失败。

这时不需要关闭 Steam++ 或 Antigravity，运行本地桥接：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Start-SteamPP-Bridge.ps1
```

桥接只监听本机回环地址：

```text
127.0.0.1:443  ->  127.0.0.1:444
```

`Start-Antigravity.ps1` 和 `hosts-guard.ps1` 会自动检测并启动它。
Steam++ 停止后，桥接在检测不到 444 上游时会自动退出。

验证：

```powershell
curl.exe -I --ssl-no-revoke --max-time 15 https://github.com
```

期望返回 `200` 或 `301`。

注意：Steam++ 只对它在 hosts 里写出的域名生效。如果 Steam 商店/社区域名没有出现在 `# Steam++` 段中，需要在 Steam++ 的“网络加速”项目里勾选对应项，否则这些域名仍然直连。

如果 `gh` 或 `git` 报 `certificate signed by unknown authority`，是因为 Steam++ 对 GitHub 做了本地 TLS 代理，而 Go/Git 不信任它的证书。给命令设置本地代理即可绕过 hosts：

```powershell
$env:HTTPS_PROXY = 'http://127.0.0.1:17897'
$env:HTTP_PROXY = 'http://127.0.0.1:17897'
```

### 6. 启动

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Start-Antigravity.ps1
```

脚本会：

- 先校验 `app\Antigravity.exe` 是否存在
- 可选调用 `proxy\Start-Proxy.ps1`，并确认 `127.0.0.1:17897` 已监听
- 检查并补 hosts 段（读失败时中止，不覆盖原文件）
- 启动 `sni-proxy.js`，并确认 `127.0.0.2:443` 已监听；失败时恢复 hosts 备份
- 检测并启动 Steam++ 443 -> 444 桥接（如果 Steam++ 在 444）
- 启动 `hosts-guard.ps1`
- **结束正在运行的 Antigravity / `language_server`**
- 用本地代理和中文参数启动 Antigravity

运行前请保存未保存的工作。

### 7. 更新后恢复

Antigravity 更新后，退出客户端，运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Post-Update.ps1
```

脚本会：

- 结束 Antigravity / `language_server`
- 备份新版本 `language_server.exe`
- 重新应用后端补丁
- 恢复 `zh-CN` 语言包和状态
- 调用 `Start-Antigravity.ps1`

如果 `backup\host-i18n\zh-CN.json` 不存在，脚本会停止并提示。先从 `usage-monitor` 重新下载语言包并复制到该位置。

## 常见问题

### `User location is not supported`

检查：

1. `hosts` 中 Antigravity 段是否存在。
2. `sni-proxy.js` 是否在 `127.0.0.2:443` 监听。
3. 本地 SOCKS5 端口 `17897` 是否可用。
4. 当前代理节点是否可用。

### `EOF` 或请求超时

不一定是补丁问题。先切换到一个可用的日本节点，再重新测试。

### `hosts` 写入失败

通常是 Steam++ 正在写 hosts。`hosts-guard.ps1` 会每 5 秒重试；持续失败时关闭 Steam++ 后重试。

### Steam++ 提示 443 被占用

确认 Steam++ 的本机监听 IP 是 `127.0.0.1`，而不是 `0.0.0.0`。然后按推荐顺序重启。

### 补丁签名找不到

说明客户端版本变了。不要猜偏移。到引用的 patcher 仓库更新签名，或等待其适配。

## 回滚

1. 退出 Antigravity 和 `language_server`。
2. 恢复原始后端。选择与当前版本匹配的备份：

```powershell
$Version = ([version]((Get-Item .\app\Antigravity.exe).VersionInfo.ProductVersion)).ToString(3)
Copy-Item ".\backup\language_server-$Version-original.exe" `
  .\app\resources\bin\language_server.exe -Force
```

3. 删除 hosts 中的 Antigravity 段。
4. 停止 `sni-proxy.js` 和 `hosts-guard.ps1`。
5. 恢复 Steam++ 配置备份 `ProxySettings.json.bak-antigravity`；如果没有该文件，使用最近的 `ProxySettings.json.bak-antigravity-*`。

## 隐私与仓库卫生

本仓库刻意不包含：

- Google 账号、邮箱、Cookie、OAuth token
- 代理订阅、节点地址、节点密码
- 客户端日志、hosts 备份、浏览器配置
- `language_server.exe`、`app.asar` 或其他二进制
- usage-monitor 的语言包和源代码

提交前建议检查：

```powershell
git status
git diff --cached
```

不要提交 `backup/`、`app/`、`proxy/*.log`、`*.exe`、`*.bak*` 和任何带用户目录的路径。

## 引用与致谢

- Usage & Speed Monitor: https://github.com/yuhuan-dev/antigravity-usage-monitor
- Open AG Patcher: https://github.com/trustybird/AvenCores-open-antigravity-patcher
- Open AG Patcher GitLab: https://gitlab.com/avencores/open-antigravity-patcher
- eligibility-antigravity-patcher: https://github.com/QNIX-Dev/eligibility-antigravity-patcher
- Watt Toolkit / Steam++: https://github.com/BeyondDimension/SteamTools

本仓库与上述项目及 Google 无隶属关系。第三方项目的代码、语言包和二进制遵循其各自许可证；再分发前请自行确认许可证义务。

## 免责声明

本仓库只记录本地环境维护和故障复现过程，不构成对任何服务条款的规避建议。请在自己拥有或获授权的环境中使用，并自行承担修改二进制、hosts 和网络配置的风险。
