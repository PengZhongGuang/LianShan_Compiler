#!/usr/bin/env bash
# 320_import_extern_dup_err 专项（需要 --module-dir）
# 期望：C 版编译失败（函数重复定义 'ls_plat_strlen'）
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
E2E_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ROOT_DIR="$(cd "$E2E_DIR/../.." && pwd)"
LSC="${LSC_OVERRIDE:-$ROOT_DIR/GCC_ls_bin}"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

if "$LSC" "$E2E_DIR/320_import_extern_dup_err.ls" --module-dir "$SCRIPT_DIR" -o "$OUT/x" > "$OUT/log" 2>&1; then
    echo "FAIL 320_import_extern_dup (应该编译失败，却成功了)"; exit 1
fi
if grep -q "函数重复定义" "$OUT/log"; then
    echo "PASS 320_import_extern_dup (函数重复定义，符合预期)"; exit 0
fi
echo "FAIL 320_import_extern_dup (报的不是函数重复定义)"; sed -n '1,3p' "$OUT/log"; exit 1
