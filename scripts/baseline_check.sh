#!/bin/bash
# ============================================================
# baseline_check.sh —— 自举基线锚固检查（一条命令出通过/失败）
# ------------------------------------------------------------
# 目的：把「人肉三层收敛 + 逐字节比」固化成基础设施。
#   下一刀无论谁改、改哪里，跑这一条就知道是否动了基线。
#
# 流程：
#   1) 用 GCC_ls_bin（C 侧基准）编 src/main.ls → m1
#   2) m1 编 main.ls → m2
#   3) m2 编 main.ls → m3
#   4) m2 == m3 去 LC_UUID 逐字节比（自举收敛）
#   5) m3 字节数 + sha256 对照本脚本头部锚值
#
# 用法：
#   bash scripts/baseline_check.sh          # 完整检查
#   bash scripts/baseline_check.sh --anchor # 只打印当前 m3 的锚值（供更新锚用）
#
# ★ 本脚本由 `make check-baseline` 调用；逻辑变更后 `make update-baseline` 取新锚，
#   人工审 diff 后提交锚值更新。（--anchor 模式只打印锚值、不写文件，避免误改。）
#
# 退出码：0 = 全部通过；1 = 收敛失败 / 锚不符；2 = 环境错误
#
# ★ 锚值（更新流程：逻辑变更并全量回归后，跑 --anchor 取新值改这里 + 提交）：
#   BASELINE_SIZE=1205744
#   BASELINE_SHA256=82c0c2c28ca4fd9500f42b16637467f87bf49838be4201443dd05a4fe33a74a4
# ============================================================
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 2

LSC="$ROOT/GCC_ls_bin"
SRC="src/main.ls"
TMP="${BASELINE_TMP:-/tmp/baseline_check}"
BASELINE_SIZE=1205744
BASELINE_SHA256=82c0c2c28ca4fd9500f42b16637467f87bf49838be4201443dd05a4fe33a74a4

mkdir -p "$TMP"
rm -f "$TMP/m1" "$TMP/m2" "$TMP/m3"

if [ ! -x "$LSC" ]; then
    echo "❌ 找不到 $LSC（GCC_ls_bin）"
    exit 2
fi

echo "=== 第 0 层：GCC_ls_bin 编 $SRC → m1 ==="
if ! "$LSC" "$SRC" -o "$TMP/m1" 2>&1 | grep -E " error" | head -3; then :; fi
[ -x "$TMP/m1" ] || { echo "❌ m1 没生成"; exit 2; }

echo "=== 第 1 层：m1 编 → m2 ==="
[ -x "$TMP/m1" ] && "$TMP/m1" "$SRC" -o "$TMP/m2" 2>&1 | grep -E " error" | head -3
[ -x "$TMP/m2" ] || { echo "❌ m2 没生成"; exit 2; }

echo "=== 第 2 层：m2 编 → m3 ==="
"$TMP/m2" "$SRC" -o "$TMP/m3" 2>&1 | grep -E " error" | head -3
[ -x "$TMP/m3" ] || { echo "❌ m3 没生成"; exit 2; }

echo "=== 收敛判定：m2 == m3（去 LC_UUID）==="
if ! python3 scripts/bootstrap_check.py "$TMP/m2" "$TMP/m3"; then
    echo "❌ 自举未收敛"
    exit 1
fi

SIZE=$(stat -f%z "$TMP/m3")
SHA=$(shasum -a 256 "$TMP/m3" | awk '{print $1}')

if [ "${1:-}" = "--anchor" ]; then
    echo ""
    echo "当前 m3 锚值（复制到脚本头部）："
    echo "  BASELINE_SIZE=$SIZE"
    echo "  BASELINE_SHA256=$SHA"
    exit 0
fi

echo "=== 锚值对照 ==="
echo "  实际: size=$SIZE sha256=$SHA"
echo "  锚值: size=$BASELINE_SIZE sha256=$BASELINE_SHA256"

RC=0
if [ "$SIZE" != "$BASELINE_SIZE" ]; then
    echo "  ❌ 字节数不符（实际 $SIZE ≠ 锚 $BASELINE_SIZE）"
    RC=1
fi
if [ "$SHA" != "$BASELINE_SHA256" ]; then
    echo "  ❌ sha256 不符"
    RC=1
fi
[ "$RC" = "0" ] && echo "  ✅ 基线与锚一致"

echo ""
[ "$RC" = "0" ] && echo "=== 基线检查通过 ===" || echo "=== 基线检查失败 ==="
exit "$RC"
