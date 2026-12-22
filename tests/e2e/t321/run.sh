#!/usr/bin/env bash
# 321_private_var_cross_module_err 专项（需要 --module-dir）
# 期望：C 版编译失败（check_ident 未定义 'gv'）
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
E2E_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ROOT_DIR="$(cd "$E2E_DIR/../.." && pwd)"
LSC="${LSC_OVERRIDE:-$ROOT_DIR/GCC_ls_bin}"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

if "$LSC" "$E2E_DIR/321_private_var_cross_module_err.ls" --module-dir "$SCRIPT_DIR" -o "$OUT/x" > "$OUT/log" 2>&1; then
    echo "FAIL 321_private_var_cross_module (应该编译失败，却成功了)"; exit 1
fi
if grep -q "未定义" "$OUT/log"; then
    echo "PASS 321_private_var_cross_module (未定义，符合预期)"; exit 0
fi
echo "FAIL 321_private_var_cross_module (报的不是未定义)"; sed -n '1,3p' "$OUT/log"; exit 1
