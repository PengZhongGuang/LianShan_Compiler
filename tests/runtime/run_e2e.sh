#!/bin/bash
# tests/runtime/run_e2e.sh
#
# 连山版 runtime 链接替换 e2e
#
# 原理：
#   把 runtime/<mod>.o 换成「连山版 src/<mod>.ls 编译出的 .o」，
#   用临时 lsc 驱动跑一遍完整 e2e 套件，全过 = 自举等价。
#
# 做法：
#   不改仓库里的 runtime/*.o（那是 C 版基准），而是：
#     1. cp -R 一份 runtime 到 /tmp/runtime_ls_e2e/runtime
#     2. 用连山版 .o 覆盖其中的 <mod>.o
#     3. 生成 padding 版 lsc 副本？——不用：lsc 链接的是相对路径 runtime/，
#        在项目根目录建一个软链目录太脏。
#   采用最朴素做法：临时备份 C 版 .o → 覆盖 → 跑 e2e → 无论成败都恢复。
#
# 用法：
#   bash tests/runtime/run_e2e.sh [模块名...]     # 默认 mem
#
# 返回：0 = 全过，1 = 有失败

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$ROOT_DIR" || exit 1

TMP="/tmp/runtime_ls_e2e"
mkdir -p "$TMP"

LSC="$ROOT_DIR/GCC_ls_bin"
if [ ! -x "$LSC" ]; then
    echo "error: 找不到 ${LSC}，请先 make"
    exit 1
fi

MODULES=("$@")
if [ ${#MODULES[@]} -eq 0 ]; then
    MODULES=(mem)
fi

backup=()
# set -u 下 "${backup[@]}" 空数组会报 unbound，用 ${backup[@]+"${backup[@]}"}
restore() {
    for f in ${backup[@]+"${backup[@]}"}; do
        [ -f "$TMP/$(basename "$f").bak" ] && mv -f "$TMP/$(basename "$f").bak" "$f"
    done
}
trap restore EXIT INT TERM

rc=0
for mod in "${MODULES[@]}"; do
    src="$ROOT_DIR/src/$mod.ls"
    if [ ! -f "$src" ]; then
        echo "SKIP  ${mod}（未实现 src/$mod.ls）"
        continue
    fi

    echo "=== 替换 runtime/$mod.o 后跑 e2e ==="

    # 1. 连山版 .o（符号 _rt_xxx → _ls_xxx）
    asm="$TMP/${mod}.s"
    obj="$TMP/${mod}.o"
    case "$mod" in
        mem)    syms="memcpy memset" ;;
        string) syms="strlen strcmp strncmp char_at strcpy strncpy strcat" ;;
        args)   syms="argv_at" ;;
        arena)  syms="alloc arena_reset arena_cap arena_used realloc" ;;
        *)      syms="" ;;
    esac
    # ⚠️ 连山 import 只找「被编译文件所在目录」。runtime_ls/*.ls 需要
    #    ls_platform（契约 + 平台实现，在 src/），所以先把源码
    #    和平台层软链到 $TMP/<mod>_src/ 下再编译，产物仍写 $TMP。
    src_dir="$TMP/${mod}_src"
    rm -rf "$src_dir" && mkdir -p "$src_dir"
    cp "$src" "$src_dir/"
    ln -sf "$ROOT_DIR/src/ls_platform.ls" "$src_dir/ls_platform.ls"
    ln -sf "$ROOT_DIR/src/ls_platform_x86_64_macos.ls" "$src_dir/ls_platform_x86_64_macos.ls"
    if ! "$LSC" "$src_dir/$mod.ls" -S -o "$asm" > /dev/null 2>&1; then
        echo "FAIL  ${mod}（连山版编译失败）"
        rc=1
        continue
    fi
    renames=()
    for s in $syms; do
        renames+=(-e "s/_rt_${s}/_ls_${s}/g")
    done
    # set -u 下空数组展开会报 unbound，用 ${renames[@]+...} 兜住
    sed ${renames[@]+"${renames[@]}"} "$asm" > "$TMP/${mod}.renamed.s"
    if ! clang -c "$TMP/${mod}.renamed.s" -o "$TMP/${mod}.raw.o"; then
        echo "FAIL  ${mod}（汇编失败）"
        rc=1
        continue
    fi

    # 1.5 与 run_diff.sh 同一套合并逻辑：
    #     连山版只覆盖部分符号（如 arena 只给 rt_ar_*），
    #     对外 ls_xxx（ls_alloc / ls_arena_*）与 libSystem 跳板仍要 C 版 .s 提供，
    #     否则替换 runtime/<mod>.o 后整条链路 undefined。
    if ! sh "$ROOT_DIR/scripts/ls_rt_alias.sh" "$mod" "$TMP/${mod}.raw.o" "$obj"; then
        echo "FAIL  ${mod}（符号合并失败）"
        rc=1
        continue
    fi

    # 2. 备份 C 版 .o，换成连山版
    target="$ROOT_DIR/runtime/$mod.o"
    if [ ! -f "$target" ]; then
        echo "FAIL  ${mod}（找不到 ${target}，请先 make runtime）"
        rc=1
        continue
    fi
    cp -f "$target" "$TMP/$(basename "$target").bak"
    backup+=("$target")
    cp -f "$obj" "$target"
    echo "  → runtime/$mod.o 已替换为连山版"

    # 3. 跑 e2e
    if bash "$ROOT_DIR/tests/e2e/run_tests.sh" > "$TMP/e2e.log" 2>&1; then
        echo "  PASS  全量 e2e 通过"
    else
        echo "  FAIL  e2e 有失败（详见 $TMP/e2e.log）"
        grep -E '^FAIL' "$TMP/e2e.log" | head -20
        rc=1
    fi
    tail -4 "$TMP/e2e.log" | sed 's/^/  /'

    # 4. 还原
    restore
    backup=()
    echo "  → runtime/$mod.o 已还原为 C 版"
done

exit $rc
