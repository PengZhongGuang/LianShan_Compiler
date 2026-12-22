#!/usr/bin/env bash
# dup_symbol_on_import/run.sh — 重名复现/固化用例（需要 --module-dir；**只复现，不修复**）
#
# 用例名（英语短语）：dup_symbol_on_import —— 两个 .o 都 import 同一模块时，
#   同一份共享函数实体被打进两个 .o → 链接期「重名」。
#
# 依据：docs/立项_重名问题_架构级设计_2026-12-18.md
#
# 断言（4 项，缺一不可）：
#   A. GCC_ls_bin 能分别 -c 编出 dup_symbol_m1.o / dup_symbol_m2.o
#   B. 两个 .o 的符号表里**都有**那份共享函数的强定义符号
#      （不绑死拼法：用「两边共同的 T 符号」判定 → 改名也不脆）
#   C. 用 LianShan_Linker 的 LSL 把两个 .o 链在一起 + 一个 _start 入口 → 链接器**必须成功**
#      （现状是 sym_merge_all「同名 skip，先到先赢」；若将来改成报 duplicate symbol，
#       本断言会响 → 说明架构级修复来了，需要同步更新立项文档与本用例）
#   D. C 生态参照（clang ld 报 duplicate symbol）—— 只记录不强判
#
# 用法：LSC_OVERRIDE=... bash tests/e2e/dup_symbol_on_import/run.sh
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
E2E_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ROOT_DIR="$(cd "$E2E_DIR/../.." && pwd)"
LSC="${LSC_OVERRIDE:-$ROOT_DIR/GCC_ls_bin}"
LSL_BIN="${LSL_OVERRIDE:-/Users/zihua/Desktop/LianShan_Linker/LSL}"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

fail() { echo "FAIL dup_symbol_on_import ($1)"; exit 1; }

# ---- A. 编两个 .o ----
"$LSC" -c "$SCRIPT_DIR/dup_symbol_m1.ls" --module-dir "$SCRIPT_DIR" -o "$OUT/m1.o" > "$OUT/m1.log" 2>&1 \
    || { sed -n 1,3p "$OUT/m1.log"; fail "dup_symbol_m1 编译失败"; }
"$LSC" -c "$SCRIPT_DIR/dup_symbol_m2.ls" --module-dir "$SCRIPT_DIR" -o "$OUT/m2.o" > "$OUT/m2.log" 2>&1 \
    || { sed -n 1,3p "$OUT/m2.log"; fail "dup_symbol_m2 编译失败"; }

# ---- B. 两个 .o 里都有同名 T(intext) 强定义 ----
nm "$OUT/m1.o" 2>/dev/null | awk '$2=="T"{print $3}' | sort -u > "$OUT/m1.syms"
nm "$OUT/m2.o" 2>/dev/null | awk '$2=="T"{print $3}' | sort -u > "$OUT/m2.syms"

# 两边**共同**的 T 符号 = 重名的实物
comm -12 "$OUT/m1.syms" "$OUT/m2.syms" > "$OUT/dup.syms"
if [ ! -s "$OUT/dup.syms" ]; then
    echo "FAIL dup_symbol_on_import (两个 .o 没有共同 T 符号 —— 重名复现不了)"; exit 1
fi
n_dup=$(wc -l < "$OUT/dup.syms" | tr -d ' ')
echo "PASS dup_symbol_on_import: 重名起点成立 —— 两个 .o 共同 T 符号 ${n_dup} 个: $(tr '\n' ' ' < "$OUT/dup.syms")"

# ---- C. LSL 链这两个 .o（现状必须成功）；需要 _start ----
if [ -x "$LSL_BIN" ]; then
    cat > "$OUT/st.s" <<'EOF'
.globl _start
_start:
    xor %eax, %eax
    ret
EOF
    clang -c "$OUT/st.s" -o "$OUT/st.o" 2>/dev/null \
        || fail "clang 编 _start 失败 —— 环境没有 clang?"
    "$LSL_BIN" "$OUT/m1.o" "$OUT/m2.o" "$OUT/st.o" -o "$OUT/lslout" > "$OUT/lsl.log" 2>&1
    rc=$?
    if [ "$rc" -ne 0 ] || [ ! -s "$OUT/lslout" ]; then
        echo "FAIL dup_symbol_on_import: LSL 链接失败（rc=$rc）: $(sed -n 1,3p "$OUT/lsl.log")"
        echo "      → 说明「同名 skip」策略变了（可能是架构级修复落地），需同步更新本用例与立项文档"
        exit 1
    fi
    nm "$OUT/lslout" 2>/dev/null | awk '$2=="T"{print $3}' | sort -u > "$OUT/lslout.syms"
    hit=$(grep -c -F -f "$OUT/dup.syms" "$OUT/lslout.syms" 2>/dev/null || true)
    echo "PASS dup_symbol_on_import: LSL 现状链接成功（同名 skip，不报错；产出里仍可看到同名符号 ${hit} 个）"
else
    echo "SKIP dup_symbol_on_import: 没有找到 LSL（$LSL_BIN）—— 跳过 C 断言"
fi

# ---- D. C 生态参照（clang ld 是不是报 duplicate symbol）—— 只记录 ----
if command -v clang >/dev/null 2>&1; then
    cat > "$OUT/st2.s" <<'EOF'
.globl _main
_main:
    xor %eax, %eax
    ret
EOF
    clang -c "$OUT/st2.s" -o "$OUT/st2.o" 2>/dev/null || true
    if clang -o "$OUT/ccout" "$OUT/m1.o" "$OUT/m2.o" "$OUT/st2.o" > "$OUT/cc.log" 2>&1; then
        echo "INFO dup_symbol_on_import: clang ld 居然过了（C 口径参照不成立？）"
    else
        if grep -q "duplicate symbol" "$OUT/cc.log"; then
            echo "INFO dup_symbol_on_import: C 生态参照 —— clang ld 报 duplicate symbol（符合预期，与立项文档 §1.5 一致）"
        else
            echo "INFO dup_symbol_on_import: clang ld 失败但不是 duplicate symbol: $(sed -n 1,2p "$OUT/cc.log")"
        fi
    fi
fi

exit 0
