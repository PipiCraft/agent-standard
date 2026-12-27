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
| 审查分析与技术栈加载规则（二） | 前置 `code-review-and-analysis` 审查与分析入口；根文件完整承载 5 步按需加载、跨栈与共享、三级标签与优先级及 3 种降级规则；无明确要求且无匹配领域基线/增量时简述继续并提示缺口，明确依赖缺失或适用文件不可读/截断且影响安全或正确性时暂停 |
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

- **讨论态 / 执行态**（`AGENTS.md` 一）：有副作用操作属执行态；无副作用只读操作及符合第7章第①类（非严格只读可含第②类）的计划前诊断/基线核验免授权（严格只读仅限第①类；不含第6章受限凭据读取或外部拉取），边界不明先确认。
- **方案择向**（`AGENTS.md` §3.2）：主动评估本次必要核查已见的相关上下文（含相邻方法、直接上下游），不为寻找备选额外排查或扩大检索，不影响调用方与影响面的必要核实。即使用户已指定改法，发现可核实改进收益或范围、风险存在显著差异时，仍在出计划或直接执行前一次简报事实、可行选项（含原案）及推荐理由，待择向后仅为所选方案出计划。本次已明确排除、知情选定或委托代选的，除非新事实影响选择，不再重复询问；择向不等于授权，流程豁免限原授权范围，超出须另确认。
- **智能授权响应**（`AGENTS.md` §3.4）：区分澄清回答、参数指令与计划外新要求；含【暂停点】、第6章事先确认事项或安全/契约/路径实质变化均禁止指令穿透。
- **原子任务与暂停点分层**（`AGENTS.md` §3.5、第6章）：第1层【暂停点】在计划内标风险获批后可执行（第6章不可豁免事项跳过完整计划须走第3.2节独立风险确认；改规则、Skill 正文——含 `SKILL.md` 及承载行为指令的引用文件——及权限/Hook/MCP 配置禁走 §3.2.1）；第2层高危操作执行前须复述五要素单独二次确认（同操作同环境且对象清单与分项数量明确时可合为一次，不同操作或环境分别确认）。
- **错误熔断与推送核对**（`AGENTS.md` §3.5、第7章）：区分改前诊断/基线取证（命中既有失败作证据继续）与改动后验证熔断；只读工具/路径/参数操作失误可在原权限内纠正；本次改动直接造成、根因有据且修法明确无歧义的原授权范围内局部错误允许同轮自修重验一次；同错重验仍败或涉范围/设计/安全/契约变化立即熔断上报；每次获批 `push` 前先只读核对上游分支（无上游须明示）、实际远端、目标分支/引用及待推提交范围均在授权内。

## 如何使用

将 `AGENTS.md` 放在项目根目录，并按需一并复制 `.agent/` 下的领域角色基线（`frontend-developer.md`、`backend-developer.md`）与 `.agent/stacks/` 下对应项目语言、框架、运行环境或测试的增量文件（如 `js.md`、`ts.md`、`vue3.md`、`vue2.md`、`react.md`、`react-native.md`、`nextjs.md`、`nuxt.md`、`uniapp.md`、`miniprogram.md`、`mobile-h5.md`、`frontend-testing.md`、`node.md`、`java.md`、`python.md`；其中 `js.md` 与 `ts.md` 各自独立自包含，按目标代码语言分别匹配——纯语言项目仅需对应语言增量，混合项目按实际涉及语言提供相应文件，且框架增量声明的组合依赖应一并复制）。协议对该项目内的所有开发相关请求生效；自动加载、合并和优先级由具体工具决定，并受宿主工具的安全规则与权限限制约束（如系统提示、沙箱/权限模式、组织托管策略）。用户可在当前任务中明确豁免流程性条款；第6章的安全确认不可跳过。

**适用场景**：正式项目、多人协作、改动需要留痕和可追溯的场景。协议整体偏保守——除第3.2.1节通用轻量改动通道或用户当前任务明确豁免的流程步骤外，首次修改仍需要先出计划再执行。若项目仍有大量一次性小改动，可由项目维护者直接修订根 `AGENTS.md` §3.2.1 增补豁免类别和执行边界（下级/嵌套指令不得自行扩大豁免）；Agent 不得自行豁免。

