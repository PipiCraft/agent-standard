---
name: sync-agent-standard
description: >-
  以本仓库（agent-standard）为权威源，将 AGENTS.md、领域角色基线（.agent/*.md）与匹配的技术栈增量（.agent/stacks/*.md）按需分配、覆盖同步到一个或多个目标项目，或将通用全局技能（skills/<name>/）同步到本机全局 ~/.agents/skills 目录、按需链接到未原生读取该目录的已检测宿主（并核查同名遮蔽），完成逐文件哈希与链接校验。当用户要求把本项目的规则协议或全局技能分发、同步、分配或覆盖更新到其他仓库/目录时使用本技能。
---

# 规则协议分发与同步（sync-agent-standard）

本技能固化以 `agent-standard` 为单一权威源向目标项目分发规则协议，或向本机全局目录同步通用 Skill 的标准流程。机械探测、漂移巡检与写后一致性核验优先调用本仓只读脚本 `scripts/agent-standard.ps1`（非 Windows 环境按同等安全与读写分离规则手工核验）。

> 宿主兼容表最近核查日期：**2026-12-27**。Codex CLI `v0.176.0+` 初始列表默认省略描述，推荐显式调用 `$sync-agent-standard`。

## 公共门控与执行约束

1. **治理边界**：本技能仅固化操作步骤，不构成授权或安全豁免；状态划分、计划确认、【暂停点】、高危二次确认及验证披露严格遵守本仓 `AGENTS.md`（改规则与 Skill 正文——含 `SKILL.md` 及行为指令引用——禁走 T1/§3.2.1；第6章门控绝不豁免）。
2. **读写分离与脚本职责**：严禁将只读核查与写操作混并在同一命令中。`scripts/agent-standard.ps1` 严格只读，仅输出客观事实数据，**不自行认定输入已获批，也不输出可执行写命令**；未提供获批基线时严禁报告同步验收通过。 独立只读项可合批，但每项结果、退出码均须单独核实，禁用末项掩盖失败。
3. **统一文件系统安全与三阶段时间点证据分离（R2 / R3）**：
   - **安全读取前置与路径重叠检查**：项目分发先调 `probe -Targets <单目录>` 或 `probe -TargetsJson <目录数组 JSON>`（批量统一核查）或按同等逻辑解析规范路径与祖先链，核查源路径、全部目标路径及拟删目录间的同一、包含、别名与重叠关系（链接本体按本体路径判定，原指向不得成写入或删除对象；同一获批目标树父目录创建与子项、已确认宿主链接及获批分阶段替换除外）。发现源/目标重叠、跨目标包含重叠（如 `app` 与 `app/packages/admin`）、未获准链接、未知重解析点、NTFS 硬链接、权限受限或对象身份不明，立即停止对应读取并暂停澄清。敏感核查采用白名单可读文件类型与字段，禁读 `.env*`/`*.pem`/`*.key` 等真实凭据与整份 lockfile（含 `packages.lock.json`）。计算摘要同样属于读取。脚本拦截已知文件名不能证明其余资源安全，先按来源和用途核对资源及基线文件，不明时停读转人工，不为判定敏感性预读正文。探测仅提供线索，仍须核查别名、实际对象身份与最近既有祖先，未核清禁止继续读取或写入。
   - **三阶段独立证据（禁倒推合规）**：① **计划基线**：计划定稿前记录候选源清单（相对路径、字节数、SHA-256）及目标基线（规范路径、对象原类型、Git 恢复能力 `recoverable|unrecoverable|unknown`、覆盖/保留/删除文件 SHA-256、拟替换实体目录递归清单与文件数、链接原指向；未知绝不归入可恢复）；批准后将基线绑定到实际获批内容，禁写后追认；② **写前复核**：写入前独立复核源基线与目标全部基线项未发生实质变化（纯新增复核路径仍空缺，替换链接/实体目录在拆除后再复核空缺；写前复核仅降低而非彻底消除 TOCTOU），任一项变化或无法核实即暂停重核；③ **写后验收**：`verify -TargetsJson <目录数组 JSON> -BaselinePath <基线文件>` 仅对可观察最终状态与获批基线一致性负责，**不得由写后结果反推写前条件曾满足**；缺少写前复核证据禁报全流程合规。
   - **基线载体与临时文件生命周期**：跨轮正式同步默认落盘固定基线文件供 `verify -BaselinePath` 读取；脚本只读，落盘与清理由执行方负责。
     - **定稿前（只读不写盘）**：内存生成完整 v2.0 基线 JSON 并记字节数与 SHA-256；计划列明源/目标摘要、临时文件完整路径（默认 `$env:TEMP` 下 `agent-standard-sync-baseline-<时间戳>-<随机后缀>.json`，不建目录）与 SHA-256，列入跨工作区写入与第 1 层删除【暂停点】，并预先声明临时目录不可用时的内存回退条件。
     - **获批后落盘与同源自验**：写前复核前一次性以 **UTF-8 无 BOM** 原子新建写入（位置须在源仓与所有目标目录外、路径与链接安全按本条 R2 前置核对，写后核哈希）；写前复核与写后 `verify -BaselinePath` 每次读前均核文件 SHA-256 等于计划值，中途不改写。哈希不符或文件缺失立即暂停，禁按当前现状重算或另造基线替代（守禁倒推）。
     - **`-BaselineJson` 边界与回退**：仅限同一命令内的即时只读核验，基线原文须在当前上下文完整可取得，以变量/here-string 经进程内 `&` 传入并核退出码与 `syncAcceptancePassed`（跨宿主传参注意见 `README.md`）。**禁**跨轮凭摘要重拼基线。若 `$env:TEMP` 不可写/不可读，仅当符合计划预先声明的回退条件（原文完整且核哈希一致）时改走同命令 `-BaselineJson`（免除该文件写入/删除项），否则暂停更新计划获批，不得擅改落其他目录。
     - **清理与留存**：写后 `verify` 退出码 0、`syncAcceptancePassed=true` 且第 4 步人工核查全部通过后，删除本次创建的该基线文件；**失败/中止在记录并汇报现场后默认同样删除**（目标文件现场仍禁自动回滚）。删前须核路径与对象身份同计划一致且哈希未变，仅限非递归单文件删除（禁 `-Recurse` 与通配扫目录）；**若删前发现路径/身份与计划不符或哈希已变，不删除，保留并报完整异常/残留路径**。用户明确要求审计留存或删除失败时亦保留并报完整路径（删不掉只报残留路径、不改验收结论）；用户自有基线文件永不自动删除。
   - **恢复能力逐项审查**：先核对象身份，身份不明停读，不以二次确认代替。安全对象逐项核 Git 托管根（含上级）、忽略/跟踪、HEAD/索引/本地内容。仅恢复能力未知按不可恢复处理。所有阶段执行 Git 前先排除 fsmonitor、过滤器、外部 diff 等副作用；不能证明安全时不运行，标未核实。
4. **分层授权门控（细则以 `AGENTS.md` §3.5 与第6章为准）**：
   - **第1层【暂停点】**：标准计划须标注规则/Skill 正文变更、跨工作区写入（明示可能需沙箱外权限）与任何文件/目录删除项。
   - **第2层单独二次确认（禁与计划批准合并）**：凡丢弃未提交/已暂存改动，或整体覆盖、删除非本次产生且版本控制无法恢复（含 `unknown`）的既有文件/实体目录，须在计划获批后、写入前另行复述五要素单独确认（同实际操作且同环境、清单与分项数量明确可合一次，不同操作或环境分别确认；任一要素变化重确认，数量不明暂停）：① **实际操作**（区分覆盖/删除/替换实体目录）；② **对象**（逐仓精确路径）；③ **环境**（本机目标路径及与工作区关系）；④ **范围**（项目分发仅改获批规范，禁改目标 `.claude/`；全局同步仅操作获批主副本、宿主链接及必要父目录；两种模式均禁碰无关配置、`.env*`、无关 worktree、业务代码与源仓）；⑤ **数量**（变更文件数及分项数量，替换实体目录须为递归文件数）。
5. **分发排除边界与报告去重**：
   - **项目规则分发走白名单**：仅分发获批的 `AGENTS.md`、`.agent/*.md` 与 `.agent/stacks/*.md`；**严禁将仓库根级 `.agents/skills/`、`skills/`、`scripts/`、`docs/`、`evals/` 误分发到业务项目**。
   - **全局 Skill 同步走完整清单**：按选定 `skills/<name>/` 的获批完整目录树递归同步，**不得因目录同名而静默排除 Skill 内部合法子目录（如 `skills/<name>/scripts/`）**。
   - 交付以表格汇总逐文件/逐链接核验（正文不重复复述），并独立区分四项结论：**文件一致 / 已知入口与遮蔽核查 / 写前复核履行情况 / 宿主实际加载与生效（一律标未验证）**。

---

## 项目规则分发模式

### 1. 源仓与目标批量只读探测
1. 核对源仓 `git --no-optional-locks status -uall`（存在未提交/未跟踪改动先在讨论态澄清是否以当前工作区为源）；调用 `powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\agent-standard.ps1 -Command probe -TargetsJson <目录数组 JSON> -Json`（非 Windows 按公共门控第 3 条手工核查）。
2. 基于 `probe` 输出与 `AGENTS.md` 第二节复核每个目标项目（或 Monorepo 子项目）：
   - **多证据技术栈判定**：嵌套 `AGENTS.md` 声明优先（与依赖矛盾上报），未声明综合依赖清单、锁文件关键包版本（禁通读整份 lockfile）、构建/平台配置与源码/测试结构至少两类证据，闭合全部组合依赖（`oneOf` 如 `uniapp` 选 `vue2`/`vue3` 按子项目上下文分别判定再合并最终清单；不自动跨领域叠加前后端基线，除非目标显式声明）。
   - **入口遮蔽、定制段与恢复能力**：核查 `AGENTS.override.md`、`CLAUDE.md`、`.claude/CLAUDE.md`、`CLAUDE.local.md`、`.claude/AGENTS.md`、`.grok/rules/`、旧 `.agent/rules/`、`GEMINI.md`、`.agents/AGENTS.md`、`.agents/GEMINI.md`、`.agents/rules/`、`.claude/rules/`、`.cursor/rules/`、`.github/instructions/` 等入口遮蔽（存在不代表生效，旧入口告警不授予改动权限）；核查既有 `AGENTS.md` 末尾项目定制段（如 `## 项目运行约定`，严禁静默覆盖）与多余旧文件；核查 Git 恢复能力（`recoverable|unrecoverable|unknown`）。
3. **讨论态先澄清未决项**：存在源仓未提交改动选用、定制段处理（合入且核 `≤24,000 B` vs 纯模板覆盖）、多余旧文件删留、本地未提交改动或影响接入的入口遮蔽时先澄清；定稿前按拟保留定制段、嵌套声明与可信桥接复核必需引用与依赖闭合，更新源/目标基线。

### 2. 分层确认、无损执行与基线验收
1. 提交不含未决项的标准计划（列获批源基线摘要、目标规范路径与技术栈依据、逐文件新增/覆盖/保留/删除清单、入口遮蔽、【暂停点】及风险、步骤与验证）；命中第 2 层时在计划获批后、写入前单独五要素二次确认。
2. 执行前完成**写前复核**（确认源摘要与目标全部基线项未变）；仅按获批写入清单创建必要父目录，使用或创建前核对路径及祖先无未获准链接；仅分发根协议无需创建空 `.agent/`、`.agent/stacks/`，不擅自清理已有目录；按原样字节拷贝写入（保留 UTF-8 与换行），获批合入定制段保持模板主体一致，仅删获批旧文件、保留项不改写；禁改目标 `.claude/`、`.env*`、业务代码或源仓，未经要求禁 `git add`/`commit`/`push`。
3. Windows 使用 `schema -Json` 查看 v2.0 契约，按批准前记录的清单与摘要调用 `verify -TargetsJson <目录数组 JSON> -BaselinePath <获批基线文件>`（临时基线落盘、哈希核验与清理/留存按公共门控第 3 条「基线载体与临时文件生命周期」执行；同一命令内的即时只读核验可用 `-BaselineJson`，二选一）。每个目标分别列动作、必需引用 `requiredPaths`，保留项必须提供写前哈希；`add`/`overwrite`/`merge-custom` 的 `sourceRelPath` 须等于目标 `relPath`（如 `AGENTS.md`、`.agent/<name>.md`）。缺失、冲突、未支持或旧基线证据不足时不予验收。脚本不判定批准，不得事后补造。非 Windows 按同等标准手工核验。
4. 逐项目核对根协议、完整 `.agent/` 树、获批新增/覆盖文件的哈希及字节数、定制段主体/后缀/完整文件及预算、保留项哈希、删除项确实空缺。按实际子项目核必需引用、适用规则及组合依赖，不能仅靠脚本返回值。安全条件允许时核对源仓与 Git 托管目标的 `git --no-optional-locks status -uall` 及安全路径工作区/暂存区差异，忽略项另核。按公共门控第 5 条分列四项结论，提示用宿主命令（如 `/memory`）核实加载。

---

## 全局 Skill 同步模式（可选）

主副本写入 `~/.agents/skills/<name>/`，对未原生读取 `~/.agents/skills` 的已检测宿主按用户选择建链，并核查全部已检测宿主的专属与兼容目录同名冲突。

### 宿主名单（最近核查：2026-12-27）

> 状态分四类：**官方确认 / 版本条件支持 / 存量兼容 / 待确认**。共享目录（`~/.agents/skills`、`~/.gemini/skills`）或公共祖先（`~/.gemini`）不能单独证明某宿主已安装；目录存在仅证明文件系统痕迹。探测仅检查静态路径与 PATH 可执行文件，**禁调用会触发自动导包的 `Get-Command` 精确查法，禁执行宿主命令**。

| 宿主 | 状态 | 探测路径 / 可执行名 | 全局技能目录（含兼容核查） | 原生读 `~/.agents/skills` |
| --- | --- | --- | --- | --- |
| [Antigravity](https://antigravity.google/docs/skills/) App / CLI | 官方确认 | `~/.gemini/config`、`~/.gemini/antigravity-cli` | `~/.gemini/config/skills`（同名优先）；CLI 另查 `~/.gemini/antigravity-cli/skills`、`~/.gemini/skills` | 是（预加载正文 ≤24,000 B） |
| [Codex](https://learn.chatgpt.com/docs/build-skills) | 官方确认 | `~/.codex` / `codex` | `~/.agents/skills`；兼容查 `~/.codex/skills` | 是（同名可能并列；0.176+ 省略描述） |
| [Cursor / Grok Build](https://docs.grok.com/build/agents-window/skills) Agents Window | 官方确认 | `~/.cursor` / `cursor` | `~/.cursor/skills`；兼容查 `~/.claude/skills`、`~/.codex/skills` | 是 |
| Grok Build Terminal UI | 官方确认 | `~/.grok` / `grok` | `~/.grok/skills` | 是 |
| [GitHub Copilot](https://docs.github.com/en/copilot/concepts/customizations/agent-skills) | 官方确认 | `~/.copilot` / `copilot` | `~/.copilot/skills` | 是 |
| [OpenCode](https://opencode.ai/docs/skills) | 官方确认 | `~/.config/opencode` / `opencode` | `~/.config/opencode/skills`；兼容查 `~/.claude/skills` | 是 |
| [Cline](https://docs.cline.bot/getting-started/config) | 版本条件支持 | `~/.cline` | `~/.cline/skills` | 支持（版本不明按待确认） |
| [Kiro](https://kiro.dev/docs/cli/skills/) | 版本条件支持 | `~/.kiro` / `kiro` | `~/.kiro/skills` | CLI 3.7.1+ 是（专属优先）；他版待确认 |
| [Pi](https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/skills.md) | 官方确认 | `~/.pi/agent` / `pi` | `~/.pi/agent/skills` | 是 |
| [Devin Local](https://docs.devin.ai/desktop/devin-local/customizations) | 官方确认 | `~/.config/devin` | `~/.config/devin/skills` | 是 |
| [Claude Code](https://code.claude.com/docs/en/skills) | 官方确认 | `~/.claude` / `claude` | `~/.claude/skills` | 否（检测到供选建链） |
| [Gemini CLI](https://geminicli.com/docs/cli/skills/) | 存量兼容 | `~/.gemini/settings.json` / `gemini` | `~/.gemini/skills` | 是（`.agents/skills` 优先；2026-06-18 停个人免费/Pro/Ultra） |
| [Roo Code](https://github.com/RooCodeInc/Roo-Code-Docs/blob/main/docs/sunset.md) | 存量兼容 | `~/.roo` | 仅兼容查 `~/.roo/skills` | 已于 2026-05-15 停服归档，不再推荐常规建链 |
| Windsurf（旧版） | 存量兼容 | `~/.codeium/windsurf` / `windsurf` | 仅兼容查 `~/.codeium/windsurf/skills` | 待确认（旧目录不证仍在使用） |
| [TRAE](https://docs.trae.ai/ide/skills) | 待确认 | `~/.trae` / `trae` | `~/.trae/skills`（路径待确认） | 待确认 |

### 1. 只读核查与目标选择
1. 核对源 `skills/<name>/` 递归 SHA-256 基线、frontmatter（`name` 一致、`description` 非空、预加载正文 `≤24,000 B`）及源仓 `git status`；默认主副本 `~/.agents/skills/<name>/`（禁把单 Skill 散写到技能根目录）。 源有未提交/未跟踪项时先澄清是否以工作区为源。递归核对主副本实际清单、本地差异和上级 Git 托管情况；多余项默认保留并记录原始 SHA-256，删除须另获批。
2. 按公共门控第 3 条解析路径与祖先链，核查重叠与防链接穿透；用 `LinkType`/`lstat`（**禁凭 `Test-Path` 判悬空链接不存在**）将已检测宿主去重路径分类：`不存在` / `已链接`（指向主副本，跳过）/ `悬空链接` / `指向别处的链接` / `实体目录`（递归计文件数与恢复能力）/ `普通文件占位或未知重解析点` / `权限受限未核查`。后三类不默认进入拆建链。 按对象本体规范路径去重，列全关联宿主、用途和处置影响；权限受限须披露。兼容核查不产生建链候选。
3. **讨论态目标选择**：原生支持且无遮蔽自动免问；标注“待确认/存量兼容”披露缺口不推荐建链；标注“否”的 `不存在`/`悬空`/`指向别处` 供选（默认空选/仅写主副本）；任意专属目标的 **`实体目录` 须单独拆题选「跳过（推荐）/ 替换为链接」**（注明递归文件数与清理风险）。 原生支持宿主的专属目录若有悬空或异指链接，单列原指向、影响并澄清，禁止默认替换。共享路径选择冲突先澄清。

### 2. 分层确认、安全同步、非递归拆建链与验收
1. 基于选定范围提交标准计划（不含未决项）；命中第 2 层按同操作同环境复述五要素单独确认。
2. 写入前完成**写前复核**；按相对路径建子目录逐文件原样拷贝主副本（避嵌套），仅删获批旧文件、保留项不改写。
3. **链接处理（仅已选定且获批目标）**：
   - **非递归安全拆链**：拆旧链接前复核类型/路径/原指向未变；仅操作已确认的目录软链或联接点本体，不跟随删除目标，不使用递归删除（**严禁 `Remove-Item`、`rm -r`、`ln -sf` 强制覆盖、失败自动改复制，亦严禁跨 Shell 绕过宿主限制**）；使用宿主允许且经验证安全的非递归方式（如 POSIX 确认软链后无尾斜杠 `rm`，Windows 宿主允许的非递归目录链接移除 API/命令），无安全可用方式时立即暂停。
   - 删获批替换实体目录前复核其仍为实体目录且清单/内容/恢复能力未变；新建链接前复核目标确实空缺，一律指向主副本绝对真实路径（Windows `SymbolicLink`/`Junction`，POSIX `ln -s`）。
   - 任一步失败即停并汇报现场，禁自动回滚；禁碰未选定/跳过/未核查宿主目录、无关全局 Skill、宿主配置或源仓。
4. **基线验收**：主副本逐文件比对获批源基线 SHA-256 与字节数、保留/删除项与目录树；逐链核对 `LinkType` 与解析目标等于主副本真实路径；核查源仓及实际受 Git 托管目标的 `git status`/`diff`；按公共门控第 5 条分列四项独立结论，宿主实际加载一律标“未验证”。 使用脚本时，主副本模式 `skill` 将 `skills/<name>/` 映射到同名副本根；宿主模式 `host` 只核已选 skills 目录下的同名链接。资源按原始字节核验；不支持的资源类型须列未核项，不得漏掉或宣称全部通过。 临时基线落盘与清理按公共门控第 3 条「基线载体与临时文件生命周期」执行。`sourceRelPath` 仅在 `add`/`overwrite`/`merge-custom` 动作中填写（`keep`/`delete`/`link`/`unlink` 不填）：`skill` 模式填 `skills/<目标主副本目录名>/<relPath>`（如 `skills/code-review-and-analysis/SKILL.md`，目录名取目标主副本路径末级目录名），不能简写成 `SKILL.md`；该路径必须在 `sourceBaseline` 中，且 `sourceBaseline` 每项都须被至少一个动作引用（多余未引用项同样拒验）。`host` 模式仅 `link`/`unlink`，无 `sourceRelPath`。映射或结构不符时 `verify` 返回 `baseline-invalid`（退出码 `2`），`detail` 只给错误行号、不输出 `mapping mismatch` 字样。
