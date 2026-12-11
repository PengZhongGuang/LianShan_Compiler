#!/bin/sh
# scripts/ls_rt_alias.sh <module> <in.o> <out.o>
#
# 把无名语言版 .o 与 C 版 .s 的「底层保留部分」合并成最终 .o。
#
# 背景：
#   无名语言没有内联汇编 / syscall 语法，所以有些符号**只能**留在 .s：
#     print   : 无（全部由 print.ls 实现，write 走 .s 的 ls_print_str*）
#     string  : 无（strcat 用 ls_alloc，已在 string.ls 实现）
#     process : ls_proc_fork / ls_proc_waitpid / ls_proc_exit / ls_proc_execve
#               —— 这几个是 jmp 到 libSystem 的 ABI 跳板，无名语言没法自己写，
#                  无名语言版 process.ls 只能 extern 调它们，所以必须从 .s 保留
#     file    : 无（全走 extern syscall 包装）
#     arena   : 无（mmap 已迁入平台层 ls_plat_mmap_raw）
#     args    : 无
#
# 做法：
#   1. 从 C 版 runtime/<mod>.s 汇编出一个「只含保留符号」的 .o
#      （用一个精简过的 .s 副本，或者直接链接整份再让重复符号先到先得）
#   2. ld -r 把 无名语言版 + 保留版 + 跳板 合成最终 .o
#
# 符号优先级：无名语言版在前，所以无名语言实现的 ls_xxx 胜出；
#             C 版只贡献无名语言没有的符号。
#
# 跳板 ALIAS 格式：「无名语言内部名:对外名」，多个用空格分隔（不是冒号分隔！）
#   例：ALIAS="print_int:print_int print_ln:print_ln"
#   无名语言版里有 _ls_rt_print_int → 生成 _ls_print_int 跳板

set -e
mod="$1"
inobj="$2"
outobj="$3"
srcdir="$(cd "$(dirname "$0")/.." && pwd)"

# tmp 可由外部指定（LS_RT_TMP），否则用默认；
# Makefile 会传本目录的 build/ls_rt，保证 extra.o 和 .ls 编译产物在一起。
tmp="${LS_RT_TMP:-/tmp/ls_rt_build}"
mkdir -p "$tmp"

# 各模块「必须留在 .s」的符号（无名语言无法实现）
case "$mod" in
  # arena：alloc/realloc/reset/cap/used 全由 .ls 走内存层三层；
  #   mmap 已在平台层（_ls_plat_mmap_raw），runtime/arena.s 整个文件已删除
  #   → .s 里没有任何需要保留的符号。
  arena)   KEEP="" ;;
  # ⚠️ 只用 _ls_rt_* 名字（make 阶段 sed 已把 extern 改成 ls_rt_*）：
  #    要 ls_proc_fork 的实现，就保留 C 版的 _ls_rt_proc_fork
  # print：无名语言版 print.ls 只做格式化，写出仍靠 .s 的 write 跳板
  #        —— 这几个符号必须在最终 .o 里，否则任何程序链接时都 undefined
  print)   KEEP="" ;;   # 见下方「原地保留」段
  process) KEEP="" ;;   # 见下方「原地保留」段
  *)       KEEP="" ;;
esac

# 各模块「无名语言版没实现、但下游必须用原名链接」的 C 版符号
#   这些不进 keep 列表（否则会被 -unexported_symbol 隐藏），也不做跳板，
#   而是：① 用一次 sed 把 C 版 .s 里的定义名改掉（避免与无名语言内部 ls_rt_xxx 撞名）
#         ② 追加到无名语言版 .s 里重新汇编，作为「原地保留部分」并回最终 .o
#   为什么不能只靠 -unexported_symbol：ld-classic 的该选项只作用于 __TEXT 里
#   已存在的符号，被隐藏的符号仍会从「未解析引用」里被排除，链接期找不到。
case "$mod" in
  print)   ABSPREFIX="" ;;
  process) ABSPREFIX="" ;;
  # arena：原先从 runtime/arena.s 摘 _ls_arena_init（mmap）——
  #        2026-11-05 已迁入平台层 _ls_plat_mmap_raw（src/platgen/，
  #        随 runtime/platform.o 链接），本文件不再需要任何 ABSPREFIX。
  arena)   ABSPREFIX="" ;;
  *)       ABSPREFIX="" ;;
esac

