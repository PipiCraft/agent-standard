# Vue 3 核心技术栈增量

> 适用：`vue >= 3.0 < 4`（覆盖 TS/JS，不适用 Nuxt SSR 专有约定；涉及 JS 代码时与 `.agent/stacks/js.md` 组合加载，涉及 TS 代码时与 `.agent/stacks/ts.md` 组合加载）；静态风格项以项目生效配置为准，不放宽 `[安全]` 与 `[正确性]`。

## SFC 与版本化宏

- `[默认偏好]` 新组件沿用项目既有写法；3.2+ 且无统一模式时默认 `<script setup>`（TS 加 `lang="ts"`）；SFC 块顺序沿用项目现状，无约定时采用 `script → template → style`，`<script setup>` 按导入、类型、组件宏、状态、派生、方法、副作用及 `defineExpose` 组织（默认排序让位于初始化依赖及异步 `defineExpose` 时序）。
- `[正确性]` 改既有组件保留原公开契约、初始化依赖与副作用执行顺序（迁移 API 风格须按项目协议获批）。
- `[正确性]` 无既有可用 `<Suspense>` 边界时，`<script setup>` 顶层不直接使用 `await`（不为用 `await` 擅自引入实验特性 `<Suspense>`；Nuxt 等内置 `<Suspense>` 的框架按对应框架增量执行）。
- `[正确性]` 按项目 Vue 版本与编译链用宏（低于门槛用兼容写法，不为新语法升级依赖）：
  - 组件默认 `v-model` 契约为 `modelValue` / `update:modelValue`，具名模型 `v-model:<arg>` 对应 `<arg>` / `update:<arg>`；`defineModel` 需 3.4+ 且同时适用默认与具名模型（父级未提供绑定或值时子级使用本地默认值，不会自动回写同步父级，共享初值应由父级或契约统一提供），既有组件沿用原契约；
  - `defineOptions` 需 3.3+；`defineEmits` 命名元组需 3.3+（旧版用调用签名），自定义事件须声明防对应监听器意外透传；
  - `defineProps` 响应式解构需 3.5+ 且可被配置关闭，需持续追踪变化时向 `watch` 传 getter 或 ref、向 composable 按参数契约传 getter/ref（仅需当前值直接传值）；3.5 前或配置关闭响应式解构时用 `props.xxx` 或 `toRefs(props)`；
  - `defineExpose` 仅在确有公开实例接口时使用；存在顶层 `await` 时 `defineExpose` 须置于首个 `await` 之前。
- `[正确性]` 禁子组件改 `props`（含嵌套对象/数组）；基线“直连绑定”仅用于本地拥有状态，父传数据通过事件更新。
- `[正确性]` `$attrs` 包含未被 props/emits 声明消费的属性及监听器（含 `class`、`style`）；包装组件按需使用 `inheritAttrs: false` 与 `v-bind="$attrs"` 指定透传目标；多根组件按需显式分配透传属性，避免重复绑定；`$attrs` 不作为普通响应式监听源。
- `[正确性]` Web 端 `<style scoped>` 样式穿透使用 `:deep()`（不用已废弃的 `>>>` / `/deep/`）；注意 `<Teleport>` 移出组件挂载节点后，原容器的后代选择器不生效。

## 响应式与副作用

