#requires -Version 5.1
# 仅操作本次新建的隔离合成目录，不调用宿主、远端服务或真实项目 Git 写操作。
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$entry=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\agent-standard.ps1'))
$repo=[IO.Path]::GetDirectoryName([IO.Path]::GetDirectoryName($entry))
$base=[IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$lab=[IO.Path]::Combine($base,('as-eval-'+[guid]::NewGuid().ToString('N')))
$utf8=New-Object Text.UTF8Encoding($false)
$passed=0
$skipped=0
$failures=New-Object System.Collections.Generic.List[string]
$createdLinks=New-Object System.Collections.Generic.List[string]

function Add-SampleFile([string]$Name,[string]$Text) {
    $dest=[IO.Path]::GetFullPath([IO.Path]::Combine($lab,$Name))
    if (!$dest.StartsWith($lab+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'sample outside lab' }
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
    [IO.File]::WriteAllText($dest,$Text,$utf8)
}

function Get-SampleDigest([byte[]]$Bytes) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

function Invoke-Sample([string]$Command,[string[]]$Paths,[object]$Baseline=$null) {
    $options=@{Command=$Command;Targets=$Paths;Json=$true}
    if ($null -ne $Baseline) { $options.BaselineJson=ConvertTo-Json -InputObject $Baseline -Depth 12 -Compress }
    $raw=& $entry @options
    $exitValue=$LASTEXITCODE
    $report=($raw -join [Environment]::NewLine) | ConvertFrom-Json
    if ($report.exitCode -ne $exitValue -or $exitValue -eq 3) {
        throw "unexpected exit $exitValue for $Command $($raw -join '')"
    }
    return $report
}

function Assert-Sample([string]$Name,[bool]$Condition) {
    if ($Condition) { $script:passed++; Write-Host "PASS $Name" }
    else { $script:failures.Add($Name); Write-Host "FAIL $Name" }
}

function Skip-Samples([string]$Reason,[string[]]$Names) {
    foreach ($name in $Names) { $script:skipped++; Write-Host "SKIP $name ($Reason)" }
}

function Assert-Verify([string]$Name,[int]$Expected,[string[]]$Paths,[object]$Baseline) {
    $report=Invoke-Sample verify $Paths $Baseline
    $ok=($report.exitCode -eq $Expected -and $report.syncAcceptancePassed -eq ($Expected -eq 0))
    if (!$ok) { Write-Host ($report | ConvertTo-Json -Depth 6 -Compress) }
    Assert-Sample $Name $ok
}

function Remove-SampleTree([string]$Dir) {
    # 不递归穿透任何重解析点。只在确认的随机临时目录内逐项清理。
    $full=[IO.Path]::GetFullPath($Dir)
    if ($full -ne $lab -and !$full.StartsWith($lab+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'unexpected cleanup root' }
    if (([IO.File]::GetAttributes($full) -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'unexpected linked directory' }
    foreach ($item in (Get-ChildItem -LiteralPath $full -Force)) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'unexpected reparse point' }
        if ($item.PSIsContainer) { Remove-SampleTree $item.FullName }
        else {
            if ($item.IsReadOnly) { $item.IsReadOnly=$false }
            [IO.File]::Delete($item.FullName)
        }
    }
    [IO.Directory]::Delete($full,$false)
}

if ([IO.Directory]::Exists($lab) -or [IO.File]::Exists($lab) -or !$lab.StartsWith($base,[StringComparison]::OrdinalIgnoreCase) -or
    $lab.StartsWith($repo+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'need fresh isolated TEMP outside source' }
[void][IO.Directory]::CreateDirectory($lab)
try {
    $first=Join-Path $lab 'app,[1]'
    $second=Join-Path $lab 'other'
    $rootText=[IO.File]::ReadAllText((Join-Path $repo 'AGENTS.md'))
    $rootBytes=$utf8.GetBytes($rootText)
    $hash=Get-SampleDigest $rootBytes
    Add-SampleFile 'app,[1]\AGENTS.md' $rootText
    Add-SampleFile 'other\AGENTS.md' $rootText
    $source=@{relPath='AGENTS.md';rawBytes=$rootBytes.Length;sha256=$hash}
    $copy=@{relPath='AGENTS.md';sourceRelPath='AGENTS.md';action='add'}
    $target=@{canonicalPath=$first;mode='project';actions=@($copy);requiredPaths=@()}
    $baseline=@{schemaVersion='2.0';sourceRoot=$repo;sourceBaseline=@($source);targets=@($target)}
    $audit=Invoke-Sample audit @()
    $expectedChecks=@(
        'budget:AGENTS.md','anchors:AGENTS.md 稳定章节锚点','references:仓内跨文件引用','stack-deps:15 份技术栈受控依赖一致性'
        'skill-budget:skills\code-review-and-analysis\SKILL.md','skill-budget:.agents\skills\sync-agent-standard\SKILL.md'
        'skill-frontmatter:skills\code-review-and-analysis\SKILL.md','skill-frontmatter:.agents\skills\sync-agent-standard\SKILL.md'
    )
    $actualChecks=@($audit.checks | Where-Object { $_.status -eq 'pass' } | ForEach-Object { $_.category+':'+$_.name })
    Assert-Sample 'audit budgets and stack matrix' ($audit.exitCode -eq 0 -and !@($expectedChecks | Where-Object { $_ -notin $actualChecks }).Count)
    Assert-Sample 'schema version' ((Invoke-Sample schema @()).schema.schemaVersion -eq '2.0')
    $noEvidence=Invoke-Sample verify $first $null
    Assert-Sample 'no evidence' ($noEvidence.exitCode -eq 2 -and $noEvidence.mode -eq 'baseline-missing' -and !$noEvidence.syncAcceptancePassed)
    Assert-Verify 'empty baseline' 2 $first @{}
    Assert-Verify 'matching target with comma and brackets' 0 $first $baseline
    $baseline.sourceBaseline=@(,@($source))
    Assert-Verify 'nested source array' 2 $first $baseline
    $baseline.sourceBaseline=@($source)
    $baseline.targets=@(,@($target))
    Assert-Verify 'nested target array' 2 $first $baseline
    $baseline.targets=@($target)
    $target.actions=@(,@($copy))
    Assert-Verify 'nested action array' 2 $first $baseline
    $target.actions=@($copy,$false)
    Assert-Verify 'mixed action types' 2 $first $baseline
    $target.actions=@($copy)
    $validJson=ConvertTo-Json -InputObject $baseline -Depth 12 -Compress
    $escaped=$validJson.Replace('"action":"add"','"\u0061ction":"add"')
    $accepted=(& $entry -Command verify -Targets $first -BaselineJson $escaped -Json) | ConvertFrom-Json
    Assert-Sample 'single escaped key' ($escaped -cne $validJson -and $LASTEXITCODE -eq 0 -and $accepted.syncAcceptancePassed)
    $conflict=$validJson.Replace('"action":"add"','"action":"delete","action":"add"')
    foreach ($badJson in @($conflict,$conflict.Replace('"action":"delete"','"\u0041ction":"delete"'))) {
        $rejected=(& $entry -Command verify -Targets $first -BaselineJson $badJson -Json) | ConvertFrom-Json
        Assert-Sample "reject duplicate nested key (escaped=$($badJson.Contains('\u0041')))" ($LASTEXITCODE -eq 2 -and $rejected.mode -eq 'baseline-invalid' -and !$rejected.syncAcceptancePassed -and $rejected.detail -match 'duplicate JSON key')
    }
    $malformed='{"schemaVersion":"2.0","marker":"SECRET_FRAG_999", bad}'
    $malformedOut=& $entry -Command verify -Targets $first -BaselineJson $malformed -Json
    $malformedExit=$LASTEXITCODE
    $malformedReport=($malformedOut -join "`n") | ConvertFrom-Json
    Assert-Sample 'malformed JSON does not echo input fragment' ($malformedExit -eq 2 -and $malformedReport.mode -eq 'baseline-invalid' -and (($malformedOut -join "`n") -notlike '*SECRET_FRAG_999*'))
    $keepNoHash=[ordered]@{action='keep';relPath='.agent/local.md'}
    $missingFieldBaseline=@{schemaVersion='2.0';sourceRoot=$repo;sourceBaseline=@($source);targets=@(@{canonicalPath=$first;mode='project';actions=@($copy,$keepNoHash);requiredPaths=@()})}
    $strictOut=& $entry -Command verify -Targets $first -BaselineJson (ConvertTo-Json -InputObject $missingFieldBaseline -Depth 12 -Compress) -Json
    $strictExit=$LASTEXITCODE
    $strictReport=($strictOut -join "`n") | ConvertFrom-Json
    Assert-Sample 'missing required field falls back to generic error' ($strictExit -eq 2 -and $strictReport.mode -eq 'baseline-invalid' -and !$strictReport.syncAcceptancePassed -and $strictReport.detail -notlike '*originalSha256*' -and $strictReport.detail -notlike '*PropertyNotFound*')
    $mappingBad=ConvertTo-Json -InputObject @{schemaVersion='2.0';sourceRoot=$repo;sourceBaseline=@(@{relPath='.agent/frontend-developer.md';rawBytes=1;sha256=('0'*64)});targets=@(@{canonicalPath=$first;mode='project';actions=@(@{action='add';relPath='AGENTS.md';sourceRelPath='.agent/frontend-developer.md'});requiredPaths=@()})} -Depth 12 -Compress
    $mappingReport=(& $entry -Command verify -Targets $first -BaselineJson $mappingBad -Json) | ConvertFrom-Json
    Assert-Sample 'mapping mismatch reason is surfaced' ($LASTEXITCODE -eq 2 -and $mappingReport.mode -eq 'baseline-invalid' -and $mappingReport.detail -like '*mapping mismatch*')
    $targetWithLegacy=@{canonicalPath=$first;mode='project';actions=@($copy);requiredPaths=@();explicitDeletes=@('old.md')}
    $legacyMixed=@{schemaVersion='2.0';sourceRoot=$repo;sourceBaseline=@($source);targets=@($targetWithLegacy)}
    Assert-Verify 'v2 baseline with legacy target field rejected' 2 $first $legacyMixed
    foreach ($badName in 'duplicate.json','packages.lock.json','secrets.json','service-account.json') {
        $body=if ($badName -eq 'duplicate.json') { $conflict } else { $validJson }
        Add-SampleFile $badName $body
        $rejected=(& $entry -Command verify -Targets $first -BaselinePath (Join-Path $lab $badName) -Json) | ConvertFrom-Json
        Assert-Sample "reject baseline $badName" ($LASTEXITCODE -eq 2 -and $rejected.mode -eq 'baseline-invalid' -and !$rejected.syncAcceptancePassed)
    }
    foreach ($case in @(
        @{name='boolean version';field='schemaVersion';value=$true}
        @{name='numeric version';field='schemaVersion';value=2}
        @{name='empty array version';field='schemaVersion';value=@()}
        @{name='boolean source';field='sourceRoot';value=$true}
    )) {
        $invalid=$baseline.Clone()
        $invalid[$case.field]=$case.value
        Assert-Verify $case.name 2 $first $invalid
    }
    $target.canonicalPath=@($first)
    Assert-Verify 'array canonical path' 2 $first $baseline
    $target.canonicalPath=$first
    $target.mode=@('project')
    Assert-Verify 'array mode' 2 $first $baseline
    $target.mode='project'
    $copy.action=@('add')
    Assert-Verify 'array action' 2 $first $baseline
    $copy.action='add'
    $target.requiredPaths=@('AGENTS.md','agents.md')
    Assert-Verify 'duplicate required reference' 2 $first $baseline
    $target.requiredPaths=@()
    $baseline.schemaVersion='1.0'
    Assert-Verify 'legacy baseline cannot grant acceptance' 2 $first $baseline
    $baseline.schemaVersion='2.0'
    Add-SampleFile 'candidate.json' (ConvertTo-Json -InputObject $baseline -Depth 12 -Compress)
    $fromDisk=(& $entry -Command verify -Targets $first -BaselinePath (Join-Path $lab 'candidate.json') -Json) | ConvertFrom-Json
    Assert-Sample 'file baseline accepted' ($fromDisk.syncAcceptancePassed -and $LASTEXITCODE -eq 0)
    $target.actions=@($copy,@{action='delete';relPath='.agent/stacks/old.md';originalSha256=$hash})
    Assert-Verify 'approved deletion absent' 0 $first $baseline
    $target.actions=@($copy)
    $source.rawBytes++
    Assert-Verify 'byte length mismatch' 1 $first $baseline
    $source.rawBytes--
    Assert-Verify 'wrong requested target' 2 $second $baseline
    Assert-Verify 'missing requested target' 2 @($first,$second) $baseline
    $baseline.sourceBaseline=@($source,$source)
    Assert-Verify 'duplicate source' 2 $first $baseline
    $baseline.sourceBaseline=@($source)
    $target.actions=@($copy,$copy)
    Assert-Verify 'duplicate action' 2 $first $baseline
    $target.actions=@($copy,@{action='future';relPath='.agent/stacks/vue3.md'})
    Assert-Verify 'unknown action' 2 $first $baseline
    $target.actions=@($copy,@{action='delete';relPath='../other/AGENTS.md';originalSha256=$hash})
    Assert-Verify 'relative traversal' 2 $first $baseline
    $target.actions=@($copy)
    $target.requiredPaths=@('.agent/frontend-developer.md')
    Assert-Verify 'missing required reference' 2 $first $baseline
    $target.requiredPaths=@()
    $jsonList=ConvertTo-Json -InputObject @($first,$second) -Compress
    $driftJson=(& $entry -Command drift -TargetsJson $jsonList -Json) | ConvertFrom-Json
    Assert-Sample 'drift keeps comma in JSON paths' ($LASTEXITCODE -eq 0 -and $driftJson.projects.Count -eq 2 -and
        $first -in $driftJson.projects.target -and $second -in $driftJson.projects.target)

    $drift=Invoke-Sample drift $first
    Assert-Sample 'root-only project consistent status' ($drift.exitCode -eq 0 -and $drift.projects[0].status -eq 'clean')
    Add-SampleFile 'app,[1]\AGENTS.md' ($rootText.Replace('T1','t1'))
    Assert-Sample 'case matters' ((Invoke-Sample drift $first).exitCode -eq 1)
    Assert-Verify 'altered file' 1 $first $baseline
    Add-SampleFile 'app,[1]\AGENTS.md' ($rootText.Replace([string][char]13,''))
    Assert-Sample 'normalized newlines' ((Invoke-Sample drift $first).exitCode -eq 0)
    Add-SampleFile 'app,[1]\AGENTS.md' ($rootText+'unapproved suffix')
    Assert-Sample 'plain suffix not custom' ((Invoke-Sample drift $first).exitCode -eq 1)
    $suffix=[Environment]::NewLine+'## 项目运行约定'+[Environment]::NewLine+'- fixture'
    Add-SampleFile 'app,[1]\AGENTS.md' ($rootText+$suffix)
    Assert-Sample 'custom section' ((Invoke-Sample drift $first).exitCode -eq 0)
    $merge=@{action='merge-custom';relPath='AGENTS.md';sourceRelPath='AGENTS.md';originalSha256=$hash
        expectedSha256=(Get-SampleDigest ($utf8.GetBytes($rootText+$suffix)));customSectionSpec=@{sha256=(Get-SampleDigest ($utf8.GetBytes($suffix)))}}
    $target.actions=@($merge)
    Assert-Verify 'custom prefix suffix and combined digest' 0 $first $baseline
    $section=$merge.customSectionSpec
    $merge.customSectionSpec=@($section)
    Assert-Verify 'nested custom section array' 2 $first $baseline
    $merge.customSectionSpec=$section
    $merge.customSectionSpec.sha256=$hash
    Assert-Verify 'wrong suffix hash' 1 $first $baseline
    $oversize=$suffix+('x'*1000)
    Add-SampleFile 'app,[1]\AGENTS.md' ($rootText+$oversize)
    $merge.expectedSha256=Get-SampleDigest ($utf8.GetBytes($rootText+$oversize))
    $merge.customSectionSpec.sha256=Get-SampleDigest ($utf8.GetBytes($oversize))
    Assert-Verify 'custom over hard limit despite correct hashes' 1 $first $baseline
    Add-SampleFile 'app,[1]\AGENTS.md' $rootText
    $target.actions=@($copy)
    Add-SampleFile 'app,[1]\.agent\local.md' ''
    Assert-Verify 'extra rule' 1 $first $baseline
    $keep=@{action='keep';relPath='.agent/local.md'}
    $target.actions=@($copy,$keep)
    Assert-Verify 'missing keep digest' 2 $first $baseline
    $keep.originalSha256=$hash
    Assert-Verify 'keep changed' 1 $first $baseline
    $keep.originalSha256=Get-SampleDigest ([byte[]]@())
    Assert-Verify 'empty kept file' 0 $first $baseline
    $keep.action='delete'
    Assert-Verify 'delete still present' 1 $first $baseline
    $keep.action='keep'
    $secondTarget=@{canonicalPath=$second;mode='project';actions=@($copy);requiredPaths=@()}
    $baseline.targets=@($target,$secondTarget)
    Assert-Verify 'different target inventories' 0 @($second,$first) $baseline
    Assert-Verify 'duplicate target not accepted' 2 @($first,$first) $baseline
    Assert-Verify 'overlapping targets not accepted' 2 @($first,(Join-Path $first '.agent')) $baseline
    $overlap=Invoke-Sample probe @($first,(Join-Path $first '.agent'))
    Assert-Sample 'stop before overlapping probe' ($overlap.exitCode -eq 1 -and $overlap.targets.Count -eq 0)
    $git=Get-Command git.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $expectedProbeExit=if ($git) { 0 } else { 2 }
    $probeJson=(& $entry -Command probe -TargetsJson $jsonList -Json) | ConvertFrom-Json
    Assert-Sample 'JSON target array' ($LASTEXITCODE -eq $expectedProbeExit -and $probeJson.exitCode -eq $expectedProbeExit -and $probeJson.targets.Count -eq 2 -and
        $first -in $probeJson.targets.target -and $second -in $probeJson.targets.target)
    if (!$git) {
        Assert-Sample 'no Git leaves recovery unknown' (@($probeJson.targets | Where-Object {
            $_.status -eq 'incomplete' -and $_.gitRecovery.status -eq 'unknown'
        }).Count -eq 2)
    }
    foreach ($badList in @(@{name='nested array';json="[$jsonList]"},@{name='null';json='[null]'})) {
        $invalid=(& $entry -Command probe -TargetsJson $badList.json -Json) | ConvertFrom-Json
        Assert-Sample "reject JSON target $($badList.name)" ($LASTEXITCODE -eq 3 -and $invalid.exitCode -eq 3)
    }
    foreach ($mode in 'probe','drift') {
        foreach ($sample in @(
            @{path='D:\sample-a,E:\sample-b';code='invalid-local-path'},
            @{path='D:\';code='local-directory-required'}
        )) {
            $rejected=(& $entry -Command $mode -Targets $sample.path -Json) | ConvertFrom-Json
            Assert-Sample "$mode exposes only $($sample.code)" ($LASTEXITCODE -eq 3 -and $rejected.exitCode -eq 3 -and
                $rejected.command -eq $mode -and @($rejected.PSObject.Properties).Count -eq 3 -and
                $rejected.error -cmatch ('^检查失败，行 \d+，类型 \w+ \('+$sample.code+'\)$'))
        }
    }
    $malformed=(& $entry -Command probe -TargetsJson '[invalid-local-path-private-sample' -Json) | ConvertFrom-Json
    Assert-Sample 'unknown JSON exception stays redacted' ($LASTEXITCODE -eq 3 -and $malformed.exitCode -eq 3 -and
        $malformed.error -cmatch '^检查失败，行 \d+，类型 \w+$')

    Assert-Sample 'absent shadow entries' ($probeJson.targets[1].entryFilesFound -notcontains '.claude/AGENTS.md')
    Add-SampleFile 'shadow\.claude\AGENTS.md' ''
    Add-SampleFile 'shadow\.grok\rules\sample.md' ''
    Add-SampleFile 'shadow\.agent\rules\legacy.md' ''
    $shadow=Invoke-Sample probe (Join-Path $lab 'shadow')
    $found=$shadow.targets[0].entryFilesFound
    Assert-Sample 'shadow entries retain old directory warning' ($shadow.exitCode -eq 2 -and
        '.grok/rules' -in $found -and '.claude/AGENTS.md' -in $found -and '.agent/rules' -in $found -and
        ($shadow.targets[0].manualCheck -join ' ') -match 'unexpected-directory: .agent/rules')
    Add-SampleFile 'other\package.json' '{"dependencies":{"vue":"^3.2.47","typescript":"^6"}}'
    $probe=Invoke-Sample probe $second
    Assert-Sample 'Vue 3.2 and no forced TS' ($probe.targets[0].recommendedStacks -contains 'vue3' -and $probe.targets[0].recommendedStacks -notcontains 'ts')
    Add-SampleFile 'other\package.json' '{"dependencies":{"nuxt":"^2.17.0","vue":"^2.7.16"}}'
    $probe=Invoke-Sample probe $second
    Assert-Sample 'Nuxt 2 excluded' ($probe.targets[0].recommendedStacks -contains 'vue2' -and $probe.targets[0].recommendedStacks -notcontains 'nuxt')
    Add-SampleFile 'other\package.json' '{"dependencies":{"nuxt":"4.0.0"}}'
    $probe=Invoke-Sample probe $second
    Assert-Sample 'Nuxt 4 requires Vue 3' ($probe.targets[0].recommendedStacks -contains 'vue3' -and $probe.targets[0].recommendedStacks -contains 'nuxt')
    Add-SampleFile 'other\package.json' '{"dependencies":{"express":"5","jest":"30"}}'
    Assert-Sample 'backend Jest not frontend' ((Invoke-Sample probe $second).targets[0].recommendedStacks -notcontains 'frontend-testing')
    Add-SampleFile 'other\package.json' '{"dependencies":{"vue":"workspace:*"}}'
    $probe=Invoke-Sample probe $second
    Assert-Sample 'unknown Vue requires review' ($probe.targets[0].manualCheck.Count -gt 0 -and $probe.targets[0].recommendedStacks -notcontains 'vue3')

    Add-SampleFile 'other\.agent\.env.sample' ''
    $blocked=Invoke-Sample drift $second
    Assert-Sample 'blocked path before hashing' ($blocked.exitCode -eq 2 -and ($blocked.projects[0].items.detail -join ' ') -match 'sensitive-path-blocked')
    # 只用合成目录调用真实比较函数，避免访问全局 Skill 目录。
    & {
        . $entry -Command schema -Json | Out-Null
        $tableSample=@'
| 项目 | 组合 |
|---|---|
| 其它 | `node` |

### 技术栈识别与组合参考
| 项目类型 | 推荐组合 | 说明 |
|---|---|---|
| Vue 3 | `frontend` + `vue3` + `js` | 示例 |
| Node.js | `backend` + `node` | 示例 |

### 跨工具加载与兼容
| 项目 | 组合 |
|---|---|
| 其它 | `react` |
'@
        $tableRows=@(Get-StackTableRows $tableSample)
        $dataCells=@($tableRows | ForEach-Object { $_.Split('|')[2] } | Where-Object { $_ -notmatch '^\s*-+\s*$' -and $_.Trim() -cne '推荐组合' })
        Assert-Sample 'stack table scope ignores other tables' ($dataCells.Count -eq 2 -and ($dataCells -join ' ') -like '*vue3*' -and ($dataCells -join ' ') -like '*node*' -and ($dataCells -join ' ') -notlike '*react*')
        Assert-Sample 'stack table missing section returns empty' (@(Get-StackTableRows "| a | b |`n|---|---|`n| 其它 | ``x`` |").Count -eq 0)
        foreach ($sample in @(
            @{key='comment'; body='description: # TODO'; expected=''; review=$false}
            @{key='empty'; body='description:'; expected=''; review=$false}
            @{key='nested'; body="metadata:`n  description: child"; expected=''; review=$true}
            @{key='duplicate'; body="description: first`ndescription: second"; expected='first'; review=$true}
            @{key='collection'; body='description: [one]'; expected='[one]'; review=$true}
            @{key='plain'; body='description: usable # comment'; expected='usable'; review=$false}
            @{key='quoted'; body='description: "text # literal"'; expected='text # literal'; review=$false}
            @{key='folded'; body="description: >-`n  first`n  second"; expected='first second'; review=$false}
        )) {
            $parsed=Parse-SkillFrontmatter @{text="---`nname: demo`n$($sample.body)`n---`nbody"}
            Assert-Sample "frontmatter $($sample.key)" ($parsed.name -ceq 'demo' -and
                [string]$parsed.description -ceq $sample.expected -and $parsed.needsReview -eq $sample.review)
        }
        $left=Join-Path $lab 'left'
        $right=Join-Path $lab 'right'
        [void][IO.Directory]::CreateDirectory($left)
        $absent=Join-Path $lab 'absent'
        $items=@(Compare-Inventory $left $absent)
        Assert-Sample 'missing destination does not hide missing source entry' ($items.Count -eq 1 -and $items[0].status -eq 'incomplete' -and $items[0].relPath -eq 'SKILL.md')
        [void][IO.Directory]::CreateDirectory($right)
        $items=@(Compare-Inventory $left $right)
        Assert-Sample 'empty skills incomplete' ($items.Count -eq 1 -and $items[0].status -eq 'incomplete' -and $items[0].relPath -eq 'SKILL.md')
        $items=@(Compare-Inventory $left $right -Project)
        Assert-Sample 'both project entries absent' ($items.Count -eq 1 -and $items[0].status -eq 'incomplete' -and $items[0].relPath -eq 'AGENTS.md')
        Add-SampleFile 'left\config.json' '{}'
        Add-SampleFile 'right\config.json' '{}'
        $items=@(Compare-Inventory $left $right)
        Assert-Sample 'matching assets without entry incomplete' ($items.Count -eq 1 -and $items[0].status -eq 'incomplete')
        Add-SampleFile 'left\SKILL.md' 'fixture'
        $items=@(Compare-Inventory $left $absent)
        Assert-Sample 'valid source missing destination' ($items.Count -eq 1 -and $items[0].status -eq 'missing' -and $items[0].relPath -eq 'left')
        $items=@(Compare-Inventory $left $right)
        Assert-Sample 'missing target skill' (@($items | Where-Object { $_.relPath -eq 'SKILL.md' -and $_.status -eq 'missing' }).Count -eq 1)
        Add-SampleFile 'right\SKILL.md' 'fixture'
        $items=@(Compare-Inventory $left $right)
        Assert-Sample 'normal JSON resource' ($items.Count -eq 2 -and !@($items | Where-Object { $_.status -ne 'exact-match' }).Count)
        foreach ($name in 'packages.lock.json','service-account.json','secrets.json') {
            Add-SampleFile "left\$name" '{}'
            Add-SampleFile "right\$name" '{}'
            $node=Inspect-SafeFileSystemNode (Join-Path $left $name)
            Assert-Sample "blocked metadata $name" (!$node.safeToRead -and $node.reason -eq 'sensitive-path-blocked')
        }
        $items=@(Compare-Inventory $left $right)
        Assert-Sample 'blocked skill inventories' ($items.Count -eq 6 -and !@($items | Where-Object { $_.status -ne 'incomplete' }).Count)
    }

    $skill=Join-Path $lab 'master\demo'
    $hostRoot=Join-Path $lab 'host'
    Add-SampleFile 'master\demo\SKILL.md' $rootText
    $binary=[byte[]]@(255,0,135,7)
    [IO.File]::WriteAllBytes((Join-Path $skill 'logo.png'),$binary)
    $skillPlan=@{canonicalPath=$skill;mode='skill';requiredPaths=@('logo.png');actions=@(
        @{action='add';relPath='SKILL.md';sourceRelPath='skills/demo/SKILL.md'},
        @{action='add';relPath='logo.png';sourceRelPath='skills/demo/logo.png'})}
    $assets=@{schemaVersion='2.0';sourceRoot=$repo;targets=@($skillPlan);sourceBaseline=@(
        @{relPath='skills/demo/SKILL.md';rawBytes=$rootBytes.Length;sha256=$hash},
        @{relPath='skills/demo/logo.png';rawBytes=4;sha256=(Get-SampleDigest $binary)})}
    Assert-Verify 'skill binary resources' 0 $skill $assets
    $skillPlan.actions+=@{action='delete';relPath='packages.lock.json';originalSha256=$hash}
    Assert-Verify 'blocked relative lockfile even when absent' 2 $skill $assets
    $skillPlan.actions=@($skillPlan.actions[0],$skillPlan.actions[1])
    $skillPlan.directories=@('temp','TEMP')
    Assert-Verify 'duplicate directories' 2 $skill $assets
    $skillPlan.directories=@('logo.png/empty')
    $collision=Invoke-Sample verify $skill $assets
    Assert-Sample 'file cannot parent empty directory' ($collision.mode -eq 'baseline-invalid' -and $collision.exitCode -eq 2)
    $skillPlan.directories=@('assets/icons/empty')
    Assert-Verify 'missing nested empty directory' 1 $skill $assets
    [void][IO.Directory]::CreateDirectory((Join-Path $skill 'assets\icons\empty'))
    Assert-Verify 'nested empty directory with implicit parents' 0 $skill $assets
    $skillPlan.directories=@('assets/icons/empty','assets','assets/icons')
    Assert-Verify 'explicit parents in any order' 0 $skill $assets
    [void][IO.Directory]::CreateDirectory($hostRoot)
    $linkAction=@{action='link';relPath='demo';linkExpectedTarget=$skill}
    $assets.targets+=@{canonicalPath=$hostRoot;mode='host';requiredPaths=@();actions=@($linkAction)}
    Assert-Verify 'missing host link' 2 @($skill,$hostRoot) $assets
    $linkAction.linkExpectedTarget=@($skill)
    $invalidLink=Invoke-Sample verify @($skill,$hostRoot) $assets
    Assert-Sample 'array link target' ($invalidLink.mode -eq 'baseline-invalid' -and $invalidLink.exitCode -eq 2)
    $linkAction.linkExpectedTarget=$skill
    $link=Join-Path $hostRoot 'demo'
    try {
        [void](New-Item -ItemType Junction -Path $link -Target $skill -ErrorAction Stop)
        $createdLinks.Add($link)
    } catch {
        Skip-Samples 'junction not available' @('host link matches master','link still present','unapproved target link','dangling junction is not deleted')
    }
    if ($createdLinks.Contains($link)) {
        Assert-Verify 'host link matches master' 0 @($skill,$hostRoot) $assets
        $linkAction.action='unlink'
        Assert-Verify 'link still present' 1 @($skill,$hostRoot) $assets
        Assert-Sample 'unapproved target link' ((Invoke-Sample probe $link).exitCode -eq 2)
        $empty=Join-Path $lab 'empty'
        $dangling=Join-Path $hostRoot 'retired'
        [void][IO.Directory]::CreateDirectory($empty)
        [void](New-Item -ItemType Junction -Path $dangling -Target $empty -ErrorAction Stop)
        $createdLinks.Add($dangling)
        [IO.Directory]::Delete($empty,$false)
        $linkAction.relPath='retired'
        Assert-Verify 'dangling junction is not deleted' 1 @($skill,$hostRoot) $assets
    }
    $hard=Join-Path $lab 'hard'
    [void][IO.Directory]::CreateDirectory($hard)
    $hardCreated=$false
    try {
        [void](New-Item -ItemType HardLink -Path (Join-Path $hard 'AGENTS.md') -Target (Join-Path $second 'AGENTS.md') -ErrorAction Stop)
        $hardCreated=$true
    } catch { Skip-Samples 'hardlink not available' @('hardlink blocked') }
    if ($hardCreated) {
        $report=Invoke-Sample probe $hard
        Assert-Sample 'hardlink blocked' ($report.exitCode -eq 2 -and ($report.targets[0].manualCheck -join ' ') -match 'ntfs-hard-link-detected')
    }

    $gitSkipReason='Git not available'
    if ($git) {
        # 独立探测 Git 能力，不能用被测 probe 的失败推断环境不支持。
        $optionExit=& {
            $ErrorActionPreference='Continue'
            & $git.Source --no-lazy-fetch --version *> $null
            $LASTEXITCODE
        }
        if ($optionExit -notin 0,129) { throw 'failed to check Git options' }
        $gitSkipReason=if ($optionExit -eq 129) { 'Git lacks --no-lazy-fetch' }
    }
    if (!$gitSkipReason) {
        foreach ($key in 'GIT_DIR','GIT_INDEX_FILE','GIT_WORK_TREE','GIT_COMMON_DIR','GIT_OBJECT_DIRECTORY',
            'GIT_ALTERNATE_OBJECT_DIRECTORIES','GIT_CONFIG','GIT_CONFIG_COUNT','GIT_CONFIG_PARAMETERS','GIT_NAMESPACE') {
            if (Test-Path -LiteralPath "Env:$key") { throw 'external Git location override' }
        }
        $sampleRepo=Join-Path $lab 'git-fixture'
        Add-SampleFile 'git-fixture\.gitignore' 'AGENTS.md'
        Add-SampleFile 'git-fixture\AGENTS.md' 'ignored'
        Add-SampleFile 'git-fixture\sub\.agent\local.md' 'untracked'
        # 隔离全局配置和属性。只操作本次创建的临时仓库，不继承外部 hooks 或签名配置。
        $saved=@{}
        $isolated=@{GIT_CONFIG_NOSYSTEM='1';GIT_CONFIG_GLOBAL=(Join-Path $lab 'empty.gitconfig');GIT_ATTR_NOSYSTEM='1'}
        Add-SampleFile 'empty.gitconfig' ''
        $emptyHooks=Join-Path $lab 'empty-hooks'
        [void][IO.Directory]::CreateDirectory($emptyHooks)
        $gitOptions=@('-C',$sampleRepo,'-c',"core.hooksPath=$emptyHooks",'-c','core.fsmonitor=false',
            '-c','core.autocrlf=false','-c',"core.attributesFile=$($isolated.GIT_CONFIG_GLOBAL)")
        try {
            foreach ($key in $isolated.Keys) {
                $saved[$key]=[Environment]::GetEnvironmentVariable($key)
                [Environment]::SetEnvironmentVariable($key,$isolated[$key])
            }
            & $git.Source @gitOptions init -q --template=
            if ($LASTEXITCODE) { throw 'fixture git init failed' }
            $top=& $git.Source @gitOptions rev-parse --show-toplevel
            if ($LASTEXITCODE -or [IO.Path]::GetFullPath($top) -ne $sampleRepo) { throw 'unexpected Git worktree' }
            $probe=Invoke-Sample probe $sampleRepo
            Assert-Sample 'ignored is not recoverable' ($probe.targets[0].gitRecovery.status -eq 'unrecoverable')
            $sub=Join-Path $sampleRepo 'sub'
            $probe=Invoke-Sample probe $sub
            Assert-Sample 'parent git and untracked' ($probe.targets[0].gitRecovery.items[0].reason -eq 'untracked-or-ignored')
            Add-SampleFile 'git-fixture\sub\.agent\local.md' ("untracked"+[char]10)
            & $git.Source @gitOptions add -- sub/.agent/local.md
            if ($LASTEXITCODE) { throw 'fixture staging failed' }
            $probe=Invoke-Sample probe $sub
            Assert-Sample 'staged without HEAD is not recoverable' ($probe.targets[0].gitRecovery.items[0].status -ne 'recoverable')
            & $git.Source @gitOptions -c user.name=Fixture -c user.email=fixture@example.invalid commit -q --no-gpg-sign -m 'fixture HEAD'
            if ($LASTEXITCODE) { throw 'fixture HEAD failed' }
            $probe=Invoke-Sample probe $sub
            $item=$probe.targets[0].gitRecovery.items[0]
            Assert-Sample 'clean HEAD' ($probe.exitCode -eq 0 -and $item.status -eq 'recoverable' -and $item.reason -eq 'head-index-raw-match')
            # 仅暂移合成仓库刚提交的松散对象，保留 HEAD、索引和工作区原样。
            $oid=& $git.Source @gitOptions rev-parse HEAD:sub/.agent/local.md
            if ($LASTEXITCODE -or $oid -notmatch '\A(?:[0-9a-f]{40}|[0-9a-f]{64})\z') { throw 'invalid fixture blob' }
            $blob=Join-Path $sampleRepo ('.git\objects\'+$oid.Substring(0,2)+'\'+$oid.Substring(2))
            $savedBlob=Join-Path $lab 'fixture-blob'
            [IO.File]::Move($blob,$savedBlob)
            try {
                $probe=Invoke-Sample probe $sub
                $item=$probe.targets[0].gitRecovery.items[0]
                Assert-Sample 'missing local blob' ($probe.exitCode -eq 2 -and $item.status -eq 'unknown' -and $item.reason -eq 'local-blob-unavailable')
            } finally { [IO.File]::Move($savedBlob,$blob) }
            Add-SampleFile 'git-fixture\sub\.agent\local.md' ("untracked"+[char]13+[char]10)
            $probe=Invoke-Sample probe $sub
            Assert-Sample 'different raw newlines' ($probe.targets[0].gitRecovery.items[0].status -eq 'unknown' -and $probe.exitCode -eq 2)
            Add-SampleFile 'git-fixture\sub\.agent\local.md' 'modified'
            $probe=Invoke-Sample probe $sub
            Assert-Sample 'unstaged content' ($probe.exitCode -eq 2 -and $probe.targets[0].gitRecovery.items[0].reason -eq 'local-change-or-byte-conversion')
            & $git.Source @gitOptions add -- sub/.agent/local.md
            if ($LASTEXITCODE) { throw 'fixture second staging failed' }
            $probe=Invoke-Sample probe $sub
            Assert-Sample 'staged content' ($probe.targets[0].gitRecovery.items[0].reason -eq 'staged-changes')
        } finally {
            foreach ($key in $saved.Keys) { [Environment]::SetEnvironmentVariable($key,$saved[$key]) }
        }
    } else {
        Skip-Samples $gitSkipReason @('ignored is not recoverable','parent git and untracked',
            'staged without HEAD is not recoverable','clean HEAD','missing local blob','different raw newlines','unstaged content','staged content')
    }
} catch {
    Write-Host "ABORT line=$($_.InvocationInfo.ScriptLineNumber) passed=$passed failed=$($failures.Count) skipped=$skipped remaining=not-run"
    throw
} finally {
    foreach ($link in $createdLinks) {
        $item=Get-Item -LiteralPath $link -Force
        if ($item.LinkType -ne 'Junction' -or [IO.Path]::GetDirectoryName($link) -ne [IO.Path]::Combine($lab,'host') -or
            $item.Name -notin 'demo','retired') { throw 'unexpected cleanup junction' }
        [IO.Directory]::Delete($link,$false)
    }
    Remove-SampleTree $lab
}
Write-Host "passed=$passed failed=$($failures.Count) skipped=$skipped"
if ($failures.Count -or !$passed) { exit 1 }
if ($skipped) { exit 2 }
exit 0
