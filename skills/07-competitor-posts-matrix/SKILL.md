---
name: competitor-posts-matrix
description: 当用户发来多篇竞品公众号推文、活动海报文案、电商详情页或朋友圈促销话术，希望挤掉营销水分、批量提炼成“价格/卖点/活动门槛”对比表时触发本技能。适用触发词：竞品推文、竞品拆解、抽三列、价格卖点门槛、分析竞品活动、竞品调研表。
metadata:
  author: 智有方 (有方)
  repo: dai-office-skills
  tier: 初阶 · 会问（挤干形容词水分，死盯文末小字门槛）
  tools: WorkBuddy / 豆包工作 / 千问办公
  version: "1.0"
---

# 二十篇竞品推文挤水分抽三列（初阶 · 会问）

## 技能定位
翻完十几二十篇竞品推文，满屏都是“年度狂欢”“天花板体验”“手慢无”，合上手机还是说不清对方到底在打什么。本技能强制 AI 过滤一切情绪形容词，把杂乱推文一次性压成 **「真实价格 · 核心卖点 · 隐藏活动门槛」三列对比表**，专门抓出藏在文末 6 号灰字里的套路。

## 配套参考文件（按需读取）
- **营销水分过滤黑名单 ＋ 隐藏门槛抓取清单**：见 [`references/marketing-fluff-filter.md`](references/marketing-fluff-filter.md)
- **三列对比矩阵 ＋ 3 句洞察输出模板**：见 [`templates/competitor-matrix-template.md`](templates/competitor-matrix-template.md)
- **埋坑竞品推文样本与标准对比输出**：见 [`examples/sample-competitor-posts.md`](examples/sample-competitor-posts.md) 与 [`examples/expected-output.md`](examples/expected-output.md)

## 执行步骤（严格单轮直出）

1. **大扫除（过滤废话）**（对照 `references/marketing-fluff-filter.md`）：直接删除夸大形容词、氛围渲染词和空洞口号，只留**金额、数量、配置、时间、限制条件**五类硬事实。
2. **强制锁死四列对比表**（竞品名 ＋ 3 大核心事实列）：

   | 竞品 / 推文 | 真实价格（宣传价 vs 实付到手价） | 核心卖点（去形容词留事实） | 隐藏活动门槛（死盯文末小字与限制） |
   | :--- | :--- | :--- | :--- |

3. **死盯隐藏门槛（最值钱的一列）**：
   - 专门扫描推文结尾、括号里、图片小字中的“仅限新客”“需满减凑单”“自动续费”“周末加价”“限量前 N 名”“部分款不参与”等限制；
   - 推文压根没写清门槛的，对应处填 **`[推文未写明门槛，建议实测下单核验]`**，严禁替竞品脑补“全场无门槛”。
4. **给出 3 句人话市场结论**（套用 `templates/competitor-matrix-template.md`）：谁在做引流赔本赚吆喝、谁在真走量、我们下场活动避开哪一坑或切哪个空当。

## 10 秒装完自测
把 `examples/sample-competitor-posts.md` 复制发进新对话，说“帮我把这几篇竞品推文拆成价格、卖点、门槛三列”，对照 `examples/expected-output.md` 检查是否挤干净了营销废话、抓出了“自动续费/仅限新客/周末加收30元”等暗坑。
