# consistency-gate.ps1
# Claude Code PreToolUse hook：git commit 前檢查 /consistency-check 是否跑過。
# 放在 repo 的 .claude/hooks/consistency-gate.ps1。
#
# 判斷方式：比對 .git/consistency-check.sha（skill 步驟 6 寫入的 `git write-tree` 結果）
#          和「現在 staged 內容」的 tree 雜湊。對得上才放行。
# 結束碼：0 = 放行；2 = 擋下（stderr 的內容會回給 Claude）。
# 設計成 fail-open：腳本本身出錯、或不是 git 指令、或不在 git 倉庫時一律放行，
#                   避免把其他 Bash／PowerShell 指令卡死。
# 這是減速帶，不是保險箱：Claude 可以不檢查就寫標記。最後一道關卡仍是使用者看 diff。

# Windows PowerShell 5.1 注意：
# - 本檔存成「UTF-8 含 BOM」：5.1 讀沒有 BOM 的檔案會用系統字碼頁（繁中是 950），中文會亂碼甚至解析失敗。
#   請不要用會去掉 BOM 的編輯器另存；不確定時用 VS Code 右下角確認是「UTF-8 with BOM」。
# - stdin 預設不是 UTF-8，路徑或指令含中文會亂碼，所以先指定 UTF-8。
# - ErrorActionPreference 設 Stop 時，原生指令（git）寫 stderr 會被當成錯誤丟出，
#   所以這裡用 Continue，改用 $LASTEXITCODE 判斷 git 成功與否。
$ErrorActionPreference = 'Continue'

try {
    [Console]::InputEncoding = [System.Text.Encoding]::UTF8
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8   # 讓擋下時的中文訊息不亂碼
    $raw = [Console]::In.ReadToEnd()
    if (-not $raw) { exit 0 }
    $payload = $raw | ConvertFrom-Json -ErrorAction Stop

    $cmd = $null
    if ($payload.tool_input -and $payload.tool_input.command) {
        $cmd = [string]$payload.tool_input.command
    }
    if (-not $cmd) { exit 0 }

    # 只管 git commit（含 git -c x=y commit 這類寫法）；其他指令直接放行
    if ($cmd -notmatch '(^|[\s;&|(])git(\s+-c\s+\S+)*\s+commit\b') { exit 0 }

    # 不准用 commit -a / -am / --all：會在 commit 當下 stage 沒檢查過的檔案
    # 只檢查 git commit 這一段的參數；同一行後面的 Remove-Item -LiteralPath 等不能被誤判成 -a
    $segments = $cmd -split '[\r\n;]|&&|\|\||\|'
    $commitSegment = $null
    foreach ($seg in $segments) {
        if ($seg -match '(^|[\s;&|(])git(\s+-c\s+\S+)*\s+commit\b') { $commitSegment = $seg; break }
    }
    if ($commitSegment) {
        $afterCommit = ($commitSegment -split '\bcommit\b', 2)[1]
        if ($afterCommit -match '(^|\s)--all(\s|$)' -or $afterCommit -match '(^|\s)-[A-Za-z]*a[A-Za-z]*(\s|$)') {
            [Console]::Error.WriteLine('consistency-gate：不要用 git commit -a／-am／--all。請先 git add 要提交的檔案，跑 /consistency-check、寫標記後，再用一般的 git commit。')
            exit 2
        }
    }

    # 在 Claude 目前的工作目錄判斷（巢狀倉庫會用自己的 .git）
    # 已知限制：`cd 子資料夾 && git commit` 這種寫法，hook 看的是 Claude 原本的 cwd，不是 cd 之後的位置
    if ($payload.cwd) { Set-Location -LiteralPath ([string]$payload.cwd) -ErrorAction Stop }

    $gitDir = (& git rev-parse --git-dir 2>$null)
    if ($LASTEXITCODE -ne 0 -or -not $gitDir) { exit 0 }
    $gitDir = ([string]$gitDir).Trim()

    $tree = (& git write-tree 2>$null)
    if ($LASTEXITCODE -ne 0 -or -not $tree) { exit 0 }
    $tree = ([string]$tree).Trim()

    $marker = Join-Path $gitDir 'consistency-check.sha'
    if (-not (Test-Path -LiteralPath $marker)) {
        [Console]::Error.WriteLine('consistency-gate：還沒跑一致性檢查。請先跑 /consistency-check，把檢查紀錄和 diff 給使用者看、使用者同意後，照 skill 步驟 6 寫標記，再 commit。')
        exit 2
    }

    $saved = (Get-Content -LiteralPath $marker -Raw).Trim()
    if ($saved -ne $tree) {
        [Console]::Error.WriteLine("consistency-gate：檢查標記和目前 staged 的內容對不上（標記 $($saved.Substring(0, [Math]::Min(12, $saved.Length)))，目前 $($tree.Substring(0, 12))）。檢查之後內容又變了，請重跑 /consistency-check 並重寫標記。")
        exit 2
    }

    exit 0
}
catch {
    # fail-open：腳本出錯不擋，但留訊息讓使用者知道 hook 沒生效
    [Console]::Error.WriteLine("consistency-gate：hook 自身出錯，這次沒有檢查（$($_.Exception.Message)）")
    exit 0
}
