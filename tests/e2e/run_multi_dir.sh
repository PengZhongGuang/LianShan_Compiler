#!/usr/bin/env bash
# 多个 --module-dir 搜索目录专项测试（module §1.2.6）
#
# 为什么单独一个脚本：run_tests.sh 固定「不传 --module-dir」，
# 而这条能力必须靠命令行多个 --module-dir 才能验证。
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
LSC="${LSC_OVERRIDE:-$ROOT_DIR/GCC_ls_bin}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

pass=0; fail=0
check() {
    local name="$1" src="$2" expect="$3"; shift 3
    local exe="$TMP/$name"
    if ! "$LSC" "$src" "$@" -o "$exe" > "$TMP/$name.log" 2>&1; then
        echo "FAIL $name (编译失败)"; sed -n '1,3p' "$TMP/$name.log" | sed 's/^/     /'
        fail=$((fail+1)); return
    fi
    "$exe" >/dev/null 2>&1; local rc=$?
    if [ "$rc" -eq "$expect" ]; then
        echo "PASS $name (rc=$rc)"; pass=$((pass+1))
    else
        echo "FAIL $name (期望 $expect 实得 $rc)"; fail=$((fail+1))
    fi
}

echo "using: $LSC"

# ① 两个目录，按顺序都能找到 → 33
check multi_dir_ok "$SCRIPT_DIR/302_module_multi_dir.ls" 33 \
      --module-dir "$SCRIPT_DIR/moddir_a" --module-dir "$SCRIPT_DIR/moddir_b"

# ② 只给一个目录 → 必须失败（说明真的在按目录找，不是碰巧）
if "$LSC" "$SCRIPT_DIR/302_module_multi_dir.ls" \
        --module-dir "$SCRIPT_DIR/moddir_a" -o "$TMP/one" > "$TMP/one.log" 2>&1; then
    echo "FAIL multi_dir_missing (只给一个目录却编译成功)"; fail=$((fail+1))
else
    if grep -q "找不到模块\|module not found" "$TMP/one.log"; then
        echo "PASS multi_dir_missing (正确报 module not found)"; pass=$((pass+1))
    else
        echo "FAIL multi_dir_missing (报了别的错)"; sed -n '1,3p' "$TMP/one.log"; fail=$((fail+1))
    fi
fi

# ③ 错误信息必须列出所有搜索过的路径
if "$LSC" "$SCRIPT_DIR/302_module_multi_dir.ls" \
        --module-dir "$SCRIPT_DIR/moddir_b" -o "$TMP/two" > "$TMP/two.log" 2>&1; then
    echo "FAIL multi_dir_searched_list (却编译成功)"; fail=$((fail+1))
else
    if grep -q "moddir_b/md_liba.ls" "$TMP/two.log"; then
        echo "PASS multi_dir_searched_list (列出搜索路径)"; pass=$((pass+1))
    else
        echo "FAIL multi_dir_searched_list (错误信息没列搜索路径)"; sed -n '1,3p' "$TMP/two.log"; fail=$((fail+1))
    fi
fi

echo "===== 结果 ====="
echo "通过: $pass  失败: $fail"
[ "$fail" -eq 0 ]
