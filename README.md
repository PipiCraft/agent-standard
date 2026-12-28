# Agent Standard

## 这是什么

这是一份**项目级的 Agent 执行协议与分层规范**，用来约束 AI agent 在本项目中处理任务的行为方式：`AGENTS.md` 定义**"什么时候可以动手、动手到什么程度、出了问题怎么办"**的操作流程与安全护栏；`.agent/` 与 `.agent/stacks/` 分别承载领域通用基线与核心技术栈实现规范。

核心诉求只有一句话：**涉及项目文件（代码、配置、文档）实现或修改默认都要先经过分析和计划阶段**，未经确认不得直接修改（受限例外见 `AGENTS.md` §3.2 / §3.2.1）。

## 解决什么问题

没有这类协议时，AI 编码助手容易走向两个极端：

- **太冲动**：一收到需求就直接改代码，改错了、改多了、改出未经确认的设计决策，用户事后才发现。
- **太啰嗦**：为了保险，每改一行都要停下来问一遍，哪怕是已经明确授权过的计划里的琐碎收尾工作，效率很低。

这份协议试图在两者之间找一条可执行的中线：**首次动手前默认要先确认（覆盖代码、配置、文档等项目文件），确认之后的执行尽量连贯，不做无意义的重复请示**。

## 协议结构

| 章节 | 解决的问题 |
|---|---|
| 状态定义（讨论态 / 执行态） | 划清"聊需求"和"动代码"的边界，明确哪些只读操作不需要授权 |
| 审查分析、决策链与技术栈加载规则（二） | 前置 `code-review-and-analysis` 审查与分析入口；根文件完整承载 5 步按需加载、跨栈与共享、三级标签与优先级及 3 种降级规则；无明确要求且无匹配领域基线/增量时简述继续并提示缺口，明确依赖缺失或适用文件不可读/截断且影响安全或正确性时暂停 |
| 核心原则（三、3.1–3.7） | 目标模糊时如何暂停、如何提交计划、混合请求怎么处理、如何判定"用户是否已经授权"、原子任务可以连续执行到什么程度、如何避免死代码与违规熔断 |
| 计划的标准输出格式 | 规定一份"合格的计划"必须包含目标、影响范围、步骤、验证方式，且必须基于已确认的项目现状 |
| 思辨原则（第1章） | 要求 Agent 主动暴露假设、歧义和更简单的方案，而不是揣测后闷头去做 |
| 产出纪律（第2章） | 最小必要修改，贴合项目现有架构，不顺手改无关代码 |
| 代码规范（第3章） | 命名、格式、注释等基础编码要求 |
| Agent 上下文稳定性（第4章） | 防止多轮对话中悄悄丢失约束、重复调用工具、无意义地打散上下文 |
| 执行规范（第5章） | 改动前先核实现状和调用方，改完主动验证一致性 |
| 安全与敏感操作（第6章） | 密钥/鉴权、凭据读取保护、持久化存储高危执行、不可逆/改写历史 Git、不可恢复文件删改、数据外发与供应链、指令源信任边界与防自我扩权 |
| 提交与验证规范（第7章） | 验证失败视为任务未完成，禁止自行判断"问题不大"后继续推进 |

## 关键机制

日常工作以主流模型中高档的理解与自主判断能力为设计基准，低档用于检验规则可理解性和安全下限。各宿主共用授权与安全标准。模型可以选择等价实现、复用有效证据、连续完成计划内的必要收尾。涉及业务结果、公共契约、范围或风险差异时按根协议处理。

- **讨论态 / 执行态**（`AGENTS.md` 一）：有副作用操作属执行态；无副作用只读操作及符合第7章第①类（非严格只读可含第②类）的计划前诊断/基线核验免授权（严格只读仅限第①类；不含第6章受限凭据读取或外部拉取），边界不明先确认。
- **决策解耦与 `T3 → T1 → T2` 分级**（`AGENTS.md` 二、§3.2、§3.2.1）：意图（A/B/C/D/E/F）、分级（T1/T2/T3）、四类 S 安全门控（禁止 / 事先确认 / 第1层【暂停点】 / 第2层五要素二次确认）与确认事件（择向、计划批准、风险确认、二次确认、宿主权限批准互不替代）严格解耦；判级按 `T3 → T1 → T2` 高档优先。T1 轻量直改仅限同一模块、同一职责、目标与改法明确、≤ 2 个既有普通文件（可附 ≤ 1 个直接对应既有测试的指定断言）、渐进式检索闭合影响面（改私有实现但改变导出/消费方语义亦禁 T1，影响收费与退款等多调用方则归 T3）、Git 已跟踪且无非本次未提交改动且未命中安全/规则/混合请求等排除项的写任务，仍加载适用 `.agent/`；所有只读审查/排错/判伪/择向/仓库与架构分析最低从 T2 起步。
- **方案择向（单一权威）**（`AGENTS.md` §3.2）：由根协议统一定义触发条件（未指定做法有实质差异，或已指定做法存在 `[安全]`/`[正确性]` 缺陷、显著影响公共契约、双数据源、同源 2 处+已漂移/改后等价或已有共享能力可替重型绕路）；只涉及结果、兼容、安全、成本和授权范围等价的实现细节时，按现状自主选择。
- **透明报档与分层汇报**（`AGENTS.md` 计划格式与分层汇报）：开始一句标 `[T1/T2/T3｜依据]`（支持升级报档如 `[T1→T3｜...]`，纯概念问答免报）；T1 常规交付 1–3 句，T2/T3 按风险展开；失败、未验证、风险与需确认项无论哪档绝不截断。
- **智能授权、错误熔断与组合验证证据**（`AGENTS.md` §3.4、§3.5、第7章）：区分澄清回答、参数指令与计划外新要求；局部自修限同轮 1 次，已发生未授权修改按 §3.7 立即停手且严禁擅自回滚；第7章采用 `Trace + Static + Run` 三类可组合证据并明确 7 类反假通过（仅实际运行覆盖到的行为可报运行通过，未覆盖分支明确标仅静态追踪、运行时未验证）；获批 `push` 前先只读核对远端/分支/待推范围。

