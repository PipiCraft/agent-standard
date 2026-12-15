# Next.js 核心技术栈增量

> 适用：`next` 项目（区分 App Router `app/` 与 Pages Router `pages/`），与 `.agent/stacks/react.md` 组合加载。

## Server / Client 边界（App Router）

- `[默认偏好]` App Router 下默认使用 Server Components，并将 `'use client'` 客户端边界尽量下推到叶子组件。
- `[正确性]` App Router 下使用客户端 Hook（状态、Effect、Context、ref 等）、浏览器 API、交互事件或客户端专用库时，须在客户端边界入口文件顶部声明 `'use client'`。
- `[正确性]` 禁止在 Client Component 中直接导入仅服务端模块（数据库连接、文件系统、`next/headers` 等）；App Router 服务端向客户端传递 props 按 React Flight 协议可序列化类型传递（原生支持 `Date`/`Map`/`Set`/`BigInt`/`Promise`，禁传普通函数、自定义类实例、未注册 Symbol，Server Actions 除外）；Pages Router 的 `getServerSideProps` / `getStaticProps` 走 JSON 序列化（`Date` 等须显式序列化）。
- `[正确性]` 允许同一子项目渐进迁移时 `app/` 与 `pages/` 共存；按目标路由所属目录使用对应的数据获取与导航 API，不在单个路由实现中混用不兼容模式且避免重复路由路径；Pages Router 下 `getServerSideProps` / `getStaticProps` 仅用于服务端逻辑，不泄漏到客户端 bundle。

## SSR 水合、请求隔离与版本边界

- `[正确性]` 保证服务端与客户端首次渲染输出一致，避免 Hydration Mismatch：禁止在渲染期直接依赖非确定性值（`window`、`localStorage`、`Math.random()`、`Date.now()`、本地时区格式化）；浏览器专属逻辑放入 `useEffect` 或按项目既有客户端延迟挂载模式处理。
- `[安全]` 禁止用模块级可变全局变量缓存用户请求态数据（SSR 多请求共享进程会导致跨用户数据串流与数据泄露）；按请求隔离上下文。
- `[正确性]` 核对项目 Next.js 版本差异：
  - App Router 中，Next.js 15 起 `params`、`searchParams`、`cookies()`、`headers()`、`draftMode()` 异步化（15 过渡期兼容同步访问，16 彻底移除）；服务端用 `await`，客户端组件**仅对传入的 `params` / `searchParams` Promise** 可在 React 19+ 用 `use()` 解包，`cookies()`/`headers()`/`draftMode()` 严格仅限服务端；
  - 14 中 `fetch` 与 GET Route Handler 默认缓存，15+ 默认不缓存；`'use cache'` 于 15 实验性引入、16 需在 `next.config` 显式开启 `cacheComponents: true` 后使用，16 另引入 `proxy.ts` 并移除 `next lint`；动态用户数据显式声明 `cache: 'no-store'` 或既有动态策略，不依赖隐式缓存。

## 安全边界

- `[安全]` 仅允许公开到浏览器的配置才使用 `NEXT_PUBLIC_` 前缀；严禁将数据库凭证、内部密钥、服务端 Token 加上 `NEXT_PUBLIC_` 或通过 Server Component props、`initialData` 或 Pages Router `getServerSideProps`/`getStaticProps` 返回值序列化下发到客户端；禁止在共享 `'use cache'` 作用域内缓存未隔离用户维度的私有数据。
- `[安全]` Server Actions（`'use server'`）、App Router Route Handlers 与 Pages Router API Routes（`pages/api/**`、`src/pages/api/**` 等）均视为外部可调用入口，须明确访问策略并验证入参：受保护入口必须在服务端独立完成身份认证与资源权限校验（不得仅依赖前端隐藏或单一 `middleware`/`proxy`），公开入口按契约实施必要限流/校验，第三方回调按约定验证来源与签名；直接读库或以服务端凭据调用服务返回非公开数据的 Server Component / getServerSideProps / generateMetadata 同样须在服务端校验当前主体对目标资源的归属与权限（修改鉴权逻辑本身按 `AGENTS.md` §3.5 / 第6章标注暂停点）。
- `[安全]` 服务端数据库查询的数据值使用参数化绑定或 ORM 安全接口，动态标识符及可写字段须白名单映射；外部输入驱动的请求校验协议、可信主机及解析/重定向后的实际目标，禁止直接拼接外部输入到命令，文件路径须规范化并限制在受控根目录内；基于 Cookie 的状态变更须具备 CSRF 防护，缺失时上报；对外仅返回受控错误信息，严禁泄露内部堆栈、敏感配置及凭据。
- 涉及复杂事务、交易、幂等或大规模持久化逻辑时，提示由项目维护者在项目根或嵌套 `AGENTS.md` 中显式声明叠加 `.agent/backend-developer.md`，不擅自修改规则文件。

## 验证衔接

- 验证按 `AGENTS.md` 第7章执行（注意 `.next/types` 等生成目录）；`next build` 等发布构建命令须计划列明或获确认。
