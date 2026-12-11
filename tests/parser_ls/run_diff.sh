#!/bin/bash
# tests/parser_ls/run_diff.sh
#
# 自举 parser 对照测试：
#   对每个 tests/e2e/*.ls，比较 parser_ls 输出与 C 版 --dump-ast 输出。
#
# 规则：
#   - "期望编译失败" 用例 → SKIP（AST 对照无意义）
#   - 多模块（import）→ 全量对照（依赖在前、入口在后，两边顺序一致）
#   - 单模块 → 全量对照

set -u

# ★ 对拍基准用 C 版 GCC_ls_bin（ls_clang 已弃用，基准统一用 C 版 GCC_ls_bin）
ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
LSC=./GCC_ls_bin
# 2026-12-08：删除外壳 main_parser.ls。parser 是纯库，入口在 build/ 临时生成（make parser-ls）。
PARSER_BIN="${PARSER_BIN:-$ROOT_DIR/build/parser_ls/parser_ls_bin}"
TMP=/tmp/parser_ls_diff
mkdir -p "$TMP"

# 编译自举 parser（纯库 parser.ls + build/ 临时入口；-o 直链有 runtime bug，改 -c + clang）
if [ ! -x "$PARSER_BIN" ]; then
    echo "=== 编译 parser（纯库 + build/ 临时入口）==="
    BL="/Users/zihua/Desktop/LianShan_BaseLibrary"
    mkdir -p "$ROOT_DIR/build/parser_ls"
    printf 'module parser_entry;\nimport parser;\nopen ls_bit64 main:argc:(ls_bit64)argc,argv:(ls_bit64)argv{ return parser_run:argc,argv:argv; }\n' > "$ROOT_DIR/build/parser_ls/entry.ls"
    "$ROOT_DIR/GCC_ls_bin" "$ROOT_DIR/build/parser_ls/entry.ls" \
        --module-dir "$ROOT_DIR/src" \
        -c -o "$ROOT_DIR/build/parser_ls/parser_ls.o" 2>&1 | grep -vE "warning: passed|^warn:|^  hint:|^检查:" || true
    clang -o "$PARSER_BIN" -nostartfiles -Wl,-e,_start -Wl,-stack_size,0x1000000 \
        -Wl,-ld_classic -Wl,-arch,x86_64 -Wl,-platform_version,macos,13.0,13.0 \
        "$BL/runtime/ctors_begin.o" "$ROOT_DIR/build/parser_ls/parser_ls.o" "$BL/runtime/start.o" \
        "$ROOT_DIR/libls_baselib.lslib" "$ROOT_DIR/libls_platform.lslib" \
        -Wl,-rpath,"$ROOT_DIR" -Wl,-rpath,"$BL" "$BL/runtime/ctors_end.o" 2>&1 | grep -viE "warning|deprecated" || true
    test -x "$PARSER_BIN" || { echo "error: parser 编译失败"; exit 1; }
    echo "  → $PARSER_BIN"
fi

pass=0
fail=0
skip=0
failed=()

for f in tests/e2e/*.ls; do

    base=$(basename "$f" .ls)

    # 跳过预期编译失败的用例
    if LC_ALL=en_US.UTF-8 grep -q "期望编译失败" "$f"; then
        skip=$((skip+1))
        continue
    fi

    # parser_ls 输出（去掉段头）
    "$PARSER_BIN" "$f" 2>/dev/null | tr -d '\000' | grep -v '^=== AST:' > "$TMP/ls_$base.txt"

    # C 版 dump
    "$LSC" "$f" --dump-ast -S -o /dev/null 2> "$TMP/c_$base.txt"

    # 如果 C 版 --dump-ast 报错，SKIP（语法错误演示用例）
    if grep -q "error:" "$TMP/c_$base.txt" 2>/dev/null; then
        skip=$((skip+1))
        continue
    fi

    # C 版去掉段头
    grep -v '^=== AST:' "$TMP/c_$base.txt" > "$TMP/c_${base}_clean.txt"

    if diff -q "$TMP/c_${base}_clean.txt" "$TMP/ls_$base.txt" > /dev/null 2>&1; then
        pass=$((pass+1))
    else
        fail=$((fail+1))
        failed+=("$base")
    fi
done

echo "=== parser_ls 对照结果 ==="
echo "PASS: $pass  FAIL: $fail  SKIP: $skip"

if [ "$fail" -gt 0 ]; then
    echo ""
    echo "FAIL 用例："
    for b in "${failed[@]}"; do
        echo "  $b"
    done
    exit 1
fi

exit 0