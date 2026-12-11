#!/bin/bash
# tests/util_pure/run_util_pure.sh
# util_pure 三函数（match_kw/str_eq/str_prefix）边界回归
# 背景：A-6 第一刀把三函数抽到 util_pure.ls，这里固化其边界行为，防抽取回归。
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
LSC="${LSC_OVERRIDE:-$ROOT_DIR/GCC_ls_bin}"
# 期望 9 值：str_eq(1,0,0) str_prefix(1,0,0,1) match_kw(1,0)
EXPECTED="1
0
0
1
0
0
1
0
0"
exe="/tmp/util_pure_boundary.out"
if ! "$LSC" "$SCRIPT_DIR/l3_fn_boundary.ls" -o "$exe" >/dev/null 2>&1; then
    echo "FAIL 编译失败"; exit 1
fi
actual=$("$exe" 2>/dev/null | tr -d '\r')
if [ "$actual" = "$EXPECTED" ]; then
    echo "PASS util_pure 边界 9 值全对"; rm -f "$exe"; exit 0
else
    echo "FAIL util_pure 边界不符"; echo "期望:"; echo "$EXPECTED"; echo "实际:"; echo "$actual"; rm -f "$exe"; exit 1
fi
