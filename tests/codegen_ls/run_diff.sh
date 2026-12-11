#!/usr/bin/env bash
# ============================================================
# codegen_ls 单文件差分脚本（安全版）
#
# 血泪教训（2026-11-19）：原脚本曾在 /tmp 下批量跑全量，产出的
# codegen_ls_bin 在某条输入上死循环（内存涨到 40GB / CPU 100%），
# 把整台机器卡死 4~5 次。
#
# 因此本脚本强制遵守以下铁律：
#   1. ❌ 禁止在 /tmp 下生成任何文件（一律放 build/codegen_ls/）
#   2. ❌ 禁止全量跑（必须显式指定单个文件，或用 --list 逐个跑）
#   3. ✅ 每个用例都有超时守卫（默认 10 秒）+ 内存上限（默认 2GB），
#      一旦超限立刻 kill，绝不拖垮系统
#   4. ✅ 串行执行，一次只跑一个
#
# 用法：
#   bash tests/codegen_ls/run_diff.sh <file.ls>     # 只测这一个文件
#   bash tests/codegen_ls/run_diff.sh --list        # 逐个测 tests/codegen_ls/cases/*.ls
#
# 环境变量：
#   CODEGEN_TIMEOUT=10   单用例超时秒数
#   CODEGEN_RSS_MB=2048  单用例内存上限（MB）
# ============================================================
set -u

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BIN="${CODEGEN_BIN:-$ROOT/build/codegen_ls/codegen_ls_bin}"
WORK="$ROOT/build/codegen_ls"
TIMEOUT="${CODEGEN_TIMEOUT:-10}"
RSS_MB="${CODEGEN_RSS_MB:-2048}"

mkdir -p "$WORK"

if [ ! -x "$BIN" ]; then
    echo "❌ 找不到 codegen_ls_bin: $BIN"
    echo "   请先执行 make codegen-ls（注意：构建产物已改到 build/ 目录，不再是 /tmp）"
    exit 2
fi

# 单个用例：带超时 + 内存上限
run_one() {
    local src="$1"
    local name; name="$(basename "$src" .ls)"
    local out="$WORK/$name.s"
    local err="$WORK/$name.err"
    local log="$WORK/$name.log"

    local start; start=$(date +%s)
    (
        # macOS 没有 ulimit -v，用 RSS 轮询兜底
        "$BIN" --emit-asm "$src" > "$out" 2> "$err" &
        pid=$!
        for _ in $(seq 1 "$TIMEOUT"); do
            sleep 1
            kill -0 "$pid" 2>/dev/null || break
            rss_kb=$(ps -o rss= -p "$pid" 2>/dev/null | tr -d ' ')
            if [ -n "$rss_kb" ] && [ "$rss_kb" -gt $((RSS_MB * 1024)) ]; then
                echo "  💥 内存超限 ${rss_kb}KB > ${RSS_MB}MB，强杀" >&2
                kill -9 "$pid" 2>/dev/null
                exit 137
            fi
        done
        if kill -0 "$pid" 2>/dev/null; then
            echo "  ⛔ 超时 ${TIMEOUT}s，强杀（rss=${rss_kb:-?}KB）" >&2
            kill -9 "$pid" 2>/dev/null
            exit 124
        fi
        wait "$pid"
    )
    local rc=$?
    local cost=$(( $(date +%s) - start ))
    echo "  ${cost}s rc=$rc  $name"
    # 把 stderr 里真正的报错行挑出来（忽略 ld 警告）
    if [ -s "$err" ]; then
        grep -v "^ld: warning:\|^检查:" "$err" | head -5 | sed 's/^/     │ /'
    fi
    return $rc
}

case "${1:-}" in
    ""|-h|--help)
        sed -n '2,25p' "$0"
        exit 0
        ;;
    --list)
        echo "== 逐个跑 tests/codegen_ls/cases/*.ls（串行、带守卫）=="
        fail=0; pass=0
        for f in "$ROOT"/tests/codegen_ls/cases/*.ls; do
            [ -e "$f" ] || { echo "（cases 目录为空）"; exit 0; }
            if run_one "$f"; then pass=$((pass+1)); else fail=$((fail+1)); fi
        done
        echo "== 完成：pass=$pass fail=$fail =="
        [ "$fail" -eq 0 ]
        ;;
    *)
        run_one "$1"
        ;;
esac
