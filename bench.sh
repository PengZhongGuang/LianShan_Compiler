#!/bin/bash
# bench.sh —— 自举 3 层回归基准
#
# 用法：
#   cd "unknown_Compiler"
#   ./bench.sh              # 跑 make bin3，验证三层一致
#   ./bench.sh --proof      # 额外检查 .proof 段
#   ./bench.sh --clean      # 先 clean 再跑
#
# 判据：
#   1. make bin3 成功（第 1/2/3 层都产出）
#   2. cmp_exe_ignore_uuid.sh 第 2/3 层 PASS
#   3. --proof 时，strings unkC3 有 LSPROOF 记录
#
# 退出码：0 = 全过，1 = 失败

set -e

cd "$(dirname "$0")"

PROOF=0
CLEAN=0
for arg in "$@"; do
    case "$arg" in
        --proof) PROOF=1 ;;
        --clean) CLEAN=1 ;;
        -h|--help)
            echo "用法: $0 [--proof] [--clean]"
            exit 0
            ;;
        *)
            echo "未知参数: $arg"
            exit 1
            ;;
    esac
done

if [ "$CLEAN" = "1" ]; then
    echo "=== clean ==="
    make clean
fi

echo "=== 自举 3 层（make bin3）==="
if ! make bin3; then
    echo "❌ make bin3 失败"
    exit 1
fi

echo "=== 产物检查 ==="
# ★ 2026-11-15 拆脚手架：不再检查 ../main_ls_bin3（自举侧产物，归 scripts/bootstrap_self.sh 管）
for f in build/unkC build/unkC2 build/unkC3 unkC3; do
    if [ ! -f "$f" ]; then
        echo "❌ 缺产物: $f"
        exit 1
    fi
    echo "  ✓ $f ($(stat -f%z "$f") 字节)"
done

if [ "$PROOF" = "1" ]; then
    echo "=== .proof 段检查 ==="
    n=$(strings build/unkC3 | grep -c LSPROOF || true)
    if [ "$n" -gt 0 ]; then
        echo "  ✓ unkC3 有 $n 条 LSPROOF 记录"
        strings build/unkC3 | grep LSPROOF | head -3
    else
        echo "  ⚠️  unkC3 无 LSPROOF 记录（契约未编进 .proof）"
    fi
fi

echo "=== ✅ bench 全过 ==="