# Python 后端核心技术栈增量

> 适用：Python 3 后端服务/脚本（按 `pyproject.toml`/`setup.cfg`/`requirements.txt`/`.python-version` 识别版本与同步/异步模式；兼容 FastAPI、Django、Flask 等；静态风格项以项目生效配置为准，不放宽 `[安全]` 与 `[正确性]`）。

## 语言陷阱、资源与异步边界

- `[正确性]` 严格遵守项目声明的目标 Python 版本，不引入高于目标版本的语法：控制流与运行时语法（如 3.10+ `match/case`、运行时 `isinstance(x, A | B)`、3.12+ 泛型语法）严格受运行时版本约束，无 `__future__` 兼容开关；`X | Y` 类型注解在 3.10 以下仅限启用 `from __future__ import annotations` 或显式字符串注解的注解位置，且在 Pydantic/FastAPI 等运行时求值注解场景下（除非项目已启用 `eval_type_backport` 等兼容层）仍可能失败，宜使用 `Union`/`Optional`。
- `[默认偏好]` 在目标版本和既有 API 支持时，普通字符串插值优先使用 f-string，路径处理优先采用 `pathlib.Path`，简单转换或筛选可用清晰推导式；复杂流程保留直白循环，日志、SQL 等沿用各自参数化约定。
- `[默认偏好]` 代码格式与命名优先遵循目标文件生效配置（如格式化/Lint/`.editorconfig`），未覆盖处沿用同类源码稳定风格；均无约定时遵循 PEP 8 默认风格（4 空格缩进，函数/变量/模块用 `snake_case`，类用 `PascalCase`，常量用 `UPPER_SNAKE_CASE`，导入按标准库/第三方/本地分组），字符串默认优先双引号。
- `[正确性]` 不因命名或格式统一擅自改动接口字段、外部契约与既有公开名称。
- `[正确性]` 金额、费率与高精度小数运算使用 `decimal.Decimal`（字符串/整数构造，显式舍入规则）或整数最小单位，禁止用二进制浮点 `float` 参与金额计算。
- `[正确性]` 涉及 Pydantic 时严格按项目锁文件主版本选用 API（v2 使用 `model_validate`/`model_dump`/`@field_validator` + `@classmethod`/`model_config = ConfigDict(...)`，严禁与 v1 的 `parse_obj`/`dict`/`@validator`/`class Config` 混用；渐进迁移项目中项目既有显式使用的 `pydantic.v1` 兼容命名空间除外——注意核对项目锁定的 Pydantic 版本与目标 Python 3.14+ 兼容边界，按实际导入命名空间及模型所属版本选用 API，不在同一模型中混用）。
- `[正确性]` 严禁使用可变对象作为函数默认参数（如 `def fn(items=[]):` 或 `cfg={}`），按契约改用 `None` 或独立哨兵值并在函数体内初始化（当显式传入 `None` 与未传参具有不同业务语义时使用独立哨兵值，不合并两者契约）；涉及对象拷贝明确区分浅拷贝与深拷贝。
- `[正确性]` 异常必须精确捕获具体异常类型，禁止裸 `except:` 或宽泛 `except Exception: pass` 静默吞错（记录日志或重新抛出保留堆栈）；文件、锁、网络连接与数据库会话必须按对象所有权与上下文管理器实际语义可靠释放（如 `sqlite3.Connection` 的 `with` 仅管事务提交/回滚、不自动关闭连接，须另行关闭或使用 `contextlib.closing`）。
- `[正确性]` **异步项目（`asyncio` / FastAPI 等）**：严禁在 `async def` 协程中直接调用同步阻塞 I/O（`time.sleep`、同步 `requests`、阻塞数据库驱动）卡死事件循环，改用对应异步库或通过 `asyncio.to_thread`（3.9+；3.8 用 `loop.run_in_executor`）/ 项目既有线程池卸载；不丢弃未 `await` 的协程，`asyncio.create_task` 须保留强引用并可靠处理取消与异常传播，批量并发受有界限制（如 `Semaphore`）。
- `[默认偏好]` 类型注解（Type Hints）沿用项目既有风格与严格度。
- `[正确性]` 若项目已启用 `mypy` / `pyright`，新增接口与公共函数保持完整类型标注。

## 安全边界

- `[安全]` 遵守 `.agent/backend-developer.md` 跨请求状态隔离：禁止在模块级可变全局变量中保存请求/用户态数据，跨异步/线程请求上下文使用 `contextvars` 或框架请求对象传递（`ContextVar` 默认值不得用可变对象；`loop.run_in_executor`/`ThreadPoolExecutor` 不自动传播上下文，跨线程按需显式传递或使用 `copy_context().run`；本作用域负责 `set()` 的上下文须在 `finally` 中 `reset(token)` 防线程复用串流）。
- `[安全]` 严禁对不可信输入使用 `eval`、`exec`、`pickle.load(s)`、不带 `SafeLoader` 的 `yaml.load`（优先 `yaml.safe_load`）、`os.system`/`os.popen` 或 `subprocess` 系列 `shell=True` 拼接字符串（改用参数列表并校验白名单）；禁止将不可信输入直接作为服务端模板源码渲染（防 SSTI）或滥用 `mark_safe`/`|safe` 绕过自动转义；SQL 数据值一律使用参数化绑定或 ORM 安全接口，严禁 f-string / `%` / `+` 拼接数据值；表名、列名、排序字段与方向等无法绑定的标识符仅允许由服务端固定白名单映射为预定义 SQL 标识符或片段，禁止直接拼接外部输入。
- `[安全]` 路径拼接使用 `pathlib.Path.resolve()` 并通过 `Path.is_relative_to()`（3.9+）或 `os.path.commonpath()` 校验位于受控根目录内（防 `startswith` 前缀绕过与路径穿越）；防 SSRF 校验外部 URL 协议、主机白名单及解析后目标地址。

## 验证衔接

- 验证按 `AGENTS.md` 第7章执行（注意 `pytest`/`ruff check`/`mypy` 的 `.pytest_cache`/`.mypy_cache`/`.ruff_cache` 缓存写入，不假定纯只读）；无适用脚本明示，不擅自 `pip install` 或改依赖清单。
