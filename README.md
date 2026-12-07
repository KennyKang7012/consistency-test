# consistency-check

commit 前的一致性檢查 skill＋hook：避免「改了 A 檔，同主題的 B 檔沒跟著改」，並擋下沒跑檢查就 commit 的動作。

## 目前狀態

| 項目 | 結果 |
|---|---|
| hook 邏輯（standalone） | **9/9 通過**（Windows PowerShell 5.1，中文訊息無亂碼） |
| bash hook（Git Bash＋macOS 直接測試） | **10/10 通過**（macOS 2026-12-08；Mac 的 Claude Code live hook 尚未實測） |
| Claude Code live PreToolUse | **已驗證**：沒有標記、標記過期、`commit -am` 都被擋；標記相符時放行 |
| 套用平台 | Windows（PowerShell hook）；macOS 用 bash hook（直接測試 10/10；live 尚未實測） |
| Repo | PUBLIC，預設分支 `master` |

## 這是什麼

- **skill**：`.claude/skills/consistency-check/SKILL.md`，規定 commit 前的 6 步檢查（列出改動 → 關鍵字 → 全 repo 搜尋 → 對照 → 紀錄 → 寫標記）。
- **hook**：`.claude/hooks/consistency-gate.ps1`，在 `git commit` 前比對「目前 staged 內容的 tree 雜湊」與 `.git/consistency-check.sha`。沒有標記或對不上就擋下（exit 2）。
- **文件**：測試報告、完整工作過程、可重現測試腳本。

## 檔案結構

```text
.
├─ .claude/
│  ├─ hooks/consistency-gate.ps1
│  ├─ hooks/consistency-gate.sh
│  ├─ skills/consistency-check/
│  │  ├─ SKILL.md
│  │  └─ README.md
│  └─ settings.local.json          # 本機設定，不進版控
├─ docs/
│  ├─ 2026-12-07-consistency-check-test-report.md
│  ├─ 2026-12-07-work-log.md
│  └─ tests/
│     ├─ run-consistency-gate-tests.ps1
│     └─ run-consistency-gate-tests.sh
└─ README.md
```

## 套用到其他 Windows 專案

1. 把 `.claude/hooks/consistency-gate.ps1` 與 `.claude/skills/consistency-check/` 複製到目標 repo。
2. 建立 `.claude/settings.local.json`。**`command` 必須用正斜線**（反斜線會被 Claude Code 的 POSIX shell 吃掉）：

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash|PowerShell",
        "hooks": [
          {
            "type": "command",
            "command": "powershell -NoProfile -ExecutionPolicy Bypass -File .claude/hooks/consistency-gate.ps1",
            "timeout": 10
          }
        ]
      }
    ]
  }
}
```

3. `.gitignore` 加入：

```gitignore
.claude/settings.local.json
.DS_Store
```

4. 重開 Claude Code session（第一次建立 hook 設定後，需重開才會載入）。
5. 照下面「驗證」走一次。每個 repo 的標記在各自的 `.git/consistency-check.sha`，互不影響。

## macOS 使用

Mac 用 bash 版 hook（不需要 PowerShell）。`.claude/settings.local.json`：

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash|PowerShell",
        "hooks": [
          {
            "type": "command",
            "command": "bash .claude/hooks/consistency-gate.sh",
            "timeout": 10
          }
        ]
      }
    ]
  }
}
```

`command` 用正斜線相對路徑。測試：

```bash
bash docs/tests/run-consistency-gate-tests.sh
```

預期 `10 通過、0 失敗`。**Git Bash 與 macOS 直接測試皆 10/10（macOS 為 2026-12-08）**；Mac 的 Claude Code live hook 尚未實測，第一次在 Mac 上使用時，先照下面「驗證」確認沒標記的 commit 會被擋。

## 日常 commit 流程

```powershell
git add <這次要提交的檔案>
# 跑 /consistency-check，把檢查紀錄和 diff 給使用者看
# 使用者確認後，寫標記：
$gd = (git rev-parse --git-dir).Trim()
git write-tree | Out-File -Encoding ascii (Join-Path $gd 'consistency-check.sha')
# 再 commit（不要用 -a／-am／--all）
git commit -F <訊息檔>
```