- `[默认偏好]` 默认 `ref`；需要稳定对象身份的聚合状态可用 `reactive`。
- `[正确性]` 需保持 `reactive` 属性连接时避直接解构，用 getter、`toRef`/`toRefs`（父对象可能替换时用 `computed`）；响应式数组/集合中 `ref` 不自动解包，脚本须用 `.value`；需持续响应依赖变化的同步派生值使用 `computed`（或在模板/响应式渲染上下文直接计算，getter 保持纯净，不在其中改状态、请求接口或操作 DOM；仅需一次性快照时可直接求值），不用 `watch` / `watchEffect` 手动同步可直接推导的重复状态。
- `[默认偏好]` 需明确监听源、前后值或精确控制触发条件时用 `watch`；依赖自然关联且无需显式列出时可用 `watchEffect`。
- `[正确性]` `watch` 监听特定属性时传 getter 或 ref（避 `watch(props.id, ...)` 传静态值；直接监听 `reactive` 对象会隐式深监听，按需监听具体属性改用 getter，仅确需深追踪时加 `deep: true`）；`watchEffect` 仅追踪同步执行期间读取的依赖，异步回调首次 `await` 后读取的依赖不会被收集；`setup` 同步 `watch`/`watchEffect` 自动停，异步回调创建的须手动 `stop`。
- `[正确性]` 异步副作用在本轮失效时取消旧请求或屏蔽旧结果，且需要及时生效的清理回调须在首个 `await` 前注册：兼容写法使用回调参数 `onCleanup`（`watch(source, (newVal, oldVal, onCleanup) => ...)` 第三参或 `watchEffect((onCleanup) => ...)` 第一参，绑定 watcher 实例、跨 `await` 仍可用，不是从 `vue` 导入的函数）；`onWatcherCleanup()` 为 3.5+ 从 `vue` 导入的函数，须在首个 `await` 前同步注册。按资源所有权清理副作用：组件持有的 DOM/定时器/订阅在 `onUnmounted` 释放，`keep-alive` 缓存组件仅可见期轮询/监听在 `onDeactivated` 暂停、激活后按需恢复，SSR 服务端不依赖客户端 `onUnmounted`；大型外部实例按需 `shallowRef` / `markRaw`。
- `[正确性]` 依赖实例、生命周期或自动清理的 composable 默认在 `setup` 或其同步调用链中调用；3.3+ 契约接受普通值/ref/getter 的 composable 边界内部可按需用 `toValue()` 归一化（需追踪变化时在响应式上下文内读取）。

## 模板与语言分支

- `[正确性]` `v-for` 提供稳定唯一 `:key`（`<template v-for>` 的 `:key` 放 `<template>` 上）；Vue 3 `v-if` 分支自动生成 key，仅业务身份变化需强制重建时加动态 `:key`；禁同节点混用 `v-if` 与 `v-for`；`v-show` 不支持 `<template>` 与 `v-else`。
- `[默认偏好]` 模板优先使用 `:`、`@`、`#` 指令简写（3.4+ 同名属性简写按项目习惯选用）；简单表达式直接保留，复杂派生提取为 `computed`，带参逻辑或交互行为使用函数；按挂载销毁、状态保留及切换频率选用 `v-if` 或 `v-show`。
- `[正确性]` **JS 项目**：纯 JS（不加 `lang="ts"`）；`defineProps` 对象声明中对象/数组等可变 `default` 须用工厂函数（`Function` 类型直接写函数值；声明形式沿用项目既有风格）；模板 ref 用 `useTemplateRef`（3.5+）或 `ref(null)`，未挂载及条件卸载后均可能为空，使用前须判空。
- `[默认偏好]` **TS 宏与泛型**：编译链支持且无需额外运行时校验时，优先使用 `defineProps<Props>()`、`defineEmits<...>()`；泛型组件 `<script setup generic="T">`（3.3+）仅在确需跨类型复用时使用。
- `[正确性]` **TS 项目**：同一宏调用不混用类型与运行时声明（3.3+ 支持导入 Props 类型，注意宏编译期提升与静态分析限制）；`withDefaults` 对象/数组等可变默认值用工厂函数（`Function` 类型除外；3.5+ 响应式 props 解构默认值与之规则不同，不混用）；模板 ref 优先复用可靠推断，普通组件按需使用 `InstanceType<typeof Comp>` 或 `ComponentInstance<typeof Comp>`（3.4+），泛型组件沿用既有适用类型工具，原生元素用 `useTemplateRef`（3.5+）或 `ref<T | null>(null)`，未挂载及条件卸载后均可能为空须判空；新增注入优先 `InjectionKey<T>`（通用 TS 类型与安全边界按 `.agent/stacks/ts.md` 执行）。

## 安全边界

- `[安全]` 禁止将未经筛选的不可信对象直接用于 `v-bind="untrustedObj"` 批量绑定（防注入事件处理器或非法 `href`/`src` 属性），禁止将未做白名单约束的不可信输入传入 `<component :is>` 动态组件选择；模板与富文本安全严格遵守 `.agent/frontend-developer.md` `[安全]` 条款。

## 验证衔接

- 验证按 `AGENTS.md` 第7章执行；涉及 TS/SFC 时优先运行项目既有类型检查与 lint（如 `vue-tsc --noEmit`），不擅自装工具或改 `tsconfig`。
