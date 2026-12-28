#requires -Version 5.1
<#
.SYNOPSIS
    agent-standard 只读维护、自检与漂移巡检脚本（Windows PowerShell 5.1+ 兼容，零外部依赖）。
.DESCRIPTION
    权威源固定从本脚本所在仓库解析，不信任目标项目中的同名脚本。
    严格只读：不修改源仓库、目标项目或本机全局目录，不输出“已批准可直接执行”的写命令。
    退出码：
      0 = 全部通过（无超限、无漂移、无不完整项）
      1 = 核验完成，存在规则超限 / 失败 / 内容漂移
      2 = 存在未完成或无法安全判定的项（probe 的 manualCheck 候选提示需另核）
      3 = 参数错误或运行时异常
.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\agent-standard.ps1 -Command audit
.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\agent-standard.ps1 -Command drift -Targets "D:\projects\app-a" -CheckGlobalSkills -Json
#>
[CmdletBinding()]
param(
    [ValidateSet('audit', 'drift', 'probe', 'verify', 'schema')]
    [string]$Command = 'audit',

    [string[]]$Targets = @(),
    [string]$TargetsJson = '',
    [string]$BaselinePath = '',

    [string]$BaselineJson = '',

    [switch]$CheckGlobalSkills,

    [switch]$Json,

    [int]$RootTemplateBudget = 23600,
    [int]$RootTotalBudget = 24000,
    [int]$SkillPreloadHardLimit = 24000,
    [int]$SyncSkillMaintBudget = 23000
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# 数组元素是完整路径，-File 批量调用使用 -TargetsJson，逗号也是合法文件名。
# Ensure UTF-8 console output where supported
try {
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [Console]::OutputEncoding = $utf8NoBom
    $OutputEncoding = $utf8NoBom
} catch {
    # Ignore non-interactive host encoding restrictions
}

$Script:RepoRoot = [System.IO.Path]::GetDirectoryName($PSScriptRoot)
$Script:Utf8Strict = New-Object System.Text.UTF8Encoding($false, $true)
$Script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

#region Win32 File Identity Helper (NTFS Hard Link Detection)
$Script:Win32IdentityAvailable = $false
try {
    if (-not ('AgentStandard.NativeFileInfo' -as [type])) {
        Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

namespace AgentStandard {
    [StructLayout(LayoutKind.Sequential)]
    public struct FILETIME {
        public uint dwLowDateTime;
        public uint dwHighDateTime;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct BY_HANDLE_FILE_INFORMATION {
        public uint FileAttributes;
        public FILETIME CreationTime;
        public FILETIME LastAccessTime;
        public FILETIME LastWriteTime;
        public uint VolumeSerialNumber;
        public uint FileSizeHigh;
        public uint FileSizeLow;
        public uint NumberOfLinks;
        public uint FileIndexHigh;
        public uint FileIndexLow;
    }

    public static class NativeFileInfo {
        private const uint FILE_READ_ATTRIBUTES = 0x0080;
        private const uint FILE_SHARE_READ = 0x00000001;
        private const uint FILE_SHARE_WRITE = 0x00000002;
        private const uint FILE_SHARE_DELETE = 0x00000004;
        private const uint OPEN_EXISTING = 3;
        private const uint FILE_FLAG_BACKUP_SEMANTICS = 0x02000000;
        private const uint FILE_FLAG_OPEN_REPARSE_POINT = 0x00200000;

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern SafeFileHandle CreateFileW(
            string lpFileName,
            uint dwDesiredAccess,
            uint dwShareMode,
            IntPtr lpSecurityAttributes,
            uint dwCreationDisposition,
            uint dwFlagsAndAttributes,
            IntPtr hTemplateFile
        );

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool GetFileInformationByHandle(
            SafeFileHandle hFile,
            out BY_HANDLE_FILE_INFORMATION lpFileInformation
        );

        public static bool TryGetInfo(string path, out BY_HANDLE_FILE_INFORMATION info, out int win32Error) {
            info = new BY_HANDLE_FILE_INFORMATION();
            win32Error = 0;
            using (SafeFileHandle handle = CreateFileW(
                path,
                FILE_READ_ATTRIBUTES,
                FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                IntPtr.Zero,
                OPEN_EXISTING,
                FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OPEN_REPARSE_POINT,
                IntPtr.Zero)) {
                if (handle == null || handle.IsInvalid) {
                    win32Error = Marshal.GetLastWin32Error();
                    return false;
                }
                if (!GetFileInformationByHandle(handle, out info)) {
                    win32Error = Marshal.GetLastWin32Error();
                    return false;
                }
                return true;
            }
        }
    }
}
"@ -ErrorAction Stop
    }
    $Script:Win32IdentityAvailable = $true
} catch {
    $Script:Win32IdentityAvailable = $false
}
#endregion

#region Controlled Stack Dependency Matrix (Audit Expectation Only)
# 注意：本受控表仅承担审计预期，不覆盖正文、不生成新技术要求、不授予分发权限。
$Script:ControlledStackMatrix = [ordered]@{
    'js'               = [ordered]@{ domain = 'shared';   requires = @();          oneOf = @();                  conditional = @() }
    'ts'               = [ordered]@{ domain = 'shared';   requires = @();          oneOf = @();                  conditional = @() }
    'vue2'             = [ordered]@{ domain = 'frontend'; requires = @();          oneOf = @();                  conditional = @('js', 'ts') }
    'vue3'             = [ordered]@{ domain = 'frontend'; requires = @();          oneOf = @();                  conditional = @('js', 'ts') }
    'react'            = [ordered]@{ domain = 'frontend'; requires = @();          oneOf = @();                  conditional = @('js', 'ts') }
    'react-native'     = [ordered]@{ domain = 'frontend'; requires = @('react');   oneOf = @();                  conditional = @() }
    'nextjs'           = [ordered]@{ domain = 'frontend'; requires = @('react');   oneOf = @();                  conditional = @() }
    'nuxt'             = [ordered]@{ domain = 'frontend'; requires = @('vue3');    oneOf = @();                  conditional = @() }
    'uniapp'           = [ordered]@{ domain = 'frontend'; requires = @();          oneOf = @(,@('vue2', 'vue3')); conditional = @() }
    'miniprogram'      = [ordered]@{ domain = 'frontend'; requires = @();          oneOf = @();                  conditional = @('js', 'ts') }
    'mobile-h5'        = [ordered]@{ domain = 'frontend'; requires = @();          oneOf = @();                  conditional = @() }
    'frontend-testing' = [ordered]@{ domain = 'frontend'; requires = @();          oneOf = @();                  conditional = @() }
    'node'             = [ordered]@{ domain = 'backend';  requires = @();          oneOf = @();                  conditional = @('js', 'ts') }
    'java'             = [ordered]@{ domain = 'backend';  requires = @();          oneOf = @();                  conditional = @() }
    'python'           = [ordered]@{ domain = 'backend';  requires = @();          oneOf = @();                  conditional = @() }
}
#endregion

#region Core Utility & Safe Filesystem Inspection (R2: Safety Before Any Read)
function Get-Sha256Hex {
    param([Parameter(Mandatory = $true)][AllowEmptyCollection()][byte[]]$Bytes)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha.ComputeHash($Bytes)
        return ([System.BitConverter]::ToString($hashBytes) -replace '-', '').ToLowerInvariant()
    } finally {
        $sha.Dispose()
    }
}

function Get-SafeBytes {
    param([string]$LiteralPath)
    $node = Inspect-SafeFileSystemNode -LiteralPath $LiteralPath
    if (-not $node.safeToRead) { throw "unsafe-read: $($node.reason)" }
    return ,([IO.File]::ReadAllBytes($node.path))
}

function Get-FileBytesInfo {
    param([Parameter(Mandatory = $true)][string]$LiteralPath, [switch]$RawOnly)
    $rawBytes = Get-SafeBytes $LiteralPath
    if ($RawOnly) {
        return @{ rawBytes=$rawBytes.Length; sha256=(Get-Sha256Hex -Bytes $rawBytes) }
    }
    $hasBom = ($rawBytes.Length -ge 3 -and $rawBytes[0] -eq 0xEF -and $rawBytes[1] -eq 0xBB -and $rawBytes[2] -eq 0xBF)
    $decodeStart = if ($hasBom) { 3 } else { 0 }
    $decodeLen = $rawBytes.Length - $decodeStart
    $text = $Script:Utf8Strict.GetString($rawBytes, $decodeStart, $decodeLen)

    $crlfCount = ([regex]::Matches($text, "`r`n")).Count
    $lfTotal = ([regex]::Matches($text, "`n")).Count
    $bareLfCount = $lfTotal - $crlfCount
    $lineEnding = if ($crlfCount -gt 0 -and $bareLfCount -gt 0) {
        'Mixed'
    } elseif ($crlfCount -gt 0) {
        'CRLF'
    } elseif ($bareLfCount -gt 0) {
        'LF'
    } else {
        'None'
    }

    $lfText = $text -replace "`r`n", "`n"
    $crlfText = $lfText -replace "`n", "`r`n"
    $bomPrefixBytes = if ($hasBom) { 3 } else { 0 }

    return [ordered]@{
        path       = $LiteralPath
        rawBytes   = $rawBytes.Length
        lfBytes    = $Script:Utf8NoBom.GetByteCount($lfText) + $bomPrefixBytes
        crlfBytes  = $Script:Utf8NoBom.GetByteCount($crlfText) + $bomPrefixBytes
        hasBom     = $hasBom
        lineEnding = $lineEnding
        sha256     = Get-Sha256Hex -Bytes $rawBytes
        text       = $text
        lfText     = $lfText
    }
}

function Get-PathAncestors {
    param([Parameter(Mandatory = $true)][string]$FullPath)

    $normalized = [System.IO.Path]::GetFullPath($FullPath).TrimEnd('\')
    $segments = New-Object System.Collections.Generic.List[string]
    $cur = $normalized
    while (-not [string]::IsNullOrEmpty($cur)) {
        $segments.Add($cur)
        $parent = [System.IO.Path]::GetDirectoryName($cur)
        if ([string]::IsNullOrEmpty($parent) -or $parent -eq $cur) {
            break
        }
        $cur = $parent.TrimEnd('\')
    }
    $segments.Reverse()
    return ,$segments.ToArray()
}

function Test-SensitiveFileName {
    param([Parameter(Mandatory = $true)][string]$FileName)
    $lower = $FileName.ToLowerInvariant()
    if ($lower -like '.env*' -or $lower -like '*.pem' -or $lower -like '*.key' -or $lower -like '*.pfx' -or $lower -like '*.p12' -or $lower -like '*.crt') {
        return $true
    }
    # 即使只计算哈希也会读完整文件。可疑配置先转人工，不探查正文。
    if ($lower -match '(^|[._-])(secrets?|credentials?|service[-_]?account)([._-].*)?\.(json|ya?ml|toml|txt)$' -or
        $lower -match '\.(cer|jks|keystore|ppk|lock\.json)$') { return $true }
    if ($lower -in @('id_ecdsa', 'id_dsa', 'package-lock.json', 'pnpm-lock.yaml', 'yarn.lock', 'poetry.lock', 'cargo.lock', 'composer.lock', 'gemfile.lock', 'bun.lock', 'bun.lockb', 'uv.lock', 'npm-shrinkwrap.json', '.npmrc', '.netrc', 'credentials', 'credentials.json', 'id_rsa', 'id_ed25519')) {
        return $true
    }
    return $false
}

function Inspect-SafeFileSystemNode {
    <#
    .SYNOPSIS
        R2 安全读取前置校验：在读取任何正文或计算哈希之前，核对祖先链、对象类型、重解析点/链接及 NTFS 硬链接身份。
        遇未获准链接、未知重解析点、NTFS 硬链接、权限受限或身份不可验证时，返回 safeToRead = $false 并标记 incomplete。
    #>
    param(
        [Parameter(Mandatory = $true)][string]$LiteralPath,
        [ValidateSet('File', 'Directory')][string]$ExpectedKind = 'File',
        [switch]$RequireMarkdownOrAllowlist
    )

    $result = [ordered]@{
        leafLink       = $false
        path           = $LiteralPath
        exists         = $false
        kind           = 'missing'
        safeToRead     = $false
        status         = 'missing'
        reason         = $null
        isReparsePoint = $false
        linkType       = $null
        linkTarget     = $null
        numberOfLinks  = $null
    }

    try {
        $fullPath = Get-LocalPath $LiteralPath
        $result.path = $fullPath
    } catch {
        $result.status = 'incomplete'
        $result.reason = "invalid-path: $($_.Exception.Message)"
        return $result
    }

    # Walk ancestors first to prevent traversing unapproved symlinks/junctions
    $ancestors = Get-PathAncestors -FullPath $fullPath
    for ($i = 0; $i -lt $ancestors.Count; $i++) {
        $seg = $ancestors[$i]
        $isLeaf = ($i -eq ($ancestors.Count - 1))
        # Skip drive root like "C:" or UNC share root check failures
        if ($seg -match '^[A-Za-z]:$') {
            continue
        }

        if (Test-SensitiveFileName -FileName ([IO.Path]::GetFileName($seg))) {
            $result.status = 'incomplete'
            $result.reason = 'sensitive-path-blocked'
            return $result
        }
        $item = $null
        try {
            $item = Get-Item -LiteralPath $seg -Force -ErrorAction Stop
        } catch [System.Management.Automation.ItemNotFoundException] {
            # 无法进入普通文件的子路径不等于目标空缺。
            return $result
        } catch [System.UnauthorizedAccessException] {
            $result.status = 'incomplete'
            $result.reason = if ($isLeaf) { 'access-denied' } else { "ancestor-access-denied: $seg" }
            return $result
        } catch {
            $result.status = 'incomplete'
            $result.reason = "inspect-error($seg): $($_.Exception.Message)"
            return $result
        }

        # Windows PowerShell 5.1 在含方括号的路径上可能静默返回空值。
        # 用原生属性区分确实不存在与无法确认，禁止仅凭空值通过删除验收。
        if ($null -eq $item) {
            try { [void][IO.File]::GetAttributes($seg) }
            catch [IO.FileNotFoundException] { return $result }
            catch [IO.DirectoryNotFoundException] { return $result }
            catch { $result.reason='metadata-unavailable' }
            $result.status='incomplete'
            if (!$result.reason) { $result.reason='ambiguous-provider-result' }
            return $result
        }
        $isReparse = (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)
        $linkTypeProp = $null
        $targetProp = $null
        if ($item.PSObject.Properties['LinkType']) { $linkTypeProp = $item.LinkType }
        if ($item.PSObject.Properties['Target']) { $targetProp = $item.Target }

        if ($isReparse) {
            $result.leafLink = $isLeaf
            $result.exists = $true
            $result.isReparsePoint = $true
            $result.linkType = if ($linkTypeProp) { [string]$linkTypeProp } else { 'UnknownReparsePoint' }
            $result.linkTarget = if ($targetProp) { ($targetProp -join ', ') } else { $null }
            $result.kind = if ($item.PSIsContainer) { 'directory-reparse' } else { 'file-reparse' }
            $result.status = 'incomplete'
            $result.reason = if ($isLeaf) {
                "unapproved-reparse-point($($result.linkType))"
            } else {
                "ancestor-reparse-point($($result.linkType)): $seg"
            }
            return $result
        }

        if (-not $isLeaf -and -not $item.PSIsContainer) {
            $result.status='incomplete'
            $result.reason='ancestor-not-directory'
            return $result
        }
        if ($isLeaf) {
            $result.exists = $true
            $result.kind = if ($item.PSIsContainer) { 'directory' } else { 'file' }

            if ($ExpectedKind -eq 'File' -and $item.PSIsContainer) {
                $result.status = 'incomplete'
                $result.reason = 'expected-file-found-directory'
                return $result
            }
            if ($ExpectedKind -eq 'Directory' -and -not $item.PSIsContainer) {
                $result.status = 'incomplete'
                $result.reason = 'expected-directory-found-file'
                return $result
            }

            if ($ExpectedKind -eq 'File') {
                $leafName = [System.IO.Path]::GetFileName($fullPath)
                if ($RequireMarkdownOrAllowlist -and -not ($leafName.ToLowerInvariant().EndsWith('.md'))) {
                    $result.status = 'incomplete'
                    $result.reason = "non-allowlisted-file-type: $leafName"
                    return $result
                }

                # Check NTFS hard link / file identity before reading
                if (-not $Script:Win32IdentityAvailable) {
                    $result.status = 'incomplete'
                    $result.reason = 'file-identity-helper-unavailable'
                    return $result
                }

                $nativeInfo = New-Object AgentStandard.BY_HANDLE_FILE_INFORMATION
                $winErr = 0
                $ok = [AgentStandard.NativeFileInfo]::TryGetInfo($fullPath, [ref]$nativeInfo, [ref]$winErr)
                if (-not $ok) {
                    $result.status = 'incomplete'
                    $result.reason = "file-identity-unverifiable(win32=$winErr)"
                    return $result
                }

                $result.numberOfLinks = [int]$nativeInfo.NumberOfLinks
                if ($nativeInfo.NumberOfLinks -gt 1) {
                    $result.status = 'incomplete'
                    $result.reason = "ntfs-hard-link-detected(links=$($nativeInfo.NumberOfLinks))"
                    return $result
                }
            }

            $result.safeToRead = $true
            $result.status = 'safe'
            return $result
        }
    }

    $result.status = 'incomplete'
    $result.reason = 'path-resolution-incomplete'
    return $result
}

function Parse-SkillFrontmatter {
    param([Parameter(Mandatory = $true)][hashtable]$FileInfo)

    $text = $FileInfo.text
    $match = [regex]::Match($text, '(?s)\A---\r?\n(.*?)\r?\n---(?:\r?\n|\z)')
    if (-not $match.Success) {
        return [ordered]@{
            hasFrontmatter = $false
            needsReview    = $false
            name           = $null
            description    = $null
            fmBytesRaw     = 0
            bodyBytesRaw   = $FileInfo.rawBytes
            bodyBytesLf    = $FileInfo.lfBytes
            bodyBytesCrlf  = $FileInfo.crlfBytes
        }
    }

    $fmFull = $match.Value
    $fmInner = $match.Groups[1].Value
    $bodyText = $text.Substring($match.Length)

    $name = $null
    $description = $null
    $needsReview = $false
    $seen = @{}
    $fmLines = $fmInner -split '\r?\n'
    for ($i = 0; $i -lt $fmLines.Count; $i++) {
        $line = $fmLines[$i]
        if ($line -match '^\s*(#|$)') { continue }
        # 仅解析仓内使用的顶层标量，复杂 YAML 留给人工核验。
        if ($line -cnotmatch '^(name|description) *:(?: +(.*)|$)') {
            $needsReview = $true
            continue
        }
        $field = $Matches[1]
        if ($seen.ContainsKey($field)) { $needsReview = $true; continue }
        $seen[$field] = $true
        $val = ([string]$Matches[2]).Trim()
        if ($val.StartsWith('#')) { $val = '' }
        if ($val -cmatch '^"([^"\\]*)"(?: +#.*)?$' -or $val -cmatch "^'([^']*)'(?: +#.*)?$") {
            $val = $Matches[1].Trim()
        } else {
            $val = ($val -replace '\s+#.*$', '').Trim()
            if ($field -eq 'description' -and $val -in @('>', '>-', '|', '|-', '>+', '|+')) {
                $descParts = New-Object System.Collections.Generic.List[string]
                $indent = 0
                for ($j = $i + 1; $j -lt $fmLines.Count; $j++) {
                    if ($fmLines[$j] -match '^( +)\S') {
                        if (!$indent) { $indent = $Matches[1].Length }
                        if ($Matches[1].Length -lt $indent) { $needsReview = $true }
                        $descParts.Add($fmLines[$j].Trim())
                        $i = $j
                    } elseif ($fmLines[$j] -match '^\s*$') {
                        $i = $j
                    } else {
                        break
                    }
                }
                $val = ($descParts -join ' ').Trim()
            } elseif ($val -match '^(?:null|~|true|false)$|^[\[\]{}!&*|>''"%@]|^[-?:](?:\s|$)|:(?:\s|$)') {
                $needsReview = $true
            }
        }
        if ($field -eq 'name') { $name = $val } else { $description = $val }
    }

    $bodyLf = $bodyText -replace "`r`n", "`n"
    $bodyCrlf = $bodyLf -replace "`n", "`r`n"

    return [ordered]@{
        hasFrontmatter = $true
        needsReview    = $needsReview
        name           = $name
        description    = $description
        fmBytesRaw     = $Script:Utf8NoBom.GetByteCount($fmFull)
        bodyBytesRaw   = $Script:Utf8NoBom.GetByteCount($bodyText)
        bodyBytesLf    = $Script:Utf8NoBom.GetByteCount($bodyLf)
        bodyBytesCrlf  = $Script:Utf8NoBom.GetByteCount($bodyCrlf)
    }
}

function Test-SubprojectStackClosure {
    <#
    .SYNOPSIS
        按子项目上下文判定受控依赖表的 requires / oneOf / conditional 闭合，避免 monorepo 多子项目同时含 vue2 与 vue3 时误报冲突。
    #>
    param([Parameter(Mandatory = $true)][hashtable[]]$Subprojects)

    $issues = New-Object System.Collections.Generic.List[string]
    foreach ($sp in $Subprojects) {
        $spName = if ($sp.ContainsKey('name')) { $sp.name } else { '(default)' }
        $selected = @($sp.stacks)
        foreach ($st in $selected) {
            if (-not $Script:ControlledStackMatrix.Contains($st)) {
                $issues.Add("subproject[$spName]: stack '$st' not in controlled matrix (manual-check)")
                continue
            }
            $rule = $Script:ControlledStackMatrix[$st]
            foreach ($req in $rule.requires) {
                if ($selected -notcontains $req) {
                    $issues.Add("subproject[$spName]: '$st' requires '$req'")
                }
            }
            foreach ($group in $rule.oneOf) {
                $hit = @($group | Where-Object { $selected -contains $_ })
                if ($hit.Count -ne 1) {
                    $issues.Add("subproject[$spName]: '$st' requires oneOf ($($group -join '|'))")
                }
            }
            if ($rule.conditional.Count) {
                if (-not $sp.ContainsKey('languages')) {
                    $issues.Add("subproject[$spName]: missing language evidence (manual-check)")
                } else {
                    foreach ($language in $sp.languages) {
                        if ($language -notin $rule.conditional -or $selected -notcontains $language) {
                            $issues.Add("subproject[$spName]: $st needs language $language")
                        }
                    }
                }
            }
        }
    }
    return [ordered]@{
        passed = ($issues.Count -eq 0)
        issues = @($issues.ToArray())
    }
}
#endregion

#region Baseline schema
function Get-BaselineSchemaContract {
    return [ordered]@{
        schemaVersion = '2.0'
        sourceRoot = $Script:RepoRoot
        sourceBaseline = @(@{relPath='AGENTS.md'; rawBytes='integer'; sha256='64 hex'})
        targets = @(@{
            canonicalPath='absolute directory matching -Targets'
            mode='project | skill | host'
            requiredPaths=@('retained references, target-relative')
            actions=@(@{action='add | overwrite | merge-custom | keep | delete | link | unlink'; relPath='target-relative'})
        })
        constraints=@(
            '项目仅 AGENTS.md 和 .agent 规则。skill 根为主副本，源 skills/<name>/ 前缀映射至目标根。host 根为宿主 skills 目录。'
            'add/overwrite/merge-custom 指定 sourceRelPath。merge-custom 另需 expectedSha256、customSectionSpec.sha256（原样后缀）。'
            'keep/overwrite/merge-custom/delete 均需 originalSha256。link 需 linkExpectedTarget（同批主副本绝对路径），unlink 最终为空。'
            '每个目标必须列 requiredPaths（允许空）。仅 skill 可用 directories 列额外保留的空目录。各列表内路径不重复，每个源至少使用一次。'
            '版本、路径、模式、动作和摘要须为字符串。对象键不得重复（解码后忽略大小写）。'
            'sourceBaseline、targets、actions 的元素及合入时的 customSectionSpec 须为单个对象，不可嵌套数组。'
            '仅校验所给基线的最终状态。计划批准、替换前原类型/指向/可恢复性和写前复核证据需另存，不能反推。'
        )
    }
}
#endregion

#region Audit Command
function Invoke-Audit {
    $checks = New-Object System.Collections.Generic.List[object]
    $state = @{
        hasFail       = $false
        hasIncomplete = $false
    }

    function Add-Check {
        param([string]$Category, [string]$Name, [string]$Status, [string]$Detail, [object]$Data = $null)
        if ($Status -eq 'fail') { $state.hasFail = $true }
        if ($Status -in @('incomplete', 'unparsed', 'manual-check')) { $state.hasIncomplete = $true }
        $checks.Add([ordered]@{
            category = $Category
            name     = $Name
            status   = $Status
            detail   = $Detail
            data     = $Data
        })
    }

    # 1. Root AGENTS.md budget & integrity
    $rootAgentsPath = Join-Path -Path $Script:RepoRoot -ChildPath 'AGENTS.md'
    $rootSafety = Inspect-SafeFileSystemNode -LiteralPath $rootAgentsPath -ExpectedKind 'File' -RequireMarkdownOrAllowlist
    $rootInfo = $null
    if (-not $rootSafety.safeToRead) {
        Add-Check -Category 'budget' -Name 'AGENTS.md' -Status 'incomplete' -Detail "无法安全读取 AGENTS.md: $($rootSafety.reason)" -Data $rootSafety
    } else {
        $rootInfo = Get-FileBytesInfo -LiteralPath $rootAgentsPath
        $maxBytes = [Math]::Max($rootInfo.rawBytes, $rootInfo.crlfBytes)
        $status = if ($maxBytes -le $RootTemplateBudget) { 'pass' } else { 'fail' }
        $margin = $RootTemplateBudget - $maxBytes
        $detail = "Raw=$($rootInfo.rawBytes)B, LF=$($rootInfo.lfBytes)B, CRLF=$($rootInfo.crlfBytes)B, BOM=$($rootInfo.hasBom), LE=$($rootInfo.lineEnding) | 模板预算=$RootTemplateBudget B (余量=${margin}B) / 硬上限=$RootTotalBudget B"
        Add-Check -Category 'budget' -Name 'AGENTS.md' -Status $status -Detail $detail -Data ([ordered]@{
            rawBytes       = $rootInfo.rawBytes
            lfBytes        = $rootInfo.lfBytes
            crlfBytes      = $rootInfo.crlfBytes
            hasBom         = $rootInfo.hasBom
            lineEnding     = $rootInfo.lineEnding
            templateBudget = $RootTemplateBudget
            totalHardLimit = $RootTotalBudget
            marginBytes    = $margin
            sha256         = $rootInfo.sha256
        })
    }

    # 2. Skills frontmatter & Antigravity preload body budget (<=24,000 B hard limit; sync-agent-standard <=23,000 B maint budget)
    $skillRoots = @(
        (Join-Path -Path $Script:RepoRoot -ChildPath 'skills'),
        (Join-Path -Path $Script:RepoRoot -ChildPath '.agents\skills')
    )
    $discoveredSkillFiles = New-Object System.Collections.Generic.List[string]
    foreach ($sr in $skillRoots) {
        $srSafety = Inspect-SafeFileSystemNode -LiteralPath $sr -ExpectedKind 'Directory'
        if ($srSafety.status -eq 'missing') { Add-Check 'skill-budget' $sr 'fail' '缺少 Skill 根目录'; continue }
        if (-not $srSafety.safeToRead) {
            Add-Check -Category 'skill-budget' -Name $sr -Status 'incomplete' -Detail "Skill 目录无法安全读取: $($srSafety.reason)"
            continue
        }
        foreach ($sub in (Get-ChildItem -LiteralPath $sr -Directory -Force)) {
            $subSafety = Inspect-SafeFileSystemNode -LiteralPath $sub.FullName -ExpectedKind 'Directory'
            if (-not $subSafety.safeToRead) {
                Add-Check -Category 'skill-budget' -Name $sub.FullName -Status 'incomplete' -Detail "Skill 子目录无法安全读取: $($subSafety.reason)"
                continue
            }
            $skillMd = Join-Path -Path $sub.FullName -ChildPath 'SKILL.md'
            $smSafety = Inspect-SafeFileSystemNode -LiteralPath $skillMd -ExpectedKind 'File' -RequireMarkdownOrAllowlist
            if ($smSafety.status -eq 'missing') {
                Add-Check -Category 'skill-frontmatter' -Name $sub.Name -Status 'fail' -Detail "缺少 SKILL.md: $skillMd"
                continue
            }
            if (-not $smSafety.safeToRead) {
                Add-Check -Category 'skill-budget' -Name $sub.Name -Status 'incomplete' -Detail "无法安全读取 SKILL.md: $($smSafety.reason)"
                continue
            }
            $discoveredSkillFiles.Add($skillMd)
            $sInfo = Get-FileBytesInfo -LiteralPath $skillMd
            $fm = Parse-SkillFrontmatter -FileInfo $sInfo
            $relSkill = $skillMd.Substring($Script:RepoRoot.Length).TrimStart('\')

            # Frontmatter check
            $fmErrors = New-Object System.Collections.Generic.List[string]
            if (-not $fm.hasFrontmatter) { $fmErrors.Add('缺少 YAML frontmatter') }
            if ([string]::IsNullOrWhiteSpace($fm.name)) { $fmErrors.Add('缺少 name 字段') }
            elseif ($fm.name -cne $sub.Name) { $fmErrors.Add("name('$($fm.name)') 与目录名('$($sub.Name)') 不一致") }
            if ([string]::IsNullOrWhiteSpace($fm.description)) { $fmErrors.Add('description 为空') }

            if ($fm.needsReview) {
                Add-Check 'skill-frontmatter' $relSkill 'incomplete' '字段重复或格式超出顶层标量检查范围，请人工复核'
            } elseif ($fmErrors.Count -eq 0) {
                Add-Check -Category 'skill-frontmatter' -Name $relSkill -Status 'pass' -Detail "name='$($fm.name)' 一致，description 非空"
            } else {
                Add-Check -Category 'skill-frontmatter' -Name $relSkill -Status 'fail' -Detail ($fmErrors -join '; ')
            }

            # Preload body budget check
            $bodyMax = [Math]::Max($fm.bodyBytesRaw, $fm.bodyBytesCrlf)
            $overHard = $bodyMax - $SkillPreloadHardLimit
            $maintLimit = if ($sub.Name -eq 'sync-agent-standard') { $SyncSkillMaintBudget } else { $SkillPreloadHardLimit }
            $budgetStatus = if ($bodyMax -gt $SkillPreloadHardLimit) {
                'fail'
            } elseif ($sub.Name -eq 'sync-agent-standard' -and $bodyMax -gt $SyncSkillMaintBudget) {
                'fail'
            } else {
                'pass'
            }
            $detailBudget = "总计=$($sInfo.rawBytes)B, FM=$($fm.fmBytesRaw)B, 正文CRLF=$($fm.bodyBytesCrlf)B, 正文LF=$($fm.bodyBytesLf)B | 预加载硬上限=$SkillPreloadHardLimit B"
            if ($sub.Name -eq 'sync-agent-standard') {
                $detailBudget += " / 维护预算=$SyncSkillMaintBudget B"
            }
            if ($overHard -gt 0) {
                $detailBudget += " (超出硬上限 ${overHard}B)"
            }
            Add-Check -Category 'skill-budget' -Name $relSkill -Status $budgetStatus -Detail $detailBudget -Data ([ordered]@{
                totalBytes    = $sInfo.rawBytes
                fmBytes       = $fm.fmBytesRaw
                bodyBytesCrlf = $fm.bodyBytesCrlf
                bodyBytesLf   = $fm.bodyBytesLf
                hardLimit     = $SkillPreloadHardLimit
                maintBudget   = $maintLimit
                overHardBytes = $overHard
            })
        }
    }

    # 3. Stable section anchors in AGENTS.md & cross-file references
    if ($null -ne $rootInfo) {
        $anchorPatterns = [ordered]@{
            '§3.1'  = '####\s*3\.1\s'
            '§3.2'  = '####\s*3\.2\s'
            '§3.2.1'= '####\s*3\.2\.1\s'
            '§3.3'  = '####\s*3\.3\s'
            '§3.4'  = '####\s*3\.4\s'
            '§3.5'  = '####\s*3\.5\s'
            '§3.6'  = '####\s*3\.6\s'
            '§3.7'  = '####\s*3\.7\s'
            '第6章' = '##\s*第6章\s'
            '第7章' = '##\s*第7章\s'
            '第7章①②③类' = '第①类.*第②类.*第③类'
        }
        $missingAnchors = New-Object System.Collections.Generic.List[string]
        foreach ($ak in $anchorPatterns.Keys) {
            $pat = $anchorPatterns[$ak]
            $found = if ($ak -eq '第7章①②③类') {
                ($rootInfo.lfText -match '第①类') -and ($rootInfo.lfText -match '第②类') -and ($rootInfo.lfText -match '第③类')
            } else {
                [regex]::IsMatch($rootInfo.lfText, $pat)
            }
            if (-not $found) { $missingAnchors.Add($ak) }
        }
        if ($missingAnchors.Count -eq 0) {
            Add-Check -Category 'anchors' -Name 'AGENTS.md 稳定章节锚点' -Status 'pass' -Detail "全部 $($anchorPatterns.Count) 处核心锚点完整存在"
        } else {
            Add-Check -Category 'anchors' -Name 'AGENTS.md 稳定章节锚点' -Status 'fail' -Detail "缺失锚点: $($missingAnchors -join ', ')"
        }
    }

    # Verify cross-file path references in markdown governance files
    $refScanFiles = New-Object System.Collections.Generic.List[string]
    foreach ($rel in @('AGENTS.md', 'README.md', '.agent\frontend-developer.md', '.agent\backend-developer.md')) {
        $p = Join-Path -Path $Script:RepoRoot -ChildPath $rel
        $refScanFiles.Add($p)
    }
    $stacksDir = Join-Path -Path $Script:RepoRoot -ChildPath '.agent\stacks'
    $stackFilesOnDisk = @()
    $stacksSafety = Inspect-SafeFileSystemNode -LiteralPath $stacksDir -ExpectedKind 'Directory'
    if ($stacksSafety.safeToRead) {
        $stackFilesOnDisk = @(Get-ChildItem -LiteralPath $stacksDir -Filter '*.md' -File -Force | Sort-Object Name)
        foreach ($sf in $stackFilesOnDisk) { $refScanFiles.Add($sf.FullName) }
    } else {
        Add-Check -Category 'references' -Name '.agent/stacks' -Status 'incomplete' -Detail "无法安全读取栈目录: $($stacksSafety.reason)"
    }
    foreach ($sf in $discoveredSkillFiles) {
        $refScanFiles.Add($sf)
        $refSubDir = Join-Path -Path ([System.IO.Path]::GetDirectoryName($sf)) -ChildPath 'references'
        $refSubSafety = Inspect-SafeFileSystemNode -LiteralPath $refSubDir -ExpectedKind 'Directory'
        if ($refSubSafety.safeToRead) {
            foreach ($rf in (Get-ChildItem -LiteralPath $refSubDir -Filter '*.md' -File -Force)) {
                $refScanFiles.Add($rf.FullName)
            }
        }
        elseif ($refSubSafety.status -ne 'missing') { Add-Check 'references' $sf 'incomplete' $refSubSafety.reason }
    }

    $brokenRefs = New-Object System.Collections.Generic.List[string]
    foreach ($scanPath in $refScanFiles) {
        $sfSafety = Inspect-SafeFileSystemNode -LiteralPath $scanPath -ExpectedKind 'File' -RequireMarkdownOrAllowlist
        if (-not $sfSafety.safeToRead) {
            Add-Check -Category 'references' -Name $scanPath -Status 'incomplete' -Detail "跳过不可安全读取文件: $($sfSafety.reason)"
            continue
        }
        $info = Get-FileBytesInfo -LiteralPath $scanPath
        $relOwner = $scanPath.Substring($Script:RepoRoot.Length).TrimStart('\')
        $ownerDir = [System.IO.Path]::GetDirectoryName($scanPath)

        # Check explicit .agent/.../*.md references (ignore wildcard globs like *.md or /**)
        $agentMatches = [regex]::Matches($info.lfText, '\.agent/(?:stacks/)?[a-z0-9][a-z0-9\-]*\.md')
        foreach ($m in $agentMatches) {
            $targetRel = $m.Value -replace '/', '\'
            $targetFull = Join-Path -Path $Script:RepoRoot -ChildPath $targetRel
            if (-not (Inspect-SafeFileSystemNode $targetFull).safeToRead) {
                $brokenRefs.Add("$relOwner -> $($m.Value)")
            }
        }

        # Check local markdown links like [label](references/foo.md) or [label](./skills/...)
        $linkMatches = [regex]::Matches($info.lfText, '\[[^\]]+\]\(([^)#\s]+\.md)\)')
        foreach ($m in $linkMatches) {
            $linkTarget = $m.Groups[1].Value
            if ($linkTarget -match '^(?:https?://|file://|@)') { continue }
            if ($linkTarget -match '[\*\<\>]') { continue }
            # Skip illustrative target-project bridge examples like ../../.agent/stacks/vue3.md inside README
            if ($relOwner -eq 'README.md' -and $linkTarget -like '../../.agent/*') { continue }
            $resolved = [IO.Path]::GetFullPath([IO.Path]::Combine($ownerDir, $linkTarget))
            if ((Test-PathOverlap $Script:RepoRoot $resolved) -ne 'a-contains-b' -or -not (Inspect-SafeFileSystemNode $resolved).safeToRead) {
                $brokenRefs.Add("$relOwner -> $linkTarget")
            }
        }
    }
    if ($brokenRefs.Count -eq 0) {
        Add-Check -Category 'references' -Name '仓内跨文件引用' -Status 'pass' -Detail "扫描 $($refScanFiles.Count) 个规范/Skill 文件，0 处断链"
    } else {
        $uniqueBroken = @($brokenRefs | Sort-Object -Unique)
        Add-Check -Category 'references' -Name '仓内跨文件引用' -Status 'fail' -Detail "发现 $($uniqueBroken.Count) 处断链: $($uniqueBroken -join '; ')"
    }

    # 4. Controlled stack dependency matrix audit (Must-Fix 19 Option 1)
    $diskStackNames = @($stackFilesOnDisk | ForEach-Object { [System.IO.Path]::GetFileNameWithoutExtension($_.Name) })
    $matrixNames = @($Script:ControlledStackMatrix.Keys)

    $missingOnDisk = @($matrixNames | Where-Object { $diskStackNames -notcontains $_ })
    $notInMatrix = @($diskStackNames | Where-Object { $matrixNames -notcontains $_ })

    if ($missingOnDisk.Count -gt 0) {
        Add-Check -Category 'stack-deps' -Name '受控依赖表存在性' -Status 'fail' -Detail "受控表声明但磁盘缺失: $($missingOnDisk -join ', ')"
    }
    if ($notInMatrix.Count -gt 0) {
        Add-Check -Category 'stack-deps' -Name '新增栈受控表覆盖' -Status 'manual-check' -Detail "磁盘新增栈尚未纳入受控表（禁宣称依赖闭合）: $($notInMatrix -join ', ')"
    }

    $readmeText = ''
    foreach ($must in @('skills\code-review-and-analysis\SKILL.md','.agents\skills\sync-agent-standard\SKILL.md',
        'skills\code-review-and-analysis\references\code-review.md','skills\code-review-and-analysis\references\issue-analysis.md',
        'skills\code-review-and-analysis\references\codebase-analysis.md',
        'scripts\agent-standard.ps1','evals\cases.md')) {
        if (-not (Inspect-SafeFileSystemNode (Join-Path $Script:RepoRoot $must)).safeToRead) {
            Add-Check 'references' $must 'incomplete' '必需文件缺失或无法安全核查'
        }
    }
    $localExample = Inspect-SafeFileSystemNode (Join-Path $Script:RepoRoot 'docs\harness-examples.md')
    if ($localExample.status -ne 'missing' -and !$localExample.safeToRead) {
        Add-Check 'references' 'docs/harness-examples.md' 'incomplete' $localExample.reason
    }
    $readmePath = Join-Path $Script:RepoRoot 'README.md'
    if ((Inspect-SafeFileSystemNode $readmePath).safeToRead) {
        $readmeText = (Get-FileBytesInfo $readmePath).lfText
    }

    $depMismatches = New-Object System.Collections.Generic.List[string]
    $unparsedNotes = New-Object System.Collections.Generic.List[string]

    foreach ($sf in $stackFilesOnDisk) {
        $stName = [System.IO.Path]::GetFileNameWithoutExtension($sf.Name)
        if (-not $Script:ControlledStackMatrix.Contains($stName)) { continue }
        $rule = $Script:ControlledStackMatrix[$stName]
        $sfSafety = Inspect-SafeFileSystemNode -LiteralPath $sf.FullName -ExpectedKind 'File' -RequireMarkdownOrAllowlist
        if (-not $sfSafety.safeToRead) {
            Add-Check -Category 'stack-deps' -Name $sf.Name -Status 'incomplete' -Detail "无法安全读取栈文件: $($sfSafety.reason)"
            continue
        }
        $info = Get-FileBytesInfo -LiteralPath $sf.FullName
        $headerLines = ($info.lfText -split "`n" | Select-Object -First 6) -join "`n"

        # Expected stack refs in header
        $expectedMentioned = New-Object System.Collections.Generic.List[string]
        foreach ($r in $rule.requires) { $expectedMentioned.Add($r) }
        foreach ($grp in $rule.oneOf) { foreach ($g in $grp) { $expectedMentioned.Add($g) } }
        foreach ($c in $rule.conditional) { $expectedMentioned.Add($c) }

        foreach ($exp in $expectedMentioned) {
            if ($headerLines -notmatch "(?:\.agent/stacks/)?$([regex]::Escape($exp))\.md") {
                $depMismatches.Add("$($sf.Name) 首部未声明预期组合 '$exp.md'")
            }
        }

        # 仅核 README 组合表第二列中的精确代码标记，禁止从其它段落推断。
        $combinations = @($readmeText.Split([char]10) | Where-Object { $_.StartsWith('|') } | ForEach-Object {
            if ($_.Split('|').Length -ge 4) { $_.Split('|')[2] }
        } | Where-Object { $_.Contains(('`' + $stName + '`')) })
        if (-not $combinations.Count) { $depMismatches.Add("README 组合表未列 $stName") }
        foreach ($combination in $combinations) {
            foreach ($dependency in $expectedMentioned) {
                if (-not $combination.Contains(('`' + $dependency + '`'))) {
                    $depMismatches.Add("README 组合 $stName 缺少 $dependency")
                }
            }
        }

        # Scan header for any extra .agent/stacks/<other>.md references not in controlled matrix
        $hdrRefs = [regex]::Matches($headerLines, '\.agent/stacks/([a-z0-9\-]+)\.md')
        foreach ($m in $hdrRefs) {
            $refName = $m.Groups[1].Value
            if ($refName -eq $stName) { continue }
            if ($expectedMentioned -contains $refName) { continue }
            # Known non-dependency contrast mentions (e.g., "改用 `.agent/stacks/uniapp.md`", "另行匹配 `.agent/stacks/js.md`")
            $ctxStart = [Math]::Max(0, $m.Index - 20)
            $ctxText = $headerLines.Substring($ctxStart, [Math]::Min(45, $headerLines.Length - $ctxStart))
            if ($ctxText -match '改用|不适用|不套用|另行匹配|按根协议匹配') {
                continue
            }
            $unparsedNotes.Add("$($sf.Name) 首部出现未纳入受控表的引用 '$refName.md'")
        }
    }

    if ($depMismatches.Count -eq 0 -and $unparsedNotes.Count -eq 0 -and $missingOnDisk.Count -eq 0 -and $notInMatrix.Count -eq 0) {
        # Self-test monorepo oneOf per-subproject evaluation
        $monoTest = Test-SubprojectStackClosure -Subprojects @(
            @{ name = 'app-a'; languages=@('js'); stacks = @('uniapp', 'vue2', 'js') },
            @{ name = 'app-b'; languages=@('ts'); stacks = @('uniapp', 'vue3', 'ts') }
        )
        $styleOnly = Test-SubprojectStackClosure -Subprojects @(@{stacks=@('vue3');languages=@()})
        $conflict = Test-SubprojectStackClosure -Subprojects @(@{stacks=@('uniapp','vue2','vue3','js');languages=@('js')})
        $missingLanguage = Test-SubprojectStackClosure -Subprojects @(@{stacks=@('vue3','js');languages=@('ts')})
        $monoStatus = if ($monoTest.passed -and $styleOnly.passed -and !$conflict.passed -and !$missingLanguage.passed) { 'pass' } else { 'fail' }
        Add-Check -Category 'stack-deps' -Name '15 份技术栈受控依赖一致性' -Status $monoStatus -Detail "受控栈首部引用与 README 组合表标记一致；oneOf 子项目上下文自检 $monoStatus"
    } else {
        if ($depMismatches.Count -gt 0) {
            Add-Check -Category 'stack-deps' -Name '受控依赖表与正文一致性' -Status 'fail' -Detail ($depMismatches -join '; ')
        }
        if ($unparsedNotes.Count -gt 0) {
            Add-Check -Category 'stack-deps' -Name '未解析自然语言栈引用' -Status 'unparsed' -Detail ($unparsedNotes -join '; ')
        }
    }

    $exitCode = if ($state.hasFail) { 1 } elseif ($state.hasIncomplete) { 2 } else { 0 }
    return [ordered]@{
        command   = 'audit'
        repoRoot  = $Script:RepoRoot
        checkedAt = (Get-Date).ToString('o')
        exitCode  = $exitCode
        summary   = [ordered]@{
            total      = $checks.Count
            passed     = @($checks | Where-Object { $_.status -eq 'pass' }).Count
            failed     = @($checks | Where-Object { $_.status -eq 'fail' }).Count
            incomplete = @($checks | Where-Object { $_.status -in @('incomplete', 'unparsed', 'manual-check') }).Count
        }
        checks    = @($checks.ToArray())
    }
}
#endregion

#region Drift Command (Basic Read-Only with R2 Safety Before Any Read)
function Compare-RootAgentsFile {
    param(
        [Parameter(Mandatory = $true)][hashtable]$SourceInfo,
        [Parameter(Mandatory = $true)][hashtable]$TargetInfo
    )

    if ($TargetInfo.sha256 -eq $SourceInfo.sha256) {
        return [ordered]@{
            status = 'exact-match'
            detail = "SHA-256 完全一致 ($($TargetInfo.rawBytes)B)"
        }
    }
    if ([string]::Equals($TargetInfo.lfText, $SourceInfo.lfText, [StringComparison]::Ordinal)) {
        return [ordered]@{
            status = 'exact-match'
            detail = "LF 语义一致（换行差异: 源=$($SourceInfo.lineEnding), 目标=$($TargetInfo.lineEnding)）"
        }
    }

    $srcTrim = $SourceInfo.lfText.TrimEnd("`n")
    $tgtLf = $TargetInfo.lfText
    if ($tgtLf.StartsWith($srcTrim, [StringComparison]::Ordinal)) {
        $suffix = $tgtLf.Substring($srcTrim.Length)
        if ($suffix -cmatch '\A\n+## 项目运行约定[ \t]*\n\s*\S') {
            $maxBytes = [Math]::Max($TargetInfo.rawBytes, $TargetInfo.crlfBytes)
            if ($maxBytes -le $RootTotalBudget) {
                return [ordered]@{
                    status = 'template-match-with-custom'
                    detail = "模板主体一致，末尾含项目定制段（总计 CRLF=$($TargetInfo.crlfBytes)B <= $RootTotalBudget B）"
                }
            } else {
                return [ordered]@{
                    status = 'template-diff'
                    detail = "模板主体一致但合入定制段后超出 $RootTotalBudget B 上限（CRLF=$($TargetInfo.crlfBytes)B）"
                }
            }
        }
    }

    return [ordered]@{
        status = 'template-diff'
        detail = "模板内容与权威源存在差异（不凭哈希推断新旧；源=$($SourceInfo.sha256.Substring(0,12)), 目标=$($TargetInfo.sha256.Substring(0,12))）"
    }
}

function Get-LocalPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path) -or $Path -match '^[\\/]|^[a-zA-Z]:($|[^\\/])|(?<!^[a-zA-Z]):|[<>"|?*]') {
        throw 'invalid-local-path'
    }
    $full = if ([IO.Path]::IsPathRooted($Path)) { [IO.Path]::GetFullPath($Path) }
        else { [IO.Path]::GetFullPath([IO.Path]::Combine($PWD.Path,$Path)) }
    if ($full -notmatch '^[a-zA-Z]:\\[^:]+' -or $full.Substring(2).Contains(':')) { throw 'local-directory-required' }
    return $full.TrimEnd('\')
}

function Test-RulePath([string]$Relative) {
    return $Relative -cmatch '^(AGENTS\.md|\.agent/(stacks/)?[a-z0-9-]+\.md)$'
}

function Test-AssetPath([string]$Relative) {
    # 对合法脚本与资源只按字节核对。无法确认的类型需人工复核。
    return $Relative -match '\.(md|txt|json|ya?ml|toml|csv|ps1|py|sh|js|mjs|cjs|ts|css|html|svg|png|jpe?g|gif|webp|ico|pdf|woff2?|bin)$'
}

function Get-Inventory {
    param([string]$Root,[switch]$Project)
    $files=@{}
    $dirs=@{}
    $issues=New-Object System.Collections.Generic.List[string]
    $pending=New-Object System.Collections.Generic.Stack[string]
    $rootCheck=Inspect-SafeFileSystemNode $Root Directory
    if (-not $rootCheck.safeToRead) { $issues.Add("root: $($rootCheck.status) $($rootCheck.reason)") }
    elseif ($Project) {
        $entry=Inspect-SafeFileSystemNode ([IO.Path]::Combine($Root,'AGENTS.md'))
        if ($entry.safeToRead) { $files['AGENTS.md']=$entry.path }
        elseif ($entry.status -ne 'missing') { $issues.Add("AGENTS.md: $($entry.reason)") }
        $agent=Inspect-SafeFileSystemNode ([IO.Path]::Combine($Root,'.agent')) Directory
        if ($agent.safeToRead) { $pending.Push($agent.path); $dirs['.agent']=$true }
        elseif ($agent.status -ne 'missing') { $issues.Add(".agent: $($agent.reason)") }
    } else { $pending.Push($Root) }
    while ($pending.Count) {
        $parent=$pending.Pop()
        try { $children=@(Get-ChildItem -LiteralPath $parent -Force -ErrorAction Stop) }
        catch { $issues.Add('cannot-enumerate-directory'); continue }
        foreach ($child in $children) {
            $rel=$child.FullName.Substring($Root.Length+1).Replace('\','/')
            $kind=if ($child.PSIsContainer) {'Directory'} else {'File'}
            $safe=Inspect-SafeFileSystemNode $child.FullName $kind
            if (-not $safe.safeToRead) { $issues.Add("$rel : $($safe.reason)"); continue }
            if ($files.ContainsKey($rel) -or $dirs.ContainsKey($rel)) { $issues.Add("duplicate: $rel"); continue }
            if ($child.PSIsContainer) {
                if (($Project -and $rel -cne '.agent/stacks') -or $child.Name -eq '.git') {
                    $issues.Add("unexpected-directory: $rel"); continue
                }
                $dirs[$rel]=$true
                $pending.Push($child.FullName)
            } elseif (($Project -and (Test-RulePath $rel)) -or (-not $Project -and (Test-AssetPath $rel))) {
                $files[$rel]=$child.FullName
            } else { $issues.Add("non-allowlisted: $rel") }
        }
    }
    return @{files=$files; directories=$dirs; issues=$issues.ToArray()}
}

function Compare-Inventory {
    param([string]$Source,[string]$Target,[switch]$Project)
    $src=Get-Inventory $Source -Project:$Project
    $entry=if ($Project) { 'AGENTS.md' } else { 'SKILL.md' }
    if (!$src.issues.Count -and !$src.files.ContainsKey($entry)) {
        [ordered]@{relPath=$entry;status='incomplete';detail='权威源缺少必需入口'}
        return
    }
    if (!$Project -and !$src.issues.Count -and (Inspect-SafeFileSystemNode $Target Directory).status -eq 'missing') {
        [ordered]@{relPath=[IO.Path]::GetFileName($Source);status='missing';detail='全局副本缺失'}
        return
    }
    $dst=Get-Inventory $Target -Project:$Project
    foreach ($issue in @($src.issues)+@($dst.issues)) {
        [ordered]@{relPath='(inventory)';status='incomplete';detail=$issue}
    }
    if ($src.issues.Count -or $dst.issues.Count) { return }
    $keys=@($src.files.Keys)+@($dst.files.Keys)
    foreach ($rel in ($keys | Sort-Object -Unique)) {
        if (-not $dst.files.ContainsKey($rel)) {
            if (-not $Project -or $rel -eq 'AGENTS.md') {
                [ordered]@{relPath=$rel;status='missing';detail='目标缺失'}
            }
            continue
        }
        if (-not $src.files.ContainsKey($rel)) {
            [ordered]@{relPath=$rel;status='extra';detail='源清单中不存在'}
            continue
        }
        $binary=($rel -notmatch '\.md$')
        $a=Get-FileBytesInfo $src.files[$rel] -RawOnly:$binary
        $b=Get-FileBytesInfo $dst.files[$rel] -RawOnly:$binary
        if ($Project -and $rel -eq 'AGENTS.md') {
            $cmp=Compare-RootAgentsFile $a $b
            [ordered]@{relPath=$rel;status=$cmp.status;detail=$cmp.detail}
        } elseif ($a.sha256 -eq $b.sha256 -or (!$binary -and [string]::Equals($a.lfText,$b.lfText,[StringComparison]::Ordinal))) {
            [ordered]@{relPath=$rel;status='exact-match';detail='字节一致或 Markdown 换行归一后正文一致'}
        } else { [ordered]@{relPath=$rel;status='template-diff';detail='内容差异'} }
    }
    if ($Project -and !$dst.directories.ContainsKey('.agent')) {
        [ordered]@{relPath='.agent/';status='not-configured';detail='无可选增量，未推断分发清单'}
    }
}

function Invoke-Drift {
    $projects=@()
    $globals=@()
    $jobs=@()
    foreach ($target in $Targets) {
        $jobs+=@{source=$Script:RepoRoot;target=(Get-LocalPath $target);skill=''}
    }
    if ($CheckGlobalSkills) {
        $repoSkills=[IO.Path]::Combine($Script:RepoRoot,'skills')
        $safe=Inspect-SafeFileSystemNode $repoSkills Directory
        if (!$safe.safeToRead) {
            $globals+=@{skill='(source)';target=$repoSkills;status='incomplete';items=@()}
        } else {
            $children=@(Get-ChildItem -LiteralPath $repoSkills -Directory -Force)
            if (!$children.Count) { $globals+=@{skill='(empty)';target=$repoSkills;status='incomplete';items=@()} }
            foreach ($child in $children) {
                $jobs+=@{source=$child.FullName;target=[IO.Path]::Combine($HOME,'.agents\skills',$child.Name);skill=$child.Name}
            }
        }
    }
    $overlaps=@(Get-Overlaps @($jobs | ForEach-Object {$_.target}))
    foreach ($job in $jobs) {
        $project=(!$job.skill)
        $items=@()
        if ($overlaps.Count) { $items+=@{relPath='(root)';status='incomplete';detail='路径重叠，未读正文'} }
        else {
            $items=@(Compare-Inventory $job.source $job.target -Project:$project)
        }
        if (!$items.Count) { $items+=@{relPath='(inventory)';status='incomplete';detail='无可比较项'} }
        $state=if (@($items | Where-Object {$_.status -eq 'incomplete'}).Count) {'incomplete'}
            elseif (@($items | Where-Object {$_.status -in 'missing','extra','template-diff'}).Count) {'drift'} else {'clean'}
        $report=@{target=$job.target;status=$state;items=$items}
        if ($project) { $projects+=$report } else { $report.skill=$job.skill; $globals+=$report }
    }
    $all=$projects+$globals
    $code=if (!$all.Count -or @($all|Where-Object {$_.status -eq 'incomplete'}).Count) {2}
        elseif (@($all|Where-Object {$_.status -eq 'drift'}).Count) {1} else {0}
    return [ordered]@{command='drift';repoRoot=$Script:RepoRoot;checkedAt=(Get-Date).ToString('o')
        exitCode=$code;projects=$projects;globalSkills=$globals;overlaps=$overlaps
        note='项目只比较根协议与现有增量。无历史分发清单不能判定缺少哪些增量，差异不证明版本新旧。'}
}
#endregion

#region Probe and verify
function Test-PathOverlap {
    param(
        [Parameter(Mandatory = $true)][string]$PathA,
        [Parameter(Mandatory = $true)][string]$PathB
    )
    $a = [System.IO.Path]::GetFullPath($PathA).TrimEnd('\').ToLowerInvariant()
    $b = [System.IO.Path]::GetFullPath($PathB).TrimEnd('\').ToLowerInvariant()
    if ($a -eq $b) { return 'same' }
    if ($b.StartsWith($a + '\',[StringComparison]::Ordinal)) { return 'a-contains-b' }
    if ($a.StartsWith($b + '\',[StringComparison]::Ordinal)) { return 'b-contains-a' }
    return 'none'
}

function Get-Overlaps([string[]]$Paths) {
    for ($i=0; $i -lt $Paths.Count; $i++) {
        foreach ($j in (-1..($i-1))) {
            $a=if ($j -eq -1) {$Script:RepoRoot} else {$Paths[$j]}
            $relation=Test-PathOverlap $a $Paths[$i]
            if ($relation -ne 'none') {
                $prefix=if ($j -eq -1) {'source'} else {'target'}
                [ordered]@{kind="$prefix-$relation";pathA=$a;pathB=$Paths[$i]}
            }
        }
    }
}

function Get-GitRecoveryClassification {
    param([string]$TargetRoot,[hashtable]$Inventory)
    # 仅核本地对象，不隐式拉取缺失对象，不刷新索引或运行过滤器、fsmonitor。
    $git=Get-Command git.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $unknown=@{status='unknown';reason='git-or-identity-unverified';items=@()}
    if (!$git -or $Inventory.issues.Count -or !$Inventory.files.Count) { return $unknown }
    $repo=$TargetRoot
    while ($repo -and $repo.Length -gt 3) {
        $metadata=Inspect-SafeFileSystemNode ([IO.Path]::Combine($repo,'.git')) Directory
        if ($metadata.safeToRead) { break }
        if ($metadata.status -ne 'missing') { return $unknown }
        $repo=[IO.Path]::GetDirectoryName($repo)
    }
    $items=@()
    $prev=$ErrorActionPreference
    try {
        $ErrorActionPreference='Continue'
        $argsGit=@('--no-lazy-fetch','--no-replace-objects','--no-optional-locks','--literal-pathspecs','-c','core.fsmonitor=false','-C',$TargetRoot)
        $valid=$false
        if ($repo -and $repo.Length -gt 3) {
            $actual=& $git.Source @argsGit rev-parse --show-toplevel 2>$null
            if ($LASTEXITCODE -ne 0 -or [IO.Path]::GetFullPath([string]$actual) -ne $repo) { return $unknown }
            $valid=$true
        }
        foreach ($rel in $Inventory.files.Keys) {
            $status='unknown'
            $reason='git-unverified'
            if (!$valid) { $status='unrecoverable'; $reason='not-in-repository' }
            elseif ((Inspect-SafeFileSystemNode $Inventory.files[$rel]).safeToRead) {
                $index=@(& $git.Source @argsGit ls-files --stage -- $rel 2>$null)
                if ($LASTEXITCODE -eq 0 -and !$index.Count) { $status='unrecoverable'; $reason='untracked-or-ignored' }
                elseif ($LASTEXITCODE -eq 0 -and $index.Count -eq 1 -and $index[0] -match '^(100[0-7]{3}) ([a-f0-9]+) 0\t') {
                    $mode=$Matches[1]; $oid=$Matches[2]
                    $head=@(& $git.Source @argsGit ls-tree HEAD -- $rel 2>$null)
                    if ($LASTEXITCODE -eq 0) {
                        if ($head.Count -ne 1 -or $head[0] -notmatch "^$mode blob $oid\s") {
                            $status='unrecoverable'; $reason='staged-changes'
                        } else {
                            $disk=& $git.Source @argsGit hash-object --no-filters -- $rel 2>$null
                            if ($LASTEXITCODE -eq 0 -and $disk -eq $oid) {
                                # 树和索引只保存对象 ID。确认对应 blob 在本地可读，丢弃正文。
                                & $git.Source @argsGit cat-file blob $oid 2>$null >$null
                                if ($LASTEXITCODE -eq 0) {
                                    $status='recoverable'; $reason='head-index-raw-match'
                                } else { $reason='local-blob-unavailable' }
                            } else { $reason='local-change-or-byte-conversion' }
                        }
                    }
                }
            }
            $items+=@{relPath=$rel;status=$status;reason=$reason}
        }
    } catch { return $unknown } finally { $ErrorActionPreference=$prev }
    $summary=if (@($items | Where-Object {$_.status -eq 'unknown'}).Count) {'unknown'}
        elseif (@($items | Where-Object {$_.status -eq 'unrecoverable'}).Count) {'unrecoverable'} else {'recoverable'}
    return @{status=$summary;reason='per-file';items=$items}
}

function Get-DeclaredMajor([string]$Spec) {
    if ($Spec -match '^[~^]?(\d+)(?:\.(?:\d+|x|\*)){0,2}(?:-[a-zA-Z0-9.-]+)?$') { return $Matches[1] }
    return ''
}

function Invoke-Probe {
    $hasIncomplete = $false
    $targetReports = New-Object System.Collections.Generic.List[object]
    $resolvedTargets = @($Targets | ForEach-Object { @{path=(Get-LocalPath $_)} })
    $overlaps=@(Get-Overlaps @($resolvedTargets | ForEach-Object { $_.path }))
    if ($overlaps.Count) {
        return [ordered]@{command='probe';repoRoot=$Script:RepoRoot;checkedAt=(Get-Date).ToString('o')
            exitCode=1;overlaps=$overlaps;targets=@()}
    }

    # 2. Per-target read-only metadata & shadowing probe (strictly allowlisted files; data only, never authorization)
    foreach ($rt in $resolvedTargets) {
        $dirSafe = Inspect-SafeFileSystemNode $rt.path Directory
        if (-not $dirSafe.safeToRead) {
            $hasIncomplete = $true
            $targetReports.Add([ordered]@{
                target   = $rt.path
                status   = 'incomplete'
                reason   = if ($dirSafe.status -eq 'missing') { 'target-directory-missing' } else { $dirSafe.reason }
            })
            continue
        }

        $root = $dirSafe.path
        $evidences = New-Object System.Collections.Generic.List[string]
        $stacks = New-Object System.Collections.Generic.List[string]
        $domains = New-Object System.Collections.Generic.List[string]
        $candidateCmds = New-Object System.Collections.Generic.List[string]
        $entryFiles = New-Object System.Collections.Generic.List[string]
        $targetIncomplete = $false
        $manual=New-Object System.Collections.Generic.List[string]
        $inventory=Get-Inventory $root -Project
        foreach ($issue in $inventory.issues) { $manual.Add($issue); $targetIncomplete=$true }
        $hasTests=$false
        # Shadowing & host entry scan (existence + link check only, no blind reading)
        $knownEntries = @(
            'AGENTS.md', 'AGENTS.override.md', 'CLAUDE.md', '.claude\CLAUDE.md', 'CLAUDE.local.md',
            'GEMINI.md', '.agents\AGENTS.md', '.agents\GEMINI.md', '.agents\rules', '.claude\rules',
            '.claude\AGENTS.md', '.grok\rules', '.agent\rules',
            '.cursor\rules', '.github\instructions', '.github\copilot-instructions.md'
        )
        foreach ($ke in $knownEntries) {
            $kind=if ($ke -match '\.md$') {'File'} else {'Directory'}
            $node=Inspect-SafeFileSystemNode ([IO.Path]::Combine($root,$ke)) $kind
            if ($node.safeToRead) { $entryFiles.Add($ke.Replace('\','/')) }
            elseif ($node.status -ne 'missing') { $manual.Add("$ke : $($node.reason)"); $targetIncomplete=$true }
        }

        # Allowlisted package.json inspection (only dependency names & script keys, never raw secrets)
        $pkgPath = Join-Path -Path $root -ChildPath 'package.json'
        $pkgSafe = Inspect-SafeFileSystemNode -LiteralPath $pkgPath -ExpectedKind 'File'
        if ($pkgSafe.safeToRead) {
            try {
                $pkgInfo = Get-FileBytesInfo -LiteralPath $pkgPath
                $pkgObj = $pkgInfo.text | ConvertFrom-Json
                $evidences.Add('package.json')
                $allDeps = @()
                if ($pkgObj.PSObject.Properties['dependencies'] -and $null -ne $pkgObj.dependencies) {
                    $allDeps += @($pkgObj.dependencies.PSObject.Properties | ForEach-Object { $_.Name })
                }
                if ($pkgObj.PSObject.Properties['devDependencies'] -and $null -ne $pkgObj.devDependencies) {
                    $allDeps += @($pkgObj.devDependencies.PSObject.Properties | ForEach-Object { $_.Name })
                }
                if ($allDeps -contains 'typescript') { $evidences.Add('typescript-dependency');$manual.Add('核目标源码语言，依赖不证明 TS') }
                foreach ($framework in 'vue','nuxt') {
                    if ($framework -notin $allDeps) { continue }
                    $domains.Add('frontend')
                    $majors=@(foreach ($section in 'dependencies','devDependencies') {
                        if ($pkgObj.PSObject.Properties[$section] -and $pkgObj.$section -and $pkgObj.$section.PSObject.Properties[$framework]) {
                            Get-DeclaredMajor ([string]$pkgObj.$section.$framework)
                        }
                    })
                    $majors=@($majors|Sort-Object -Unique)
                    if ($majors.Count -eq 1 -and $framework -eq 'vue' -and $majors[0] -in '2','3') {
                        $stacks.Add("vue$($majors[0])")
                    } elseif ($majors.Count -eq 1 -and $framework -eq 'nuxt' -and $majors[0] -in '3','4') {
                        $stacks.Add('nuxt');$stacks.Add('vue3')
                    } else { $manual.Add("$framework 版本不明确或不适用，核锁定主版本") }
                }
                if ($allDeps -contains 'react') { $domains.Add('frontend'); $stacks.Add('react') }
                if ($allDeps -contains 'next') { $domains.Add('frontend'); $stacks.Add('nextjs'); $stacks.Add('react') }
                if ($allDeps -contains 'react-native' -or $allDeps -contains 'expo') { $domains.Add('frontend'); $stacks.Add('react-native'); $stacks.Add('react') }
                if ($allDeps -contains 'vitest' -or $allDeps -contains 'jest' -or $allDeps -contains '@playwright/test' -or $allDeps -contains 'cypress') { $hasTests=$true }
                if ($allDeps -contains 'express' -or $allDeps -contains 'fastify' -or $allDeps -contains 'koa' -or $allDeps -contains '@nestjs/core') { $domains.Add('backend'); $stacks.Add('node') }

                if ($pkgObj.PSObject.Properties['scripts'] -and $null -ne $pkgObj.scripts) {
                    foreach ($sk in @('typecheck', 'type-check', 'lint', 'test')) {
                        if ($pkgObj.scripts.PSObject.Properties[$sk] -and $candidateCmds.Count -lt 3) {
                            $candidateCmds.Add("npm run $sk (script key present; verify side-effects before running)")
                        }
                    }
                }
            } catch {
                $targetIncomplete = $true
            }
        } elseif ($pkgSafe.status -eq 'incomplete') {
            $targetIncomplete = $true
        }

        $config=@{}
        foreach ($name in 'tsconfig.json','pom.xml','build.gradle','pyproject.toml','requirements.txt','manifest.json','pages.json','app.json','project.config.json') {
            $node=Inspect-SafeFileSystemNode ([IO.Path]::Combine($root,$name))
            $config[$name]=$node.safeToRead
            if ($node.status -eq 'incomplete') { $manual.Add("$name : $($node.reason)"); $targetIncomplete=$true }
        }
        if ($config['tsconfig.json']) { $evidences.Add('tsconfig.json');$manual.Add('核目标源码语言与 tsconfig 适用范围') }
        if ($config['pom.xml'] -or $config['build.gradle']) {
            $evidences.Add('java-build-manifest'); $domains.Add('backend'); $stacks.Add('java')
        }
        if ($config['pyproject.toml'] -or $config['requirements.txt']) {
            $evidences.Add('python-manifest'); $domains.Add('backend'); $stacks.Add('python')
        }
        if ($config['manifest.json'] -and $config['pages.json']) {
            $evidences.Add('uniapp-manifest');$domains.Add('frontend');$stacks.Add('uniapp')
        }
        if ($config['app.json'] -and $config['project.config.json']) {
            $evidences.Add('miniprogram-config');$domains.Add('frontend');$stacks.Add('miniprogram')
        }
        $uniqueDomains=@($domains | Sort-Object -Unique)
        if ($hasTests -and $uniqueDomains.Count -eq 1 -and $uniqueDomains[0] -eq 'frontend') { $stacks.Add('frontend-testing') }
        elseif ($hasTests) { $manual.Add('核实测试所属领域') }
        if ($stacks.Contains('vue2') -and $stacks.Contains('vue3')) {
            $manual.Add('Vue 主版本冲突，按子项目复核')
            $stacks.RemoveAll([Predicate[string]]{ param($s) $s -in 'vue2','vue3','nuxt' }) | Out-Null
        }
        if ($domains.Contains('frontend') -or $stacks.Contains('node')) { $manual.Add('按源码选择 js / ts / 混合及专项增量') }
        if (!$uniqueDomains.Count) { $manual.Add('无足够领域证据') }
        $uniqueStacks=@($stacks | Sort-Object -Unique)
        $gitRec=if ($targetIncomplete) { @{status='unknown';reason='unsafe-target';items=@()} }
            else { Get-GitRecoveryClassification $root $inventory }
        if ($targetIncomplete -or ($gitRec.status -eq 'unknown' -and $inventory.files.Count)) { $targetIncomplete=$true; $hasIncomplete=$true }

        $targetReports.Add([ordered]@{
            target                 = $root
            status                 = if ($targetIncomplete) { 'incomplete' } else { 'probed' }
            evidences              = @($evidences | Sort-Object -Unique)
            detectedDomains        = $uniqueDomains
            recommendedStacks      = $uniqueStacks
            entryFilesFound        = @($entryFiles | Sort-Object -Unique)
            manualCheck             = @($manual.ToArray())
            gitRecovery            = $gitRec
            candidateVerifyDraft   = @($candidateCmds.ToArray())
            dataBoundaryNote       = '以上均为只读探测数据，不构成执行授权；最终分发清单须经人工确认与组合依赖闭合。'
        })
    }

    if ($resolvedTargets.Count -eq 0) { $hasIncomplete = $true }
    $exitCode = if ($hasIncomplete) { 2 } else { 0 }
    return [ordered]@{
        command   = 'probe'
        repoRoot  = $Script:RepoRoot
        checkedAt = (Get-Date).ToString('o')
        exitCode  = $exitCode
        overlaps  = $overlaps
        targets   = @($targetReports.ToArray())
    }
}

function Get-RelativeName([object]$Value) {
    if ($Value -isnot [string] -or !$Value -or $Value -match '[\x00-\x1f:*?"<>|]') { throw 'invalid relative path' }
    $rel=$Value.Replace('\','/')
    foreach ($part in $rel.Split('/')) {
        if (!$part -or $part -match '[ .]$|^\.git$|^(con|prn|aux|nul|com[0-9]|lpt[0-9])(\.|$)' -or (Test-SensitiveFileName $part)) {
            throw 'unsafe relative path'
        }
    }
    return $rel
}

function Assert-Digest($Hash) {
    if ($Hash -isnot [string] -or $Hash -notmatch '\A[0-9a-f]{64}\z') { throw 'invalid SHA-256' }
}

function Assert-UniqueJsonKeys([string]$Text) {
    # ConvertFrom-Json 会覆盖同名键。先用两版 .NET 自带的流式读取器，逐对象检查解码后的键。
    Add-Type -AssemblyName System.Runtime.Serialization
    $reader=[Runtime.Serialization.Json.JsonReaderWriterFactory]::CreateJsonReader(
        $Script:Utf8Strict.GetBytes($Text),[Xml.XmlDictionaryReaderQuotas]::Max)
    $objects=@{}
    try {
        while ($reader.Read()) {
            if ($reader.NodeType -ne [Xml.XmlNodeType]::Element) { continue }
            $depth=$reader.Depth
            $parent=$objects[($depth-1)]
            if ($null -ne $parent) {
                $key=$reader.GetAttribute('item')
                if ($null -eq $key) { $key=$reader.LocalName }
                if ($parent.ContainsKey($key)) { throw 'duplicate JSON key' }
                $parent[$key]=$true
            }
            # 数组的相邻元素合法同名，只有对象需要独立键集合。
            $objects[$depth]=if ($reader.GetAttribute('type') -eq 'object') { @{} } else { $null }
        }
    } finally { $reader.Close() }
}

function Get-VerificationPlan($Baseline) {
    if ($Baseline.schemaVersion -isnot [string] -or $Baseline.schemaVersion -cne '2.0' -or
        $Baseline.sourceRoot -isnot [string] -or $Baseline.sourceRoot -ne $Script:RepoRoot) { throw 'version/source mismatch' }
    if (!$Targets.Count -or $Baseline.targets -isnot [array] -or $Baseline.targets.Count -ne $Targets.Count) { throw 'target mismatch' }
    if ($Baseline.sourceBaseline -isnot [array] -or !$Baseline.sourceBaseline.Count) { throw 'missing source' }
    $requested=@{}
    foreach ($path in $Targets) {
        $canonical=Get-LocalPath $path
        if ($requested.ContainsKey($canonical)) { throw 'duplicate target' }
        $requested[$canonical]=$true
    }
    if (@(Get-Overlaps @($requested.Keys)).Count) { throw 'overlap' }
    $sources=@{}
    $used=@{}
    foreach ($src in $Baseline.sourceBaseline) {
        if ($src -isnot [System.Management.Automation.PSCustomObject]) { throw 'expected source object' }
        $rel=Get-RelativeName $src.relPath
        Assert-Digest $src.sha256
        if ($sources.ContainsKey($rel) -or ($src.rawBytes -isnot [long] -and $src.rawBytes -isnot [int]) -or $src.rawBytes -lt 0) { throw 'invalid source' }
        $sources[$rel]=$src
    }
    $plan=@{}
    foreach ($spec in $Baseline.targets) {
        if ($spec -isnot [System.Management.Automation.PSCustomObject]) { throw 'expected target object' }
        if ($spec.canonicalPath -isnot [string] -or $spec.mode -isnot [string]) { throw 'invalid target fields' }
        $path=Get-LocalPath $spec.canonicalPath
        if ($path -ne $spec.canonicalPath -or !$requested.ContainsKey($path) -or $plan.ContainsKey($path)) { throw 'target mismatch' }
        if ($spec.mode -notin 'project','skill','host' -or $spec.actions -isnot [array] -or !$spec.actions.Count -or $spec.requiredPaths -isnot [array]) { throw 'missing scope' }
        foreach ($legacy in 'approvedActions','explicitKeeps','explicitDeletes','linkExpectedTarget','customSectionSpec') {
            if ($spec.PSObject.Properties[$legacy]) { throw 'legacy target actions' }
        }
        $actions=@{}
        $directories=@{}
        $name=[IO.Path]::GetFileName($path)
        if ($spec.mode -eq 'project') { $directories['.agent']=$true; $directories['.agent/stacks']=$true }
        if ($spec.PSObject.Properties['directories']) {
            if ($spec.mode -ne 'skill' -or $spec.directories -isnot [array]) { throw 'unexpected directory list' }
            foreach ($sub in $spec.directories) {
                $folder=Get-RelativeName $sub
                if ($directories.ContainsKey($folder)) { throw 'duplicate directory' }
                $directories[$folder]=$true
            }
        }
        foreach ($action in $spec.actions) {
            if ($action -isnot [System.Management.Automation.PSCustomObject]) { throw 'expected action object' }
            $rel=Get-RelativeName $action.relPath
            if ($actions.ContainsKey($rel) -or $directories.ContainsKey($rel)) { throw 'duplicate action' }
            $op=$action.action
            if ($op -isnot [string]) { throw 'invalid action type' }
            if ($spec.mode -eq 'host') {
                if ($op -notin 'link','unlink' -or $rel -notmatch '^[a-z0-9-]+$') { throw 'invalid host action' }
            } else {
                if ($spec.mode -eq 'project' -and !(Test-RulePath $rel)) { throw 'non-rule' }
                if ($spec.mode -eq 'skill' -and !(Test-AssetPath $rel)) { throw 'unverified resource type' }
                if ($op -notin 'add','overwrite','merge-custom','keep','delete') { throw 'unknown action' }
                if ($op -ne 'add') { Assert-Digest $action.originalSha256 }
                if ($op -in 'add','overwrite','merge-custom') {
                    $from=Get-RelativeName $action.sourceRelPath
                    $expected=if ($spec.mode -eq 'project') { $rel } else { "skills/$name/$rel" }
                    if ($from -cne $expected -or !$sources.ContainsKey($from)) { throw 'mapping mismatch' }
                    $used[$from]=$true
                }
                if ($op -eq 'merge-custom') {
                    if ($action.customSectionSpec -isnot [System.Management.Automation.PSCustomObject]) { throw 'expected custom section object' }
                    if ($rel -cne 'AGENTS.md' -or $spec.mode -ne 'project') { throw 'invalid merge' }
                    Assert-Digest $action.expectedSha256
                    Assert-Digest $action.customSectionSpec.sha256
                }
            }
            $actions[$rel]=$action
        }
        # 先检查显式清单，再统一补齐空目录及保留文件的祖先，避免依赖声明顺序。
        foreach ($rel in (@($directories.Keys)+@($actions.Keys))) {
            if ($actions.ContainsKey($rel) -and $actions[$rel].action -in 'delete','unlink') { continue }
            $parent=$rel
            while ($parent.Contains('/')) {
                $parent=$parent.Substring(0,$parent.LastIndexOf('/'))
                if ($actions.ContainsKey($parent)) { throw 'file-directory collision' }
                $directories[$parent]=$true
            }
        }
        $references=@{}
        foreach ($required in $spec.requiredPaths) {
            $rel=Get-RelativeName $required
            if ($references.ContainsKey($rel)) { throw 'duplicate required path' }
            $references[$rel]=$true
            if (!$actions.ContainsKey($rel) -or $actions[$rel].action -in 'delete','unlink') { throw 'missing required path' }
        }
        if ($spec.mode -ne 'host') {
            $entry=if ($spec.mode -eq 'project') {'AGENTS.md'} else {'SKILL.md'}
            if (!$actions.ContainsKey($entry) -or $actions[$entry].action -notin 'add','overwrite','merge-custom') { throw 'missing entry' }
        }
        $plan[$path]=@{mode=$spec.mode;actions=$actions;directories=$directories}
    }
    foreach ($scope in $plan.Values) {
        if ($scope.mode -ne 'host') { continue }
        foreach ($rel in $scope.actions.Keys) {
            $action=$scope.actions[$rel]
            if ($action.action -ne 'link') { continue }
            if ($action.linkExpectedTarget -isnot [string]) { throw 'invalid link target type' }
            $master=Get-LocalPath $action.linkExpectedTarget
            if ($master -ne $action.linkExpectedTarget -or !$plan.ContainsKey($master) -or $plan[$master].mode -ne 'skill' -or
                [IO.Path]::GetFileName($master) -cne $rel) { throw 'link master not in plan' }
        }
    }
    if ($sources.Count -ne $used.Count) { throw 'unused source' }
    return @{targets=$plan;sources=$sources}
}

function Test-MergedRoot([byte[]]$Bytes,$Source,$Action) {
    $offset=[int]$Source.rawBytes
    if ($offset -ge $Bytes.Length -or $Bytes.Length -gt $RootTotalBudget) { return $false }
    $text=$Script:Utf8Strict.GetString($Bytes)
    if ($Script:Utf8NoBom.GetByteCount(($text -replace '\r?\n',([string][char]13+[char]10))) -gt $RootTotalBudget) { return $false }
    $prefix=New-Object byte[] $offset
    $suffix=New-Object byte[] ($Bytes.Length-$offset)
    [Array]::Copy($Bytes,$prefix,$offset)
    [Array]::Copy($Bytes,$offset,$suffix,0,$suffix.Length)
    return ((Get-Sha256Hex $prefix) -eq $Source.sha256 -and (Get-Sha256Hex $suffix) -eq $Action.customSectionSpec.sha256 -and
        (Get-Sha256Hex $Bytes) -eq $Action.expectedSha256)
}

function Compare-Action($Root,$Rel,$Action,$Sources) {
    $file=[IO.Path]::Combine($Root,$Rel.Replace('/','\'))
    $node=Inspect-SafeFileSystemNode $file
    if ($Action.action -in 'delete','unlink') {
        if ($node.status -eq 'missing') { return 'pass' }
        if ($node.exists) { return 'fail' }
        return 'incomplete'
    }
    if ($Action.action -eq 'link') {
        if (!$node.leafLink -or $node.kind -ne 'directory-reparse' -or $node.linkType -notin 'Junction','SymbolicLink' -or !$node.linkTarget) { return 'incomplete' }
        if ($node.linkTarget -ne $Action.linkExpectedTarget) { return 'fail' }
        if (!(Inspect-SafeFileSystemNode $Action.linkExpectedTarget Directory).safeToRead) { return 'incomplete' }
        return 'pass'
    }
    if ($node.status -eq 'missing') { return 'fail' }
    if (!$node.safeToRead) { return 'incomplete' }
    $bytes=Get-SafeBytes $file
    if ($Action.action -eq 'keep') {
        $ok=(Get-Sha256Hex $bytes) -eq $Action.originalSha256
    } else {
        $src=$Sources[$Action.sourceRelPath.Replace('\','/')]
        if ($Action.action -eq 'merge-custom') { $ok=Test-MergedRoot $bytes $src $Action }
        else { $ok=($bytes.Length -eq $src.rawBytes -and (Get-Sha256Hex $bytes) -eq $src.sha256) }
    }
    if ($ok) { return 'pass' }
    return 'fail'
}

function Invoke-Verify {
    $result=[ordered]@{command='verify';mode='baseline-invalid';repoRoot=$Script:RepoRoot;checkedAt=(Get-Date).ToString('o')
        exitCode=2;syncAcceptancePassed=$false;targets=@()
        preWriteCheckNote='只核所给清单的写后状态，不证明基线已批准、写前复核或宿主加载。'}
    if (!$BaselinePath -and !$BaselineJson) {
        $result.mode='current-consistency-only'; $result.detail='必须提供 v2.0 基线'; return $result
    }
    try {
        if ($BaselinePath) {
            if ($BaselineJson -or [IO.Path]::GetExtension($BaselinePath) -ne '.json') { throw 'baseline input' }
            $BaselineJson=(Get-FileBytesInfo $BaselinePath).text
        }
        if (!$BaselineJson.TrimStart().StartsWith('{')) { throw 'baseline object' }
        Assert-UniqueJsonKeys $BaselineJson
        $plan=Get-VerificationPlan ($BaselineJson | ConvertFrom-Json)
    } catch {
        $result.detail="基线未通过结构、范围或安全校验（检查脚本第 $($_.InvocationInfo.ScriptLineNumber) 行），不予验收"
        return $result
    }
    $result.mode='baseline-driven'
    $result.exitCode=0
    foreach ($root in $plan.targets.Keys) {
        $scope=$plan.targets[$root]
        $items=@()
        $node=Inspect-SafeFileSystemNode $root Directory
        if (!$node.safeToRead) {
            $items+=@{relPath='(root)';status='incomplete';detail=$node.reason}
        } elseif ($scope.mode -ne 'host') {
            $inventory=Get-Inventory $root -Project:($scope.mode -eq 'project')
            foreach ($issue in $inventory.issues) { $items+=@{relPath='(inventory)';status='incomplete';detail=$issue} }
            foreach ($rel in $inventory.files.Keys) {
                if (!$scope.actions.ContainsKey($rel)) { $items+=@{relPath=$rel;status='fail';detail='清单外文件'} }
            }
            foreach ($folder in $inventory.directories.Keys) {
                if (!$scope.directories.ContainsKey($folder)) { $items+=@{relPath=$folder;status='fail';detail='清单外目录'} }
            }
            if ($scope.mode -eq 'skill') {
                foreach ($folder in $scope.directories.Keys) {
                    if (!$inventory.directories.ContainsKey($folder)) { $items+=@{relPath=$folder;status='fail';detail='目录缺失'} }
                }
            }
        }
        if ($node.safeToRead) {
            foreach ($rel in ($scope.actions.Keys | Sort-Object)) {
                $action=$scope.actions[$rel]
                try { $state=Compare-Action $root $rel $action $plan.sources }
                catch { $state='incomplete' }
                $items+=@{relPath=$rel;status=$state;detail=$action.action}
            }
        }
        $status=if (@($items | Where-Object {$_.status -eq 'fail'}).Count) {'fail'}
            elseif (!$items.Count -or @($items | Where-Object {$_.status -ne 'pass'}).Count) {'incomplete'} else {'pass'}
        if ($status -eq 'fail') { $result.exitCode=1 }
        if ($status -eq 'incomplete' -and !$result.exitCode) { $result.exitCode=2 }
        $result.targets+=@{target=$root;status=$status;items=$items}
    }
    $result.syncAcceptancePassed=($result.exitCode -eq 0 -and $result.targets.Count -eq $Targets.Count)
    return $result
}
#endregion

#region Output & Entrypoint
try {
    if ($TargetsJson) {
        if ($Targets.Count -or $TargetsJson.TrimStart()[0] -ne '[') { throw 'use one target list' }
        # 5.1 默认保留数组，7 需禁止管道展开，否则单个嵌套数组或 null 会丢失层级。
        $jsonOptions=@{}
        if ($PSVersionTable.PSVersion.Major -ge 7) { $jsonOptions.NoEnumerate=$true }
        $parsedTargets=ConvertFrom-Json -InputObject $TargetsJson @jsonOptions
        foreach ($targetPath in $parsedTargets) {
            if ($targetPath -isnot [string]) { throw 'expected a JSON array of paths' }
        }
        $Targets=@($parsedTargets)
    }
    $output = switch ($Command) {
        'audit'  { Invoke-Audit }
        'drift'  { Invoke-Drift }
        'probe'  { Invoke-Probe }
        'verify' { Invoke-Verify }
        'schema' {
            [ordered]@{
                command  = 'schema'
                repoRoot = $Script:RepoRoot
                exitCode = 0
                schema   = Get-BaselineSchemaContract
            }
        }
    }

    if ($Json) {
        Write-Output ($output | ConvertTo-Json -Depth 10)
    } else {
        Write-Output "=== agent-standard $Command (exitCode=$($output.exitCode)) ==="
        if ($output.Contains('repoRoot')) { Write-Output "RepoRoot: $($output.repoRoot)" }
        if ($Command -eq 'audit') {
            Write-Output ("Summary: total={0}, passed={1}, failed={2}, incomplete={3}" -f $output.summary.total, $output.summary.passed, $output.summary.failed, $output.summary.incomplete)
            foreach ($c in $output.checks) {
                Write-Output ("[{0,-12}] ({1}) {2} :: {3}" -f $c.status.ToUpperInvariant(), $c.category, $c.name, $c.detail)
            }
        } elseif ($Command -eq 'drift') {
            Write-Output "Note: $($output.note)"
            foreach ($p in $output.projects) {
                Write-Output "Project [$($p.status.ToUpperInvariant())]: $($p.target)"
                foreach ($it in $p.items) {
                    Write-Output ("  - [{0,-26}] {1} :: {2}" -f $it.status, $it.relPath, $it.detail)
                }
            }
            foreach ($g in $output.globalSkills) {
                Write-Output "GlobalSkill [$($g.status.ToUpperInvariant())]: $($g.skill) ($($g.target))"
                foreach ($it in $g.items) {
                    Write-Output ("  - [{0,-26}] {1} :: {2}" -f $it.status, $it.relPath, $it.detail)
                }
            }
        } elseif ($Command -eq 'probe') {
            if ($output.overlaps.Count -gt 0) {
                Write-Output "Overlaps detected ($($output.overlaps.Count)):"
                foreach ($ov in $output.overlaps) { Write-Output "  - [$($ov.kind)] $($ov.pathA) <-> $($ov.pathB)" }
            }
            foreach ($tp in $output.targets) {
                Write-Output "Target [$($tp.status.ToUpperInvariant())]: $($tp.target)"
                if ($tp.Contains('recommendedStacks')) {
                    Write-Output ("  Domains: {0} | Stacks: {1} | GitRecovery: {2}" -f ($tp.detectedDomains -join ','), ($tp.recommendedStacks -join ','), $tp.gitRecovery.status)
                    Write-Output ("  Entries: {0}" -f ($tp.entryFilesFound -join ', '))
                    foreach ($note in $tp.manualCheck) { Write-Output "  Manual: $note" }
                } elseif ($tp.Contains('reason')) {
                    Write-Output "  Reason: $($tp.reason)"
                }
            }
        } elseif ($Command -eq 'verify') {
            Write-Output "Mode: $($output.mode) | syncAcceptancePassed=$($output.syncAcceptancePassed)"
            if ($output.Contains('detail')) { Write-Output "Detail: $($output.detail)" }
            if ($output.Contains('preWriteCheckNote')) { Write-Output "Note: $($output.preWriteCheckNote)" }
            if ($output.Contains('targets')) {
                foreach ($vt in $output.targets) {
                    Write-Output "Target [$($vt.status.ToUpperInvariant())]: $($vt.target)"
                    foreach ($it in $vt.items) { Write-Output ("  - [{0,-10}] {1} :: {2}" -f $it.status, $it.relPath, $it.detail) }
                }
            }
        } elseif ($Command -eq 'schema') {
            Write-Output ($output.schema | ConvertTo-Json -Depth 10)
        }
    }

    exit [int]$output.exitCode
} catch {
    $errObj = [ordered]@{
        command  = $Command
        exitCode = 3
        error    = "检查失败，行 $($_.InvocationInfo.ScriptLineNumber)，类型 $($_.Exception.GetType().Name)"
    }
    if ($Json) {
        Write-Output ($errObj | ConvertTo-Json -Depth 5)
    } else {
        [Console]::Error.WriteLine("agent-standard $Command failed: $($errObj.error)")
    }
    exit 3
}
#endregion