Mac／Git Bash 寫標記：

```bash
git write-tree > "$(git rev-parse --git-dir)/consistency-check.sha"
```

## 驗證

```powershell
pwsh -File docs\tests\run-consistency-gate-tests.ps1
```

```bash
bash docs/tests/run-consistency-gate-tests.sh
```

預期：PowerShell 版 `9 通過、0 失敗`；bash 版 `10 通過、0 失敗`。案例包含：沒有標記、標記相符、標記過期、`commit -am`、非 commit 指令、非 git repo、空 stdin、JSON 解析失敗、`-LiteralPath` 誤擋回歸，以及 cwd 解析（Git Bash 用 Windows 路徑、macOS 用 POSIX 路徑）。

## 已知限制

- **只在 Windows 生效**：hook 是 PowerShell；Mac clone 後沒有 `settings.local.json`，commit 不會被擋，仍要照 SKILL.md 手動寫標記。
- **`settings.local.json` 不進版控**：換專案或換機器要自己重建；這是刻意的，避免 Mac 執行 PowerShell hook 失敗。
- **減速帶，不是保險箱**：Claude 可以不檢查就直接寫標記；最後一道關卡仍是人看 diff。
- **fail-open**：腳本出錯、非 git 指令、非 git repo 一律放行，錯誤只留 stderr。
- **`cd 子資料夾 && git commit`**：hook 以 Claude 原本的 cwd 判斷，可能檢查錯 repo。
- **commit 訊息誤擋**：訊息若直接寫在指令字串裡且含 `-a` 字樣，可能被誤判；用 `git commit -F <訊息檔>` 避開。
- **Mac live hook 尚未實測**：bash hook 已在 Git Bash 與 macOS 直接測試 10/10（2026-12-08），但沒在 Mac 的 Claude Code session 掛 hook 實測；第一次使用先確認 hook 會擋。
- **`--amend` 不擋**：hook 只比對 staged tree，標記相符時 `git commit --amend` 會放行；「不要 amend 已 push 的 commit」仍靠 SKILL.md 的規範。
- **測試腳本需在 repo 內執行**：以 `$script_dir/../..` 找 hook，單獨複製到別處會出現「找不到 hook」。

## 文件索引

| 文件 | 內容 |
|---|---|
| `.claude/skills/consistency-check/SKILL.md` | 檢查步驟（commit 前必跑） |
| `.claude/skills/consistency-check/README.md` | skill＋hook 的套用說明與限制 |
| `docs/2026-12-07-consistency-check-test-report.md` | 測試方法、9/9（PowerShell）與 10/10（bash）結果、live 失敗與修正、排查順序 |
| `docs/2026-12-07-work-log.md` | 從空白 repo 到上 GitHub 的完整過程（含所有修改前後） |
| `docs/2026-12-08-mac-verification.md` | 柔伊的 macOS 直接測試紀錄（10/10） |
| `docs/2026-12-08-mac-verification-response.md` | Surface 端回覆與 Windows live 範圍更正 |
| `docs/2026-12-08-mac-live-checklist.md` | Mac live hook 驗證清單（給柔伊） |
| `docs/tests/run-consistency-gate-tests.ps1` | 可重現的 9 案例測試（Windows PowerShell） |
| `docs/tests/run-consistency-gate-tests.sh` | 可重現的 10 案例測試（bash／Git Bash） |

## 柔伊（Mac）審查清單

1. `SKILL.md` 的 Bash 指令是否可照做；`git write-tree > "$(git rev-parse --git-dir)/consistency-check.sha"` 已在 Git Bash 與 macOS 實測 MATCH（2026-12-08）。
2. `README.md` 對 Mac 的敘述是否正確：Mac 用 bash hook；clone 後預設沒有 `settings.local.json`，所以 commit 不會被擋，掛上 hook 後才會擋。
3. `.gitignore` 在 Mac 是否同樣排除 `.DS_Store` 與 `.claude/settings.local.json`。
4. bash 版 hook 已在 macOS 直接測試 10/10；剩下 Mac 的 Claude Code live hook 尚未實測，請確認要不要現在掛。
