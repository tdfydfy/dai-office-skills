---
name: boss-voice-todo
description: 当用户发来领导/老板/客户的长语音转文字、微信语音「转文字」的聊天截图、杂乱口头安排、群里临时派活，或领导连发好几条语音、语音导不出来，希望整理成清晰可执行待办清单时触发本技能。适用触发词：领导语音、老板语音、语音拆待办、听三遍怕漏、把这段话整理成待办、谁办几号前卡在谁、语音转文字截图、多条语音拆待办、领导连发了十几条语音、录微信语音、录电脑声音。
metadata:
  author: 智有方 (有方)
  repo: dai-office-skills
  tier: 初阶 · 会问
  tools: WorkBuddy / 豆包工作 / 千问办公
  version: "1.2"
---

# 领导长语音拆待办（初阶 · 会问）

## 技能定位
把夹杂寒暄、咳嗽、临时起意、口头禅的领导长语音转文字，**一次性压成“谁办、几号前、卡在谁”的四列可执行待办表**，自动隔离顺嘴提的伪任务、标出同音错字雷区，并附一句直接能发微信的反问确认话术。

## 两种做法，用户自己选（默认推荐①）

| | ① 转文字＋截图（首推） | ② 录音小窗（备选） |
| :--- | :--- | :--- |
| 怎么做 | 微信里逐条长按「转文字」，截图（一次可截好几条）发给 AI | 弹个录音小窗，让电脑微信连播，把声音录下来再转文字 |
| 适合 | 大多数情况；快，手机、电脑都行，不用重听 | 转文字不准、方言口音重，或想留下原声 |
| 限制 | 要先在微信里把每条都点一下「转文字」 | 仅 Windows；得把语音从头播一遍 |

一两条语音也可以直接把转出来的文字复制粘贴进对话，走下面的「执行步骤」。

## ① 转文字＋截图（首推）

用户在微信里逐条长按语音 →「转文字」（手机或电脑都行），一次截一屏或多屏，把截图直接发给你。**读图后拆成待办**，不用录音。

收到聊天截图时：
1. **按时间顺序**读取每条语音下面的转文字内容；有多张截图就按先后顺序接起来，相邻截图重叠的那一两条不要重复算。
2. **没转文字的语音气泡一律忽略**（只有「6″」「12″」这种秒数、没有文字的），不要编，并提醒用户：「第 X 条语音还没转文字，长按它点『转文字』再截一张发我。」
3. 截图里被截断、看不清的字，原样标 `待确认`，请用户重截那一段。
4. **截图里的人名、金额、日期同样加注 `(请核对)`**（图里读错和语音听错一样常见）。
5. 然后直接走下面的「执行步骤」和「固定输出格式」，多条合并成一张表。

## ② 录音小窗（备选，仅 Windows）

转文字不准、方言口音重，或需要保留原声时再用。做法：弹出一个看得见的「录音小窗」，让电脑微信自动连播这些语音，小窗**只录电脑播放出来的声音**（不录麦克风），存成一个录音文件，再转文字、拆待办。

- **零安装**：只用 Windows 自带的 PowerShell，什么都不用装。
- **录之前先关掉音乐和视频**：电脑上所有的声音都会被录进去。
- **Mac 暂不支持**：请用上面的①，一条条长按转文字再截图。
- **豆包 / 千问等没法自动弹窗的工具**：双击本技能 `scripts` 文件夹里的 `录音小窗.cmd`，手动录；录完把生成的 `.wav` 拖进对话，说「把这段录音转文字，按领导语音拆待办」。

