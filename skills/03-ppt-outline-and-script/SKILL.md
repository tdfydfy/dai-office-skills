---
name: ppt-outline-and-script
description: 当用户需要制作汇报PPT、方案PPT、复盘PPT、竞品调研PPT，或发来Word草稿/项目想法/长文希望快速出PPT逻辑大纲、每页结论和上台口播稿时触发本技能。适用触发词：做PPT、PPT大纲、12页PPT、汇报PPT、PPT一键生成、PPT口播稿、明天要上会。
metadata:
  author: 智有方 (有方)
  repo: dai-office-skills
  tier: 初阶 · 会问（先锁逻辑骨架再出片，省额度不返工）
  tools: WorkBuddy / 豆包工作 / 千问办公
  version: "1.1"
---

# 12 页汇报 PPT 逻辑大纲 ＋ 上台口播（防假大空版）

## 技能定位
拒绝“一句话盲生花哨废片”。本技能只死磕最值钱、最省免费额度的第一步：**吃透你的粗糙草稿，按汇报场景自动套用黄金结构，先交出每一页带“完整结论标题＋3条要点＋图表建议＋上台口播”的骨架**，等你花 2 分钟改完，再一键交给豆包工作 / 千问办公 / WorkBuddy 出原生可编辑 PPT。

## 配套参考文件（按需读取）
- **4 大高频职场汇报结构预设**：见 [`references/slide-archetypes.md`](references/slide-archetypes.md)
- **内容与版式/图表速查表**：见 [`references/visual-layout-cookbook.md`](references/visual-layout-cookbook.md)
- **定稿后喂给三件套一键出片衔接指令**：见 [`templates/handoff-to-deck-prompt.md`](templates/handoff-to-deck-prompt.md)
- **脱敏练手草稿与期望样板**：见 [`examples/sample-project-draft.md`](examples/sample-project-draft.md) 与 [`examples/expected-outline-sample.md`](examples/expected-outline-sample.md)

## 执行步骤

1. **自动匹配汇报结构**：根据用户草稿类型，从 `references/slide-archetypes.md` 选用最贴合的页序骨架（默认 12 页方案上会型，除非用户指定页数或场景）。
2. **逐页输出四个锁死模块**：
   - **页标题（必须是一句带观点的完整结论，严禁“项目背景/现状分析”这类名词空标题）**
   - **页面核心要点**：严格 ≤ 3 条，每条 ≤ 20 字（杜绝把 Word 大段贴进幻灯片）
   - **建议版式与图表**：从 `references/visual-layout-cookbook.md` 挑最易看懂的布局
   - **上台口播稿**：60~90 字自然大白话（像真人站在会议室讲，禁止书面播音腔，且不照念屏幕要点）
3. **防编造红线**：原草稿里没有给的数字、金额、百分比、日期，一律原样用 `[待补数据：说明需要什么数]` 占位，**严禁 AI 自行杜撰“看起来很合理”的假数据**。
4. **交付衔接出口**：在大纲末尾，从 `templates/handoff-to-deck-prompt.md` 给出可直接复制的“一键转原生可编辑 PPT”衔接指令，并提醒用户先改完 12 句页标题和 `[待补数据]` 再生成，避免整套 PPT 返工烧干额度。

## 10 秒装完自测
把 `examples/sample-project-draft.md` 复制发进新对话，说“明天上会要讲这个，帮我出汇报 PPT”，对比 `examples/expected-outline-sample.md` 检查是否：没瞎编数字、每页标题都是完整结论、带自然口播和图表建议。
