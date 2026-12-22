#!/usr/bin/env bash
# 326_open_var_cross_module_ok 专项（需要 --module-dir）
# 期望：C 版编译通过并运行退出码 9
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
E2E_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ROOT_DIR="$(cd "$E2E_DIR/../.." && pwd)"
LSC="${LSC_OVERRIDE:-$ROOT_DIR/GCC_ls_bin}"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

if ! "$LSC" "$E2E_DIR/326_open_var_cross_module_ok.ls" --module-dir "$SCRIPT_DIR" -o "$OUT/x" > "$OUT/log" 2>&1; then
    echo "FAIL 326_open_var_cross_module (编译失败)"; sed -n '1,3p' "$OUT/log"; exit 1
fi
"$OUT/x" >/dev/null 2>&1; rc=$?
if [ "$rc" -eq 9 ]; then
    echo "PASS 326_open_var_cross_module (退出码 9)"; exit 0
fi
echo "FAIL 326_open_var_cross_module (期望 9 实得 $rc)"; exit 1
