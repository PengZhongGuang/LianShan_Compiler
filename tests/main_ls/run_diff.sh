#!/bin/bash
# tests/main_ls/run_diff.sh
# 自举 main 对照：C 版 / 一级自举 / 二级自举 / 三级自举 生成的 .s 全链对比
#
# 依赖：lsc（C 版编译器）本身要已经 make 好。
# 本脚本自己构建三个自举层级，不再依赖预先存在的 /tmp/main_ls_bin*。
#
# 用法：
#   bash tests/main_ls/run_diff.sh              # 跑全部 e2e
#   bash tests/main_ls/run_diff.sh tests/e2e/020_or_chain.ls   # 跑指定文件

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$ROOT"

LSC=./GCC_ls_bin
BIN0=/tmp/main_ls_bin
BIN1=/tmp/main_ls_bin2
BIN2=/tmp/main_ls_bin3

PASS=0
FAIL=0
SKIP=0
FAIL_LIST=""

LSC_ABS="$(cd "$(dirname "$LSC")" && pwd)/$(basename "$LSC")"

if [ ! -x "$LSC" ]; then
    echo "error: 找不到 ${LSC}，请先 make"
    exit 1
fi

# ------------------------------------------------------------
# 准备：构建三层自举
#   层0 = C 版编译 main.ls
#   层1 = 层0 编译 main.ls
#   层2 = 层1 编译 main.ls
# ------------------------------------------------------------
# ★ 2026-11-10：main.ls 已迁到 "Lian Shan Compiler/src/main.ls"。
#   编译器必须在那个目录下运行（链接命令用相对路径 runtime/*.o），
#   所以自举构建要 cd 进去；比对阶段再回来（e2e 用例在父工程里）。
LS_DIR="."
MAIN_LS_REL="src/main.ls"

echo "=== main_ls diff：构建三层自举 ==="
echo "[1/3] C 版 -> $BIN0"
if ! ( cd "$LS_DIR" && "$LSC_ABS" "$MAIN_LS_REL" -o "$BIN0" ) 2>/dev/null; then
    echo "error: 第一层自举失败（C 版编译 main.ls 出错）"
    exit 1
fi

echo "[2/3] 层0 -> $BIN1"
if ! ( cd "$LS_DIR" && "$BIN0" "$MAIN_LS_REL" -o "$BIN1" ) 2>/dev/null; then
    echo "error: 第二层自举失败（层0 编译 main.ls 出错）"
    exit 1
fi

echo "[3/3] 层1 -> $BIN2"
if ! ( cd "$LS_DIR" && "$BIN1" "$MAIN_LS_REL" -o "$BIN2" ) 2>/dev/null; then
    echo "error: 第三层自举失败（层1 编译 main.ls 出错）"
    exit 1
fi

echo "----------------------------------------"

# ------------------------------------------------------------
# 逐个 e2e 对比四份 .s
# ------------------------------------------------------------
TESTS="${@:-tests/e2e/*.ls}"

for f in $TESTS; do
    case "$f" in
        *.ls) ;;
        *) continue ;;
    esac

    name=$(basename "$f" .ls)

    # 跳过已知的错误测试（本来就编不过）
    case "$name" in
        062_error_parse|063_error_sema|048_requires_fail|*error*|*_fail*)
            SKIP=$((SKIP+1))
            continue
            ;;
    esac

    out_c=/tmp/ml_c_$name.s
    out_0=/tmp/ml_0_$name.s
    out_1=/tmp/ml_1_$name.s
    out_2=/tmp/ml_2_$name.s

    if ! "$LSC"  "$f" -S -o "$out_c" 2>/dev/null; then SKIP=$((SKIP+1)); continue; fi
    if ! "$BIN0" "$f" -S -o "$out_0" 2>/dev/null; then FAIL=$((FAIL+1)); FAIL_LIST="$FAIL_LIST $name(BIN0)"; continue; fi
    if ! "$BIN1" "$f" -S -o "$out_1" 2>/dev/null; then FAIL=$((FAIL+1)); FAIL_LIST="$FAIL_LIST $name(BIN1)"; continue; fi
    if ! "$BIN2" "$f" -S -o "$out_2" 2>/dev/null; then FAIL=$((FAIL+1)); FAIL_LIST="$FAIL_LIST $name(BIN2)"; continue; fi

    if diff -q "$out_c" "$out_0" >/dev/null 2>&1 && \
       diff -q "$out_0" "$out_1" >/dev/null 2>&1 && \
       diff -q "$out_1" "$out_2" >/dev/null 2>&1; then
        PASS=$((PASS+1))
    else
        FAIL=$((FAIL+1))
        FAIL_LIST="$FAIL_LIST $name"
        if [ "$FAIL" -le 3 ]; then
            echo "FAIL: $name"
            if ! diff -q "$out_c" "$out_0" >/dev/null 2>&1; then
                echo "  [C vs 层0]"
                diff -u "$out_c" "$out_0" | head -12
            fi
            if ! diff -q "$out_0" "$out_1" >/dev/null 2>&1; then
                echo "  [层0 vs 层1]"
                diff -u "$out_0" "$out_1" | head -12
            fi
            if ! diff -q "$out_1" "$out_2" >/dev/null 2>&1; then
                echo "  [层1 vs 层2]"
                diff -u "$out_1" "$out_2" | head -12
            fi
        fi
    fi
done

echo "----------------------------------------"
echo "=== main-ls-diff: $PASS PASS / $FAIL FAIL / $SKIP SKIP ==="
if [ -n "$FAIL_LIST" ]; then
    echo "FAIL 列表:$FAIL_LIST"
fi

[ "$FAIL" -eq 0 ]