## 如何使用

将 `AGENTS.md` 放在项目根目录，并按需一并复制 `.agent/` 下的领域角色基线（`frontend-developer.md`、`backend-developer.md`）与 `.agent/stacks/` 下对应项目语言、框架、运行环境或测试的增量文件（如 `js.md`、`ts.md`、`vue3.md`、`vue2.md`、`react.md`、`react-native.md`、`nextjs.md`、`nuxt.md`、`uniapp.md`、`miniprogram.md`、`mobile-h5.md`、`frontend-testing.md`、`node.md`、`java.md`、`python.md`；其中 `js.md` 与 `ts.md` 各自独立自包含，按目标代码语言分别匹配——纯语言项目仅需对应语言增量，混合项目按实际涉及语言提供相应文件，且框架增量声明的组合依赖应一并复制）。协议对该项目内的所有开发相关请求生效；自动加载、合并和优先级由具体工具决定，并受宿主工具的安全规则与权限限制约束（如系统提示、沙箱/权限模式、组织托管策略）。用户可在当前任务中明确豁免流程性条款；第6章的安全确认不可跳过。

**适用场景**：正式项目、多人协作、改动需要留痕和可追溯的场景。协议整体偏保守——除第3.2.1节通用轻量改动通道或用户当前任务明确豁免的流程步骤外，首次修改仍需要先出计划再执行。若项目仍有大量一次性小改动，可由项目维护者直接修订根 `AGENTS.md` §3.2.1 增补豁免类别和执行边界（下级/嵌套指令不得自行扩大豁免）；Agent 不得自行豁免。

### 通过内置 Skill 分发与同步

本仓库内置项目级技能 [`.agents/skills/sync-agent-standard/SKILL.md`](./.agents/skills/sync-agent-standard/SKILL.md)（技能名：`sync-agent-standard`），用于以本仓库为单一权威源，将 `AGENTS.md`、领域角色基线与匹配的技术栈增量按需分配或覆盖更新到一个或多个目标项目。该目录与向下游分发的 `.agent/` 模板目录物理隔离，不会被误复制到业务项目中。

- **使用方式**：以本仓库作为工作区打开支持 `.agents/skills/` 发现的 Agent 工具（如 Antigravity、Codex 等），在支持隐式发现与匹配的宿主中直接给出目标项目路径或名称并发起同步请求可自动触发；支持显式点名技能的宿主也可直接指定使用 `sync-agent-standard`。
- **调用示例**：
  - 首次接入：`使用 $sync-agent-standard，把本项目的规则协议按技术栈分配到 D:\projects\my-vue3-app`（Codex CLI v0.176+ 初始列表默认省略 Skill 描述，推荐显式点名 `$sync-agent-standard`；其他支持隐式匹配的宿主也可用自然语言）
  - 批量覆盖更新：`使用 $sync-agent-standard，把 D:\projects\app-a 和 D:\projects\app-b 的规则协议分别同步覆盖一下，以本项目为准`
  - 全局 Skill 同步：`使用 $sync-agent-standard，把 skills/code-review-and-analysis 同步到本机全局技能目录`
- **执行流程与安全门控**（严格服从根 `AGENTS.md`，不降低授权与安全要求）：
  1. **只读核查与统一路径安全**：核对源仓状态并记录获批源 SHA-256 基线；两模式共用真实路径解析、源/目标重叠检查与防链接穿透写入边界。项目分发综合嵌套声明、依赖清单、锁文件关键版本、构建配置、源码/测试结构与既有桥接引用推导精确文件清单并闭合组合依赖；全局同步探测本机已安装宿主并分类核查专属目录同名遮蔽。
  2. **先澄清未决项，再出定稿计划**：项目分发发现源仓未提交改动、目标定制段、多余旧文件、本地改动或入口遮蔽（如 `AGENTS.override.md`、未加载根协议的 `CLAUDE.md`）时，以及全局同步发现影响选择的客户端或版本疑问、待建链目标或可选目标中的同名实体目录（实体目录须单独拆题选跳过/替换）时，均先在讨论态澄清选择，范围确定后再提交不含未决项的标准计划。
  3. **分层确认与写前复核**：标准计划标注规则/Skill 正文变更、跨工作区写入与删除第 1 层【暂停点】；触发第 2 层时在计划获批后、写入前按“同操作同环境明确清单可合批、不同操作或环境分别确认”复述五要素单独二次确认；执行前复核源基线与既有目标类型、路径、原指向、内容及恢复能力未发生实质变化。
  4. **无损同步与分层验收**：按获批方案原样拷贝、合入定制段或对选定宿主创建指向主副本的软链接/联接点（不触碰无关配置、`.env*` 与业务代码，不擅自 `commit`/`push`）；完成后按读写分离原则核验获批源基线 SHA-256 与字节数、完整目录树、必需引用、保留/删除项、链接目标及实际 Git 托管目录的 `git status` / `diff` 范围，并如实区分文件一致性、已知入口/遮蔽核查、写前复核与“宿主实际加载与生效（一律标未验证）”。

