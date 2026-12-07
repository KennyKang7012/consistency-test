# 一致性檢查機制測試報告

- 日期：2026-12-07
- 測試對象：`.claude/skills/consistency-check/`（SKILL.md、README.md）、`.claude/hooks/consistency-gate.ps1`
- 執行環境：Windows 11 Pro 10.0.26300；父程序 PowerShell 7.7.0；hook 以 Windows PowerShell 5.1（`C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe`）執行；git 2.47.1.windows.1
- 狀態：**hook 邏輯 8/8 通過（PowerShell 5.1，中文訊息無亂碼）；hook 指令在 PowerShell／cmd 可呼叫、Git Bash 需正斜線；Claude Code PreToolUse 整合未載入，待重開 session 重測**

## 結論（先看這段）

1. **hook 腳本本身可用**：PowerShell 5.1 下 8 個案例全數通過，包含擋下、放行、標記過期、`-am`、非 git 指令、非 git repo、空 stdin、JSON 解析失敗；中文錯誤訊息正常顯示。
2. **Claude Code 整合層未生效**：在本 repo 用空 index 下 `git commit -m "live hook probe"`，得到的是 git 自己的錯誤（`nothing added to commit`），不是 hook 訊息。代表這個 session 沒有載入 `.claude/settings.local.json` 的 PreToolUse hook。最可能原因是該檔在本次 session 期間才建立／更名，Claude Code 要重開 session 才會載入（README 第 36 行已寫）。**這是整合未驗證，不是 hook 邏輯失敗。**
3. 本批檔案以**單一初始 commit** 提交，偏離 README「SKILL.md 一個 commit、hook 另一個」的建議順序。理由與影響見 §7。
4. Mac 端不會有這個 hook：`.claude/settings.local.json` 被 `.gitignore` 排除，clone 後不存在。柔伊要確認的是文件與本報告，不是 hook 會不會擋。

## 1. 範圍與前置

| 項目 | 內容 |
|---|---|
| 範圍 | consistency-check skill、commit 前 hook、`.gitignore`、hook 測試腳本、本報告 |
| 不在範圍 | 套用到真實 Claude-Workspace、Mac bash 版 hook、Codex hook |
| 前置 | Windows、`powershell.exe`（5.1）、git 在 PATH、可寫入 `%TEMP%` |
| repo 狀態 | 測試前無任何 commit（branch `master`），本批為初始 commit |

## 2. 檔案

| 檔案 | Bytes（commit 947c8ee 時） | 進 commit | 說明 |
|---|---:|---|---|
| `.claude/skills/consistency-check/SKILL.md` | 5,226 | 是 | commit 前一致性檢查步驟 |
| `.claude/skills/consistency-check/README.md` | 6,642 | 是 | 套用說明、限制、測試步驟 |
| `.claude/hooks/consistency-gate.ps1` | 4,023 | 是 | PreToolUse hook；UTF-8 含 BOM（開頭 `EF BB BF`，已驗證） |
| `.gitignore` | 134 | 是 | 排除 `.claude/settings.local.json`、`.DS_Store` |
| `docs/tests/run-consistency-gate-tests.ps1` | 5,387 | 是 | 可重現測試腳本 |
| `docs/2026-12-07-consistency-check-test-report.md` | 本檔 | 是 | 本報告 |
| `.claude/settings.local.json` | 326 | 否 | hook 設定；JSON 可解析；被 `.gitignore` 排除 |
| `.claude/skills/consistency-check/.DS_Store` | 6,148 | 否 | macOS 產物；被 `.gitignore` 排除 |

## 3. 測試方法

- **standalone 測試**：`docs/tests/run-consistency-gate-tests.ps1` 建立暫存 git repo，把模擬 Claude Code 的 JSON payload（`tool_input.command`、`cwd`）從 stdin 餵給 hook，檢查結束碼與 stderr。**不會真的 commit，也不動本 repo。**
- **live 整合探測**：在本 repo（index 空）執行 `git commit -m "live hook probe"`。若 hook 生效，會先以結束碼 2 擋下並輸出中文訊息；若沒載入，git 會自己回報沒有 staged 內容。兩種結果都不會產生 commit。
- 原始碼位置以 `$PSScriptRoot` 推算，測試可在任何工作目錄執行。

## 4. 測試結果

執行指令：

```powershell
pwsh -File docs\tests\run-consistency-gate-tests.ps1
```

實際輸出（摘要）：

| 案例 | 預期 | 實際 | 結果 |
|---|---|---|---|
| T1 沒有標記 | exit 2／含「還沒跑一致性檢查」 | exit 2 | PASS |
| T2 標記與 staged 相符 | exit 0／無訊息 | exit 0 | PASS |
| T3 標記與 staged 不符 | exit 2／含「對不上」 | exit 2 | PASS |
| T4 `commit -am` | exit 2／含「不要用 git commit -a」 | exit 2 | PASS |
| T5 非 commit 指令（`git status`） | exit 0／無訊息 | exit 0 | PASS |
| T6 非 git repo（fail-open） | exit 0／無訊息 | exit 0 | PASS |
| T7 空 stdin | exit 0／無訊息 | exit 0 | PASS |
| T8 JSON 解析失敗（fail-open） | exit 0／含「hook 自身出錯」 | exit 0 | PASS |