### 通过内置 Skill 分发与同步

本仓库内置项目级技能 [`.agents/skills/sync-agent-standard/SKILL.md`](./.agents/skills/sync-agent-standard/SKILL.md)（技能名：`sync-agent-standard`），用于以本仓库为单一权威源，将 `AGENTS.md`、领域角色基线与匹配的技术栈增量按需分配或覆盖更新到一个或多个目标项目。该目录与向下游分发的 `.agent/` 模板目录物理隔离，不会被误复制到业务项目中。

- **使用方式**：以本仓库作为工作区打开支持 `.agents/skills/` 发现的 Agent 工具（如 Antigravity、Codex 等），在支持隐式发现与匹配的宿主中直接给出目标项目路径或名称并发起同步请求可自动触发；支持显式点名技能的宿主也可直接指定使用 `sync-agent-standard`。
- **调用示例**：
  - 首次接入：`使用 sync-agent-standard，把本项目的规则协议按技术栈分配到 D:\projects\my-vue3-app`
  - 批量覆盖更新：`把 D:\projects\app-a 和 D:\projects\app-b 的规则协议分别同步覆盖一下，以本项目为准`
  - 全局 Skill 同步：`使用 sync-agent-standard，把 skills/code-review-and-analysis 同步到本机全局技能目录`
- **执行流程与安全门控**（严格服从根 `AGENTS.md`，不降低授权与安全要求）：
  1. **只读核查与统一路径安全**：核对源仓状态并记录获批源 SHA-256 基线；两模式共用真实路径解析、源/目标重叠检查与防链接穿透写入边界。项目分发综合嵌套声明、依赖清单、锁文件关键版本、构建配置、源码/测试结构与既有桥接引用推导精确文件清单并闭合组合依赖；全局同步探测本机已安装宿主并分类核查专属目录同名遮蔽。
  2. **先澄清未决项，再出定稿计划**：项目分发发现源仓未提交改动、目标定制段、多余旧文件、本地改动或入口遮蔽（如 `AGENTS.override.md`、未引入 `@AGENTS.md` 的 `CLAUDE.md`）时，以及全局同步发现影响选择的客户端或版本疑问、待建链目标或可选目标中的同名实体目录（实体目录须单独拆题选跳过/替换）时，均先在讨论态澄清选择，范围确定后再提交不含未决项的标准计划。
  3. **分层确认与写前复核**：标准计划标注规则/Skill 正文变更、跨工作区写入与删除第 1 层【暂停点】；触发第 2 层时在计划获批后、写入前按“同操作同环境明确清单可合批、不同操作或环境分别确认”复述五要素单独二次确认；执行前复核源基线与既有目标类型、路径、原指向、内容及恢复能力未发生实质变化。
  4. **无损同步与分层验收**：按获批方案原样拷贝、合入定制段或对选定宿主创建指向主副本的软链接/联接点（不触碰无关配置、`.env*` 与业务代码，不擅自 `commit`/`push`）；完成后按读写分离原则核验获批源基线 SHA-256 与字节数、保留/删除项、链接目标及实际 Git 托管目录的 `git status` / `diff` 范围，并如实区分文件一致性、已知入口/遮蔽核查与“宿主实际加载与生效（一律标未验证）”。

### 通用全局 Skill 托管（`skills/`）

顶层 [`skills/code-review-and-analysis/`](./skills/code-review-and-analysis/SKILL.md) 是跨项目审查与分析 Skill 的权威源，与仓库自用的 `.agents/skills/` 和下游项目的 `.agent/` 分开维护。分发项目协议不会自动安装全局 Skill；通过 `sync-agent-standard` 同步全局 Skill 时，主副本默认写入本机 `~/.agents/skills/<name>/`，原生读取 `~/.agents/skills` 且无遮蔽的已检测宿主默认免建链，确认不原生读取的已检测宿主按用户选择建链。支持情况待确认时披露缺口，不自动建议建链。核查各宿主专属及兼容目录的同名冲突，共用路径只核查一次并注明关联宿主；仅作兼容核查的目录不自动列为建链目标，可选目标中的同名实体目录须单独确认。