### 通用全局 Skill 托管（`skills/`）

顶层 [`skills/code-review-and-analysis/`](./skills/code-review-and-analysis/SKILL.md) 是跨项目审查与分析 Skill 的权威源，与仓库自用的 `.agents/skills/` 和下游项目的 `.agent/` 分开维护。分发项目协议不会自动安装全局 Skill；通过 `sync-agent-standard` 同步全局 Skill 时，主副本默认写入本机 `~/.agents/skills/<name>/`，原生读取 `~/.agents/skills` 且无遮蔽的已检测宿主默认免建链，确认不原生读取的已检测宿主按用户选择建链。支持情况待确认时披露缺口，不自动建议建链。核查各宿主专属及兼容目录的同名冲突，共用路径只核查一次并注明关联宿主；仅作兼容核查的目录不自动列为建链目标，可选目标中的同名实体目录须单独确认。

- [SKILL.md](./skills/code-review-and-analysis/SKILL.md) 根据意图选择工作模式，共用取证、反向证伪、风险评估及收敛规则。
- [主动审查](./skills/code-review-and-analysis/references/code-review.md) 用于发现新问题，例如“只看暂存区有没有回归”。
- [问题分析与方案](./skills/code-review-and-analysis/references/issue-analysis.md) 用于定位异常、复核已有意见、比较方案和制定计划，例如“这几条 CR 成立吗”。要求“审查并给出修改方案”时组合两份专项，仍须遵守项目授权流程。
- [仓库与架构分析](./skills/code-review-and-analysis/references/codebase-analysis.md) 用于熟悉项目和梳理架构。例如“带我看懂订单从创建到入库”用 F，“全面审查仓库有哪些缺陷”用 F + A，“比较架构改造方案，选定后给计划”用 F + D，方向确定后接 E。仅审查暂存区仍用 A。默认在对话中回答，可按需附架构图。

支持隐式调用的宿主可按描述匹配。加载根协议的项目按 `AGENTS.md` 第二节执行审查与分析入口要求；当前会话未提供目标 Skill 时按协议降级，不自动安装。自动发现、专项加载及只读子 Agent 能力因宿主而异。

**更新**：通过 `sync-agent-standard` 单独同步整个 Skill 目录（含 `references/`），逐文件对照获批源基线核对字节数和 SHA-256，并核验宿主链接与同名遮蔽。仓库更新不会自动更新已安装副本；同步完成后宿主实际发现与加载状态标为未验证，须重启宿主或新开会话后自行确认。

### 通用轻量改动通道与三级标签

- **T1 轻量直改通道**（`AGENTS.md` §3.2.1）：仅限未命中 T3、无需前置择向、同一模块同一职责、目标与改法明确、≤ 2 个既有普通文件（可附 ≤ 1 个对应既有测试的指定断言）、经渐进式检索闭合影响面（改私有实现但改变外部消费语义亦禁 T1）、Git 已跟踪且无非本次未提交改动且未命中安全/规则/混合请求/自动修复/加载副作用等排除项的写任务；T1 仍加载适用 `.agent/` 基线与栈增量。
- **三级标签与优先级**（`AGENTS.md` 二·4）：领域基线与技术栈增量使用 `[安全]` / `[正确性]` / `[默认偏好]` 三级标签，完整优先级与冲突处理规则以根协议为准；流程条不参与技术定级。

### 维护脚本与行为级 Eval（仓内自维护，不随规则分发）

- **只读维护脚本** [`scripts/agent-standard.ps1`](./scripts/agent-standard.ps1)（Windows PowerShell 5.1+ 零外部依赖，仅作机械核验工具，非 Agent 指令源）：
  - `powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\agent-standard.ps1 -Command audit`：核验 `AGENTS.md` CRLF/LF 字节预算、Skill frontmatter 与 Antigravity 24,000 B 预加载正文上限、跨文件引用/稳定章节锚点及 15 份技术栈受控依赖一致性。
  - `powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\agent-standard.ps1 -Command drift -Targets "D:\projects\app-a" -CheckGlobalSkills`：只读巡检目标项目与本机 `~/.agents/skills/` 漂移（严格 R2 安全读取前置：禁穿透未获准链接、识别 NTFS 硬链接与敏感文件，异常停读报 `incomplete`；个人路径仅由 CLI 传入，绝不写入仓库）。
