# 小红书 agent skill

给任何小红书图文账号用的 **12 个 Claude / Codex skill + 零依赖本地工具 `xhs`**。免费、MIT 开源，不登录账号、不联网、不上传、不要 API key。

它把运营一个号的循环拆成可以交给 agent 的步骤：

```
找选题 → 写笔记 → 去 AI 腔 → 发布前检查 → 出卡片图 → 【你在 App 里发】
   ↑                                                        ↓
 规则 ← 实验 ← 复盘（和自己比，找漏斗哪一段掉了）← 按时记数据
```

美食、穿搭、理财、职场、健身、技术科普……领域不限。账号自己的定位、读者、信息源、目标都写在你本地的配置文件里，skill 本身不带任何账号的设定。

**什么都不会被自动发出去。** 这些 skill 只写、只读、只算。发布、回评论、回私信、改资料，都是你自己在 App 里做。

![示例笔记的 5 张卡片](docs/sample-preview.png)

## 30 秒安装

**最省事：把下面这段直接贴给 Claude Code（或 Codex）：**

```
https://github.com/venciallee/xiaohongshu-agent-skill

帮我装这套小红书 skill 和 xhs 工具，装完跑一下 xhs version 确认可用。
```

**或者一行命令装完（自动下预编译二进制，不用装 Go）：**

```bash
# macOS / Linux（默认装 xhs + Claude Code skills；加 --codex 或 --all 可同时装 Codex）
curl -fsSL https://raw.githubusercontent.com/venciallee/xiaohongshu-agent-skill/main/install.sh | bash
```

Windows（PowerShell）：

```powershell
irm https://raw.githubusercontent.com/venciallee/xiaohongshu-agent-skill/main/install.ps1 | iex
```

**或者在 Claude Code 里当插件装：**

```
/plugin marketplace add venciallee/xiaohongshu-agent-skill
/plugin install xiaohongshu-agent
```

插件装完后补装一次本地工具 `xhs`（免装 Go）：

```bash
curl -fsSL https://raw.githubusercontent.com/venciallee/xiaohongshu-agent-skill/main/install.sh | bash -s -- --bin-only
```

<details>
<summary>其他方式：源码编译 / 只用网页聊天版 Claude 或 ChatGPT</summary>

**从源码编译（需要 Go 1.22+）：**

```bash
git clone https://github.com/venciallee/xiaohongshu-agent-skill.git && cd xiaohongshu-agent-skill
(cd tool && go install .)                       # 装 xhs 到 $(go env GOPATH)/bin
cp -r skills/xhs-* ~/.claude/skills/            # Claude Code
cp -r skills/xhs-* ~/.codex/skills/             # Codex（可选）
```

不想全局装 `xhs`：用仓库里的 `bin/xhs`（本机有 Go 时自动编译，没 Go 时自动找已装的预编译二进制）。

**没有 Claude Code / Codex，只在网页聊天里用：**

把单个 `skills/xhs-*/SKILL.md`（比如 [`skills/xhs-note/SKILL.md`](skills/xhs-note/SKILL.md) 或 [`skills/xhs-human/SKILL.md`](skills/xhs-human/SKILL.md)）直接贴进对话框就能按流程用。会失去本地 `xhs` 工具（打分、去 AI 腔脚本、双列流检查、出卡片图），但方法框架照样有效。

</details>

> 只有最后一步渲染卡片 PNG（`xhs cards --render`）需要本机有 Chrome / Chromium / Edge；写稿、去 AI 腔、发布前检查、复盘都不需要浏览器。

## 1 分钟先试跑（不用配账号）

克隆仓库后，直接拿 `examples/` 里的示例跑四条命令，立刻看到效果：

