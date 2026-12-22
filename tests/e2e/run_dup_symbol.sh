#!/usr/bin/env bash
# 「重名问题」复现/固化专项（2026-12-18 新增）
#
# 为什么单独一个脚本：
#   - 本用例要「同时编译两个 .o 再链接」，不是单文件 run_tests.sh 的形态；
#   - 还要用 --module-dir 找夹具；
#   - 而且它是「复现/固化」而非「修复」（见 docs/立项_重名问题_架构级设计_2026-12-18.md）。
#
# 覆盖：
#   332 两个 .o 都 import 同一模块 → 两边 .o 里都有该共享函数的强定义符号（重名的实物）
#       → LSL 现状链接成功（sym_merge_all 同名 skip）→ clang ld 报 duplicate symbol（C 口径参照）
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
LSC="${LSC_OVERRIDE:-$ROOT_DIR/GCC_ls_bin}"
LSL_OVERRIDE="${LSL_OVERRIDE:-/Users/zihua/Desktop/LianShan_Linker/LSL}"

echo "using: $LSC"
pass=0; fail=0
if out=$(LSC_OVERRIDE="$LSC" LSL_OVERRIDE="$LSL_OVERRIDE" bash "$SCRIPT_DIR/dup_symbol_on_import/run.sh" 2>&1); then
    echo "$out"; pass=$((pass+1))
else
    echo "$out"; fail=$((fail+1))
fi
echo "===== 结果 ====="
echo "通过: $pass"
echo "失败: $fail"
[ "$fail" -eq 0 ]
