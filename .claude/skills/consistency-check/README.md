# consistency-check 整套：skill＋commit 前 hook（草稿 v3，2026-12-07 柔伊）

給 Claude-Workspace（電競筆電，Windows，`D:\Claude-Workspace`）用。目的：改文件時「改了 A 檔、沒對同主題的 B 檔」的問題，用 skill 規定檢查步驟，再用 hook 擋住沒檢查就 commit。

## 檔案與放置位置

| 本包檔案 | 放到 repo 的位置 |
|---|---|
| `SKILL.md` | `.claude/skills/consistency-check/SKILL.md` |
| `hooks/consistency-gate.ps1` | `.claude/hooks/consistency-gate.ps1` |
| `hooks/consistency-gate.sh` | `.claude/hooks/consistency-gate.sh`（macOS／Git Bash） |
| `settings-hook-snippet.json` | 已更名為 `.claude/settings.local.json`（專案層級、只在這台電腦生效、不 commit；見下） |

### 為什麼 hook 放 `settings.local.json`（2026-12-07 肯尼大決定放專案層級、不放全域）

- **專案層級**：只影響這個 repo，其他專案不受影響。
- **`settings.local.json` 而不是 `settings.json`**：這個 hook 是 PowerShell 寫的，只能在 Windows 跑。`settings.json` 會 commit 進 repo，之後在 Mac 上 clone 時 hook 會執行失敗（不會擋住 commit，但等於沒效果，還可能跳錯誤訊息）。`settings.local.json` 只在這台電腦生效、不進 repo。
- **SKILL.md 照樣 commit 進 repo**：它是純文字步驟，Windows、Mac 都能用。
- 日後移到 Mac：已提供 bash 版 `consistency-gate.sh`；Git Bash 與 macOS 直接測試皆 10/10（macOS 2026-12-08），Claude Code live 尚未實測。兩個平台的 hook 都有之後，再一起搬進 `settings.json`（若要跨平台共用）。
- 確認 `settings.local.json` 沒被 commit：`git check-ignore -v .claude/settings.local.json` 有輸出就代表被忽略；沒輸出的話，在 `.gitignore` 加一行 `.claude/settings.local.json`（照任務單規則 8，加之前先 grep 確認沒有別的規則衝突）。

## 建議順序（一次只動一層，出問題好查）

1. 先照 1207 任務單修完必做項（這時還沒有 hook，照任務單規則 8 手動做同主題檢查）。
2. 放 `SKILL.md`，一個 commit。在 session 打 `/consistency-check` 確認叫得出來。
3. 放 hook：`consistency-gate.ps1` 可以 commit 進 repo（方便日後 Mac 版對照）；`settings.local.json` 不 commit。照下面「測試」走一遍。

**正式套用前，先在 Surface 測試機用臨時練習 repo 測一次**（`git init` 一個新的空 repo，把三個檔放進對應位置），測試全過再套到 Claude-Workspace。

## settings 設定注意（重要）

- **Herdr 的 hook 不會被影響**：照 Herdr 手冊 V11 的截圖紀錄，Herdr 的 `SessionStart` hook 加在**使用者層**的 `settings.json`（跟 model、statusLine 同一個檔）。本 hook 放在**專案層**的 `.claude/settings.local.json`，是不同的檔案；兩層的 hook 會一起生效、不會互相覆蓋。
- 如果專案裡**已經有** `.claude/settings.local.json`：保留原本所有內容，只在 `hooks` 底下新增 `PreToolUse` 這一段；已經有 `PreToolUse` 的話，就在它的陣列裡多加一個物件。沒有這個檔就直接用 `settings.local.json` 的內容建立。
- 建好後用 `Get-Content .claude\settings.local.json -Raw | ConvertFrom-Json` 確認 JSON 沒壞。
- `command` 的路徑：**必須用正斜線**。Claude Code 在 Windows 以 POSIX shell 執行 hook，反斜線會被吃掉（實測 `.claude\hooks\...` 變成 `.claudehooks...`，exit 127、hook 沒執行）。2026-12-07 live 實測可用：`powershell -NoProfile -ExecutionPolicy Bypass -File .claude/hooks/consistency-gate.ps1`（hook 的 cwd 是專案根目錄；`git commit -am` 被正確擋下）。套到 Claude-Workspace 或其他 Windows 專案時沿用這個相對路徑即可；不確定 cwd 時改用絕對路徑，例如 `D:/Claude-Workspace/.claude/hooks/consistency-gate.ps1`。
- `matcher` 寫 `Bash|PowerShell`：Windows 上 Claude Code 可能用 Bash（Git Bash）或 PowerShell 工具下指令，兩個都掛。
- 改完設定後**重開 Claude Code session**，讓新設定生效（不確定會不會即時套用，重開最保險）。

