# 网页做题助手

一个给 DeepSeek Harness（DSH）用的 Agent Skill：把「读网页题目 → 生成回答 → 敲进网页」这条网页做题工作流脚本化。

适用于：
- 超星「思辩擂台」辩论（正方/反方立论、反驳、总结）
- iTEST 智能测评云平台试题作答（如翻译题）
- 聊天式情境对话（如「大一新生的困惑」）

## 解决的问题

以前每轮要「整页 dump → 读全文 → 写稿 → 手动敲字」，页面历史越读越长，token 消耗大。这个 skill 把机械部分交给脚本：

- `scripts/page_read.ps1`：UI Automation 抓当前页面文本，与上次快照做行级 diff，**只输出新增文本**（写到 `latest.txt`）。
- `scripts/send_answer.ps1`：自动找浏览器窗口和输入框，用 `SendInput`（KEYEVENTF_UNICODE）**逐字模拟键盘敲入**，支持末尾回车提交，并读回输入框做校验。

## 安装

把本目录放到 DSH 的 skills 目录下（本机为 `C:\Users\Lenovo\.dsh\skills\网页做题助手`），重启或刷新后即可在可用技能里看到「网页做题助手」。

需要 Windows + PowerShell 5.1（自带 UI Automation）。

## 文件

```
网页做题助手/
├── SKILL.md                  # skill 主文件（给 Agent 的说明书）
├── README.md                 # 本文件
└── scripts/
    ├── _common.ps1           # 公共函数：找浏览器窗口、取 Document 文本、SendInput 封装
    ├── page_read.ps1         # 增量读取页面（只输出新增）
    └── send_answer.ps1       # 把文本模拟键入到网页输入框
```

状态/文本目录：`%LOCALAPPDATA%\WebAnswerAssistant\`
- `latest.txt`：本次新增页面文本（Agent 只读这个）
- `next_answer.txt`：想敲进网页的答案
- `snapshot.txt`：上次页面全文快照（脚本自动维护）
- `last_browser.txt`：上次用的浏览器进程 id

## 手动使用

```powershell
# 1) 读页面新增内容
powershell -NoProfile -ExecutionPolicy Bypass -File "C:\Users\Lenovo\.dsh\skills\网页做题助手\scripts\page_read.ps1"
#   可加 -Browser chrome / -Browser msedge；新题可加 -Reset

# 2) 查看新增文本
notepad "$env:LOCALAPPDATA\WebAnswerAssistant\latest.txt"

# 3) 把答案写到 next_answer.txt（UTF-8）后敲进网页
powershell -NoProfile -ExecutionPolicy Bypass -File "C:\Users\Lenovo\.dsh\skills\网页做题助手\scripts\send_answer.ps1" -Submit   # 辩论/聊天：回车发送
powershell -NoProfile -ExecutionPolicy Bypass -File "C:\Users\Lenovo\.dsh\skills\网页做题助手\scripts\send_answer.ps1"            # iTEST 文本框：只填不发送
```

## 常用参数

| 脚本 | 参数 | 说明 |
|---|---|---|
| page_read.ps1 | `-Browser auto\|chrome\|msedge` | 指定浏览器（默认自动，按窗口标题关键词+上次使用选择） |
| page_read.ps1 | `-Reset` | 忽略旧快照，把整页当新文本输出 |
| page_read.ps1 | `-MaxChars 4000` | 终端输出上限（完整文本在 latest.txt） |
| send_answer.ps1 | `-TextFile <path>` | 指定文本文件（默认 next_answer.txt） |
| send_answer.ps1 | `-Submit` | 打完字后按回车（辩论/聊天发送） |
| send_answer.ps1 | `-Clear` | 先全选删除清空输入框 |
| send_answer.ps1 | `-DelayMs 12` | 每字符间隔毫秒 |

## 在 DSH 里怎么用

在对话里说一声，例如：

- “用网页做题助手读一下页面，生成反驳”
- “回了”（让 Agent 跑 page_read）
- “发”（让 Agent 跑 send_answer）

Agent 会按 SKILL.md 的流程：`page_read → 读 latest.txt → 起草 → 写 next_answer.txt → send_answer`。

## 注意

- 发送前请确认浏览器处于前台，且页面输入框没被弹窗遮挡。
- 脚本不会点击「交卷」；需要交卷请自己来或明确指示。
- 逐字键入约 12ms/字符；1000 字约 15 秒。
