# 仓库维护规则

本仓库既是脚本集合，也是故障知识库。任何一次排查、修复或重要配置变更，都必须留下可检索的文档。

## 强制流程

每次处理问题并完成验证后：

1. 在 `docs/issues/` 新增一份问题文档，文件名为：

   ```text
   YYYY-MM-DD-短横线英文主题.md
   ```

2. 更新 `docs/INDEX.md`，补充：
   - ID
   - 日期
   - 类别
   - 现象和关键词
   - 结论
   - 文档链接

3. 在 `docs/WORKLOG.md` 追加本轮变更摘要。详细过程放在问题文档里，WORKLOG 只保留时间线。

4. 如果出现多个可行方案，必须写“备选方案”表：
   - 方案
   - 优点
   - 缺点
   - 是否采用
   - 未采用原因

5. 记录验证命令和实际结果，不要只写“已修复”。

6. 记录回滚方法。

7. 提交并推送到 GitHub。只暂存本次修改的文件，不要使用 `git add .`：

   ```powershell
   git status --short
   git diff --stat
   git add path1 path2   # 替换为本次实际修改的文件，不要用 git add .
   git diff --cached --stat
   git diff --cached
   git commit -m "docs: record <问题简述>"
   git push
   ```

   提交前检查暂存区，确认没有账号、Cookie、令牌、订阅、真实节点、日志、二进制或密钥。可选用 `gitleaks` / GitHub secret scanning。

   如果 `gh` / `git` 被 Steam++ 的本地 TLS 证书影响，使用专用代理：

   ```powershell
   $env:HTTPS_PROXY = 'http://127.0.0.1:17897'
   $env:HTTP_PROXY = 'http://127.0.0.1:17897'
   ```

## 问题文档模板

```markdown
# 标题

- ID：
- 日期：
- 状态：
- 最后验证：
- 关键词：
- 相关：

## 现象

## 影响范围

## 排查过程

## 根因

## 修复

## 验证

## 备选方案

| 方案 | 优点 | 缺点 | 是否采用 | 未采用原因 |
|---|---|---|---|---|

## 回滚

## 相关文件

## 时间线
```

## 分类前缀

| 前缀 | 范围 |
|---|---|
| `AGY` | Antigravity 客户端、登录、汉化、SNI、hosts |
| `GEM` | Gemini、PAC、Google 路由 |
| `PANEL` | 节点面板、测速、自动切换 |
| `STEAM` | Steam++、端口、hosts 共存 |
| `ENV` | Windows、PowerShell、计划任务、编码 |

## 写作要求

- 使用简体中文
- 命令、路径、错误码保持原文
- 不要写“应该可以”，写实际验证结果
- 不确定的根因要标明“高度怀疑”并列出证据
- 不要提交账号、邮箱、订阅、节点列表、日志、二进制和密钥
- 文档中的用户目录统一写 `<用户>`，不要写真实用户名
- 公开仓库只保留可复用的方法和脱敏路径

## 代码修改规则

- 只改与当前问题相关的文件
- 修改前备份到 `.bak-YYYYMMDD-主题`
- 优先使用签名、特征或动态检测，不写死版本相关偏移
- 不要在未确认的情况下关闭 Steam++、Antigravity、代理或用户正在使用的程序
- 修改系统设置前先记录原值，并在文档中写回滚命令

## 同步目标

- 本地仓库：`F:\Agent_Work\agy-maintenance-kit`
- GitHub：`https://github.com/Star2121-1/agy-maintenance-kit`
- 分支：`main`