# 各模块需要跳板（无名语言内部是 ls_rt_xxx，对外要 ls_xxx）
#   格式「内部名:对外名」；内部名已与对外名同名的，写简写即可
case "$mod" in
  # ⚠️ 必须写全：make 的 sed 会把 .ls 里所有 rt_xxx 改成 ls_rt_xxx，
  #    所以无名语言版导出的都是 _ls_rt_xxx，对外要用 _ls_xxx → 全靠这里生跳板。
  #    漏一个，下游（lsc 链接自己产出的程序）就 undefined 一个。
  mem)     ALIAS="memcpy memset memmove memcmp" ;;
  string)  ALIAS="strlen strcmp strncmp char_at strcpy strncpy strcat" ;;
  args)    ALIAS="argv_at a_load1" ;;
  # S9：alloc/realloc/reset/cap/used 由 .ls（内存层）实现，跳板对外用原名
  # arena_init：无名语言版 src/runtime_ls/arena.ls 自己实现（rt_ar_init，
  #             转调内存层 TRANSIENT / mmap 归平台层），不再从 .s 摘。
  # v2.0：ar_t:ar_alloc_t —— 编译器内部临时缓冲（TRANSIENT 层）
  arena)   ALIAS="ar_alloc:alloc ar_alloc_persist:alloc_p ar_realloc:realloc ar_reset:arena_reset ar_reset_transient:arena_reset_t ar_cap:arena_cap ar_used:arena_used ar_used_persist:arena_used_p ar_used_transient:arena_used_t ar_init:arena_init ar_alloc_t:ar_alloc_t" ;;
  file)    ALIAS="open read close" ;;
  process) ALIAS="dup dup2 fork waitpid exit" ;;
  *)       ALIAS="" ;;
esac

: > "$tmp/${mod}_extra.s"
printf '\t.text\n' >> "$tmp/${mod}_extra.s"


# 把 C 版 .s 里必须保留的符号摘出来
#   做法：汇编整份 .s，再用 ld -r -unexported_symbol 把
#         无名语言版已经实现的同名符号隐藏掉（变成局部符号，不再重复）
n_keep=0
cobj=""
if [ -n "$KEEP" ] && [ -f "$srcdir/runtime/$mod.s" ]; then
  clang -c "$srcdir/runtime/$mod.s" -o "$tmp/${mod}_cfull.o"

  # 收集：C 版导出 - 无名语言版导出 = 必须保留的
  nm -g "$tmp/${mod}_cfull.o" | grep " T " | awk '{print $3}' | sort > "$tmp/${mod}_c.txt"
  nm -g "$inobj"          | grep " T " | awk '{print $3}' | sort > "$tmp/${mod}_l.txt"
  # 还要排除「将由跳板提供」的符号（无名语言版 ls_rt_xxx 对应的 ls_xxx）
  : > "$tmp/${mod}_willalias.txt"
  for pair in $ALIAS; do
    case "$pair" in
      *:*) from="${pair%%:*}"; to="${pair##*:}" ;;
      *)   from="$pair"; to="$pair" ;;
    esac
    if nm -g "$inobj" 2>/dev/null | grep -qE " T _ls_rt_${from}\$"; then
      echo "_ls_$to" >> "$tmp/${mod}_willalias.txt"
    fi
  done
  comm -23 "$tmp/${mod}_c.txt" "$tmp/${mod}_l.txt" \
    | grep -vxF -f "$tmp/${mod}_willalias.txt" > "$tmp/${mod}_keep.txt" || true

  if [ -s "$tmp/${mod}_keep.txt" ]; then
    args=""
    while read -r sym; do
      [ -n "$sym" ] && args="$args -unexported_symbol $sym"
    done < "$tmp/${mod}_keep.txt"
    # 把 keep 列表之外的都隐藏
    allsym=$(cat "$tmp/${mod}_c.txt" | tr '\n' ' ')
    hide=""
    for sym in $allsym; do
      grep -qx "$sym" "$tmp/${mod}_keep.txt" || hide="$hide -unexported_symbol $sym"
    done
    # shellcheck disable=SC2086
    ld -r -o "$tmp/${mod}_cpartial.o" "$tmp/${mod}_cfull.o" $hide
    cobj="$tmp/${mod}_cpartial.o"
    n_keep=$(wc -l < "$tmp/${mod}_keep.txt" | tr -d ' ')
  fi
fi

