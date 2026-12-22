#!/usr/bin/env bash
# 322_private_var_cross_module_write_err 专项（需要 --module-dir）
# 期望：C 版编译失败（check_ident 未定义 'gv'）
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
E2E_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ROOT_DIR="$(cd "$E2E_DIR/../.." && pwd)"
LSC="${LSC_OVERRIDE:-$ROOT_DIR/GCC_ls_bin}"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

if "$LSC" "$E2E_DIR/322_private_var_cross_module_write_err.ls" --module-dir "$SCRIPT_DIR" -o "$OUT/x" > "$OUT/log" 2>&1; then
    echo "FAIL 322_private_var_cross_module_write (应该编译失败，却成功了)"; exit 1
fi
if grep -q "未定义" "$OUT/log"; then
    echo "PASS 322_private_var_cross_module_write (未定义，符合预期)"; exit 0
fi
echo "FAIL 322_private_var_cross_module_write (报的不是未定义)"; sed -n '1,3p' "$OUT/log"; exit 1
