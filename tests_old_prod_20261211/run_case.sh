#!/bin/bash
# ============================================================
# unknown_Compiler/tests/run_case.sh —— 生产侧 .ls 用例驱动
# ============================================================
# 用法：
#   bash tests/run_case.sh                   # 跑本目录所有 c*.ls
#   bash tests/run_case.sh c04_or.ls         # 只跑指定文件
#   LSC=/path/to/unkC bash tests/run_case.sh  # 指定编译器
#
# 用例约定（写在文件注释里）：
#   // 期望退出码：N          → 编译成功且运行退出码为 N
#   // 期望编译失败：关键字  → 编译必须失败，且 stderr 含该关键字
#      （用于语义检查用例，如参数重名 e01_dup_param.ls）
#
# 注意：
#   - 必须在 "unknown_Compiler" 目录下执行（依赖 runtime/*.o 相对路径）
#   - c07_module.ls 依赖同目录 c07_helper.ls
#
# 返回：0 = 全部通过；1 = 有失败
# ============================================================

set -u
cd "$(dirname "$0")/.." || exit 1

SCRIPT_DIR="$(pwd)/tests"
LSC="${LSC:-$(pwd)/unkC}"
TMP="${TMPDIR:-/tmp}/unkC_case"
mkdir -p "$TMP"

if [ ! -x "$LSC" ]; then
    echo "error: 找不到可执行编译器 $LSC"
    exit 1
fi

PASS=0
FAIL=0
FAILED=""

run_one() {
    local f="$1"
    local name
    name=$(basename "$f" .ls)
    local exe="$TMP/$name"

    # 语义检查用例：必须编译失败，且报错里含指定关键字
    local expect_fail
    # 注意：sed 的字符类 [:：] 里混 ASCII 冒号会把 UTF-8 多字节拆坏，只能匹配全角冒号
    expect_fail=$(LC_ALL=en_US.UTF-8 grep -oE '期望编译失败： *.*' "$f" 2>/dev/null | head -1 | sed 's/^期望编译失败： *//')
    if [ -n "${expect_fail:-}" ]; then
        rm -f "$exe"
        if "$LSC" "$f" -o "$exe" > "$TMP/$name.build.log" 2>&1; then
            echo "  FAIL  $name（期望编译失败，实际编译通过了）"
            FAIL=$((FAIL+1)); FAILED="$FAILED $name(未报错)"
        elif grep -q "$expect_fail" "$TMP/$name.build.log"; then
            echo "  PASS  $name（已报错：$expect_fail）"
            PASS=$((PASS+1))
        else
            echo "  FAIL  $name（编译失败了，但报错不含「$expect_fail」）"
            sed -n '1,4p' "$TMP/$name.build.log" | sed 's/^/         /'
            FAIL=$((FAIL+1)); FAILED="$FAILED $name(报错不匹配)"
        fi
        rm -f "$exe"
        return
    fi

    local expect
    expect=$(LC_ALL=en_US.UTF-8 grep -oE '期望退出码[：:] *[0-9]+' "$f" 2>/dev/null | head -1 | grep -oE '[0-9]+')
    if [ -z "$expect" ]; then
        echo "  SKIP  $name（无期望退出码）"
        return
    fi

    rm -f "$exe"
    if ! "$LSC" "$f" -o "$exe" > "$TMP/$name.build.log" 2>&1; then
        echo "  FAIL  $name（编译失败）"
        sed -n '1,6p' "$TMP/$name.build.log" | sed 's/^/         /'
        FAIL=$((FAIL+1)); FAILED="$FAILED $name(编译失败)"
        return
    fi

    "$exe" >/dev/null 2>&1
    local actual=$?
    if [ "$actual" -eq "$expect" ]; then
        echo "  PASS  $name（退出码 $actual）"
        PASS=$((PASS+1))
    else
        echo "  FAIL  $name（期望 $expect，实得 $actual）"
        FAIL=$((FAIL+1)); FAILED="$FAILED $name(期望$expect实得$actual)"
    fi
    rm -f "$exe"
}

echo "=== 生产侧用例（编译器：$LSC）==="

if [ $# -gt 0 ]; then
    for a in "$@"; do
        f="$SCRIPT_DIR/$a"
        [ -f "$f" ] && run_one "$f"
    done
else
    for f in "$SCRIPT_DIR"/c*.ls "$SCRIPT_DIR"/e*.ls; do
        [ -f "$f" ] || continue
        run_one "$f"
    done
fi

echo "---"
echo "通过: $PASS  失败: $FAIL"
[ -n "$FAILED" ] && echo "失败用例:$FAILED"

[ "$FAIL" -eq 0 ] && exit 0 || exit 1
