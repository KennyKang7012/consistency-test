# macOS live hook 驗證清單（2026-12-08）

- 對象：柔伊（Mac）
- 目的：驗證 Mac 的 Claude Code PreToolUse 會實際執行 `.claude/hooks/consistency-gate.sh`。這是目前唯一未驗證的項目。
- 已經確認過（不用重做）：macOS 直接餵 payload 10/10、perl + JSON::PP 可用、`git write-tree` 寫標記 MATCH。

## 前置

1. 在 **Mac 的 Claude Code session** 裡操作，不要用一般終端機；hook 只攔 Claude 的 Bash 工具。
2. clone 後 `cd` 進 repo。
3. 確認依賴：

```bash
perl -MJSON::PP -e 'print "ok\n"'
```

預期輸出 `ok`。

## 1. 建立設定（不進版控）

路徑：`.claude/settings.local.json`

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

建好後**重開 Claude Code session**。不要複製 Windows 的 `powershell` 版本。

## 2. 負向測試：沒有標記

請 Claude 執行：

```bash
git commit -m "hook probe"
```

預期：被擋，訊息含「還沒跑一致性檢查」。
若出現 git 自己的「nothing to commit」，代表 hook 沒載入。

## 3. 負向測試：`-am`

請 Claude 執行：

```bash
git commit -am "hook probe"
```

預期：被擋，訊息含「不要用 git commit -a／-am／--all」。

## 4. 正向測試（可選，會產生一個本地 commit）

```bash
git write-tree > "$(git rev-parse --git-dir)/consistency-check.sha"
```

請 Claude 執行：

```bash
git commit --allow-empty -m "gate allow probe"
```

預期：放行、commit 成功。

清理（只在本地 clone）：

```bash
git reset --hard HEAD~1
```

`git reset --hard` 會丟掉該 clone 的未提交變更；執行前先確認。

## 5. 回報

- 貼回每次的完整訊息與 exit code。
- 若失敗，附上 `PreToolUse` 的錯誤與以下檢查結果：
  - `settings.local.json` 可用 `ConvertFrom-Json` 等價方式解析（Mac 可用 `python3 -m json.tool` 或 `jq`）。
  - `command` 是 `bash .claude/hooks/consistency-gate.sh`（正斜線）。
  - session 已重開。
  - `.claude/hooks/consistency-gate.sh` 存在。

## 已知注意事項

- `settings.local.json` 被 `.gitignore` 排除，建立後 `git status` 不應出現它。
- 步驟 4 的 `git reset --hard` 只動本地 clone，不會影響已 push 的 `master`。
- 若步驟 2 完全沒被擋，先查 session 是否重開、command 是否用正斜線；這是 Windows 端實際踩過的兩個點。