- [SKILL.md](./skills/code-review-and-analysis/SKILL.md) 根据意图选择工作模式，共用取证、反向证伪、风险评估及收敛规则。
- [主动审查](./skills/code-review-and-analysis/references/code-review.md) 用于发现新问题，例如“只看暂存区有没有回归”。
- [问题分析与方案](./skills/code-review-and-analysis/references/issue-analysis.md) 用于定位异常、复核已有意见、比较方案和制定计划，例如“这几条 CR 成立吗”。要求“审查并给出修改方案”时组合两份专项，仍须遵守项目授权流程。

支持隐式调用的宿主可按描述匹配。加载根协议的项目按 `AGENTS.md` 第二节执行审查与分析入口要求；当前会话未提供目标 Skill 时按协议降级，不自动安装。自动发现、专项加载及只读子 Agent 能力因宿主而异。

**更新**：通过 `sync-agent-standard` 单独同步整个 Skill 目录（含 `references/`），逐文件对照获批源基线核对字节数和 SHA-256，并核验宿主链接与同名遮蔽。仓库更新不会自动更新已安装副本；同步完成后宿主实际发现与加载状态标为未验证，须重启宿主或新开会话后自行确认。

### 通用轻量改动通道与三级标签

- **通用轻量改动通道**（`AGENTS.md` §3.2.1）：用户明确指定、全仓静态检索排除无关同名项后影响面可完整枚举、逻辑单一可逆的私有/非导出或局部非契约文案改动可直接执行；无法排除动态拼接/反射/字符串查找/自动发现（既有测试运行器按既有规则收集除外）/加载即执行副作用，或涉及公共契约、核心逻辑、规则与 Skill 正文/权限/Hook/MCP 配置、方案择向、混合请求、非跨文件暂停点及安全条款时一律回正常计划。
- **三级标签与优先级**（`AGENTS.md` 二·4）：领域基线与技术栈增量使用 `[安全]` / `[正确性]` / `[默认偏好]` 三级标签，完整优先级与冲突处理规则以根协议为准；流程条不参与技术定级。

### 技术栈识别与组合参考

> 本小节仅作项目接入与人工排查参考，**不构成额外必读指令源**；实际加载判定、优先级与冲突处理一律以根 `AGENTS.md`「二、审查分析与技术栈加载规则」为准。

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

### 跨工具加载与兼容

`AGENTS.md` 是开放的 Markdown 指令约定，但不统一规定各工具的发现路径、嵌套范围、覆盖顺序和上下文预算。

