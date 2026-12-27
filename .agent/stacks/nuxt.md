# Nuxt 核心技术栈增量

> 适用：`nuxt >= 3`（区分 Nuxt 3 与 Nuxt 4 目录约定），与 `.agent/stacks/vue3.md` 组合加载；Nuxt 2 按项目既有模式维护，不套用 Nuxt 3/4 API。

## SSR 状态与数据获取

- `[安全]` 遵守 `.agent/frontend-developer.md` `[安全]` 跨请求状态隔离：禁止在模块顶层用 `ref()` / `reactive()` 保存请求级或用户级状态；跨组件共享的 SSR 安全状态使用 `useState()`（带唯一 key）或项目既有 SSR 安全状态库。
- `[正确性]` 页面/组件首屏数据获取优先使用 `useFetch` / `useAsyncData`，**允许按 Nuxt 官方标准在 `<script setup>` 顶层 `await useFetch(...)` / `await useAsyncData(...)`（覆盖 `vue3.md` 顶层 `await` 限制）**，避免顶层裸调 `$fetch` 导致服务端与客户端双发请求；自动生成或显式指定的 key 均须与实际数据身份及预期共享范围一致（可复用 composable 或多实例并发调用下自动 key 无法区分时须显式指定稳定 key，随影响结果的关键参数变化或使用响应式输入驱动更新，不在可见 key 中嵌入敏感凭据），同 key 的指定选项保持一致，并注意 Nuxt 4 中返回 `data` 默认浅响应；交互事件触发的请求使用 `$fetch` 或项目既有合规请求封装。
- `[正确性]` 保证服务端与客户端首次渲染输出一致，避免 Hydration Mismatch：不在渲染期直接读取 `window`、`document`、`localStorage` 或无固定基准的 `Date.now()` / `Math.random()`；区分环境判断（`import.meta.client` 为 Nuxt 3/4 首选，旧版 3.x 既有代码可沿用 `process.client`，但仅靠环境判断不能保证首屏水合 DOM 一致）与水合隔离，仅客户端渲染逻辑放入 `onMounted`、使用 `<ClientOnly>` 或保持服务端/客户端一致占位。

## 目录约定与服务端边界

- `[正确性]` 遵循项目既有 `srcDir`、自动导入与文件路由约定（Nuxt 3 常规在根目录 `pages/`、`components/`、`composables/`，Nuxt 4 默认移入 `app/` 下；`serverDir` 默认 Nuxt 3 为 `<srcDir>/server`、Nuxt 4 为 `<rootDir>/server`，以实际配置为准），不重复手动注册已自动导入的模块；仅服务端代码放入 `server/` 目录，不从客户端页面直接导入服务端实现。
- `[正确性]` Nuxt 4 根级 `shared/` 仅放 `app/` 与 `server/` 共用且运行环境无关的代码（不得导入 Vue/Nuxt 组合式 API、`#app` 或 Nitro 服务端 API）；默认仅自动导入 `shared/utils/` 与 `shared/types/` 直属文件，嵌套目录需核对 `imports.dirs` 与 `nitro.imports.dirs`；未纳入自动导入的文件通过 `#shared` 显式引用，且 `shared/` 会同时进入两侧 TS 上下文。

## 安全边界

- `[安全]` 服务端通用安全红线严格遵守 `.agent/frontend-developer.md` `[安全]` 底线，并叠加以下 Nuxt 专有边界：
- `[安全]` 服务端事件处理器（`server/api/`、`server/routes/`）按项目既有 `createError` 约定返回受控错误结构，严禁向客户端暴露内部错误堆栈。
- `[安全]` 使用 `runtimeConfig` 时，私有密钥与服务端敏感配置仅放根级自定义字段（仅服务端可读；注意 `runtimeConfig.app` 为框架保留字段可在客户端访问），严禁放入 `runtimeConfig.public`（项目既有安全的服务端密钥/配置来源保持原契约）；严禁通过 `useState`、`useFetch` / `useAsyncData` 返回值或 SSR payload 序列化泄露密钥与无关敏感内部字段到客户端 HTML。
- `[安全]` 所有 `server/api/` 与服务端路由均视为外部可调用入口，受保护入口及直接读库或以服务端凭据获取非公开数据的 SSR 逻辑必须在服务端独立完成身份认证及当前主体对目标资源的归属与权限校验，公开入口按契约限流/校验，第三方回调按契约验证来源真实性（契约规定签名时必须验签），必要校验缺失时上报（改鉴权逻辑本身按 `AGENTS.md` §3.5 / 第6章标【暂停点】）。

## 验证衔接

- 验证按 `AGENTS.md` 第7章执行（注意 `.nuxt/` 等生成目录；`nuxt typecheck`/`nuxi typecheck` 须先确认无自动安装缺失类型检查器副作用）；`nuxt build`/`nuxi build`/`generate` 等发布构建命令须计划列明或获确认。
