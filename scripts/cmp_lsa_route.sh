#!/bin/sh
# cmp_lsa_route.sh —— .lsa 路线 vs JSON 路线（C 版）对拍
#   用法: ./cmp_lsa_route.sh <file.ls> [workdir]
#
# 2026-12-24 下午：C 版 bug + hash 口径修好后，两路线三栏（__text / __lsfinger /
#   符号名）已逐字节一致 —— 这就是 §六.2 的自动验收。三栏全 ✅ → rc=0，否则 rc=1。
set -e

FILE="${1:-/Users/zihua/Desktop/LianShan_Compiler/a.ls}"
WD="${2:-/tmp/lsa_route_cmp}"

LSC=/Users/zihua/Desktop/LianShan_Compiler/build/LSC4
LSA=/Users/zihua/Desktop/LianShan_Compiler/bin/LSA
GCC=/Users/zihua/Desktop/LianShan_GCC/GCC_ls_bin

rm -rf "$WD"
mkdir -p "$WD"
cp "$FILE" "$WD/a.ls"
cd "$WD"

echo "===== [1] .lsa 路线（LSC4 -c → LSA pipe） ====="
$LSC -c a.ls -o lsa_route.o 2>&1 | tail -2

echo "===== [2] JSON/旧路线（GCC_ls_bin -c） ====="
$GCC -c a.ls -o json_route.o 2>&1 | tail -2

echo
echo "===== 对比 1: __text 字节 ====="
otool -t lsa_route.o | tail -n +3 > lsa_text.txt
otool -t json_route.o | tail -n +3 > json_text.txt
if diff -q lsa_text.txt json_text.txt >/dev/null; then
    echo "  ✅ __text 一致"
else
    echo "  ⚠️ __text 不一致："
    diff lsa_text.txt json_text.txt | head -20
fi

echo
echo "===== 对比 2: __lsfinger 段 ====="
otool -s __TEXT __lsfinger lsa_route.o 2>/dev/null | tail -n +3 > lsa_fp.txt
otool -s __TEXT __lsfinger json_route.o 2>/dev/null | tail -n +3 > json_fp.txt
if diff -q lsa_fp.txt json_fp.txt >/dev/null; then
    echo "  ✅ __lsfinger 一致"
else
    echo "  ⚠️ __lsfinger 不一致："
    diff lsa_fp.txt json_fp.txt | head -20
fi

echo
echo "===== 对比 3: 符号名 ====="
nm lsa_route.o | grep -v ' U ' | awk '{print $3}' | sort > lsa_sym.txt
nm json_route.o | grep -v ' U ' | awk '{print $3}' | sort > json_sym.txt
diff lsa_sym.txt json_sym.txt && echo "  ✅ 符号名一致" || echo "  ⚠️ 符号名不一致（见上）"

# ---- 结论：三栏全一致才算通过 ----
if diff -q lsa_text.txt json_text.txt >/dev/null \
   && diff -q lsa_fp.txt json_fp.txt >/dev/null \
   && diff -q lsa_sym.txt json_sym.txt >/dev/null; then
    echo
    echo "✅ 对拍通过（三栏一致）"
    exit 0
fi
echo
echo "❌ 对拍失败（有栏不一致）"
exit 1
