# 一致性檢查機制測試報告

- 日期：2026-12-07
- 測試對象：`.claude/skills/consistency-check/`（SKILL.md、README.md）、`.claude/hooks/consistency-gate.ps1`
- 執行環境：Windows 11 Pro 10.0.26300；父程序 PowerShell 7.7.0；hook 以 Windows PowerShell 5.1（`C:\WINDOWS\System32\WindowsPowerShell\v1.0\powershell.exe`）執行；git 2.47.1.windows.1
- 狀態：**hook 邏輯 9/9 通過（PowerShell 5.1，中文訊息無亂碼）；bash 版 10/10（Git Bash，macOS 尚未實跑；2026-12-08 補註：macOS 直接測試 10/10，見 §12）；Claude Code PreToolUse 整合已於修正反斜線問題後實測通過（live 案例 1、3、4）**

## 結論（先看這段）

1. **hook 腳本本身可用**：PowerShell 5.1 下 9 個案例全數通過，包含擋下、放行、標記過期、`-am`、非 git 指令、非 git repo、空 stdin、JSON 解析失敗、`-LiteralPath` 誤擋回歸；中文錯誤訊息正常顯示。
2. **Claude Code 整合層一開始失敗，修正後通過**：重開 session 後 live hook 有執行，但 `command` 用反斜線，被 POSIX shell 吃掉（`.claude\hooks\...` → `.claudehooks...`，exit 127）。改成**正斜線相對路徑** `.claude/hooks/consistency-gate.ps1` 後，live 案例 1（沒有標記）、3（標記過期）、4（`-am`）都正確擋下。根因是設定路徑，不是 hook 邏輯。
3. 本批檔案以**單一初始 commit** 提交，偏離 README「SKILL.md 一個 commit、hook 另一個」的建議順序。理由與影響見 §7。
4. Mac 端不會有這個 hook：`.claude/settings.local.json` 被 `.gitignore` 排除，clone 後不存在。柔伊要確認的是文件與本報告，不是 hook 會不會擋。
5. **bash 版 hook 已提供**：供 macOS 使用，不依賴 jq／python3（用 perl 的 core 模組 JSON::PP）；Git Bash 10/10 通過，**macOS 尚未實跑**。

## 1. 範圍與前置

| 項目 | 內容 |
|---|---|
| 範圍 | consistency-check skill、commit 前 hook、`.gitignore`、hook 測試腳本、本報告 |
| 不在範圍 | 套用到真實 Claude-Workspace、Codex hook；macOS 實跑尚未做 |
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
| T9 後段 `-LiteralPath` 不誤擋 | exit 0／無訊息 | exit 0 | PASS |
| T3 標記與 staged 不符 | exit 2／含「對不上」 | exit 2 | PASS |
| T4 `commit -am` | exit 2／含「不要用 git commit -a」 | exit 2 | PASS |
| T5 非 commit 指令（`git status`） | exit 0／無訊息 | exit 0 | PASS |
| T6 非 git repo（fail-open） | exit 0／無訊息 | exit 0 | PASS |
| T7 空 stdin | exit 0／無訊息 | exit 0 | PASS |
| T8 JSON 解析失敗（fail-open） | exit 0／含「hook 自身出錯」 | exit 0 | PASS |

`結果：9 通過、0 失敗`，腳本結束碼 0。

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
- **live 已確認 shell 行為**：Claude Code 的 PreToolUse 在 Windows 以 POSIX shell 執行，反斜線會被吃掉；`command` 必須用正斜線（相對或絕對）。
- **最終設定**：`.claude/settings.local.json` 用相對路徑 `.claude/hooks/consistency-gate.ps1`，live 實測可解析（hook 的 cwd 是專案根目錄）；換專案不必改路徑。cwd 不確定時再用絕對路徑。

### 與 README「測試」章節對照

| README 步驟 | 本次對應 | 結果 |
|---|---|---|
| 1. 沒標記就 commit → 應被擋 | T1 | PASS（standalone＋live，見 §5.4） |
| 2. 跑檢查、寫標記後 commit → 應成功 | T2 | PASS（hook 放行）；**未實際產生 commit**，只驗證 hook 決策 |
| 3. 改內容後不重寫標記就 commit → 應被擋 | T3 | PASS（standalone＋live） |
| 4. `git commit -am` → 應被擋 | T4 | PASS（standalone＋live） |
| 5. 無關指令 → 正常 | T5 | PASS |
| 6. 清理測試 commit | — | 本次正式 repo 沒有測試 commit，無需清理 |

