# run-consistency-gate-tests.ps1
# 可重現測試：.claude/hooks/consistency-gate.ps1
# 用法：pwsh -File docs\tests\run-consistency-gate-tests.ps1
#
# 做法：建立暫存 git repo，直接以 stdin 餵 hook 的 JSON payload（模擬 Claude Code 的
#       PreToolUse 呼叫），檢查結束碼與 stderr 訊息。不會真的 commit，也不會動本 repo。
# 前提：Windows、powershell.exe（Windows PowerShell 5.1）可用、git 在 PATH。
# 結束碼：0 = 全部通過；1 = 有失敗案例。
$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$hook     = Join-Path $repoRoot '.claude\hooks\consistency-gate.ps1'
if (-not (Test-Path -LiteralPath $hook)) { throw "找不到 hook：$hook" }
$psExe = (Get-Command powershell.exe).Source

function Invoke-Hook {
    param([string]$Payload)
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $psExe
    $psi.Arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $hook + '"'
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8

    $p = [System.Diagnostics.Process]::Start($psi)
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Payload)
    $p.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
    $p.StandardInput.BaseStream.Flush()
    $p.StandardInput.Close()
    $out = $p.StandardOutput.ReadToEnd()
    $err = $p.StandardError.ReadToEnd()
    $p.WaitForExit()
    [pscustomobject]@{ ExitCode = $p.ExitCode; StdOut = $out.Trim(); StdErr = $err.Trim() }
}

function New-Payload {
    param([string]$Command, [string]$Cwd)
    @{ tool_input = @{ command = $Command }; cwd = $Cwd } | ConvertTo-Json -Compress
}

function Add-Result {
    param([string]$Name, [int]$ExpectedExit, [object]$Result, [string]$ExpectedText)
    $ok = ($Result.ExitCode -eq $ExpectedExit)
    if ($ok -and $ExpectedText) {
        $ok = (($Result.StdOut + $Result.StdErr) -match [regex]::Escape($ExpectedText))
    }
    [pscustomobject]@{
        Name     = $Name
        Expected = "exit $ExpectedExit" + $(if ($ExpectedText) { " / 含「$ExpectedText」" } else { ' / 無訊息' })
        Actual   = "exit $($Result.ExitCode)"
        Pass     = $ok
        Detail   = $(if ($Result.StdErr) { $Result.StdErr } else { $Result.StdOut })
    }
}

$results = @()
$sandbox = Join-Path $env:TEMP ("consistency-gate-test-" + [guid]::NewGuid().ToString('N'))
$nonRepo = Join-Path $env:TEMP ("consistency-gate-nonrepo-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $sandbox | Out-Null
New-Item -ItemType Directory -Path $nonRepo | Out-Null

try {
    Push-Location $sandbox
    & git init -q | Out-Null
    & git config user.email 'test@example.com'
    & git config user.name  'Test'
    Set-Content -LiteralPath (Join-Path $sandbox 'note.md') -Value 'v1' -Encoding utf8
    & git add note.md

    # T1：沒有標記 → 擋下
    $r = Invoke-Hook (New-Payload 'git commit -m test' $sandbox)
    $results += Add-Result 'T1 沒有標記' 2 $r '還沒跑一致性檢查'

    # T2：寫入目前 staged 內容的 tree 雜湊 → 放行
    $gitDir = (& git rev-parse --git-dir).Trim()
    & git write-tree | Out-File -Encoding ascii (Join-Path $sandbox (Join-Path $gitDir 'consistency-check.sha'))
    $r = Invoke-Hook (New-Payload 'git commit -m test' $sandbox)
    $results += Add-Result 'T2 標記與 staged 相符' 0 $r

    # T9：同一行後面有含 -a 的旗標（例如 Remove-Item -LiteralPath）不應誤擋
    $r = Invoke-Hook (New-Payload 'git commit -F msg.txt; Remove-Item -LiteralPath x' $sandbox)
    $results += Add-Result 'T9 後段 -LiteralPath 不誤擋' 0 $r

    # T3：改內容並重新 stage，標記過期 → 擋下
    Add-Content -LiteralPath (Join-Path $sandbox 'note.md') -Value 'v2'
    & git add note.md
    $r = Invoke-Hook (New-Payload 'git commit -m test' $sandbox)
    $results += Add-Result 'T3 標記與 staged 不符' 2 $r '對不上'

    # T4：commit -am → 擋下（不看標記）
    $r = Invoke-Hook (New-Payload 'git commit -am test' $sandbox)
    $results += Add-Result 'T4 commit -am' 2 $r '不要用 git commit -a'

    # T5：非 git commit 指令 → 放行、無訊息
    $r = Invoke-Hook (New-Payload 'git status' $sandbox)
    $results += Add-Result 'T5 非 commit 指令' 0 $r

    # T6：不在 git repo → fail-open
    $r = Invoke-Hook (New-Payload 'git commit -m test' $nonRepo)
    $results += Add-Result 'T6 非 git repo（fail-open）' 0 $r

    # T7：空 stdin → 放行
    $r = Invoke-Hook ''
    $results += Add-Result 'T7 空 stdin' 0 $r

    # T8：JSON 壞掉 → fail-open，但 stderr 要有提示
    $r = Invoke-Hook '{not json'
    $results += Add-Result 'T8 JSON 解析失敗（fail-open）' 0 $r 'hook 自身出錯'
}
finally {
    Pop-Location
    Remove-Item -LiteralPath $sandbox -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $nonRepo -Recurse -Force -ErrorAction SilentlyContinue
}

$results | Format-Table Name, Expected, Actual, Pass -AutoSize | Out-String -Width 200 | Write-Host
foreach ($x in $results) {
    Write-Host ("[{0}] {1}" -f $(if ($x.Pass) { 'PASS' } else { 'FAIL' }), $x.Name)
    if ($x.Detail) { Write-Host ('    ' + $x.Detail) }
}

$failed = @($results | Where-Object { -not $_.Pass }).Count
Write-Host ""
Write-Host ("結果：{0} 通過、{1} 失敗" -f ($results.Count - $failed), $failed)
if ($failed -gt 0) { exit 1 }
exit 0
