#!/bin/bash
# tests/sema_ls/run_diff.sh
#
# S3.1: 分两类用例
#   类 A：C 版成功 → 对照 SEMA 段
#   类 B：C 版失败 → 对照第一行 error
set -u

LSC=./GCC_ls_bin
# 2026-12-08：删除外壳 main_sema.ls。sema 是纯库，入口在 build/ 临时生成。
ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
SEMA_BIN="${SEMA_BIN:-$ROOT_DIR/build/sema_ls/sema_ls_bin}"
TMP=/tmp/sema_ls_diff
mkdir -p "$TMP"

# 没预编译则现场用 build/ 临时入口编（-o 直链有 runtime bug，改 -c + clang）
if [ ! -x "$SEMA_BIN" ]; then
    BL="/Users/zihua/Desktop/LianShan_BaseLibrary"
    mkdir -p "$ROOT_DIR/build/sema_ls"
    printf 'module sema_entry;\nimport sema;\nopen ls_bit64 main:argc:(ls_bit64)argc,argv:(ls_bit64)argv{ return sema_run:argc,argv:argv; }\n' > "$ROOT_DIR/build/sema_ls/entry.ls"
    "$ROOT_DIR/GCC_ls_bin" "$ROOT_DIR/build/sema_ls/entry.ls" \
        --module-dir "$ROOT_DIR/src" \
        -c -o "$ROOT_DIR/build/sema_ls/sema_ls.o" || { echo "error: sema 编译失败"; exit 1; }
    clang -o "$SEMA_BIN" -nostartfiles -Wl,-e,_start -Wl,-stack_size,0x1000000 \
        -Wl,-ld_classic -Wl,-arch,x86_64 -Wl,-platform_version,macos,13.0,13.0 \
        "$BL/runtime/ctors_begin.o" "$ROOT_DIR/build/sema_ls/sema_ls.o" "$BL/runtime/start.o" \
        "$ROOT_DIR/libls_baselib.lslib" "$ROOT_DIR/libls_platform.lslib" \
        -Wl,-rpath,"$ROOT_DIR" -Wl,-rpath,"$BL" "$BL/runtime/ctors_end.o" 2>&1 | grep -viE "warning|deprecated" || true
    test -x "$SEMA_BIN" || { echo "error: sema 链接失败"; exit 1; }
fi

pass=0
fail=0
skip=0
failed=()

for f in tests/e2e/*.ls; do
    base=$(basename "$f" .ls)

    # import 跳过（S3.1 不处理跨模块）
    if grep -q "^import " "$f"; then
        skip=$((skip+1)); continue
    fi

    # C 版
    "$LSC" "$f" --dump-sema -S -o /dev/null 2> "$TMP/c_$base.txt"

    if grep -q "error:" "$TMP/c_$base.txt" 2>/dev/null; then
        # 类 B：C 版失败，对照第一行 error
        grep "error:" "$TMP/c_$base.txt" | head -1 | sed 's/^tests\/e2e\/[^:]*:[0-9]*:[0-9]*: error: //' > "$TMP/c_${base}_err.txt"

        "$SEMA_BIN" "$f" > "$TMP/ls_$base.txt" 2>&1
        grep "error:" "$TMP/ls_$base.txt" | head -1 | sed 's/^tests\/e2e\/[^:]*:[0-9]*:[0-9]*: error: //' > "$TMP/ls_${base}_err.txt"

        # 空 error 文件（C 版报错但 sema_ls 没报错）→ FAIL
        if [ ! -s "$TMP/ls_${base}_err.txt" ]; then
            fail=$((fail+1)); failed+=("$base (no error)"); continue
        fi

        if diff -q "$TMP/c_${base}_err.txt" "$TMP/ls_${base}_err.txt" > /dev/null 2>&1; then
            pass=$((pass+1))
        else
            fail=$((fail+1)); failed+=("$base")
        fi
    else
        # 类 A：C 版成功，对照 SEMA 段
        sed -n '/^=== SEMA:/,$p' "$TMP/c_$base.txt" > "$TMP/c_${base}_sema.txt"

        "$SEMA_BIN" "$f" 2>/dev/null | tr -d '\000' > "$TMP/ls_$base.txt"
        sed -n '/^=== SEMA:/,$p' "$TMP/ls_$base.txt" > "$TMP/ls_${base}_sema.txt"

        if diff -q "$TMP/c_${base}_sema.txt" "$TMP/ls_${base}_sema.txt" > /dev/null 2>&1; then
            pass=$((pass+1))
        else
            fail=$((fail+1)); failed+=("$base")
        fi
    fi
done

echo "=== sema_ls 对照结果（S3.1） ==="
echo "PASS: $pass  FAIL: $fail  SKIP: $skip"

# 基准：PASS >= 140（2026-12-01：自举版测试集共 151 个文件，SKIP 11）
if [ "$pass" -lt 140 ]; then
    echo ""
    echo "FAIL 用例（意外失败）："
    for b in "${failed[@]}"; do
        echo "  $b"
    done
    if [ "${#failed[@]}" -gt 0 ]; then
        b="${failed[0]%% *}"
        echo ""
        echo "=== 第一个失败 diff: $b ==="
        if [ -f "$TMP/c_${b}_err.txt" ]; then
            diff -u "$TMP/c_${b}_err.txt" "$TMP/ls_${b}_err.txt" | head -20
        else
            diff -u "$TMP/c_${b}_sema.txt" "$TMP/ls_${b}_sema.txt" | head -20
        fi
    fi
    exit 1
fi

echo ""
echo "基准：PASS >= 140，实际 PASS=${pass}，FAIL ${fail} 个"
if [ "${#failed[@]}" -gt 0 ]; then
    printf "  意外失败: %s\n" "${failed[@]}"
fi
exit 0