#!/usr/bin/env bash
# run-consistency-gate-tests.sh
# 可重現測試：.claude/hooks/consistency-gate.sh
# 用法：bash docs/tests/run-consistency-gate-tests.sh
#
# 做法：建立暫存 git repo，直接以 stdin 餵 hook 的 JSON payload（模擬 Claude Code 的
#       PreToolUse 呼叫），檢查結束碼與 stderr 訊息。不會真的 commit，也不會動本 repo。
# 前提：bash 3.2+、git、perl + JSON::PP。
# 結束碼：0 = 全部通過；1 = 有失敗案例。
set -u

script_dir=$(cd "$(dirname "$0")" && pwd)
repo_root=$(cd "$script_dir/../.." && pwd)
hook="$repo_root/.claude/hooks/consistency-gate.sh"
if [ ! -f "$hook" ]; then
    echo "找不到 hook：$hook" >&2
    exit 1
fi

sandbox=$(mktemp -d "${TMPDIR:-/tmp}/consistency-gate-test.XXXXXX" 2>/dev/null) || { echo "mktemp 失敗" >&2; exit 1; }
nonrepo=$(mktemp -d "${TMPDIR:-/tmp}/consistency-gate-nonrepo.XXXXXX" 2>/dev/null) || { echo "mktemp 失敗" >&2; rm -rf "$sandbox"; exit 1; }
cleanup() { rm -rf "$sandbox" "$nonrepo"; }
trap cleanup EXIT INT TERM

(
    cd "$sandbox" || exit 1
    git init -q
    git config user.email 'test@example.com'
    git config user.name 'Test'
    printf 'v1\n' > note.md
    git add note.md
) || { echo "建立暫存 repo 失敗" >&2; exit 1; }

payload() {
    printf '{"tool_input":{"command":"%s"},"cwd":"%s"}' "$1" "$2"
}

pass=0
fail=0
results=''

check() {
    # $1 名稱、$2 預期結束碼、$3 預期訊息片段、$4 實際結束碼、$5 輸出
    name=$1
    expected=$2
    want=$3
    actual=$4
    out=$5
    ok=1
    [ "$actual" -eq "$expected" ] || ok=0
    if [ -n "$want" ]; then
        case "$out" in
            *"$want"*) ;;
            *) ok=0 ;;
        esac
    fi
    if [ "$ok" -eq 1 ]; then
        pass=$((pass + 1))
        results="${results}[PASS] ${name}"$'\n'
    else
        fail=$((fail + 1))
        results="${results}[FAIL] ${name}（預期 exit ${expected}，實際 ${actual}）"$'\n'
        [ -n "$out" ] && results="${results}    ${out}"$'\n'
    fi
}

run_payload() {
    # $1 名稱、$2 預期結束碼、$3 預期訊息、$4 payload
    out=$(printf '%s' "$4" | bash "$hook" 2>&1 >/dev/null)
    status=$?
    check "$1" "$2" "$3" "$status" "$out"
}

run_raw() {
    # $1 名稱、$2 預期結束碼、$3 預期訊息、$4 原始 stdin
    out=$(printf '%s' "$4" | bash "$hook" 2>&1 >/dev/null)
    status=$?
    check "$1" "$2" "$3" "$status" "$out"
}

run_payload 'T1 沒有標記' 2 '還沒跑一致性檢查' "$(payload 'git commit -m test' "$sandbox")"

(
    cd "$sandbox" || exit 1
    git write-tree > "$(git rev-parse --git-dir)/consistency-check.sha"
) || { echo "寫標記失敗" >&2; exit 1; }

run_payload 'T2 標記與 staged 相符' 0 '' "$(payload 'git commit -m test' "$sandbox")"
run_payload 'T9 後段 -LiteralPath 不誤擋' 0 '' "$(payload 'git commit -F msg.txt; Remove-Item -LiteralPath x' "$sandbox")"

# T10：cwd 解析。Git Bash 的 payload cwd 是 Windows 路徑（C:\...），
#      macOS／Linux 用 POSIX 路徑；確保 hook 都能 cd 到正確位置。
if command -v cygpath >/dev/null 2>&1; then
    t10_cwd=$(cygpath -w "$sandbox" 2>/dev/null)
    t10_cwd_json=${t10_cwd//\\/\\\\}
    t10_label='T10 cwd 解析（Windows 路徑）'
else
    t10_cwd_json=$sandbox
    t10_label='T10 cwd 解析（POSIX 路徑）'
fi
run_payload "$t10_label" 0 '' "$(payload 'git commit -m test' "$t10_cwd_json")"

(
    cd "$sandbox" || exit 1
    printf 'v2\n' >> note.md
    git add note.md
) || { echo "修改測試檔失敗" >&2; exit 1; }

run_payload 'T3 標記與 staged 不符' 2 '對不上' "$(payload 'git commit -m test' "$sandbox")"
run_payload 'T4 commit -am' 2 '不要用 git commit -a' "$(payload 'git commit -am test' "$sandbox")"
run_payload 'T5 非 commit 指令' 0 '' "$(payload 'git status' "$sandbox")"
run_payload 'T6 非 git repo（fail-open）' 0 '' "$(payload 'git commit -m test' "$nonrepo")"

run_raw 'T7 空 stdin' 0 '' ''
run_raw 'T8 JSON 解析失敗（fail-open）' 0 '解析失敗' '{not json'

printf '%s' "$results"
echo ''
echo "結果：${pass} 通過、${fail} 失敗"
[ "$fail" -eq 0 ] || exit 1
exit 0