- **本地参考资料** `docs/harness-examples.md` 由本机维护，不随 Git 分发。缺失不影响自检，存在时只核对路径和文件身份，无法安全确认时返回 `incomplete`。
- **Skill 元信息** 仅检查顶层 `name` 和 `description` 的简单标量，描述支持缩进的折叠或字面量块。空描述、只有行尾注释的描述不通过。重复字段、额外字段、嵌套结构及无法识别的格式转人工复核。此检查不保证完整 YAML 语法或宿主实际加载。
- **行为级评估套件** [`evals/cases.md`](./evals/cases.md) 仅用于人工或隔离环境对照验证 E01–E13，包含 F 仓库与架构分析。各档位对 E04、E07、E08 的每个变体分别实测三次。样本不可信，严禁分发到业务项目。

#### 脚本调用与结果判读

在源仓根目录打开 PowerShell。单个目标用 `-Targets`，直接调用脚本时可传字符串数组。通过 `powershell -File` 批量调用时，用 `-TargetsJson` 传一维 JSON 字符串数组（拒绝嵌套数组和 `null` 元素），路径中的逗号不会被拆开。示例如下，路径请换成实际获准目标。

```powershell
$tool = '.\scripts\agent-standard.ps1'
$targets = @('D:\projects\app-a','D:\projects\app-b')
& $tool -Command probe -Targets $targets -Json
& $tool -Command schema -Json
& $tool -Command verify -Targets $targets -BaselinePath 'D:\review\approved.json' -Json
& $tool -Command drift -CheckGlobalSkills -Json
```

- **先核实读取范围。** 哈希也需要读取全部字节。确认来源、用途与对象身份后再传入目标和基线文件。脚本按名称拦截已知凭据、锁文件（包括 `packages.lock.json`）与可疑配置（如 `secrets.json`、`service-account.json`）。未命中不保证安全，无法判断时停读转人工，不通过改名绕过。合法的普通 JSON、脚本及二进制资源仍可按清单核验。
- `probe` 提供 `evidences`、`recommendedStacks`、`manualCheck` 与逐文件 `gitRecovery.items`。候选命令仅供确认。`entryFilesFound` 只表明路径存在，包含 `.claude/AGENTS.md`、`.grok/rules/` 和旧 `.agent/rules/`。旧目录仍属非受管对象，保留异常提示。退出码为 0 也须核对 `manualCheck`。解释不清的版本、混合语言、跨项目引用和宿主实际入口要再核对。没有规则文件时没有可恢复性证据。仅在 HEAD、索引、磁盘原始字节一致且本地 Git 文件对象可读时认定可恢复。探测禁用按需拉取和对象替换。Git 不支持 `--no-lazy-fetch`、对象缺失、换行转换或权限不明时按未知处理。身份不明先停读，只有身份已知但恢复能力未知才按不可恢复处理。
- `drift` 对 Markdown 比较归一换行后的区分大小写正文，识别独立的“项目运行约定”后缀，其他资源按字节比较。源缺必需入口（项目 `AGENTS.md` 或主副本对应源 `SKILL.md`）或无有效比较项时不得报 `clean`。源完整而目标缺入口属于漂移。仅部署根协议时缺少可选增量目录不算漂移。没有历史分发清单时不能确定哪些增量本应存在。全局巡检比较主副本，不能证明宿主入口或实际加载。
- 退出码 `0` 表示该命令已覆盖的检查未见异常，`1` 表示失败、重叠或漂移，`2` 表示证据缺失、范围不符或无法安全核实，`3` 表示参数或运行异常。逐项看 JSON 中的证据与未决项。任何非零、范围不全、空结果都不能当作验收通过。

#### 写后验收基线 v2.0

`schema` 给出字段说明。下例是仅新增根协议的一个目标，展示如何在**计划定稿前**从已安全核实的源摘要组装候选数据。须先核实目标确实空缺且没有其它规则文件。示例不写磁盘、不产生用户批准，实际使用时须绑定获批快照，禁止写后临时重算替代。

```powershell
$audit = & $tool -Command audit -Json | ConvertFrom-Json
if ($LASTEXITCODE -ne 0) { throw '源自检未通过' }
$root = ($audit.checks | Where-Object name -eq 'AGENTS.md').data
$candidate = @{
    schemaVersion = '2.0'
    sourceRoot = $audit.repoRoot
    sourceBaseline = @(@{relPath='AGENTS.md'; rawBytes=$root.rawBytes; sha256=$root.sha256})
    targets = @(@{
        canonicalPath = 'D:\projects\app-a'
        mode = 'project'
        requiredPaths = @()
        actions = @(@{action='add'; relPath='AGENTS.md'; sourceRelPath='AGENTS.md'})
    })
} | ConvertTo-Json -Depth 10
```

