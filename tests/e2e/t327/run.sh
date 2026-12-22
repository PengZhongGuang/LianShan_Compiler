#!/usr/bin/env bash
# 327_open_const_expr_dep_module 专项（需要 --module-dir）
# 期望：C 版编译通过并运行退出码 42
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
E2E_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ROOT_DIR="$(cd "$E2E_DIR/../.." && pwd)"
LSC="${LSC_OVERRIDE:-$ROOT_DIR/GCC_ls_bin}"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

if ! "$LSC" "$E2E_DIR/327_open_const_expr_dep_module.ls" --module-dir "$SCRIPT_DIR" -o "$OUT/x" > "$OUT/log" 2>&1; then
    echo "FAIL 327_open_const_expr_dep_module (编译失败)"; sed -n '1,3p' "$OUT/log"; exit 1
fi
"$OUT/x" >/dev/null 2>&1; rc=$?
if [ "$rc" -eq 42 ]; then
    echo "PASS 327_open_const_expr_dep_module (退出码 42)"; exit 0
fi
echo "FAIL 327_open_const_expr_dep_module (期望 42 实得 $rc)"; exit 1
