# Java 后端核心技术栈增量

> 适用：Java 后端服务（按 `pom.xml`/`build.gradle` 识别 JDK 版本与框架；兼容 Spring / Spring Boot / MyBatis / JPA 等；静态风格项以项目生效配置为准，不放宽 `[安全]` 与 `[正确性]`）。

## 版本边界、空安全与资源管理

- `[正确性]` 严格遵守项目声明的目标 JDK 版本（如 JDK 8 / 11 / 17 / 21 / 25），严禁使用高于目标版本的语言特性或标准库 API（如在 JDK 8 中使用 `var`、`record`、文本块、模式匹配或 `List.of`）；Spring Boot 2（`javax.*`）与 Spring Boot 3+（`jakarta.*`）严格沿用项目既有 Java EE/Jakarta EE 命名空间（不误改 Java SE 的 `javax.sql` 等包），Spring Boot 4+ 默认采用 Jackson 3（主要包名迁至 `tools.jackson.*`，`jackson-annotations` 例外），不随意与 Jackson 2（`com.fasterxml.jackson.*`）混用（渐进迁移项目沿用既有显式配置的兼容桥接除外，同一模型/链路内不混用）。
- `[默认偏好]` 在目标 JDK、框架及不破坏可变性、空值与映射契约的前提下，按需采用集合工厂、`record`、文本块或 `switch` 表达式等简洁现代写法；简单遍历不强行改写为复杂 Stream 链。
- `[默认偏好]` 代码格式与命名优先遵循目标文件生效配置（如格式化/Lint/`.editorconfig`），未覆盖处沿用同类源码稳定风格；均无约定时采用 4 空格缩进，类/接口/枚举用 `PascalCase`，方法与变量用 `camelCase`，常量用 `UPPER_SNAKE_CASE`，避免通配导入（`import ...*`），按逻辑分段空行。
- `[正确性]` 不因命名或格式统一擅自改动接口字段、外部契约与既有公开名称。
- `[正确性]` 金额、费率与高精度小数运算使用 `BigDecimal`（或整数最小单位），优先以十进制字符串或整数最小单位构造，禁止以 `double`/`float` 直接构造，慎用 `BigDecimal.valueOf(double)`（无法修复上游浮点运算已产生的精度损失）；数值相等比较使用 `compareTo() == 0` 而非受 scale 影响的 `equals`，除法显式指定精度与 `RoundingMode`。
- `[正确性]` 防范 `NullPointerException`：避免对可能为 `null` 的包装类型直接拆箱（`Integer`/`Boolean` 等）；普通对象/字符串比较将常量置于左侧或使用 `Objects.equals`，数组内容比较使用 `Arrays.equals`（嵌套数组用 `Arrays.deepEquals`）。
- `[默认偏好]` `Optional` 优先用于表达可能缺失的方法返回值，避免用于实体字段、方法参数或集合元素。
- `[正确性]` 依赖 Java 原生对象序列化时，不直接序列化 `Optional`；其他持久化或序列化场景须核对框架及既有映射支持。
- `[正确性]` 本作用域创建并负责生命周期的 `AutoCloseable` 资源（IO 流、JDBC `Connection`/`Statement`/`ResultSet`、`Files.lines` 返回的 Stream、HTTP 客户端可关闭响应体等）必须使用 `try-with-resources` 自动关闭；由容器、框架或连接池托管的资源（如 `DataSource`、Spring Bean、单例 `HttpClient`）按其既有生命周期管理，不按单次方法调用误关。

## 事务与并发安全

- `[正确性]` 事务边界（如 Spring `@Transactional`）：
  - 注意代理模式下同类内部方法自调用会绕过代理导致事务/缓存/异步注解失效；
  - 明确异常回滚范围（默认仅回滚 `RuntimeException` 与 `Error`，涉及受检异常按业务回滚语义显式声明具体异常类型，确需统一回滚时再声明 `rollbackFor = Exception.class`）；
  - 事务内严禁调用外部 HTTP/RPC 或长耗时 I/O，缩小事务粒度防连接池耗尽与死锁。
- `[正确性]` 区分平台线程池与虚拟线程，所有异步任务（`CompletableFuture`、`@Async`、平台线程池及虚拟线程执行器）均须可靠处理异常传播（避免丢弃 `Future` 吞错）：平台线程池显式配置核心/最大线程数与有界队列，避免使用无界队列/线程的 `Executors.newFixedThreadPool`/`newCachedThreadPool`，使用平台线程池执行异步任务须显式指定有界执行器，禁止在默认 `ForkJoinPool.commonPool()`（含 `parallelStream`）中执行阻塞 I/O；JDK 21+ 虚拟线程遵循“按任务创建、不池化”原则（不套用固定线程池上限），涉及数据库连接或下游容量等有限资源时以信号量/限流控制实际并发，并注意重型 `ThreadLocal` 开销及 JDK 21–23 中 `synchronized` 阻塞 I/O 的 pinning 风险。

## 安全边界

- `[安全]` 禁止在单例 Bean 的共享成员中保存请求态或用户态数据；共享配置、缓存及指标须符合线程安全、数据隔离与既有生命周期要求；本作用域负责设置的 `ThreadLocal` 须在 `finally` 中清理或恢复原值（防线程池复用串流与内存泄漏），框架或上游托管的上下文遵循其生命周期，不擅自清除。
- `[安全]` 严禁 SQL 拼接：数据值一律使用 MyBatis `#{}`、JDBC `PreparedStatement` 或 JPA 参数绑定；动态表名、列名、排序字段等标识符仅允许由受控白名单映射为预定义 SQL 标识符或片段，禁止直接拼接外部输入。
- `[安全]` 禁止将不可信外部输入直接交由 SpEL / OGNL / EL 表达式引擎求值（防任意代码执行；确需受限表达式能力时使用对应引擎的受限求值机制与严格白名单，如 Spring SpEL 使用 `SimpleEvaluationContext`）。
- `[安全]` 禁止对不可信来源执行原生 Java 反序列化（`ObjectInputStream`）、开启未受严格白名单校验的多态反序列化（如 Fastjson `autoType`、Jackson 2 旧版全局 `enableDefaultTyping`，或未配置严格白名单 `PolymorphicTypeValidator` 的 `activateDefaultTyping` 等）或解析未禁外部实体的 XML（防 XXE）。

## 验证衔接

- 验证按 `AGENTS.md` 第7章执行，先核对 `mvn`/`gradle` 是否生成发布产物或连接外部集成环境（中间目录如 `target/classes`、`build/classes`、`.gradle`）；无安全验证命令时明示未验证项，不擅自修改 `pom.xml`/`build.gradle`。
