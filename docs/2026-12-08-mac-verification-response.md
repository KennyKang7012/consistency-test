# macOS 驗證紀錄：Surface 端回覆（2026-12-08）

- 對象：`docs/2026-12-08-mac-verification.md`（柔伊）
- 基準 commit：`ade71d0`（🐛 fix: 讓 bash 測試在 macOS 也跑滿 10 案例）
- 回覆者：Surface 端（Windows）

## 結論

1. 接受 macOS 直接測試結果：bash 3.2.57、perl + JSON::PP 可用、無 jq／python3，測試 **10/10、exit 0**。
2. 現況文件已改為「macOS 直接測試 10/10；Mac 的 Claude Code live hook 尚未實測」，兩者分開寫。
3. 2026-12-07 的報告與工作記錄**不改寫原文**，只在檔尾加 2026-12-08 補註。
4. 已補兩條限制：`--amend` 在標記相符時會放行；測試腳本需在本 repo 內執行。
5. **Mac 的 Claude Code live hook 仍是目前唯一未驗證項目。**

## 一處更正：Windows live 的範圍

Zoe 紀錄 §4 提到「Surface 的 live 實測只寫到 `git commit -am` 被擋下」。實際上 2026-12-07 已透過 Claude Code 的 PreToolUse 跑過四種：

| 案例 | 操作 | 結果 |
|---|---|---|
| 1 沒有標記 | 移走 `.git/consistency-check.sha` 後執行 commit | 被擋：「還沒跑一致性檢查」 |
| 2 標記相符 | 寫入正確 marker 後 commit | 放行，實際產生 commit `2400790` |
| 3 標記過期 | stage 文件後用舊 marker | 被擋：「對不上」 |
| 4 `commit -am` | `git commit -am ...` | 被擋：「不要用 git commit -a」 |

所以「沒標記 → 被擋」「標記相符 → 放行並真的 commit」「改了沒重寫 → 被擋」都已在 Windows live 驗證。證據：`docs/2026-12-07-consistency-check-test-report.md` §5.4、`docs/2026-12-07-work-log.md` §3.4。

## 已套用的修改

| 檔案 | 修改 |
|---|---|
| `README.md` | 狀態表、macOS 段、限制（`--amend`、測試腳本位置）、柔伊清單 |
| `.claude/skills/consistency-check/SKILL.md` | 第 6 步平台說明：macOS 直接測試 10/10、live 未測 |
| `.claude/skills/consistency-check/README.md` | 第 19、61 行同步 |
| `docs/2026-12-07-consistency-check-test-report.md` | 檔尾 §12 補註（不改原文） |
| `docs/2026-12-07-work-log.md` | 檔尾 §9 補註（不改原文） |
| `docs/2026-12-08-mac-verification.md` | 柔伊原文，保留不動 |
| `docs/2026-12-08-mac-verification-response.md` | 本回覆 |

## 尚未驗證：Mac 的 Claude Code live hook

Zoe 只做了直接餵 payload 與測試腳本，沒有在 Mac 的 Claude Code session 掛 hook。要完成的話：

1. clone → 建立 `.claude/settings.local.json`，`command` 用 `bash .claude/hooks/consistency-gate.sh`。
2. 重開 session。
3. 沒有 `.git/consistency-check.sha` 時執行 `git commit` → 應被擋（「還沒跑一致性檢查」）。
4. 寫入 marker 後再 commit → 應放行。
5. `git commit -am` → 應被擋。

若通過，建議把 exit code 與 stderr 補在 `docs/2026-12-08-mac-verification.md` 或另開一份紀錄。

## 採用判斷

- `--amend` 放行：接受。hook 是減速帶，只比對 staged tree；「不要 amend 已 push 的 commit」仍由 SKILL.md 規範。
- 訊息含獨立 `-a` 誤擋：接受為已知限制；用 `git commit -F <訊息檔>` 避開。
- `git -c ... commit`、`--all`、`-qam`、換行分段、`gitk commit`：結果符合設計，不改。
- 測試腳本依 repo 結構找 hook：保留，並在 README 限制寫明。
