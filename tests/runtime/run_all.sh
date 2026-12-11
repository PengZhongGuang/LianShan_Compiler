#!/bin/bash
# tests/runtime/run_all.sh
#
# S8 完整自举验证：**同时**把可替换的 runtime 模块全部换成连山版，跑全量 e2e。
#
# 与 run_e2e.sh 的区别：
#   run_e2e.sh  —— 一次只换一个模块，检查单模块等价性
#   run_all.sh  —— 一次换全部，检查「整体替换」是否可行（S8 最终目标）
#
# 会替换的模块：mem string args arena print file process
# 不替换（无内联汇编无法实现）：
#   start.s   —— 进程入口，设置栈 + 调 _main
#   syscall.s —— syscall 指令包装，连山无此语法
#   string.s 里 _ls_emit_print_str / print.s 里 _ls_print_str 系列
#             因为 write 依赖 syscall —— 但连山版 print.ls 提供同名包装，
#             实际链接时由 .o 里哪份胜出决定，见下面说明。
#
# 做法：备份 C 版 .o → 连山版覆盖 → 跑 e2e → 无论成败都恢复
#
# 用法：bash tests/runtime/run_all.sh

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$ROOT_DIR" || exit 1

TMP="/tmp/runtime_ls_all"
mkdir -p "$TMP"

LSC="$ROOT_DIR/GCC_ls_bin"
if [ ! -x "$LSC" ]; then
    echo "error: 找不到 ${LSC}，请先 make"
    exit 1
fi

MODULES=(mem string args arena print file process)

backup=()
restore() {
    for f in ${backup[@]+"${backup[@]}"}; do
        [ -f "$TMP/$(basename "$f").bak" ] && mv -f "$TMP/$(basename "$f").bak" "$f"
    done
}
trap restore EXIT INT TERM

echo "=== 编译连山版 runtime 模块 ==="
ok=1
for mod in "${MODULES[@]}"; do
    src="src/$mod.ls"
    if [ ! -f "$src" ]; then
        echo "  SKIP ${mod}（无源文件）"
        continue
    fi
    obj="$TMP/$mod.o"
    "$LSC" "$src" -c -o "$obj" || { echo "  FAIL $mod 编译失败"; ok=0; continue; }
    # 符号重命名：_rt_xxx -> _ls_xxx（连山版内部符号）
    echo "  OK   $mod → $obj"
done
[ "$ok" = "1" ] || { echo "编译阶段失败，退出"; exit 1; }

echo ""
echo "=== 替换 runtime/*.o 为连山版 ==="
for mod in "${MODULES[@]}"; do
    obj="$TMP/$mod.o"
    target="runtime/$mod.o"
    [ -f "$obj" ] || continue
    [ -f "$target" ] || { echo "  SKIP ${target}（不存在）"; continue; }
    cp -f "$target" "$TMP/$(basename "$target").bak"
    backup+=("$target")
    cp -f "$obj" "$target"
    echo "  → runtime/$mod.o  ← 连山版"
done

echo ""
echo "=== 跑全量 e2e ==="
bash tests/e2e/run_tests.sh
rc=$?

echo ""
if [ $rc -eq 0 ]; then
    echo "=== 整体替换 e2e 通过 ✅ ==="
else
    echo "=== 整体替换 e2e 失败 (rc=$rc) ==="
fi
echo "（runtime/*.o 已自动还原为 C 版）"
exit $rc
