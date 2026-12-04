# 仓库 6 维自检与修复选择

- ID：REVIEW-001
- 日期：2026-12-04
- 状态：已完成
- 最后验证：2026-12-04
- 关键词：子智能体、代码审查、文档审查、评分、hosts、编码、SNI、备份、回滚
- 相关：AGY-001、AGY-003、STEAM、GEM-001、GEM-002、PANEL-001

## 背景

用户要求派出 5 个以上子智能体，对仓库全部脚本和文档做一次自检，给出评分和修改建议，再由主流程整理并选择修改。

本次审查只读，未启动或停止 Antigravity、Steam++、代理和 Gemini 相关任务。

## 审查方法

- 安全/隐私
- PowerShell 脚本
- Python / Node.js 脚本
- 文档准确性
- 架构与运维
- 可维护性与易用性

共派出 6 个子智能体。安全审查第一次返回空结果，已重跑补齐；其余 5 份报告保留原始评分和问题清单。

## 评分汇总

| 维度 | 评分 | 主要结论 |
|---|---|---|
| 安全/隐私 | 6/10 | 未发现凭据泄露；hosts 覆盖、无确认强杀、SNI 无白名单是主要风险 |
| PowerShell | 4/10 | `Post-Update.ps1` 在 PS5.1 下解析失败；hosts 读失败可能被当成空文件 |
| Python / JS | 6/10 | SNI 15 秒超时未清除；SOCKS5 边界检查不足；补丁备份校验不足 |
| 文档准确性 | 7/10 | 索引链接错误；强杀行为未警告；备份覆盖语义不一致 |
| 架构/运维 | 4/10 | 启动链非事务性；健康检查不足；guard 不监控 SNI；退出无清理 |
| 可维护性/易用性 | 5/10 | 索引/模板缺状态字段；`git add .`；回滚分散；上手路径过长 |

综合均分约 **5.3/10**。这不是“仓库不可用”，而是“能跑，但边界条件、可回滚性和公开使用安全性还不够”。

## 主要发现

### P0

- `Post-Update.ps1` 保存为 UTF-8 无 BOM，PS5.1 按 ANSI 解析中文 `'简体中文'` 后报 6 个语法错误；PowerShell 7 正常。

### P1

- `Start-Antigravity.ps1` 读取 hosts 失败时把内容设为 `''`，随后整文件写回，可能清空其他 hosts 条目。
- `sni-proxy.js` 的 SOCKS 握手 15 秒 timeout 在成功后未清除，空闲隧道会被误杀。
- `Set-SteamPP-Coexist.ps1` 每次都覆盖 `.bak-antigravity`，重复运行会丢失原始备份。
- `docs/INDEX.md` 的 AGY-001 指向 `WORKLOG.md`，没有链接实际 issue 文档。
- `Start-Antigravity.ps1` 先改 hosts、起代理、强杀客户端，最后才校验 exe；失败时缺少回滚。
- `hosts-guard.ps1` 不监控 `127.0.0.2:443` 和 `127.0.0.1:17897`。

### P2 / P3

- SNI 代理对任意 SNI 都转发，没有域名白名单。
- SOCKS5 `ATYP=3` 时未先确认 `buf[4]` 存在。
- SNI 解析前没有客户端读取超时。
- IPv4 443 绑定失败时，进程可能只保留 IPv6 监听，启动脚本却以为成功。
- `patch-language-server.py` 备份只在不存在时创建，校验失败不回滚；备份目录为空字符串时会报错。
- Steam++ 桥接缺少连接超时和双向关闭传播。
- `AGENTS.md` 使用 `git add .`，提交前没有暂存区检查。
- 问题文档模板缺少 ID、最后验证时间和“未采用原因”列。
- README 未显著警告启动会强杀 Antigravity / `language_server`。
- 回滚命令硬编码 `language_server-2.37.0-original.exe`。
- 启动器缺少完整事务和统一回滚；README 过长，缺少快速健康检查和停止脚本。

## 本次选择的修改

### 已实施

