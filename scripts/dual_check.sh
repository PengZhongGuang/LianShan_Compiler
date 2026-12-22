#!/bin/bash
# ============================================================
# dual_check.sh —— 双编译器对拍（C 版 vs 自举版 一条命令出结论）
# ------------------------------------------------------------
# 目的：验证「两个引导编译器编同一份 src/main.ls，产出必须完全一致」。
#
#   路径 1（C 版）    ：GCC_ls_bin 引导 → L1 → L2 → L3 → L4
#   路径 2（自举版）：main_ls_bin3 引导 → L1 → L2 → L3 → L4
#
#   每一步：-S 编汇编 + clang 链 lslib（生产版单文件无 --module-dir）
#   收敛判据：L3.s == L4.s（不动点）
#   对拍判据：两路径 L3.s / L4.s 逐字节一致
#   测试判据：两路径各自 L3 跑 tests/e2e，通过/失败/跳过完全一致
#
# 用法：
#   bash scripts/dual_check.sh                  # 完整对拍
#   bash scripts/dual_check.sh --skip-tests     # 只比汇编，不跑 e2e
#   BOOT_A=/path/to/compiler BOOT_B=/path/to/bin3 bash scripts/dual_check.sh
#
# 退出码：0 = 全对齐；1 = 对拍/收敛/测试不一致；2 = 环境错误
# ============================================================
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 2

BASELIB="${BASELIB:-/Users/zihua/Desktop/LianShan_BaseLibrary}"
MAIN_LS="src/main.ls"
BOOT_A="${BOOT_A:-$ROOT/GCC_ls_bin}"      # 路径1：C 版
BOOT_B="${BOOT_B:-$ROOT/main_ls_bin3}"    # 路径2：自举版
SKIP_TESTS=0
[ "${1:-}" = "--skip-tests" ] && SKIP_TESTS=1

LD_FLAGS="-nostartfiles -Wl,-e,_start -Wl,-stack_size,0x1000000 -Wl,-ld_classic -Wl,-arch,x86_64 -Wl,-platform_version,macos,13.0,13.0"

TMP="${DUAL_TMP:-/tmp/dual_check}"
rm -rf "$TMP"; mkdir -p "$TMP"

fail=0

# link <asm> <out>
link() {
  clang $LD_FLAGS \
    "$BASELIB/runtime/ctors_begin.o" "$1" "$BASELIB/runtime/start.o" \
    "$BASELIB/libls_baselib.lslib" "$BASELIB/libls_platform.lslib" \
    -Wl,-rpath,"$ROOT" -Wl,-rpath,"$BASELIB" \
    "$BASELIB/runtime/ctors_end.o" -o "$2"
}

# build_chain <tag> <boot_compiler>
#   产出 /tmp/dual_check/<tag>_L1..L4 与 L1..L4.s
build_chain() {
  local tag="$1" boot="$2"
  local L1 L2 L3 L4
  echo "--- [$tag] L1：$boot 编 $MAIN_LS"
  "$boot" "$MAIN_LS" -S -o "$TMP/${tag}_L1.s" || { echo "  ✘ [$tag] L1 编译失败"; return 1; }
  link "$TMP/${tag}_L1.s" "$TMP/${tag}_L1"     || { echo "  ✘ [$tag] L1 链接失败"; return 1; }
  L1=$(wc -l < "$TMP/${tag}_L1.s")

  echo "--- [$tag] L2"
  "$TMP/${tag}_L1" "$MAIN_LS" -S -o "$TMP/${tag}_L2.s" || { echo "  ✘ [$tag] L2 编译失败"; return 1; }
  link "$TMP/${tag}_L2.s" "$TMP/${tag}_L2"     || { echo "  ✘ [$tag] L2 链接失败"; return 1; }
  L2=$(wc -l < "$TMP/${tag}_L2.s")

  echo "--- [$tag] L3"
  "$TMP/${tag}_L2" "$MAIN_LS" -S -o "$TMP/${tag}_L3.s" || { echo "  ✘ [$tag] L3 编译失败"; return 1; }
  link "$TMP/${tag}_L3.s" "$TMP/${tag}_L3"     || { echo "  ✘ [$tag] L3 链接失败"; return 1; }
  L3=$(wc -l < "$TMP/${tag}_L3.s")

  echo "--- [$tag] L4（收敛验证）"
  "$TMP/${tag}_L3" "$MAIN_LS" -S -o "$TMP/${tag}_L4.s" || { echo "  ✘ [$tag] L4 编译失败"; return 1; }
  link "$TMP/${tag}_L4.s" "$TMP/${tag}_L4"     || { echo "  ✘ [$tag] L4 链接失败"; return 1; }
  L4=$(wc -l < "$TMP/${tag}_L4.s")

  echo "  [$tag] L1=$L1 L2=$L2 L3=$L3 L4=$L4"

  if cmp -s "$TMP/${tag}_L3.s" "$TMP/${tag}_L4.s"; then
    echo "  ✔ [$tag] 收敛：L3.s == L4.s"
    return 0
  else
    echo "  ✘ [$tag] 未收敛：L3.s != L4.s（$(diff "$TMP/${tag}_L3.s" "$TMP/${tag}_L4.s" | wc -l) 行差异）"
    return 1
  fi
}

