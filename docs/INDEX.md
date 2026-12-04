# 问题与变更索引

这是本仓库所有已处理问题的入口。遇到问题时先在这里按关键词搜索，再打开对应文档。

维护规则见仓库根目录的 `AGENTS.md`。每次排查、修复、验证完成后，必须新增或更新问题文档，并同步更新本索引。

## 目录

| ID | 日期 | 状态 | 类别 | 现象 / 关键词 | 结论 | 详细文档 |
|---|---|---|---|---|---|---|
| AGY-001 | 2026-12-02 | 已修复 | Antigravity | 更新后界面变英文、登录失败、API 地区限制、Steam++ 443 冲突 | 恢复语言包、二进制补丁、SNI 中转和 hosts guard | [文档](issues/2026-12-02-antigravity-update-recovery.md) |
| AGY-002 | 2026-12-02 | 已修复 | Steam++ | Steam++ 占用 443、回退到 444，GitHub/Steam 无法访问 | 443 → 444 本地桥接，Steam++ 监听改到 127.0.0.1 | [文档](issues/2026-12-02-steampp-443-bridge.md) |
| AGY-003 | 2026-12-02 | 已修复 | hosts | hosts 被 Steam++ 覆盖、写入被锁、Antigravity 段丢失 | hosts guard 周期恢复；Steam++ 与 Antigravity 分段共存 | [文档](issues/2026-12-02-hosts-guard.md) |
| GEM-001 | 2026-12-02 | 已修复 | Gemini | Gemini 无法联网、Goog/Gstatic 域名需要走专用代理 | 本地 PAC 服务 18097，Google 域名走 17897 | [文档](issues/2026-12-02-gemini-pac-routing.md) |
| GEM-002 | 2026-12-03 | 已修复 | Gemini | Gemini 再次无法联网、系统 `AutoConfigURL` 为空、直连超时 | Clash Verge 系统代理管理覆盖 PAC；已恢复并加每分钟守护 | [文档](issues/2026-12-03-gemini-pac-cleared.md) |
| GEM-003 | 2026-12-03 | 已修复 | Gemini | 登录自启 VBS 没有及时执行、`ensure.log` 不更新 | VBS 直接拉 PowerShell 不稳定；改为 VBS → cmd → PowerShell | [文档](issues/2026-12-03-gemini-vbs-launch.md) |
| PANEL-001 | 2026-12-03 | 已完成 | 节点面板 | 希望按搜索筛选自动选最快，并用阈值避免频繁切换 | 增加筛选测速、阈值保持、定时监控和设置持久化 | [文档](issues/2026-12-03-node-panel-auto-monitor.md) |
| REVIEW-001 | 2026-12-04 | 已完成 | 仓库质量 | 6 维自检、脚本/文档评分、修复选择 | 修复 P0 编码、hosts 覆盖、SNI 超时和文档索引；架构重构暂缓 | [文档](issues/2026-12-04-repo-self-review.md) |

## 按症状查找

- Antigravity 界面变英文：AGY-001，见 [问题文档](issues/2026-12-02-antigravity-update-recovery.md)
- Antigravity 登录失败或地区不支持：AGY-001
- Antigravity API 返回 `User location is not supported`：AGY-001
- Steam++ 报 443 被占用：AGY-002、AGY-003
- GitHub/Steam 访问失败，Steam++ 监听 444：AGY-002
- hosts 文件被锁或 Antigravity 段消失：AGY-003
- Gemini 打不开、浏览器直连超时：GEM-001、GEM-002
- Gemini 时好时坏、PAC 被清空：GEM-002
- Gemini 自启动脚本没有执行：GEM-003
- 节点面板想自动选择最快但不想频繁切换：PANEL-001

## 问题文档模板

每份问题文档至少包含：

1. 现象
2. 影响范围
3. 排查过程
4. 根因
5. 修复步骤
6. 验证结果
7. 备选方案及取舍
8. 回滚方法
9. 相关文件和路径
10. 时间线

## 最近更新

- 2026-12-04：完成 6 维仓库自检，修复 PS5.1 编码、hosts 覆盖、SNI 超时和文档索引问题，新增 `REVIEW-001`。
- 2026-12-03：新增 Gemini PAC 清空、VBS 启动、节点面板自动监控文档。
- 2026-12-03：建立本索引和仓库维护规则。
