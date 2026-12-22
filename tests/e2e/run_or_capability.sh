#!/bin/bash
# tests/e2e/run_or_capability.sh
#
# 连山 —— `or` 判断表达式能力系统性验证
#
# 目的：证明 `or (...)` 括号内的判断表达式与 C 语言 `if (...)` 等价。
#       覆盖：六种比较、真值、&&、||、!、()、优先级、函数调用、
#             短路求值、位运算、算术、嵌套块、常量折叠。
#
# 用法：
#   bash tests/e2e/run_or_capability.sh
#
# 每个用例只输出 0 或 1（规避 unix exit code 只保留低 8 位的陷阱）。

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
SRC_DIR="$SCRIPT_DIR/or_capability"
TMP_DIR="${TMPDIR:-/tmp}/ls_or_cap.$$"
mkdir -p "$TMP_DIR"

LSC="${LSC_OVERRIDE:-$ROOT_DIR/GCC_ls_bin}"
if [ ! -x "$LSC" ]; then
    echo "error: 找不到 $LSC，请先 make"
    exit 1
fi

PASS=0
FAIL=0
FAILED=""

for f in "$SRC_DIR"/*.ls; do
    [ -e "$f" ] || continue
    name="$(basename "$f" .ls)"

    # 期望值：读文件里的 "预期输出：N"
    want=$(grep -m1 '预期输出：' "$f" | sed 's/.*预期输出：//' | tr -d ' ')

    bin="$TMP_DIR/$name"
    # 过滤链接器与命名规范的 warning（只把真错误当失败）
    cerr=$("$LSC" -o "$bin" "$f" 2>&1 | grep -v "ld: warning" | grep -v ": warning: ")
    if [ -n "$cerr" ]; then
        echo "FAIL $name  [编译失败] $cerr"
        FAIL=$((FAIL + 1)); FAILED="$FAILED $name"
        continue
    fi

    got=$("$bin" 2>/dev/null | tr -d ' \n')
    if [ "$got" = "$want" ]; then
        PASS=$((PASS + 1))
    else
        echo "FAIL $name  期望[$want] 实得[$got]"
        FAIL=$((FAIL + 1)); FAILED="$FAILED $name"
    fi
done

rm -rf "$TMP_DIR"

echo ""
echo "===== or 判断表达式能力验证 ====="
echo "通过: $PASS  失败: $FAIL"
if [ -n "$FAILED" ]; then
    echo "失败用例:$FAILED"
    exit 1
fi
exit 0