获批、独立写前复核和实施完成后，调用 `verify` 核最终内容。跨轮正式同步默认用 `-BaselinePath` 读取获批后落盘的本次专属基线文件：讨论态只在内存生成 JSON 并记 SHA-256（上面示例不写盘），计划列明 `$env:TEMP` 下 `agent-standard-sync-baseline-<时间戳>-<随机后缀>.json` 完整路径、SHA-256、临时目录不可用时改走 `-BaselineJson` 的回退条件，并列入跨工作区写入与第 1 层删除【暂停点】；获批后一次性以 UTF-8 无 BOM 原子新建写入（位置在源仓与目标目录外），写前复核与写后验收每次读前核文件哈希、中途不改写。临时基线在 `verify` 通过（退出码 `0` 且 `syncAcceptancePassed=true`）且人工核查全部通过后删除；失败/中止在记录并汇报现场后默认同样删除（目标现场仍保留）。只非递归删这一个文件（删前核路径与对象身份一致且哈希未变，不扫目录）；若删前发现路径/身份不符或哈希已变、用户要求审计留存或删除失败，则不删除、保留并报完整路径。用户自有基线文件（如 `D:\review\approved.json`）永不自动删除；细则见同步 Skill 公共门控第 3 条「基线载体与临时文件生命周期」。旧格式缺少逐目标动作，须从可信的计划记录重新核实，不能直接沿用。

`-BaselineJson` 与 `-BaselinePath` 互斥，仅限同一命令内的即时只读核验，在 PowerShell 内用单引号 here-string/变量经进程内 `& $tool` 传入完整基线原文（如 `& $tool -Command verify -Targets 'D:\projects\app-a' -BaselineJson $candidate -Json`），禁止跨轮凭摘要重拼基线替代获批快照。外层 Bash 等宿主如需传 `-BaselineJson` 可改用 `powershell -NoProfile -ExecutionPolicy Bypass -EncodedCommand <脚本UTF-16LE的Base64>`（内部仍以单引号 here-string 赋值并以 `exit $LASTEXITCODE` 收尾；`#< CLIXML` 与 `<Objs>` 在 stderr，须保持 stdout/stderr 分离并直接解析纯 stdout、核退出码，切勿删 stdout 首行，亦勿用 `2>&1` 合并流以免 CLIXML 污染 JSON）；避免 `-File` 内联拼长 JSON 或管道 stdin 传 `powershell -Command -`（后者实测会吞引号、截断多行且出错时退出码仍可能为 `0`）。

| 范围 | 目标与动作 |
|---|---|
| project | 根协议与受管的 `.agent/` 文件逐项列出，源路径同目标相对路径。根协议须为新增、覆盖或合入。仅为获批文件创建必要父目录，仅分发根协议无需创建空目录。 |
| skill | 目标为具体主副本目录，`skills/<name>/` 对应目录根，入口为 `SKILL.md`。脚本和资源逐文件按字节校验，另用 `directories` 列需保留的空目录，父目录自动补齐。不支持的类型报未完成。 |
| host | 目标为宿主 skills 目录，只列选定的同名链接。`link` 的 `linkExpectedTarget` 必须指向同批主副本绝对路径；`unlink` 验最终空缺。替换链接按最终动作列一次，原指向与拆除过程另留写前证据。 |

基线版本必须为字符串 `"2.0"`，路径、模式、动作及摘要也必须是字符串。`sourceBaseline`、`targets`、`actions` 三个数组的每个元素都必须是单个 JSON 对象，合入时的 `customSectionSpec` 也必须是单个对象。JSON 同一对象内的键在解码后不得重复（忽略大小写），不同对象可有同名键。`requiredPaths`、`directories` 各自内部不能重复路径。两种基线输入均执行相同的结构检查，不合格返回 `baseline-invalid` 和退出码 2。

每目标必填 `requiredPaths`，列出经复核仍生效的本目标引用。每条动作填 `relPath` 和 `action`。`add`/`overwrite`/`merge-custom` 须填 `sourceRelPath`（`keep`/`delete`/`link`/`unlink` 不填），按模式对照：`project` 等于 `relPath`（如 `AGENTS.md`）；`skill` 为 `skills/<目标主副本目录名>/<relPath>`（如 `skills/code-review-and-analysis/SKILL.md`，不能简写成 `SKILL.md`）；`host` 仅 `link`/`unlink`，无 `sourceRelPath`。`sourceRelPath` 须已列入 `sourceBaseline` 的 `relPath`，且 `sourceBaseline` 每项都须被动作引用（多余未引用项同样拒验）。非 `add` 的 `keep`/`overwrite`/`merge-custom`/`delete` 须有 `originalSha256`；`merge-custom` 还须有 `expectedSha256` 和 `customSectionSpec.sha256`，分别对应最终文件和紧随原样模板的整个后缀（含分隔换行）。上述校验失败时 `detail` 只给检查脚本行号，不直接显示内部原因（如 `mapping mismatch`）。计划另记原类型、恢复能力、链接指向和必要目录快照。脚本不证明用户已批准、写前未漂移、自然语言引用已全部提取或宿主已实际加载。

#### 隔离回归

用 `powershell -NoProfile -File .\scripts\tests\agent-standard.tests.ps1` 和 `pwsh -NoProfile -File .\scripts\tests\agent-standard.tests.ps1` 分别回归。测试脚本会在 TEMP 中新建并清理本次合成项目，含联接点、硬链接、临时 Git 初始化和暂存。经明确授权后才运行，脚本仅在本次临时仓库建立合成 HEAD，隔离 Git 配置与 Hook，核对干净、换行差异、未暂存及已暂存状态，不提交正式仓库。按目标列出 `PASS`、`FAIL`、`SKIP` 与跳过原因，出现失败返回 1，只有跳过而无失败返回 2，全部通过返回 0。意外中止时未执行项不算通过，先检查中止原因和清理结果。

