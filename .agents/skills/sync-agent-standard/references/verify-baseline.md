# 写后验收基线（v2.0）

本文件为 `sync-agent-standard` 正式同步验收的操作参考；字段结构以 `scripts/agent-standard.ps1 -Command schema` 输出为准，运行前须在源仓根目录解析 `$tool = '.\scripts\agent-standard.ps1'`。

## 1. 基线来源与获批快照约束

- 基线版本须为 `"2.0"`，在**计划定稿前**从已安全核实的源摘要组装候选数据，并绑定获批快照；先核实目标确实空缺且无其它规则文件。讨论态只在内存生成 JSON 并记 SHA-256，示例不落盘、不产生用户批准：
  ```powershell
  $audit = & $tool -Command audit -Json | ConvertFrom-Json
  if ($LASTEXITCODE -ne 0) { throw '源自检未通过' }
  $root = ($audit.checks | Where-Object name -eq 'AGENTS.md').data
  $candidate = @{
      schemaVersion = '2.0'
      sourceRoot = $audit.repoRoot
      sourceBaseline = @(@{relPath='AGENTS.md'; rawBytes=$root.rawBytes; sha256=$root.sha256})
      targets = @(@{
          canonicalPath = 'D:\projects\app-a'
          mode = 'project'
          requiredPaths = @()
          actions = @(@{action='add'; relPath='AGENTS.md'; sourceRelPath='AGENTS.md'})
      })
  } | ConvertTo-Json -Depth 10
  ```
- 写入前独立复核源摘要、目标摘要/空缺与路径身份未漂移；写入后对照**同一获批基线**核验，严禁缺少写前复核或用写后重算基线倒推全流程合规。常规同轮同步按计划内基线核验；跨多轮正式同步或用户要求正式验收时使用下文 `-BaselinePath`。
- `-BaselineJson` 与 `-BaselinePath` 互斥：`-BaselineJson` 仅限持有完整获批原文时的即时只读核验，**禁止跨轮凭摘要重拼基线替代获批快照**；无法取得原获批快照时暂停重新核定。
- `mode='host'` 仅列 `link`/`unlink`：替换链接按最终动作列一次（`linkExpectedTarget` 指向同批主副本绝对路径），原指向与拆除过程另留写前证据。
- 正式验收通过须同时满足：`verify` 退出码为 `0`、`syncAcceptancePassed=true` 且人工核查全部完成（含必要的删除/保留证据复核）。校验失败时 `detail` 对固定校验错误直接返回原因；文件读取、JSON 解析或内部异常返回通用提示（不回显输入原文与路径）。

## 2. 临时基线文件（-BaselinePath）生命周期

1. **计划列明**：路径置于 `$env:TEMP` 下 `agent-standard-sync-baseline-<时间戳>-<随机后缀>.json`（必须在源仓与目标目录之外），在计划中写明完整路径、SHA-256、临时目录不可用而改走 `-BaselineJson` 的回退条件，并列入跨工作区写入与第 1 层删除文件【暂停点】。
2. **写入与读取**：获批后一次性以 UTF-8 无 BOM 原子新建写入，写前复核与写后验收每次读前均核对该文件哈希，中途不改写。
3. **清理边界**：`verify` 通过且人工核查全部通过后删除；失败/中止在记录并汇报现场后默认同样删除（目标现场保留）。只非递归删这一个文件（删前核路径、对象身份一致且哈希未变，不扫目录）；若身份不符、哈希已变、用户要求审计留存或删除失败，则不删除、保留并报告完整路径。用户自有基线文件（如计划外的 `approved.json`）永不自动删除。

## 3. 基线输入传参注意

- 在 PowerShell 内用单引号 here-string/变量经进程内调用传入原文：`& $tool -Command verify -Targets 'D:\projects\app-a' -BaselineJson $candidate -Json`。
- 外层 Bash 等宿主需传 `-BaselineJson` 时，改用 `powershell -NoProfile -ExecutionPolicy Bypass -EncodedCommand <脚本UTF-16LE的Base64>`（内部以单引号 here-string 赋值并以 `exit $LASTEXITCODE` 收尾）；`#< CLIXML` 与 `<Objs>` 在 stderr，须保持 stdout/stderr 分离、直接解析纯 stdout 并核退出码，切勿删 stdout 首行或用 `2>&1` 合并流。
- 避免 `-File` 内联拼长 JSON，或经管道 stdin 调用 `powershell -Command -`（后者会吞引号、截断多行且出错时退出码仍可能为 `0`）。