## 5. Live 整合（第一次失敗，修正後通過）

### 5.1 第一次：hook 未載入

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

當時判斷：hook 尚未載入（`settings.local.json` 在 session 期間才建立／更名）；JSON 語法已驗證正常。

### 5.2 重開 session 後：exit 127

重開後 hook 有執行，transcript 留下：

```text
exitCode: 127
stderr: The argument '.claudehooksconsistency-gate.ps1' to the -File parameter does not exist.
command: powershell -NoProfile -ExecutionPolicy Bypass -File .claude\hooks\consistency-gate.ps1
durationMs: 1001
```

Claude Code 在 Windows 以 POSIX shell 執行 hook，反斜線被吃掉。exit 127 被視為非阻擋錯誤，所以檢查等於沒跑。

### 5.3 修正：正斜線相對路徑

`.claude/settings.local.json` 的 `command` 改為：

```text
powershell -NoProfile -ExecutionPolicy Bypass -File .claude/hooks/consistency-gate.ps1
```

絕對路徑 `C:/Users/Elan/ai-adv/consistency-test/.claude/hooks/consistency-gate.ps1` 也實測可用；最終採相對路徑，換專案不必改。

### 5.4 修正後 live 結果

| 案例 | 操作 | 結果 |
|---|---|---|
| 1 沒有標記 | 移走 `.git/consistency-check.sha`，執行 `git commit -m "no marker probe"` | 被擋：含「還沒跑一致性檢查」 |
| 3 標記過期 | stage 文件後，先寫入舊 tree 雜湊，再執行 commit | 被擋：含「對不上」 |
| 4 `commit -am` | `git commit -am "hook probe"` | 被擋：含「不要用 git commit -a」 |

三次都沒有產生 commit；測試後標記已重寫為正確值。

### 5.5 修正路徑後又抓到一次誤擋（`-LiteralPath`）

第一次要 commit 文件時，hook 擋下並顯示「不要用 git commit -a／-am／--all」，但實際指令是 `git commit -F <訊息檔>`。原因：舊寫法把 `commit` 之後整段指令都拿來比對 `-a`，同一行後面的 `Remove-Item -LiteralPath` 含字母 a，被誤判成 `-a`。

修正：只取包含 `git commit` 的那一段命令（以 `;`、`&&`、`||`、`|`、換行切開），再檢查該段的旗標。新增 T9 回歸測試；修正後 **9/9 通過**。

### 5.6 Bash 版 hook（macOS 用，Git Bash 實測 10/10）

- 檔案：`.claude/hooks/consistency-gate.sh`。
- 依賴：bash 3.2+、git、perl + JSON::PP（macOS 內建 Perl 有）；不依賴 jq／python3。
- 行為與 PowerShell 版一致：同樣的 commit 偵測、只檢查 commit 段、marker 比對、fail-open。
- 測試：`bash docs/tests/run-consistency-gate-tests.sh` → **10/10**（Git Bash 5.2.37；多一個 cwd 解析案例：Git Bash 測 Windows 路徑，macOS 測 POSIX 路徑）。
- **macOS 尚未實跑**；macOS 的 Claude Code 整合也還沒驗證。
- 設定：`command` 用 `bash .claude/hooks/consistency-gate.sh`（正斜線）。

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

> 註：§6 是第一輪（commit 947c8ee 前）的紀錄；其中「README:34 待實測」後來已在 §5 驗證，該句保留歷史原貌。

## 7. 與 README 建議順序的偏離

README「建議順序」要求先單獨 commit `SKILL.md`，再 commit hook。本次改為**單一 commit**，理由：

1. 本 repo 是空白的測試 repo（無既有內容），不存在「一次套一層、出問題好查」的風險；分兩段反而讓第一個 commit 的 README 連到第二個 commit 才出現的測試腳本與報告。
2. 整批檔案是同一個交付單位（一致性檢查機制＋驗證證據），符合 SKILL.md「一個 commit 只放一個修補項目」的精神。

若要在真實 Claude-Workspace 套用，仍建議照 README 的兩段式順序。

## 8. 失敗排查順序

