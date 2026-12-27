# Vue 2 核心技术栈增量

> 适用：`vue >= 2.0 < 3`（维护既有 Vue 2 项目，不主动建议迁移升级；涉及 JS 代码时与 `.agent/stacks/js.md` 组合加载，涉及 TS 代码时与 `.agent/stacks/ts.md` 组合加载；JS 不引入 TS，TS 装饰器沿用既有模式）；静态风格项以项目生效配置为准，不放宽 `[安全]` 与 `[正确性]`。

## 默认写法与版本边界

- `[默认偏好]` 新组件默认 Options API（子项目已统一用 Composition API 则沿用）；SFC 与 Options API 顺序沿用项目现状，无约定时 SFC 按 `template → script → style`，常用选项按组件声明、组件契约、`data`、`computed`、`watch`、生命周期、`methods` 分组，不做无关重排。
- `[正确性]` 区分默认写法与版本能力：Vue 2.7 原生支持 Composition API 与 `<script setup>`（**不支持顶层 `await`**），2.6 可通过 `@vue/composition-api` 使用 Composition API（插件本身不自带 `<script setup>` 编译能力，须另核对编译链）；较早 Vue 2 项目须结合实际 Vue 小版本、模板编译器、构建插件及已启用能力判定语法支持，不仅凭 Vue 主版本推断，不为使用新语法擅自升级依赖或改造编译链；按改动组件及直接依赖已采用且工具链支持的方式维护，未经授权不改既有组件 API 风格。
- `[正确性]` 严禁 Vue 2 不支持的 Vue 3 语法：多根节点模板、`v-model:arg`、`defineModel` 及 Options API 中的 `beforeUnmount` / `unmounted`（Vue 2 静默不触发致泄漏）。

## 组件契约

- `[正确性]` 使用 Options API `data` 选项时须返回新对象；`props` 对象声明中对象/数组等可变 `default` 须用工厂函数（`Function` 类型直接写函数值；声明形式沿用项目既有风格）；禁子组件改 `props`（含嵌套对象/数组）。
- `[正确性]` 组件 `v-model` 默认 `value` / `input`（`model` 2.2+，已有按原契约）；`.sync`（2.3+）对应 `update:<prop>`；普通具名插槽与作用域插槽按项目版本与既有写法沿用（2.6+ 推荐 `v-slot`，既有 2.5+ `slot-scope` 或旧版 `slot`/`scope` 按原风格维护，不混用或擅自迁移）。
- `[正确性]` Vue 2.4+ 包装组件按需使用 `inheritAttrs: false`、`v-bind="$attrs"` 与 `v-on="$listeners"` 透传属性和组件监听器；注意 Vue 2 的 `inheritAttrs: false` 不影响 `class`/`style`（仍合并到根节点且 `$attrs` 不含 `class`/`style`），`$listeners` 不含 `.native`，`.native` 仅绑定根元素原生事件，不与自定义事件混用。
- `[默认偏好]` 不新增全局 mixin（`Vue.mixin`）；避免 `$parent` / `$children` 硬耦合。

## 响应式与 `$refs`（底层受 `Object.defineProperty` 限制）

- `[正确性]` **Options API**：根级字段在 `data()` 预声明；动态增删已观察嵌套属性用 `this.$set` / `this.$delete` 或替换新对象；DOM 更新后用 `this.$nextTick` 而非 `setTimeout`。
- `[正确性]` **Composition API（2.7/插件）**：沿用 `ref` / `reactive` 与工具链导出的 `set` / `del` / `nextTick`，不在 `setup` 用实例 API；**`reactive()` 根值禁传数组（用 `ref([])`），原生 `Map` / `Set` 非响应式**。
- `[正确性]` 需响应式追踪的数组禁下标赋值或改 `length`，改用 `splice`、`set`/`this.$set` 或新数组；同步派生值优先使用 `computed` 且保持 getter 纯净，不通过 `watch` 重复同步可直接推导的状态；`watch` 仅用于必要副作用且确需时再加 `deep: true`；大体积只读列表按需 `Object.freeze`。
- `[正确性]` `$refs` 非响应式且仅挂载后可用（`v-for` 中为数组），不作响应式数据源放入 `data` / `computed` 或直接作为 `watch` 监听源；任何命令式访问（含 `mounted`、事件及 `watch` 回调）在目标节点可能未挂载或条件隐藏时均须判空。

## 生命周期、模板与 JS 兼容

- `[正确性]` 按资源所有权清理副作用：Options API 在 `beforeDestroy`、Composition API 在 `onBeforeUnmount` 释放组件持有资源，`keep-alive` 缓存组件仅可见期副作用在 `deactivated` 暂停、返回时在 `activated`（Composition API `onActivated`）按需恢复且避免与首次挂载重复注册；SSR 服务端不依赖客户端销毁钩子；事件总线 `bus.$off(event, handler)` 须传原回调引用。
- `[正确性]` 单根节点模板；`v-for` 稳定唯一 `:key`（`<template v-for>` 的 `:key` 放实际子元素上）；`v-if` 切换同类元素需重置状态加不同 `:key`；禁同节点混用 `v-if` 与 `v-for`（Vue 2 中 `v-for` 优先）；`v-show` 不支持 `<template>` 与 `v-else`。
- `[默认偏好]` 模板优先使用 `:`、`@` 简写（2.6+ 具名插槽 `#name`、默认插槽 `#default`）；简单表达式直接保留，复杂或重复派生提取为 `computed`，带参计算与交互行为使用 `methods`；按挂载销毁、状态保留及切换频率选用 `v-if` 或 `v-show`。
- `[正确性]` 依赖 `this` 的选项顶层不用箭头函数；新 JS 语法（如 `?.`、`??`）核对 Babel/ESLint，**用于模板表达式须另核对模板编译链**（Vue 2.6 模板编译器默认不支持）。

## 安全边界

- `[安全]` 禁止将未经筛选的不可信对象直接用于 `v-bind="untrustedObj"` 批量绑定（防注入事件处理器或非法 `href`/`src` 属性），禁止将未做白名单约束的不可信输入传入 `<component :is>` 动态组件选择；模板与富文本安全严格遵守 `.agent/frontend-developer.md` `[安全]` 条款。

## 验证衔接

- 验证按 `AGENTS.md` 第7章执行；无适用命令明示，不擅自装包或改配置。
