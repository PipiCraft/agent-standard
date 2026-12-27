# uni-app 核心技术栈增量

> 适用：`uni-app` 跨端项目（按 `manifest.json`/`pages.json` 与依赖识别），与 `.agent/stacks/vue3.md` 或 `vue2.md` 组合加载；不适用 `uni-app x`（`.uvue`/UTS）。

## 跨端标签、样式与平台兼容

- `[正确性]` 跨端页面与组件使用 uni-app 内置基础组件（`<view>`、`<text>`、`<image>`、`<scroll-view>` 等），避免在非 H5 目标端裸写浏览器 HTML 标签（如 `<div>`/`<span>`/`<img>`）；严禁在非 H5 逻辑层或无浏览器环境的目标端直接调用 `window`、`document`、`localStorage` 等浏览器 API（App-vue `renderjs` 视图层例外）；跨端场景能力等价时优先使用统一 `uni.*` API 而非单一平台 `wx.*`。
- `[默认偏好]` 样式尺寸默认优先使用 `rpx` 适配（具体以项目既有 `px`/`rpx` 规范为准）。
- `[正确性]` 多端差异以实际参与编译和运行的目标端为判定单位：编译期不兼容的语法、依赖与平台 API 使用条件编译隔离并注意注释格式（JS/TS 用 `// #ifdef MP-WEIXIN`，模板用 `<!-- #ifdef H5 -->`，CSS 用 `/* #ifdef APP-PLUS */`，成对闭合 `#endif`）；同一构建产物内的运行环境差异（如普通浏览器 vs App WebView）按运行时能力探测处理。
- `[正确性]` 参与小程序等受限端编译的代码规避对应端不支持的 Vue 特性（如 `<Teleport>`、动态 `<component :is>`、复杂具名/作用域插槽透传；富文本不直接依赖 `v-html`，按项目现状使用 `<rich-text>` 或既有富文本组件）；已用条件编译隔离的 H5 专用分支遵循 H5 自身兼容要求。
- `[正确性]` 若项目含 App 端 `nvue` 页面，遵守 Weex/nvue 限制：默认 `flex-direction: column`、仅支持有限 CSS 选择器（单类选择器为主）、文本必须包裹在 `<text>` 内。

## 路由、生命周期与资源管理

- `[正确性]` 路由基于 `pages.json` 与 `uni.navigateTo`/`redirectTo`/`switchTab`/`reLaunch`（不引入 Vue Router），传参注意 URL 长度与编码（`[默认偏好]` 组件沿用项目既有的 `easycom` 自动导入约定，不重复手动注册）。
- `[正确性]` 区分页面生命周期（`onLoad`、`onShow`、`onHide`、`onUnload`、`onReachBottom`）与组件生命周期；**Vue 3 `<script setup>` 下页面生命周期须从 `@dcloudio/uni-app` 导入**，不与 Vue `onMounted` 混淆。
- `[正确性]` 满足平台主包必需页面、TabBar、主包共享资源及包体硬限；弹窗遮罩注意小程序原生组件层级与滚动穿透；按资源所有权清理副作用——页面/组件在 `onUnload` 或卸载时清理自身持有的定时器与全局事件监听（`uni.$off(event, handler)` 须传原回调引用），仅页面可见期需要的轮询/监听在 `onHide`/`onShow` 管理，应用级后台资源按业务所有权释放（`[默认偏好]` 非首屏独立业务页面与大体积静态资源按需分包）。

## 安全边界

- `[安全]` 富文本渲染（`<rich-text>` 或既有富文本组件）严格遵守 `.agent/frontend-developer.md` `[安全]` 内容净化规则，禁止直接渲染未净化的不可信 HTML。
- `[安全]` 严禁在前端代码或 `manifest.json` 中硬编码 `AppSecret`、支付私钥或敏感签名密钥；手机号、定位、相册、剪贴板等隐私能力须遵循目标平台隐私授权流程，网络请求与 `web-view` 遵循项目合法域名配置，动态 `web-view` `src` 须做协议与域名白名单校验；`web-view` 桥接消息（如 `@message`）须按目标端实际能力校验可核实的来源、消息结构、允许操作与权限，无法可靠确认来源时限制可信页面与桥接能力，禁止将未校验的页面或外部参数直接透传至敏感路由或高敏原生能力。

## 验证衔接

- 验证按 `AGENTS.md` 第7章执行；多端真机/开发者工具预览若无法实测，交付时明示未验证项。