- **Codex**：先读全局指引（默认 `~/.codex`，可由 `CODEX_HOME` 指定；优先 `AGENTS.override.md`，否则 `AGENTS.md`），再从项目根向当前目录逐层读取（每个目录最多取一个文件，按 `AGENTS.override.md` → `AGENTS.md` → `project_doc_fallback_filenames` 顺序）；越深的文件越靠后、优先级越高；项目指令文件受 `project_doc_max_bytes` 预算约束（默认 32,768 B（32 KiB），超限可在 `~/.codex/config.toml` 调高，全局指令另行合并）。[文档](https://learn.chatgpt.com/docs/agent-configuration/agents-md)
- **Claude Code**：`v2.1.277+` 默认设置下，当前工作目录及其上级没有 `CLAUDE.md`、`.claude/CLAUDE.md` 或 `CLAUDE.local.md` 时，读取该路径中的 `AGENTS.md` / `.claude/AGENTS.md`；旧版或已存在上述 Claude 指令文件时默认不直接读 `AGENTS.md`（须在 `CLAUDE.md` 首行引入根协议，或在设置中开启同时读取），可用 `/memory` 检查实际加载状态。[文档](https://code.claude.com/docs/en/memory)
- **GitHub Copilot（CLI / VS Code / 云端）**：Copilot CLI 支持根目录、工作目录、中间目录及 `.github/instructions/**/*.instructions.md`；VS Code 当前 Copilot 会话按相关路径支持嵌套指令（`chat.useNestedAgentsMdFiles` 仅作用于已弃用的 Local harness）；云端代理与 PR 审查以对应客户端文档为准。[Copilot CLI 文档](https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/add-custom-instructions)
- **Cursor / Grok Build**：Grok Build 的 Agents Window 支持 `AGENTS.md` 与 `.cursor/rules/*.mdc`（含 `globs` / `description` / `alwaysApply` frontmatter）。Terminal UI 也读取该目录顶层的 `.mdc`，不读取子目录中的 `.mdc`。两个本地客户端都读 `~/.agents/skills`，各自的其他技能目录见同步技能宿主表。[规则文档](https://docs.grok.com/build/agents-window/rules) · [技能文档](https://docs.grok.com/build/agents-window/skills)
- **Antigravity**：原生支持 `AGENTS.md`、`GEMINI.md` 与 `.agents/rules/*.md`（兼容旧路径 `.agent/rules/*.md`，**勿在本仓库 `.agent/` 下新建 `rules/` 目录**）；从宿主确定的工作区目录向上逐级发现规则直至仓库根目录，不主动向下扫描工作区子目录（以子项目作为工作区打开时可加载该子项目及其祖先目录规则，以客户端实际发现范围为准）；单文件展开 `@[label](path)` 原生内联后硬上限 24,000 B（超限截断），另支持 `@filename` 指针；活动全局与 `always_on` 规则共享 20,000 token 累计预算（超限时较大的规则文件可能降级为路径指针）。[文档](https://antigravity.google/docs/rules/)
- **Gemini CLI**：默认读取 `GEMINI.md`，可在 `settings.json` 的 `context.fileName` 中配置为 `AGENTS.md` 或文件名数组（如 `["AGENTS.md", "GEMINI.md"]`），可用 `/memory show` 检查加载结果。[文档](https://github.com/google-gemini/gemini-cli/blob/main/docs/cli/gemini-md.md)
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
  - 候选验证命令：`pnpm typecheck` / `pnpm lint` / `CI=true pnpm test -- --run`。执行前按第7章核对脚本与钩子副作用，严格只读任务禁写缓存；`CI=true` 为 POSIX Shell 语法，不证明命令无写入副作用。
  - 关键目录：`src/pages/`（页面）、`src/server/`（服务端路由）、`prisma/`（数据模型）
  - 敏感禁区：`.env*`、`deploy/prod/`、`scripts/db-reset.*`
  ```
- **硬门控配置**：`AGENTS.md` 是上下文约束，不是强制配置；需要确定性阻断的硬规则（如禁止 `git push --force`、`rm -rf`、写生产环境或读写 `.env*`/密钥文件），应在具体工具中用 `permissions` / `hooks`（如 Claude Code `permissions.deny`、`PreToolUse`）/ 沙箱模式 / CI 实现。

## 维护建议

修改本协议时注意：

- **单一权威定义与体积预算**：顶部保留精简安全红线速查，第6章作为安全与敏感操作的唯一权威定义，§3.5 仅做简短引用，避免多处复述导致漂移；根 `AGENTS.md` 模板主体控制在 CRLF `≤23,400 B`，为接入项目 `## 项目运行约定` 预留 `≥600 B`（足以容纳上方完整推荐示例且留有余量，含定制段总计仍须 `≤24,000 B`，以防 Antigravity 单文件截断，同时为 Codex 32,768 B 项目预算留足余量；余量不足时仅在宿主支持且适用范围与累计预算允许的前提下放子项目嵌套 `AGENTS.md`，`.agents/rules/` 仅作薄桥接），且安全边界、语义完整与表达准确优先于体积，避免过度精简造成歧义，每次修改后同时实测 CRLF/LF 字节数（以较大工作区字节数为准）并核对宿主累计预算。
- 若新增条款与已有条款存在字面重叠，先确认是否为"同一件事的两次表达"（应合并，保留信息更完整的一版）还是"不同维度的互补"（应保留），避免定义重复且互相矛盾；以清晰实现治理目标为基准，无需为刻意瘦身删减关键边界。