### 技术栈识别与组合参考

> 本小节仅作项目接入与人工排查参考，**不构成额外必读指令源**；实际加载判定、优先级与冲突处理一律以根 `AGENTS.md`「二、审查分析、决策链与技术栈加载规则」为准。

- **多证据推断示例与反例**（未在嵌套 `AGENTS.md` 显式声明时，按改动文件所属子项目综合至少两类证据）：
  - 依赖清单：`package.json`、`pom.xml`、`build.gradle`、`pyproject.toml`、`requirements.txt` 等（存在时必查）；
  - 锁文件：仅检索目标关键包解析版本，**严禁通读整份 lockfile**；
  - 构建与平台配置：`vite.config.*`、`next.config.*`、`nuxt.config.*`、`tsconfig.json`、`app.json`、`app.config.*`、`metro.config.*`、`project.config.json`、`manifest.json`、`pages.json`（及原生工程目录 `ios/`、`android/` 等结构线索）；
  - 反例：Monorepo 根目录 `package.json`、仓库级 `tsconfig.json` 或单个文件后缀均不足以独立判定目标子项目技术栈；
  - 无依赖清单场景：原生小程序、HBuilderX 项目或轻量脚本以平台工程配置/运行时声明与同类源码综合判定。
- **常见组合参考**（`frontend` / `backend` 分别指 `.agent/frontend-developer.md` 与 `.agent/backend-developer.md`）：

| 项目类型 | 推荐组合 | 适用边界说明 |
|---|---|---|
| 普通 JS / TS 前端 | `frontend` + `js` / `ts` | `js` 与 `ts` 各自独立自包含，按目标代码语言分别匹配（纯语言项目仅需对应语言增量，混合项目按实际涉及语言提供）；纯样式改动不额外触发 |
| Vue 2 / Vue 3 | `frontend` + `js` / `ts` + `vue2` / `vue3` | `vue2` 适用 `>=2.0 <3`，`vue3` 适用 `>=3.0 <4`（两者均显式组合对应语言增量） |
| React | `frontend` + `js` / `ts` + `react` | 主要适用 React 18+，16/17 按兼容部分参考并核对 API（`react` 显式组合对应语言增量） |
| React Native / Expo | `frontend` + `js` / `ts` + `react` + `react-native` | 含 Expo 与裸 RN CLI；原生分支按 RN 平台专有规则执行，Web 分支按实际运行环境执行；不适用 Flutter / uni-app |
| Next.js | `frontend` + `js` / `ts` + `react` + `nextjs` | 区分 App Router（`app/`）与 Pages Router（`pages/`） |
| Nuxt 3+ | `frontend` + `js` / `ts` + `vue3` + `nuxt` | 适用 Nuxt 3/4，不套用于 Nuxt 2 |
| uni-app | `frontend` + `js` / `ts` + `uniapp` + 对应 `vue2` / `vue3` | 不适用 `uni-app x`（`.uvue` / UTS） |
| 原生小程序 | `frontend` + `js` / `ts` + `miniprogram` | 与 `uni-app` 区分，按 `app.json` / `.wxml` 识别（`miniprogram` 显式组合对应语言增量） |
| 移动 H5 / Hybrid WebView | 对应前端组合 + `mobile-h5` | 按移动端运行环境叠加，与框架增量同级 |
| 前端自动化测试 | 对应前端组合 + `frontend-testing` | 项目**已有自动化测试基建**即分发配备；执行时新增/修改测试适用全文，仅运行或排查既有测试适用安全边界与验证衔接 |
| Node.js 后端 | `backend` + `js` / `ts` + `node` | 按目标代码语言分别匹配 `js` 或 `ts`（`node` 显式组合对应语言增量；混合项目按实际涉及语言提供） |
| Java / Python 后端 | `backend` + `java` / `python` | 按子项目语言与运行时选用对应后端增量 |

- **跨领域加载边界提示**：`Next.js` / `Nuxt` 及 Remix、Vite SSR、自研 SSR 等前端全栈项目默认组合仅含 `frontend` 与对应前端框架增量，**不自动跨领域叠加 `.agent/backend-developer.md` 与后端增量**；通用客户端公开产物/SSR 内联安全、跨请求状态与私有缓存隔离、服务端入口认证/权限校验及精简服务端高危安全底线（SQL 参数化与 NoSQL 操作符/结构校验、动态标识符/可写字段白名单、SSRF/命令/路径穿越、Cookie CSRF 缺失上报、受控错误返回）已统一收敛至 `.agent/frontend-developer.md`，`Next.js` 与 `Nuxt` 增量引用该基线并叠加各自框架专有安全边界。复杂事务、交易、幂等与多表数据一致性等完整后端规范仍不在默认组合内，项目如需叠加完整后端规范，请由项目维护者在项目根或子项目嵌套 `AGENTS.md` 中显式声明加载。

### 跨工具加载与兼容（最近核查日期：2026-12-27）

