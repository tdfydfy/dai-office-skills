---
name: boss-voice-todo
description: 当用户发来领导/老板/客户的长语音转文字、杂乱口头安排、群里临时派活，希望整理成清晰可执行待办清单时触发本技能。适用触发词：领导语音、老板语音、语音拆待办、听三遍怕漏、把这段话整理成待办、谁办几号前卡在谁。
metadata:
  author: 智有方 (有方)
  repo: dai-office-skills
  tier: 初阶 · 会问
  tools: WorkBuddy / 豆包工作 / 千问办公
  version: "1.1"
---

# 领导长语音拆待办（初阶 · 会问）

## 技能定位
把夹杂寒暄、咳嗽、临时起意、口头禅的领导长语音转文字，**一次性压成“谁办、几号前、卡在谁”的四列可执行待办表**，自动隔离顺嘴提的伪任务、标出同音错字雷区，并附一句直接能发微信的反问确认话术。

## 配套参考文件（按需读取）
- **伪任务与同音字判别标准**：见 [`references/pseudo-task-and-homophone-guide.md`](references/pseudo-task-and-homophone-guide.md)
- **发给不同对象的反问确认话术模板**：见 [`templates/reply-confirmation-templates.md`](templates/reply-confirmation-templates.md)
- **脱敏练手样本与期望对照**：见 [`examples/sample-boss-voice.txt`](examples/sample-boss-voice.txt) 与 [`examples/expected-output.md`](examples/expected-output.md)

## 执行步骤（严格单轮直出）

1. **剔除噪音**：忽略问候、天气、情绪吐槽、背景铺垫与口头禅。
2. **区分“硬待办”与“顺嘴伪任务”**（对照 `references/pseudo-task-and-homophone-guide.md`）：
   - 有明确动作与推进要求的 → 写入主表；
   - 仅顺嘴提及、未安排落地或发牢骚的（如“回头看看”“有空了解一下”“这流程太蠢了”）→ **严禁塞进主表**，单列到第二部分。
3. **锁死四列主表输出**（不得删列或改列名）：

   | 任务内容 | 负责执行人 | 截止时间 | 当前卡点 / 需要谁配合 |
   | :--- | :--- | :--- | :--- |

4. **防瞎猜与同音字提醒**：
   - 原话未说清执行人或截止时间的，对应格子**原样填 `待确认`**，严禁按常识脑补（不准自行写“尽快”“本周五”）；
   - 语音转文字常见同音姓氏/部门/数字（如“章总/张总”“小陈/小程”“已/以”），在对应词后加注 `(请核对同音字)`。
5. **生成 1 句反问确认话术**：若主表出现 `待确认` 项，参考 `templates/reply-confirmation-templates.md` 拼出 1 句可直接发微信的确认话术（默认直属领导口吻；若用户指明是大老板或平级同事则切换对应模板）。

## 固定输出格式
1. **一、明确待办清单**（四列 Markdown 表格）
2. **二、疑似顺嘴提及（AI 未列入主表，请自行决定是否立项）**
3. **三、发给领导的 1 句确认话术**（存在 `待确认` 时输出）
4. **四、30 秒人工必核提醒**（只点出本段里真需要核的人名/数字/伪任务）

## 10 秒装完自测
把本目录 `examples/sample-boss-voice.txt` 复制发进新对话，对比 `examples/expected-output.md` 检查四列、`待确认`、同音字提示和伪任务隔离是否全部命中。
