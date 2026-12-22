#!/usr/bin/env bash
# 跨模块语义检查专项（2026-12-17 新增，对齐 C 版口径）
#
# 为什么单独一个脚本：这批用例都要 --module-dir（夹具在同名 t3xx/ 目录里），
#   run_tests.sh 固定不传 --module-dir，所以它们被 E2E_SKIP_DIRS 排除。
#
# 覆盖（编号对应 docs/自举版功能落后C版_汇总_2026-12-17.md 的 7 条）：
#   319 跨模块重复 extern                 → 函数重复定义        （漏检 #1）
#   320 import 后同名 extern              → 函数重复定义        （漏检 #2）
#   321 跨模块读非 open 变量              → 未定义              （漏检 #3）
#   322 跨模块写非 open 变量              → 未定义              （漏检 #4）
#   323 跨模块同名 open 函数              → 函数重复定义        （口径分歧 #5）
#   326 open 变量跨模块读写（正面用例）   → 编译通过 + 退出码 9
#   327 依赖模块 open const 表达式初值    → 编译通过 + 退出码 42（漏检 #7）
#   body_fingerprint 函数体指纹 __TEXT,__lsfinger → 段存在 + 同源一致 + 同名不同体不同 + 同结构同名次（2026-12-19 新增）
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
LSC="${LSC_OVERRIDE:-$ROOT_DIR/GCC_ls_bin}"

echo "using: $LSC"
pass=0; fail=0
for d in t319 t320 t321 t322 t323 t326 t327 body_fingerprint; do
    if out=$(LSC_OVERRIDE="$LSC" bash "$SCRIPT_DIR/$d/run.sh" 2>&1); then
        echo "$out"; pass=$((pass+1))
    else
        echo "$out"; fail=$((fail+1))
    fi
done
echo "===== 结果 ====="
echo "通过: $pass"
echo "失败: $fail"
[ "$fail" -eq 0 ]