```bash
xhs title examples/titles.sample.txt --keywords "Claude Code,CLAUDE.md,AI编程"   # 标题打分与一票否决
xhs detect examples/ai-draft.sample.txt examples/human-draft.sample.txt         # 去 AI 腔前后打分对比
xhs check examples/bad-post.json                                                # 双列流预览 + 合规拦截
xhs cards examples/sample-post/post.json --render                               # 渲染上面的 5 张卡片图
```

## 它是干什么的

运营一个小红书号，难的不是写一篇，是**持续地写对**：知道读者要什么、每篇都过得了平台规则、发完知道哪里出了问题、改了之后确认真的变好了。这套 skill 每一步各管一件事，靠 `$XHS_HOME` 里的文件串起来，所以可以手动一步步用，也可以交给定时任务或任意 agent 平台跑成一个 loop。

### 12 个 skill

| 阶段 | skill | 做什么 |
| --- | --- | --- |
| 研究 | `xhs-audience` | 读者是谁、在搜什么、在问什么、用什么词。产出带出处的 `audience.md`。 |
| | `xhs-viral` | 找对标：按「这篇赞藏 ÷ 该账号中位数」排低粉爆文，归到 18 个标题句式，写 `swipe.md`。 |
| 选题 | `xhs-topic` | 按 `sources.md` 扫信息源；每个候选写洞察句、过三问、按 `topic.json` 打分入选题池。 |
| | `xhs-repurpose` | 把一篇长文 / 论文 / 视频拆成几篇各自独立的笔记。 |
| | `xhs-plan` | 排一周：每篇写清「在测什么」，一篇只测一个变量。 |
| 写作 | `xhs-note` | 主流程：封面大字 + 3 个打过分的标题 + 正文 + 话题 + 卡片文案 + 置顶评论 → `post.json`。 |
| | `xhs-human` | 去 AI 腔：能安全改的自动改，套话和句式标出来你改，五项读者视角自检。 |
| | `xhs-check` | 发布前检查：先画出双列流里的样子，再查字数、导流、诱导、极限词、AI 声明和账号规则。 |
| | `xhs-cards` | 1080×1440 卡片，调本机 Chrome 出 PNG，检查溢出，拼预览图。 |
| 复盘 | `xhs-review` | 记数据、和自己的中位数比、分清问题在分发 / 封面标题 / 内容 / 主页 / 选题、开实验验证、结论写进 `playbook.md`；连续没起色时升级成深度诊断。 |
| | `xhs-profile` | 主页 11 项 100 分评分，按丢分排序重写。 |
| | `xhs-reply` | 整理评论和私信（含商务合作）：分八类，写短草稿由你改了亲手发，问题进选题池。 |

### 工具 `xhs`

单个二进制，只用 Go 标准库，不联网、不登录、不上传。所有命令都有 `--json` 输出。

```
写稿和把关   title  human  detect  check  cards
研究        words  swipe  eval
loop 状态   init  status  pool  log  data  goal  review  exp
```

## 看看它输出什么

**1. 标题打分与一票否决（`xhs title examples/titles.sample.txt --keywords "Claude Code,CLAUDE.md,AI编程"`）**：

```
标题排序  ·  5 条
==========================================================================
->  74.0 强    Claude Code总说改好了？抄这段
           句式 #1 直接抄   最弱：信息差（0 个反差 / 代价词，带问号）
    63.2 可用  CLAUDE.md加这段，改完先跑测试
           句式 - 未归类   最弱：信息差（0 个反差 / 代价词）
    50.2 可用  AI说改好了却没跑测试？抄这段
           句式 #1 直接抄   最弱：搜索词（没有你要的搜索词（Claude Code、CLAUDE.md、AI编程））
    45.0 弱    全网最全AI编程保姆级教程合集
           句式 #3 怎么用   最弱：信息差（0 个反差 / 代价词）
           一票否决：极限词：最全、全网最。
    36.6 弱    震惊！Anthropic新功能让程序员全失业，史上最强AI编程工具
           句式 - 未归类   最弱：长度（33 / 20 字（标题想要 12-20，把搜索位用上））
           一票否决：超过 20 字，发不出去。
           一票否决：极限词：最强、史上最。
           一票否决：标题党词：震惊。
```

