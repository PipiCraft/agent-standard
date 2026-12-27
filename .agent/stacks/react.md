# React 核心技术栈增量

> 适用：`react >= 18`（覆盖 TS/TSX 与 JS/JSX，Next.js App Router 等专用框架约定见对应可用增量，无对应增量按根协议降级；React 16/17 按兼容部分参考并核对 API；涉及 JS 代码时与 `.agent/stacks/js.md` 组合加载，涉及 TS 代码时与 `.agent/stacks/ts.md` 组合加载）；静态风格项以项目生效配置为准，不放宽 `[安全]` 与 `[正确性]`。

## 组件与版本边界

- `[默认偏好]` 新组件使用函数组件与 Hooks。
- `[正确性]` 修改既有类组件保留原公开契约（迁移须按项目协议获批）；禁止在组件内部嵌套定义子组件（重渲染会重建实例并丢失内部状态）；禁止直接修改 `props`（含嵌套对象/数组）；渲染阶段保持纯净，禁止在渲染期间执行外部状态写入、全局订阅或业务提交副作用（保留渲染期派生计算与 Server Components 合法数据读取）。
- `[正确性]` 按项目 React 版本与工具链选用 API（低于门槛用兼容写法，不为新语法升级依赖）：
  - React 19+ 支持函数组件将 `ref` 直接作为普通 prop 传递（18 及以下须使用 `forwardRef`）；
  - React 19+ 专属 Hook：`useActionState`、`useOptimistic`、`use()` 从 `react` 导入，`useFormStatus` 从 `react-dom` 导入且须在 `<form>` 子组件内调用；React 19.2+ `useEffectEvent` 返回函数**不得**加入 Effect 依赖数组，仅在 Effect 或同组件其他 Effect Event 内部调用、不作为 prop 传递；
  - 未启用 React Compiler 时不假定自动记忆化。
- `[默认偏好]` 不对简单计算或无性能瓶颈处机械套用 `useMemo` / `useCallback` / `React.memo`。

## State、Hooks 与副作用

- `[正确性]` 严格遵守 Hooks 规则：普通 Hooks 仅在函数组件或自定义 Hook（`useXxx`）顶层调用，禁止放进条件、循环或嵌套回调；React 19+ `use()` 可在条件与循环中调用，但仍须位于组件或 Hook 内部且不得放在 `try/catch` 内。
- `[正确性]` 状态更新保持不可变（返回新对象/新数组，禁止原地 `push`/`splice`/改字段）；依赖前值时用函数式更新（`setCount(c => c + 1)`），避免闭包旧值；可由现有 props/state 推导的值在渲染期直接计算，禁止用 `useEffect` + `setState` 做派生同步；受控表单控件在组件生命周期内保持受控模式（避免因 `null`/`undefined` 在受控与非受控间切换），在控件适配边界保留业务空值语义。
- `[正确性]` `useEffect` 仅用于与外部系统同步（订阅、定时器、DOM 操作及由组件显示或依赖变化驱动的数据同步）；由明确用户交互触发的提交与写操作优先置于事件处理函数；依赖数组须完整声明（禁止用注释静默屏蔽 `exhaustive-deps`）；涉及异步请求、定时器或订阅须在 cleanup 中取消/屏蔽旧结果与释放资源，兼容 React 18+ `StrictMode` 开发期双调用。
- `[正确性]` `useRef` 变更不触发重渲染，不用于驱动视图；DOM ref 使用前须判空；避免在渲染期间读写 `ref.current`（惰性初始化除外）。

## 渲染、列表与语言分支

- `[正确性]` 列表渲染提供稳定唯一 `key`（禁用会重排/增删的数组下标）；数值条件渲染避免 `count && <Comp />` 将数字 `0` 渲染到页面（改用 `count > 0 ? ... : null` 或 `Boolean(count)`）。
- `[正确性]` **JS/JSX 项目**：沿用项目既有后缀（`.jsx` 或 `.js`）；纯逻辑模块（自定义 Hook、工具函数）沿用项目既有 JS 模块后缀与构建链约定（如 `.js`/`.mjs`/`.cjs`）。
- `[正确性]` **TS/TSX 项目**：新增含 JSX 的文件用 `.tsx`，纯逻辑默认 `.ts`（既有模块及 `.mts`/`.cts` 等专用后缀遵循项目模块体系）；DOM ref 标明元素类型且初值 `null`（如 `useRef<HTMLInputElement | null>(null)`；通用 TS 类型与安全边界按 `.agent/stacks/ts.md` 执行；`[默认偏好]` 组件 props 优先具名 `interface` / `type` 且不强制套用旧式 `React.FC`）。

## 安全边界

- `[安全]` 禁止将未经筛选的不可信对象直接 `{...untrustedProps}` 展开到原生 DOM 元素（防注入 `dangerouslySetInnerHTML`、非法 `href`/`src` 或事件处理器），动态 `href`/`src` 与原始 HTML 渲染严格遵守 `.agent/frontend-developer.md` `[安全]` 条款。

## 验证衔接

- 验证按 `AGENTS.md` 第7章执行；涉及 TS/JSX 时优先运行项目既有类型检查与 lint（如 `tsc --noEmit`），不擅自装包或改 `tsconfig`。
