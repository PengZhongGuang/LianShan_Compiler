#!/bin/bash
set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"

CC="gcc"
CFLAGS=(-std=c11 -Wall -Wextra -Werror -Wno-unused-parameter -g -O0 "-I$ROOT_DIR")

SRC=(
    "$ROOT_DIR/src/lexer/lexer.c"
    "$ROOT_DIR/src/parser/parser.c"
    "$ROOT_DIR/src/parser/ast.c"
    "$ROOT_DIR/src/parser/type_name_set.c"      # ★ 新增
    "$ROOT_DIR/src/sema/sema.c"
    "$ROOT_DIR/src/sema/sema_contract.c"   # ★ v2.0 契约检查
    "$ROOT_DIR/src/sema/symbol.c"
    "$ROOT_DIR/src/ir/ir.c"
    "$ROOT_DIR/src/ir/ir_builder.c"
    "$ROOT_DIR/src/ir/as_lower.c"               # ★ 2026-12-15 补：ir_builder 引用 _as_lower_block
    "$ROOT_DIR/src/codegen/codegen_x86_64.c"    # 如果单元测试用到 codegen，也加
    "$ROOT_DIR/src/codegen/regalloc.c"          # 同上
    "$ROOT_DIR/src/module/module.c"
    "$ROOT_DIR/src/util/arena.c"
    "$ROOT_DIR/src/util/error.c"
    "$ROOT_DIR/src/util/strbuf.c"
)

pass=0
fail=0

for test_src in "$SCRIPT_DIR"/test_*.c; do
    test_name=$(basename "$test_src" .c)
    test_bin="$SCRIPT_DIR/$test_name.out"

    echo ""
    echo "=== 编译 $test_name ==="
    if ! "$CC" "${CFLAGS[@]}" -o "$test_bin" "$test_src" "${SRC[@]}"; then
        echo "FAIL  $test_name (编译失败)"
        fail=$((fail + 1))
        continue
    fi

    if "$test_bin"; then
        pass=$((pass + 1))
    else
        fail=$((fail + 1))
    fi

    rm -f "$test_bin"
done

echo ""
echo "=== 总计 ==="
echo "通过: $pass"
echo "失败: $fail"
[ "$fail" -eq 0 ]