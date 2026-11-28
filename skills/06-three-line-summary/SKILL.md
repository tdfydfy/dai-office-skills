---
name: three-line-summary
description: 当用户发来三页以上冗长报告、项目总结、调研文档、方案正文，需要给领导或高管看，要求浓缩成三行核心结论并附对应依据时触发本技能。适用触发词：三页压三行、太长不看、给领导汇报摘要、提炼三行结论、压缩成三句话、高层简报。
metadata:
  author: 智有方 (有方)
  repo: dai-office-skills
  tier: 初阶 · 会问（材料＋目标＋锁死格式，单轮直出）
  tools: WorkBuddy / 豆包工作 / 千问办公
  version: "1.0"
---

# 三页材料压成三行结论＋依据（初阶 · 会问）

## 技能定位
领导没有耐心看三页铺垫和背景寒暄。本技能强迫 AI 把一份冗长文档**一次压成 3 行核心结论 ＋ 3 条可追溯原文依据**，只保留“现状判断、核心卡点、需拍板事项”，同时严禁 AI 替你编造原文没写过的漂亮数字。

## 配套参考文件（按需读取）
- **老板视角 4 项压缩铁律与正反例**：见 [`references/compression-rules.md`](references/compression-rules.md)
- **微信 / 邮件两套直接能发的简报骨架**：见 [`templates/exec-brief-template.md`](templates/exec-brief-template.md)
- **故意冗长的 3 页脱敏报告与标准输出对照**：见 [`examples/sample-3page-report.md`](examples/sample-3page-report.md) 与 [`examples/expected-output.md`](examples/expected-output.md)

## 执行步骤（严格单轮直出）

1. **直接扔掉三类废话**（对照 `references/compression-rules.md`）：背景寒暄、过程辛苦描述、空洞四字套话。
2. **锁死三行结论角色分工**：
   - **第 1 行（现状与结果）**：目前做成什么样了、到了哪一步（带原文真实数）；
   - **第 2 行（真正卡点或风险）**：哪一环拖慢或卡住了、影响多大；
   - **第 3 行（需要拍板的事）**：今天希望领导定夺哪一件事（人、钱、时间或方向）。
3. **每行必配 1 条“可追溯原文依据”**：注明出自原文第几页或哪一段的真实事实，方便领导追问时 3 秒翻到原话。
4. **防瞎编红线**：
   - 原文里**没出现过的百分比、预期涨幅、完成时间**，一律不准自己编；
   - 缺关键数时用 `[原文未提及，待补]` 占位；
   - 单行结论严格控制在 **35 字以内**。
5. **输出双格式（任选复制）**：套用 `templates/exec-brief-template.md`，给出一版适合发微信的极简版，以及一版带小标题的邮件简报版。

## 10 秒装完自测
把 `examples/sample-3page-report.md` 贴进新对话，说“领导只看三行，帮我压缩这份材料”，对照 `examples/expected-output.md` 检查是否严格 3 行＋ 3 条依据、单行简洁、且没有编造原文没写过的增长百分比。
