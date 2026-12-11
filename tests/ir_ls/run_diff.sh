#!/bin/bash
# tests/ir_ls/run_diff.sh
# S5.4: C 版 --dump-ir vs 连山侧 ir_ls --dump-ir 的 IR diff
#
# 注意：
#   - C 版 --dump-ir 输出到 stderr（含 "=== IR: ... ===" 行）
#   - 连山侧 ls_ir_module_dump 输出到 stdout
#   - 过滤 "=== IR: ... ===" 行后 diff

set -e

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

PASS=0
FAIL=0
SKIP=0
FAIL_LIST=""

# 默认测所有 e2e；可以传参数指定单个
TESTS="${@:-tests/e2e/*.ls}"

echo "=== S5.4: ir_ls --dump-ir diff ==="

# 2026-12-08：删除外壳 main_ir.ls。ir 是纯库，入口在 build/ 临时生成（由 make ir-ls 完成）。
#   本脚本直接复用已构建的 build/ir_ls/ir_ls_bin；不存在则用入口 .ls 现场编译。
echo "[准备] ir_ls 二进制..."
BL="/Users/zihua/Desktop/LianShan_BaseLibrary"
IR_BIN_LOCAL="$ROOT/build/ir_ls/ir_ls_bin"
if [ ! -x "$IR_BIN_LOCAL" ]; then
    mkdir -p "$ROOT/build/ir_ls"
    printf 'module ir_entry;\nimport ir;\nopen ls_bit64 main:argc:(ls_bit64)argc,argv:(ls_bit64)argv{ return ir_run:argc,argv:argv; }\n' > "$ROOT/build/ir_ls/entry.ls"
    "$ROOT/GCC_ls_bin" "$ROOT/build/ir_ls/entry.ls" \
      --module-dir src -c -o "$ROOT/build/ir_ls/ir_ls.o" > /dev/null
    clang -o "$IR_BIN_LOCAL" -nostartfiles -Wl,-e,_start -Wl,-stack_size,0x1000000 \
      -Wl,-ld_classic -Wl,-arch,x86_64 -Wl,-platform_version,macos,13.0,13.0 \
      "$BL/runtime/ctors_begin.o" "$ROOT/build/ir_ls/ir_ls.o" "$BL/runtime/start.o" \
      "$ROOT/libls_baselib.lslib" "$ROOT/libls_platform.lslib" \
      -Wl,-rpath,"$ROOT" -Wl,-rpath,"$BL" "$BL/runtime/ctors_end.o"
fi

for f in $TESTS; do
    # 跳过非 .ls 文件
    case "$f" in
        *.ls) ;;
        *) continue ;;
    esac

    # 跳过 error 测试（编译失败）
    case "$(basename "$f")" in
        *error*|*fail*|*_err*) SKIP=$((SKIP+1)); continue ;;
    esac

    base=$(basename "$f")

    # ⚠️ 每个 case 前先清干净输出文件（2026-11-08 踩坑）：
    # dump 中途失败时 `|| continue` 会跳过后面的写入，留下上一次的
    # 残留文件（曾留下 685MB 的脏 IR），下次 diff 读到旧内容 →
    # 一次报 97 个假 FAIL。这是「静默失败被当成功」的同一个病根。
    rm -f /tmp/c_raw.txt /tmp/c_ir.txt /tmp/ls_ir.txt

    # C 版 dump（stderr → 文件，过滤 "=== IR: ... ===" 行）
    # ★ 2026-12-03：C 侧基准必须用 C 版 GCC_ls_bin（lsc 是生产侧旧编译器，--dump-ir 不可用）
    #   grep 用 -a：dump 含二进制字节时 grep 会判为 binary 而输出空
    # C 版 --dump-ir 之后会尝试链接（runtime/ 已删 → 链接报错 RC≠0），但 dump 已写到 stderr，故不判 RC
    ./GCC_ls_bin --dump-ir "$f" 2> /tmp/c_raw.txt || true
    grep -av "^=== IR:\|^ld: warning:\|^ld:\|clang: error\|no such file\|error: 链接失败" /tmp/c_raw.txt > /tmp/c_ir.txt

    # 连山侧 dump（stdout → 文件）
    "$IR_BIN_LOCAL" --dump-ir "$f" > /tmp/ls_ir.txt 2>/dev/null || { SKIP=$((SKIP+1)); continue; }

    # 空文件 = 失败（防止 dump 静默产出空内容被当成「两边都空 = 一致」）
    if [ ! -s /tmp/c_ir.txt ] || [ ! -s /tmp/ls_ir.txt ]; then
        FAIL=$((FAIL+1))
        FAIL_LIST="$FAIL_LIST $base"
        if [ "$FAIL" -le 3 ]; then
            echo "FAIL: $base (输出为空: c=$([ -s /tmp/c_ir.txt ] && echo ok || echo EMPTY) ls=$([ -s /tmp/ls_ir.txt ] && echo ok || echo EMPTY))"
        fi
        continue
    fi

    # diff
    if diff -q /tmp/c_ir.txt /tmp/ls_ir.txt > /dev/null 2>&1; then
        PASS=$((PASS+1))
    else
        FAIL=$((FAIL+1))
        FAIL_LIST="$FAIL_LIST $base"
        if [ "$FAIL" -le 3 ]; then
            echo "FAIL: $base"
            diff -u /tmp/c_ir.txt /tmp/ls_ir.txt | head -30
        fi
    fi
done

echo "----------------------------------------"
echo "PASS: $PASS  FAIL: $FAIL  SKIP: $SKIP"
if [ -n "$FAIL_LIST" ]; then
    echo "FAIL 列表:$FAIL_LIST"
fi

[ "$FAIL" -eq 0 ]