## 運作方式

1. Claude 要執行含 `git commit` 的指令時，hook 先跑。
2. hook 算「目前 staged 內容」的 tree 雜湊（`git write-tree`），跟 `.git/consistency-check.sha` 比對。
3. 對得上 → 放行；沒有標記或對不上 → 結束碼 2 擋下，訊息回給 Claude，叫它先跑 `/consistency-check`。
4. `git commit -a`／`-am`／`--all` 一律擋（會在 commit 當下多 stage 沒檢查過的東西）。
5. 不是 git commit 的指令、不在 git 倉庫裡、腳本自己出錯 → 一律放行（fail-open），不會卡住其他工作。

## 測試（放好 hook 後照做一次）

1. 隨便改一個測試用文件、`git add`，叫 Claude `git commit` → 應該被擋，訊息是「還沒跑一致性檢查」。
2. 叫 Claude 跑 `/consistency-check`，看過紀錄後說可以 → 它寫標記並 commit → 應該成功。
3. 再改一點、`git add`，**不跑檢查**直接叫它 commit → 應該被擋，訊息是「標記和目前 staged 的內容對不上」。
4. 叫它 `git commit -am "test"` → 應該被擋。
5. 跑一個無關指令（例如 `git status`）→ 正常執行，沒有任何訊息。
6. 測試用的 commit 如果不想留，請你自己決定怎麼處理（不要讓 Claude 改已 push 的歷史）。

## 限制（請一定知道）

- **減速帶，不是保險箱**：Claude 可以不檢查就直接寫標記。最後一道關卡還是你看「檢查紀錄＋diff」再說可以。
- **只管 Claude Code**：Codex 不受這個 hook 影響（Codex 有自己的 hooks 機制，要另外設計）。你自己在終端機手動 commit 也不受影響。
- **`.ps1` 必須是「UTF-8 含 BOM」**：Windows PowerShell 5.1 讀沒有 BOM 的檔會用 950 字碼頁，中文亂碼甚至解析失敗。本包的 `.ps1` 已存成含 BOM；複製、編輯時不要讓編輯器拿掉 BOM（VS Code 右下角應顯示「UTF-8 with BOM」）。被擋時中文訊息若是亂碼，先查這點。
- **Windows 用 PowerShell hook；macOS 用 bash hook**：macOS 的 `command` 用 `bash .claude/hooks/consistency-gate.sh`（正斜線），hook 依賴 bash 3.2+、git、perl + JSON::PP（macOS 內建）。bash 版已在 Git Bash 與 macOS 直接測試 10/10（2026-12-08），**Mac 的 Claude Code live hook 尚未實測**；沒掛 hook 時仍要照 SKILL.md 手動寫標記。
- **Windows 上 hook 的直接執行與 Claude Code PreToolUse 整合都已於 2026-12-07 實測**（PowerShell 5.1，9 個案例全過、中文訊息無亂碼，含 1 個誤擋回歸；live hook 改用正斜線路徑（相對 `.claude/hooks/consistency-gate.ps1`）後，`git commit -am` 被正確擋下）。整合第一次失敗的原因是 `command` 用反斜線，被 shell 吃掉（exit 127），不是 hook 邏輯問題；修正方式見上一點。見 `docs/tests/run-consistency-gate-tests.ps1` 與 `docs/2026-12-07-consistency-check-test-report.md`。
- **hook 指令的 shell 相容性（2026-12-07 實測，已由 live 失敗確認）**：`powershell ... -File .claude\hooks\consistency-gate.ps1` 在 PowerShell 與 `cmd /c` 下正常（exit 2、約 1.5 秒）；Claude Code 的 PreToolUse 在 Windows 以 POSIX shell 執行，反斜線會被吃掉（變成 `.claudehooks...`，exit 127），必須用正斜線 `.claude/hooks/...` 或絕對路徑。修正後 live hook 已能正確擋下 `git commit -am`。
- commit 訊息裡如果剛好有單獨的 ` -a ` 這類字樣，可能被誤擋；遇到就改寫訊息。
- 巢狀倉庫（`week1-lab`）有自己的 `.git`，標記要寫在那個倉庫裡；hook 會依 Claude 當下的工作目錄判斷。

## 取消

從 `.claude/settings.local.json` 刪掉 `PreToolUse` 裡這一段，hook 就失效；`.ps1` 檔留著也不會被執行。
