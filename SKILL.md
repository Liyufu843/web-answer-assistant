---
name: web-answer-assistant
display_name: 网页做题助手
description: 网页做题助手。网页做题/网页答题的工作流。用于超星「思辩擂台」辩论、iTEST 试题作答、聊天式情境对话等网页作答任务：用 UI Automation 增量读取浏览器里的题目或对方新回复（只输出新增文本），生成回答后用 SendInput 模拟键盘把答案敲回网页。触发词：网页做题、网页答题、思辩擂台、iTEST、把答案打在网页上、回了、发了、读页面。
---

# 网页做题助手

把「读网页题目 → 生成回答 → 敲进网页」流程脚本化，**每轮只读新增文本**，省 token。

## 文件位置

- 状态与文本目录：`%LOCALAPPDATA%\WebAnswerAssistant`（本机即 `C:\Users\Lenovo\AppData\Local\WebAnswerAssistant`）
  - `latest.txt` —— 本次新增的页面文本（**只读这个**）
  - `next_answer.txt` —— 要敲进网页的答案（你写到这里）
  - `snapshot.txt` —— 页面全文快照（脚本自己维护，不要读）
- 脚本：`scripts\page_read.ps1`、`scripts\send_answer.ps1`（= 本 skill 基础目录 + `\scripts\...`；skill 工具返回的 Base directory 即此目录）

## 每轮流程

1. 用户说「回了 / 发了 / 新题」→ 运行（PowerShell 5.1）：

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File "<base>\scripts\page_read.ps1"
   ```

   输出 `READ ok | title=... | new_chars=...`，并把新增文本写进 `latest.txt`。
   多浏览器窗口时用 `-Browser chrome` 或 `-Browser msedge`；换新题可加 `-Reset`。

2. **只读 `latest.txt`**（不要重读整页，也不要手动 dump 整页 UIA 文本）。

3. 起草回答 → 写入 `%LOCALAPPDATA%\WebAnswerAssistant\next_answer.txt`（UTF-8）。
   只向用户报告字数 + 开头一句，不全文复述（除非用户要求预览）。

4. 用户回「发」→ 运行：

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File "<base>\scripts\send_answer.ps1" -Submit   # 辩论/聊天：末尾回车发送
   powershell -NoProfile -ExecutionPolicy Bypass -File "<base>\scripts\send_answer.ps1"            # iTEST 等文本框：只填不提交
   ```

   输出 `SENT ok=... | chars=... | box_after=... | exact=...`。

5. 只回一行确认。

## 规则

- **绝不整页 dump**；只用 page_read 的增量输出。
- 脚本自动找 Chrome/Edge 窗口和输入框（自动排除地址栏）。
- **不要点「交卷」/提交试卷**，除非用户明确要求。
- 页面没变化时 page_read 输出 `NO_CHANGE`。
- 需要清空输入框再敲：`send_answer.ps1 -Clear`。
- iTEST 这类长文本框不要按回车（不要 `-Submit`）。
- 每轮只读 `latest.txt`；`snapshot.txt` 不用读。
