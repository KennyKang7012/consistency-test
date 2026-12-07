#!/usr/bin/env bash
# consistency-gate.sh
# Claude Code PreToolUse hook（macOS / Git Bash）：git commit 前檢查 /consistency-check 是否跑過。
# 與 consistency-gate.ps1 行為一致，供 Mac 使用。
#
# 判斷方式：比對 .git/consistency-check.sha（skill 步驟 6 寫入的 `git write-tree` 結果）
#          和「現在 staged 內容」的 tree 雜湊。對得上才放行。
# 結束碼：0 = 放行；2 = 擋下（stderr 的內容會回給 Claude）。
# 設計成 fail-open：腳本本身出錯、或不是 git 指令、或不在 git 倉庫時一律放行。
# 這是減速帶，不是保險箱：Claude 可以不檢查就寫標記。最後一道關卡仍是使用者看 diff。
#
# 依賴：bash 3.2+、git、perl + JSON::PP（macOS 內建 Perl 5.30+ 與 Git Bash 都有）。
# 不依賴 jq、python3。
#
# 已知限制：
# - `cd 子資料夾 && git commit` 這種寫法，hook 看的是 payload 的 cwd，不是 cd 之後的位置。
# - commit 訊息若直接寫在指令字串裡且含 `-a` 字樣，可能被誤擋；用 `-F <訊息檔>` 避開。

# 讀 stdin（Claude Code 傳入的 JSON payload）
raw=$(cat 2>/dev/null)
[ -n "$raw" ] || exit 0

if ! command -v perl >/dev/null 2>&1; then
    printf '%s\n' 'consistency-gate：找不到 perl，這次沒有檢查' >&2
    exit 0
fi

# 解析 JSON。用 NUL 分隔，避免命令含換行時被截斷。
# 解析失敗時 perl 以 3 結束、不輸出，read 會失敗。
cmd=''
cwd=''
if ! { IFS= read -r -d '' cmd; IFS= read -r -d '' cwd; } < <(
    printf '%s' "$raw" | perl -MJSON::PP -e '
        local $/;
        my $raw = <STDIN>;
        my $d = eval { decode_json($raw) };
        exit 3 if $@ || ref($d) ne "HASH";
        my $ti = $d->{tool_input};
        my $c = (ref($ti) eq "HASH" && defined $ti->{command}) ? $ti->{command} : "";
        my $w = defined $d->{cwd} ? $d->{cwd} : "";
        print $c, "\0", $w, "\0";
    ' 2>/dev/null
); then
    printf '%s\n' 'consistency-gate：payload 解析失敗，這次沒有檢查' >&2
    exit 0
fi

[ -n "$cmd" ] || exit 0

# 只管 git commit（含 git -c x=y commit 這類寫法）；其他指令直接放行
commit_re='(^|[[:space:];&|(])git([[:space:]]+-c[[:space:]]+[^[:space:]]+)*[[:space:]]+commit([[:space:]]|$)'
if ! printf '%s' "$cmd" | grep -Eq "$commit_re"; then
    exit 0
fi

# 只取包含 git commit 的那一段（以 ; && || | 換行切開），
# 避免同一行後面的 Remove-Item -LiteralPath 被誤判成 -a。
split_cmd=${cmd//&&/$'\n'}
split_cmd=${split_cmd//||/$'\n'}
split_cmd=${split_cmd//|/$'\n'}
split_cmd=${split_cmd//;/$'\n'}

commit_seg=''
while IFS= read -r seg; do
    if printf '%s' "$seg" | grep -Eq "$commit_re"; then
        commit_seg=$seg
        break
    fi
done <<< "$split_cmd"

[ -n "$commit_seg" ] || exit 0

# 不准用 commit -a / -am / --all：會在 commit 當下 stage 沒檢查過的檔案
after=${commit_seg#*commit}
if printf '%s' "$after" | grep -Eq '(^|[[:space:]])--all([[:space:]]|$)' ||
   printf '%s' "$after" | grep -Eq '(^|[[:space:]])-[A-Za-z]*a[A-Za-z]*([[:space:]]|$)'; then
    printf '%s\n' 'consistency-gate：不要用 git commit -a／-am／--all。請先 git add 要提交的檔案，跑 /consistency-check、寫標記後，再用一般的 git commit。' >&2
    exit 2
fi

# 切到 payload 的 cwd（Git Bash / MSYS 的 Windows 路徑轉成正斜線）
case "$OSTYPE" in
    msys*|cygwin*) cwd=${cwd//\\//} ;;
esac
if [ -n "$cwd" ]; then
    if ! cd "$cwd" 2>/dev/null; then
        printf '%s\n' "consistency-gate：無法切換到 payload 的 cwd（$cwd），這次沒有檢查" >&2
        exit 0
    fi
fi

gitdir=$(git rev-parse --git-dir 2>/dev/null) || exit 0
[ -n "$gitdir" ] || exit 0

tree=$(git write-tree 2>/dev/null) || exit 0
[ -n "$tree" ] || exit 0

marker="$gitdir/consistency-check.sha"
if [ ! -f "$marker" ]; then
    printf '%s\n' 'consistency-gate：還沒跑一致性檢查。請先跑 /consistency-check，把檢查紀錄和 diff 給使用者看、使用者同意後，照 skill 步驟 6 寫標記，再 commit。' >&2
    exit 2
fi

saved=$(tr -d '[:space:]' < "$marker" 2>/dev/null) || exit 0
if [ "$saved" != "$tree" ]; then
    printf '%s\n' "consistency-gate：檢查標記和目前 staged 的內容對不上（標記 ${saved:0:12}，目前 ${tree:0:12}）。檢查之後內容又變了，請重跑 /consistency-check 並重寫標記。" >&2
    exit 2
fi

exit 0
