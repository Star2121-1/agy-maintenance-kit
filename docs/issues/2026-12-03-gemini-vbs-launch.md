# Gemini 自启动 VBS 不能可靠拉起 PowerShell

- 日期：2026-12-03
- 状态：已修复
- 关键词：Gemini、VBS、WScript.Shell、PowerShell、自启动、ensure.log
- 相关：`GEM-001`、`GEM-002`

## 现象

Gemini 的登录自启动项存在于：

```text
HKCU\Software\Microsoft\Windows\CurrentVersion\Run
```

值为：

```text
C:\Windows\System32\wscript.exe "E:\Gemini\Ensure-GeminiProxy.vbs"
```

但重新登录或手动执行 VBS 后，`E:\Gemini\ensure.log` 没有立即出现新的 `ensure requested` 记录。PAC 因此没有被及时恢复。

## 影响范围

- Gemini PAC 不能在登录后自动恢复
- `Start-Proxy.ps1` 可能没有按预期执行
- Gemini 桌面端和网页可能表现为“代理没开”或“无法联网”

## 排查过程

### 1. 确认 VBS 内容

原内容：

```vbscript
Option Explicit
Dim sh
Set sh = CreateObject("WScript.Shell")
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -File ""E:\Gemini\Ensure-GeminiProxy.ps1""", 0, False
```

文件本身没有 BOM，语法也没有明显问题。

### 2. 检查 VBS 编码

```powershell
Format-Hex 'E:\Gemini\Ensure-GeminiProxy.vbs'
```

确认开头是 ASCII：

```text
4F 70 74 69 6F 6E 20 45 78 70 6C 69 63 69 74 0D 0A
Option Explicit
```

排除了之前 UTF-8 BOM 导致 `800A0408` 的问题。

### 3. 测试 WScript.Shell 启动其他程序

测试 VBS：

```vbscript
CreateObject("WScript.Shell").Run "cmd.exe /c echo ok>E:\Gemini\vbs-test2.txt", 0, False
```

结果：文件正常生成。

说明 `WScript.Shell.Run` 本身可用。

### 4. 测试直接启动 PowerShell

测试 VBS：

```vbscript
CreateObject("WScript.Shell").Run "powershell.exe -NoProfile -Command ""Set-Content -Path 'E:\Gemini\vbs-test.txt' -Value ok""", 0, False
```

结果：等待数秒后文件仍未生成。

也测试过 PowerShell 全路径：

```text
C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe
```

同样失败。

### 5. 测试 cmd 中转

测试 VBS：

```vbscript
CreateObject("WScript.Shell").Run "cmd.exe /c ""C:\...\vbs-ps.cmd""", 0, False
```

其中 `.cmd` 内容：

```bat
@echo off
powershell.exe -NoProfile -Command "Set-Content -Path 'E:\Gemini\vbs-test6.txt' -Value ok" > "E:\Gemini\ps-out.txt" 2>&1
```

结果：文件正常生成，PowerShell 通过 cmd 中转可以执行。

## 根因

在当前 Windows 环境中，**VBS 直接通过 `WScript.Shell.Run` 拉起 `powershell.exe` 不稳定**；同样的 PowerShell 命令经过 `cmd.exe /c` 中转则可以正常执行。

具体是安全软件、系统策略还是 PowerShell 启动路径导致，当前没有继续深挖。对当前维护目标来说，使用稳定的 cmd 中转即可。

## 修复

新增：

```text
E:\Gemini\Ensure-GeminiProxy.cmd
```

内容：

```bat
@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "E:\Gemini\Ensure-GeminiProxy.ps1"
```

VBS 改为：

```vbscript
Option Explicit
Dim sh
Set sh = CreateObject("WScript.Shell")
sh.Run "cmd.exe /c ""E:\Gemini\Ensure-GeminiProxy.cmd""", 0, False
```

## 验证

手动执行：

```powershell
cscript.exe //nologo 'E:\Gemini\Ensure-GeminiProxy.vbs'
```

等待数秒后 `ensure.log` 新增：

```text
=== ensure requested ===
proxy ready
PAC port already listening
system PAC already set
Gemini already running or executable missing
```

PAC 同时保持为：

```text
http://127.0.0.1:18097/gemini-proxy.pac
```

## 备选方案

| 方案 | 优点 | 缺点 | 是否采用 |
|---|---|---|---|
| VBS 直接启动 PowerShell | 结构最简单 | 当前环境不稳定，可能延迟或不执行 | 未采用 |
| VBS → cmd → PowerShell | 实测稳定，保留 VBS 入口 | 多一个 `.cmd` 文件 | 已采用 |
| 计划任务直接启动 PowerShell | 不依赖 VBS | 需要单独维护任务；当前已有 PAC 守护任务 | 部分采用 |
| 把命令写进 VBS 的 `Exec` | 可拿退出码 | 仍需依赖 PowerShell 启动路径 | 未采用 |
| 改成常驻服务 | 最可靠 | 维护成本过高，不适合当前场景 | 未采用 |

## 回滚

如果必须回滚：

```vbscript
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -File ""E:\Gemini\Ensure-GeminiProxy.ps1""", 0, False
```

并删除：

```text
E:\Gemini\Ensure-GeminiProxy.cmd
```

不建议回滚；当前环境直接启动 PowerShell 不可靠。

## 相关文件

- `E:\Gemini\Ensure-GeminiProxy.vbs`
- `E:\Gemini\Ensure-GeminiProxy.cmd`
- `E:\Gemini\Ensure-GeminiProxy.ps1`
- `E:\Gemini\ensure.log`
- `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`

## 时间线

```text
2026-12-03 23:03  手动 cscript 执行 VBS，未立即写日志
2026-12-03 23:05  测试 VBS 直接启动 PowerShell，失败
2026-12-03 23:06  测试 VBS -> cmd -> PowerShell，成功
2026-12-03 23:07  修改 VBS 并验证 ensure.log 正常新增
```