**2. 中文去 AI 腔前后对比（`xhs detect examples/ai-draft.sample.txt examples/human-draft.sample.txt`）**：

```
AI 腔自检（读者视角）  -  ai-draft.sample.txt
==================================================================
  句长起伏   ####################....  81.3
  具体度     ########................  32.3    0 个数字、3 个工具名/英文词，每百字 1.6
  套话密度   ........................   0.0    12 处套话（值得注意的是、众所周知、至关重要、赋能……）
  格式指纹   ........................   0.0    1 个破折号、1 处 Markdown
  口语感     ########................  35.0    5 处句式套路（「这不仅仅是……更是……」、模板式结尾三件套）
------------------------------------------------------------------
  总分       ####....................  17.8   FLAGGED

AI 腔自检（读者视角）  -  human-draft.sample.txt
==================================================================
  句长起伏   ##################......  73.1
  具体度     ######################## 100.0    3 个数字、8 个工具名/英文词、4 处命令/引用
  套话密度   ######################## 100.0    0 处套话
  格式指纹   ######################## 100.0    0 个破折号、0 处 Markdown
  口语感     #################.......  70.2    0 处句式套路
------------------------------------------------------------------
  总分       ####################....  81.3   PASS

  17.8 FLAGGED  ->  81.3 PASS   (+63.5)
```

**3. 发布前双列流预览与合规检查（`xhs check examples/bad-post.json`）**：

```
  双列流里大概长这样（示意）
  +------------------------+
  |   全网最全的AI编       |
  |   程保姆级教程合       |
  |   集                   |
  +------------------------+
    Anthropic发布Claude新
    功能！！程序员要失业了

  FAIL   标题 1         40 / 20 字，超了
  WARN   封面大字       16 字，超过 14，缩略图上读不完
  FAIL   导流           「评论扣 1 领资料」：评论区扣 1 领
  FAIL   诱导互动       「点赞过 100 就更新」：点赞过 100
  WARN   极限词         最强、最全、全网最、史上最
  WARN   标题党         震惊、程序员要失业
  WARN   第一人称经历   1 句「我试过 / 实测」类的话等账号主人确认
  FAIL   AI 声明        post.json 没有 ai_disclosure
  ...
  结论  FIX
```

**4. 跑成 loop 的调度入口（`xhs status`）**：

```
状态  ·  2026-11-26 11:30
  目标      668 / 10.0万，每天 +12.0，预计 2049-07-26
  已发      12 篇，今天 0 篇；草稿 0 篇
  复盘      上次 2026-11-26 11:24，连续没起色 4 / 3 次
  实验      0 个在跑；选题池 2 个候选

下一步
  1. capture_data        5 个数据点到时间了：n0@168h、n1@168h、n2@168h、n3@168h、n6@48h
  2. deep_diagnosis      连续 4 次复盘没起色（近期观看中位数 -1%，近期涨粉率 +0%，每天涨粉 +0%）。
                         别再逐篇小修：重做读者分析、重跑对标，只提一个原因一个实验
  3. start_experiment    没有在跑的实验：数据只在积累，没在验证任何东西
  4. write_today         今天还没有稿子；选题池里有 2 个候选
  5. refresh_audience    没有 audience.md：选题里的「有人搜」只能凭感觉
```

**5. 单变量实验账本（`xhs exp show`）与漏斗复盘（`xhs review`）**：

```
实验 E1  ·  open
  假设      第2张就给可复制内容，收藏率能高过中位数
  实验组    5 篇已挂，5 篇可比，中位数 30.4%
  对照      6 篇（没挂实验的笔记），中位数 19.4%
  读数      支持假设：实验组收藏率中位数是对照的 1.57 倍，AUC 1.00。

$ xhs exp close E1 --result supported --rule "能复制的内容放第 2 张卡"
已追加到 playbook.md
```

