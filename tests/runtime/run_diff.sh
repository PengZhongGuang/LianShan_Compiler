#!/bin/bash
# tests/runtime/run_diff.sh
#
# 连山版 runtime（src/*.ls）与 C 版 runtime（runtime/*.s）行为对照
#
# 原理：
#   1. 同一份测试 .ls 分别链接「C 版 runtime」和「连山版 runtime」
#   2. 两次运行的 stdout 必须逐字节一致
#
# 用法：
#   bash tests/runtime/run_diff.sh [模块名...]     # 默认 mem
#
# 返回：0 = 全部等价，1 = 有差异

set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$ROOT_DIR" || exit 1

LSC="$ROOT_DIR/GCC_ls_bin"
TMP="/tmp/runtime_ls_diff"   # 显式用 /tmp，避免 macOS TMPDIR 路径带空格
# 必须每次清空：目录复用会留下上一轮的 .o / .s，
# 导致 test_mem / test_print 等随机 "C 版编译失败"（duplicate symbol '_main'）
rm -rf "$TMP"
mkdir -p "$TMP"

if [ ! -x "$LSC" ]; then
    echo "error: 找不到 ${LSC}，请先 make"
    exit 1
fi

MODULES=("$@")
if [ ${#MODULES[@]} -eq 0 ]; then
    MODULES=(mem)
fi

# 连山版模块 .ls / 被替换的 runtime .o / 符号重命名表（ls 原名 : rt_ 新名）
# ⚠️ 本仓库路径含空格（"QingHeTian_CC 1.0"），任何模块清单都不能用「空格分隔」：
#    module_src  用 ':' 分隔多个文件
#    module_tests 用「换行」分隔（保留空格）
#    读取时用 IFS 切，禁止裸 for x in $list
module_src() {
    case "$1" in
        mem)    echo "$ROOT_DIR/src/mem.ls" ;;
        args)   echo "$ROOT_DIR/src/args.ls" ;;
        file)   echo "$ROOT_DIR/src/file.ls" ;;
        process) echo "$ROOT_DIR/src/process.ls" ;;
        arena)  echo "$ROOT_DIR/src/arena.ls" ;;
        print)  echo "$ROOT_DIR/src/print.ls" ;;
        string) echo "$ROOT_DIR/src/string.ls" ;;
        *)      echo "" ;;
    esac
}

module_syms() {
    case "$1" in
        mem)    echo "memcpy memset" ;;
        args)   echo "argv_at" ;;
        file)   echo "" ;;
        process) echo "" ;;
        # arena：连山版函数一律不改名，用 rt_ 原名进链接空间，
        #   避免与 C 版 arena.o 的 _ls_alloc/_ls_realloc/... 重复定义。
        #   测试程序通过 extern rt_xxx 直接调（见 test_arena.ls）。
        arena)  echo "" ;;
        # print：连山版提供 ls_nprint_int 等的**真实实现**（open 函数，不重命名）。
        #        此处列出的是 rt_ 前缀内部符号：连山版 print.ls 里 rt_int_to_buf
        #        与 .s 版同名函数冲突，需重命名让路。
        print)  echo "int_to_buf hex_to_buf" ;;
        string) echo "strlen strcmp strncmp char_at strcpy strncpy strcat" ;;
        *)      echo "" ;;
    esac
}

module_tests() {
    case "$1" in
        mem|string|args|arena|print|file|process)
            # 该模块下所有 test_<mod>*.ls（string 包含 test_string.ls / test_string2.ls …）
            for f in "$SCRIPT_DIR/test_$1"*.ls; do
                [ -f "$f" ] && echo "$f"
            done
            ;;
    esac
}

# 各模块运行测试时需要的额外 argv（测试进程自身参数，不是测试用例参数）
#   args：test_args.ls 会读 argv[1]，不带参数会解引用 argv[0]+argv[1] 越界 → segfault
#         两侧都崩，diff 里是「假 PASS」，实际覆盖率归零，必须补
extra_args() {
    case "$1" in
        args) echo "probe" ;;
        *)    echo "" ;;
    esac
}

pass=0
fail=0

