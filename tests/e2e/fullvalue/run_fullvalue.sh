#!/bin/bash
# tests/e2e/fullvalue/run_fullvalue.sh
#
# 完整返回值回归测试驱动
#
# 背景：优化报告误判「数组下标读写不一致」= 77，实为 333 & 0xFF 的 exit code 截断。
#       本套件专测「>255 的完整返回值」，用 ls_printf 打印完整值比对，
#       绝不依赖 exit code（Unix 退出码只保留低 8 位）。
#
# 用法：
#   bash tests/e2e/fullvalue/run_fullvalue.sh                  # 用 GCC_ls_bin
#   LSC_OVERRIDE=./main_ls_bin3 bash tests/e2e/fullvalue/run_fullvalue.sh
#
# 用例注释格式：
#   // 期望输出：N    —— 程序 stdout 经 trim 后必须完全等于 N
#
# 铁律（编译器测试方法论第一条）：
#   退出码 ≠ 完整返回值。任何 ls_bit64/vreg/AST id 级返回值都不能用 $? 验。

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"
LSC="${LSC_OVERRIDE:-$ROOT_DIR/GCC_ls_bin}"

if [ ! -x "$LSC" ]; then
    echo "error: 找不到 ${LSC}，请先 make"
    exit 1
fi

pass=0
fail=0
skip=0

echo "=== 完整返回值回归测试（ls_printf，非 exit code）==="
echo "using: $LSC"

for ls_file in "$SCRIPT_DIR"/*.ls; do
    [ -e "$ls_file" ] || continue
    base=$(basename "$ls_file" .ls)
    exe="${ls_file%.ls}.out"

    # 读取「期望输出：N」
    expected=$(LC_ALL=en_US.UTF-8 grep -oE '期望输出[：:] *-?[0-9]+' "$ls_file" 2>/dev/null | head -1 | grep -oE '\-?[0-9]+')
    if [ -z "$expected" ]; then
        echo "SKIP  $base (无期望输出)"
        skip=$((skip + 1))
        continue
    fi

    if ! "$LSC" "$ls_file" -o "$exe" > /dev/null 2>&1; then
        echo "FAIL  $base (编译失败)"
        fail=$((fail + 1))
        rm -f "$exe"
        continue
    fi

    # 取 stdout 的完整值（trim 首尾空白），不碰 exit code
    actual=$("$exe" 2>/dev/null | tr -d '\r' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' | head -1)

    if [ "$actual" = "$expected" ]; then
        echo "PASS  $base (完整值 $actual)"
        pass=$((pass + 1))
    else
        echo "FAIL  $base (期望 $expected, 实际 '$actual')"
        fail=$((fail + 1))
    fi

    rm -f "$exe"
done

echo ""
echo "=== 结果 ==="
echo "通过: $pass"
echo "失败: $fail"
echo "跳过: $skip"

[ "$fail" -eq 0 ] && exit 0 || exit 1
