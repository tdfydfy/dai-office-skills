---
name: weekly-report-from-chat
description: 当用户发来微信合并转发聊天记录、飞书群聊碎片、零散工作日志或会议纪要，希望快速整理成职场周报、统计本周时间账或对比上周计划完成度时触发本技能。适用触发词：聊天记录变周报、写周报、整理本周工作、时间账、合并转发做周报、周报去AI味。
metadata:
  author: 智有方 (有方)
  repo: dai-office-skills
  tier: 初阶 · 会问
  tools: WorkBuddy / 豆包工作 / 千问办公
  version: "1.1"
---

# 碎聊天变周报 ＋ 时间账（初阶 · 会问）

## 技能定位
直接吃进微信/飞书一周原始碎聊天与零散日志，一次产出 **带来源日期的四段人话周报 ＋ 本周时间账 ＋ 上周计划对照**，并用黑名单强力去掉油腻汇报腔、把群里吐槽与未定方案挡在门外。

## 配套参考文件（执行前务必对照）
- **去 AI 汇报腔禁用词黑名单**：见 [`references/de-ai-flavor-wordbank.md`](references/de-ai-flavor-wordbank.md)
- **聊天变周报 6 大社死雷区**：见 [`references/social-death-traps.md`](references/social-death-traps.md)
- **标准周报三合一输出骨架**：见 [`templates/weekly-report-template.md`](templates/weekly-report-template.md)
- **脱敏练手样本与期望对照**：见 [`examples/sample-week-chat.txt`](examples/sample-week-chat.txt) 与 [`examples/expected-output.md`](examples/expected-output.md)

## 执行步骤

1. **先扫隐私与脱敏**：若原文含真实手机号、身份证号、银行卡号、未脱敏底价，在开头用 1 句话提醒用户脱敏，输出中自动以 `A公司 / 王客户` 替代敏感标识。
2. **按四段结构输出人话周报**（套用 `templates/weekly-report-template.md`）：
   - 仅归纳原记录里**确实发生过的事**，每条末尾必须标来源日期 `[M月D日]`；
   - 严禁出现 `references/de-ai-flavor-wordbank.md` 里的禁用汇报腔；
   - 原始记录没写“下周计划”的，明确标 `待本人补充`，不替用户瞎编宏大目标。
3. **自动生成《本周时间账》**：按事项归类统计出现频次与时间占比，列成简表，帮用户看清“钱和精力到底耗在哪件事上”。
4. **上周计划对照（如输入含上周周报）**：输出“已完成 / 未动（含卡点）/ 计划外临时插单”三栏表。
5. **拉出《发前 30 秒防社死核查》**（对照 `references/social-death-traps.md`）：
   - 明确列出已被过滤掉的情绪吐槽句（绝不改写成“提出优化建议”）；
   - 明确标出仍处于“讨论中/待定”的方案（绝不写成“已确定采用”）；
   - 标出需人工再扫一眼的人名、金额与日期。

## 10 秒装完自测
把 `examples/sample-week-chat.txt` 复制发进新对话，对照 `examples/expected-output.md` 验真：看吐槽有没有被误写进结论、汇报腔有没有清干净、时间账与上周对照全不全。
