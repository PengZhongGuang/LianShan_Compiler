#!/bin/bash
# ============================================================
# unknown_Compiler/tests/smoke.sh —— 冒烟测试
# ============================================================
# 用法：bash tests/smoke.sh（在工作目录根下执行）
#
# 三件事：
#   1. runtime/*.o 齐全（10 个，缺一个编译器就产不出可执行文件）
#   2. 编译器能编出可运行的程序（不只是编过，要真跑对）
#   3. 编译器产物与 C 版编译器产物**逐字节一致**（C 版存在时才比）
#
# ★ 为什么不用「大小相同」当判据：
#   大小相同但内容不同是可能的（比如指令顺序变了）。必须比内容，
#   LC_UUID 是链接时随机的，所以用 cmp_exe_ignore_uuid.sh 跳过它。

set -u
cd "$(dirname "$0")/.." || exit 1

PASS=0
FAIL=0

ok()  { PASS=$((PASS+1)); echo "  PASS  $1"; }
bad() { FAIL=$((FAIL+1)); echo "  FAIL  $1"; }

echo "=== 1. runtime 目标文件 ==="
for m in start syscall print string arena file args mem process platform; do
    if [ -s "runtime/$m.o" ]; then
        ok "runtime/$m.o"
    else
        bad "缺 runtime/$m.o（先跑 make bin3）"
    fi
done

echo "=== 2. 编译器产出可运行程序 ==="
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/prog.ls" <<'LS'
module prog;
extern ls_bit64 ls_print_int(ls_bit64 v);
extern ls_bit64 ls_print_str(ls_bit64 s);

// 累加 1..10 = 55：验证 loop 四段式 / 参数实体只读 / 返回值传参
ls_bit64 sum_to(ls_bit64 n){
    ls_bit64 s = 0;
    ls_bit64 i = 1;
    loop (; i <= n ; i = i + 1 ;) {
        s = s + i;
    }
    return s;
}

ls_bit64 main(ls_bit64 argc, ls_bit64 argv, ls_bit64 envp){
    ls_bit64 t = sum_to(10);
    ls_print_int(t);
    ls_print_str(" ");
    return t;
}
LS

# 编译器必须在**本目录**下运行：main.ls 里链接命令写死相对路径 runtime/*.o
if ./build/unkC3 "$TMP/prog.ls" -o "$TMP/prog" 2>"$TMP/err.txt"; then
    ok "编译成功"
    OUT=$("$TMP/prog" 2>&1)
    RC=$?
    # 1+2+...+10 = 55
    if [ "$OUT" = "55" ] && [ "$RC" = "55" ]; then
        ok "运行结果正确（输出 55，退出码 55）"
    else
        bad "运行结果不对：输出='$OUT' rc=$RC"
    fi
else
    bad "编译失败"
    head -5 "$TMP/err.txt" | sed 's/^/      /'
fi

# ------------------------------------------------------------
# 2b. 跨模块 import（2026-11-10 回归防线）
#
# 这一项专防三个已修 bug，任何一个复发都会让基础库全线编译失败：
#   ① check_call_t 用当前 p 去数**别的模块**的 fn_node
#      → 跨模块调用报 "function argument count mismatch"
#   ② build_module 里 symtab_push_scope 没有配对 pop_scope
#      → 依赖模块多了几层 scope，主模块自己的 open const 落到
#        scope N 上，而 build_ident 只认 scope 0 → "找不到标识符"
#   ③ 依赖模块循环结束后 ib.p 没恢复成主模块的 p
#      → 拿最后一个依赖的 Parser 去解释主模块 AST → id 空间错位
#
# 用例覆盖：跨模块调函数（有参/无参）+ 主模块自带 const + import
# ------------------------------------------------------------
echo "=== 2b. 跨模块 import ==="
mkdir -p "$TMP/xmod"
cat > "$TMP/xmod/xlib.ls" <<'LS'
module xlib;
open const ls_bit64 X_PAGE = 4096;
ls_bit64 x_twice(ls_bit64 v){
    return v + v;
}
ls_bit64 x_page(){
    return X_PAGE;
}
LS
cat > "$TMP/xmod/xapp.ls" <<'LS'
module xapp;
import xlib;
extern ls_bit64 ls_print_int(ls_bit64 v);
open const ls_bit64 X_MINE = 8192;
ls_bit64 main(ls_bit64 argc, ls_bit64 argv, ls_bit64 envp){
    ls_bit64 a = x_twice(21);
    ls_bit64 b = x_page();
    ls_bit64 c = X_MINE;
    ls_print_int(a + b + c);
    return 0;
}
LS
if ./build/unkC3 "$TMP/xmod/xapp.ls" -o "$TMP/xmod/xapp" 2>"$TMP/xmod/err.txt"; then
    ok "跨模块编译成功"
    XOUT=$("$TMP/xmod/xapp" 2>&1)
    # 42 + 4096 + 8192 = 12330
    if [ "$XOUT" = "12330" ]; then
        ok "跨模块运行正确（函数调用 + 跨模块 const + 本模块 const）"
    else
        bad "跨模块运行结果不对：输出='$XOUT' 期望 12330"
    fi
else
    bad "跨模块编译失败"
    head -5 "$TMP/xmod/err.txt" | sed 's/^/      /'
fi

# ------------------------------------------------------------
# 3. 与 C 版编译器产物逐字节一致
# ★ 目标：../ls_clang（父工程 C 版编译器）
# ★ 找不到 → SKIP（C 侧不属于本目录职责，拆脚手架后允许缺席）
# ------------------------------------------------------------
echo "=== 3. 与 C 版编译器产物逐字节一致 ==="
if [ -x "../ls_clang" ]; then
    if ../ls_clang "$TMP/prog.ls" -o "$TMP/prog_c" 2>/dev/null; then
        if bash scripts/cmp_exe_ignore_uuid.sh "$TMP/prog_c" "$TMP/prog" >/dev/null 2>&1; then
            ok "与 C 版 ls_clang 产物一致（除 LC_UUID）"
        else
            bad "与 C 版 ls_clang 产物不一致"
        fi
    else
        bad "C 版 ls_clang 编译失败（跳过比对）"
    fi
else
    echo "  SKIP  找不到 ../ls_clang，跳过与 C 版比对"
fi

echo "---"
echo "冒烟测试: $PASS 通过 / $FAIL 失败"
[ "$FAIL" -eq 0 ] || exit 1
