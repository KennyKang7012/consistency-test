---
name: consistency-check
description: 文件或規則改完、準備 commit 之前，檢查 repo 內同主題的其他檔案有沒有跟著改、有沒有互相矛盾。只要這次改了 .md、.html、.gitignore、CLAUDE.md、AGENTS.md、glossary、指南、筆記、任務單，或使用者說「commit」「提交」「改好了」「檢查一致性」「同主題對照」，commit 前一定要先跑這個 skill。不要因為改動很小就跳過：上一輪的漏改都是小改動。
---

# 一致性檢查（commit 前必跑）

目的：避免「改了 A 檔，同主題的 B 檔沒跟著改」。Claude-Workspace 2026-12-07 第二輪審查的必做 C2、C4、C5 都是這個問題。

## 什麼時候跑

- 每一項修改完成、`git commit` 之前。
- 一個 commit 只放一個修補項目，所以每項各跑一次。
- 只讀；這個 skill 本身不改檔，發現矛盾後由你回到修改步驟處理。

## 步驟

### 1. 列出這次改了什麼

```bash
git diff --stat
git diff
```

用一兩句話寫下這次改動的主題，例如「SSH 連線方向改成先 Windows→Mac」。

### 2. 列出關鍵字（至少 3 個）

從改動裡挑同主題的其他檔可能用的說法，包含：

- 專有名詞與指令（例：`hc run`、`terminal.kill`、`--outlive-parent`）
- 同義寫法與中英文（例：「結束」「kill」「關掉」）
- 方向、數值、路徑、平台（例：「Mac→Windows」「Windows→Mac」「第 3 週」「100.64.0.0/10」）
- 舊寫法（改之前的字串，確認其他地方沒殘留）

### 3. 全 repo 搜尋

```bash
git grep -n -i --untracked -e "關鍵字1" -e "關鍵字2" -e "關鍵字3"
```

- 用 `git grep`：會跳過 .gitignore 排除的東西。加 `--untracked` 是為了把**還沒 `git add` 的新檔**也搜進來（不加的話，剛新增的檔案會被漏掉）。
- 舊寫法要單獨再搜一次，確認沒有殘留。
- 巢狀的獨立倉庫（例如 `week1-lab`）不在外層的 `git grep` 範圍內；如果改動跟它有關，要進去另外搜，或在紀錄裡註明「未搜 week1-lab」。

### 4. 逐一對照命中的檔案

每個命中的「其他檔案」都要打開看上下文，判斷為以下哪一種：

| 判斷 | 處理 |
|---|---|
| 一致 | 不用改 |
| 矛盾 | 回去一起改，改完從步驟 1 重跑 |
| 刻意不同（例如不同平台、不同時間點的紀錄） | 不改，但寫明理由 |
| 不確定 | 標「待確認」，問使用者，不要自己猜 |

特別注意：

- `.claude/CLAUDE.md` 和 `AGENTS.md` 要同步；衝突時以 `.claude/CLAUDE.md` 為準。改了其中一份，另一份一定要對。
- 給 Codex 讀的 AGENTS.md 不要放 Claude 專用的東西（AskUserQuestion、Cowork 的 `/mnt/` 等）。
- 歷史紀錄類（lessons、筆記的日期條目）通常是「刻意不同」，不要改寫歷史，必要時加註。

### 5. 產出檢查紀錄，再 commit

在給使用者看 diff 時一起附上這段（也寫進任務單的「處理狀態」證據欄）：

```text
一致性檢查：
- 主題：<一句話>
- 關鍵字：<kw1>、<kw2>、<kw3>（舊寫法：<old>）
- 命中檔案：<檔A:行>、<檔B:行>…
- 判斷：檔A 一致；檔B 矛盾→已一起改；檔C 刻意不同（理由）；檔D 待確認
- 未搜範圍：<例如 week1-lab，或「無」>
```

使用者看過 diff 和這段紀錄、說可以，才進到步驟 6。push 等使用者另外說。

### 6. 寫檢查標記，然後 commit

Windows 用 `.claude/hooks/consistency-gate.ps1`（PowerShell），macOS 用 `.claude/hooks/consistency-gate.sh`（bash），都設定在 `.claude/settings.local.json`：沒有標記、或標記跟目前 staged 的內容對不上，`git commit` 會被擋下來。`settings.local.json` 不進版控，其他機器預設沒有這個 hook；但**一樣要照本步驟寫標記**，養成同一套流程。macOS 的 bash hook 已在 Git Bash 與 macOS 直接測試 10/10（2026-12-08）；Mac 的 Claude Code live hook 尚未實測。

1. 先 `git add` 這次要 commit 的檔案，用 `git diff --cached --stat` 確認 staged 的就是使用者看過的內容。
2. 寫標記（記錄「目前 staged 內容」的 tree 雜湊）：

   ```bash
   # Bash / Git Bash
   git write-tree > "$(git rev-parse --git-dir)/consistency-check.sha"
   ```

   ```powershell
   # PowerShell
   git write-tree | Out-File -Encoding ascii (Join-Path (git rev-parse --git-dir) 'consistency-check.sha')
   ```

3. `git commit`（不要用 `-a`／`-am`／`--all`，hook 會擋，因為那會在 commit 當下多 stage 沒檢查過的東西）。在要 commit 的倉庫目錄裡直接下 `git commit`，不要寫成 `cd 別的資料夾 && git commit`（hook 只看你原本所在的目錄）。

規則：

- 標記一定要在**檢查做完、使用者同意之後**才寫。沒檢查就寫標記等於作弊，違反本 skill 的目的。
- 寫完標記後又改了或多 stage 了任何東西，標記就會對不上，要回到步驟 1 重跑。
- 標記放在 `.git/` 裡，不會被 commit。巢狀倉庫（例如 `week1-lab`）有自己的 `.git`，要在那個倉庫裡寫。

## 不要做的事

- 不要因為「只改一個字」就跳過。
- 不要只搜這次改到的那個檔。
- 不要用子代理的轉述當定論；查不到官方依據就寫「待驗證」。
- 不要改 git 歷史（不 rebase、不 amend 已 push 的 commit）。