# ── 原地保留的 C 版符号（print 的 write 跳板 / process 的 libSystem 跳板）──
#   print.ls 内部只 extern 调 ls_print_str / ls_print_str_fd / ls_print_int_fd，
#   process.ls 内部 extern 调 ls_rt_proc_*（make 的 sed 改名）。
#   这些符号的定义在 C 版 .s 里，无名语言编译器没法自己生成，必须整段搬过来。
case "$mod" in
  string)
    # C 版 string.s 的 ls_emit_print_str：strlen + ls_print_str 组合封装，
    # 无名语言版没实现（lexer 等 emit 阶段大量使用），整段搬过来
    printf '\t.globl _ls_emit_print_str\n' >> "$tmp/${mod}_extra.s"
    awk -v s="_ls_emit_print_str" '
      $0 == s ":" {p=1}
      p {print}
      p && /^[ \t]*ret/ {p=0}
    ' "$srcdir/runtime/string.s" >> "$tmp/${mod}_extra.s"
    ;;
  print)
    # ls_print_ln：.s 版依赖 .L_newline 数据符号（不随片段搬），这里重写为自包含版：
    #   在栈上放一个 '\n' 再 write(1, &c, 1)，语义完全等价
    printf '\t.globl _ls_print_ln\n\t.p2align 4\n_ls_print_ln:\n' >> "$tmp/${mod}_extra.s"
    printf '\tsub $24, %%rsp\n\tmovb $10, (%%rsp)\n' >> "$tmp/${mod}_extra.s"
    printf '\tmov $1, %%rdi\n\tmov %%rsp, %%rsi\n\tmov $1, %%rdx\n' >> "$tmp/${mod}_extra.s"
    printf '\tmov $0x2000004, %%rax\n\tsyscall\n\tadd $24, %%rsp\n\tret\n' >> "$tmp/${mod}_extra.s"
    # ⚠️ 漏一个就 undefined 一个：print_hex / print_fixed / print_float
    #    060_print_hex / 061_print_fixed / 098_ls_printf / 117_float_print 依赖后两个
    for sym in print_str print_str_fd print_int_fd print_int print_uint print_hex print_fixed print_float; do
      printf '\t.globl _ls_%s\n' "$sym" >> "$tmp/${mod}_extra.s"
      awk -v s="_ls_$sym" '
        $0 ~ "^" s ":" {p=1}
        p {print}
        p && /^[ \t]*ret/ {p=0}
      ' "$srcdir/runtime/print.s" >> "$tmp/${mod}_extra.s"
    done
    # 数据符号不随函数片段搬：.L_* 在 .s 里是局部标签，摘函数体时不会跟过来
    #   .L_hex_digits / .L_minus / .L_dot 被 print_hex / print_fixed / print_float 引用
    printf '\t.section __TEXT,__cstring,cstring_literals\n' >> "$tmp/${mod}_extra.s"
    for lbl in hex_digits minus dot newline; do
      awk -v s=".L_$lbl:" '
        $0 == s {p=1}
        p {print}
        p && /\.asciz/ {p=0}
      ' "$srcdir/runtime/print.s" >> "$tmp/${mod}_extra.s"
    done
    printf '\t.text\n' >> "$tmp/${mod}_extra.s"
    ;;
  process)
    # C 版 process.s 的 fork/execve/waitpid/exit 跳板：形如
    #     .globl _ls_proc_fork
    #   _ls_proc_fork:
    #       jmp _fork
    #   以 jmp 结尾（不是 ret），所以按「.globl 开头到 jmp 结尾」整段摘
    for sym in proc_fork proc_execve proc_waitpid proc_exit execve; do
      printf '\t.globl _ls_%s\n' "$sym" >> "$tmp/${mod}_extra.s"
      awk -v s="_ls_$sym" '
        $0 == s ":" {p=1}
        p {print}
        p && /^[ \t]*jmp / {p=0}
      ' "$srcdir/runtime/process.s" >> "$tmp/${mod}_extra.s"
    done
    ;;
esac

# 生成跳板：无名语言版内部 ls_rt_xxx → 对外 ls_xxx
#   两条件都不满足才建：
#     1. 无名语言版自己有同名导出 → 已有，不建
#     2. C 版保留部分已提供 → C 版用着，不建
n_alias=0
have_in_ls() { nm -g "$inobj" 2>/dev/null | grep -q " T _ls_$1\$"; }
have_in_c()  { [ -n "$cobj" ] && nm -g "$cobj" 2>/dev/null | grep -q " T _ls_$1\$"; }
for pair in $ALIAS; do
  case "$pair" in
    *:*) from="${pair%%:*}"; to="${pair##*:}" ;;
    *)   from="$pair"; to="$pair" ;;
  esac
  have_in_ls "$to" && continue
  have_in_c  "$to" && continue
  # 部分符号（如曾经的 arena_init）不走无名语言编译，直接在 extra.s 里定义，
  # 这类也要补对外跳板 —— 检查 extra.s 里有没有这个定义
  if grep -qE "^_ls_rt_${from}:" "$tmp/${mod}_extra.s" 2>/dev/null; then
    printf '\t.globl _ls_%s\n\t.p2align 4\n_ls_%s:\n\tjmp _ls_rt_%s\n' "$to" "$to" "$from" >> "$tmp/${mod}_extra.s"
    n_alias=$((n_alias + 1))
    continue
  fi
  if nm -g "$inobj" 2>/dev/null | grep -qE " T _ls_rt_${from}\$"; then
    printf '\t.globl _ls_%s\n\t.p2align 4\n_ls_%s:\n\tjmp _ls_rt_%s\n' "$to" "$to" "$from" >> "$tmp/${mod}_extra.s"
    n_alias=$((n_alias + 1))
  fi
done

# ★ 路径可能含空格（父目录路径可能含空格），
#   所以不能用 objs="$a $b" 再 $objs 展开 —— 会被拆成多个参数。
#   改成 positional 参数逐个引号传递。
objs=""
[ -s "$inobj" ] && objs="$objs \"$inobj\""
if [ -s "$tmp/${mod}_extra.s" ]; then
  clang -c "$tmp/${mod}_extra.s" -o "$tmp/${mod}_extra.o" && objs="$objs \"$tmp/${mod}_extra.o\""
fi
[ -n "$cobj" ] && objs="$objs \"$cobj\""

# ld -r 合并：无名语言版在前，重复符号无名语言版胜出
eval "ld -r -o \"\$outobj\" $objs"
echo "      + $n_alias 跳板, $n_keep 份 C 保留部分"