echo "============================================"
echo " 双编译器对拍"
echo " 路径1（C 版）   : $BOOT_A"
echo " 路径2（自举版） : $BOOT_B"
echo "============================================"

echo ""
echo "######## 路径1 ########"
build_chain A "$BOOT_A" || fail=1

echo ""
echo "######## 路径2 ########"
build_chain B "$BOOT_B" || fail=1

echo ""
echo "######## 汇编对拍 ########"
if [ "$fail" -ne 0 ]; then
  echo "  ⊘ 链构建失败，跳过汇编对拍"
else
  if cmp -s "$TMP/A_L3.s" "$TMP/B_L3.s"; then
    echo "  ✔ A_L3.s == B_L3.s（sha256 $(shasum -a 256 "$TMP/A_L3.s" | cut -d' ' -f1)）"
  else
    echo "  ✘ A_L3.s != B_L3.s"
    diff "$TMP/A_L3.s" "$TMP/B_L3.s" | head -20
    fail=1
  fi
  if cmp -s "$TMP/A_L4.s" "$TMP/B_L4.s"; then
    echo "  ✔ A_L4.s == B_L4.s"
  else
    echo "  ✘ A_L4.s != B_L4.s"
    fail=1
  fi
fi

echo ""
echo "######## e2e 测试对拍 ########"
if [ "$SKIP_TESTS" -eq 1 ]; then
  echo "  ⊘ --skip-tests，跳过 e2e"
elif [ "$fail" -ne 0 ]; then
  echo "  ⊘ 链构建失败，跳过 e2e"
else
  LSC_OVERRIDE="$TMP/A_L3" bash tests/e2e/run_tests.sh > "$TMP/e2e_A.txt" 2>&1
  LSC_OVERRIDE="$TMP/B_L3" bash tests/e2e/run_tests.sh > "$TMP/e2e_B.txt" 2>&1
  echo "  路径1：$(grep -E '^(通过|失败|跳过)' "$TMP/e2e_A.txt" | tr '\n' ' ')"
  echo "  路径2：$(grep -E '^(通过|失败|跳过)' "$TMP/e2e_B.txt" | tr '\n' ' ')"
  if diff -q <(LC_ALL=en_US.UTF-8 grep -E '^(PASS|FAIL|SKIP)' "$TMP/e2e_A.txt") \
             <(LC_ALL=en_US.UTF-8 grep -E '^(PASS|FAIL|SKIP)' "$TMP/e2e_B.txt") > /dev/null; then
    echo "  ✔ 两路径逐条结果完全一致"
  else
    echo "  ✘ 两路径测试结果不一致："
    diff <(LC_ALL=en_US.UTF-8 grep -E '^(PASS|FAIL|SKIP)' "$TMP/e2e_A.txt") \
         <(LC_ALL=en_US.UTF-8 grep -E '^(PASS|FAIL|SKIP)' "$TMP/e2e_B.txt") | head -20
    fail=1
  fi
fi

echo ""
echo "============================================"
if [ "$fail" -eq 0 ]; then
  echo "  ✅ 双编译器完全对齐"
else
  echo "  ❌ 存在不一致（见上）"
fi
echo "============================================"
exit "$fail"
