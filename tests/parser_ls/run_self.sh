#!/bin/bash
# tests/parser_ls/run_self.sh
#
# 自举闭环测试：parser_ls 解析自己的源码（parser.ls），
# AST dump 与 C 版 --dump-ast 对照。
#
# 这是自举的第二层验证——不只对照测试用例，而是解析编译器自身。

set -u

LSC=./GCC_ls_bin
PARSER_BIN="${PARSER_BIN:-/tmp/parser_ls_bin}"
SRC=src/parser.ls
TMP=/tmp/parser_ls_self
mkdir -p "$TMP"

# 模块搜索目录（分目录后各处 src/xxx_ls；C 与自举两侧都需显式给出）
MD_ARGS="--module-dir src"

# C 版 dump（去段头、去 \0）
"$LSC" "$SRC" --dump-ast -S -o /dev/null $MD_ARGS 2>&1 \
    | grep -v '^=== AST:' \
    | tr -d '\000' \
    > "$TMP/c_self.txt"

# 自举版 dump（去段头、去 \0）
"$PARSER_BIN" "$SRC" \
    --module-dir src 2>/dev/null \
    | grep -v '^=== AST:' \
    | tr -d '\000' \
    > "$TMP/ls_self.txt"

# 对照
if diff -q "$TMP/c_self.txt" "$TMP/ls_self.txt" > /dev/null 2>&1; then
    echo "=== parser_ls 自举闭环 ==="
    echo "PASS: parser.ls 解析自己，AST 与 C 版一致"
    exit 0
else
    echo "=== parser_ls 自举闭环 ==="
    echo "FAIL: parser.ls 解析自己，AST 与 C 版不一致"
    echo ""
    echo "差异（前 60 行）："
    diff -u "$TMP/c_self.txt" "$TMP/ls_self.txt" | head -60
    exit 1
fi