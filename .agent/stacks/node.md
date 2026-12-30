# Node.js 后端核心技术栈增量

> 适用：Node.js 后端服务/脚本（按根协议多证据判定模块规范与目标代码语言；兼容 Express、Fastify、Koa、NestJS 等；涉及 JS 代码时与 `.agent/stacks/js.md` 组合加载，涉及 TS 代码时与 `.agent/stacks/ts.md` 组合加载）。

## 模块、异步与事件循环

- `[正确性]` 综合文件扩展名（`.mjs`/`.cjs`/`.mts`/`.cts`）、最近 `package.json` 的 `type` 字段及项目运行时/构建链识别模块规范（ESM 或 CommonJS `require`），不混用与目标执行方式不兼容的导入导出语法（不误禁 CJS 中合法动态 `import()` 等模块互操作），不擅自修改 `package.json` 的 `type` 或构建配置；若使用 Node 原生 TypeScript 类型擦除，须核对目标 Node 版本、模块/扩展名解析及不可擦除语法限制（见 `.agent/stacks/ts.md`）。
- `[正确性]` 所有 `Promise` 链与 `async` 函数必须可靠传播或捕获异常，严禁悬空 Promise（floating promise）或空 `catch` 吞错；Express 4 等不会自动捕获异步路由异常的框架，须沿用项目既有的异步错误包装或显式 `next(err)`（Express 5 已原生捕获返回 Promise 的异步路由异常）。
- `[正确性]` 禁止在请求处理热路径中调用同步阻塞 I/O（`fs.readFileSync`、大体积同步加解密/压缩）或长耗时 CPU 密集循环阻塞事件循环；大文件传输优先使用流（Stream）并正确处理 `error` 事件与背压，防止进程崩溃或内存溢出。
- `[正确性]` 数据库连接池、Redis 客户端、定时器和文件流须按项目既有生命周期钩子优雅释放，不按单次请求重复创建连接池；外部 HTTP/RPC 调用与长耗时任务须设置明确超时并按运行环境传递取消信号（如 `AbortSignal` / `AbortController` 或框架请求中止钩子），防止客户端断开或超时后持续占用连接、句柄或产生孤儿写操作。
- `[正确性]` 缺失关键环境变量或配置值不合法时，按项目既有配置校验约定在启动期快速失败（报错脱敏遵守下方安全边界）。
- `[正确性]` 金额、费率等高精度业务计算按契约采用全程保持在 `Number.isSafeInteger` 范围内的整数最小单位（或 `BigInt`）或项目既有精确十进制方案，并显式约束中间结果与舍入规则，禁止以二进制浮点小数直接参与金额运算。

## 语言分支（JS / TS）

- `[正确性]` 使用新语法与 Node 标准库 API 前核对 `package.json` 的 `engines.node` 及目标 Node 版本；通用 JS/TS 语义与类型边界分别按组合加载的 `.agent/stacks/js.md` 或 `.agent/stacks/ts.md` 执行。
- `[正确性]` **TS 代码**：请求体、环境变量与三方响应在服务端入口结合项目既有校验器（如 Zod / class-validator / Joi）校验收窄。

## 安全边界

- `[安全]` 遵守 `.agent/backend-developer.md` 跨请求状态隔离：禁止在模块级可变状态中保存请求/用户态数据，跨异步链路的请求上下文使用 `AsyncLocalStorage` 或框架请求对象传递。
- `[安全]` 严禁将不可信外部输入直接拼入 `child_process.exec` / `execSync`（必要时改用 `execFile` / `spawn` 参数数组、原则上禁用 `shell: true` 并校验可执行文件与参数白名单；Windows 执行 `.bat`/`.cmd` 若确需 shell 须严格白名单与参数校验）；防范原型污染（合并外部对象前过滤或拒绝 `__proto__`、`constructor`、`prototype` 键）；禁用 `eval`、`new Function` 与不可信动态 `require`/`import`。
- `[安全]` 禁止在代码、日志或启动配置报错中暴露 `process.env` 全量内容、真实密钥、凭据值或敏感配置内容（启动校验失败仅报告相关变量名与必要错误类型）。
