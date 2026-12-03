# 节点面板：按搜索筛选自动选最快与阈值监控

- 日期：2026-12-03
- 状态：已完成并验证
- 关键词：节点面板、9097、自动选最快、阈值、延迟、日本节点、localStorage
- 相关：AGY-001、AGY-002

## 背景

Antigravity 使用的专用 mihomo 控制端口：

```text
http://127.0.0.1:9097
```

自建节点面板文件：

```text
E:\Antigravity\proxy\ui\index.html
```

原面板可以搜索节点、测速和手动切换，但缺少：

- 只对当前搜索结果测速
- 自动选择筛选结果中最快的节点
- 用阈值避免“谁快就立刻切谁”
- 定时重复检测
- 记住搜索词和参数

## 需求

1. 搜索框输入 `日本` 后，只处理当前筛选出的节点
2. 一键选择筛选结果中最快的节点
3. 可开启自动监控，按间隔重复测速
4. 当前节点延迟低于阈值时保持，不因别的节点更快就频繁切换
5. 当前节点超过阈值、测速失败或不在筛选结果中时才切换
6. 阈值和间隔允许用户输入并持久化

## 实现

### 页面控件

新增或使用以下元素：

| 元素 | 作用 |
|---|---|
| `#search` | 搜索筛选 |
| `#autoBtn` | 一次性选择当前筛选结果最快节点 |
| `#autoModeBtn` | 开启/关闭自动监控 |
| `#threshold` | 延迟阈值，默认 `500 ms` |
| `#interval` | 检测间隔，默认 `60 s` |
| `#testBtn` | 全部测速 |
| `#sortBtn` | 按延迟排序 |
| `#refreshBtn` | 刷新节点和当前选择 |

### 核心状态

```javascript
state.testedNames
state.auto = {
  enabled: false,
  timer: null
}
```

### 主要函数

| 函数 | 作用 |
|---|---|
| `visibleNodes()` | 返回当前搜索筛选后的节点 |
| `testNames(names)` | 对指定节点列表并发测速 |
| `mapLimit(items, limit, fn)` | 控制测速并发数 |
| `putNode(name)` | 调用 mihomo API 切换 `PROXY` 组 |
| `autoBest()` | 在筛选结果中选择最快节点 |
| `autoTick()` | 自动监控的一次完整检测 |
| `setAutoEnabled(enabled, silent)` | 开关自动监控 |
| `scheduleAuto()` | 安排下一次检测 |
| `saveSettings()` | 写入 localStorage |

### 自动选择逻辑

```text
1. 取得当前搜索筛选后的节点列表
2. 测速筛选列表
3. 如果当前节点不在筛选列表：切到筛选结果最快
4. 如果当前节点测速失败：切到筛选结果最快
5. 如果当前节点延迟 <= 阈值：保持当前节点
6. 如果当前节点延迟 > 阈值：
   - 当前节点已经是最快：保持
   - 否则切到筛选结果最快
```

### 设置持久化

localStorage key：

```text
agy-node-panel-settings-v1
```

保存：

- `threshold`
- `interval`
- `query`
- `auto`

### 缓存刷新

`E:\Antigravity\proxy\Open-NodePanel.ps1` 已改为打开：

```text
http://127.0.0.1:9097/ui/?v=3
```

避免浏览器继续使用旧页面。

## 验证

### 筛选

搜索 `日本`：

```text
筛选 18/140
```

只显示日本相关节点。

### 一次性选最快

点击“选最快（筛选）”后：

```text
已测 18 · 可用 11
已选择当前筛选最快：<日本节点>（152 ms）
```

### 自动监控保持

阈值 `500 ms`，当前节点 `178 ms`：

```text
自动：保持当前节点（178ms ≤ 500ms）
```

没有因为其他节点更快而切换。

### 阈值触发

阈值改为 `100 ms` 后：

```text
自动：当前节点已是最快（162ms）
```

说明超过阈值时会重新评估；如果当前节点仍是最快，则保持，避免无意义切换。

### 持久化

刷新页面后：

```text
autoMode = 自动监控：关
threshold = 500
interval = 60
query = 日本
```

设置正常保留。

## 备选方案

| 方案 | 优点 | 缺点 | 是否采用 |
|---|---|---|---|
| 只测当前筛选结果 | 快，符合“只看日本”需求 | 不会发现筛选外更快的节点 | 已采用 |
| 每次测全部节点再筛 | 全局最优 | 140 个节点耗时长，容易超时 | 未采用 |
| 始终切最快 | 延迟最低 | 节点频繁变化，连接不稳定 | 未采用 |
| 阈值内保持 | 稳定，减少切换 | 可能不是绝对最快 | 已采用 |
| 使用 mihomo 组测速 | 实现简单 | 不能只测搜索结果，粒度粗 | 未采用 |
| 单独后端服务 | 能力强 | 增加进程和维护成本 | 未采用 |

## 回滚

修改前备份：

```text
E:\Antigravity\proxy\ui\index.html.bak-20261203-auto
```

回滚：

```powershell
Copy-Item 'E:\Antigravity\proxy\ui\index.html.bak-20261203-auto' `
  'E:\Antigravity\proxy\ui\index.html' -Force
```

如果只想关闭自动监控：

1. 打开面板
2. 点击“自动监控：关”
3. 阈值恢复 `500`
4. 间隔恢复 `60`
5. 刷新页面确认设置

## 相关文件

- `E:\Antigravity\proxy\ui\index.html`
- `E:\Antigravity\proxy\ui\index.html.bak-20261203-auto`
- `E:\Antigravity\proxy\Open-NodePanel.ps1`
- `E:\Antigravity\proxy\Open-NodePanel.vbs`
- `E:\Antigravity\proxy\config.yaml`
- `E:\Antigravity\UPDATE-RECOVERY.md`
- `E:\Antigravity\WORKLOG-2026-12-02.md`

## 注意

- 空搜索时自动监控会测全部节点，建议先输入搜索词
- 节点名称和延迟会随网络变化，不应写死
- 公开仓库不要提交节点订阅、账号、日志或真实节点列表