`結果：8 通過、0 失敗`，腳本結束碼 0。

重點訊息原文：

```text
consistency-gate：還沒跑一致性檢查。請先跑 /consistency-check，把檢查紀錄和 diff 給使用者看、使用者同意後，照 skill 步驟 6 寫標記，再 commit。

consistency-gate：檢查標記和目前 staged 的內容對不上（標記 e8f4eb2958d8，目前 f98381cb778c）。檢查之後內容又變了，請重跑 /consistency-check 並重寫標記。

consistency-gate：不要用 git commit -a／-am／--all。請先 git add 要提交的檔案，跑 /consistency-check、寫標記後，再用一般的 git commit。
```

### 4.1 Hook 指令可呼叫性（shell 實測，2026-12-07 追加）

用與 `.claude/settings.local.json` 完全相同的命令字串，從不同 shell 餵入相同 payload（`git commit -am test`，強制走擋下分支；cwd = 本 repo）。結果：

| 執行方式 | 命令形式 | 結果 |
|---|---|---|
| PowerShell 直接 | `powershell ... -File .claude\hooks\consistency-gate.ps1` | exit 2、約 1.5 秒、中文訊息正常 |
| `cmd /c` | 同上（反斜線） | exit 2、約 1.6 秒、中文訊息正常 |
| Git Bash | 同上（反斜線） | **exit 127**：`-File` 收到 `.claudehooksconsistency-gate.ps1`（反斜線被吃掉） |
| Git Bash | `-File .claude/hooks/consistency-gate.ps1`（正斜線） | exit 2、約 4.5 秒、中文訊息正常 |
| Git Bash | 絕對路徑＋正斜線 | exit 2、約 3.3 秒、中文訊息正常 |
| WSL bash | `powershell ...` | exit 127：`powershell: command not found`（WSL PATH 無 Windows 程式，不代表 Claude Code 行為） |

判斷：

- **腳本本身可被呼叫**：PowerShell／cmd／Git Bash（正斜線）都能正確回傳 exit 2 與中文訊息；settings 的 timeout 10 秒足夠。
- **現行設定有 shell 相容性風險**：`command` 用反斜線相對路徑。若 Claude Code 以 POSIX shell 執行 hook，路徑會被吃掉；若用 PowerShell 或 `cmd`，則正常。Claude Code 在 Windows 實際用哪種 shell 尚未確認。
- **待重開 session 驗證的是執行器，不是腳本**：live hook 沒載入時，上述路徑問題不會出現，所以重開後若測試第 1 步仍沒被擋，先改成正斜線或絕對路徑。

### 與 README「測試」章節對照

| README 步驟 | 本次對應 | 結果 |
|---|---|---|
| 1. 沒標記就 commit → 應被擋 | T1 | PASS（standalone）；live 未載入，見 §5 |
| 2. 跑檢查、寫標記後 commit → 應成功 | T2 | PASS（hook 放行）；**未實際產生 commit**，只驗證 hook 決策 |
| 3. 改內容後不重寫標記就 commit → 應被擋 | T3 | PASS |
| 4. `git commit -am` → 應被擋 | T4 | PASS |
| 5. 無關指令 → 正常 | T5 | PASS |
| 6. 清理測試 commit | — | 本次正式 repo 沒有測試 commit，無需清理 |

## 5. Live 整合探測（未通過）

指令與實際輸出：

```text
$ git commit -m "live hook probe"
On branch master

Initial commit

Untracked files:
  (use "git add <file>..." to include in what will be committed)
	.claude/
	.gitignore
	docs/

nothing added to commit but untracked files present (use "git add" to track)
EXIT=1
```

判斷：

- 輸出中沒有任何 `consistency-gate：` 訊息，代表 hook 沒有執行。
- `.claude/settings.local.json` 的 mtime 是 2026-12-07 21:07:39，且是本次 session 期間才建立／更名；Claude Code 在 session 啟動時載入 settings，之後新增的 hook 不會即時生效。
- 已驗證該 JSON 可被 `ConvertFrom-Json` 解析，設定內容語法沒問題。
- **尚未排除**：相對路徑 `.claude\hooks\consistency-gate.ps1` 在 live hook 下的解析。重開 session 後若仍沒被擋，先照 §8 排查。

## 6. 一致性檢查紀錄

