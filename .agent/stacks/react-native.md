# React Native 核心技术栈增量

> 适用：React Native 原生 App（Expo / 裸 RN CLI），与 `.agent/stacks/react.md` 组合加载。原生平台 `[正确性]` 规则优先于底层 Web DOM 约定，各层 `[安全]` 共同生效；Web 分支（`.web.*` / `Platform.OS === 'web'`）按 Web 环境处理；不适用 Flutter、uni-app。

## 原生组件、布局与平台边界

- `[正确性]` 原生渲染分支使用 RN 原生组件（`<View>`、`<Text>`、`<Image>`、`<Pressable>`、`<ScrollView>` 等），不裸写 HTML 标签，不直接依赖浏览器 DOM/BOM/Web Storage 专有能力，不因存在同名全局对象即假定具备浏览器语义；裸文本节点须置于 `<Text>` 或最终渲染为原生文本的组件内，禁止直接作为 `<View>` 等非文本容器子节点，防止运行时渲染异常。
- `[正确性]` RN 原生布局默认 `flexDirection: 'column'`、`flexShrink: 0`，无通用 CSS 级联继承（文本样式作用于 `<Text>`）；固定尺寸用无单位逻辑数值，百分比按属性支持范围使用，不向原生样式传未经转换的 CSS 单位（NativeWind 等既有转换方案除外）。
- `[正确性]` 原生 ref 按实际组件实例或公开句柄声明类型并判空，不套用 `HTMLElement`；可访问性使用 `accessibilityRole`、`accessibilityLabel` 等平台属性及焦点管理能力。
- `[正确性]` iOS / Android 平台差异沿用 `Platform.select`、`Platform.OS` 或 `.ios.*`/`.android.*`；双端分别核对阴影（`shadow*` vs `elevation`）、安全区（`react-native-safe-area-context` 等）、状态栏与软键盘避让。
- `[正确性]` 核对 React、RN、Expo SDK、JS 引擎（如 Hermes）及原生模块兼容组合（RN 0.82+、Expo SDK 55+ 仅支持 New Architecture，不支持切回旧架构）；区分 Expo Go 与 Development Build 原生模块能力，新增原生模块或配置插件时核对是否需重编客户端。
- 原生构建配置、依赖清单、配置插件、系统权限声明或原生工程生成策略变更须入计划并按 `AGENTS.md` §3.5 标常规第1层【暂停点】（实际涉及凭据、鉴权或 Agent 权限配置等第6章事项时按第6章不可豁免规则判定），不擅自改动或重新生成已有原生目录。

## 列表性能、导航生命周期与图片资源

- `[正确性]` 长列表使用项目既有的虚拟化列表方案（如 `FlatList`、`SectionList`、`FlashList`），保证列表项身份稳定唯一；默认提取规则（`item.key`/`item.id`）无法满足时显式提供 `keyExtractor`，避免重排或增删场景使用数组下标；避免在同方向普通 `ScrollView` 中不当嵌套虚拟化长列表。
- `[正确性]` 区分组件挂载、页面聚焦与应用前后台生命周期；聚焦期间的副作用按既有导航方案使用 `useFocusEffect`（回调按需配合 `useCallback` 防重复注册）等机制，在失焦、依赖变化或卸载时清理；组件或应用级资源（如后台媒体、全局订阅）按实际所有权释放；监听取消遵循对应 API 与版本的返回契约（如 `subscription.remove()` 或取消订阅函数）。
- `[正确性]` Metro 本地打包图片使用静态 `require()`、静态 `import` 或预定义资源映射，不使用运行时动态拼接的 `require()` 路径；远程与动态 URI 明确尺寸占位与异常态处理。

## 安全边界

- `[安全]` **凭据与敏感数据存储**：按最小持久化原则处理，确需保存用既有系统安全存储（如 `expo-secure-store`、`react-native-keychain`），大体积敏感数据用认可加密与密钥管理方案；严禁明文持久化敏感凭据（`AsyncStorage`/未加密 `MMKV`/普通文件）或硬编码解密密钥，缺方案时上报不降级（涉及凭据与鉴权修改按 `AGENTS.md` 第6章门控执行）。
- `[安全]` **客户端密钥与公开配置**：严禁在 JS/TS 代码、`app.json`/`app.config.*`、构建注入变量或 `EXPO_PUBLIC_*` 等客户端产物中硬编码服务端密钥、`AppSecret`、支付私钥或敏感凭据（客户端 bundle 均可被反编译提取）。
- `[安全]` **Deep Link**：Deep Link、Universal Link、App Link 及其参数均视为外部输入，按业务校验协议、可信目标、路由与参数；涉及敏感页面或操作须重新核验登录态、资源权限及必要的用户确认，不得凭链接直接放行；URL 中不携带长期凭据或敏感隐私数据。
- `[安全]` **WebView**：WebView 初始地址、后续导航及重定向须校验协议与可信目标（不能仅依赖 Android 上首次加载不触发的导航拦截回调），按需限制 `originWhitelist`；桥接消息校验可核实的来源、消息结构、允许操作及权限，无法可靠确认来源时限制可信页面与桥接能力，不向不可信内容暴露敏感原生操作；禁止将不可信输入直接拼入注入脚本。
- `[安全]` **系统隐私权限与日志**：按目标平台、系统版本及能力要求完成必要的权限声明、用途说明与运行时授权，遵循最小必要原则，处理拒绝、永久拒绝及受限授权状态；日志严禁输出真实 Token、密码或敏感隐私数据。

## 验证衔接

- 验证按 `AGENTS.md` 第7章执行；`expo prebuild`、`pod install`（同时遵守第6章供应链要求）、原生构建、设备部署及发布均须满足对应授权；无法实测的真机/模拟器、原生模块及手势/键盘表现须明示未验证。
