#!/bin/bash
# tests/e2e/run_tests.sh
#
# 连山编译器 —— 端到端测试驱动
#
# 用法：
#   bash tests/e2e/run_tests.sh
#
# 流程：
#   对每个 .ls 文件：
#     1. 从注释中读期望退出码（"期望退出码：N"）
#     2. 用 GCC_ls_bin（C 版）编译
#     3. 运行生成的可执行文件
#     4. 检查退出码是否匹配
#
# 返回：
#   0 = 全部通过
#   1 = 有失败

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
LSC="${LSC_OVERRIDE:-$ROOT_DIR/GCC_ls_bin}"

if [ ! -x "$LSC" ]; then
    echo "error: 找不到 ${LSC}，请先 make"
    exit 1
fi

pass=0
fail=0
skip=0

run_test() {
    local ls_file="$1"
    local base
    base=$(basename "$ls_file" .ls)
    local exe="$SCRIPT_DIR/$base.out"
    local expected

    # 从注释中提取期望退出码
    # 检查是否是编译失败测试
    if LC_ALL=en_US.UTF-8 grep -qE '期望编译失败' "$ls_file"; then
        if ( cd "$ROOT_DIR" && "$LSC" "$ls_file" -o "$exe" ) > /dev/null 2>&1; then
            echo "FAIL  $base (应该编译失败，但成功了)"
            fail=$((fail + 1))
        else
            echo "PASS  $base (编译失败，符合预期)"
            pass=$((pass + 1))
        fi
        rm -f "$exe"
        return
    fi

    expected=$(LC_ALL=en_US.UTF-8 grep -oE '期望退出码[：:] *[0-9]+' "$ls_file" 2>/dev/null | head -1 | grep -oE '[0-9]+')

    if [ -z "$expected" ]; then
        echo "SKIP  $base (无期望退出码)"
        skip=$((skip + 1))
        return
    fi

    # ⚠️ 编译器要在工程根目录跑：内部链接写死了 runtime/*.o 相对路径。
    #    2026-12-01 不 cd 的话，在别的 cwd 下会链接到不存在的 runtime/ → 运行期崩。
    if ! ( cd "$ROOT_DIR" && "$LSC" "$ls_file" -o "$exe" ) > /dev/null 2>&1; then
        echo "FAIL  $base (编译失败)"
        fail=$((fail + 1))
        return
    fi

    # 运行
    "$exe"
    local actual=$?

    if [ "$actual" -eq "$expected" ]; then
        echo "PASS  $base (退出码 $actual)"
        pass=$((pass + 1))
    else
        echo "FAIL  $base (期望 $expected, 实际 $actual)"
        fail=$((fail + 1))
    fi

    rm -f "$exe"
}

# 主循环
echo "=== 连山端到端测试 ==="
echo "using: $LSC"
echo ""

for ls_file in "$SCRIPT_DIR"/*.ls; do
    if [ -f "$ls_file" ]; then
        run_test "$ls_file"
    fi
done

echo ""
echo "=== 结果 ==="
echo "通过: $pass"
echo "失败: $fail"
echo "跳过: $skip"

if [ "$fail" -gt 0 ]; then
    exit 1
fi
exit 0
