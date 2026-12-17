# 原生小程序核心技术栈增量

> 适用：原生小程序项目（以微信小程序为主，按 `app.json`/`project.config.json` 与 `.wxml`/`.wxss` 识别；支付宝/抖音/百度等其他宿主按对应平台 API、基础库与工程约定核对，不直接套用微信专有能力，文中微信 API 均为示例；`uni-app` 改用 `.agent/stacks/uniapp.md`）。

## 运行环境与生命周期

- `[正确性]` 原生小程序无浏览器 DOM / BOM 环境，严禁调用 `window`、`document`、`localStorage`、`navigator` 等浏览器 API，统一使用平台 API（如 `wx.*`）。
- `[正确性]` 严格区分页面（`Page`：`onLoad`、`onShow`、`onHide`、`onUnload`、`onReachBottom`）与自定义组件（`Component`：`lifetimes.attached`/`detached`、`pageLifetimes`、`observers`）生命周期；跨页传参注意 URL 长度限制与编码，大对象不直接拼入 query。
- `[正确性]` 页面卸载（`onUnload`）或组件销毁（`detached`）时清理定时器、全局事件订阅、后台定位/音频等持久资源；弹窗遮罩注意原生组件（`map`、`video`、`canvas`）层级与滚动穿透（使用 `catchtouchmove`、`page-meta` 或 `root-portal`）。
- `[正确性]` 微信小程序自定义组件 WXSS 默认样式隔离，组件内避免使用标签、ID、属性选择器；跨组件样式定制优先使用 `externalClasses`，不擅自放宽 `styleIsolation`（其他宿主按对应平台规则核对）。

## `setData` 性能与包体约束

- `[正确性]` 严格控制 `this.setData` 数据量与调用频次：禁止将整页大对象或未变化的大列表全量传入 `setData`（微信小程序常见单次上限 1024 KB），合并高频更新并优先使用数据路径更新（如 `this.setData({ 'list[0].checked': true })`）。
- `[正确性]` 仅将模板渲染依赖的数据放入 `data`，纯逻辑/缓存中间状态挂载在实例非响应式属性上（或使用微信 `pureDataPattern` 纯数据字段能力），避免无意义的逻辑层到视图层跨线程传输。
- `[正确性]` 满足平台主包必需页面、TabBar 与主包共享资源约束后，非首屏独立业务页面与大体积静态资源优先按需分包；图片优先使用 CDN 并控制尺寸，不在代码包内塞入大体积本地图片/字体。

## 安全边界

- `[安全]` 富文本渲染（第三方解析组件如 `mp-html`/`towxml` 或 `<rich-text>`）严格遵守 `.agent/frontend-developer.md` `[安全]` 内容净化规则，禁止直接渲染未净化的不可信 HTML。
- `[安全]` 严禁在小程序前端代码或配置中硬编码 `AppSecret`、支付私钥或敏感接口签名密钥；手机号、定位、相册、剪贴板等隐私能力须遵循平台隐私授权流程，不绕过授权弹窗静默采集。
- `[安全]` 网络请求、`web-view` 与下载链接遵循项目既有合法域名配置，动态 `web-view` `src` 须做协议与域名白名单校验，不擅自硬编码未备案或不可信外部域名；`web-view` 桥接消息（如微信小程序 `bindmessage`）须按宿主平台能力校验可核实的来源、消息结构、允许操作与权限，无法可靠确认来源时限制可信页面与桥接能力，不向不可信内容开放敏感页面跳转或原生操作。

## 验证衔接

- 验证按 `AGENTS.md` 第7章执行；真机与开发者工具预览若无法实测，交付时明示未验证项。