for mod in "${MODULES[@]}"; do
    src=$(module_src "$mod")
    syms=$(module_syms "$mod")
    # 测试文件列表用数组收集，避免路径空格被 word splitting 拆开
    tl=()
    while IFS= read -r line; do
        [ -n "$line" ] && tl+=("$line")
    done < <(module_tests "$mod")

    # src 用 ':' 分隔（路径含空格）
    srcs=()
    while IFS= read -r one; do
        [ -n "$one" ] && srcs+=("$one")
    done < <(printf '%s\n' "$src" | tr ':' '\n')
    missing=0
    for one in ${srcs[@]+"${srcs[@]}"}; do [ -f "$one" ] || missing=1; done
    if [ ${#srcs[@]} -eq 0 ] || [ "$missing" -eq 1 ]; then
        echo "SKIP  ${mod}（找不到 ${src}）"
        continue
    fi

    echo "=== 模块 $mod ==="

    # 1. 编译连山版 runtime 模块 → .s → .o
    #    一个模块可能由多个 .ls 组成（如 print = print.ls + nprint.ls），逐个编译后拼接
    asm="$TMP/runtime_${mod}.s"
    obj="$TMP/runtime_${mod}.o"
    rm -f "$asm" "$obj" "$TMP/${mod}_part"*.s
    part=0
    #   平台层（ls_platform）是 runtime 模块的公共依赖：
    #   在 $TMP 放软链接，让 import ls_platform 能找到（连山 import 只找同目录）
    ln -sf "$ROOT_DIR/src/ls_platform.ls" "$TMP/ls_platform.ls"
    ln -sf "$ROOT_DIR/src/ls_platform_x86_64_macos.ls" "$TMP/ls_platform_x86_64_macos.ls"
    #   路径含空格，逐个软链到 $TMP 下再用短名编译（import 才能找到同目录的 ls_platform）
    link_i=0
    for one in "${srcs[@]}"; do
        part=$((part + 1))
        link_i=$((link_i + 1))
        cp "$one" "$TMP/src${link_i}.ls"      # 必须复制：$TMP 下同名会覆盖源文件
        if ! "$LSC" "$TMP/src${link_i}.ls" -S -o "$TMP/${mod}_part${part}.s" > /dev/null 2>&1; then
            echo "FAIL  ${mod}（连山版编译失败：$(basename "$one")）"
            fail=$((fail + 1))
            continue 2
        fi
    done
    cat "$TMP/${mod}_part"*.s > "$asm"

    # 2. 符号重命名：_rt_xxx → _ls_xxx
    #    （rt_ 内部辅助函数保持原名，只在模块内互相调用）
    renames=()
    for s in ${syms:+$syms}; do
        renames+=(-e "s/_rt_${s}/_ls_${s}/g")
    done
    # set -u 下空数组展开会报 unbound，用 ${arr[@]+"${arr[@]}"}
    if [ ${#renames[@]} -eq 0 ]; then
        cp "$asm" "$TMP/runtime_${mod}.renamed.s"
    else
        sed ${renames[@]+"${renames[@]}"} "$asm" > "$TMP/runtime_${mod}.renamed.s"
    fi

    if ! clang -c "$TMP/runtime_${mod}.renamed.s" -o "$obj" 2> "$TMP/asm.err"; then
        echo "FAIL  ${mod}（汇编失败）"
        sed -n '1,5p' "$TMP/asm.err"
        fail=$((fail + 1))
        continue
    fi
    echo "  → $obj"

    # 2.5 平台层 .o（runtime 模块的公共依赖，连山版 mem 等会调 ls_plat_*）
    PLAT_OBJ="$TMP/ls_platform.o"
    if [ ! -f "$PLAT_OBJ" ] || [ "$ROOT_DIR/src/ls_platform_x86_64_macos.ls" -nt "$PLAT_OBJ" ]; then
        mkdir -p "$TMP/plat"
        ln -sf "$ROOT_DIR/src/ls_platform.ls" "$TMP/plat/ls_platform.ls"
        ln -sf "$ROOT_DIR/src/ls_platform_x86_64_macos.ls" "$TMP/plat/ls_platform_x86_64_macos.ls"
        if ! "$LSC" "$TMP/plat/ls_platform_x86_64_macos.ls" -c -o "$PLAT_OBJ" > /dev/null 2>&1; then
            echo "FAIL  ${mod}（平台层编译失败）"
            fail=$((fail + 1))
            continue
        fi
    fi

    # 2.7 print 专用：只含 write 跳板的桩（见链接顺序说明 a)）
    PRINT_WRITE_STUB="$TMP/print_write_stub.o"
    if [ ! -f "$PRINT_WRITE_STUB" ] || [ "$ROOT_DIR/runtime/print.s" -nt "$PRINT_WRITE_STUB" ]; then
        clang -c "$ROOT_DIR/runtime/print.s" -o "$TMP/print_full.o" 2>/dev/null
        # 只保留 ls_print_str / ls_print_str_fd，其余全部隐藏
        hide=""
        for sym in $(nm -g "$TMP/print_full.o" | grep " T " | awk '{print $3}'); do
            case "$sym" in
                _ls_print_str|_ls_print_str_fd) ;;
                *) hide="$hide -unexported_symbol $sym" ;;
            esac
        done
        # shellcheck disable=SC2086
        ld -r -o "$PRINT_WRITE_STUB" "$TMP/print_full.o" $hide 2>/dev/null
    fi

    xargs_extra=$(extra_args "$mod")

    # 3. 逐测试文件对照
    for t in ${tl[@]+"${tl[@]}"}; do
        [ -f "$t" ] || continue
        base=$(basename "$t" .ls)

        # C 版
        #   若测试用例要调「连山版专用」符号（如 ls_nprint_int），
        #   C 侧把它们替换成 .s 版等价符号再编译，保证同一份源码两侧都能跑。
        rm -f "$TMP/${base}_c" "$TMP/${base}_ls"
        csrc="$TMP/${base}_c.ls"
        #   同理，测试文件里给 ls_nprint_* 准备的同名桩函数也要去掉，
        #   否则 C 侧「定义 + 定义」会报返回类型歧义。用 sed 删除整段函数体。
        sed -e 's/ls_nprint_int(/ls_print_int(/g' \
            -e 's/ls_nprint_hex(/ls_print_hex(/g' \
            -e 's/ls_nprint_uint(/ls_print_uint(/g' \
            -e 's/ls_nprint_strn(/ls_print_str(/g' \
            -e 's/ls_nprint_int_to(/ls_print_int_fd(/g' \
            -e 's/rt_ar_alloc/ls_alloc/g' \
            -e 's/rt_ar_reset/ls_arena_reset/g' \
            -e 's/rt_ar_cap/ls_arena_cap/g' \
            -e 's/rt_ar_used/ls_arena_used/g' \
            -e 's/rt_ar_realloc/ls_realloc/g' \
            -e 's/rt_open/ls_open/g' \
            -e 's/rt_read/ls_read/g' \
            -e 's/rt_close/ls_close/g' \
            -e 's/rt_dup2/ls_dup2/g' \
            -e 's/rt_dup/ls_dup/g' \
            -e 's/rt_fork/ls_fork/g' \
            -e 's/rt_waitpid/ls_waitpid/g' \
            "$t" > "$csrc"
        # C 侧：runtime/*.o 已是连山版（默认），此时它们依赖平台层 → 强制先切回 .s 基线
        ( cd "$ROOT_DIR" && make -s runtime-c-switch > /dev/null 2>&1 )
        if ! "$LSC" "$csrc" -o "$TMP/${base}_c" > /dev/null 2>&1; then
            echo "FAIL  ${base}（C 版编译失败）"
            fail=$((fail + 1))
            continue
        fi

        # 连山版：先编 .o，再手工链接（把 runtime/${mod}.o 换成连山版）
        prog_obj="$TMP/${base}.o"
        rm -f "$prog_obj"
        "$LSC" "$t" -c -o "$prog_obj" > /dev/null 2>&1
        if [ ! -f "$prog_obj" ]; then
            echo "FAIL  ${base}（测试程序 -c 失败）"
            fail=$((fail + 1))
            continue
        fi

        # ⚠️ 链接顺序（实测出来的，别乱改；S8.9 重测后更新）：
        #   被替换模块（${mod}）不链接 C 版 .o，连山版 .o 追加在整串 runtime 末尾。
        #   两条实测约束：
        #   a) ld-classic 按顺序解析：A.o 需要 _ls_print_str 时，.o 里必须有定义；
        #      print.ls 不导出 ls_print_str（它反而 extern 调 .s 版），
        #      → 被替换模块**之前**必须有一个提供 _ls_print_str 的 .o。
        #      当前这样排：把 string.o 排在被替换模块之前即可。
        #   b) 被替换的 C 版 .o 不能再出现在列表里，否则和连山版重复定义
        #      （ld_classic 不报 duplicate，而是稀里糊涂用错，别试）。
        link_args=("$prog_obj")
        # 连山版 print.ls 内部仍要调 .s 的 ls_print_str/_fd，而这两个符号只有
        # runtime/print.o 提供；print 被替换（或作为 extra 模块参与）时它被排除，
        # 所以统一把一个只含这两个符号的桩顶在最前面。
        if [ "$mod" = "print" ] && [ -f "$PRINT_WRITE_STUB" ]; then
            link_args+=("$PRINT_WRITE_STUB")
        fi
        for o in start syscall print string arena file args mem process; do
            # print / arena 需要保留同名 C 版 .o（连山版只提供部分符号）；
            # 其他模块的 C 版 .o 必须整体替换（否则重复定义报 duplicate）
            # print / arena / file / process：连山版只提供部分符号，
            # 需要保留同名 C 版 .o
            # S8.9 起：只有 arena 需要保留 C 版 .o（连山版 arena.ls 只提供内部
            # rt_ar_* 与状态访问器，ls_alloc/ls_realloc 仍由 .s 提供）。
            # print/string/file/process 连山版已覆盖全部对外符号 → 整体替换。
            # 另外：被替换模块之前必须有 _ls_print_str 提供者（见上方 a)），
            # 所以当 $mod 是 print 时，额外把一个「只含 write 跳板」的小桩
            # 放在最前面（PRINT_WRITE_STUB）。
            case "$mod" in
                arena) keep_c=1 ;;
                *) keep_c=0 ;;
            esac
            if [ "$o" = "$mod" ] && [ "$keep_c" -eq 0 ]; then
                continue
            fi
            link_args+=("$ROOT_DIR/runtime/$o.o")
        done
        link_args+=("$obj")
        # process：连山版 process.ls 只是薄封装，仍需 .s 的 libSystem 跳板
        # （ls_proc_fork / ls_proc_execve / ls_proc_waitpid / ls_proc_exit），
        # 而 C 版 process.o 已被整体排除 → 这里补一份 C 版 .o 在**平台层之后**
        # （放最后，避免 ld 快照 undefined 集合）
        PROC_C_OBJ=""
        if [ "$mod" = "process" ]; then
            PROC_C_OBJ="$TMP/process_cfull.o"
            if [ ! -f "$PROC_C_OBJ" ] || [ "$ROOT_DIR/runtime/process.s" -nt "$PROC_C_OBJ" ]; then
                clang -c "$ROOT_DIR/runtime/process.s" -o "$PROC_C_OBJ" 2>/dev/null
            fi
        fi
        # 连山版 runtime 模块依赖平台层（ls_plat_load1 / store64 …），放最末
        link_args+=("$PLAT_OBJ")
        [ -n "$PROC_C_OBJ" ] && [ -f "$PROC_C_OBJ" ] && link_args+=("$PROC_C_OBJ")
        # ⚠️ 链接顺序有坑：**测试程序 .o 必须放在 runtime 模块之前**。
        #   实测 macOS ld-classic：若「连山版模块 .o」在前、测试程序 .o 在后，
        #   ld 会把 .o 的 undefined 集合「快照」住不更新，报出假的
        if ! clang -o "$TMP/${base}_ls" -nostartfiles -Wl,-ld_classic \
                -Wl,-arch,x86_64 -Wl,-platform_version,macos,13.0,13.0 \
                "${link_args[@]}" 2> "$TMP/link.err"; then
            echo "FAIL  ${base}（连山版链接失败）"
            sed -n '1,5p' "$TMP/link.err"
            fail=$((fail + 1))
            continue
        fi

        # shellcheck disable=SC2086
        "$TMP/${base}_c"  $xargs_extra > "$TMP/${base}_c.txt"   2>&1
        rc_c=$?
        # shellcheck disable=SC2086
        "$TMP/${base}_ls" $xargs_extra > "$TMP/${base}_ls.txt"  2>&1
        rc_ls=$?

        if [ "$rc_c" -ne "$rc_ls" ]; then
            echo "FAIL  ${base}（退出码 C=$rc_c LS=${rc_ls}）"
            fail=$((fail + 1))
        elif ! diff -q "$TMP/${base}_c.txt" "$TMP/${base}_ls.txt" > /dev/null; then
            echo "FAIL  ${base}（输出不一致）"
            diff "$TMP/${base}_c.txt" "$TMP/${base}_ls.txt" | head -20
            fail=$((fail + 1))
        else
            echo "PASS  ${base}（行为等价）"
            pass=$((pass + 1))
        fi
    done
done

echo ""
echo "=== 结果 ==="
echo "通过: $pass"
echo "失败: $fail"

if [ "$fail" -gt 0 ]; then
    exit 1
fi
exit 0
