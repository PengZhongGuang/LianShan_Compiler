#!/bin/bash
# ============================================================
# unknown_Compiler/scripts/bootstrap_self.sh
# ============================================================
# 自举侧（src/main_ls/）三层自举 + 收敛判定 + 覆盖根目录 main_ls_bin3。
#
# ⚠️ 已被取代：本项目（unknown_Compiler）是独立项目，
#    src/main_ls/ 自举侧源码未随迁，本脚本在本项目内无法运行。
#    保留仅为历史参考，见 docs/history/。
#
# ★ 本脚本不归 Makefile 管，允许碰以下外部路径（明确声明）：
#     ../src/main_ls/main.ls   自举侧源码
#     ../main_ls_bin3          自举侧最终产物（覆盖目标）
#     ../ls_clang              C 侧编译器（第 1 层起点）
#
# 用法（在 unknown_Compiler/ 下）：
#     bash scripts/bootstrap_self.sh
#
# 流程：
#   第 1 层：../ls_clang     编 ../src/main_ls/main.ls → build/self/main_ls_bin
#   第 2 层：main_ls_bin     编 ../src/main_ls/main.ls → build/self/main_ls_bin2
#   第 3 层：main_ls_bin2    编 ../src/main_ls/main.ls → build/self/main_ls_bin3
#   判据：  cmp(main_ls_bin2, main_ls_bin3) PASS
#   部署：  cp build/self/main_ls_bin3 ../main_ls_bin3
# ============================================================

set -eu

cd "$(dirname "$0")/.." || exit 1

SELF_SRC="../src/main_ls/main.ls"
LS_CLANG="../ls_clang"
ROOT_BIN3="../main_ls_bin3"

OUT="build/self"
L1="$OUT/main_ls_bin"
L2="$OUT/main_ls_bin2"
L3="$OUT/main_ls_bin3"

CMP="scripts/cmp_exe_ignore_uuid.sh"

# ---- 前置检查 ----
[ -f "$SELF_SRC" ] || { echo "error: 缺 $SELF_SRC"; exit 1; }
[ -x "$LS_CLANG" ] || { echo "error: 缺可执行 $LS_CLANG（C 侧编译器）"; exit 1; }
[ -f "$CMP" ]      || { echo "error: 缺 $CMP"; exit 1; }

mkdir -p "$OUT"
rm -f "$L1" "$L2" "$L3"

echo "=== 自举侧第 1 层：$LS_CLANG → $L1 ==="
if ! "$LS_CLANG" "$SELF_SRC" -o "$L1" 2>&1 | grep -E 'error:|FAILED'; then :; \
 else echo "  ❌ 第 1 层失败"; exit 1; fi
[ -f "$L1" ] || { echo "  ❌ 第 1 层未产出"; exit 1; }

echo "=== 自举侧第 2 层：$L1 → $L2 ==="
if ! "$L1" "$SELF_SRC" -o "$L2" 2>&1 | grep -E 'error:|FAILED'; then :; \
 else echo "  ❌ 第 2 层失败"; exit 1; fi
[ -f "$L2" ] || { echo "  ❌ 第 2 层未产出"; exit 1; }

echo "=== 自举侧第 3 层：$L2 → $L3 ==="
if ! "$L2" "$SELF_SRC" -o "$L3" 2>&1 | grep -E 'error:|FAILED'; then :; \
 else echo "  ❌ 第 3 层失败"; exit 1; fi
[ -f "$L3" ] || { echo "  ❌ 第 3 层未产出"; exit 1; }

echo "=== 验证第 2/3 层等价 ==="
ls -la "$L1" "$L2" "$L3"
bash "$CMP" "$L2" "$L3"

echo "=== 部署：$L3 → $ROOT_BIN3 ==="
cp "$L3" "$ROOT_BIN3"
chmod 700 "$ROOT_BIN3"
echo "  ✅ 自举侧三层完成 → $ROOT_BIN3（$(ls -l "$ROOT_BIN3" | awk '{print $5}') 字节）"
