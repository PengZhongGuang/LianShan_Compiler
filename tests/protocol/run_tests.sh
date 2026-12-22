#!/bin/bash
# tests/contract/run_tests.sh
#
# 连山调用点契约 @fun(cond) —— 端到端测试驱动
#
# 用法：
#   bash tests/contract/run_tests.sh              # 只测 C 版 lsc
#   bash tests/contract/run_tests.sh --both       # C 版 + 生产层 lian_lsc 三层对比
#
# 用例约定（写在文件注释里）：
#   // 期望：编译失败               → 编译必须报错
#   // 期望退出码：N                → 编译成功且运行退出码为 N
#   // 期望 stderr：xxx             → 运行后 stderr 必须包含 xxx
#   // 期望编译参数：--protocol-print  → 编译时附加这些参数
#
# 返回：0 = 全部通过；1 = 有失败

set -u
IFS=$' \t\n'

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
LSC="${LSC_OVERRIDE:-$ROOT_DIR/GCC_ls_bin}"
LS2="$ROOT_DIR/Lian Shan Compiler/build/lian_lsc"
OUT_DIR="${TMPDIR:-/tmp}/ls_contract_test"

BOTH=0
[ "${1:-}" = "--both" ] && BOTH=1

if [ ! -x "$LSC" ]; then
    echo "error: 找不到 ${LSC}，请先在项目根目录 make"
    exit 1
fi
if [ "$BOTH" = "1" ] && [ ! -x "$LS2" ]; then
    echo "error: 找不到 ${LS2}，请先 make main-ls-self"
    exit 1
fi

mkdir -p "$OUT_DIR"

pass=0
fail=0
failed_names=""

# run_one <编译器路径> <标签> <ls文件>
run_one() {
    local cc="$1"
    local tag="$2"
    local f="$3"
    local name
    name=$(basename "$f" .ls)
    local bin="$OUT_DIR/${tag}_${name}"

    local expect_fail=0
    local expect_code=""
    local expect_err=""

    LC_ALL=en_US.UTF-8 grep -q '期望：编译失败' "$f" 2>/dev/null && expect_fail=1
    expect_code=$(LC_ALL=en_US.UTF-8 grep -oE '期望退出码[：:] *[0-9]+' "$f" 2>/dev/null | head -1 | grep -oE '[0-9]+')
    expect_err=$(LC_ALL=en_US.UTF-8 sed -n 's/.*期望 stderr[：:] *\(.*\)$/\1/p' "$f" 2>/dev/null | head -1)
    local expect_flags=""
    expect_flags=$(LC_ALL=en_US.UTF-8 sed -n 's/.*期望编译参数[：:] *\(.*\)$/\1/p' "$f" 2>/dev/null | head -1)

    local cerr
    # 注意：$cc/$bin/$f 必须加引号（shellcheck SC2086/Ignored）- 路径含空格
    local _cout
    _cout=$("$cc" $expect_flags -o "$bin" "$f" 2>&1)
    cerr=$(printf '%s\n' "$_cout" | grep -v 'ld: warning' | grep -E '错误|error' | grep -v 'no such file or directory' | head -1)

    if [ "$expect_fail" = "1" ]; then
        if [ -n "$cerr" ]; then
            pass=$((pass + 1))
        else
            fail=$((fail + 1))
            failed_names="$failed_names $tag:$name(应编译失败但成功了)"
        fi
        return
    fi

    if [ -n "$cerr" ]; then
        fail=$((fail + 1))
        failed_names="$failed_names $tag:$name(意外编译失败)"
        return
    fi

    local actual
    "$bin" >/dev/null 2>"$OUT_DIR/${tag}_${name}.err"
    actual=$?

    if [ -n "$expect_code" ] && [ "$actual" != "$expect_code" ]; then
        fail=$((fail + 1))
        failed_names="$failed_names $tag:$name(期望${expect_code}实得${actual})"
        return
    fi

    if [ -n "$expect_err" ]; then
        if ! grep -qF "$expect_err" "$OUT_DIR/${tag}_${name}.err" 2>/dev/null; then
            fail=$((fail + 1))
            failed_names="$failed_names $tag:$name(stderr缺'$expect_err')"
            return
        fi
    fi

    pass=$((pass + 1))
}

for f in "$SCRIPT_DIR"/*.ls; do
    [ -e "$f" ] || continue
    # 「仅生产层」用例：C 版 lsc 尚未实现，只在 --both 时用生产层跑
    if LC_ALL=en_US.UTF-8 grep -q '仅生产层' "$f" 2>/dev/null; then
        [ "$BOTH" = "1" ] && run_one "$LS2" ls "$f"
        continue
    fi
    # ★ 2026-12-07：用例注释里写 `// SKIP` 的跳过（新铁律：实参里禁止嵌套调用，
    #   旧用例 `f:(g:c)` 系列已非法，保留历史但不参与回归）。
    if LC_ALL=en_US.UTF-8 grep -q '// SKIP' "$f" 2>/dev/null; then
        continue
    fi
    run_one "$LSC" c "$f"
    [ "$BOTH" = "1" ] && run_one "$LS2" ls "$f"
done

echo "===== 函数协议测试 ====="
echo "using: $LSC"
echo "通过: $pass  失败: $fail"
if [ "$fail" -gt 0 ]; then
    echo "失败用例:$failed_names"
    exit 1
fi
exit 0