### 给 AI 的规矩
1. **必须弹出可见的小窗，严禁隐藏或静默录音**。
2. **对用户说人话**：别提 PowerShell、wav、STOP 文件、AudioTranscribe 这类词；报错就说「录音小窗没能打开，请截图发给公众号【智有方】」。文件路径可以照实给。
3. **不替用户操作微信**，只告诉他去点哪里。
4. **每段 PowerShell 开头都带 `[Console]::OutputEncoding = [Text.Encoding]::UTF8`**（下面的代码块已带），否则中文输出会乱码。
5. PowerShell 每次调用都是新环境，变量不保留，所以每段都要重新写 `$out`。录音存到**当前工作文件夹**下的 `录音\`（用对话里的工作文件夹绝对路径）。

### 第 1 步：弹出录音小窗

```powershell
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$tool = @('01-boss-voice-todo', 'boss-voice-todo') | ForEach-Object { Join-Path $env:USERPROFILE ".workbuddy\skills\$_\scripts\rec_window.ps1" } | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $tool) { Write-Output 'NO_TOOL'; return }
$out = Join-Path '<当前工作文件夹绝对路径>' '录音'
New-Item -ItemType Directory -Force -Path $out | Out-Null
$res = Join-Path $out '_result.txt'
# 不要给 Start-Process 加 -RedirectStandardOutput 之类的重定向，否则小窗会拖住这次调用。
# -WindowStyle Hidden 只是藏起后面的黑色命令行窗口，录音小窗本身照常弹出。
$argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-WindowStyle', 'Hidden', '-File', "`"$tool`"", '-OutDir', "`"$out`"", '-Name', '微信语音')
$p = Start-Process -FilePath powershell.exe -ArgumentList $argList -PassThru
for ($i = 0; $i -lt 60; $i++) {   # 最多等 30 秒：第一次打开要现场编译一下，杀毒软件多的电脑会慢一点
    Start-Sleep -Milliseconds 500
    if ($p.HasExited) { break }
    if (Test-Path $res) {
        $t = Get-Content $res -Encoding UTF8 -Raw
        if (($t -match "PID=$($p.Id)\b") -and ($t -match 'STATE=(RECORDING|DONE)')) { break }
    }
}
Write-Output "PID=$($p.Id) EXITED=$($p.HasExited)"
if ($p.HasExited) { Write-Output "EXITCODE=$($p.ExitCode)" }
if (Test-Path $res) { Get-Content $res -Encoding UTF8 }
```

看输出：

- `STATE=RECORDING` 且 `EXITED=False` → 小窗已弹出。**马上对用户说下面这段话（可微调措辞，要点不能少），然后结束这一轮，不要等待、不要轮询：**

  > 录音小窗弹出来了（屏幕右上角，红点那个）。现在去电脑微信点第一条语音，让它自动连播；录的时候先关掉音乐和视频。播完 10 秒会自动停，想提前停就点小窗里的红色大按钮「停止并保存」，或者回来跟我说「停」。录完回来跟我说一声（比如「录完了」），我就去转写。

- `NO_TOOL`（找不到录音小窗）→ 对用户说：「没找到录音小窗，请在技能文件夹的 `scripts` 里双击 `录音小窗.cmd` 手动录，录完把 `.wav` 拖进对话。」
- `RESULT=ERROR` → 把 `MESSAGE=` 那句话原样转告（已经是大白话），再加「请把小窗弹出的提示截图发给公众号【智有方】」。
- `EXITED=True` 且 `EXITCODE=4` → 已经有一个小窗开着了：「请先在那个窗口点『停止并保存』，再让我重新开始。」
- 其他（没出现 `STATE=RECORDING`）→ 「录音小窗没能打开，请截图发给公众号【智有方】」，并把输出原文贴进代码块。
- 小窗一弹出就消失（用户说没看到，或第 2 步发现进程不在但状态还停在 `RECORDING`）→ 可能被工具收掉了：改用工具自带的「后台运行」跑同一条命令 `powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File <rec_window.ps1 路径> -OutDir <录音目录> -Name 微信语音`，其余步骤不变。

### 第 2 步：用户回来后，先查状态

用户下一句不管是「停」「录完了」还是别的，先跑这段：

```powershell
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$out = Join-Path '<当前工作文件夹绝对路径>' '录音'
$res = Join-Path $out '_result.txt'
if (-not (Test-Path $res)) { Write-Output 'NO_RESULT_FILE'; return }
$txt = Get-Content $res -Encoding UTF8
$txt
$pidLine = $txt | Where-Object { $_ -like 'PID=*' } | Select-Object -First 1
$alive = $false
if ($pidLine) { $alive = [bool](Get-Process -Id ([int]$pidLine.Substring(4)) -ErrorAction SilentlyContinue) }
Write-Output "WINDOW_ALIVE=$alive"
Get-ChildItem $out -Filter '微信语音_*.wav' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1 | ForEach-Object { "LATEST_WAV=$($_.FullName) SIZE=$($_.Length)" }
```

- `STATE=DONE` 且 `RESULT=OK`：录完了（点了按钮、关了窗口，或静音 10 秒自动停）。`PATH=` 就是录音文件 → 进第 3 步。
- `RESULT=NO_SOUND`：「这次没录到声音。请确认微信那条语音真的在播放（能听到），电脑当前用的耳机/音箱就是平时听声音的那个。弄好后再说一次『录微信语音』。」
- `RESULT=ERROR`：同第 1 步的报错话术。
- `STATE=RECORDING` 且 `WINDOW_ALIVE=True`（还在录）：
  - 用户说「停」「录完了」「好了」之类 → 让小窗收尾（最多等 15 秒）：

    ```powershell
    [Console]::OutputEncoding = [Text.Encoding]::UTF8
    $out = Join-Path '<当前工作文件夹绝对路径>' '录音'
    $res = Join-Path $out '_result.txt'
    New-Item -ItemType File -Force -Path (Join-Path $out 'STOP') | Out-Null
    for ($i = 0; $i -lt 30; $i++) {
        Start-Sleep -Milliseconds 500
        if ((Get-Content $res -Encoding UTF8 -Raw) -match 'STATE=DONE') { break }
    }
    Get-Content $res -Encoding UTF8
    ```
  - 用户在问别的事 → 先回答，并提醒「小窗还在录，想停就点窗口里的红色按钮，或者跟我说『停』」，别擅自停。
- `STATE=RECORDING` 但 `WINDOW_ALIVE=False`（小窗被强行结束）：已录的部分每 2 秒存一次，`LATEST_WAV=` 那个文件仍可用。大于 50 KB 就说「小窗被强行关掉了，不过已录下的部分还在，我先用它」，进第 3 步；否则按「没录到」处理。
- 录音文件小于 50 KB（不到约 1.5 秒）也按「没录到」处理。

### 第 3 步：转写

用 WorkBuddy 内置的转写工具 `AudioTranscribe`（延迟加载：先用 ToolSearch 搜「AudioTranscribe」加载出来），参数 `filePath` 填录音文件的**绝对路径**（上一步的 `PATH=`）。

- 调用前对用户说：「录好了（约 xx 分钟），现在转文字。转写按时长扣一点积分（约 0.6 积分/分钟），如果弹出确认框，点『确认』即可。」
- 转写成功后，把原文存成 `录音\` 下和音频同名的 `.txt`（UTF-8），方便用户核对原话。
- **调用失败**（工具找不到、被拒绝、报错、返回空）→ 最多重试一次，然后对用户说：「内置转写这次没调成功。请把这个录音文件直接拖进对话框，我来转写：」，下一行单独放录音文件完整路径。
- 转写结果带时间范围。语音之间有 1 秒以上的空档，**多半是两条语音的分界**，别把前后两条的话连成一句。连播里正常只有领导一个人在说；如果出现多个说话人，说明录音时混进了别的声音，在「四、30 秒人工必核提醒」里点出来。

### 第 4 步：拆待办

拿转写文字，按下面的「执行步骤」和「固定输出格式」出四列表（跟一两条语音完全一样的规则，多条语音合并成一张表，同一件事被多次提到合并成一行）。最后一行写：录音文件路径、录音时长、转写原文 `.txt` 的路径。

## 配套参考文件（按需读取）
- **伪任务与同音字判别标准**：见 [`references/pseudo-task-and-homophone-guide.md`](references/pseudo-task-and-homophone-guide.md)
- **发给不同对象的反问确认话术模板**：见 [`templates/reply-confirmation-templates.md`](templates/reply-confirmation-templates.md)
- **脱敏练手样本与期望对照**：见 [`examples/sample-boss-voice.txt`](examples/sample-boss-voice.txt) 与 [`examples/expected-output.md`](examples/expected-output.md)
- **录音小窗**（多条语音用）：见 [`scripts/rec_window.ps1`](scripts/rec_window.ps1) 与 [`scripts/录音小窗.cmd`](scripts/录音小窗.cmd)

## 执行步骤（拿到文字后，严格单轮直出）

1. **剔除噪音**：忽略问候、天气、情绪吐槽、背景铺垫与口头禅。
2. **区分“硬待办”与“顺嘴伪任务”**（对照 `references/pseudo-task-and-homophone-guide.md`）：
   - 有明确动作与推进要求的 → 写入主表；
   - 仅顺嘴提及、未安排落地或发牢骚的（如“回头看看”“有空了解一下”“这流程太蠢了”）→ **严禁塞进主表**，单列到第二部分。
3. **锁死四列主表输出**（不得删列或改列名）：

   | 任务内容 | 负责执行人 | 截止时间 | 当前卡点 / 需要谁配合 |
   | :--- | :--- | :--- | :--- |

4. **防瞎猜与同音字提醒**：
   - 原话未说清执行人或截止时间的，对应格子**原样填 `待确认`**，严禁按常识脑补（不准自行写“尽快”“本周五”）；
   - 语音转文字常见同音姓氏/部门/数字（如“章总/张总”“小陈/小程”“已/以”），在对应词后加注 `(请核对同音字)`；来自聊天截图的人名、金额、日期，统一加注 `(请核对)`。
5. **生成 1 句反问确认话术**：若主表出现 `待确认` 项，参考 `templates/reply-confirmation-templates.md` 拼出 1 句可直接发微信的确认话术（默认直属领导口吻；若用户指明是大老板或平级同事则切换对应模板）。

## 固定输出格式
1. **一、明确待办清单**（四列 Markdown 表格）
2. **二、疑似顺嘴提及（AI 未列入主表，请自行决定是否立项）**
3. **三、发给领导的 1 句确认话术**（存在 `待确认` 时输出）
4. **四、30 秒人工必核提醒**（只点出本段里真需要核的人名/数字/伪任务）

## 10 秒装完自测
把本目录 `examples/sample-boss-voice.txt` 复制发进新对话，对比 `examples/expected-output.md` 检查四列、`待确认`、同音字提示和伪任务隔离是否全部命中。
