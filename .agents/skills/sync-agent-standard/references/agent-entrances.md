# 本机 Agent 安装标记与 Skill 入口

沿用仓库 2026-12-27 核查记录。只作入口定位参考；建链须按 Skill 正文单独确认。

> 状态分四类：**官方确认 / 版本条件支持 / 存量兼容 / 待确认**。安装以第 3 列专属目录为准，可执行文件仅作辅助并排除含 `shim` 或位于其他软件目录（如编辑器 `bin`）的转发器；共享目录（`~/.agents/skills`、`~/.gemini/skills`）或公共祖先（`~/.gemini`）不能单独判定安装。探测仅查静态路径与 PATH，**禁调用会触发自动导包的 `Get-Command` 精确查法，禁执行宿主命令**。第 5 列为“是”时原生读 `~/.agents/skills`，第 4 列仅查同名遮蔽，不作同步或建链目标。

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