| 症狀 | 先查 |
|---|---|
| live hook 沒擋或出現 exit 127 | 1) 確認 `command` 用**正斜線**（反斜線會被 POSIX shell 吃掉）；2) 確認 `.claude/settings.local.json` 在專案根目錄、JSON 可解析；3) 確認 `.claude/hooks/consistency-gate.ps1` 存在；4) 仍無效再改用絕對路徑 |
| 被擋時中文亂碼 | `.ps1` 是否為 UTF-8 含 BOM（VS Code 右下角應顯示 UTF-8 with BOM） |
| 錯誤訊息是 PowerShell「`-File` 參數不存在」 | hook 命令的反斜線被 shell 吃掉；改正斜線或絕對路徑（見 §4.1） |
| 明明沒用 `-a` 卻被擋 | 確認 hook 已包含「只檢查 git commit 段」的修正；舊版會把同一行後面的 `-LiteralPath` 誤判 |
| 測試腳本找不到 hook | 腳本必須放在 `docs/tests/`（以 `$PSScriptRoot\..\..` 推算 repo 根目錄） |
| 測試腳本無法啟動 | `powershell.exe` 不在 PATH、或 `%TEMP%` 不可寫 |
| 明明跑過檢查仍被擋 | 檢查後又改了或多 stage 了檔案；重跑 `/consistency-check` 並重寫標記 |

## 9. 已知限制

- **整合層已驗證（2026-12-07）**：live 案例 1、3、4 通過；只在「相對路徑＋PowerShell 5.1」組合實測過。
- **Mac 需用 bash hook**：`consistency-gate.sh` 已在 Git Bash 10/10，但 macOS 尚未實跑；沒掛 hook 時 commit 不會被擋，仍要手動寫標記。
- **減速帶，不是保險箱**：Claude 可以不檢查就寫標記；最後一道關卡仍是人看 diff。
- **fail-open**：腳本出錯、非 git 指令、非 git repo 一律放行；錯誤只留 stderr。
- **`cd 子資料夾 && git commit`**：hook 以 Claude 原本的 cwd 判斷，可能檢查錯 repo。
- **shell 相容性**：`command` 必須用正斜線；反斜線會被 Claude Code 的 POSIX shell 吃掉（live 實測 exit 127，見 §4.1／§5）。最終設定用 `.claude/hooks/consistency-gate.ps1`。
- **標記不進版控**：`.git/consistency-check.sha` 是本機狀態，clone 後不存在。
- **測試腳本分平台**：`.ps1` 依賴 `powershell.exe`；`.sh` 依賴 bash/perl，可在 Git Bash／macOS 跑。

## 10. 柔伊（Mac）確認清單

1. SKILL.md 的步驟在 macOS／Git Bash 可照做：`git diff`、`git grep --untracked`、`git write-tree > "$(git rev-parse --git-dir)/consistency-check.sha"`。
2. README 對 Mac 的敘述是否正確：Mac 用 bash hook、macOS 尚未實跑、沒掛 hook 時仍要手動寫標記。
3. 本次 commit 的檔案內容與訊息格式是否可接受。
4. `.gitignore` 在 Mac 上是否同樣排除 `.DS_Store` 與 `.claude/settings.local.json`（預期是）。
5. bash 版 hook 已提供；請在 macOS 實跑 `bash docs/tests/run-consistency-gate-tests.sh`（預期 10/10）與 live PreToolUse。

## 11. 未驗證／下一步

- [x] live 測試 1／3／4（2026-12-07 通過，見 §5.4）。
- [x] 相對路徑 `command` 在 live hook 下可解析（正斜線）。
- [x] Bash 寫標記指令在 Git Bash 實測 MATCH（2026-12-07）。
- [ ] 在 macOS 上實跑同一指令。
- [ ] 在 macOS 實跑 bash hook 10 案例與 live PreToolUse。
- [ ] 套到另一個 Windows 專案時：`settings.local.json` 用正斜線相對路徑，且每個 repo 的 `.git/consistency-check.sha` 各自獨立。

## 12. 2026-12-08 補註（macOS 直接測試）

柔伊在 macOS（Apple Silicon，內建 bash 3.2.57）直接執行 `bash docs/tests/run-consistency-gate-tests.sh`：**10/10、exit 0**（T10 走 POSIX 路徑）；perl + JSON::PP 可用，未使用 jq／python3。她另外測了 12 個邊角案例（`git -c ... commit`、`--all`、`-qam`、換行分段、`gitk commit` 等），結果與 hook 設計一致；`--amend` 在標記相符時會放行，訊息含獨立 `-a` 會誤擋（已知限制）。**Mac 的 Claude Code live hook 仍未實測。**

另更正：Windows 的 live 已涵蓋案例 1、2、3、4（§5.4），不只 `-am`；案例 2 是標記相符後實際 commit `2400790` 成功。

完整紀錄：`docs/2026-12-08-mac-verification.md`；Surface 回覆：`docs/2026-12-08-mac-verification-response.md`。
