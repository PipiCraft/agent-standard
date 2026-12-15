# Nuxt 核心技术栈增量

> 适用：`nuxt >= 3`（区分 Nuxt 3 与 Nuxt 4 目录约定），与 `.agent/stacks/vue3.md` 组合加载；Nuxt 2 按项目既有模式维护，不套用 Nuxt 3/4 API。

## SSR 状态与数据获取

- `[安全]` 禁止在模块顶层用 `ref()` / `reactive()` 保存请求级或用户级状态（SSR 进程跨请求共享会导致跨用户数据串流与数据泄露）；跨组件共享的 SSR 安全状态使用 `useState()`（带唯一 key）或项目既有 SSR 安全状态库。
- `[正确性]` 页面/组件首屏数据获取优先使用 `useFetch` / `useAsyncData`，**允许按 Nuxt 官方标准在 `<script setup>` 顶层 `await useFetch(...)` / `await useAsyncData(...)`（覆盖 `vue3.md` 顶层 `await` 限制）**，避免顶层裸调 `$fetch` 导致服务端与客户端双发请求；两者均可自动生成 key，但在可复用 composable 或共享数据场景显式指定稳定 key，同 key 的指定选项保持一致，并注意 Nuxt 4 中返回 `data` 默认浅响应；交互事件触发的请求（如点击提交）使用 `$fetch`。
- `[正确性]` 保证服务端与客户端首次渲染输出一致，避免 Hydration Mismatch：不在渲染期直接读取 `window`、`document`、`localStorage` 或无固定基准的 `Date.now()` / `Math.random()`；区分环境判断（`import.meta.client` 为 Nuxt 3/4 首选，旧版 3.x 既有代码可沿用 `process.client`，但仅靠环境判断不能保证首屏水合 DOM 一致）与水合隔离，仅客户端渲染逻辑放入 `onMounted`、使用 `<ClientOnly>` 或保持服务端/客户端一致占位。

## 目录约定与服务端边界

- `[正确性]` 遵循项目既有 `srcDir`、自动导入与文件路由约定（Nuxt 3 常规在根目录 `pages/`、`components/`、`composables/`，Nuxt 4 默认移入 `app/` 下；`serverDir` 默认 Nuxt 3 为 `<srcDir>/server`、Nuxt 4 为 `<rootDir>/server`，以实际配置为准），不重复手动注册已自动导入的模块；仅服务端代码放入 `server/` 目录，不从客户端页面直接导入服务端实现。

## 安全边界

- `[安全]` 服务端事件处理器（`server/api/`、`server/routes/`）中严禁将敏感内部错误堆栈直接返回客户端，按项目既有 `createError` 约定返回受控错误结构。
- `[安全]` 私有密钥与服务端配置仅放 `runtimeConfig` 根级自定义字段（仅服务端可读；注意 `runtimeConfig.app` 为框架保留字段可在客户端访问），严禁放入 `runtimeConfig.public`，也不得通过 `useState`、`useFetch` / `useAsyncData` 返回值或 SSR payload 序列化泄露密钥与无关敏感内部字段到客户端 HTML；禁止对未按用户、租户及权限维度可靠隔离的私有数据或响应启用跨请求共享缓存、预渲染或公共缓存策略。
- `[安全]` 所有 `server/api/` 与服务端路由均视为外部可调用入口，须明确访问策略并验证入参：受保护入口必须在服务端独立完成身份认证及当前主体对目标资源的归属与权限校验，直接读库或以服务端凭据获取非公开数据的 SSR 逻辑同样须校验资源归属与权限，公开入口按契约实施必要限流/校验，第三方回调按约定验证来源与签名（修改鉴权逻辑本身按 `AGENTS.md` §3.5 / 第6章标注暂停点）。
- `[安全]` 服务端数据库查询的数据值使用参数化绑定或 ORM 安全接口，动态标识符及可写字段须白名单映射；外部输入驱动的请求校验协议、可信主机及解析/重定向后的实际目标，禁止直接拼接外部输入到命令，文件路径须规范化并限制在受控根目录内；基于 Cookie 的状态变更须具备 CSRF 防护，缺失时上报。
- 涉及复杂事务、交易、幂等或大规模持久化逻辑时，提示由项目维护者在项目根或嵌套 `AGENTS.md` 中显式声明叠加 `.agent/backend-developer.md`，不擅自修改规则文件。

## 验证衔接

- 验证按 `AGENTS.md` 第7章执行（注意 `.nuxt/` 等生成目录；`nuxt typecheck`/`nuxi typecheck` 须先确认无自动安装缺失类型检查器副作用）；`nuxt build`/`nuxi build`/`generate` 等发布构建命令须计划列明或获确认。