```text
一致性檢查：
- 主題：加入 consistency-check skill、commit 前 hook，並依實測修正 README 的「待實測」描述
- 關鍵字：settings-hook-snippet、snippet、settings.local.json、consistency-check.sha、consistency-gate、待實測、三個檔、Claude-Workspace、.DS_Store
- 命中檔案：README.md、SKILL.md、consistency-gate.ps1、.gitignore、docs/tests/run-consistency-gate-tests.ps1、本報告
- 判斷：
  README:11 刻意保留原檔名並註明「已更名」；一致
  README:34 相對路徑「待實測」仍成立（live 未驗證）；一致
  README:61 已依本次實測改寫；一致
  SKILL:8、README:3 的 Claude-Workspace／D:\ 路徑是目標環境描述，非本 repo；刻意不同
  其餘命中為檔案自身說明或本報告引用；一致
- 未搜範圍：無巢狀倉庫；.git 略過；.claude/settings.local.json 被 .gitignore 排除，未納入 grep，已另外驗證 JSON
```

## 7. 與 README 建議順序的偏離

README「建議順序」要求先單獨 commit `SKILL.md`，再 commit hook。本次改為**單一 commit**，理由：

1. 本 repo 是空白的測試 repo（無既有內容），不存在「一次套一層、出問題好查」的風險；分兩段反而讓第一個 commit 的 README 連到第二個 commit 才出現的測試腳本與報告。
2. 整批檔案是同一個交付單位（一致性檢查機制＋驗證證據），符合 SKILL.md「一個 commit 只放一個修補項目」的精神。

若要在真實 Claude-Workspace 套用，仍建議照 README 的兩段式順序。

## 8. 失敗排查順序

| 症狀 | 先查 |
|---|---|
| live hook 沒擋（本次症狀） | 1) 重開 Claude Code session；2) 再跑一次空 index 的 `git commit`；3) 確認 `.claude/settings.local.json` 在專案根目錄且 JSON 可解析；4) 確認 `.claude\hooks\consistency-gate.ps1` 存在；5) 仍無效就把 `command` 改成絕對路徑 |
| 被擋時中文亂碼 | `.ps1` 是否為 UTF-8 含 BOM（VS Code 右下角應顯示 UTF-8 with BOM） |
| 錯誤訊息是 PowerShell「`-File` 參數不存在」 | hook 命令的反斜線被 shell 吃掉；改正斜線或絕對路徑（見 §4.1） |
| 測試腳本找不到 hook | 腳本必須放在 `docs/tests/`（以 `$PSScriptRoot\..\..` 推算 repo 根目錄） |
| 測試腳本無法啟動 | `powershell.exe` 不在 PATH、或 `%TEMP%` 不可寫 |
| 明明跑過檢查仍被擋 | 檢查後又改了或多 stage 了檔案；重跑 `/consistency-check` 並重寫標記 |

## 9. 已知限制

- **整合層未驗證**：hook 從未被 Claude Code 實際載入執行過；目前只證明「stdin＋JSON＋cwd 直接呼叫」可用。
- **只在 Windows 生效**：hook 是 PowerShell；Mac 沒有這個檔案（被 ignore），commit 不會被擋。Mac 仍應照 SKILL.md 步驟 6 手動寫標記。
- **減速帶，不是保險箱**：Claude 可以不檢查就寫標記；最後一道關卡仍是人看 diff。
- **fail-open**：腳本出錯、非 git 指令、非 git repo 一律放行；錯誤只留 stderr。
- **`cd 子資料夾 && git commit`**：hook 以 Claude 原本的 cwd 判斷，可能檢查錯 repo。
- **shell 相容性**：settings 目前用反斜線相對路徑；PowerShell／cmd 可呼叫，Git Bash 會把反斜線吃掉（實測見 §4.1）。若 Claude Code 用 POSIX shell 執行 hook，需改正斜線或絕對路徑。
- **標記不進版控**：`.git/consistency-check.sha` 是本機狀態，clone 後不存在。
- **測試腳本僅 Windows**：依賴 `powershell.exe` 與 `%TEMP%`，不能在 macOS 直接跑。

## 10. 柔伊（Mac）確認清單

1. SKILL.md 的步驟在 macOS／Git Bash 可照做：`git diff`、`git grep --untracked`、`git write-tree > "$(git rev-parse --git-dir)/consistency-check.sha"`。
2. README 對 Mac 的敘述是否正確：沒有 hook、commit 不會被擋、仍要手動寫標記、日後另寫 bash 版 hook。
3. 本次 commit 的檔案內容與訊息格式是否可接受。
4. `.gitignore` 在 Mac 上是否同樣排除 `.DS_Store` 與 `.claude/settings.local.json`（預期是）。
5. 是否需要現在就補 bash 版 hook；若需要，建議另開 commit，不要改寫本次歷史。

## 11. 未驗證／下一步

- [ ] 重開 Claude Code session，重跑 README 測試 1／3／4（live 版）。
- [ ] 確認相對路徑 `command` 在 live hook 下可解析；失敗則改絕對路徑。
- [ ] 在 Mac 上實跑 SKILL.md 步驟 6 的 Bash 寫標記指令。