```
诊断（和本账号中位数比）
  一张图看懂MCP到底是什么
    - 主页：看的人多、关注的少。这篇没失败，是主页没接住，去 xhs-profile。
  为什么AI总说测过了？
    - 分发：曝光只有中位数的 22%。先看这篇有没有违规 / 限流提示，再看话题和标题里的搜索词。
按选题类型（倍数中位数）
  概念              3.4x  n=1
  为什么            0.2x  n=1
```

（示例数据都是编的，见 `examples/`。示例笔记是 AI 编程领域的，只是一个例子。）

## 用在自己的号上

### 1. 建账号配置

```bash
xhs init          # 在 ~/.xiaohongshu 生成 voice.md / sources.md / goal.json / topic.json / house.json
```

| 文件 | 填什么 | 必填 |
| --- | --- | --- |
| `voice.md` | 写给谁、领域、选题类型、语气、节奏、不能碰的 | 是 |
| `sources.md` | 去哪找选题、读者在哪说话 | 是 |
| `goal.json` | 目标（比如 10 万粉）、多久复盘一次、「没起色」怎么算 | 是 |
| `topic.json` | 选题打分表和及格线 | 否，有默认 |
| `house.json` | 卡片张数、话题数、身份句、卡片配色字体、领域搜索词 | 否，有默认 |

不想手填 `voice.md`：把三篇你自己满意的旧笔记发给 Claude，说「照这些写我的 voice.md」。

有对应的领域包就启用它（目前有 `packs/ai-tech`）：

```bash
mkdir -p ~/.xiaohongshu/data && cp packs/ai-tech/titles.json ~/.xiaohongshu/data/
```

状态目录默认 `~/.xiaohongshu`，用 `XHS_HOME` 换。一个目录对应一个账号。

### 2. 写第一篇

直接对 Claude 说：

- 「分析一下我的读者」→ `xhs-audience`
- 「今天写什么」→ `xhs-topic`，给 3 个候选
- 「写候选 1」→ `xhs-note`，交付卡片图、3 个标题、正文、话题、置顶评论
- 你在 App 里发完，说「发了」→ 记进发布记录，并告诉你几时该记数据

### 3. 跑成 loop

```bash
xhs status        # 现在该做什么：记数据？复盘？写稿？深度诊断？
```

`xhs status --json` 是给编排器的入口：每次启动先跑它，按 `next` 往下做，不依赖对话记忆。两个定时任务（每天出稿 + 每 N 天复盘）就能把整个循环跑起来。完整的参考流程、闸门和 prompt 骨架见 [docs/loop.md](docs/loop.md)，状态文件格式见 [docs/contract.md](docs/contract.md)。

## 为什么这样设计

**状态在文件里，不在对话里。** 定时任务每次启动都是新会话。发过什么、数据多少、哪个实验跑到第几篇，全在 `$XHS_HOME`，谁来跑都能接上。

**AI 是笔，不是人。** 小红书 2026-03-10 的《关于打击 AI 托管运营账号的治理公告》：偶发用 AI 代写代发或互动会被警告、限流；全流程托管、主页笔记全部由 AI 代发的直接封号。所以这里没有自动发布、自动评论、自动私信，也没有「每天去 10 个账号下评论」这种打法。回复只出草稿。

**去 AI 腔，不去 AI 标识。** 《人工智能生成合成内容标识办法》第十条禁止删除、隐匿 AI 标识；小红书 2026-02-12 的公告说未主动标识的 AI 内容会被加标并限制分发，2026-04-27 的规则要求 AI 生成或润色的内容主动声明。`xhs human` 只处理读者看得出来的模板感，不碰任何不可见字符和元数据；`xhs check` 把 AI 声明列为 FAIL 项。