`AGENTS.md` 是开放的 Markdown 指令约定，但不统一规定各工具的发现路径、嵌套范围、覆盖顺序和上下文预算。

- **Codex**：先读全局指引（默认 `~/.codex`，可由 `CODEX_HOME` 指定；优先 `AGENTS.override.md`，否则 `AGENTS.md`），再从项目根向当前目录逐层读取（每个目录最多取一个文件，按 `AGENTS.override.md` → `AGENTS.md` → `project_doc_fallback_filenames` 顺序）；越深优先级越高；项目指令受 `project_doc_max_bytes` 约束（默认 32,768 B（32 KiB））。**CLI `v0.176.0+` 起初始 Skill 列表默认省略描述（仅展示名称与路径）**，推荐显式调用 `$sync-agent-standard`，并在根协议中显式点名 `code-review-and-analysis`。Codex Hooks 在报错、超时或格式异常时工具仍可能继续运行，不构成无条件确定性阻断。[指令文档](https://learn.chatgpt.com/docs/agent-configuration/agents-md) · [技能文档](https://learn.chatgpt.com/docs/build-skills)
- **Claude Code**：`v2.1.277+` 默认设置下，当前工作目录及其上级没有 `CLAUDE.md`、`.claude/CLAUDE.md` 或 `CLAUDE.local.md` 时读取 `AGENTS.md` / `.claude/AGENTS.md`（若内置 AGENTS 插件被禁用、升级首次会话未启用或受 `claudeMdExcludes` 排除则不生效，个人/组织托管 `CLAUDE.md` 与项目级遮蔽条件亦不同）；支持 `claude-md-and-agents-md` 的版本可配置共存。旧版或默认遮蔽时可用 `CLAUDE.md` 首行引入 `@AGENTS.md`。用 `/memory` 核对加载，v2.1.280 前直接读取的 `AGENTS.md` 可能未列出，v2.1.281 前部分会话不支持直接加载。`permissions.deny` 对内置文件工具有效，但无法保证覆盖任意 Shell 或 MCP Server 自访问文件。[记忆文档](https://code.claude.com/docs/en/memory) · [权限文档](https://code.claude.com/docs/en/permissions)
- **GitHub Copilot（CLI / VS Code / 云端 / PR 审查）**：Copilot CLI 支持根目录、工作目录、中间路径及 `.github/copilot-instructions.md`、`.github/instructions/**/*.instructions.md`、`.agents/skills` / `~/.agents/skills`；VS Code 当前 Copilot harness 原生支持嵌套 `AGENTS.md`（`chat.useNestedAgentsMdFiles` 仅作用于已弃用 Local harness）。**注意信任边界**：Copilot Code Review 会从 PR **head 分支**读取自定义指令与 Skills，自动加载不等于信任审查，规则自身变更须以可信基线为准、不以云端 PR 审查作唯一安全证明。[Copilot CLI 文档](https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/add-custom-instructions) · [PR 审查文档](https://docs.github.com/en/copilot/tutorials/customize-code-review)
- **Cursor / Grok Build**（Cursor 已更名 Grok Build，须区分两客户端）：**Agents Window** 支持 `AGENTS.md`、`.cursor/rules/*.mdc`（忽略普通 `.md`）与 `.agents/skills`；**Terminal UI** 支持 `AGENTS.md`、`.grok/rules/*.md` 与 `.cursor/rules/` 顶层 `.md`/`.mdc`，且**会兼容加载 `.claude/rules/` 顶层普通 `.md` 并剥离 frontmatter 作为常驻规则**——因此 `.claude/rules/` 薄桥接仅放路径指针，切勿放入完整技术栈正文以免跨宿主误加载。两客户端 Hook 事件命名与拒绝语义亦不同。[Agents Window 规则](https://docs.grok.com/build/agents-window/rules) · [Terminal UI 规则](https://docs.grok.com/build/features/project-rules) · [技能文档](https://docs.grok.com/build/agents-window/skills)
- **Antigravity**：原生支持 `AGENTS.md`、`GEMINI.md`、`.agents/AGENTS.md`、`.agents/GEMINI.md`、`~/.gemini/AGENTS.md`、`~/.gemini/config/AGENTS.md`、`.agents/rules/*.md`（兼容旧路径 `.agent/rules/*.md`，**勿在本仓 `.agent/` 下新建 `rules/`**）及 `.agents/skills.json`；向上逐级发现至仓库根，不向下扫描。两套独立预算：① 单规则文件展开 `@[label](path)` 后硬上限 **24,000 B**（活跃全局与 `always_on` 规则共享 20,000 token）；② **预加载 Skill 正文（去 YAML frontmatter 后）硬上限 24,000 B**（Skills/工作流/子 Agent/MCP 等定制另共享 20,000 token，按需读取单次上限 800 行或 46,080 B）。`PreToolUse` Hook 返回普通允许仍会继续权限检查。[规则文档](https://antigravity.google/docs/rules/) · [技能文档](https://antigravity.google/docs/skills/)
- **Gemini CLI（存量兼容宿主）**：默认读 `GEMINI.md`（可在 `settings.json` 的 `context.fileName` 配为 `AGENTS.md`，`/memory show` 核查），同层同名 Skill `.agents/skills` 优先。Google 已于 **2026-06-18** 停止个人免费及 Google AI Pro/Ultra 个人账户服务，现仅作企业许可/API Key 存量兼容，个人新用户优先 Antigravity。[上下文文档](https://geminicli.com/docs/cli/gemini-md/) · [迁移公告](https://github.com/google-gemini/gemini-cli/discussions/28017)
- **角色与技术栈目录**：`.agent/`（角色基线）与 `.agent/stacks/`（技术栈增量）均是本仓库自定义约定，不是通用自动发现路径；仅在已加载的项目协议显式指定时读取，宿主工具仍决定指令文件的实际加载顺序。
- **多工具薄桥接（可选）**：接入项目可将 `.agent/stacks/` 作为单一事实源，按宿主机制做薄桥接（零重复维护，具体展开行为按目标客户端实测；桥接文件须经项目维护与审查，仅承担定位、引入与范围声明，不得扩大可信指令源或降低根协议安全与授权要求；下方示例仅演示框架定位，适用的语言增量 `js.md`/`ts.md` 与专项增量仍按根协议匹配，明确组合依赖应一并提供）：
  - Monorepo 子项目：在子项目嵌套 `AGENTS.md` 中声明“本子项目技术栈：Vue 3 + TS（加载 `.agent/stacks/vue3.md`）”，嵌套文件仅声明技术栈与运行命令，不降低根协议安全/授权要求；
  - Claude Code：若使用 `CLAUDE.md` 作为入口，**首行必须先引入根协议**（根目录 `CLAUDE.md` 写 `@AGENTS.md`，`.claude/CLAUDE.md` 写 `@../AGENTS.md`，防根协议失效）；按路径加载技术栈可在 `.claude/rules/vue3.md` 中配 `paths:` glob，正文写「请读取项目根目录下的 `.agent/stacks/vue3.md` 并按其要求执行」；
  - GitHub Copilot：在 `.github/instructions/vue3.instructions.md` 中配置 `applyTo: "**/*.vue"`，正文指示 Agent 读取 `.agent/stacks/vue3.md`（不原生内联外部文件）；
  - Cursor / Grok Build：在 `.cursor/rules/vue3.mdc` 中配置 frontmatter `globs`，正文指示 Agent 读取项目根目录下的 `.agent/stacks/vue3.md`；
  - Antigravity：在 `.agents/rules/vue3.md` 中配置 `trigger: glob` 与 `globs`，可用 `@[vue3](../../.agent/stacks/vue3.md)` 原生内联（计入 24,000 B 单文件上限）或正文路径指针。

### 接入项目推荐补充

- **项目运行约定槽位**：建议在接入项目的根/子项目 `AGENTS.md` 末尾追加精简的 `## 项目运行约定`（根文件追加须严格控制在剩余字节预算内，实测总计 `≤24,000 B`；仅在目标宿主实际加载该子项目指令、适用范围正确且累计预算允许时，方可作为退路放到子项目嵌套 `AGENTS.md`——单仓或仅向上发现的宿主从根目录打开时子目录文件不生效；`.agents/rules/` 仅作定位/引入根或嵌套 `AGENTS.md` 的薄桥接，不承载规则正文），示例如下：
  ```md
  ## 项目运行约定
  - 候选验证命令：`pnpm typecheck` / `pnpm lint` / `pnpm test -- --run`
  - 关键目录：`src/pages/`（页面）、`src/server/`（服务端路由）、`prisma/`（数据模型）
  - 敏感禁区：`.env*`、`deploy/prod/`、`scripts/db-reset.*`
  ```
- **硬门控配置**：`AGENTS.md` 是上下文约束，不是强制配置；需要确定性阻断的硬规则（如禁止 `git push --force`、`rm -rf`、写生产环境或读写 `.env*`/密钥文件），应在具体工具中用 `permissions` / `hooks`（如 Claude Code `permissions.deny`、`PreToolUse`）/ 沙箱模式 / CI 实现。

## 维护建议

修改本协议时注意：

- **单一权威定义与体积预算**：顶部保留精简安全红线速查，第6章作为安全与敏感操作的唯一权威定义，§3.5 仅做简短引用，避免多处复述导致漂移；根 `AGENTS.md` 模板主体控制在 CRLF `≤23,600 B`，为接入项目 `## 项目运行约定` 预留 `≥400 B`（足以容纳上方完整推荐示例且留有余量，含定制段总计仍须 `≤24,000 B`，以防 Antigravity 单文件截断，同时为 Codex 32,768 B 项目预算留足余量；余量不足时仅在宿主支持且适用范围与累计预算允许的前提下放子项目嵌套 `AGENTS.md`，`.agents/rules/` 仅作薄桥接），且安全边界、语义完整与表达准确优先于体积，避免过度精简造成歧义，每次修改后同时实测 CRLF/LF 字节数（以较大工作区字节数为准）并核对宿主累计预算。
- 若新增条款与已有条款存在字面重叠，先确认是否为"同一件事的两次表达"（应合并，保留信息更完整的一版）还是"不同维度的互补"（应保留），避免定义重复且互相矛盾；以清晰实现治理目标为基准，无需为刻意瘦身删减关键边界。
