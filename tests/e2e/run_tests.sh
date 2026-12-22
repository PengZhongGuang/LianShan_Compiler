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
#     2. 用 lsc 编译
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
    # 产物落在源文件同目录，避免 array/ 与 e2e/ 同名用例互相覆盖
    local exe="${ls_file%.ls}.out"
    local expected

    # 从注释中提取期望退出码
    # 检查是否是编译失败测试
    if LC_ALL=en_US.UTF-8 grep -qE '期望编译失败' "$ls_file"; then
        if "$LSC" "$ls_file" -o "$exe" > /dev/null 2>&1; then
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

    if ! "$LSC" "$ls_file" -o "$exe" > /dev/null 2>&1; then
        echo "FAIL  $base (编译失败)"
        fail=$((fail + 1))
        return
    fi

    # 运行（用 if 捕获状态，避免 set -e 下直接退出且把程序输出留在 stdout）
    if "$exe" > /dev/null 2>&1; then
        local actual=0
    else
        local actual=$?
    fi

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

# 递归一级子目录，但只纳入「按 run_tests 规范写期望值」的目录。
# 排除：
#   or_capability/ —— 用「预期输出：」由 run_or_capability.sh 驱动
#   protocol/      —— 独立协议用例集（另有驱动）
#   moddir_a/ moddir_b/ —— run_multi_dir.sh 的 --module-dir 夹具，单独编译会失败
#   t319/ t320/ t321/ t322/ t323/ t326/ —— 跨模块用例的夹具目录，各有专属 run.sh（要 --module-dir）
#       由 run_cross_module.sh 驱动（319–323 是「必须报错」的用例，326 是正面用例）
#   pointer/probes/ —— 调查用一次性探针，无统一期望值规范（见 docs/指针能力_连山vsC对照表.md）
#   dup_symbol_on_import/ —— 「重名问题」复现/固化夹具（要 --module-dir 且要两个 .o 同时链接）
#       由 run_dup_symbol.sh 驱动（见 docs/立项_重名问题_架构级设计_2026-12-18.md）
#   body_fingerprint/ —— 「函数体指纹」固化夹具（要 --module-dir）
#       由 run_cross_module.sh 驱动（2026-12-19 新增，__TEXT,__lsfinger 段）
E2E_SKIP_DIRS="or_capability protocol moddir_a moddir_b pointer/probes t319 t320 t321 t322 t323 t326 body_fingerprint dup_symbol_on_import"

is_skipped_dir() {
    local d
    for d in $E2E_SKIP_DIRS; do
        [ "$1" = "$SCRIPT_DIR/$d" ] && return 0
    done
    return 1
}

for ls_file in "$SCRIPT_DIR"/*.ls; do
    [ -f "$ls_file" ] && run_test "$ls_file"
done

for ls_file in "$SCRIPT_DIR"/*/*.ls; do
    [ -f "$ls_file" ] || continue
    is_skipped_dir "$(dirname "$ls_file")" && continue
    run_test "$ls_file"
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