**和自己比，不和攻略比。** 网上「点击率低于 5% 就是差」这类绝对线没有出处，领域之间差得很远。复盘和对标都用倍数：这篇 ÷ 这个账号的中位数。

**一次只改一个变量。** 复盘发现问题后，开一个实验，够篇数再读数；成立的写进 playbook，以后每篇都遵守。不成立也要记：「试过没用」防止下个月再试一遍。

**分清「题不行」和「包装不行」。** 同一类选题换了几种标题句式都起不来，问题在题本身。所以每篇都记选题类型，复盘按类型和句式分别分组。

结构参考了 [instagram-agent-skill](https://github.com/Jakeschincariol/instagram-agent-skill)（单一职责的 skill、共享账号档案、本地可运行的检查工具、人工发布闸门、不编造），但几乎每个 skill 都按小红书和中文重新想过：钩子在双列流的封面和标题而不是视频前两秒；别人的笔记看不到浏览量，所以用赞藏算倍数并看收藏/点赞比；中文不能用正则硬换词，所以大部分套话只标记；它的 `ig-comment`、`ig-dm`、`ig-story` 没有搬过来（前两者撞上平台对托管互动和导流的治理，后者没有对等形态），私信并进了 `xhs-reply`。

## 诚实的部分

- **标题打分没有在真实数据上验证过。** 用 `xhs eval` 拿你自己收的对标数据（≥40 条）检验它在你的领域能不能分开好坏；在 12 条编出来的示例数据上，它接近抛硬币。拿到证据之前，把它当成挡烂标题的工具。
- **五项 AI 腔自检、复盘诊断的阈值、「没起色」的定义都是启发式。** 阈值是拍的，写在代码和 goal.json 里，可以改。
- **平台规则会变。** `platform.json` 写了核实日期和出处。和 App 当下提示冲突时，App 是对的，改文件。导流和极限词清单不完整：命中不一定违规，没命中不代表安全。
- **不编造。** 不编数字、经历、出处；缺一个数字草稿里就留 `{{你的数字}}`。「我试过」这类句子没你点头不会出现在定稿里。

## 怎么优化和贡献

最好的贡献是用它跑一段时间，把被数据验证过的东西带回来：

- **验证标题打分**：`xhs eval` 的 AUC 结果、领域、样本量，开 issue 贴出来。
- **playbook 里的规则**：你用实验验证过、觉得不只对你成立的，贴出规则和证据，跨账号重复出现的会变成默认做法。
- **领域包**：把 `titles.json` 的示例和读者口头语换成你的领域，放进 `packs/<领域>/`。
- **平台规则更新**：改 `platform.json`，附出处，更新核实日期。

改哪一层、代码约定、测试要求见 [CONTRIBUTING.md](CONTRIBUTING.md)。一条硬规矩：自动发布、自动评论、自动私信、批量抓取的 PR 不会合并。

## 文件

```
install.sh / install.ps1       一键安装脚本（免装 Go，支持 macOS / Linux / Windows）
skills/xhs-*/SKILL.md          12 个 skill（每个开头都有「读 / 写」表）
skills/xhs-profile/rubric.json 主页 100 分评分表
tool/                          xhs 的 Go 源码（标准库，无依赖）和测试
tool/data/                     内置数据：去 AI 腔词库、18 个标题句式、平台规则、配置模板
packs/<领域>/                  领域包
docs/contract.md               状态文件格式、命令约定、xhs status 的动作表
docs/loop.md                   参考 loop：定时任务、闸门、prompt 骨架
examples/                      示例笔记、坏笔记、标题与去 AI 腔对比样例、对标和复盘表
bin/xhs                        启动器（有 Go 自动编译，无 Go 自动找预编译二进制）
.github/workflows/             CI 测试与多平台 Release 自动构建
```

## License

MIT。结构参考 instagram-agent-skill（MIT），见 `NOTICE`。
