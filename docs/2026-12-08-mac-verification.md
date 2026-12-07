# macOS 端驗證紀錄（2026-12-08，柔伊）

對象：本 repo `ade71d0`（🐛 fix: 讓 bash 測試在 macOS 也跑滿 10 案例）。
執行者：柔伊（Mac 上的 Claude Code session），由肯尼大轉交 Surface 端的確認請求。
範圍：唯讀審查＋在暫存 repo 直接執行 hook。**沒有**在 Mac 的 Claude Code 裡掛上 hook 做 live 測試。

## 環境

| 項目 | 值 |
|---|---|
| OS | macOS（Apple Silicon） |
| bash | `/bin/bash` GNU bash 3.2.57（macOS 內建） |
| perl | 內建，`perl -MJSON::PP -e 'print "ok\n"'` 輸出 `ok` |
| 不依賴 | jq、python3（hook 本身未用到） |

## 1. Surface 端請求確認的三點

| # | 項目 | 結果 |
|---|---|---|
| 1 | clone 後沒有 `.claude/settings.local.json` | ✅ 確認沒有；`.gitignore` 有 `.claude/settings.local.json` |
| 2 | perl + JSON::PP 可用 | ✅ 輸出 `ok` |
| 3 | `bash docs/tests/run-consistency-gate-tests.sh` | ✅ **10 通過、0 失敗**（T10 走 POSIX 路徑分支），exit 0 |

執行前已讀過 `consistency-gate.sh` 與測試腳本：只在 `mktemp -d` 建的暫存資料夾操作、結束時清掉，沒有網路存取，不會動本 repo。

## 2. 額外邊角案例（直接餵 payload 給 `consistency-gate.sh`）

在暫存 repo 先 `git add` 並寫好標記（標記與 staged 一致），再逐一餵指令。payload 用 JSON 正確跳脫（含換行）。

| 指令 | 結束碼 | 判讀 |
|---|---|---|
| `git -c user.name=x commit -m t` | 0 | ✅ 認得 `-c` 寫法，標記相符放行 |
| `git commit --all -m t` | 2 | ✅ 擋 |
| `git commit -m "fix" -a` | 2 | ✅ `-a` 在後面也擋 |
| `git commit -qam x` | 2 | ✅ 合併短旗標也擋 |
| `git commit -m "add a file"` | 0 | ✅ 訊息裡的單字 `a` 不誤擋 |
| `git commit --amend --no-edit` | 0 | ⚠️ 放行（見下方「發現」第 2 點） |
| 兩行：`git add a.md` 換行 `git commit -am "x"` | 2 | ✅ 換行切段有效 |
| `git status && git commit -m ok` | 0 | ✅ 標記相符放行 |
| `echo "git commit -a"` | 0 | ✅ 不是真的 commit，不擋 |
| `git commit -m "注意 -a 參數"` | 2 | ⚠️ 誤擋（已知限制） |
| `gitk commit` | 0 | ✅ 不誤認 |
| `git log --grep commit` | 0 | ✅ 不誤認 |

## 3. 發現

1. **Windows hook 路徑要用正斜線**（Surface 端實測發現，本紀錄確認並採納）：柔伊原本給的 `settings-hook-snippet.json` 寫 `.claude\\hooks\\consistency-gate.ps1`。Claude Code 在 Windows 以 POSIX shell 執行 hook，反斜線被吃掉，exit 127、hook 沒執行。柔伊端的套件已改為 `.claude/hooks/consistency-gate.ps1`。
2. **`--amend` 在標記相符時會放行**：hook 只比對 staged tree，不看是否 amend。「不要 amend 已 push 的 commit」目前只靠 SKILL.md 的「不要做的事」約束。判斷：可接受，不建議為此加規則（減速帶定位）。
3. **commit 訊息含獨立的 `-a` 會誤擋**：與 README 已寫的已知限制一致；避法是用 `-F <訊息檔>` 或改寫訊息。
4. **測試腳本依 repo 結構找 hook**（`$script_dir/../..`）：只能在本 repo 內執行；拷貝到別處單獨跑會出現「找不到 hook」。

## 4. 尚未驗證

- **Mac 上的 live hook**：沒有在 Mac 的 Claude Code session 掛 `.claude/settings.local.json`（`bash .claude/hooks/consistency-gate.sh`）實測。要做時：clone → 建 settings.local.json → 開新 session → 照 README「測試」6 步。
- **Windows 上 live 的完整流程**：Surface 的 live 實測紀錄只寫到「`git commit -am` 被擋下」。「沒標記被擋 → 跑 skill 寫標記後放行 → 改了沒重跑又被擋」只在直接餵 payload 的測試驗過。正式套到其他專案時，建議 6 步完整 live 跑一遍。

## 5. 建議修改（給 Surface 端，是否採用由肯尼大決定）

`git grep -n "尚未實跑"` 在 `ade71d0` 命中 15 處，依本紀錄分兩類處理（套用本 repo 的 consistency-check：改一處、同主題全對）：

**現況說明類：建議更新**為「macOS 直接測試 10/10（2026-12-08），Claude Code live 尚未實測」或同義寫法：

- `.claude/skills/consistency-check/SKILL.md:80`
- `.claude/skills/consistency-check/README.md:19`、`:61`
- `README.md:10`、`:12`、`:104`、`:144`
- `README.md:159`：本紀錄的測試腳本 T2 已在 macOS 以 `git write-tree > "$(git rev-parse --git-dir)/consistency-check.sha"` 寫標記並比對相符，可改為「Git Bash 與 macOS 皆實測 MATCH」

**歷史紀錄類（日期檔）：不改寫原文**，必要時在檔尾加一條「2026-12-08 補註：macOS 直接測試 10/10，見 `docs/2026-12-08-mac-verification.md`」：

- `docs/2026-12-07-consistency-check-test-report.md`（6、14、179、224、235 行）
- `docs/2026-12-07-work-log.md`（207、215、299、304 行）

另外建議在 README「限制」補一句 `--amend` 的說明（見「發現」第 2 點），讓讀者知道 hook 不擋 amend。

本檔建議放 `docs/2026-12-08-mac-verification.md`。

## 6. 附註：柔伊端套件同步

柔伊端的套件（交給 Claude-Workspace 用的那包）已於 2026-12-08 同步為本 repo `ade71d0` 的 SKILL.md、README.md、consistency-gate.ps1、consistency-gate.sh，並另附兩份 snippet：

- Windows：`powershell -NoProfile -ExecutionPolicy Bypass -File .claude/hooks/consistency-gate.ps1`（matcher `Bash|PowerShell`）
- macOS：`bash .claude/hooks/consistency-gate.sh`（matcher `Bash`）
