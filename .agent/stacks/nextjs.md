# Next.js 核心技术栈增量

> 适用：`next` 项目（区分 App Router `app/` 与 Pages Router `pages/`），与 `.agent/stacks/react.md` 组合加载。

## Server / Client 边界（App Router）

- `[默认偏好]` App Router 下默认使用 Server Components，并将 `'use client'` 客户端边界尽量下推到叶子组件。
- `[正确性]` App Router 下使用客户端 Hook（状态、Effect、Context、ref 等）、浏览器 API、交互事件或客户端专用库时，须在客户端边界入口文件顶部声明 `'use client'`。
- `[正确性]` 禁止在 Client Component 中直接导入仅服务端模块（数据库连接、文件系统、`next/headers` 等）；App Router 服务端向客户端传递 props 按 React Flight 协议可序列化类型传递（原生支持 `Date`/`Map`/`Set`/`BigInt`/`Promise`，禁传普通函数、自定义类实例、未注册 Symbol，Server Actions 除外）；Pages Router 的 `getServerSideProps` / `getStaticProps` 走 JSON 序列化（`Date` 等须显式序列化）。
- `[正确性]` 允许同一子项目渐进迁移时 `app/` 与 `pages/` 共存；按目标路由所属目录使用对应的数据获取与导航 API，不在单个路由实现中混用不兼容模式且避免重复路由路径；Pages Router 下 `getServerSideProps` / `getStaticProps` 仅用于服务端逻辑，不泄漏到客户端 bundle。

## SSR 水合、请求隔离与版本边界

- `[正确性]` 保证服务端与客户端首次渲染输出一致，避免 Hydration Mismatch：禁止在渲染期直接依赖非确定性值（`window`、`localStorage`、`Math.random()`、`Date.now()`、本地时区格式化）；浏览器专属逻辑放入 `useEffect` 或按项目既有客户端延迟挂载模式处理。
- `[安全]` 跨请求状态隔离与私有缓存隔离遵守 `.agent/frontend-developer.md` `[安全]` 底线：SSR 进程多请求共享内存，禁止用模块级可变全局变量缓存用户请求态数据。
- `[正确性]` 核对项目 Next.js 版本差异：
  - App Router 中，Next.js 15 起 `params`、`searchParams`、`cookies()`、`headers()`、`draftMode()` 异步化（15 过渡期兼容同步访问，16 彻底移除）；服务端用 `await`，上述 Next.js 请求 API 中仅传入的 `params` / `searchParams` Promise 可在客户端组件（React 19+）用 `use()` 解包（不限制其他合法业务 Promise 传递），`cookies()`/`headers()`/`draftMode()` 严格仅限服务端；
  - 区分数据请求缓存（`fetch`）、路由响应缓存（Route Handler）与页面静态生成/预渲染：14 中 `fetch` 与 GET Route Handler 默认缓存，15+ 默认不缓存；`'use cache'` 于 15 实验性引入、16 需在 `next.config` 显式开启 `cacheComponents: true` 后使用，16 另引入 `proxy.ts` 并移除 `next lint`；动态私有用户数据须核实最终对外响应隔离效果并显式声明动态策略（不因单次 `fetch` 关闭缓存即假定整页或响应不被共享缓存）。

## 安全边界

- `[安全]` 服务端通用安全红线（SQL/NoSQL 参数化与操作符校验、动态标识符/可写字段白名单、SSRF/命令/路径穿越、Cookie CSRF 防护缺失上报、受控错误返回、私有数据跨请求缓存/预渲染隔离及复杂后端显式叠加 `.agent/backend-developer.md` 提示）严格遵守 `.agent/frontend-developer.md` `[安全]` 底线，并叠加以下 Next.js 专有边界：
- `[安全]` 仅允许公开到浏览器的配置才使用 `NEXT_PUBLIC_` 前缀（或 `next.config` 构建注入 `env`）；严禁将数据库凭证、内部密钥、服务端 Token 放入客户端公开配置，或通过 Server Component props、`initialData`、Pages Router `getServerSideProps`/`getStaticProps` 返回值序列化下发到客户端；禁止在共享 `'use cache'` 作用域内缓存未按用户、租户及权限维度隔离的私有数据。
- `[安全]` Server Actions（`'use server'`）、App Router Route Handlers 与 Pages Router API Routes（`pages/api/**`、`src/pages/api/**` 等）均视为外部可调用入口，受保护入口必须在服务端独立完成身份认证与资源权限校验（不得仅依赖前端隐藏或单一 `middleware`/`proxy`），公开入口按契约实施必要限流/校验，第三方回调按契约验证来源真实性（契约规定签名时必须验签），必要校验缺失时上报；直接读库或以服务端凭据调用服务返回非公开数据的 Server Component / `getServerSideProps` / `generateMetadata` 同样须校验当前主体对目标资源的归属与权限（改鉴权逻辑本身按 `AGENTS.md` §3.5 / 第6章标【暂停点】）。

## 验证衔接

- 验证按 `AGENTS.md` 第7章执行（注意 `.next/types` 等生成目录）；`next build` 等发布构建命令须计划列明或获确认。
