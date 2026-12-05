#!/bin/bash
# ============================================================
# unknown_Compiler/tests/h1_compat/run.sh —— h1 兼容层回归
# ============================================================
# 用途：锁死 h1 数组下标「折叠成 0」缺陷。*_load_at/*_store_at 用
#   指针算术绕开它；本套用「向 index i 写不同值再读回」验证下标未被折叠。
#
# 与 run_case.sh 的区别：不靠退出码（会被截断 8 位，>255 的假通过/假失败），
#   而是用 ls_print_int 打完整值 + 与 .expected 文件逐字节比对 stdout。
#
# 用法：
#   bash tests/h1_compat/run.sh                 # 跑全部 t*.ls
#   LSC=/path/to/unkC bash tests/h1_compat/run.sh
#
# 约定：每个 tXX.ls 旁有同名 tXX.expected（期望 stdout）。
# 验证有效性：用 FOLD_INJECT=1 跑（见下），应引起 FAIL —— 证明测试真能抓到折叠。
# ============================================================
set -u
cd "$(dirname "$0")/../.." || exit 1

DIR="$(pwd)/tests/h1_compat"
LSC="${LSC:-$(pwd)/unkC}"
TMP="${TMPDIR:-/tmp}/h1_compat"
mkdir -p "$TMP"

if [ ! -x "$LSC" ]; then
    echo "error: 找不到可执行编译器 $LSC"
    exit 1
fi

PASS=0
FAIL=0
FAILED=""

run_one() {
    local f="$1"
    local name
    name=$(basename "$f" .ls)
    local exe="$TMP/$name"
    local exp="$DIR/$name.expected"

    if [ ! -f "$exp" ]; then
        echo "  SKIP  $name（缺 $name.expected）"
        return
    fi

    rm -f "$exe"
    if ! "$LSC" "$f" -o "$exe" > "$TMP/$name.build.log" 2>&1; then
        echo "  FAIL  $name（编译失败）"
        sed -n '1,6p' "$TMP/$name.build.log" | sed 's/^/         /'
        FAIL=$((FAIL+1)); FAILED="$FAILED $name(编译失败)"
        return
    fi

    "$exe" > "$TMP/$name.out" 2>/dev/null
    if diff -q "$exp" "$TMP/$name.out" > /dev/null 2>&1; then
        echo "  PASS  $name"
        PASS=$((PASS+1))
    else
        echo "  FAIL  $name（stdout 与 .expected 不符）"
        echo "         期望: $(tr '\n' ' ' < "$exp")"
        echo "         实得: $(tr '\n' ' ' < "$TMP/$name.out")"
        FAIL=$((FAIL+1)); FAILED="$FAILED $name(值不符)"
    fi
    rm -f "$exe"
}

echo "=== h1 兼容层回归（编译器：$LSC）==="

if [ $# -gt 0 ]; then
    for a in "$@"; do
        f="$DIR/$a"
        [ -f "$f" ] && run_one "$f"
    done
else
    for f in "$DIR"/t*.ls; do
        [ -f "$f" ] || continue
        run_one "$f"
    done
fi

echo "---"

# ============================================================
# 有效性自检（mutation test）：注入「标折叠」缺陷，确认测试能抓到。
# 若注入折叠缺陷后测试仍全绿 → 说明测试形同虚设，报 FAIL。
# 用一个内联的坏实现编译成独立程序，与 t03 的 .expected 比对，必须「不等」。
# ============================================================
echo "=== 有效性自检（注入折叠缺陷，期望被测试抓到）==="
FOLD_SRC="$TMP/fold_inject.ls"
FOLD_BIN="$TMP/fold_inject"
cat > "$FOLD_SRC" <<'LS'
module main;
extern ls_bit64 ls_print_int(ls_bit64 x);
extern ls_bit64 ls_print_ln();
// 故意折叠：忽略 k，恒用 [0]（模拟 h1 缺陷）
ls_bit64 bad_store_at(ls_bit64 base, ls_bit64 k, ls_bit64 v){
    ls_bit64 *b[] = base; b[0] = v; return 0;
}
ls_bit64 bad_load_at(ls_bit64 base, ls_bit64 k){
    ls_bit64 *b[] = base; return b[0];
}
ls_bit64 main(){
    ls_bit64 a[12];
    bad_store_at(&a, 0, 1000);
    bad_store_at(&a, 4, 4000);
    bad_store_at(&a, 11, 11000);
    ls_print_int(bad_load_at(&a, 0));  ls_print_ln();
    ls_print_int(bad_load_at(&a, 4));  ls_print_ln();
    ls_print_int(bad_load_at(&a, 11)); ls_print_ln();
    return 0;
}
LS
FOLD_OK=0
if "$LSC" "$FOLD_SRC" -o "$FOLD_BIN" > "$TMP/fold.build.log" 2>&1; then
    "$FOLD_BIN" > "$TMP/fold.out" 2>/dev/null
    if diff -q "$DIR/t03_prod_helpers.expected" "$TMP/fold.out" > /dev/null 2>&1; then
        echo "  FAIL  注入折叠后仍与期望一致 —— 测试抓不到折叠，形同虚设！"
        FOLD_OK=1
    else
        echo "  PASS  注入折叠后结果不符（$(tr '\n' ' ' < "$TMP/fold.out")≠ 期望），测试有效 ✅"
    fi
else
    echo "  SKIP  折叠自检编译失败（不影响主结果）"
fi
[ "$FOLD_OK" -eq 1 ] && FAIL=$((FAIL+1))

echo "---"
echo "最终: 通过 $PASS / 失败 $FAIL"
[ "$FAIL" -eq 0 ] && exit 0 || exit 1