1. `Post-Update.ps1` 转为 UTF-8 with BOM，PS5.1 解析通过。
2. `Start-Antigravity.ps1`：
   - hosts 读取失败立即中止。
   - 写前备份到 `proxy\hosts-backups\`。
   - 写后回读校验。
   - PID 文件仅在命令行匹配 `hosts-guard.ps1` 时结束旧进程。
   - 启动前校验 `Antigravity.exe` 和 `127.0.0.1:17897`。
   - 启动 SNI 后检查 `127.0.0.2:443`；失败时恢复 hosts 备份。
   - 强杀前写日志。
3. `hosts-guard.ps1`：写前备份、写后回读校验。
4. `sni-proxy.js`：
   - SOCKS 握手成功后 `setTimeout(0)`。
   - 补充 SOCKS5 `ATYP=3` 长度检查。
   - 增加客户端 SNI 读取超时。
   - IPv4 443 绑定失败时直接退出。
   - 增加 9 个 Google 域名白名单。
5. `Set-SteamPP-Coexist.ps1`：保留首次 `.bak-antigravity`，后续使用时间戳备份；写前校验 JSON。
6. `patch-language-server.py`：修复空目录名；校验备份大小/哈希；校验失败自动恢复备份；拒绝备份路径等于目标文件。
7. `steampp-port-bridge.js`：增加上游连接超时，成功后清除；补齐双向关闭传播。
8. 文档：修正 AGY-001 链接，新增 AGY-003 独立文档和本审查文档；更新 AGENTS 流程/模板；README 增加安全警告、强杀提示、动态版本回滚和备份语义。

### 暂缓

- 将启动流程重构为完整事务（预检 → 变更 → 健康检查 → 失败回滚）。
- 统一 hosts 管理器，接管 Steam++、Antigravity 和其他工具。
- 把脚本安装到受保护目录，拆分最小权限 hosts helper，校验签名/哈希。
- 给 Gemini PAC Guard 增加 ACL、签名和更严格的日志策略。
- 对全历史运行 `gitleaks` 并开启 GitHub secret scanning。
- 拆分 500 行 README 为快速开始、运维、回滚三个文档。

暂缓原因：这些改动会改变用户现有启动方式或需要提权/签名基础设施，不适合在本次自检中一次性合并。

## 验证

```powershell
# PowerShell 5.1 和 7 Parser
powershell.exe -NoProfile -Command "<Parser 检查>"
# 结果：5 个 .ps1 均为 errors=0

node --check sni-proxy.js
node --check steampp-port-bridge.js
# 结果：通过

python -m py_compile patch-language-server.py
python patch-language-server.py
python patch-language-server.py foo foo
# 结果：编译通过；无参数返回 usage；相同路径返回拒绝
```

补充验证：

- 用临时构造的二进制测试补丁脚本：首次返回 0 并创建备份，第二次输出 `already patched`，补丁字节为 `C6 40 08 01 90 90`。
- `Start-Antigravity.ps1` 的 9 个域名与 `sni-proxy.js` 白名单逐项比对，差异为 0。
- 文档相对链接检查 13 个文件，缺失链接 0。
- 敏感信息扫描只命中“不要提交 Cookie/token”等说明文字。

本次未重启 Antigravity，也未执行会结束进程的脚本；运行态行为沿用 2026-12-02 / 2026-12-03 的验证结果，新增加固逻辑待下次启动复核。

## 备选方案

| 方案 | 优点 | 缺点 | 是否采用 | 未采用原因 |
|---|---|---|---|---|
| 全量重构启动器 | 事务性最好 | 改动大，回归面广 | 否 | 当前先修 P0/P1 |
| 只修文档 | 风险最低 | 代码风险仍在 | 否 | 不能消除 hosts/超时问题 |
| 定向修复 P0/P1 + 文档同步 | 风险可控，收益高 | 架构问题仍在 | 是 | 本轮采用 |
| 统一 hosts 管理器 | 根治多进程写冲突 | 需要接管第三方工具 | 否 | 后续评估 |

## 回滚

- 代码回滚：`git revert <本次提交>`。
- hosts 回滚：使用 `proxy\hosts-backups\` 最近备份，或删除 `# antigravity-sni-proxy` 段。
- Steam++ 回滚：恢复 `ProxySettings.json.bak-antigravity` 或最近的 `ProxySettings.json.bak-antigravity-*`。
- 本次审查没有修改系统 hosts、Steam++ 配置或计划任务，因此不需要系统级回滚。

## 相关文件

- `Post-Update.ps1`
- `Start-Antigravity.ps1`
- `hosts-guard.ps1`
- `Set-SteamPP-Coexist.ps1`
- `patch-language-server.py`
- `sni-proxy.js`
- `steampp-port-bridge.js`
- `AGENTS.md`
- `README.md`
- `docs/INDEX.md`
- `docs/TROUBLESHOOTING.md`
- `docs/issues/2026-12-02-hosts-guard.md`

## 时间线

- 2026-12-04：派出 6 个子智能体做只读审查；安全审查重跑。
- 2026-12-04：汇总 6 维评分，选择 P0/P1 定向修复。
- 2026-12-04：完成脚本加固、文档修正和静态验证。
